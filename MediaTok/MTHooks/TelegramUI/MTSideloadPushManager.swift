import Foundation
import UIKit
import UserNotifications
import BackgroundTasks
import AVFoundation
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import TelegramStringFormatting
import AccountContext
import AppLock
import MTCore
import MTHooks
import MTFeaturesShared

/// Local background notification engine for sideloaded MediaTok builds.
///
/// Sideloaded apps signed with third-party profiles cannot receive server-pushed Apple APNs
/// notifications because Team ID / Bundle ID differ from upstream App Store builds. Instead,
/// this manager observes `stateManager.notificationMessages` across all active accounts and posts
/// native `UNUserNotificationCenter` banners whenever the app is not foreground-active (or for
/// non-primary accounts while active), pairs them with `BGAppRefreshTask` periodic polling and
/// a silent mixed-audio 24/7 Keep-Alive mode (without pausing music or showing Online presence).
final class MTSideloadPushManager: @unchecked Sendable {
    static let shared = MTSideloadPushManager()

    private struct DeliveredKey: Hashable {
        let accountId: AccountRecordId
        let messageId: MessageId
    }

    private weak var sharedApplicationContext: SharedApplicationContext?
    private var refreshTaskId: String?
    private var isBound: Bool = false

    private var inForeground: Bool = true
    private var telegramHasActiveAudioSession: Bool = false
    private var primaryAccountId: AccountRecordId?
    private var activeAccounts: [(AccountRecordId, AccountContext)] = []
    private var accountDisplayNames: [AccountRecordId: String] = [:]
    private var inAppNotificationSettings: InAppNotificationSettings = InAppNotificationSettings.defaultSettings

    private var inForegroundDisposable: Disposable?
    private var hasActiveAudioSessionDisposable: Disposable?
    private var settingsDisposable: Disposable?
    private var inAppSettingsDisposable: Disposable?
    private var activeAccountsDisposable: Disposable?

    private var accountNotificationDisposables: [AccountRecordId: Disposable] = [:]
    private var accountPeerDisposables: [AccountRecordId: Disposable] = [:]

    private var deliveredKeys = Set<DeliveredKey>()
    private var deliveredOrder: [DeliveredKey] = []
    private let maxDeliveredHistory = 512

    private var silentAudioPlayer: AVAudioPlayer?
    private var audioInterruptionObserver: NSObjectProtocol?
    private var mediaResetObserver: NSObjectProtocol?
    private var appRefreshFallbackTimer: SwiftSignalKit.Timer?
    private var backgroundHeartbeatTimer: SwiftSignalKit.Timer?

    private init() {
    }

    deinit {
        self.inForegroundDisposable?.dispose()
        self.hasActiveAudioSessionDisposable?.dispose()
        self.settingsDisposable?.dispose()
        self.inAppSettingsDisposable?.dispose()
        self.activeAccountsDisposable?.dispose()
        for (_, disposable) in self.accountNotificationDisposables {
            disposable.dispose()
        }
        for (_, disposable) in self.accountPeerDisposables {
            disposable.dispose()
        }
        if let audioInterruptionObserver = self.audioInterruptionObserver {
            NotificationCenter.default.removeObserver(audioInterruptionObserver)
        }
        if let mediaResetObserver = self.mediaResetObserver {
            NotificationCenter.default.removeObserver(mediaResetObserver)
        }
        self.backgroundHeartbeatTimer?.invalidate()
        self.silentAudioPlayer?.stop()
    }

    // MARK: - Registration & Lifecycle

    private static func resolveRefreshTaskId(baseAppBundleId: String) -> String {
        if let permitted = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String],
           let exactMatch = permitted.first(where: { $0 == "\(baseAppBundleId).refresh" }) ?? permitted.first(where: { $0.hasSuffix(".refresh") }) {
            return exactMatch
        }
        return "\(baseAppBundleId).refresh"
    }

    func registerBackgroundTasks(baseAppBundleId: String) {
        let taskId = MTSideloadPushManager.resolveRefreshTaskId(baseAppBundleId: baseAppBundleId)
        self.refreshTaskId = taskId
        if #available(iOS 13.0, *) {
            BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: DispatchQueue.main) { task in
                MTSideloadPushManager.shared.handleAppRefreshTask(task)
            }
        }
    }

    func bind(
        sharedApplicationContext: SharedApplicationContext,
        baseAppBundleId: String,
        inForeground: Signal<Bool, NoError>,
        hasActiveAudioSession: Signal<Bool, NoError>
    ) {
        assert(Queue.mainQueue().isCurrent())

        self.sharedApplicationContext = sharedApplicationContext
        if self.refreshTaskId == nil {
            self.refreshTaskId = MTSideloadPushManager.resolveRefreshTaskId(baseAppBundleId: baseAppBundleId)
        }

        if self.isBound {
            return
        }
        self.isBound = true

        self.inForegroundDisposable?.dispose()
        self.inForegroundDisposable = (inForeground
        |> deliverOnMainQueue).startStrict(next: { [weak self] value in
            guard let self else {
                return
            }
            self.inForeground = value
            self.updateKeepAliveState()
        })

        self.hasActiveAudioSessionDisposable?.dispose()
        self.hasActiveAudioSessionDisposable = (hasActiveAudioSession
        |> deliverOnMainQueue).startStrict(next: { [weak self] value in
            guard let self else {
                return
            }
            self.telegramHasActiveAudioSession = value
            self.updateKeepAliveState()
        })

        self.settingsDisposable?.dispose()
        self.settingsDisposable = (combineLatest(
            queue: .mainQueue(),
            MTExtrasSettings.sideloadBackgroundPush.signal |> deliverOnMainQueue,
            MTExtrasSettings.sideloadKeepAlive.signal |> deliverOnMainQueue
        )).startStrict(next: { [weak self] backgroundPushEnabled, _ in
            guard let self else {
                return
            }
            self.updateKeepAliveState()
            if backgroundPushEnabled {
                self.ensureNotificationAuthorizationIfNeeded()
                self.scheduleNextAppRefreshIfNeeded()
            }
        })

        self.inAppSettingsDisposable?.dispose()
        self.inAppSettingsDisposable = (sharedApplicationContext.sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.inAppNotificationSettings])
        |> deliverOnMainQueue).startStrict(next: { [weak self] sharedData in
            guard let self else {
                return
            }
            if let settings = sharedData.entries[ApplicationSpecificSharedDataKeys.inAppNotificationSettings]?.get(InAppNotificationSettings.self) {
                self.inAppNotificationSettings = settings
            }
        })

        self.activeAccountsDisposable?.dispose()
        self.activeAccountsDisposable = (sharedApplicationContext.sharedContext.activeAccountContexts
        |> deliverOnMainQueue).startStrict(next: { [weak self] primary, accounts, _ in
            guard let self else {
                return
            }
            self.primaryAccountId = primary?.account.id
            self.activeAccounts = accounts.map { ($0.0, $0.1) }
            self.reconcileAccountSubscriptions()
            self.updateKeepAliveState()
        })

        if self.audioInterruptionObserver == nil {
            self.audioInterruptionObserver = NotificationCenter.default.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let userInfo = notification.userInfo,
                      let rawType = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                      let type = AVAudioSession.InterruptionType(rawValue: rawType) else {
                    return
                }
                if case .ended = type {
                    Queue.mainQueue().async {
                        self?.updateKeepAliveState()
                    }
                }
            }
        }
        if self.mediaResetObserver == nil {
            self.mediaResetObserver = NotificationCenter.default.addObserver(
                forName: AVAudioSession.mediaServicesWereResetNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Queue.mainQueue().async {
                    guard let self else { return }
                    self.silentAudioPlayer = nil
                    self.updateKeepAliveState()
                }
            }
        }
    }

    func handleWillResignActive() {
        if !Queue.mainQueue().isCurrent() {
            Queue.mainQueue().async { [weak self] in
                self?.handleWillResignActive()
            }
            return
        }
        if MTExtrasSettings.sideloadBackgroundPush.value && MTExtrasSettings.sideloadKeepAlive.value && !self.telegramHasActiveAudioSession {
            self.startSilentAudioIfNeeded()
        }
    }

    func handleDidEnterBackground() {
        if !Queue.mainQueue().isCurrent() {
            Queue.mainQueue().async { [weak self] in
                self?.handleDidEnterBackground()
            }
            return
        }
        self.inForeground = false
        self.updateKeepAliveState()

        if MTExtrasSettings.sideloadBackgroundPush.value {
            self.scheduleNextAppRefreshIfNeeded()
            self.sharedApplicationContext?.wakeupManager.allowBackgroundTimeExtension(timeout: 25.0, extendNow: true)
            self.beginPollingAllAccounts()
        }
    }

    func handleWillEnterForeground() {
        if !Queue.mainQueue().isCurrent() {
            Queue.mainQueue().async { [weak self] in
                self?.handleWillEnterForeground()
            }
            return
        }
        self.inForeground = true
        self.updateKeepAliveState()
    }

    // MARK: - Notification Authorization & BGAppRefreshTask

    private func ensureNotificationAuthorizationIfNeeded() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            if settings.authorizationStatus == .notDetermined {
                center.requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in }
            }
        }
    }

    private func scheduleNextAppRefreshIfNeeded() {
        guard #available(iOS 13.0, *) else {
            return
        }
        guard let refreshTaskId = self.refreshTaskId, MTExtrasSettings.sideloadBackgroundPush.value else {
            return
        }
        BGTaskScheduler.shared.getPendingTaskRequests { tasks in
            if tasks.contains(where: { $0.identifier == refreshTaskId }) {
                return
            }
            let request = BGAppRefreshTaskRequest(identifier: refreshTaskId)
            request.earliestBeginDate = Date(timeIntervalSinceNow: 10.0 * 60.0)
            do {
                try BGTaskScheduler.shared.submit(request)
            } catch let error {
                Logger.shared.log("SideloadPush", "Error submitting BGAppRefreshTask: \(error)")
            }
        }
    }

    private func handleAppRefreshTask(_ task: BGTask) {
        assert(Thread.isMainThread)
        self.scheduleNextAppRefreshIfNeeded()

        let finished = Atomic<Bool>(value: false)
        let finish: (Bool) -> Void = { [weak self] success in
            let alreadyFinished = finished.swap(true)
            if !alreadyFinished {
                Queue.mainQueue().async {
                    self?.appRefreshFallbackTimer?.invalidate()
                    self?.appRefreshFallbackTimer = nil
                }
                task.setTaskCompleted(success: success)
            }
        }

        task.expirationHandler = {
            finish(false)
        }

        guard MTExtrasSettings.sideloadBackgroundPush.value, let sharedApplicationContext = self.sharedApplicationContext else {
            finish(true)
            return
        }

        self.appRefreshFallbackTimer?.invalidate()
        let fallbackTimer = SwiftSignalKit.Timer(timeout: 22.0, repeat: false, completion: {
            finish(true)
        }, queue: Queue.mainQueue())
        self.appRefreshFallbackTimer = fallbackTimer
        fallbackTimer.start()

        sharedApplicationContext.wakeupManager.replaceCurrentExtensionWithExternalTime(completion: {
            finish(true)
        }, timeout: 25.0)
        self.beginPollingAllAccounts()
    }

    private func beginPollingAllAccounts() {
        guard let sharedApplicationContext = self.sharedApplicationContext else {
            return
        }
        for (_, context) in self.activeAccounts {
            sharedApplicationContext.notificationManager.beginPollingState(account: context.account)
        }
    }

    // MARK: - Silent Mixed-Audio Keep-Alive

    private func updateKeepAliveState() {
        if !Queue.mainQueue().isCurrent() {
            Queue.mainQueue().async { [weak self] in
                self?.updateKeepAliveState()
            }
            return
        }

        let shouldKeepAlive = !self.inForeground
            && MTExtrasSettings.sideloadBackgroundPush.value
            && MTExtrasSettings.sideloadKeepAlive.value

        self.sharedApplicationContext?.wakeupManager.setMTSideloadKeepAliveActive(shouldKeepAlive)

        let shouldPlaySilentAudio = shouldKeepAlive && !self.telegramHasActiveAudioSession
        if shouldPlaySilentAudio {
            self.startSilentAudioIfNeeded()
        } else {
            self.stopSilentAudio()
        }

        if shouldKeepAlive {
            if self.backgroundHeartbeatTimer == nil {
                let timer = SwiftSignalKit.Timer(timeout: 85.0, repeat: true, completion: { [weak self] in
                    self?.beginPollingAllAccounts()
                }, queue: Queue.mainQueue())
                self.backgroundHeartbeatTimer = timer
                timer.start()
            }
        } else {
            self.backgroundHeartbeatTimer?.invalidate()
            self.backgroundHeartbeatTimer = nil
        }
    }

    private func startSilentAudioIfNeeded() {
        if let player = self.silentAudioPlayer, player.isPlaying {
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            let player: AVAudioPlayer
            if let existing = self.silentAudioPlayer {
                player = existing
            } else {
                player = try AVAudioPlayer(data: MTSideloadPushManager.makeSilentWavData(), fileTypeHint: AVFileType.wav.rawValue)
                player.numberOfLoops = -1
                player.volume = 0.0
                self.silentAudioPlayer = player
            }
            if !player.isPlaying {
                player.prepareToPlay()
                player.play()
            }
        } catch let error {
            Logger.shared.log("SideloadPush", "Failed to start silent audio keep-alive: \(error)")
        }
    }

    private func stopSilentAudio() {
        if let player = self.silentAudioPlayer {
            if player.isPlaying {
                player.stop()
            }
            self.silentAudioPlayer = nil
            if !self.telegramHasActiveAudioSession {
                try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
            }
        }
    }

    private static func makeSilentWavData() -> Data {
        let sampleRate: UInt32 = 8000
        let channels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let sampleCount: UInt32 = sampleRate
        let dataSize: UInt32 = sampleCount * UInt32(channels) * UInt32(bitsPerSample / 8)
        let riffSize: UInt32 = 36 + dataSize
        let byteRate: UInt32 = sampleRate * UInt32(channels) * UInt32(bitsPerSample / 8)
        let blockAlign: UInt16 = channels * (bitsPerSample / 8)

        var data = Data(capacity: Int(44 + dataSize))
        func appendLE(_ value: UInt32) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        func appendLE(_ value: UInt16) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        data.append(contentsOf: [0x52, 0x49, 0x46, 0x46])
        appendLE(riffSize)
        data.append(contentsOf: [0x57, 0x41, 0x56, 0x45])
        data.append(contentsOf: [0x66, 0x6D, 0x74, 0x20])
        appendLE(UInt32(16))
        appendLE(UInt16(1))
        appendLE(channels)
        appendLE(sampleRate)
        appendLE(byteRate)
        appendLE(blockAlign)
        appendLE(bitsPerSample)
        data.append(contentsOf: [0x64, 0x61, 0x74, 0x61])
        appendLE(dataSize)
        data.append(Data(count: Int(dataSize)))
        return data
    }

    // MARK: - Account Subscriptions & Local Notification Formatting

    private func reconcileAccountSubscriptions() {
        let activeIds = Set(self.activeAccounts.map(\.0))

        for (accountId, disposable) in self.accountNotificationDisposables where !activeIds.contains(accountId) {
            disposable.dispose()
            self.accountNotificationDisposables.removeValue(forKey: accountId)
        }
        for (accountId, disposable) in self.accountPeerDisposables where !activeIds.contains(accountId) {
            disposable.dispose()
            self.accountPeerDisposables.removeValue(forKey: accountId)
            self.accountDisplayNames.removeValue(forKey: accountId)
        }

        for (accountId, context) in self.activeAccounts {
            if self.accountPeerDisposables[accountId] == nil {
                let peerDisposable = (context.engine.data.subscribe(
                    TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId)
                )
                |> deliverOnMainQueue).startStrict(next: { [weak self, weak context] peer in
                    guard let self, let context else {
                        return
                    }
                    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                    if let peer {
                        self.accountDisplayNames[accountId] = peer.displayTitle(
                            strings: presentationData.strings,
                            displayOrder: presentationData.nameDisplayOrder
                        )
                    }
                })
                self.accountPeerDisposables[accountId] = peerDisposable
            }

            if self.accountNotificationDisposables[accountId] == nil {
                let notificationDisposable = (context.account.stateManager.notificationMessages
                |> deliverOn(Queue.mainQueue())).startStrict(next: { [weak self, weak context] messageList in
                    guard let self, let context, !messageList.isEmpty else {
                        return
                    }
                    self.handleIncomingMessages(messageList, context: context)
                })
                self.accountNotificationDisposables[accountId] = notificationDisposable
            }
        }
    }

    private func handleIncomingMessages(
        _ messageList: [([Message], PeerGroupId, Bool, MessageHistoryThreadData?)],
        context: AccountContext
    ) {
        assert(Queue.mainQueue().isCurrent())
        guard MTExtrasSettings.sideloadBackgroundPush.value else {
            return
        }

        let isPrimary = (self.primaryAccountId == context.account.id)
        if isPrimary && UIApplication.shared.applicationState == .active {
            return
        }

        if let appLockContext = context.sharedContext.appLockContext as? AppLockContextImpl {
            let _ = (appLockContext.isCurrentlyLocked
            |> take(1)
            |> deliverOnMainQueue).start(next: { [weak self, weak context] locked in
                guard let self, let context else {
                    return
                }
                self.postNotifications(messageList, context: context, locked: locked)
            })
        } else {
            self.postNotifications(messageList, context: context, locked: false)
        }
    }

    private func postNotifications(
        _ messageList: [([Message], PeerGroupId, Bool, MessageHistoryThreadData?)],
        context: AccountContext,
        locked: Bool
    ) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let strings = presentationData.strings
        let nameOrder = presentationData.nameDisplayOrder
        let contentSettings = context.currentContentSettings.with { $0 }
        let settings = self.inAppNotificationSettings
        let center = UNUserNotificationCenter.current()

        for (messages, _, notify, threadData) in messageList {
            guard notify, let message = messages.last ?? messages.first else {
                continue
            }
            if !message.flags.contains(.Incoming) && !message.flags.contains(.WasScheduled) {
                continue
            }
            if message.id.peerId == context.account.peerId && !message.flags.contains(.WasScheduled) {
                continue
            }
            if !self.markDeliveredIfNew(accountId: context.account.id, messageId: message.id) {
                continue
            }

            let mtMode = MTNotificationFilter.inAppDecision(message: message, accountId: context.account.id)
            if mtMode == .disabled {
                continue
            }

            let isChatMuted = message.attributes.contains { attribute in
                if let attribute = attribute as? NotificationInfoMessageAttribute {
                    return attribute.flags.contains(.muted)
                }
                return false
            }
            if isChatMuted {
                continue
            }

            if let forwardInfo = message.forwardInfo, forwardInfo.flags.contains(.isImported) {
                continue
            }

            var skipAction = false
            for media in message.media {
                if let action = media as? TelegramMediaAction {
                    switch action.action {
                    case .messageAutoremoveTimeoutUpdated, .conferenceCall:
                        skipAction = true
                    default:
                        break
                    }
                }
            }
            if skipAction {
                continue
            }

            if message.restrictionReason(platform: "ios", contentSettings: contentSettings) != nil {
                continue
            }
            if let chatPeer = message.peers[message.id.peerId],
               EnginePeer(chatPeer).restrictionText(platform: "ios", contentSettings: contentSettings) != nil {
                continue
            }

            let peerKey = message.id.peerId.mtKey
            let accMt = context.account.id.mt
            let isIndividuallyProtectedPeer = (MTSecuritySharedSettings.chatLockEnabled.value && MTSecuritySharedSettings.chatLockPeers.value(for: accMt).contains(peerKey))
                || MTSecuritySharedSettings.secretFolderPeers.value(for: accMt).contains(peerKey)
            let hidePreview = isIndividuallyProtectedPeer || !settings.displayPreviews
            let hideName = (locked && !settings.displayNameOnLockscreen) || isIndividuallyProtectedPeer

            let content = UNMutableNotificationContent()
            let mainPeer = messageMainPeer(EngineMessage(message))

            if hideName {
                content.title = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "MediaTok"
            } else {
                let peerTitle = mainPeer?.displayTitle(strings: strings, displayOrder: nameOrder) ?? "MediaTok"
                if let mainPeer, case let .channel(channel) = mainPeer, case .broadcast = channel.info {
                    content.title = peerTitle
                } else if let author = message.author, let mainPeer, author.id != mainPeer.id {
                    let authorTitle: String
                    if author.id == context.account.peerId {
                        authorTitle = strings.DialogList_You
                    } else {
                        authorTitle = EnginePeer(author).displayTitle(strings: strings, displayOrder: nameOrder)
                    }
                    if let threadData {
                        content.title = "\(peerTitle) -> \(threadData.info.title)"
                    } else {
                        content.title = peerTitle
                    }
                    content.subtitle = authorTitle
                } else if let threadData {
                    content.title = "\(threadData.info.title) (\(peerTitle))"
                } else {
                    content.title = peerTitle
                }

                if self.activeAccounts.count > 1 && !MTExtrasSettings.hideAccountInNotifications.value,
                   let accountName = self.accountDisplayNames[context.account.id],
                   !accountName.isEmpty {
                    if content.subtitle.isEmpty {
                        content.subtitle = "-> \(accountName)"
                    } else {
                        content.subtitle = "\(content.subtitle) · \(accountName)"
                    }
                }
            }

            if hidePreview {
                content.body = strings.Watch_MessageView_Title
            } else if message.id.peerId.namespace == Namespaces.Peer.SecretChat {
                content.body = strings.PUSH_ENCRYPTED_MESSAGE("").string
            } else {
                let (textString, _, isText) = descriptionStringForMessage(
                    contentSettings: contentSettings,
                    message: EngineMessage(message),
                    strings: strings,
                    nameDisplayOrder: nameOrder,
                    dateTimeFormat: presentationData.dateTimeFormat,
                    accountPeerId: context.account.peerId
                )
                let summaryText = textString.string.trimmingCharacters(in: .whitespacesAndNewlines)
                let rawMessageText = MTSideloadPushManager.maskHiddenSpoilers(in: message)
                let bodyText: String
                if !rawMessageText.isEmpty {
                    if !isText && !summaryText.isEmpty && !summaryText.contains(rawMessageText) {
                        bodyText = "\(summaryText): \(rawMessageText)"
                    } else if !summaryText.isEmpty && summaryText != rawMessageText && !message.media.isEmpty && !(message.media.first is TelegramMediaWebpage) {
                        bodyText = summaryText
                    } else {
                        bodyText = rawMessageText
                    }
                } else {
                    bodyText = summaryText
                }
                content.body = bodyText.isEmpty ? strings.Watch_MessageView_Title : bodyText
            }

            let playSound = (mtMode != .silent) && settings.playSounds
            content.sound = playSound ? .default : nil
            content.threadIdentifier = "mt_\(context.account.id.int64)_\(message.id.peerId.toInt64())"

            if hidePreview || hideName {
                content.categoryIdentifier = "unknown"
            } else if let mainPeer, case let .channel(channel) = mainPeer, case .broadcast = channel.info {
                content.categoryIdentifier = "c"
            } else if message.id.peerId.namespace == Namespaces.Peer.CloudUser {
                content.categoryIdentifier = "r"
            } else {
                content.categoryIdentifier = "gr"
            }

            var userInfo: [String: Any] = [
                "accountId": context.account.id.int64,
                "peerId": message.id.peerId.toInt64(),
                "messageId.namespace": message.id.namespace,
                "messageId.id": message.id.id,
                "msg_id": "\(message.id.id)",
                "mtLocalPush": true
            ]
            if let threadId = message.threadId {
                userInfo["threadId"] = threadId
            }
            switch message.id.peerId.namespace {
            case Namespaces.Peer.CloudUser:
                userInfo["from_id"] = "\(message.id.peerId.id._internalGetInt64Value())"
            case Namespaces.Peer.CloudGroup:
                userInfo["chat_id"] = "\(message.id.peerId.id._internalGetInt64Value())"
            case Namespaces.Peer.CloudChannel:
                userInfo["channel_id"] = "\(message.id.peerId.id._internalGetInt64Value())"
            default:
                break
            }
            content.userInfo = userInfo

            let identifier = "mt_msg_\(context.account.id.int64)_\(message.id.peerId.toInt64())_\(message.id.namespace)_\(message.id.id)"
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
            center.add(request) { error in
                if let error {
                    Logger.shared.log("SideloadPush", "UNUserNotificationCenter.add failed: \(error)")
                }
            }
        }
    }

    private static func maskHiddenSpoilers(in message: Message) -> String {
        let text = message.text
        if text.isEmpty || MTMessagesPolicy.revealsSpoilers {
            return text
        }
        guard let entities = message.textEntitiesAttribute?.entities, !entities.isEmpty else {
            return text
        }
        let spoilerRanges: [Range<Int>] = entities.compactMap { ent in
            if case .Spoiler = ent.type, ent.range.lowerBound >= 0, ent.range.upperBound > ent.range.lowerBound {
                return ent.range
            }
            return nil
        }
        if spoilerRanges.isEmpty {
            return text
        }
        let ns = NSMutableString(string: text)
        for r in spoilerRanges.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            let loc = r.lowerBound
            let len = r.upperBound - r.lowerBound
            if loc >= 0 && loc + len <= ns.length {
                let maskLen = max(3, min(12, len))
                ns.replaceCharacters(in: NSRange(location: loc, length: len), with: String(repeating: "░", count: maskLen))
            }
        }
        return ns as String
    }

    private func markDeliveredIfNew(accountId: AccountRecordId, messageId: MessageId) -> Bool {
        let key = DeliveredKey(accountId: accountId, messageId: messageId)
        if self.deliveredKeys.contains(key) {
            return false
        }
        self.deliveredKeys.insert(key)
        self.deliveredOrder.append(key)
        if self.deliveredOrder.count > self.maxDeliveredHistory {
            let overflow = self.deliveredOrder.count - self.maxDeliveredHistory
            for i in 0 ..< overflow {
                self.deliveredKeys.remove(self.deliveredOrder[i])
            }
            self.deliveredOrder.removeFirst(overflow)
        }
        return true
    }
}
