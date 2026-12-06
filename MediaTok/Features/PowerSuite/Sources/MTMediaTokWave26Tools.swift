import Foundation
import UIKit
import CoreText
import Network
import AVFoundation
import AudioToolbox
import CryptoKit
import Security
import UserNotifications
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import Display
import ItemListUI
import ContextUI
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings
import MTAppearance

// ============================================================================
// MediaTok Wave 26 — Block A: 15 Live Userbot, MTProto, Eternal AdminLog & Session Defense Tools
//   #1006 / #1007 / .giveaways  — Native TelegramMediaGiveaway Auto-Joiner (25–60s anti-flood,
//                                 Archive + Mute) & +1h Post-Giveaway Channel Cleaner
//   #1008 / .typewriter <текст> — Live Typewriter Animation (8–10 adaptive edits every 0.5s with ▌)
//   #1010 / .livemirror         — Auto-Mirror Donor Channel -> Own Channel (noforwards bypass,
//                                 @foreign_tag replacement & ad stop-word filter)
//   #1014 / .hidetag @u <текст> — Invisible Mention Ping via TextMention on U+2060 Word Joiner
//   #1015 / .purge [N]          — Batch Message Range Deleter (from replied message to bottom or
//                                 last N messages in chunks of 100)
//   #1017 / .editlast / .e      — Instant Last Outgoing Message Editor from Chat Input Bar
//   #1034 / .cleanaccs          — Deleted Account ("Собачки" / isDeleted) Scanner & Checkbox Cleaner
//   #1036 / .vip                — VIP Author Highlighting (MTMessageDecorationHooks badge + status + isVipPeer)
//   #1038 / .readpush           — Local UNUserNotificationCenter Push on maxOutgoingReadId Advance
//   #1039 / .phantom            — Phantom Typing / Voice Recording Sniffer (12s silent timeout log)
//   #1727 / .adminlog           — Eternal On-Disk Channel Moderator Log (survives Telegram 48h limit)
//   #1749 / .lockdown           — Multi-Account 777000 Login Attack Watchdog + Active Session Lockdown
//   #1776 / .invitecheck        — Bait Join-Request Link Guard (checkInviteBeforeJoin / isRequest)
//   #1780 / .killbio            — Emergency Biometrics Kill Switch + 5× Volume-Down Hardware Gesture
// ============================================================================

private final class MTWave26Box<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T

    init(_ value: T) {
        self.value = value
    }

    func withLock<R>(_ body: (inout T) -> R) -> R {
        self.lock.lock()
        defer { self.lock.unlock() }
        return body(&self.value)
    }
}

// MARK: - Persistent Models

public struct MTLiveMirrorPair: Codable, Equatable {
    public var sourcePeerId: Int64
    public var targetPeerId: Int64
    public var sourceTitle: String
    public var targetTitle: String
    public var lastMirroredMsgId: Int32

    private enum CodingKeys: String, CodingKey {
        case sourcePeerId
        case targetPeerId
        case sourceTitle
        case targetTitle
        case lastMirroredMsgId
    }

    public init(
        sourcePeerId: Int64,
        targetPeerId: Int64,
        sourceTitle: String,
        targetTitle: String,
        lastMirroredMsgId: Int32
    ) {
        self.sourcePeerId = sourcePeerId
        self.targetPeerId = targetPeerId
        self.sourceTitle = sourceTitle
        self.targetTitle = targetTitle
        self.lastMirroredMsgId = lastMirroredMsgId
    }
}

public struct MTGiveawayJoinedRecord: Codable, Equatable {
    public var channelPeerId: Int64
    public var channelTitle: String
    public var joinedAt: Int
    public var untilDate: Int
    public var wasAlreadyMember: Bool
    public var cleanedUp: Bool

    private enum CodingKeys: String, CodingKey {
        case channelPeerId
        case channelTitle
        case joinedAt
        case untilDate
        case wasAlreadyMember
        case cleanedUp
    }
}

public struct MTPhantomTypingEntry: Codable, Equatable {
    public let id: String
    public let peerId: Int64
    public let peerTitle: String
    public let activityLabel: String
    public let durationSeconds: Int
    public let startedUnix: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case peerId
        case peerTitle
        case activityLabel
        case durationSeconds
        case startedUnix
    }
}

public struct MTEternalAdminLogEntry: Codable, Equatable {
    public let eventId: Int64
    public let date: Int32
    public let adminPeerId: Int64
    public let adminName: String
    public let kind: String
    public let summary: String
    public let deletedText: String?
    public let previousText: String?

    private enum CodingKeys: String, CodingKey {
        case eventId
        case date
        case adminPeerId
        case adminName
        case kind
        case summary
        case deletedText
        case previousText
    }
}

public struct MTSessionLockdownLogEntry: Codable, Equatable {
    public let timestamp: Int
    public let accountLabel: String
    public let deviceSummary: String
    public let ipAndRegion: String

    private enum CodingKeys: String, CodingKey {
        case timestamp
        case accountLabel
        case deviceSummary
        case ipAndRegion
    }
}

public struct MTBuiltInProxyNode: Codable, Equatable {
    public let host: String
    public let port: Int32
    public let secretHex: String?
    public let username: String?
    public let password: String?
    public let label: String
    public var pingMs: Int?

    private enum CodingKeys: String, CodingKey {
        case host
        case port
        case secretHex
        case username
        case password
        case label
        case pingMs
    }

    public init(
        host: String,
        port: Int32,
        secretHex: String? = nil,
        username: String? = nil,
        password: String? = nil,
        label: String = "MTProto",
        pingMs: Int? = nil
    ) {
        self.host = host
        self.port = port
        self.secretHex = secretHex
        self.username = username
        self.password = password
        self.label = label
        self.pingMs = pingMs
    }

    public var isMtProto: Bool {
        return !(self.secretHex ?? "").isEmpty
    }

    public var tgLink: String {
        var comps = URLComponents()
        comps.scheme = "tg"
        if let secret = self.secretHex, !secret.isEmpty {
            comps.host = "proxy"
            comps.queryItems = [
                URLQueryItem(name: "server", value: self.host),
                URLQueryItem(name: "port", value: "\(self.port)"),
                URLQueryItem(name: "secret", value: secret)
            ]
            return comps.url?.absoluteString ?? ""
        }
        comps.host = "socks"
        var items: [URLQueryItem] = [
            URLQueryItem(name: "server", value: self.host),
            URLQueryItem(name: "port", value: "\(self.port)")
        ]
        if let u = self.username, !u.isEmpty {
            items.append(URLQueryItem(name: "user", value: u))
        }
        if let p = self.password, !p.isEmpty {
            items.append(URLQueryItem(name: "pass", value: p))
        }
        comps.queryItems = items
        return comps.url?.absoluteString ?? ""
    }
}

public struct MTWave26Config: Codable, Equatable {
    public var giveawayAutoJoinEnabled: Bool
    public var giveawayAutoCleanupEnabled: Bool
    public var giveawayCountryCode: String
    public var liveMirrorEnabled: Bool
    public var liveMirrorPairs: [MTLiveMirrorPair]
    public var liveMirrorReplaceTag: String
    public var liveMirrorStopWords: [String]
    public var vipPeerIds: [Int64]
    public var readPushPeerIds: [Int64]
    public var phantomTypingEnabled: Bool
    public var autoSyncAdminLogPeerIds: [Int64]
    public var loginAttackWatchdogEnabled: Bool
    public var sessionLockdownActive: Bool
    public var lockdownFreshWindowSeconds: Int
    public var lockdownWhitelist: [String]
    public var lockdownPausedUntilUnix: Int
    public var lockdownEnabledAtUnix: Int
    public var inviteBaitGuardEnabled: Bool
    public var volumeKillBioEnabled: Bool
    public var masterPasswordSha256: String

    private enum CodingKeys: String, CodingKey {
        case giveawayAutoJoinEnabled
        case giveawayAutoCleanupEnabled
        case giveawayCountryCode
        case liveMirrorEnabled
        case liveMirrorPairs
        case liveMirrorReplaceTag
        case liveMirrorStopWords
        case vipPeerIds
        case readPushPeerIds
        case phantomTypingEnabled
        case autoSyncAdminLogPeerIds
        case loginAttackWatchdogEnabled
        case sessionLockdownActive
        case lockdownFreshWindowSeconds
        case lockdownWhitelist
        case lockdownPausedUntilUnix
        case lockdownEnabledAtUnix
        case inviteBaitGuardEnabled
        case volumeKillBioEnabled
        case masterPasswordSha256
    }

    public init(
        giveawayAutoJoinEnabled: Bool,
        giveawayAutoCleanupEnabled: Bool,
        giveawayCountryCode: String,
        liveMirrorEnabled: Bool,
        liveMirrorPairs: [MTLiveMirrorPair],
        liveMirrorReplaceTag: String,
        liveMirrorStopWords: [String],
        vipPeerIds: [Int64],
        readPushPeerIds: [Int64],
        phantomTypingEnabled: Bool,
        autoSyncAdminLogPeerIds: [Int64],
        loginAttackWatchdogEnabled: Bool,
        sessionLockdownActive: Bool,
        lockdownFreshWindowSeconds: Int,
        lockdownWhitelist: [String] = ["MediaTok"],
        lockdownPausedUntilUnix: Int = 0,
        lockdownEnabledAtUnix: Int = 0,
        inviteBaitGuardEnabled: Bool,
        volumeKillBioEnabled: Bool,
        masterPasswordSha256: String
    ) {
        self.giveawayAutoJoinEnabled = giveawayAutoJoinEnabled
        self.giveawayAutoCleanupEnabled = giveawayAutoCleanupEnabled
        self.giveawayCountryCode = giveawayCountryCode
        self.liveMirrorEnabled = liveMirrorEnabled
        self.liveMirrorPairs = liveMirrorPairs
        self.liveMirrorReplaceTag = liveMirrorReplaceTag
        self.liveMirrorStopWords = liveMirrorStopWords
        self.vipPeerIds = vipPeerIds
        self.readPushPeerIds = readPushPeerIds
        self.phantomTypingEnabled = phantomTypingEnabled
        self.autoSyncAdminLogPeerIds = autoSyncAdminLogPeerIds
        self.loginAttackWatchdogEnabled = loginAttackWatchdogEnabled
        self.sessionLockdownActive = sessionLockdownActive
        self.lockdownFreshWindowSeconds = lockdownFreshWindowSeconds
        self.lockdownWhitelist = lockdownWhitelist
        self.lockdownPausedUntilUnix = lockdownPausedUntilUnix
        self.lockdownEnabledAtUnix = lockdownEnabledAtUnix
        self.inviteBaitGuardEnabled = inviteBaitGuardEnabled
        self.volumeKillBioEnabled = volumeKillBioEnabled
        self.masterPasswordSha256 = masterPasswordSha256
    }

    public init(from decoder: Decoder) throws {
        let d = MTWave26Config.default
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.giveawayAutoJoinEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .giveawayAutoJoinEnabled)) ?? d.giveawayAutoJoinEnabled
        self.giveawayAutoCleanupEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .giveawayAutoCleanupEnabled)) ?? d.giveawayAutoCleanupEnabled
        self.giveawayCountryCode = (try? c.decodeIfPresent(String.self, forKey: .giveawayCountryCode)) ?? d.giveawayCountryCode
        self.liveMirrorEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .liveMirrorEnabled)) ?? d.liveMirrorEnabled
        self.liveMirrorPairs = (try? c.decodeIfPresent([MTLiveMirrorPair].self, forKey: .liveMirrorPairs)) ?? d.liveMirrorPairs
        self.liveMirrorReplaceTag = (try? c.decodeIfPresent(String.self, forKey: .liveMirrorReplaceTag)) ?? d.liveMirrorReplaceTag
        self.liveMirrorStopWords = (try? c.decodeIfPresent([String].self, forKey: .liveMirrorStopWords)) ?? d.liveMirrorStopWords
        self.vipPeerIds = (try? c.decodeIfPresent([Int64].self, forKey: .vipPeerIds)) ?? d.vipPeerIds
        self.readPushPeerIds = (try? c.decodeIfPresent([Int64].self, forKey: .readPushPeerIds)) ?? d.readPushPeerIds
        self.phantomTypingEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .phantomTypingEnabled)) ?? d.phantomTypingEnabled
        self.autoSyncAdminLogPeerIds = (try? c.decodeIfPresent([Int64].self, forKey: .autoSyncAdminLogPeerIds)) ?? d.autoSyncAdminLogPeerIds
        self.loginAttackWatchdogEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .loginAttackWatchdogEnabled)) ?? d.loginAttackWatchdogEnabled
        self.sessionLockdownActive = (try? c.decodeIfPresent(Bool.self, forKey: .sessionLockdownActive)) ?? d.sessionLockdownActive
        self.lockdownFreshWindowSeconds = (try? c.decodeIfPresent(Int.self, forKey: .lockdownFreshWindowSeconds)) ?? d.lockdownFreshWindowSeconds
        self.lockdownWhitelist = (try? c.decodeIfPresent([String].self, forKey: .lockdownWhitelist)) ?? ["MediaTok"]
        self.lockdownPausedUntilUnix = (try? c.decodeIfPresent(Int.self, forKey: .lockdownPausedUntilUnix)) ?? 0
        self.lockdownEnabledAtUnix = (try? c.decodeIfPresent(Int.self, forKey: .lockdownEnabledAtUnix)) ?? 0
        self.inviteBaitGuardEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .inviteBaitGuardEnabled)) ?? d.inviteBaitGuardEnabled
        self.volumeKillBioEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .volumeKillBioEnabled)) ?? d.volumeKillBioEnabled
        self.masterPasswordSha256 = (try? c.decodeIfPresent(String.self, forKey: .masterPasswordSha256)) ?? d.masterPasswordSha256
    }

    public static var `default`: MTWave26Config {
        let localeId = Locale.current.identifier
        let parts = localeId.split(whereSeparator: { $0 == "_" || $0 == "-" }).map(String.init)
        let guessedCountry = (parts.count >= 2 && parts[1].count == 2) ? parts[1].uppercased() : "RU"
        return MTWave26Config(
            giveawayAutoJoinEnabled: false,
            giveawayAutoCleanupEnabled: true,
            giveawayCountryCode: guessedCountry,
            liveMirrorEnabled: false,
            liveMirrorPairs: [],
            liveMirrorReplaceTag: "",
            liveMirrorStopWords: ["#реклама", "erid:", "партнёрский материал", "ставки", "казино", "1win"],
            vipPeerIds: [],
            readPushPeerIds: [],
            phantomTypingEnabled: false,
            autoSyncAdminLogPeerIds: [],
            loginAttackWatchdogEnabled: true,
            sessionLockdownActive: false,
            lockdownFreshWindowSeconds: 86400,
            lockdownWhitelist: ["MediaTok"],
            lockdownPausedUntilUnix: 0,
            lockdownEnabledAtUnix: 0,
            inviteBaitGuardEnabled: true,
            volumeKillBioEnabled: false,
            masterPasswordSha256: ""
        )
    }
}

// Wire-compatible mirror for Telegram's shared PreferencesEntry at applicationSpecificSharedDataKey(1)
// (`PresentationPasscodeSettings`), allowing MTAppearance to turn off `enableBiometrics` ("s" = 0)
// directly inside AccountManager without adding extra module dependencies.
private struct MTPasscodePreferencesMirror: Codable, Equatable {
    var enableBiometricsInt: Int32
    var autolockTimeout: Int32?
    var biometricsDomainState: Data?
    var shareBiometricsDomainState: Data?

    private enum CodingKeys: String, CodingKey {
        case enableBiometricsInt = "s"
        case autolockTimeout = "al"
        case biometricsDomainState = "ds"
        case shareBiometricsDomainState = "sds"
    }
}

// MARK: - #1780 Hardware Volume-Down 5-Press KVO Monitor

private final class MTVolumeKillBioMonitor: NSObject, @unchecked Sendable {
    private let lock = NSLock()
    private var observation: NSKeyValueObservation?
    private var pressTimestamps: [TimeInterval] = []
    private var desiredEnabled: Bool = false
    private var isArmed: Bool = false

    func update(enabled: Bool) {
        self.lock.lock()
        self.desiredEnabled = enabled
        let already = self.isArmed
        if !enabled {
            let oldObs = self.observation
            self.observation = nil
            self.isArmed = false
            self.pressTimestamps.removeAll()
            self.lock.unlock()
            oldObs?.invalidate()
            return
        }
        if already {
            self.lock.unlock()
            return
        }
        self.lock.unlock()

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let shouldArm = self.desiredEnabled && !self.isArmed
            self.lock.unlock()
            guard shouldArm else { return }

            let session = AVAudioSession.sharedInstance()
            let _ = try? session.setCategory(.ambient, options: [.mixWithOthers])
            let _ = try? session.setActive(true)
            let obs = session.observe(\.outputVolume, options: [.old, .new]) { [weak self] _, change in
                guard let self else { return }
                guard let oldVal = change.oldValue, let newVal = change.newValue else { return }
                if newVal < oldVal - 0.001 || (newVal <= 0.001 && oldVal <= 0.001) {
                    self.recordVolumeDownPress()
                }
            }
            var staleObs: NSKeyValueObservation?
            self.lock.lock()
            if self.desiredEnabled {
                staleObs = self.observation
                self.observation = obs
                self.isArmed = true
                self.pressTimestamps.removeAll()
            } else {
                staleObs = obs
            }
            self.lock.unlock()
            staleObs?.invalidate()
        }
    }

    private func recordVolumeDownPress() {
        let now = ProcessInfo.processInfo.systemUptime
        var shouldTrigger = false
        self.lock.lock()
        self.pressTimestamps.append(now)
        self.pressTimestamps.removeAll { now - $0 > 3.2 }
        if self.pressTimestamps.count >= 5 {
            self.pressTimestamps.removeAll()
            shouldTrigger = true
        }
        self.lock.unlock()

        if shouldTrigger {
            DispatchQueue.main.async {
                MTMediaTokWave26Tools.triggerEmergencyKillBiometrics(
                    context: nil,
                    reason: "Жест 5× Громкость Вниз (#1780): FaceID отключён, требуется мастер-пароль"
                )
            }
        }
    }
}

// MARK: - Main Public Namespace

public enum MTMediaTokWave26Tools {
    private static let configKey = "mediatok.wave26.config.v1"
    private static let giveawaysKey = "mediatok.wave26.giveaways.v1"
    private static let phantomLogKey = "mediatok.wave26.phantom_log.v1"
    private static let lockdownLogKey = "mediatok.wave26.lockdown_log.v1"
    private static let cachedProxiesKey = "mediatok.wave26.cached_proxies.v1"
    private static let bioKillStateFallbackKey = "mediatok.wave26.biokill_locked.v1"
    private static let bioKillKeychainService = "org.mediatok.wave26.biokill"
    private static let bioKillKeychainAccount = "locked_flag"

    private struct ActiveTypingTracker {
        var chatPeerId: PeerId
        var actorPeerId: PeerId
        var kindLabel: String
        var startedAt: TimeInterval
        var lastSeenAt: TimeInterval
        var verificationScheduled: Bool
    }

    private struct PendingGiveawayJoin {
        var channelPeerId: PeerId
        var untilDate: Int32
        var sourceMsgId: MessageId
    }

    private struct RuntimeState {
        var cachedConfig: MTWave26Config = .default
        var vipPeerSet: Set<Int64> = []
        var cachedVipBadge: UIImage?
        weak var lastContext: AccountContext?
        var pendingDonorPeerId: PeerId?
        var pendingDonorTitle: String = ""
        var workerTimer: DispatchSourceTimer?
        var workerTimerInterval: TimeInterval = 0
        var seenGiveawayMsgIds: Set<MessageId> = []
        var giveawayQueue: [PendingGiveawayJoin] = []
        var inFlightGiveawayChannelIds: Set<Int64> = []
        var failedGiveawayCooldownUntil: [Int64: Int] = [:]
        var hasPendingGiveawayCleanup: Bool = false
        var lastGiveawayCleanupUnix: Int = 0
        var nextGiveawayJoinUnix: Int = 0
        var isLiveMirrorInFlight: Bool = false
        var lastOutgoingReadIds: [Int64: Int32] = [:]
        var inputActivitiesAccountId: Int64?
        var inputActivitiesDisposable: Disposable?
        var activeTyping: [String: ActiveTypingTracker] = [:]
        var activeAccountsDisposable: Disposable?
        var multiAccountContexts: [(AccountRecordId, AccountContext)] = []
        var seen777000AlertIds: Set<String> = []
        var lastLoginWatchdogUnix: Int = 0
        var lockdownContexts: [Int64: ActiveSessionsContext] = [:]
        var lockdownDisposables: [Int64: Disposable] = [:]
        var terminatedSessionHashes: Set<Int64> = []
        var activeAdminLogContexts: [Int64: ChannelAdminEventLogContext] = [:]
        var activeAdminLogDisposables: [Int64: Disposable] = [:]
        var adminLogSyncCompletions: [Int64: [(Int, Int) -> Void]] = [:]
        var lastAutoAdminSyncUnix: [Int64: Int] = [:]
        var isKillBioShieldVisible: Bool = false
    }

    private static let stateBox = MTWave26Box(RuntimeState())
    private static let volumeMonitor = MTVolumeKillBioMonitor()
    private static let shieldOverlayBox = MTWave26Box<UIView?>(nil)

    // MARK: - 1. Public Registration & Help Commands

    public static func register() {
        let initial = loadConfigFromDisk()
        stateBox.withLock { st in
            st.cachedConfig = initial
            st.vipPeerSet = Set(initial.vipPeerIds)
        }
        if initial.volumeKillBioEnabled {
            volumeMonitor.update(enabled: true)
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.5) {
            let hasPendingCleanup = loadGiveawayRecords().contains { !$0.cleanedUp && !$0.wasAlreadyMember }
            if hasPendingCleanup {
                stateBox.withLock { $0.hasPendingGiveawayCleanup = true }
            }
        }

        // Outgoing slash commands (#1006..#1780)
        MTChatScreenHooks.willSendText.register({ request, _ in
            return MTMediaTokWave26Tools.interceptSend(request)
        }, order: 48)

        // Chat screen lifecycle
        MTChatScreenHooks.lifecycle.register({ event, screen in
            if event == .didAppear {
                MTMediaTokWave26Tools.stateBox.withLock { $0.lastContext = screen.context }
                MTMediaTokWave26Tools.armRuntimeServices(context: screen.context)
            }
        }, order: 48)

        // App root load & foreground hooks
        MTLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            MTMediaTokWave26Tools.stateBox.withLock { $0.lastContext = context }
            MTMediaTokWave26Tools.armRuntimeServices(context: context)
            MTMediaTokWave26Tools.restoreKillBioLockIfNeeded(context: context)
        }, order: 49)

        MTLifecycleHooks.applicationDidBecomeActive.register({
            let ctx = MTMediaTokWave26Tools.stateBox.withLock { $0.lastContext }
            if let ctx {
                MTMediaTokWave26Tools.restoreKillBioLockIfNeeded(context: ctx)
            }
        }, order: 49)

        // #1776 Intercept invite links before join if requestNeeded bait guard is active
        MTLifecycleHooks.openURL.register({ url, context, navigationController in
            return MTMediaTokWave26Tools.interceptOpenUrl(url: url, context: context, navigationController: navigationController)
        }, order: 48)

        // #1036 VIP peer badge & message decoration
        MTMessageDecorationHooks.authorBadge.register({ message, context in
            guard let authorId = message.author?.id else { return nil }
            guard authorId != context.account.peerId, MTMediaTokWave26Tools.isVipPeer(authorId) else {
                return nil
            }
            let img: UIImage = MTMediaTokWave26Tools.stateBox.withLock({ $0.cachedVipBadge }) ?? {
                let rendered = MTMediaTokWave26Tools.renderVipBadgeImage()
                MTMediaTokWave26Tools.stateBox.withLock { $0.cachedVipBadge = rendered }
                return rendered
            }()
            return MTMessageAuthorBadge(image: img, size: CGSize(width: 32.0, height: 15.0), tap: nil)
        }, order: 48)

        MTMessageDecorationHooks.decorations.register({ decoration, decorationContext in
            let msg = decorationContext.message
            let candidate = msg.author?.id ?? msg.id.peerId
            guard candidate != decorationContext.context.account.peerId,
                  MTMediaTokWave26Tools.isVipPeer(candidate) else {
                return
            }
            let existing = decoration.statusPrefix ?? ""
            if !existing.contains("VIP") {
                decoration.statusPrefix = "★ VIP · " + existing
            }
            decoration.markers.insert("mediatok.wave26.vip")
        }, order: 48)

        // Message context menu (#1015 .purge from here, #1036 VIP, #1038 ReadPush, #1776 Invite Check)
        MTMessageMenuHooks.items.register({ menuContext in
            return MTMediaTokWave26Tools.messageMenuItems(menuContext)
        }, order: 104)

        // Built-in working MTProto/SOCKS5 proxies (1-tap, works on any sideload certificate without VPN entitlement)
        MTMenuRegistry.register(MTMenuRow(
            id: "more.mediatok.builtinProxies",
            section: .moreTabs,
            order: 150,
            title: { "Встроенные рабочие прокси MediaTok (1 тап)" },
            subtitle: { "Живые MTProto и SOCKS5 прокси с пинг-проверкой — без VPN-сертификата Apple" },
            icon: .system("antenna.radiowaves.left.and.right"),
            kind: .action({ context in
                let vc = mtMakeWave26BuiltInProxiesController(context: context.context)
                if context.navigationController != nil {
                    context.push(vc)
                } else {
                    mtPushNativeController(vc, context: context.context)
                }
            }),
            searchKeywords: { ["прокси", "proxy", "mtproto", "socks5", "впн", "vpn", "обход", "пинг"] }
        ))
    }

    public static func helpCommands() -> [(String, String)] {
        return [
            (".wave26", "Единый хаб Юзербота, Админ-лога и Защиты сессий (Блок А)"),
            (".proxy", "Встроенные рабочие MTProto / SOCKS5 прокси MediaTok в 1 тап"),
            (".giveaways", "Авто-вход в розыгрыши + авто-чистка каналов через 1ч (#1006/#1007)"),
            (".typewriter <текст>", "Живая печатная машинка с курсором ▌ без флуда (#1008)"),
            (".livemirror", "Авто-зеркало чужого канала в свой + обход запрета копирования (#1010)"),
            (".hidetag @user <текст>", "Невидимый пинг участника без @тега в тексте (#1014)"),
            (".purge [N]", "Пакетный снос сообщений от реплая до низа или последних N (#1015)"),
            (".editlast <текст>", "Мгновенная правка своего последнего сообщения (.e) (#1017)"),
            (".cleanaccs", "Сканер и удаление «собачек» (Deleted Account) с галочками (#1034)"),
            (".vip", "VIP-подсветка и бейдж выбранных авторов в больших чатах (#1036)"),
            (".readpush", "Локальный пуш при прочтении сообщения в важном чате (#1038)"),
            (".phantom", "Журнал фантомного набора текста / записи ГС без отправки (#1039)"),
            (".adminlog", "Вечный локальный журнал действий админов дольше 48ч (#1727)"),
            (".lockdown", "Сторож кодов входа 777000 и авто-сброс чужих сессий (#1749)"),
            (".invitecheck <ссылка>", "Проверка инвайта на байт-заявку и спам-ботов (#1776)"),
            (".killbio", "Аварийное отключение FaceID + жест 5× громкости вниз (#1780)")
        ]
    }

    // MARK: - 2. Config & Fast Public Helpers

    private static func loadConfigFromDisk() -> MTWave26Config {
        guard let data = UserDefaults.standard.data(forKey: configKey),
              let decoded = try? JSONDecoder().decode(MTWave26Config.self, from: data) else {
            return .default
        }
        return decoded
    }

    public static func loadConfig() -> MTWave26Config {
        return stateBox.withLock { $0.cachedConfig }
    }

    public static func saveConfig(_ cfg: MTWave26Config) {
        if let data = try? JSONEncoder().encode(cfg) {
            UserDefaults.standard.set(data, forKey: configKey)
        }
        let vipChanged = stateBox.withLock { st -> Bool in
            let newSet = Set(cfg.vipPeerIds)
            let changed = (st.vipPeerSet != newSet)
            st.cachedConfig = cfg
            st.vipPeerSet = newSet
            return changed
        }
        volumeMonitor.update(enabled: cfg.volumeKillBioEnabled)
        if vipChanged {
            MTMessageDecorationHooks.redrawAll()
        }
        if let ctx = stateBox.withLock({ $0.lastContext }) {
            armRuntimeServices(context: ctx)
        }
    }

    /// O(1) lock-safe lookup for #1036 VIP peer highlighting.
    public static func isVipPeer(_ peerId: PeerId) -> Bool {
        let raw64 = peerId.toInt64()
        let bare64 = peerId.id._internalGetInt64Value()
        return stateBox.withLock { st in
            return st.vipPeerSet.contains(raw64) || st.vipPeerSet.contains(bare64)
        }
    }

    private static func renderVipBadgeImage() -> UIImage {
        let size = CGSize(width: 32.0, height: 15.0)
        let scale: CGFloat = 3.0
        let pxW = Int(size.width * scale)
        let pxH = Int(size.height * scale)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let cg = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return UIImage()
        }
        cg.scaleBy(x: scale, y: scale)
        let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
        let path = CGPath(roundedRect: rect, cornerWidth: 4.5, cornerHeight: 4.5, transform: nil)
        cg.setFillColor(CGColor(srgbRed: 0.95, green: 0.72, blue: 0.12, alpha: 1.0))
        cg.addPath(path)
        cg.fillPath()
        let baseFont = CTFontCreateUIFontForLanguage(.system, 9.5, nil) ?? (UIFont.systemFont(ofSize: 9.5, weight: .heavy) as CTFont)
        let boldFont = CTFontCreateCopyWithSymbolicTraits(baseFont, 9.5, nil, .boldTrait, .boldTrait) ?? baseFont
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: boldFont,
            kCTForegroundColorAttributeName: CGColor(srgbRed: 0.08, green: 0.08, blue: 0.08, alpha: 1.0)
        ]
        if let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, "VIP" as CFString, attrs as CFDictionary) {
            let line = CTLineCreateWithAttributedString(attrStr)
            var ascent: CGFloat = 0.0
            var descent: CGFloat = 0.0
            var leading: CGFloat = 0.0
            let textW = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
            cg.textMatrix = .identity
            cg.textPosition = CGPoint(
                x: (size.width - textW) * 0.5,
                y: (size.height - (ascent + descent)) * 0.5 + descent
            )
            CTLineDraw(line, cg)
        }
        guard let cgImg = cg.makeImage() else {
            return UIImage()
        }
        return UIImage(cgImage: cgImg, scale: scale, orientation: .up).withRenderingMode(.alwaysOriginal)
    }

    // MARK: - 3. Outgoing Slash-Command Router

    private static func interceptSend(_ request: MTComposedTextRequest) -> Bool {
        let rawText = request.state.inputText.string
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(".") else { return false }
        let lower = trimmed.lowercased()
        let peerId = request.chatLocation.peerId
        let context = request.context

        // Hub
        if lower == ".wave26" || lower == ".userbot" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                presentWave26Hub(context: context, peerId: peerId)
            }
            return true
        }

        // #1006 / #1007 .giveaways
        if lower == ".giveaways" || lower == ".giveaway" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                presentGiveawaysScreen(context: context)
            }
            return true
        }

        // #1008 .typewriter <текст>
        if lower.hasPrefix(".typewriter ") || lower.hasPrefix(".tw ") || lower == ".typewriter" {
            let payload: String
            if lower.hasPrefix(".typewriter ") {
                payload = String(trimmed.dropFirst(12)).trimmingCharacters(in: .whitespacesAndNewlines)
            } else if lower.hasPrefix(".tw ") {
                payload = String(trimmed.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                payload = ""
            }
            request.replace(ChatTextInputState())
            guard let pid = peerId, !payload.isEmpty else {
                mtPresentNativeToast(context: context, text: "Использование: .typewriter <текст сообщения>")
                return true
            }
            sendTypewriterMessage(context: context, peerId: pid, fullText: payload, replyToMessageId: request.replyToMessageId)
            return true
        }

        // #1010 .livemirror
        if lower == ".livemirror" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                presentLiveMirrorScreen(context: context, currentPeerId: peerId)
            }
            return true
        }

        // #1014 .hidetag @user <текст>
        if lower.hasPrefix(".hidetag ") || lower == ".hidetag" {
            request.replace(ChatTextInputState())
            guard let pid = peerId, lower.hasPrefix(".hidetag ") else {
                mtPresentNativeToast(context: context, text: "Использование: .hidetag @username <видимый текст>")
                return true
            }
            let rest = String(trimmed.dropFirst(9)).trimmingCharacters(in: .whitespacesAndNewlines)
            sendHiddenMentionMessage(context: context, peerId: pid, rawArguments: rest, replyToMessageId: request.replyToMessageId)
            return true
        }

        // #1015 .purge or .purge <N>
        if lower == ".purge" || lower.hasPrefix(".purge ") {
            let arg = lower.hasPrefix(".purge ")
                ? String(trimmed.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            request.replace(ChatTextInputState())
            if let pid = peerId {
                handlePurgeCommand(context: context, peerId: pid, countArgument: arg, replyToMessageId: request.replyToMessageId)
            }
            return true
        }

        // #1017 .editlast <текст> / .e <текст>
        if lower.hasPrefix(".editlast ") || lower.hasPrefix(".e ") || lower == ".editlast" {
            let newBody: String
            if lower.hasPrefix(".editlast ") {
                newBody = String(trimmed.dropFirst(10)).trimmingCharacters(in: .whitespacesAndNewlines)
            } else if lower.hasPrefix(".e ") {
                newBody = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                newBody = ""
            }
            request.replace(ChatTextInputState())
            guard let pid = peerId, !newBody.isEmpty else {
                mtPresentNativeToast(context: context, text: "Использование: .editlast <новый текст> (или .e <текст>)")
                return true
            }
            editOwnLastMessage(context: context, peerId: pid, updatedText: newBody)
            return true
        }

        // #1034 .cleanaccs
        if lower == ".cleanaccs" || lower == ".dogs" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                presentDeletedAccountsCleaner(context: context)
            }
            return true
        }

        // #1036 .vip
        if lower == ".vip" {
            request.replace(ChatTextInputState())
            if let pid = peerId, pid.namespace == Namespaces.Peer.CloudUser {
                toggleVipPeer(context: context, targetPeerId: pid)
            } else {
                DispatchQueue.main.async {
                    presentWave26Hub(context: context, peerId: peerId)
                }
            }
            return true
        }

        // #1038 .readpush
        if lower == ".readpush" {
            request.replace(ChatTextInputState())
            if let pid = peerId {
                toggleReadPushForPeer(context: context, peerId: pid)
            } else {
                DispatchQueue.main.async {
                    presentWave26Hub(context: context, peerId: nil)
                }
            }
            return true
        }

        // #1039 .phantom
        if lower == ".phantom" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                presentPhantomTypingLog(context: context)
            }
            return true
        }

        // #1727 .adminlog
        if lower == ".adminlog" {
            request.replace(ChatTextInputState())
            if let pid = peerId, pid.namespace == Namespaces.Peer.CloudChannel {
                DispatchQueue.main.async {
                    presentEternalAdminLog(context: context, peerId: pid)
                }
            } else {
                mtPresentNativeToast(context: context, text: "Откройте супергруппу или канал, где вы администратор, и введите .adminlog")
            }
            return true
        }

        // #1749 .lockdown
        if lower == ".lockdown" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                presentSessionLockdownScreen(context: context)
            }
            return true
        }

        // Built-in working MTProto / SOCKS5 proxies (1-tap)
        if lower == ".proxy" || lower == ".proxies" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                presentBuiltInProxiesScreen(context: context)
            }
            return true
        }

        // #1776 .invitecheck
        if lower == ".invitecheck" || lower.hasPrefix(".invitecheck ") {
            let linkArg = lower.hasPrefix(".invitecheck ")
                ? String(trimmed.dropFirst(13)).trimmingCharacters(in: .whitespacesAndNewlines)
                : (UIPasteboard.general.string ?? "")
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                if linkArg.isEmpty {
                    mtPresentNativePrompt(
                        context: context,
                        title: "Проверка инвайт-ссылки (#1776)",
                        subtitle: "Вставьте ссылку вида t.me/+... или хеш приглашения:",
                        placeholder: "https://t.me/+AbCdEfGh...",
                        apply: { entered in
                            checkInviteBeforeJoin(context: context, hashOrUrl: entered, showSafeReport: true, proceed: nil)
                        }
                    )
                } else {
                    checkInviteBeforeJoin(context: context, hashOrUrl: linkArg, showSafeReport: true, proceed: nil)
                }
            }
            return true
        }

        // #1780 .killbio
        if lower == ".killbio" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                presentKillBioSettingsOrTrigger(context: context)
            }
            return true
        }

        return false
    }

    // MARK: - 4. Message Context Menu Entries

    private static func messageMenuItems(_ menuContext: MTMessageMenuContext) -> [MTMessageMenuEntry] {
        guard let message = menuContext.messages.first else { return [] }
        let context = menuContext.context
        var entries: [MTMessageMenuEntry] = []

        // #1036 VIP Toggle for message author
        if let author = message.author, author.id != context.account.peerId {
            let vipActive = isVipPeer(author.id)
            entries.append(MTMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(
                text: vipActive ? "Убрать VIP-подсветку (#1036)" : "★ VIP-подсветка автора (#1036)",
                icon: { theme in
                    return UIImage(systemName: vipActive ? "star.slash.fill" : "star.circle.fill")?
                        .withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    MTMediaTokWave26Tools.toggleVipPeer(context: context, targetPeerId: author.id)
                }
            ))))
        }

        // #1038 Read-Push Alert Toggle for private / group chat
        let chatPeerId = message.id.peerId
        if chatPeerId.namespace == Namespaces.Peer.CloudUser || chatPeerId.namespace == Namespaces.Peer.CloudGroup {
            let isWatched = loadConfig().readPushPeerIds.contains(chatPeerId.toInt64())
            entries.append(MTMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(
                text: isWatched ? "Выключить пуш прочтения (#1038)" : "Пуш при прочтении чата (#1038)",
                icon: { theme in
                    return UIImage(systemName: isWatched ? "bell.slash.fill" : "bell.badge.fill")?
                        .withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    MTMediaTokWave26Tools.toggleReadPushForPeer(context: context, peerId: chatPeerId)
                }
            ))))
        }

        // #1015 Batch Purge from this message to bottom
        if !message.flags.contains(.Incoming) || chatPeerId.namespace != Namespaces.Peer.CloudChannel {
            let anchorId = message.id
            entries.append(MTMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(
                text: "Снести отсюда до низа (.purge #1015)",
                textColor: .destructive,
                icon: { theme in
                    return UIImage(systemName: "trash.slash.fill")?
                        .withTintColor(theme.contextMenu.destructiveColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    MTMediaTokWave26Tools.confirmAndPurgeFromMessage(context: context, fromMessageId: anchorId)
                }
            ))))
        }

        // #1776 Inspect invite hash if message contains a t.me/+ or joinchat link
        if let extractedHash = extractInviteHash(from: message.text) {
            entries.append(MTMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(
                text: "Проверить инвайт на байт-заявку (#1776)",
                icon: { theme in
                    return UIImage(systemName: "shield.lefthalf.filled.badge.checkmark")?
                        .withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    MTMediaTokWave26Tools.checkInviteBeforeJoin(
                        context: context,
                        hashOrUrl: extractedHash,
                        showSafeReport: true,
                        proceed: nil
                    )
                }
            ))))
        }

        return entries
    }

    // MARK: - 5. #1008 Live Typewriter (.typewriter <текст>)

    public static func sendTypewriterMessage(context: AccountContext, peerId: PeerId, fullText: String, replyToMessageId: EngineMessage.Id? = nil) {
        let chars = Array(fullText)
        guard !chars.isEmpty else { return }
        let replySubj = replyToMessageId.map { EngineMessageReplySubject(messageId: $0, quote: nil, innerSubject: nil) }

        if chars.count <= 2 {
            let _ = enqueueMessages(account: context.account, peerId: peerId, messages: [
                .message(
                    text: fullText,
                    attributes: [],
                    inlineStickers: [:],
                    mediaReference: nil,
                    threadId: nil,
                    replyToMessageId: replySubj,
                    replyToStoryId: nil,
                    localGroupingKey: nil,
                    correlationId: nil,
                    bubbleUpEmojiOrStickersets: []
                )
            ]).startStandalone()
            return
        }

        // Build 8–10 adaptive monotonically growing slices (fewer only for very short texts)
        let targetSteps = min(10, max(2, min(chars.count, 9)))
        var stepTexts: [String] = []
        var lastCut = 0
        for idx in 1 ... targetSteps {
            let cut = max(lastCut + 1, min(chars.count, Int(round(Double(chars.count * idx) / Double(targetSteps)))))
            if cut > lastCut {
                let prefixStr = String(chars[0 ..< cut])
                let withCursor = (cut < chars.count) ? (prefixStr + "▌") : fullText
                stepTexts.append(withCursor)
                lastCut = cut
            }
            if lastCut >= chars.count {
                break
            }
        }
        if stepTexts.last != fullText {
            stepTexts.append(fullText)
        }
        guard let initialText = stepTexts.first else { return }
        let remainingEdits = Array(stepTexts.dropFirst())
        let sentUnix = Int32(Date().timeIntervalSince1970)

        let _ = enqueueMessages(account: context.account, peerId: peerId, messages: [
            .message(
                text: initialText,
                attributes: [],
                inlineStickers: [:],
                mediaReference: nil,
                threadId: nil,
                replyToMessageId: replySubj,
                replyToStoryId: nil,
                localGroupingKey: nil,
                correlationId: nil,
                bubbleUpEmojiOrStickersets: []
            )
        ]).startStandalone()

        // Wait until Telegram promotes the message from Namespaces.Message.Local to Cloud,
        // then run sequential 0.5s edits without overlapping RPCs or FLOOD_WAIT.
        locateNewlySentCloudMessage(
            context: context,
            peerId: peerId,
            expectedText: initialText,
            minTimestamp: sentUnix - 2,
            attemptsLeft: 24
        ) { cloudMessageId in
            guard let cloudMessageId else { return }
            runTypewriterStep(context: context, messageId: cloudMessageId, steps: remainingEdits, index: 0)
            MTMediaTokWave23Tools.appendAutomationLog(
                module: "Печатная машинка #1008",
                detail: "Анимировано шагов: \(stepTexts.count)",
                savedSeconds: 15
            )
        }
    }

    private static func locateNewlySentCloudMessage(
        context: AccountContext,
        peerId: PeerId,
        expectedText: String,
        minTimestamp: Int32,
        attemptsLeft: Int,
        completion: @escaping (MessageId?) -> Void
    ) {
        guard attemptsLeft > 0 else {
            completion(nil)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            let _ = (context.account.postbox.transaction { tx -> MessageId? in
                var matched: MessageId?
                tx.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: 6) { m in
                    if !m.flags.contains(.Incoming), m.timestamp >= minTimestamp, m.text == expectedText {
                        matched = m.id
                        return false
                    }
                    return true
                }
                return matched
            } |> deliverOnMainQueue).startStandalone(next: { foundId in
                if let foundId {
                    completion(foundId)
                } else {
                    locateNewlySentCloudMessage(
                        context: context,
                        peerId: peerId,
                        expectedText: expectedText,
                        minTimestamp: minTimestamp,
                        attemptsLeft: attemptsLeft - 1,
                        completion: completion
                    )
                }
            })
        }
    }

    private static func runTypewriterStep(
        context: AccountContext,
        messageId: MessageId,
        steps: [String],
        index: Int
    ) {
        guard index < steps.count else { return }
        let stepText = steps[index]
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let startedAt = Date().timeIntervalSince1970
            let _ = (context.engine.messages.requestEditMessage(
                messageId: messageId,
                text: stepText,
                media: .keep,
                entities: nil,
                richText: nil,
                inlineStickers: [:]
            )
            |> deliverOnMainQueue).startStandalone(next: { res in
                if case .done = res {
                    let elapsed = Date().timeIntervalSince1970 - startedAt
                    let extraPause = max(0.0, 0.05 - elapsed)
                    if extraPause > 0 {
                        DispatchQueue.main.asyncAfter(deadline: .now() + extraPause) {
                            runTypewriterStep(context: context, messageId: messageId, steps: steps, index: index + 1)
                        }
                    } else {
                        runTypewriterStep(context: context, messageId: messageId, steps: steps, index: index + 1)
                    }
                }
            }, error: { _ in
                // Stop gracefully on restriction/flood error
            })
        }
    }

    // MARK: - 6. #1014 Invisible Ping (.hidetag @user <текст>)

    public static func sendHiddenMentionMessage(context: AccountContext, peerId: PeerId, rawArguments: String, replyToMessageId: EngineMessage.Id? = nil) {
        let parts = rawArguments.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard let rawTarget = parts.first else {
            mtPresentNativeToast(context: context, text: "Укажите @username и текст: .hidetag @user Привет!")
            return
        }
        let cleanTarget = String(rawTarget).replacingOccurrences(of: "@", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let visibleText = parts.count >= 2 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : "👋"
        guard !cleanTarget.isEmpty, !visibleText.isEmpty else {
            mtPresentNativeToast(context: context, text: "Использование: .hidetag @username <чистый текст>")
            return
        }

        let replySubj = replyToMessageId.map { EngineMessageReplySubject(messageId: $0, quote: nil, innerSubject: nil) }
        let dispatchHiddenPing: (PeerId) -> Void = { targetUserId in
            // U+2060 WORD JOINER has UTF-16 length 1 and renders invisibly at index 0
            let payloadText = "\u{2060}" + visibleText
            let mentionEntity = MessageTextEntity(range: 0 ..< 1, type: .TextMention(peerId: targetUserId))
            let attr = TextEntitiesMessageAttribute(entities: [mentionEntity])
            let _ = enqueueMessages(account: context.account, peerId: peerId, messages: [
                .message(
                    text: payloadText,
                    attributes: [attr],
                    inlineStickers: [:],
                    mediaReference: nil,
                    threadId: nil,
                    replyToMessageId: replySubj,
                    replyToStoryId: nil,
                    localGroupingKey: nil,
                    correlationId: nil,
                    bubbleUpEmojiOrStickersets: []
                )
            ]).startStandalone()
            mtPresentNativeToast(context: context, text: "Отправлен скрытый пинг @\(cleanTarget) (#1014)")
            MTMediaTokWave23Tools.appendAutomationLog(
                module: "Скрытый пинг #1014",
                detail: "Невидимое упоминание @\(cleanTarget)",
                savedSeconds: 20
            )
        }

        // First try fast Postbox lookup in current chat / local cache
        let _ = (context.account.postbox.transaction { tx -> PeerId? in
            if let numericId = Int64(cleanTarget), numericId > 0 {
                let candidate = PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(numericId))
                if tx.getPeer(candidate) != nil {
                    return candidate
                }
            }
            var matched: PeerId?
            let lowerName = cleanTarget.lowercased()
            tx.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: 80) { m in
                if let author = m.author as? TelegramUser {
                    if author.addressName?.lowercased() == lowerName ||
                        author.usernames.contains(where: { $0.username.lowercased() == lowerName }) {
                        matched = author.id
                        return false
                    }
                }
                return true
            }
            return matched
        } |> deliverOnMainQueue).startStandalone(next: { cachedId in
            if let cachedId {
                dispatchHiddenPing(cachedId)
                return
            }
            let _ = (context.engine.peers.resolvePeerByName(name: cleanTarget, referrer: nil)
            |> filter { result in
                if case .progress = result { return false }
                return true
            }
            |> take(1)
            |> deliverOnMainQueue).startStandalone(next: { res in
                if case let .result(maybePeer) = res, let resolved = maybePeer {
                    dispatchHiddenPing(resolved.id)
                } else {
                    mtPresentNativeToast(context: context, text: "Пользователь @\(cleanTarget) не найден")
                }
            })
        })
    }

    // MARK: - 7. #1015 Batch Range Purge (.purge / .purge <N>)

    private static func handlePurgeCommand(context: AccountContext, peerId: PeerId, countArgument: String, replyToMessageId: EngineMessage.Id? = nil) {
        if let explicitCount = Int(countArgument), explicitCount > 0 {
            let clamped = min(1000, max(1, explicitCount))
            let _ = (context.account.postbox.transaction { tx -> [MessageId] in
                var collected: [MessageId] = []
                tx.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: clamped) { m in
                    collected.append(m.id)
                    return collected.count < clamped
                }
                return collected
            } |> deliverOnMainQueue).startStandalone(next: { ids in
                deleteMessagesInBatchesOf100(context: context, messageIds: ids)
            })
            return
        }

        if let replyMsgId = replyToMessageId, replyMsgId.peerId == peerId {
            confirmAndPurgeFromMessage(context: context, fromMessageId: replyMsgId)
            return
        }

        mtPresentNativeActionSheet(
            context: context,
            title: "Пакетный снос сообщений (.purge #1015)\nЧтобы удалить диапазон, ответьте реплаем на верхнее сообщение и отправьте .purge",
            buttons: [
                ("Удалить последние 25 сообщений", true, {
                    handlePurgeCommand(context: context, peerId: peerId, countArgument: "25")
                }),
                ("Удалить последние 100 сообщений", true, {
                    handlePurgeCommand(context: context, peerId: peerId, countArgument: "100")
                }),
                ("Удалить последние 300 сообщений (3 пачки)", true, {
                    handlePurgeCommand(context: context, peerId: peerId, countArgument: "300")
                })
            ]
        )
    }

    public static func confirmAndPurgeFromMessage(context: AccountContext, fromMessageId: MessageId) {
        let peerId = fromMessageId.peerId
        let minMsgId = fromMessageId.id
        let _ = (context.account.postbox.transaction { tx -> [MessageId] in
            var rangeIds: [MessageId] = []
            tx.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: 1000) { m in
                if m.id.id >= minMsgId {
                    rangeIds.append(m.id)
                    return true
                }
                return false
            }
            if !rangeIds.contains(fromMessageId) {
                rangeIds.append(fromMessageId)
            }
            return rangeIds
        } |> deliverOnMainQueue).startStandalone(next: { ids in
            guard !ids.isEmpty else {
                mtPresentNativeToast(context: context, text: "Сообщения в диапазоне не найдены")
                return
            }
            mtPresentNativeAlert(
                context: context,
                title: "Пакетный снос диапазона (#1015)",
                text: "Будет безвозвратно удалено сообщений: \(ids.count) (пачками по 100 шт. для всех участников, где есть права).",
                confirmTitle: "Удалить (\(ids.count))",
                destructive: true,
                confirmAction: {
                    deleteMessagesInBatchesOf100(context: context, messageIds: ids)
                }
            )
        })
    }

    private static func deleteMessagesInBatchesOf100(context: AccountContext, messageIds: [MessageId]) {
        guard !messageIds.isEmpty else {
            mtPresentNativeToast(context: context, text: "Нет сообщений для удаления")
            return
        }
        var chunks: [[MessageId]] = []
        var offset = 0
        while offset < messageIds.count {
            let end = min(offset + 100, messageIds.count)
            chunks.append(Array(messageIds[offset ..< end]))
            offset = end
        }

        for (chunkIdx, batch) in chunks.enumerated() {
            let delay = Double(chunkIdx) * 0.35
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                let _ = context.engine.messages.deleteMessagesInteractively(
                    messageIds: batch,
                    type: .forEveryone
                ).startStandalone()
            }
        }
        mtPresentNativeToast(
            context: context,
            text: "Снесено сообщений: \(messageIds.count) · Пачек по 100: \(chunks.count) (#1015)"
        )
        MTMediaTokWave23Tools.appendAutomationLog(
            module: "Purge #1015",
            detail: "Пакетно удалено \(messageIds.count) сообщ. (\(chunks.count) пачек)",
            savedSeconds: messageIds.count * 2
        )
    }

    // MARK: - 8. #1017 Instant Last Outgoing Message Edit (.editlast / .e)

    public static func editOwnLastMessage(context: AccountContext, peerId: PeerId, updatedText: String) {
        let ownId = context.account.peerId
        let _ = (context.account.postbox.transaction { tx -> Message? in
            var target: Message?
            tx.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: 50) { msg in
                let isService = msg.media.contains { $0 is TelegramMediaAction }
                if !isService && (!msg.flags.contains(.Incoming) || msg.author?.id == ownId) {
                    target = msg
                    return false
                }
                return true
            }
            return target
        } |> deliverOnMainQueue).startStandalone(next: { lastMsg in
            guard let lastMsg else {
                mtPresentNativeToast(context: context, text: "Ваше последнее сообщение в этом чате не найдено")
                return
            }
            let webpageAttr = lastMsg.attributes.first(where: { $0 is WebpagePreviewMessageAttribute }) as? WebpagePreviewMessageAttribute
            let invertAttr = lastMsg.attributes.first(where: { $0 is InvertMediaMessageAttribute }) as? InvertMediaMessageAttribute

            let _ = (context.engine.messages.requestEditMessage(
                messageId: lastMsg.id,
                text: updatedText,
                media: .keep,
                entities: nil,
                richText: nil,
                inlineStickers: [:],
                webpagePreviewAttribute: webpageAttr,
                invertMediaAttribute: invertAttr
            )
            |> deliverOnMainQueue).startStandalone(next: { result in
                if case let .done(ok) = result, ok {
                    MTMediaTokWave23Tools.appendAutomationLog(
                        module: "Быстрая правка #1017",
                        detail: "Отредактировано последнее сообщение (.editlast)",
                        savedSeconds: 8
                    )
                }
            }, error: { _ in
                mtPresentNativeToast(context: context, text: "Не удалось изменить сообщение (возможно, истёк срок редактирования)")
            })
        })
    }

    // MARK: - 9. #1036 VIP Toggle & #1038 Read-Push Toggle

    public static func toggleVipPeer(context: AccountContext, targetPeerId: PeerId) {
        var cfg = loadConfig()
        let raw = targetPeerId.toInt64()
        if let idx = cfg.vipPeerIds.firstIndex(of: raw) {
            cfg.vipPeerIds.remove(at: idx)
            saveConfig(cfg)
            mtPresentNativeToast(context: context, text: "VIP-статус снят (#1036)")
        } else {
            cfg.vipPeerIds.append(raw)
            saveConfig(cfg)
            mtPresentNativeToast(context: context, text: "★ Собеседник получил VIP-маркер во всех чатах (#1036)")
        }
    }

    public static func toggleReadPushForPeer(context: AccountContext, peerId: PeerId) {
        var cfg = loadConfig()
        let raw = peerId.toInt64()
        if let idx = cfg.readPushPeerIds.firstIndex(of: raw) {
            cfg.readPushPeerIds.remove(at: idx)
            saveConfig(cfg)
            stateBox.withLock { _ = $0.lastOutgoingReadIds.removeValue(forKey: raw) }
            mtPresentNativeToast(context: context, text: "Пуш-уведомление о прочтении выключено (#1038)")
        } else {
            cfg.readPushPeerIds.append(raw)
            saveConfig(cfg)
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
            primeReadStateBaseline(context: context, peerId: peerId)
            mtPresentNativeToast(context: context, text: "Включён локальный пуш при прочтении ваших сообщений (#1038)")
        }
    }

    private static func primeReadStateBaseline(context: AccountContext, peerId: PeerId) {
        let _ = (context.account.postbox.transaction { tx -> Int32? in
            return extractMaxOutgoingReadId(tx.getCombinedPeerReadState(peerId))
        } |> deliverOnMainQueue).startStandalone(next: { currentId in
            if let currentId {
                stateBox.withLock { $0.lastOutgoingReadIds[peerId.toInt64()] = currentId }
            }
        })
    }

    private static func extractMaxOutgoingReadId(_ combined: CombinedPeerReadState?) -> Int32? {
        guard let combined else { return nil }
        for (ns, state) in combined.states where ns == Namespaces.Message.Cloud {
            if case let .idBased(_, maxOutgoingReadId, _, _, _) = state {
                return maxOutgoingReadId
            }
        }
        return nil
    }

    // MARK: - 10. Runtime Background Services (#1006/#1007, #1010, #1038, #1039, #1727, #1749)

    private static func armRuntimeServices(context: AccountContext) {
        let cfg = loadConfig()
        stateBox.withLock { $0.lastContext = context }

        // 1) #1039 Phantom Typing subscription on `context.account.allPeerInputActivities()`
        armPhantomTypingSubscriber(context: context, enabled: cfg.phantomTypingEnabled)

        // 2) #1749 Multi-account `activeAccountContexts` subscription & Session Lockdown
        armMultiAccountWatchdog(context: context, cfg: cfg)

        // 3) Periodic worker for Giveaways (#1006/#1007), LiveMirror (#1010),
        //    ReadPush (#1038), 777000 Watchdog (#1749), and Auto AdminLog Sync (#1727)
        let hasPendingCleanup = stateBox.withLock { $0.hasPendingGiveawayCleanup }
        let needsFastWorker = cfg.giveawayAutoJoinEnabled
            || (cfg.giveawayAutoCleanupEnabled && hasPendingCleanup)
            || (cfg.liveMirrorEnabled && !cfg.liveMirrorPairs.isEmpty)
            || !cfg.readPushPeerIds.isEmpty
        let needsSlowWorker = cfg.loginAttackWatchdogEnabled
            || !cfg.autoSyncAdminLogPeerIds.isEmpty
        let desiredInterval: TimeInterval = needsFastWorker ? 2.5 : (needsSlowWorker ? 15.0 : 0.0)

        if desiredInterval <= 0.0 {
            let oldTimer = stateBox.withLock { st -> DispatchSourceTimer? in
                let t = st.workerTimer
                st.workerTimer = nil
                st.workerTimerInterval = 0
                return t
            }
            oldTimer?.cancel()
            return
        }

        let oldTimerToCancel = stateBox.withLock { st -> DispatchSourceTimer? in
            if st.workerTimer != nil && abs(st.workerTimerInterval - desiredInterval) < 0.1 {
                return nil
            }
            let old = st.workerTimer
            st.workerTimer = nil
            st.workerTimerInterval = 0
            return old
        }
        oldTimerToCancel?.cancel()

        let shouldCreateTimer = stateBox.withLock { $0.workerTimer == nil }
        guard shouldCreateTimer else { return }

        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + desiredInterval, repeating: desiredInterval)
        timer.setEventHandler {
            periodicWorkerTick()
        }
        let replacedOld = stateBox.withLock { st -> DispatchSourceTimer? in
            if st.workerTimer != nil {
                return timer
            }
            st.workerTimer = timer
            st.workerTimerInterval = desiredInterval
            return nil
        }
        if let unused = replacedOld {
            unused.cancel()
            unused.resume()
        } else {
            timer.resume()
        }
    }

    private static func periodicWorkerTick() {
        let cfg = loadConfig()
        guard let context = stateBox.withLock({ $0.lastContext }) else { return }
        let nowSec = Int(Date().timeIntervalSince1970)
        let hasPendingCleanup = stateBox.withLock { $0.hasPendingGiveawayCleanup }

        if cfg.giveawayAutoJoinEnabled || (cfg.giveawayAutoCleanupEnabled && hasPendingCleanup) {
            tickGiveawayHunterAndCleaner(context: context, cfg: cfg, nowSec: nowSec)
        }
        if cfg.liveMirrorEnabled && !cfg.liveMirrorPairs.isEmpty {
            tickLiveMirror(context: context, cfg: cfg)
        }
        if !cfg.readPushPeerIds.isEmpty {
            tickReadPushMonitor(context: context, cfg: cfg)
        }
        if cfg.loginAttackWatchdogEnabled {
            let shouldCheckWatchdog = stateBox.withLock { st -> Bool in
                if nowSec - st.lastLoginWatchdogUnix >= 10 {
                    st.lastLoginWatchdogUnix = nowSec
                    return true
                }
                return false
            }
            if shouldCheckWatchdog {
                tick777000AttackWatchdog(primaryContext: context, nowSec: nowSec)
            }
        }
        if !cfg.autoSyncAdminLogPeerIds.isEmpty {
            tickAutoEternalAdminLog(context: context, cfg: cfg, nowSec: nowSec)
        }
    }

    // MARK: - 11. #1006 + #1007 Giveaway Auto-Hunter & +1h Promo Channel Cleaner

    private static func loadGiveawayRecords() -> [MTGiveawayJoinedRecord] {
        guard let data = UserDefaults.standard.data(forKey: giveawaysKey),
              let arr = try? JSONDecoder().decode([MTGiveawayJoinedRecord].self, from: data) else {
            return []
        }
        return arr
    }

    private static func saveGiveawayRecords(_ records: [MTGiveawayJoinedRecord]) {
        let trimmed = records.count > 250 ? Array(records.suffix(250)) : records
        if let data = try? JSONEncoder().encode(trimmed) {
            UserDefaults.standard.set(data, forKey: giveawaysKey)
        }
        let pendingCleanup = trimmed.contains { !$0.cleanedUp && !$0.wasAlreadyMember }
        let prevPending = stateBox.withLock { st -> Bool in
            let prev = st.hasPendingGiveawayCleanup
            st.hasPendingGiveawayCleanup = pendingCleanup
            return prev
        }
        if prevPending != pendingCleanup, let ctx = stateBox.withLock({ $0.lastContext }) {
            armRuntimeServices(context: ctx)
        }
    }

    private static func tickGiveawayHunterAndCleaner(context: AccountContext, cfg: MTWave26Config, nowSec: Int) {
        // Part A (#1006): Scan top channels for active `TelegramMediaGiveaway`
        if cfg.giveawayAutoJoinEnabled {
            let userCountry = cfg.giveawayCountryCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let _ = (context.account.postbox.transaction { tx -> [(MessageId, PeerId, Int32, Bool, String)] in
                var discovered: [(MessageId, PeerId, Int32, Bool, String)] = []
                let rootEntries = tx.getTopChatListEntries(groupId: .root, count: 35)
                for entry in rootEntries where entry.peerId.namespace == Namespaces.Peer.CloudChannel {
                    tx.scanTopMessages(peerId: entry.peerId, namespace: Namespaces.Message.Cloud, limit: 4) { msg in
                        for media in msg.media {
                            guard let giveaway = media as? TelegramMediaGiveaway else { continue }
                            guard Int(giveaway.untilDate) > nowSec + 60 else { continue }
                            if !giveaway.countries.isEmpty && !userCountry.isEmpty {
                                let allowedUpper = giveaway.countries.map { $0.uppercased() }
                                if !allowedUpper.contains(userCountry) {
                                    continue
                                }
                            }
                            for chPeerId in giveaway.channelPeerIds {
                                var alreadyMember = false
                                var title = "Канал \(chPeerId.id._internalGetInt64Value())"
                                if let ch = tx.getPeer(chPeerId) as? TelegramChannel {
                                    title = ch.title
                                    if ch.participationStatus == .member {
                                        alreadyMember = true
                                    }
                                }
                                discovered.append((msg.id, chPeerId, giveaway.untilDate, alreadyMember, title))
                            }
                        }
                        return true
                    }
                }
                return discovered
            } |> deliverOnMainQueue).startStandalone(next: { candidates in
                guard !candidates.isEmpty else { return }
                var records = loadGiveawayRecords()
                var recordsChanged = false

                stateBox.withLock { st in
                    for (msgId, chPeerId, untilDate, alreadyMember, chTitle) in candidates {
                        st.seenGiveawayMsgIds.insert(msgId)
                        let rawCh = chPeerId.toInt64()
                        if let existingIdx = records.firstIndex(where: { $0.channelPeerId == rawCh }) {
                            if Int(untilDate) > records[existingIdx].untilDate {
                                records[existingIdx].untilDate = Int(untilDate)
                                recordsChanged = true
                            }
                            continue
                        }
                        if st.inFlightGiveawayChannelIds.contains(rawCh) {
                            continue
                        }
                        if let cooldownUntil = st.failedGiveawayCooldownUntil[rawCh], nowSec < cooldownUntil {
                            continue
                        }
                        if alreadyMember {
                            // User was ALREADY subscribed before the giveaway — mark protected so #1007 never leaves it!
                            records.append(MTGiveawayJoinedRecord(
                                channelPeerId: rawCh,
                                channelTitle: chTitle,
                                joinedAt: nowSec,
                                untilDate: Int(untilDate),
                                wasAlreadyMember: true,
                                cleanedUp: false
                            ))
                            recordsChanged = true
                        } else if !st.giveawayQueue.contains(where: { $0.channelPeerId == chPeerId }) {
                            st.giveawayQueue.append(PendingGiveawayJoin(
                                channelPeerId: chPeerId,
                                untilDate: untilDate,
                                sourceMsgId: msgId
                            ))
                        }
                    }
                }
                if recordsChanged {
                    saveGiveawayRecords(records)
                }
            })

            // Dequeue at most ONE channel when 25–60s anti-flood cooldown has elapsed
            let nextJob = stateBox.withLock { st -> PendingGiveawayJoin? in
                guard nowSec >= st.nextGiveawayJoinUnix, !st.giveawayQueue.isEmpty else {
                    return nil
                }
                let cooldown = Int.random(in: 25 ... 60)
                st.nextGiveawayJoinUnix = nowSec + cooldown
                let job = st.giveawayQueue.removeFirst()
                st.inFlightGiveawayChannelIds.insert(job.channelPeerId.toInt64())
                return job
            }

            if let job = nextJob {
                let raw = job.channelPeerId.toInt64()
                let _ = (context.engine.peers.joinChannel(peerId: job.channelPeerId, hash: nil)
                |> deliverOnMainQueue).startStandalone(next: { _ in
                    // Mute & send to Archive immediately so main feed stays clean
                    let _ = context.engine.peers.updatePeerMuteSetting(
                        peerId: job.channelPeerId,
                        threadId: nil,
                        muteInterval: Int32.max
                    ).startStandalone()
                    let _ = context.engine.peers.updatePeersGroupIdInteractively(
                        peerIds: [job.channelPeerId],
                        groupId: .archive
                    ).startStandalone()

                    let _ = (context.account.postbox.transaction { tx -> String in
                        return tx.getPeer(job.channelPeerId)?.debugDisplayTitle
                            ?? "Канал \(job.channelPeerId.id._internalGetInt64Value())"
                    } |> deliverOnMainQueue).startStandalone(next: { title in
                        var records = loadGiveawayRecords()
                        if !records.contains(where: { $0.channelPeerId == raw }) {
                            records.append(MTGiveawayJoinedRecord(
                                channelPeerId: raw,
                                channelTitle: title,
                                joinedAt: Int(Date().timeIntervalSince1970),
                                untilDate: Int(job.untilDate),
                                wasAlreadyMember: false,
                                cleanedUp: false
                            ))
                            saveGiveawayRecords(records)
                        }
                        stateBox.withLock { st in
                            st.inFlightGiveawayChannelIds.remove(raw)
                            st.failedGiveawayCooldownUntil.removeValue(forKey: raw)
                        }
                        MTMediaTokWave23Tools.appendAutomationLog(
                            module: "Розыгрыши #1006",
                            detail: "Вход + Архив + Мьют: \(title)",
                            savedSeconds: 35
                        )
                    })
                }, error: { _ in
                    // Back off extra 60s globally + 10m per-channel cooldown if server returned flood/limit/expired
                    let errNow = Int(Date().timeIntervalSince1970)
                    stateBox.withLock { st in
                        st.inFlightGiveawayChannelIds.remove(raw)
                        st.failedGiveawayCooldownUntil[raw] = errNow + 600
                        st.nextGiveawayJoinUnix = errNow + 60
                    }
                })
            }
        }

        // Part B (#1007): Leave promo channels +1 hour (3600s) after `untilDate` (never touching pre-existing subscriptions)
        if cfg.giveawayAutoCleanupEnabled {
            let shouldCleanup = stateBox.withLock { st -> Bool in
                guard st.hasPendingGiveawayCleanup, nowSec - st.lastGiveawayCleanupUnix >= 60 else {
                    return false
                }
                st.lastGiveawayCleanupUnix = nowSec
                return true
            }
            if shouldCleanup {
                DispatchQueue.main.async {
                    cleanupExpiredGiveawayChannels(context: context, nowSec: nowSec, manualForceExpiredOnly: true)
                }
            }
        }
    }

    private static func cleanupExpiredGiveawayChannels(
        context: AccountContext,
        nowSec: Int,
        manualForceExpiredOnly: Bool
    ) {
        var records = loadGiveawayRecords()
        var cleanedCount = 0
        for idx in records.indices {
            if records[idx].cleanedUp || records[idx].wasAlreadyMember {
                continue
            }
            let threshold = manualForceExpiredOnly ? (records[idx].untilDate + 3600) : records[idx].untilDate
            if nowSec >= threshold {
                let chId = PeerId(records[idx].channelPeerId)
                let _ = context.engine.peers.removePeerChat(
                    peerId: chId,
                    reportChatSpam: false,
                    deleteGloballyIfPossible: false
                ).startStandalone()
                records[idx].cleanedUp = true
                cleanedCount += 1
            }
        }
        if cleanedCount > 0 {
            saveGiveawayRecords(records)
            MTMediaTokWave23Tools.appendAutomationLog(
                module: "Чистка розыгрышей #1007",
                detail: "Отписка от отработавших промо-каналов: \(cleanedCount)",
                savedSeconds: cleanedCount * 15
            )
        }
    }

    // MARK: - 12. #1010 Live Donor -> Target Channel Auto-Mirror

    public static func rewriteMirroredPostText(
        originalText: String,
        replaceTag: String,
        stopWords: [String]
    ) -> (shouldSkipAsAd: Bool, rewrittenText: String, textChangedLength: Bool) {
        let lowerText = originalText.lowercased()
        for rawStop in stopWords {
            let cleanStop = rawStop.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !cleanStop.isEmpty && lowerText.contains(cleanStop) {
                return (true, originalText, false)
            }
        }
        let cleanReplacement = replaceTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanReplacement.isEmpty,
              let regex = try? NSRegularExpression(pattern: "@[A-Za-z0-9_]{4,32}") else {
            return (false, originalText, false)
        }
        let normalizedTag = cleanReplacement.hasPrefix("@") ? cleanReplacement : ("@" + cleanReplacement)
        let ns = originalText as NSString
        let replaced = regex.stringByReplacingMatches(
            in: originalText,
            options: [],
            range: NSRange(location: 0, length: ns.length),
            withTemplate: normalizedTag
        )
        return (false, replaced, (replaced as NSString).length != ns.length)
    }

    private static func tickLiveMirror(context: AccountContext, cfg: MTWave26Config) {
        let pairs = cfg.liveMirrorPairs
        guard !pairs.isEmpty else { return }
        let acquired = stateBox.withLock { st -> Bool in
            if st.isLiveMirrorInFlight {
                return false
            }
            st.isLiveMirrorInFlight = true
            return true
        }
        guard acquired else { return }

        let _ = (context.account.postbox.transaction { tx -> [(Int64, Int64, [Message])] in
            var batches: [(Int64, Int64, [Message])] = []
            for pair in pairs {
                let srcId = PeerId(pair.sourcePeerId)
                var freshMsgs: [Message] = []
                tx.scanTopMessages(peerId: srcId, namespace: Namespaces.Message.Cloud, limit: 8) { m in
                    if m.id.id > pair.lastMirroredMsgId {
                        let isService = m.media.contains { $0 is TelegramMediaAction }
                        if !isService {
                            freshMsgs.append(m)
                        }
                        return true
                    }
                    return false
                }
                if !freshMsgs.isEmpty {
                    batches.append((pair.sourcePeerId, pair.targetPeerId, freshMsgs.reversed()))
                }
            }
            return batches
        } |> deliverOnMainQueue).startStandalone(next: { batches in
            defer {
                stateBox.withLock { $0.isLiveMirrorInFlight = false }
            }
            guard !batches.isEmpty else { return }
            var updatedCfg = loadConfig()
            var cfgMutated = false

            for (srcRaw, dstRaw, chronologicalMessages) in batches {
                guard let pairIdx = updatedCfg.liveMirrorPairs.firstIndex(where: { $0.sourcePeerId == srcRaw && $0.targetPeerId == dstRaw }) else {
                    continue
                }
                let targetPeerId = PeerId(dstRaw)
                var outgoingQueue: [EnqueueMessage] = []
                var highestId = updatedCfg.liveMirrorPairs[pairIdx].lastMirroredMsgId

                for msg in chronologicalMessages {
                    if msg.id.id > highestId {
                        highestId = msg.id.id
                    }
                    // Initialize baseline silently if `lastMirroredMsgId == 0` so attaching a channel doesn't flood old posts
                    if updatedCfg.liveMirrorPairs[pairIdx].lastMirroredMsgId == 0 {
                        continue
                    }
                    if let enq = buildMirroredEnqueueMessage(
                        from: msg,
                        replaceTag: updatedCfg.liveMirrorReplaceTag,
                        stopWords: updatedCfg.liveMirrorStopWords
                    ) {
                        outgoingQueue.append(enq)
                    }
                }

                if highestId > updatedCfg.liveMirrorPairs[pairIdx].lastMirroredMsgId {
                    updatedCfg.liveMirrorPairs[pairIdx].lastMirroredMsgId = highestId
                    cfgMutated = true
                }

                if !outgoingQueue.isEmpty {
                    let _ = enqueueMessages(
                        account: context.account,
                        peerId: targetPeerId,
                        messages: outgoingQueue
                    ).startStandalone()
                    MTMediaTokWave23Tools.appendAutomationLog(
                        module: "Авто-зеркало #1010",
                        detail: "Переотправлено постов (обход noforwards): \(outgoingQueue.count)",
                        savedSeconds: outgoingQueue.count * 25
                    )
                }
            }

            if cfgMutated {
                saveConfig(updatedCfg)
            }
        })
    }

    private static func buildMirroredEnqueueMessage(
        from msg: Message,
        replaceTag: String,
        stopWords: [String]
    ) -> EnqueueMessage? {
        let outcome = rewriteMirroredPostText(
            originalText: msg.text,
            replaceTag: replaceTag,
            stopWords: stopWords
        )
        if outcome.shouldSkipAsAd {
            return nil
        }

        // Bypass `noforwards` / `isCopyProtected` by re-sending standalone media + clean entities
        var standaloneMedia: AnyMediaReference?
        for media in msg.media {
            if let img = media as? TelegramMediaImage {
                standaloneMedia = .standalone(media: img)
                break
            } else if let file = media as? TelegramMediaFile {
                standaloneMedia = .standalone(media: file)
                break
            }
        }

        if outcome.rewrittenText.isEmpty && standaloneMedia == nil {
            return nil
        }

        var outAttrs: [MessageAttribute] = []
        if !outcome.textChangedLength, let origEntities = msg.textEntitiesAttribute {
            let safeEntities = origEntities.entities.filter { entity in
                switch entity.type {
                case .Mention:
                    return replaceTag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                default:
                    return true
                }
            }
            if !safeEntities.isEmpty {
                outAttrs.append(TextEntitiesMessageAttribute(entities: safeEntities))
            }
        }

        return .message(
            text: outcome.rewrittenText,
            attributes: outAttrs,
            inlineStickers: [:],
            mediaReference: standaloneMedia,
            threadId: nil,
            replyToMessageId: nil,
            replyToStoryId: nil,
            localGroupingKey: nil,
            correlationId: nil,
            bubbleUpEmojiOrStickersets: []
        )
    }

    // MARK: - 13. #1038 Local Push Alert on `maxOutgoingReadId` Advance

    private static func tickReadPushMonitor(context: AccountContext, cfg: MTWave26Config) {
        let watchedRawIds = cfg.readPushPeerIds
        guard !watchedRawIds.isEmpty else { return }

        let _ = (context.account.postbox.transaction { tx -> [(Int64, String, Int32, Bool)] in
            var snapshots: [(Int64, String, Int32, Bool)] = []
            for raw in watchedRawIds {
                let pid = PeerId(raw)
                guard let maxOutRead = extractMaxOutgoingReadId(tx.getCombinedPeerReadState(pid)) else {
                    continue
                }
                let title = tx.getPeer(pid)?.debugDisplayTitle ?? "Диалог \(pid.id._internalGetInt64Value())"
                var hasRecentOutgoing = false
                tx.scanTopMessages(peerId: pid, namespace: Namespaces.Message.Cloud, limit: 8) { m in
                    if !m.flags.contains(.Incoming) && m.id.id <= maxOutRead {
                        hasRecentOutgoing = true
                        return false
                    }
                    return true
                }
                snapshots.append((raw, title, maxOutRead, hasRecentOutgoing))
            }
            return snapshots
        } |> deliverOnMainQueue).startStandalone(next: { snapshots in
            for (rawId, peerTitle, currentMaxOutRead, hasRecentOutgoing) in snapshots {
                let didAdvance = stateBox.withLock { st -> Bool in
                    guard let previous = st.lastOutgoingReadIds[rawId] else {
                        st.lastOutgoingReadIds[rawId] = currentMaxOutRead
                        return false
                    }
                    if currentMaxOutRead > previous {
                        st.lastOutgoingReadIds[rawId] = currentMaxOutRead
                        return hasRecentOutgoing
                    }
                    return false
                }
                if didAdvance {
                    deliverLocalReadPushNotification(context: context, peerTitle: peerTitle, rawPeerId: rawId)
                }
            }
        })
    }

    private static func deliverLocalReadPushNotification(context: AccountContext, peerTitle: String, rawPeerId: Int64) {
        let content = UNMutableNotificationContent()
        content.title = peerTitle
        content.body = "Собеседник только что прочитал ваше сообщение!"
        content.sound = .default

        let req = UNNotificationRequest(
            identifier: "mediatok.readpush.\(rawPeerId).\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)

        if UIApplication.shared.applicationState == .active {
            AudioServicesPlaySystemSound(1004)
            mtPresentNativeToast(
                context: context,
                text: "✓ \(peerTitle): собеседник только что прочитал ваше сообщение!"
            )
        }
        MTMediaTokWave23Tools.appendAutomationLog(
            module: "Пуш прочтения #1038",
            detail: "\(peerTitle) прочитал(а) ваше сообщение",
            savedSeconds: 20
        )
    }

    // MARK: - 14. #1039 Phantom Typing / Voice Recording Sniffer (`allPeerInputActivities()`)

    private static func armPhantomTypingSubscriber(context: AccountContext, enabled: Bool) {
        let accInt64 = context.account.id.int64
        if !enabled {
            let oldDisp = stateBox.withLock { st -> Disposable? in
                let d = st.inputActivitiesDisposable
                st.inputActivitiesDisposable = nil
                st.inputActivitiesAccountId = nil
                st.activeTyping.removeAll()
                return d
            }
            oldDisp?.dispose()
            return
        }

        let needsBind = stateBox.withLock { st -> Bool in
            return st.inputActivitiesDisposable == nil || st.inputActivitiesAccountId != accInt64
        }
        guard needsBind else { return }

        let prevDisp = stateBox.withLock { st -> Disposable? in
            let old = st.inputActivitiesDisposable
            st.inputActivitiesAccountId = accInt64
            return old
        }
        prevDisp?.dispose()

        let disposable = (context.account.allPeerInputActivities()
        |> deliverOnMainQueue).start(next: { activitiesMap in
            handleInputActivitiesSnapshot(context: context, activitiesMap: activitiesMap)
        })
        stateBox.withLock { $0.inputActivitiesDisposable = disposable }
    }

    private static func describeInputActivity(_ activity: PeerInputActivity) -> String? {
        switch activity {
        case .typingText:
            return "Печатал(а)"
        case .recordingVoice:
            return "Записывал(а) ГС"
        case .recordingInstantVideo, .uploadingInstantVideo:
            return "Записывал(а) кружок"
        case .uploadingPhoto, .uploadingVideo, .uploadingFile:
            return "Отправлял(а) медиа"
        default:
            return nil
        }
    }

    private static func handleInputActivitiesSnapshot(
        context: AccountContext,
        activitiesMap: [PeerActivitySpace: [(PeerId, PeerInputActivity)]]
    ) {
        let now = Date().timeIntervalSince1970
        var currentlyActiveKeys = Set<String>()

        for (space, items) in activitiesMap {
            let chatPeerId = space.peerId
            for (actorPeerId, activity) in items {
                guard actorPeerId != context.account.peerId,
                      let label = describeInputActivity(activity) else {
                    continue
                }
                let key = "\(chatPeerId.toInt64())_\(actorPeerId.toInt64())"
                currentlyActiveKeys.insert(key)
                stateBox.withLock { st in
                    if var existing = st.activeTyping[key] {
                        existing.lastSeenAt = now
                        existing.kindLabel = label
                        existing.verificationScheduled = false
                        st.activeTyping[key] = existing
                    } else {
                        st.activeTyping[key] = ActiveTypingTracker(
                            chatPeerId: chatPeerId,
                            actorPeerId: actorPeerId,
                            kindLabel: label,
                            startedAt: now,
                            lastSeenAt: now,
                            verificationScheduled: false
                        )
                    }
                }
            }
        }

        // Any session that just disappeared schedules a 12-second check for whether a message arrived
        let endedKeys = stateBox.withLock { st -> [String] in
            var toSchedule: [String] = []
            for (key, var tracker) in st.activeTyping where !currentlyActiveKeys.contains(key) && !tracker.verificationScheduled {
                tracker.verificationScheduled = true
                st.activeTyping[key] = tracker
                toSchedule.append(key)
            }
            return toSchedule
        }

        for key in endedKeys {
            DispatchQueue.main.asyncAfter(deadline: .now() + 12.0) {
                finalizePhantomTypingSessionIfNeeded(context: context, sessionKey: key)
            }
        }
    }

    private static func finalizePhantomTypingSessionIfNeeded(context: AccountContext, sessionKey: String) {
        let now = Date().timeIntervalSince1970
        let maybeFinished = stateBox.withLock { st -> ActiveTypingTracker? in
            guard let tracker = st.activeTyping[sessionKey] else { return nil }
            // If peer resumed typing during the 12s grace window, keep session alive
            if !tracker.verificationScheduled || (now - tracker.lastSeenAt) < 11.0 {
                return nil
            }
            st.activeTyping.removeValue(forKey: sessionKey)
            return tracker
        }
        guard let tracker = maybeFinished else { return }

        // Minimum meaningful typing duration (Telegram typing pulse lasts ~5-6s)
        let rawDuration = max(5, Int(round(max(5.0, tracker.lastSeenAt - tracker.startedAt + 4.0))))
        let minMsgTimestamp = Int32(tracker.startedAt) - 2

        let _ = (context.account.postbox.transaction { tx -> (didSendMessage: Bool, displayTitle: String) in
            var sent = false
            tx.scanTopMessages(peerId: tracker.chatPeerId, namespace: Namespaces.Message.Cloud, limit: 8) { m in
                if m.flags.contains(.Incoming) && m.timestamp >= minMsgTimestamp {
                    if tracker.chatPeerId.namespace == Namespaces.Peer.CloudUser || m.author?.id == tracker.actorPeerId {
                        sent = true
                        return false
                    }
                }
                return true
            }
            let actorTitle = tx.getPeer(tracker.actorPeerId)?.debugDisplayTitle ?? "Пользователь"
            let chatTitle = tx.getPeer(tracker.chatPeerId)?.debugDisplayTitle ?? actorTitle
            let combinedTitle = (tracker.chatPeerId == tracker.actorPeerId) ? actorTitle : "\(actorTitle) (\(chatTitle))"
            return (sent, combinedTitle)
        } |> deliverOnMainQueue).startStandalone(next: { info in
            guard !info.didSendMessage else { return }
            let entry = MTPhantomTypingEntry(
                id: "\(sessionKey)_\(Int(tracker.startedAt))",
                peerId: tracker.chatPeerId.toInt64(),
                peerTitle: info.displayTitle,
                activityLabel: tracker.kindLabel,
                durationSeconds: rawDuration,
                startedUnix: Int(tracker.startedAt)
            )
            appendPhantomTypingEntry(entry)
            MTMediaTokWave23Tools.appendAutomationLog(
                module: "Фантомный набор #1039",
                detail: "\(info.displayTitle): \(tracker.kindLabel) \(rawDuration) сек — ничего не отправлено",
                savedSeconds: 15
            )
        })
    }

    public static func loadPhantomTypingEntries() -> [MTPhantomTypingEntry] {
        guard let data = UserDefaults.standard.data(forKey: phantomLogKey),
              let decoded = try? JSONDecoder().decode([MTPhantomTypingEntry].self, from: data) else {
            return []
        }
        return decoded
    }

    private static func appendPhantomTypingEntry(_ entry: MTPhantomTypingEntry) {
        var list = loadPhantomTypingEntries()
        list.insert(entry, at: 0)
        if list.count > 180 {
            list = Array(list.prefix(180))
        }
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: phantomLogKey)
        }
    }

    // MARK: - 15. #1727 Eternal On-Disk Moderator Log (`channelAdminEventLog`)

    private static func eternalAdminLogFileURL(for peerId: PeerId) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("MediaTok_EternalAdminLog", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("adminlog_\(peerId.toInt64()).json")
    }

    public static func loadEternalAdminLog(for peerId: PeerId) -> [MTEternalAdminLogEntry] {
        let url = eternalAdminLogFileURL(for: peerId)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([MTEternalAdminLogEntry].self, from: data) else {
            return []
        }
        return decoded
    }

    private static func saveEternalAdminLog(_ entries: [MTEternalAdminLogEntry], for peerId: PeerId) {
        let url = eternalAdminLogFileURL(for: peerId)
        let sorted = entries.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            return lhs.eventId > rhs.eventId
        }
        let capped = sorted.count > 2000 ? Array(sorted.prefix(2000)) : sorted
        if let data = try? JSONEncoder().encode(capped) {
            try? data.write(to: url, options: [.atomic])
        }
    }

    public static func syncEternalAdminLog(
        context: AccountContext,
        peerId: PeerId,
        completion: ((Int, Int) -> Void)? = nil
    ) {
        DispatchQueue.main.async {
            let rawPeer = peerId.toInt64()
            let alreadyActive = stateBox.withLock { st -> Bool in
                if let cb = completion {
                    st.adminLogSyncCompletions[rawPeer, default: []].append(cb)
                }
                return st.activeAdminLogDisposables[rawPeer] != nil
            }
            if alreadyActive {
                return
            }

            let logCtx = context.engine.peers.channelAdminEventLog(peerId: peerId)
            let disp = MetaDisposable()
            stateBox.withLock { st in
                st.activeAdminLogContexts[rawPeer] = logCtx
                st.activeAdminLogDisposables[rawPeer] = disp
            }

            disp.set((logCtx.get()
            |> filter { snapshot in
                let (_, _, updateType, hasEntries) = snapshot
                if case .initial = updateType, !hasEntries {
                    return false
                }
                return hasEntries
            }
            |> take(1)
            |> timeout(10.0, queue: .mainQueue(), alternate: .single(([], false, .generic, true)))
            |> deliverOnMainQueue).start(next: { snapshot in
                let liveEntries = snapshot.0
                var existing = loadEternalAdminLog(for: peerId)
                var knownEventIds = Set(existing.map { $0.eventId })
                var newlyArchived = 0

                for item in liveEntries {
                    if knownEventIds.contains(item.event.id) {
                        continue
                    }
                    let converted = convertAdminLogEntry(item)
                    existing.append(converted)
                    knownEventIds.insert(item.event.id)
                    newlyArchived += 1
                }

                if newlyArchived > 0 {
                    saveEternalAdminLog(existing, for: peerId)
                }

                let callbacks = stateBox.withLock { st -> [(Int, Int) -> Void] in
                    st.activeAdminLogContexts.removeValue(forKey: rawPeer)
                    st.activeAdminLogDisposables.removeValue(forKey: rawPeer)
                    return st.adminLogSyncCompletions.removeValue(forKey: rawPeer) ?? []
                }
                for cb in callbacks {
                    cb(newlyArchived, existing.count)
                }
            }))

            logCtx.loadMoreEntries()
        }
    }

    private static func tickAutoEternalAdminLog(context: AccountContext, cfg: MTWave26Config, nowSec: Int) {
        for rawPeer in cfg.autoSyncAdminLogPeerIds {
            let shouldSync = stateBox.withLock { st -> Bool in
                let last = st.lastAutoAdminSyncUnix[rawPeer] ?? 0
                if nowSec - last >= 900 {
                    st.lastAutoAdminSyncUnix[rawPeer] = nowSec
                    return true
                }
                return false
            }
            if shouldSync {
                syncEternalAdminLog(context: context, peerId: PeerId(rawPeer), completion: nil)
            }
        }
    }

    private static func convertAdminLogEntry(_ item: ChannelAdminEventLogEntry) -> MTEternalAdminLogEntry {
        let ev = item.event
        let adminName = item.peers[ev.peerId]?.debugDisplayTitle ?? "Админ \(ev.peerId.id._internalGetInt64Value())"
        var kind = "action"
        var summary = "Действие модератора"
        var deletedBody: String?
        var prevBody: String?

        switch ev.action {
        case let .deleteMessage(msg):
            kind = "delete"
            let authorLabel = msg.author?.debugDisplayTitle ?? item.peers[msg.id.peerId]?.debugDisplayTitle ?? "Автор"
            let mediaTag = describeMessageMediaShort(msg)
            let textSnippet = msg.text.isEmpty ? mediaTag : msg.text
            summary = "Удалил(а) пост от «\(authorLabel)»\(mediaTag.isEmpty ? "" : " \(mediaTag)")"
            deletedBody = textSnippet.isEmpty ? "[Сообщение без текста]" : textSnippet
        case let .editMessage(prev, new):
            kind = "edit"
            summary = "Изменил(а) пост #\(new.id.id)"
            prevBody = prev.text
            deletedBody = new.text
        case let .participantToggleBan(_, newPart):
            kind = "ban"
            let targetName = newPart.peer.debugDisplayTitle
            summary = "Изменил(а) ограничения / бан участника «\(targetName)»"
        case let .participantToggleAdmin(_, newPart):
            kind = "admin"
            summary = "Изменил(а) права админа «\(newPart.peer.debugDisplayTitle)»"
        case let .changeTitle(prev, new):
            kind = "title"
            summary = "Сменил(а) название: «\(prev)» → «\(new)»"
        case let .changeAbout(prev, new):
            kind = "about"
            summary = "Изменил(а) описание канала"
            prevBody = prev
            deletedBody = new
        case let .changeUsername(prev, new):
            kind = "username"
            summary = "Сменил(а) @username: @\(prev) → @\(new)"
        case let .updatePinned(maybeMsg):
            kind = "pin"
            if let m = maybeMsg {
                summary = "Закрепил(а): \(String(m.text.prefix(80)))"
            } else {
                summary = "Открепил(а) сообщение"
            }
        case let .toggleCopyProtection(enabled):
            kind = "noforwards"
            summary = enabled ? "Включил(а) запрет копирования (noforwards)" : "Выключил(а) запрет копирования"
        case let .updateSlowmode(_, updated):
            kind = "slowmode"
            summary = "Изменил(а) медленный режим: \(updated ?? 0) сек"
        case .participantJoin:
            kind = "join"
            summary = "Вступил(а) в чат/канал"
        case .participantLeave:
            kind = "leave"
            summary = "Покинул(а) чат/канал"
        default:
            kind = "other"
            summary = "Модераторское событие #\(ev.id)"
        }

        return MTEternalAdminLogEntry(
            eventId: ev.id,
            date: ev.date,
            adminPeerId: ev.peerId.toInt64(),
            adminName: adminName,
            kind: kind,
            summary: summary,
            deletedText: deletedBody,
            previousText: prevBody
        )
    }

    private static func describeMessageMediaShort(_ msg: Message) -> String {
        for m in msg.media {
            if m is TelegramMediaImage { return "[Фото]" }
            if let f = m as? TelegramMediaFile {
                if f.isVoice { return "[ГС]" }
                if f.isInstantVideo { return "[Кружок]" }
                if f.isVideo { return "[Видео]" }
                return "[Файл: \(f.fileName ?? "документ")]"
            }
            if m is TelegramMediaPoll { return "[Опрос]" }
            if m is TelegramMediaGiveaway { return "[Розыгрыш]" }
        }
        return ""
    }

    // MARK: - 16. #1749 Multi-Account `777000` Login Watchdog & Active Session Lockdown

    private static func armMultiAccountWatchdog(context: AccountContext, cfg: MTWave26Config) {
        let shouldBind = stateBox.withLock { $0.activeAccountsDisposable == nil }
        if shouldBind {
            let disp = (context.sharedContext.activeAccountContexts
            |> deliverOnMainQueue).start(next: { tuple in
                let accountsList = tuple.accounts.map { ($0.0, $0.1) }
                stateBox.withLock { st in
                    st.multiAccountContexts = accountsList
                }
                if loadConfig().sessionLockdownActive {
                    startSessionLockdownSweepLoop(accounts: accountsList)
                }
            })
            stateBox.withLock { $0.activeAccountsDisposable = disp }
        }

        DispatchQueue.main.async {
            if cfg.sessionLockdownActive {
                let accs = stateBox.withLock { st -> [(AccountRecordId, AccountContext)] in
                    return st.multiAccountContexts.isEmpty ? [(context.account.id, context)] : st.multiAccountContexts
                }
                startSessionLockdownSweepLoop(accounts: accs)
            } else {
                stopSessionLockdownSweepLoop()
            }
        }
    }

    private static func tick777000AttackWatchdog(primaryContext: AccountContext, nowSec: Int) {
        let accounts = stateBox.withLock { st -> [(AccountRecordId, AccountContext)] in
            return st.multiAccountContexts.isEmpty ? [(primaryContext.account.id, primaryContext)] : st.multiAccountContexts
        }
        let servicePeerId = PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(777000))

        for (_, accCtx) in accounts {
            let accPeerRaw = accCtx.account.peerId.id._internalGetInt64Value()
            let _ = (accCtx.account.postbox.transaction { tx -> [(String, String, String)] in
                var alerts: [(String, String, String)] = []
                let ownTitle = tx.getPeer(accCtx.account.peerId)?.debugDisplayTitle ?? "ID \(accPeerRaw)"
                tx.scanTopMessages(peerId: servicePeerId, namespace: Namespaces.Message.Cloud, limit: 3) { m in
                    if m.flags.contains(.Incoming) && (nowSec - Int(m.timestamp)) < 90 && (nowSec - Int(m.timestamp)) >= -30 {
                        let low = m.text.lowercased()
                        let hasCodeWord = low.contains("code") || low.contains("код") || low.contains("login") || low.contains("вход")
                        let hasFiveDigits = m.text.range(of: "\\b[0-9]{5}\\b", options: .regularExpression) != nil
                        if hasCodeWord && hasFiveDigits {
                            let uniqueKey = "\(accCtx.account.id.int64)_\(m.id.id)"
                            alerts.append((uniqueKey, ownTitle, String(m.text.prefix(180))))
                        }
                    }
                    return true
                }
                return alerts
            } |> deliverOnMainQueue).startStandalone(next: { hits in
                let seenDefaultsKey = "mediatok.wave26.seen_777000_ids.v1"
                for (uniqueKey, accountName, snippet) in hits {
                    let isFirstAlert = stateBox.withLock { st -> Bool in
                        if st.seen777000AlertIds.isEmpty {
                            let saved = UserDefaults.standard.stringArray(forKey: seenDefaultsKey) ?? []
                            st.seen777000AlertIds.formUnion(saved)
                        }
                        if st.seen777000AlertIds.contains(uniqueKey) { return false }
                        st.seen777000AlertIds.insert(uniqueKey)
                        let persisted = Array(st.seen777000AlertIds.suffix(60))
                        UserDefaults.standard.set(persisted, forKey: seenDefaultsKey)
                        return true
                    }
                    guard isFirstAlert else { continue }
                    AudioServicesPlaySystemSound(1005)
                    mtPresentNativeAlert(
                        context: primaryContext,
                        title: "ТРЕВОГА #1749: ВХОД ПО КОДУ 777000!",
                        text: "На аккаунт «\(accountName)» только что пришёл код авторизации от Telegram (777000).\n\nЕсли это ВЫ входите с другого устройства — нажмите «Отмена», ничего не будет сброшено.\nЕсли это НЕ вы — включите Session Lockdown, чтобы сбросить свежие чужие сессии (доступно если текущему клиенту >24ч).",
                        confirmTitle: "Session Lockdown!",
                        destructive: true,
                        confirmAction: {
                            var c = loadConfig()
                            c.sessionLockdownActive = true
                            c.lockdownPausedUntilUnix = 0
                            c.lockdownEnabledAtUnix = Int(Date().timeIntervalSince1970)
                            saveConfig(c)
                            terminateForeignSessionsNow(context: primaryContext, onlyFresh: true)
                        }
                    )
                    let _ = snippet
                    MTMediaTokWave23Tools.appendAutomationLog(
                        module: "Сторож 777000 #1749",
                        detail: "Пойман код входа на аккаунте «\(accountName)»",
                        savedSeconds: 180
                    )
                }
            })
        }
    }

    public static func isSessionWhitelisted(
        deviceModel: String,
        appName: String,
        platform: String,
        ip: String,
        whitelist: [String]
    ) -> Bool {
        guard !whitelist.isEmpty else { return false }
        let haystacks = [
            deviceModel.lowercased(),
            appName.lowercased(),
            platform.lowercased(),
            ip.lowercased(),
            "\(deviceModel) \(appName) \(platform) \(ip)".lowercased()
        ]
        for raw in whitelist {
            let needle = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !needle.isEmpty else { continue }
            if haystacks.contains(where: { $0.contains(needle) }) {
                return true
            }
        }
        return false
    }

    public static func isLockdownPaused(cfg: MTWave26Config = loadConfig(), nowSec: Int = Int(Date().timeIntervalSince1970)) -> Bool {
        return cfg.lockdownPausedUntilUnix > nowSec
    }

    public static func remainingLockdownPauseSeconds(cfg: MTWave26Config = loadConfig(), nowSec: Int = Int(Date().timeIntervalSince1970)) -> Int {
        return max(0, cfg.lockdownPausedUntilUnix - nowSec)
    }

    public static func pauseLockdownForTenMinutes(context: AccountContext? = nil, from controller: ViewController? = nil) {
        var cfg = loadConfig()
        cfg.lockdownPausedUntilUnix = Int(Date().timeIntervalSince1970) + 600
        saveConfig(cfg)
        if let context {
            mtPresentNativeToast(
                context: context,
                from: controller,
                text: "Lockdown на паузе на 10 мин — можно войти с другого устройства"
            )
        }
    }

    public static func resumeLockdownNow(context: AccountContext? = nil, from controller: ViewController? = nil) {
        var cfg = loadConfig()
        cfg.lockdownPausedUntilUnix = 0
        saveConfig(cfg)
        if let context {
            mtPresentNativeToast(
                context: context,
                from: controller,
                text: "Пауза Lockdown снята — авто-защита активна"
            )
        }
    }

    private static func startSessionLockdownSweepLoop(accounts: [(AccountRecordId, AccountContext)]) {
        for (recId, accCtx) in accounts {
            let key = recId.int64
            let alreadyBound = stateBox.withLock { $0.lockdownContexts[key] != nil }
            if alreadyBound { continue }

            let sessionsCtx = accCtx.engine.privacy.activeSessions()
            let accLabel = "Аккаунт \(accCtx.account.peerId.id._internalGetInt64Value())"
            let disp = (sessionsCtx.state
            |> deliverOnMainQueue).start(next: { state in
                var cfg = loadConfig()
                guard cfg.sessionLockdownActive else { return }
                let nowSec = Int(Date().timeIntervalSince1970)
                if cfg.lockdownEnabledAtUnix <= 0 {
                    cfg.lockdownEnabledAtUnix = nowSec
                    saveConfig(cfg)
                    return
                }
                guard !isLockdownPaused(cfg: cfg, nowSec: nowSec) else { return }
                // Telegram forbids terminating other sessions while current session is < 24h old
                if let currentSession = state.sessions.first(where: { $0.isCurrent }),
                   currentSession.creationDate > 0,
                   (nowSec - Int(currentSession.creationDate)) < 86400 {
                    return
                }
                let windowSec = cfg.lockdownFreshWindowSeconds
                // Never auto-kick sessions that already existed before Lockdown was enabled
                let minCreationUnix = cfg.lockdownEnabledAtUnix

                for session in state.sessions where !session.isCurrent && session.hash != 0 {
                    if session.creationDate > 0,
                       Int(session.creationDate) < minCreationUnix {
                        continue
                    }
                    let isFresh = (nowSec - Int(session.creationDate)) <= windowSec
                    let isPending = session.flags.contains(.passwordPending)
                    guard isFresh || isPending else { continue }

                    if isSessionWhitelisted(
                        deviceModel: session.deviceModel,
                        appName: session.appName,
                        platform: session.platform,
                        ip: session.ip,
                        whitelist: cfg.lockdownWhitelist
                    ) {
                        continue
                    }

                    let shouldTerminate = stateBox.withLock { st -> Bool in
                        if st.terminatedSessionHashes.contains(session.hash) { return false }
                        st.terminatedSessionHashes.insert(session.hash)
                        return true
                    }
                    guard shouldTerminate else { continue }

                    let deviceSummary = "\(session.deviceModel) · \(session.appName) \(session.appVersion)"
                    let ipAndRegion = "\(session.ip) (\(session.country))"
                    let _ = (sessionsCtx.remove(hash: session.hash)
                    |> deliverOnMainQueue).start(error: { err in
                        switch err {
                        case .freshReset:
                            appendLockdownLog(MTSessionLockdownLogEntry(
                                timestamp: nowSec,
                                accountLabel: accLabel,
                                deviceSummary: "⚠️ Отказ Telegram (<24ч): \(deviceSummary)",
                                ipAndRegion: "FRESH_RESET_AUTHORISATION_FORBIDDEN · \(ipAndRegion)"
                            ))
                            mtPresentNativeToast(
                                context: accCtx,
                                text: "Telegram отклонил сброс (<24ч, FRESH_RESET_AUTHORISATION_FORBIDDEN): сессия этого iPhone слишком новая"
                            )
                        case .generic:
                            let _ = stateBox.withLock { $0.terminatedSessionHashes.remove(session.hash) }
                        }
                    }, completed: {
                        appendLockdownLog(MTSessionLockdownLogEntry(
                            timestamp: nowSec,
                            accountLabel: accLabel,
                            deviceSummary: deviceSummary,
                            ipAndRegion: ipAndRegion
                        ))
                        mtPresentNativeToast(
                            context: accCtx,
                            text: "Lockdown #1749: сброшена чужая сессия \(session.deviceModel) (\(session.ip))"
                        )
                    })
                }
            })

            stateBox.withLock { st in
                st.lockdownContexts[key] = sessionsCtx
                st.lockdownDisposables[key] = disp
            }
        }
    }

    private static func stopSessionLockdownSweepLoop() {
        let disposables = stateBox.withLock { st -> [Disposable] in
            let all = Array(st.lockdownDisposables.values)
            st.lockdownDisposables.removeAll()
            st.lockdownContexts.removeAll()
            return all
        }
        for d in disposables {
            d.dispose()
        }
    }

    public static func terminateForeignSessionsNow(context: AccountContext, onlyFresh: Bool) {
        DispatchQueue.main.async {
            let accounts = stateBox.withLock { st -> [(AccountRecordId, AccountContext)] in
                return st.multiAccountContexts.isEmpty ? [(context.account.id, context)] : st.multiAccountContexts
            }
            let nowSec = Int(Date().timeIntervalSince1970)
            let cfg = loadConfig()
            let freshWindow = cfg.lockdownFreshWindowSeconds
            let whitelist = cfg.lockdownWhitelist

            for (_, accCtx) in accounts {
                let sessionsCtx = accCtx.engine.privacy.activeSessions()
                let accLabel = "Аккаунт \(accCtx.account.peerId.id._internalGetInt64Value())"
                let _ = (sessionsCtx.state
                |> filter { !$0.isLoadingMore }
                |> take(1)
                |> deliverOnMainQueue).startStandalone(next: { state in
                    if let currentSession = state.sessions.first(where: { $0.isCurrent }),
                       currentSession.creationDate > 0 {
                        let ageSec = nowSec - Int(currentSession.creationDate)
                        if ageSec < 86400 {
                            let remSec = max(60, 86400 - ageSec)
                            let remH = remSec / 3600
                            let remM = (remSec % 3600) / 60
                            mtPresentNativeToast(
                                context: context,
                                text: "Ограничение Telegram (24ч): текущей сессии меньше суток (осталось \(remH)ч \(remM)м) — сброс сессий пока недоступен"
                            )
                            return
                        }
                    }

                    if !onlyFresh && whitelist.isEmpty {
                        let _ = (sessionsCtx.removeOther()
                        |> deliverOnMainQueue).start(error: { err in
                            if case .freshReset = err {
                                appendLockdownLog(MTSessionLockdownLogEntry(
                                    timestamp: nowSec,
                                    accountLabel: accLabel,
                                    deviceSummary: "⚠️ Отказ Telegram (<24ч): сброс всех сессий",
                                    ipAndRegion: "FRESH_RESET_AUTHORISATION_FORBIDDEN"
                                ))
                                mtPresentNativeAlert(
                                    context: context,
                                    title: "Ограничение Telegram (24 часа)",
                                    text: "Сервер Telegram вернул FRESH_RESET_AUTHORISATION_FORBIDDEN: завершать другие сессии нельзя с устройства, авторизованного менее 24 часов назад. Подождите 24 часа с момента входа на этом iPhone."
                                )
                            } else {
                                mtPresentNativeToast(context: context, text: "Не удалось сбросить сторонние сессии")
                            }
                        }, completed: {
                            appendLockdownLog(MTSessionLockdownLogEntry(
                                timestamp: nowSec,
                                accountLabel: accLabel,
                                deviceSummary: "Полный сброс всех сторонних сессий",
                                ipAndRegion: "Все IP кроме текущего"
                            ))
                            mtPresentNativeToast(context: context, text: "Все чужие сессии на всех аккаунтах сброшены (#1749)")
                        })
                        return
                    }

                    var targets: [RecentAccountSession] = []
                    var skippedWhitelisted = 0
                    for s in state.sessions where !s.isCurrent && s.hash != 0 {
                        if isSessionWhitelisted(
                            deviceModel: s.deviceModel,
                            appName: s.appName,
                            platform: s.platform,
                            ip: s.ip,
                            whitelist: whitelist
                        ) {
                            skippedWhitelisted += 1
                            continue
                        }
                        if !onlyFresh || (nowSec - Int(s.creationDate)) <= freshWindow || s.flags.contains(.passwordPending) {
                            targets.append(s)
                        }
                    }
                    guard !targets.isEmpty else {
                        let suffix = skippedWhitelisted > 0 ? " (защищено белым списком: \(skippedWhitelisted))" : ""
                        mtPresentNativeToast(
                            context: context,
                            text: "Lockdown (#1749): сессий к сбросу нет\(suffix)"
                        )
                        return
                    }
                    let statsBox = MTWave26Box<(dropped: Int, freshBlocked: Bool, pending: Int)>((0, false, targets.count))
                    for s in targets {
                        let _ = (sessionsCtx.remove(hash: s.hash)
                        |> deliverOnMainQueue).start(error: { err in
                            let isDone = statsBox.withLock { st -> (Bool, Int, Bool) in
                                if case .freshReset = err {
                                    st.freshBlocked = true
                                }
                                st.pending -= 1
                                return (st.pending <= 0, st.dropped, st.freshBlocked)
                            }
                            if case .freshReset = err {
                                appendLockdownLog(MTSessionLockdownLogEntry(
                                        timestamp: nowSec,
                                        accountLabel: accLabel,
                                        deviceSummary: "⚠️ Отказ Telegram (<24ч): \(s.deviceModel) · \(s.appName)",
                                        ipAndRegion: "FRESH_RESET_AUTHORISATION_FORBIDDEN · \(s.ip)"
                                    ))
                                }
                                if isDone.0 {
                                    if isDone.2 {
                                        mtPresentNativeAlert(
                                            context: context,
                                            title: "Ограничение Telegram (24 часа)",
                                            text: "Telegram отклонил сброс (FRESH_RESET_AUTHORISATION_FORBIDDEN), т.к. текущая сессия моложе 24 часов. Завершено: \(isDone.1)."
                                        )
                                    } else {
                                        mtPresentNativeToast(context: context, text: "Session Lockdown (#1749): сброшено сессий: \(isDone.1)")
                                    }
                                }
                            }, completed: {
                                appendLockdownLog(MTSessionLockdownLogEntry(
                                    timestamp: nowSec,
                                    accountLabel: accLabel,
                                    deviceSummary: "\(s.deviceModel) · \(s.appName)",
                                    ipAndRegion: "\(s.ip) (\(s.country))"
                                ))
                                let isDone = statsBox.withLock { st -> (Bool, Int, Bool) in
                                    st.dropped += 1
                                    st.pending -= 1
                                    return (st.pending <= 0, st.dropped, st.freshBlocked)
                                }
                                if isDone.0 {
                                    if isDone.2 {
                                        mtPresentNativeAlert(
                                            context: context,
                                            title: "Ограничение Telegram (24 часа)",
                                            text: "Часть сбросов отклонена Telegram (FRESH_RESET_AUTHORISATION_FORBIDDEN, <24ч). Завершено: \(isDone.1)."
                                        )
                                    } else {
                                        let suffix = skippedWhitelisted > 0 ? " (белый список защитил: \(skippedWhitelisted))" : ""
                                        mtPresentNativeToast(context: context, text: "Session Lockdown (#1749): сброшено сессий: \(isDone.1)\(suffix)")
                                    }
                                }
                            })
                        }
                    })
            }
        }
    }

    public static func loadLockdownLogs() -> [MTSessionLockdownLogEntry] {
        guard let data = UserDefaults.standard.data(forKey: lockdownLogKey),
              let arr = try? JSONDecoder().decode([MTSessionLockdownLogEntry].self, from: data) else {
            return []
        }
        return arr
    }

    private static func appendLockdownLog(_ item: MTSessionLockdownLogEntry) {
        var arr = loadLockdownLogs()
        arr.insert(item, at: 0)
        if arr.count > 100 { arr = Array(arr.prefix(100)) }
        if let data = try? JSONEncoder().encode(arr) {
            UserDefaults.standard.set(data, forKey: lockdownLogKey)
        }
    }

    // MARK: - 16B. Built-in Working MTProto / SOCKS5 Proxies (1-Tap, Zero VPN Entitlement)

    private static let publicProxyFeedURLs: [String] = [
        "https://raw.githubusercontent.com/SoliSpirit/mtproto/master/all_proxies.txt",
        "https://raw.githubusercontent.com/ALIILAPRO/MTProtoProxy/main/mtproto.txt",
        "https://raw.githubusercontent.com/hookzof/socks5_list/master/tg/mtproto.json",
        "https://raw.githubusercontent.com/hookzof/socks5_list/master/tg/socks.json"
    ]

    public static func decodeProxySecret(_ raw: String) -> Data? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // 1) Standard hex MTProto secret (32+ even hex chars, including dd... / ee... Fake-TLS)
        if trimmed.count >= 32, trimmed.count % 2 == 0, trimmed.allSatisfy({ $0.isHexDigit }) {
            var bytes = Data(capacity: trimmed.count / 2)
            var idx = trimmed.startIndex
            while idx < trimmed.endIndex {
                let next = trimmed.index(idx, offsetBy: 2)
                guard let byte = UInt8(trimmed[idx ..< next], radix: 16) else { return nil }
                bytes.append(byte)
                idx = next
            }
            return bytes.count >= 16 ? bytes : nil
        }
        // 2) Base64 / Base64URL encoded MTProto secret
        var b64 = trimmed
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem != 0 {
            b64 += String(repeating: "=", count: 4 - rem)
        }
        if let decoded = Data(base64Encoded: b64), decoded.count >= 16 {
            return decoded
        }
        return nil
    }

    public static func parseBuiltInProxyLink(_ raw: String) -> MTBuiltInProxyNode? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let comps = URLComponents(string: trimmed),
           let items = comps.queryItems,
           let server = items.first(where: { $0.name == "server" })?.value?.trimmingCharacters(in: .whitespacesAndNewlines),
           !server.isEmpty,
           let portStr = items.first(where: { $0.name == "port" })?.value,
           let port = Int32(portStr),
           port > 0 && port <= 65535 {
            let hostLower = (comps.host ?? "").lowercased()
            let pathLower = comps.path.lowercased()
            if let secret = items.first(where: { $0.name == "secret" })?.value?.trimmingCharacters(in: .whitespacesAndNewlines),
               !secret.isEmpty,
               decodeProxySecret(secret) != nil {
                let kindLabel = secret.lowercased().hasPrefix("ee") ? "MTProto TLS" : "MTProto"
                return MTBuiltInProxyNode(host: server, port: port, secretHex: secret, label: kindLabel)
            }
            if hostLower == "socks" || pathLower.contains("socks") {
                let user = items.first(where: { $0.name == "user" })?.value
                let pass = items.first(where: { $0.name == "pass" })?.value
                return MTBuiltInProxyNode(host: server, port: port, username: user, password: pass, label: "SOCKS5")
            }
        }

        // Bare host:port:secret or host:port
        let parts = trimmed.split(separator: ":").map(String.init)
        if parts.count == 3, let port = Int32(parts[1]), port > 0 && port <= 65535, decodeProxySecret(parts[2]) != nil {
            let kindLabel = parts[2].lowercased().hasPrefix("ee") ? "MTProto TLS" : "MTProto"
            return MTBuiltInProxyNode(host: parts[0], port: port, secretHex: parts[2], label: kindLabel)
        }
        if parts.count == 2, !parts[0].contains("/"), let port = Int32(parts[1]), port > 0 && port <= 65535 {
            return MTBuiltInProxyNode(host: parts[0], port: port, label: "SOCKS5")
        }
        return nil
    }

    public static func loadCachedBuiltInProxies() -> [MTBuiltInProxyNode] {
        guard let data = UserDefaults.standard.data(forKey: cachedProxiesKey),
              let arr = try? JSONDecoder().decode([MTBuiltInProxyNode].self, from: data) else {
            return []
        }
        return arr
    }

    private static func saveCachedBuiltInProxies(_ list: [MTBuiltInProxyNode]) {
        if let data = try? JSONEncoder().encode(Array(list.prefix(40))) {
            UserDefaults.standard.set(data, forKey: cachedProxiesKey)
        }
    }

    private static func parseProxyFeedPayload(_ data: Data) -> [MTBuiltInProxyNode] {
        var found: [MTBuiltInProxyNode] = []
        // 1) Try JSON array format ([{"host"/"ip": ..., "port": ..., "secret": ...}])
        if let jsonArr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            for obj in jsonArr {
                let host = ((obj["host"] as? String) ?? (obj["ip"] as? String) ?? (obj["server"] as? String) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !host.isEmpty else { continue }
                let portVal: Int32?
                if let p = obj["port"] as? Int {
                    portVal = Int32(exactly: p)
                } else if let p = obj["port"] as? NSNumber {
                    portVal = Int32(exactly: p.int64Value)
                } else if let s = obj["port"] as? String {
                    portVal = Int32(s)
                } else {
                    portVal = nil
                }
                guard let port = portVal, port > 0 && port <= 65535 else { continue }
                let country = (obj["country"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if let secret = (obj["secret"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !secret.isEmpty,
                   decodeProxySecret(secret) != nil {
                    let proto = secret.lowercased().hasPrefix("ee") ? "MTProto TLS" : "MTProto"
                    let lbl = country.isEmpty ? proto : "\(country) · \(proto)"
                    found.append(MTBuiltInProxyNode(host: host, port: port, secretHex: secret, label: lbl))
                } else {
                    let user = obj["user"] as? String
                    let pass = obj["pass"] as? String
                    let lbl = country.isEmpty ? "SOCKS5" : "\(country) · SOCKS5"
                    found.append(MTBuiltInProxyNode(host: host, port: port, username: user, password: pass, label: lbl))
                }
            }
            if !found.isEmpty {
                return found
            }
        }
        // 2) Line-based tg://proxy / https://t.me/proxy / tg://socks feed
        guard let text = String(data: data, encoding: .utf8) else { return [] }
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let node = parseBuiltInProxyLink(trimmed) {
                found.append(node)
            }
        }
        return found
    }

    public static func probeProxyTcpLatency(
        host: String,
        port: Int32,
        timeout: TimeInterval = 2.4,
        completion: @escaping (Int?) -> Void
    ) {
        guard port > 0 && port <= 65535, let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            completion(nil)
            return
        }
        let start = CFAbsoluteTimeGetCurrent()
        let conn = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        let queue = DispatchQueue(label: "org.mediatok.proxy.probe", qos: .utility)
        let doneBox = MTWave26Box<Bool>(false)

        let finish: (Int?) -> Void = { ms in
            let shouldFire = doneBox.withLock { done -> Bool in
                if done { return false }
                done = true
                return true
            }
            guard shouldFire else { return }
            conn.cancel()
            completion(ms)
        }

        conn.stateUpdateHandler = { state in
            switch state {
            case .ready:
                let elapsedMs = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
                finish(elapsedMs)
            case .failed, .cancelled:
                finish(nil)
            default:
                break
            }
        }
        conn.start(queue: queue)
        queue.asyncAfter(deadline: .now() + timeout) {
            finish(nil)
        }
    }

    public static func fetchAndProbeLiveProxies(
        context: AccountContext? = nil,
        completion: @escaping ([MTBuiltInProxyNode]) -> Void
    ) {
        let collectedBox = MTWave26Box<[MTBuiltInProxyNode]>(loadCachedBuiltInProxies())
        let fetchGroup = DispatchGroup()

        for urlStr in publicProxyFeedURLs {
            guard let url = URL(string: urlStr) else { continue }
            fetchGroup.enter()
            var req = URLRequest(url: url, timeoutInterval: 6.0)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            URLSession.shared.dataTask(with: req) { data, response, _ in
                defer { fetchGroup.leave() }
                if let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode), let data {
                    let parsed = parseProxyFeedPayload(data)
                    if !parsed.isEmpty {
                        collectedBox.withLock { $0.append(contentsOf: parsed) }
                    }
                }
            }.resume()
        }

        fetchGroup.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
            let rawList = collectedBox.withLock { $0 }
            var seen = Set<String>()
            var uniqueMtProto: [MTBuiltInProxyNode] = []
            var uniqueSocks: [MTBuiltInProxyNode] = []
            for item in rawList {
                let key = "\(item.host.lowercased()):\(item.port)"
                if seen.insert(key).inserted {
                    if item.isMtProto {
                        uniqueMtProto.append(item)
                    } else {
                        uniqueSocks.append(item)
                    }
                }
            }
            // Prefer MTProto proxies first, then SOCKS5; probe up to 24 candidates in parallel.
            let candidates = Array((uniqueMtProto.prefix(18) + uniqueSocks.prefix(6)).prefix(24))
            guard !candidates.isEmpty else {
                DispatchQueue.main.async { completion([]) }
                return
            }

            let probedBox = MTWave26Box<[MTBuiltInProxyNode]>([])
            let probeGroup = DispatchGroup()
            for candidate in candidates {
                probeGroup.enter()
                probeProxyTcpLatency(host: candidate.host, port: candidate.port, timeout: 1.8) { latencyMs in
                    var updated = candidate
                    updated.pingMs = latencyMs ?? -1
                    probedBox.withLock { $0.append(updated) }
                    probeGroup.leave()
                }
            }

            probeGroup.notify(queue: .main) {
                let all = probedBox.withLock { $0 }
                let tcpAlive = all.filter { ($0.pingMs ?? -1) >= 0 }

                // Stage 2: real Telegram MTProto/SOCKS5 DC handshake verification via ProxyServersStatuses
                if let context, !tcpAlive.isEmpty {
                    let topTcp = Array(tcpAlive.sorted { ($0.pingMs ?? 9999) < ($1.pingMs ?? 9999) }.prefix(12))
                    var serverPairs: [(MTBuiltInProxyNode, ProxyServerSettings)] = []
                    for node in topTcp {
                        if let srv = makeTelegramProxyServerSettings(node) {
                            serverPairs.append((node, srv))
                        }
                    }
                    if !serverPairs.isEmpty {
                        let statusesObj = ProxyServersStatuses(network: context.account.network, servers: .single(serverPairs.map { $0.1 }))
                        let latestBox = MTWave26Box<[ProxyServerSettings: ProxyServerStatus]>([:])
                        let doneBox = MTWave26Box<Bool>(false)
                        let disp = MetaDisposable()

                        let finalizeReal: () -> Void = {
                            let shouldFinish = doneBox.withLock { d -> Bool in
                                if d { return false }
                                d = true
                                return true
                            }
                            guard shouldFinish else { return }
                            disp.dispose()
                            let snapshot = latestBox.withLock { $0 }
                            var verified: [MTBuiltInProxyNode] = []
                            for (node, srv) in serverPairs {
                                var copy = node
                                if case let .available(rtt) = snapshot[srv] {
                                    copy.pingMs = max(1, Int((rtt * 1000.0).rounded()))
                                } else {
                                    copy.pingMs = -1
                                }
                                verified.append(copy)
                            }
                            let sortedReal = verified.sorted { lhs, rhs in
                                let lp = lhs.pingMs ?? -1
                                let rp = rhs.pingMs ?? -1
                                if (lp >= 0) != (rp >= 0) { return lp >= 0 }
                                if lp >= 0 && rp >= 0 { return lp < rp }
                                return lhs.host < rhs.host
                            }
                            let reachable = sortedReal.filter { ($0.pingMs ?? -1) >= 0 }
                            if !reachable.isEmpty {
                                saveCachedBuiltInProxies(reachable)
                            }
                            DispatchQueue.main.async {
                                completion(sortedReal)
                            }
                        }

                        disp.set((statusesObj.statuses() |> deliverOnMainQueue).start(next: { map in
                            latestBox.withLock { $0 = map }
                            let allSettled = serverPairs.allSatisfy { pair in
                                if let st = map[pair.1] {
                                    return st != .checking
                                }
                                return false
                            }
                            if allSettled {
                                finalizeReal()
                            }
                        }))
                        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
                            finalizeReal()
                        }
                        return
                    }
                }

                let sorted = all.sorted { lhs, rhs in
                    let lp = lhs.pingMs ?? -1
                    let rp = rhs.pingMs ?? -1
                    let lOk = lp >= 0
                    let rOk = rp >= 0
                    if lOk != rOk { return lOk }
                    if lOk && rOk {
                        if lhs.isMtProto != rhs.isMtProto && abs(lp - rp) < 120 {
                            return lhs.isMtProto
                        }
                        return lp < rp
                    }
                    return lhs.host < rhs.host
                }
                let reachable = sorted.filter { ($0.pingMs ?? -1) >= 0 }
                if !reachable.isEmpty {
                    saveCachedBuiltInProxies(reachable)
                }
                completion(sorted)
            }
        }
    }

    public static func makeTelegramProxyServerSettings(_ node: MTBuiltInProxyNode) -> ProxyServerSettings? {
        if let secretHex = node.secretHex, !secretHex.isEmpty {
            guard let secretData = decodeProxySecret(secretHex) else { return nil }
            return ProxyServerSettings(host: node.host, port: node.port, connection: .mtp(secret: secretData))
        }
        return ProxyServerSettings(
            host: node.host,
            port: node.port,
            connection: .socks5(username: node.username, password: node.password)
        )
    }

    public static func applyBuiltInProxyNode(
        _ node: MTBuiltInProxyNode,
        context: AccountContext,
        from controller: ViewController? = nil,
        openTgUrlFallback: Bool = false
    ) {
        guard let server = makeTelegramProxyServerSettings(node) else {
            if openTgUrlFallback, let url = URL(string: node.tgLink) {
                DispatchQueue.main.async {
                    UIApplication.shared.open(url)
                }
            } else {
                mtPresentNativeToast(context: context, from: controller, text: "Некорректные параметры прокси")
            }
            return
        }
        let _ = (updateProxySettingsInteractively(accountManager: context.sharedContext.accountManager, { current in
            var updated = current
            if !updated.servers.contains(server) {
                updated.servers.insert(server, at: 0)
            }
            updated.activeServer = server
            updated.enabled = true
            return updated
        }) |> deliverOnMainQueue).startStandalone(next: { _ in
            let pingText: String
            if let ms = node.pingMs, ms >= 0 {
                pingText = " (\(ms) мс)"
            } else {
                pingText = ""
            }
            mtPresentNativeToast(
                context: context,
                from: controller,
                text: "Прокси подключён: \(node.label) · \(node.host):\(node.port)\(pingText)"
            )
        })
    }

    public static func disableBuiltInProxy(context: AccountContext, from controller: ViewController? = nil) {
        let _ = (updateProxySettingsInteractively(accountManager: context.sharedContext.accountManager, { current in
            var updated = current
            updated.enabled = false
            return updated
        }) |> deliverOnMainQueue).startStandalone(next: { _ in
            mtPresentNativeToast(context: context, from: controller, text: "Прокси отключён (прямое соединение)")
        })
    }

    public static func connectBestBuiltInProxyOneTap(
        context: AccountContext,
        from controller: ViewController? = nil,
        onComplete: (([MTBuiltInProxyNode]) -> Void)? = nil
    ) {
        mtPresentNativeToast(context: context, from: controller, text: "Проверяю реальный MTProto-пинг до Telegram DC…")
        fetchAndProbeLiveProxies(context: context) { probed in
            if let best = probed.first(where: { ($0.pingMs ?? -1) >= 0 }) {
                applyBuiltInProxyNode(best, context: context, from: controller)
            } else {
                mtPresentNativeToast(
                    context: context,
                    from: controller,
                    text: "Публичные списки сейчас недоступны — импортируйте ссылку tg://proxy?... вручную"
                )
            }
            onComplete?(probed)
        }
    }

    // MARK: - 17. #1776 Bait Join-Request Link Guard (`checkInviteBeforeJoin`)

    public static func extractInviteHash(from raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let regex = try? NSRegularExpression(
            pattern: "(?:https?://)?(?:t\\.me|telegram\\.me)/(?:\\+|joinchat/)([A-Za-z0-9_-]{8,64})",
            options: [.caseInsensitive]
        ) {
            let ns = trimmed as NSString
            if let hit = regex.firstMatch(in: trimmed, options: [], range: NSRange(location: 0, length: ns.length)),
               hit.numberOfRanges >= 2 {
                let r = hit.range(at: 1)
                if r.location != NSNotFound {
                    return ns.substring(with: r)
                }
            }
        }

        if let comps = URLComponents(string: trimmed),
           comps.scheme?.lowercased() == "tg",
           comps.host?.lowercased() == "join",
           let inviteVal = comps.queryItems?.first(where: { $0.name == "invite" })?.value,
           !inviteVal.isEmpty {
            return inviteVal
        }

        if trimmed.hasPrefix("+") && trimmed.count >= 9 && !trimmed.contains(" ") {
            return String(trimmed.dropFirst())
        }
        if !trimmed.contains("/") && !trimmed.contains(" ") && trimmed.count >= 12 && trimmed.count <= 64 {
            return trimmed
        }
        return nil
    }

    private static func interceptOpenUrl(
        url: URL,
        context: AccountContext,
        navigationController: NavigationController
    ) -> Bool {
        guard loadConfig().inviteBaitGuardEnabled else { return false }
        guard let hash = extractInviteHash(from: url.absoluteString) else { return false }

        checkInviteBeforeJoin(context: context, hashOrUrl: hash, showSafeReport: false) { [weak navigationController] in
            context.sharedContext.openResolvedUrl(
                .join(hash),
                context: context,
                urlContext: .generic,
                navigationController: navigationController,
                forceExternal: false,
                forceUpdate: false,
                openPeer: { _, _ in },
                sendFile: nil,
                sendSticker: nil,
                sendEmoji: nil,
                requestMessageActionUrlAuth: nil,
                joinVoiceChat: nil,
                present: { vc, args in
                    if let navTop = navigationController?.topViewController as? ViewController {
                        navTop.present(vc, in: .window(.root), with: args)
                    } else {
                        mtPresentContainableOverlay(vc, context: context)
                    }
                },
                dismissInput: {},
                contentContext: nil,
                progress: nil,
                completion: nil
            )
        }
        return true
    }

    public static func checkInviteBeforeJoin(
        context: AccountContext,
        hashOrUrl: String,
        showSafeReport: Bool = false,
        proceed: (() -> Void)? = nil
    ) {
        guard let hash = extractInviteHash(from: hashOrUrl) else {
            mtPresentNativeToast(context: context, text: "Не удалось распознать хеш инвайт-ссылки")
            proceed?()
            return
        }

        let _ = (context.engine.peers.joinLinkInformation(hash)
        |> deliverOnMainQueue).startStandalone(next: { state in
            switch state {
            case let .invite(invite):
                let isRequest = invite.flags.requestNeeded
                let isScamOrFake = invite.flags.isScam || invite.flags.isFake
                if isRequest || isScamOrFake {
                    var warnings: [String] = [
                        "Канал/чат: «\(invite.title)» (\(invite.participantsCount) участн.)"
                    ]
                    if isRequest {
                        warnings.append("• ТРЕБУЕТСЯ ЗАЯВКА (isRequest): после нажатия «Подать заявку» подключённые к каналу спам-боты получают легальное право писать вам в ЛС до принятия в канал (классическая байт-ссылка)!")
                    }
                    if isScamOrFake {
                        warnings.append("• ОПАСНО: на этом канале стоит официальная метка SCAM / FAKE!")
                    }
                    if let proceed {
                        mtPresentNativeAlert(
                            context: context,
                            title: "ОСТОРОЖНО: БАЙТ-ССЫЛКА С ЗАЯВКОЙ (#1776)",
                            text: warnings.joined(separator: "\n\n"),
                            confirmTitle: "Всё равно открыть",
                            destructive: true,
                            confirmAction: {
                                proceed()
                            }
                        )
                    } else {
                        mtPresentNativeAlert(
                            context: context,
                            title: "ОСТОРОЖНО: БАЙТ-ССЫЛКА С ЗАЯВКОЙ (#1776)",
                            text: warnings.joined(separator: "\n\n")
                        )
                    }
                    MTMediaTokWave23Tools.appendAutomationLog(
                        module: "Анти-Байт Инвайт #1776",
                        detail: "Перехвачена ссылка с заявкой: \(invite.title)",
                        savedSeconds: 60
                    )
                } else {
                    if showSafeReport {
                        mtPresentNativeAlert(
                            context: context,
                            title: "Инвайт безопасен (#1776)",
                            text: "«\(invite.title)» (\(invite.participantsCount) участн.)\n\nПрямой вход БЕЗ заявки (боты не получат право спамить в ЛС), меток SCAM/FAKE нет."
                        )
                    }
                    proceed?()
                }
            case let .alreadyJoined(peer):
                if showSafeReport {
                    mtPresentNativeToast(context: context, text: "Вы уже состоите в «\(peer.debugDisplayTitle)»")
                }
                proceed?()
            case .invalidHash:
                mtPresentNativeToast(context: context, text: "Инвайт-ссылка недействительна или устарела")
            case let .peek(peer, _):
                if showSafeReport {
                    mtPresentNativeToast(context: context, text: "Публичный предпросмотр: «\(peer.debugDisplayTitle)»")
                }
                proceed?()
            }
        }, error: { _ in
            mtPresentNativeToast(context: context, text: "Ошибка проверки инвайта (FLOOD_WAIT или сеть)")
            proceed?()
        })
    }

    // MARK: - 18. #1780 Emergency FaceID Kill Switch & Master-Password Lock

    private static func hashMasterPassword(_ raw: String) -> String {
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func setPersistedKillBioLocked(_ locked: Bool) {
        let data = Data([locked ? 1 : 0])
        if locked {
            MTMediaTokCoreLogic.resilientSecretSave(
                data,
                service: bioKillKeychainService,
                account: bioKillKeychainAccount,
                fallbackKey: bioKillStateFallbackKey
            )
        } else {
            let delQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: bioKillKeychainService,
                kSecAttrAccount as String: bioKillKeychainAccount
            ]
            let _ = SecItemDelete(delQuery as CFDictionary)
            UserDefaults.standard.removeObject(forKey: bioKillStateFallbackKey)
        }
    }

    private static func isPersistedKillBioLocked() -> Bool {
        guard let data = MTMediaTokCoreLogic.resilientSecretLoad(
            service: bioKillKeychainService,
            account: bioKillKeychainAccount,
            fallbackKey: bioKillStateFallbackKey
        ), let byte = data.first else {
            return false
        }
        return byte == 1
    }

    private static func disableTelegramNativeBiometrics(context: AccountContext) {
        let key = applicationSpecificSharedDataKey(1)
        let _ = context.sharedContext.accountManager.transaction { tx -> Void in
            tx.updateSharedData(key, { currentEntry in
                var mirror = currentEntry?.get(MTPasscodePreferencesMirror.self)
                    ?? MTPasscodePreferencesMirror(
                        enableBiometricsInt: 0,
                        autolockTimeout: nil,
                        biometricsDomainState: nil,
                        shareBiometricsDomainState: nil
                    )
                mirror.enableBiometricsInt = 0
                return SharedPreferencesEntry(mirror)
            })
        }.startStandalone()
        context.sharedContext.appLockContext.lock()
    }

    public static func triggerEmergencyKillBiometrics(context: AccountContext?, reason: String) {
        DispatchQueue.main.async {
            let activeCtx = context ?? stateBox.withLock { $0.lastContext }
            if let activeCtx {
                disableTelegramNativeBiometrics(context: activeCtx)
            }
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)

            let cfg = loadConfig()
            if !cfg.masterPasswordSha256.isEmpty {
                setPersistedKillBioLocked(true)
                presentMasterPasswordShield(reason: reason)
            } else if let activeCtx {
                mtPresentNativeToast(
                    context: activeCtx,
                    text: "FaceID отключён, приложение заблокировано (#1780)! Задайте мастер-пароль в .killbio для дополнительной шторки."
                )
            }
            MTMediaTokWave23Tools.appendAutomationLog(
                module: "KillBio #1780",
                detail: "Аварийное отключение биометрии FaceID/TouchID",
                savedSeconds: 120
            )
        }
    }

    private static func restoreKillBioLockIfNeeded(context: AccountContext) {
        guard isPersistedKillBioLocked(), !loadConfig().masterPasswordSha256.isEmpty else {
            return
        }
        disableTelegramNativeBiometrics(context: context)
        presentMasterPasswordShield(reason: "Аварийная блокировка #1780 активна: биометрия отключена до ввода мастер-пароля")
    }

    private static func presentMasterPasswordShield(reason: String) {
        let shouldShow = stateBox.withLock { st -> Bool in
            if st.isKillBioShieldVisible { return false }
            st.isKillBioShieldVisible = true
            return true
        }
        guard shouldShow else { return }

        guard let window = MTModalPresenter.mainAppWindow() else {
            stateBox.withLock { $0.isKillBioShieldVisible = false }
            return
        }

        window.endEditing(true)
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
        blur.frame = window.bounds
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false

        let iconView = UIImageView(image: UIImage(systemName: "faceid"))
        iconView.tintColor = .systemRed
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel()
        titleLabel.text = "Биометрия аварийно отключена (#1780)"
        titleLabel.font = .systemFont(ofSize: 19, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 0
        titleLabel.textAlignment = .center

        let subLabel = UILabel()
        subLabel.text = reason
        subLabel.font = .systemFont(ofSize: 13)
        subLabel.textColor = .lightGray
        subLabel.numberOfLines = 0
        subLabel.textAlignment = .center

        let passField = UITextField()
        passField.isSecureTextEntry = true
        passField.placeholder = "Введите мастер-пароль..."
        passField.backgroundColor = UIColor(white: 1.0, alpha: 0.12)
        passField.textColor = .white
        passField.tintColor = .systemBlue
        passField.layer.cornerRadius = 10
        passField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        passField.leftViewMode = .always
        passField.rightView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        passField.rightViewMode = .always
        passField.translatesAutoresizingMaskIntoConstraints = false

        let statusLabel = UILabel()
        statusLabel.text = "Разблокировка по FaceID / TouchID заблокирована"
        statusLabel.font = .systemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = .systemOrange
        statusLabel.textAlignment = .center

        var btnConfig = UIButton.Configuration.filled()
        btnConfig.title = "Разблокировать мастер-паролем"
        btnConfig.baseBackgroundColor = .systemRed
        btnConfig.cornerStyle = .capsule

        let unlockBtn = UIButton(configuration: btnConfig, primaryAction: UIAction { [weak passField, weak statusLabel] _ in
            let entered = passField?.text ?? ""
            let expectedHash = MTMediaTokWave26Tools.loadConfig().masterPasswordSha256
            if !entered.isEmpty && MTMediaTokWave26Tools.hashMasterPassword(entered) == expectedHash {
                MTMediaTokWave26Tools.setPersistedKillBioLocked(false)
                let oldOverlay = MTMediaTokWave26Tools.shieldOverlayBox.withLock { box -> UIView? in
                    let v = box
                    box = nil
                    return v
                }
                oldOverlay?.removeFromSuperview()
                MTMediaTokWave26Tools.stateBox.withLock { $0.isKillBioShieldVisible = false }
            } else {
                passField?.text = ""
                statusLabel?.text = "Неверный мастер-пароль!"
                statusLabel?.textColor = .systemRed
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            }
        })

        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(subLabel)
        stack.addArrangedSubview(passField)
        stack.addArrangedSubview(statusLabel)
        stack.addArrangedSubview(unlockBtn)
        blur.contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 52),
            iconView.heightAnchor.constraint(equalToConstant: 52),
            passField.widthAnchor.constraint(equalToConstant: 260),
            passField.heightAnchor.constraint(equalToConstant: 44),
            stack.centerXAnchor.constraint(equalTo: blur.contentView.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: blur.contentView.centerYAnchor, constant: -40),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: blur.contentView.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: blur.contentView.trailingAnchor, constant: -24)
        ])

        shieldOverlayBox.withLock { $0 = blur }
        window.addSubview(blur)
    }

    private static func presentKillBioSettingsOrTrigger(context: AccountContext) {
        let cfg = loadConfig()
        mtPresentNativeActionSheet(
            context: context,
            title: "Аварийное отключение FaceID (#1780)\nЖест 5× Громкость Вниз: \(cfg.volumeKillBioEnabled ? "ВКЛ" : "ВЫКЛ") · Мастер-пароль: \(cfg.masterPasswordSha256.isEmpty ? "не задан" : "установлен")",
            buttons: [
                ("АВАРИЙНО ОТКЛЮЧИТЬ FACEID И ЗАБЛОКИРОВАТЬ", true, {
                    triggerEmergencyKillBiometrics(
                        context: context,
                        reason: "Ручная активация .killbio: биометрия отключена до ввода мастер-пароля"
                    )
                }),
                (cfg.volumeKillBioEnabled ? "Выключить жест 5× Громкость Вниз" : "Включить жест 5× Громкость Вниз", false, {
                    var c = loadConfig()
                    c.volumeKillBioEnabled.toggle()
                    saveConfig(c)
                    mtPresentNativeToast(
                        context: context,
                        text: c.volumeKillBioEnabled
                            ? "Жест 5 быстрых нажатий Громкость Вниз включён (#1780)"
                            : "Аппаратный жест громкости выключен"
                    )
                }),
                ("Задать / сменить мастер-пароль", false, {
                    mtPresentNativePrompt(
                        context: context,
                        title: "Мастер-пароль аварийной блокировки (#1780)",
                        subtitle: "После срабатывания .killbio или 5 нажатий громкости вниз разблокировать экран можно будет ТОЛЬКО этим паролем (без FaceID):",
                        placeholder: "Минимум 4 символа",
                        characterLimit: 64,
                        apply: { entered in
                            let clean = entered.trimmingCharacters(in: .whitespacesAndNewlines)
                            var c = loadConfig()
                            c.masterPasswordSha256 = clean.isEmpty ? "" : hashMasterPassword(clean)
                            saveConfig(c)
                            mtPresentNativeToast(
                                context: context,
                                text: clean.isEmpty ? "Мастер-пароль сброшен" : "Мастер-пароль сохранён (SHA-256)"
                            )
                        }
                    )
                })
            ]
        )
    }

    // MARK: - 19. Public Navigation Screens

    public static func presentWave26Hub(context: AccountContext, peerId: PeerId?) {
        let vc = mtMakeWave26HubController(context: context, currentPeerId: peerId)
        mtPushNativeController(vc, context: context)
    }

    public static func presentGiveawaysScreen(context: AccountContext) {
        let vc = mtMakeWave26GiveawaysController(context: context)
        mtPushNativeController(vc, context: context)
    }

    public static func presentLiveMirrorScreen(context: AccountContext, currentPeerId: PeerId?) {
        let vc = mtMakeWave26LiveMirrorController(context: context, currentPeerId: currentPeerId)
        mtPushNativeController(vc, context: context)
    }

    public static func presentDeletedAccountsCleaner(context: AccountContext) {
        let vc = mtMakeWave26DeletedCleanerController(context: context)
        mtPushNativeController(vc, context: context)
    }

    public static func presentPhantomTypingLog(context: AccountContext) {
        let vc = mtMakeWave26PhantomLogController(context: context)
        mtPushNativeController(vc, context: context)
    }

    public static func presentEternalAdminLog(context: AccountContext, peerId: PeerId) {
        let vc = mtMakeWave26EternalAdminLogController(context: context, peerId: peerId)
        mtPushNativeController(vc, context: context)
    }

    public static func presentSessionLockdownScreen(context: AccountContext) {
        let vc = mtMakeWave26LockdownController(context: context)
        mtPushNativeController(vc, context: context)
    }

    public static func presentBuiltInProxiesScreen(context: AccountContext) {
        let vc = mtMakeWave26BuiltInProxiesController(context: context)
        mtPushNativeController(vc, context: context)
    }

    // Internal accessors for UI builders inside this file
    fileprivate static func setPendingMirrorDonor(peerId: PeerId, title: String) {
        stateBox.withLock { st in
            st.pendingDonorPeerId = peerId
            st.pendingDonorTitle = title
        }
    }

    fileprivate static func getPendingMirrorDonor() -> (PeerId?, String) {
        return stateBox.withLock { ($0.pendingDonorPeerId, $0.pendingDonorTitle) }
    }

    fileprivate static func giveawayStatsSnapshot() -> (queued: Int, records: [MTGiveawayJoinedRecord]) {
        let q = stateBox.withLock { $0.giveawayQueue.count }
        return (q, loadGiveawayRecords())
    }

    fileprivate static func manualCleanupGiveawaysNow(context: AccountContext) {
        cleanupExpiredGiveawayChannels(
            context: context,
            nowSec: Int(Date().timeIntervalSince1970),
            manualForceExpiredOnly: false
        )
    }

    fileprivate static func clearPhantomTypingEntries() {
        UserDefaults.standard.removeObject(forKey: phantomLogKey)
    }

    fileprivate static func openKillBioMenu(context: AccountContext) {
        presentKillBioSettingsOrTrigger(context: context)
    }
}

// ============================================================================
// MARK: - 100% Native Telegram ItemListController Screens
// ============================================================================

// MARK: 1) Unified Wave 26 Hub (.wave26)

private func mtMakeWave26HubController(context: AccountContext, currentPeerId: PeerId?) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revCounter = Atomic<Int>(value: 0)
    let bump: () -> Void = {
        let next = revCounter.modify { $0 + 1 }
        revision.set(next)
    }
    weak var weakController: ItemListController?

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave26Tools.loadConfig()
        var screen = MTNativeScreenModel(title: "Юзербот и Защита Сессий")

        // Section 1: Userbot Automation
        screen.sections.append([
            MTNativeRow(id: "w26.ub.h", kind: .header("Автоматизация и Юзербот")),
            MTNativeRow(id: "w26.gw", kind: .disclosure(
                title: "Авто-охотник розыгрышей (#1006/#1007)",
                label: cfg.giveawayAutoJoinEnabled ? "Активен" : "Выкл",
                icon: .system("gift.fill"),
                enabled: true
            )),
            MTNativeRow(id: "w26.mirror", kind: .disclosure(
                title: "Авто-зеркало каналов (#1010)",
                label: "\(cfg.liveMirrorPairs.count) связок",
                icon: .system("arrow.triangle.2.circlepath"),
                enabled: true
            )),
            MTNativeRow(id: "w26.dogs", kind: .disclosure(
                title: "Чистка удалённых «собачек» (#1034)",
                label: "Сканер",
                icon: .system("person.crop.circle.badge.xmark"),
                enabled: true
            )),
            MTNativeRow(id: "w26.ub.f", kind: .footer("Быстрые команды в поле ввода чата: .typewriter <текст>, .hidetag @user <текст>, .purge [N], .editlast <текст> (.e <текст>)."))
        ])

        screen.tap["w26.gw"] = {
            let vc = mtMakeWave26GiveawaysController(context: context)
            mtPushNativeController(vc, context: context, from: weakController)
        }
        screen.tap["w26.mirror"] = {
            let vc = mtMakeWave26LiveMirrorController(context: context, currentPeerId: currentPeerId)
            mtPushNativeController(vc, context: context, from: weakController)
        }
        screen.tap["w26.dogs"] = {
            let vc = mtMakeWave26DeletedCleanerController(context: context)
            mtPushNativeController(vc, context: context, from: weakController)
        }

        // Section 2: Intelligence, VIP & Admin Log
        var intelRows: [MTNativeRow] = [
            MTNativeRow(id: "w26.in.h", kind: .header("Радар чатов и Вечный Админ-Лог")),
            MTNativeRow(id: "w26.phantom.on", kind: .toggle(
                title: "Лог фантомного набора 12с (#1039)",
                value: cfg.phantomTypingEnabled,
                enabled: true
            )),
            MTNativeRow(id: "w26.phantom.open", kind: .disclosure(
                title: "Журнал фантомного набора",
                label: "\(MTMediaTokWave26Tools.loadPhantomTypingEntries().count)",
                icon: .system("ellipsis.bubble"),
                enabled: true
            )),
            MTNativeRow(id: "w26.vip.info", kind: .disclosure(
                title: "VIP-авторы с подсветкой (#1036)",
                label: "\(cfg.vipPeerIds.count)",
                icon: .system("star.circle.fill"),
                enabled: true
            )),
            MTNativeRow(id: "w26.rpush.info", kind: .disclosure(
                title: "Диалоги с пушем прочтения (#1038)",
                label: "\(cfg.readPushPeerIds.count)",
                icon: .system("bell.badge.fill"),
                enabled: true
            ))
        ]
        if let pid = currentPeerId, pid.namespace == Namespaces.Peer.CloudChannel {
            intelRows.append(MTNativeRow(id: "w26.adminlog", kind: .disclosure(
                title: "Вечный журнал модераторов (#1727)",
                label: "\(MTMediaTokWave26Tools.loadEternalAdminLog(for: pid).count) зап.",
                icon: .system("externaldrive.badge.timemachine"),
                enabled: true
            )))
        }
        screen.sections.append(intelRows)

        screen.toggle["w26.phantom.on"] = { isOn in
            var c = MTMediaTokWave26Tools.loadConfig()
            c.phantomTypingEnabled = isOn
            MTMediaTokWave26Tools.saveConfig(c)
            bump()
        }
        screen.tap["w26.phantom.open"] = {
            let vc = mtMakeWave26PhantomLogController(context: context)
            mtPushNativeController(vc, context: context, from: weakController)
        }
        screen.tap["w26.vip.info"] = {
            guard !cfg.vipPeerIds.isEmpty else {
                mtPresentNativeToast(context: context, from: weakController, text: "Зажмите сообщение нужного участника в группе -> «★ VIP-подсветка автора» (или .vip в ЛС)")
                return
            }
            mtPresentNativeAlert(
                context: context,
                from: weakController,
                title: "Очистить список VIP (#1036)?",
                text: "Сейчас выделено VIP-участников: \(cfg.vipPeerIds.count).",
                confirmTitle: "Очистить все",
                destructive: true,
                confirmAction: {
                    var c = MTMediaTokWave26Tools.loadConfig()
                    c.vipPeerIds.removeAll()
                    MTMediaTokWave26Tools.saveConfig(c)
                    bump()
                }
            )
        }
        screen.tap["w26.rpush.info"] = {
            if let pid = currentPeerId {
                MTMediaTokWave26Tools.toggleReadPushForPeer(context: context, peerId: pid)
                bump()
            } else {
                mtPresentNativeToast(context: context, from: weakController, text: "Откройте нужный диалог и отправьте .readpush")
            }
        }
        screen.tap["w26.adminlog"] = {
            guard let pid = currentPeerId, pid.namespace == Namespaces.Peer.CloudChannel else { return }
            let vc = mtMakeWave26EternalAdminLogController(context: context, peerId: pid)
            mtPushNativeController(vc, context: context, from: weakController)
        }

        // Section 3: Session, Built-in Proxies & Anti-Scam Security
        let lockdownPaused = MTMediaTokWave26Tools.isLockdownPaused(cfg: cfg)
        let lockdownLabel: String
        if lockdownPaused {
            lockdownLabel = "ПАУЗА"
        } else if cfg.sessionLockdownActive {
            lockdownLabel = "LOCKDOWN"
        } else if cfg.loginAttackWatchdogEnabled {
            lockdownLabel = "Сторож ВКЛ"
        } else {
            lockdownLabel = "Выкл"
        }
        screen.sections.append([
            MTNativeRow(id: "w26.sec.h", kind: .header("Защита сессий, Прокси, Инвайты и Биометрия")),
            MTNativeRow(id: "w26.lockdown", kind: .disclosure(
                title: "Сторож 777000 и Session Lockdown (#1749)",
                label: lockdownLabel,
                icon: .system("lock.shield.fill"),
                enabled: true
            )),
            MTNativeRow(id: "w26.proxies", kind: .disclosure(
                title: "Встроенные рабочие прокси MediaTok (1 тап)",
                label: "MTProto / SOCKS5",
                icon: .system("antenna.radiowaves.left.and.right"),
                enabled: true
            )),
            MTNativeRow(id: "w26.bait", kind: .toggle(
                title: "Защита от байт-ссылок с заявкой (#1776)",
                value: cfg.inviteBaitGuardEnabled,
                enabled: true
            )),
            MTNativeRow(id: "w26.killbio", kind: .disclosure(
                title: "Аварийный сброс FaceID 5× Vol- (#1780)",
                label: cfg.volumeKillBioEnabled ? "Жест ВКЛ" : "Настроить",
                icon: .system("faceid"),
                enabled: true
            ))
        ])

        screen.tap["w26.lockdown"] = {
            let vc = mtMakeWave26LockdownController(context: context)
            mtPushNativeController(vc, context: context, from: weakController)
        }
        screen.tap["w26.proxies"] = {
            let vc = mtMakeWave26BuiltInProxiesController(context: context)
            mtPushNativeController(vc, context: context, from: weakController)
        }
        screen.toggle["w26.bait"] = { isOn in
            var c = MTMediaTokWave26Tools.loadConfig()
            c.inviteBaitGuardEnabled = isOn
            MTMediaTokWave26Tools.saveConfig(c)
            bump()
        }
        screen.tap["w26.killbio"] = {
            MTMediaTokWave26Tools.openKillBioMenu(context: context)
        }

        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}

// MARK: 2) #1006 / #1007 Giveaways Screen (.giveaways)

private func mtMakeWave26GiveawaysController(context: AccountContext) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revCounter = Atomic<Int>(value: 0)
    let bump: () -> Void = {
        revision.set(revCounter.modify { $0 + 1 })
    }
    weak var weakController: ItemListController?

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave26Tools.loadConfig()
        let snap = MTMediaTokWave26Tools.giveawayStatsSnapshot()
        let promoJoined = snap.records.filter { !$0.wasAlreadyMember }
        let activePromo = promoJoined.filter { !$0.cleanedUp }

        var screen = MTNativeScreenModel(title: "Авто-охотник розыгрышей")
        screen.sections.append([
            MTNativeRow(id: "gw.h", kind: .header("Нативные TelegramMediaGiveaway (#1006/#1007)")),
            MTNativeRow(id: "gw.join", kind: .toggle(
                title: "Авто-вход в розыгрыши (очередь 25–60с)",
                value: cfg.giveawayAutoJoinEnabled,
                enabled: true
            )),
            MTNativeRow(id: "gw.clean", kind: .toggle(
                title: "Авто-чистка каналов через +1ч (#1007)",
                value: cfg.giveawayAutoCleanupEnabled,
                enabled: true
            )),
            MTNativeRow(id: "gw.country", kind: .disclosure(
                title: "Код вашей страны (фильтр условий)",
                label: cfg.giveawayCountryCode,
                icon: .system("globe"),
                enabled: true
            )),
            MTNativeRow(id: "gw.clean.now", kind: .action(
                title: "Отписаться от завершённых промо-каналов сейчас",
                destructive: true,
                enabled: !activePromo.isEmpty
            )),
            MTNativeRow(id: "gw.f", kind: .footer("В очереди анти-флуда: \(snap.queued) · Активных промо-подписок в Архиве: \(activePromo.count). Каналы, где вы состояли ДО розыгрыша, никогда не удаляются."))
        ])

        screen.toggle["gw.join"] = { isOn in
            var c = MTMediaTokWave26Tools.loadConfig()
            c.giveawayAutoJoinEnabled = isOn
            MTMediaTokWave26Tools.saveConfig(c)
            bump()
        }
        screen.toggle["gw.clean"] = { isOn in
            var c = MTMediaTokWave26Tools.loadConfig()
            c.giveawayAutoCleanupEnabled = isOn
            MTMediaTokWave26Tools.saveConfig(c)
            bump()
        }
        screen.tap["gw.country"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "ISO-код страны для розыгрышей",
                subtitle: "Двухбуквенный код (например RU, KZ, UA, US):",
                value: cfg.giveawayCountryCode,
                placeholder: "RU",
                characterLimit: 4,
                apply: { val in
                    var c = MTMediaTokWave26Tools.loadConfig()
                    let up = val.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    c.giveawayCountryCode = up.isEmpty ? "RU" : up
                    MTMediaTokWave26Tools.saveConfig(c)
                    bump()
                }
            )
        }
        screen.tap["gw.clean.now"] = {
            MTMediaTokWave26Tools.manualCleanupGiveawaysNow(context: context)
            mtPresentNativeToast(context: context, from: weakController, text: "Проверены и очищены завершённые розыгрыши (#1007)")
            bump()
        }

        let df = DateFormatter()
        df.dateFormat = "dd.MM HH:mm"
        var histRows: [MTNativeRow] = [
            MTNativeRow(id: "gw.list.h", kind: .header("Журнал каналов розыгрышей (\(snap.records.count))"))
        ]
        if snap.records.isEmpty {
            histRows.append(MTNativeRow(id: "gw.empty", kind: .info("Пока не зафиксировано ни одного TelegramMediaGiveaway.")))
        } else {
            for rec in snap.records.reversed().prefix(40) {
                let endStr = df.string(from: Date(timeIntervalSince1970: TimeInterval(rec.untilDate)))
                let status: String
                if rec.wasAlreadyMember {
                    status = "Свой канал (защищён)"
                } else if rec.cleanedUp {
                    status = "Очищен (#1007)"
                } else {
                    status = "До \(endStr) (+1ч)"
                }
                histRows.append(MTNativeRow(
                    id: "gw.r.\(rec.channelPeerId)",
                    kind: .disclosure(title: rec.channelTitle, label: status, icon: nil, enabled: false)
                ))
            }
        }
        screen.sections.append(histRows)
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}

// MARK: 3) #1010 Live Channel Auto-Mirror Screen (.livemirror)

private func mtMakeWave26LiveMirrorController(context: AccountContext, currentPeerId: PeerId?) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revCounter = Atomic<Int>(value: 0)
    let bump: () -> Void = {
        revision.set(revCounter.modify { $0 + 1 })
    }
    weak var weakController: ItemListController?

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave26Tools.loadConfig()
        let pendingDonor = MTMediaTokWave26Tools.getPendingMirrorDonor()
        var screen = MTNativeScreenModel(title: "Авто-зеркало каналов")

        var setupRows: [MTNativeRow] = [
            MTNativeRow(id: "lm.h", kind: .header("Режим живого зеркалирования (#1010)")),
            MTNativeRow(id: "lm.on", kind: .toggle(
                title: "Авто-зеркалирование новых постов",
                value: cfg.liveMirrorEnabled,
                enabled: true
            )),
            MTNativeRow(id: "lm.tag", kind: .disclosure(
                title: "Авто-замена @чужих_тегов на свой",
                label: cfg.liveMirrorReplaceTag.isEmpty ? "Не менять" : cfg.liveMirrorReplaceTag,
                icon: .system("at"),
                enabled: true
            )),
            MTNativeRow(id: "lm.stop", kind: .disclosure(
                title: "Стоп-слова рекламы",
                label: "\(cfg.liveMirrorStopWords.count) слов",
                icon: .system("hand.raised.fill"),
                enabled: true
            )),
            MTNativeRow(id: "lm.add.bytag", kind: .action(
                title: "Добавить связку по @донор -> @цель",
                destructive: false,
                enabled: true
            ))
        ]

        if let pid = currentPeerId, pid.namespace == Namespaces.Peer.CloudChannel {
            setupRows.append(MTNativeRow(
                id: "lm.mark.donor",
                kind: .action(title: "1. Выбрать текущий канал ДОНОРОМ", destructive: false, enabled: true)
            ))
            if let donorId = pendingDonor.0, donorId != pid {
                setupRows.append(MTNativeRow(
                    id: "lm.bind.target",
                    kind: .action(title: "2. Связать «\(pendingDonor.1)» → ЭТОТ канал", destructive: false, enabled: true)
                ))
            }
        }
        setupRows.append(MTNativeRow(
            id: "lm.f",
            kind: .footer("Обходит запрет копирования (noforwards) чистой переотправкой текста и медиа без плашки «Переслано от».")
        ))
        screen.sections.append(setupRows)

        screen.toggle["lm.on"] = { isOn in
            var c = MTMediaTokWave26Tools.loadConfig()
            c.liveMirrorEnabled = isOn
            MTMediaTokWave26Tools.saveConfig(c)
            bump()
        }
        screen.tap["lm.tag"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Замена @чужих_тегов (#1010)",
                subtitle: "Все упоминания @чужой_канал в постах будут заменены на ваш тег (оставьте пустым, чтобы не менять):",
                value: cfg.liveMirrorReplaceTag,
                placeholder: "@my_channel",
                characterLimit: 36,
                apply: { entered in
                    var c = MTMediaTokWave26Tools.loadConfig()
                    c.liveMirrorReplaceTag = entered.trimmingCharacters(in: .whitespacesAndNewlines)
                    MTMediaTokWave26Tools.saveConfig(c)
                    bump()
                }
            )
        }
        screen.tap["lm.stop"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Фильтр стоп-слов рекламы (#1010)",
                subtitle: "Перечислите слова через запятую. Посты с ними будут автоматически пропускаться:",
                value: cfg.liveMirrorStopWords.joined(separator: ", "),
                placeholder: "#реклама, erid:, казино, ставки",
                characterLimit: 300,
                apply: { entered in
                    let words = entered.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                    var c = MTMediaTokWave26Tools.loadConfig()
                    c.liveMirrorStopWords = words
                    MTMediaTokWave26Tools.saveConfig(c)
                    bump()
                }
            )
        }
        screen.tap["lm.mark.donor"] = {
            guard let pid = currentPeerId else { return }
            let _ = (context.account.postbox.transaction { tx -> String in
                return tx.getPeer(pid)?.debugDisplayTitle ?? "Канал \(pid.id._internalGetInt64Value())"
            } |> deliverOnMainQueue).startStandalone(next: { title in
                MTMediaTokWave26Tools.setPendingMirrorDonor(peerId: pid, title: title)
                mtPresentNativeToast(context: context, from: weakController, text: "Донор «\(title)» запомнен! Теперь откройте свой целевой канал и введите .livemirror")
                bump()
            })
        }
        screen.tap["lm.bind.target"] = {
            guard let dstId = currentPeerId, let srcId = pendingDonor.0 else { return }
            let _ = (context.account.postbox.transaction { tx -> (String, Int32) in
                let dstTitle = tx.getPeer(dstId)?.debugDisplayTitle ?? "Мой канал"
                var topId: Int32 = 0
                tx.scanTopMessages(peerId: srcId, namespace: Namespaces.Message.Cloud, limit: 1) { m in
                    topId = m.id.id
                    return false
                }
                return (dstTitle, topId)
            } |> deliverOnMainQueue).startStandalone(next: { info in
                var c = MTMediaTokWave26Tools.loadConfig()
                c.liveMirrorPairs.removeAll { $0.sourcePeerId == srcId.toInt64() && $0.targetPeerId == dstId.toInt64() }
                c.liveMirrorPairs.append(MTLiveMirrorPair(
                    sourcePeerId: srcId.toInt64(),
                    targetPeerId: dstId.toInt64(),
                    sourceTitle: pendingDonor.1,
                    targetTitle: info.0,
                    lastMirroredMsgId: info.1
                ))
                c.liveMirrorEnabled = true
                MTMediaTokWave26Tools.saveConfig(c)
                mtPresentNativeToast(context: context, from: weakController, text: "Зеркало запущено: \(pendingDonor.1) → \(info.0)")
                bump()
            })
        }
        screen.tap["lm.add.bytag"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Связать каналы по @username",
                subtitle: "Введите @донор и @мой_канал через пробел:",
                placeholder: "@donor_news @my_mirror",
                characterLimit: 90,
                apply: { entered in
                    let tokens = entered.split(separator: " ").map {
                        String($0).replacingOccurrences(of: "@", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                    }.filter { !$0.isEmpty }
                    guard tokens.count >= 2 else {
                        mtPresentNativeToast(context: context, from: weakController, text: "Укажите два @тега через пробел")
                        return
                    }
                    let resolveSrc = context.engine.peers.resolvePeerByName(name: tokens[0], referrer: nil)
                    |> filter { if case .progress = $0 { return false }; return true }
                    |> take(1)
                    let resolveDst = context.engine.peers.resolvePeerByName(name: tokens[1], referrer: nil)
                    |> filter { if case .progress = $0 { return false }; return true }
                    |> take(1)

                    let _ = (combineLatest(resolveSrc, resolveDst)
                    |> deliverOnMainQueue).startStandalone(next: { pairRes in
                        guard case let .result(srcMaybe) = pairRes.0, let srcPeer = srcMaybe,
                              case let .result(dstMaybe) = pairRes.1, let dstPeer = dstMaybe else {
                            mtPresentNativeToast(context: context, from: weakController, text: "Один из каналов не найден")
                            return
                        }
                        let _ = (context.account.postbox.transaction { tx -> Int32 in
                            var topId: Int32 = 0
                            tx.scanTopMessages(peerId: srcPeer.id, namespace: Namespaces.Message.Cloud, limit: 1) { m in
                                topId = m.id.id
                                return false
                            }
                            return topId
                        } |> deliverOnMainQueue).startStandalone(next: { baselineId in
                            var c = MTMediaTokWave26Tools.loadConfig()
                            let srcRaw = srcPeer.id.toInt64()
                            let dstRaw = dstPeer.id.toInt64()
                            c.liveMirrorPairs.removeAll { $0.sourcePeerId == srcRaw && $0.targetPeerId == dstRaw }
                            c.liveMirrorPairs.append(MTLiveMirrorPair(
                                sourcePeerId: srcRaw,
                                targetPeerId: dstRaw,
                                sourceTitle: srcPeer.debugDisplayTitle,
                                targetTitle: dstPeer.debugDisplayTitle,
                                lastMirroredMsgId: baselineId
                            ))
                            c.liveMirrorEnabled = true
                            MTMediaTokWave26Tools.saveConfig(c)
                            mtPresentNativeToast(context: context, from: weakController, text: "Связка добавлена: \(srcPeer.debugDisplayTitle) → \(dstPeer.debugDisplayTitle)")
                            bump()
                        })
                    })
                }
            )
        }

        // Active pairs section
        var pairRows: [MTNativeRow] = [
            MTNativeRow(id: "lm.p.h", kind: .header("Активные связки (\(cfg.liveMirrorPairs.count))"))
        ]
        if cfg.liveMirrorPairs.isEmpty {
            pairRows.append(MTNativeRow(id: "lm.p.empty", kind: .info("Связок пока нет. Добавьте пару по @тегам или кнопками 1 → 2 внутри каналов.")))
        } else {
            for p in cfg.liveMirrorPairs {
                let srcId = p.sourcePeerId
                let dstId = p.targetPeerId
                let rowId = "lm.pair.\(srcId).\(dstId)"
                pairRows.append(MTNativeRow(
                    id: rowId,
                    kind: .disclosure(title: "\(p.sourceTitle) → \(p.targetTitle)", label: "Удалить", icon: nil, enabled: true)
                ))
                screen.tap[rowId] = {
                    var c = MTMediaTokWave26Tools.loadConfig()
                    let beforeCount = c.liveMirrorPairs.count
                    c.liveMirrorPairs.removeAll { $0.sourcePeerId == srcId && $0.targetPeerId == dstId }
                    if c.liveMirrorPairs.count != beforeCount {
                        MTMediaTokWave26Tools.saveConfig(c)
                        bump()
                    }
                }
            }
        }
        screen.sections.append(pairRows)
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}

// MARK: 4) #1034 Deleted Accounts ("Собачки") Scanner & Checkbox Cleaner (.cleanaccs)

private struct MTDeletedAccountCandidate: Equatable {
    let peerId: PeerId
    let inDialogs: Bool
    let inContacts: Bool
    let subtitle: String
    let hasMemorableHistory: Bool
}

private struct MTDeletedCleanerState: Equatable {
    var loading: Bool = true
    var candidates: [MTDeletedAccountCandidate] = []
    var selectedIds: Set<Int64> = []
}

private func mtMakeWave26DeletedCleanerController(context: AccountContext) -> ItemListController {
    let initial = MTDeletedCleanerState()
    let statePromise = ValuePromise(initial, ignoreRepeated: true)
    let stateValue = Atomic(value: initial)
    weak var weakController: ItemListController?

    let scanNow: () -> Void = {
        let _ = stateValue.modify { cur in
            var s = cur
            s.loading = true
            return s
        }
        let _ = (context.account.postbox.transaction { tx -> [MTDeletedAccountCandidate] in
            var dialogPeers = Set<PeerId>()
            for e in tx.getTopChatListEntries(groupId: .root, count: 400) {
                dialogPeers.insert(e.peerId)
            }
            for e in tx.getTopChatListEntries(groupId: Namespaces.PeerGroup.archive, count: 250) {
                dialogPeers.insert(e.peerId)
            }
            let contactPeers = tx.getContactPeerIds()
            let allUserIds = dialogPeers.union(contactPeers).filter { $0.namespace == Namespaces.Peer.CloudUser }

            let df = DateFormatter()
            df.dateFormat = "dd.MM.yy"
            var found: [MTDeletedAccountCandidate] = []

            for pid in allUserIds where pid != context.account.peerId {
                guard let user = tx.getPeer(pid) as? TelegramUser else { continue }
                let deleted = user.isDeleted || ((user.firstName ?? "").isEmpty && (user.lastName ?? "").isEmpty)
                guard deleted else { continue }

                var msgCount = 0
                var lastSnippet = ""
                var lastTs: Int32 = 0
                tx.scanTopMessages(peerId: pid, namespace: Namespaces.Message.Cloud, limit: 15) { m in
                    msgCount += 1
                    if lastTs == 0 {
                        lastTs = m.timestamp
                        lastSnippet = m.text.isEmpty ? "[Медиа/Сервис]" : String(m.text.prefix(42))
                    }
                    return true
                }

                let inD = dialogPeers.contains(pid)
                let inC = contactPeers.contains(pid)
                let scopeTag = (inD && inC) ? "Диалог + Контакт" : (inD ? "Диалог" : "Контакт")
                let dateTag = lastTs > 0 ? " · \(df.string(from: Date(timeIntervalSince1970: TimeInterval(lastTs))))" : ""
                let msgInfo = lastSnippet.isEmpty ? "пусто" : "«\(lastSnippet)»"
                let memorable = msgCount >= 10
                found.append(MTDeletedAccountCandidate(
                    peerId: pid,
                    inDialogs: inD,
                    inContacts: inC,
                    subtitle: "\(scopeTag)\(dateTag) · \(msgInfo)\(memorable ? " [Памятный чат?]" : "")",
                    hasMemorableHistory: memorable
                ))
            }
            return found.sorted { $0.peerId.toInt64() < $1.peerId.toInt64() }
        } |> deliverOnMainQueue).startStandalone(next: { list in
            // Auto-check only empty/non-memorable deleted accounts so memorable chats stay safe by default!
            let safeDefaultChecks = Set(list.filter { !$0.hasMemorableHistory }.map { $0.peerId.toInt64() })
            let updated = stateValue.modify { _ in
                return MTDeletedCleanerState(loading: false, candidates: list, selectedIds: safeDefaultChecks)
            }
            statePromise.set(updated)
        })
    }

    DispatchQueue.main.async {
        scanNow()
    }

    let modelSignal: Signal<MTNativeScreenModel, NoError> = statePromise.get()
    |> map { st -> MTNativeScreenModel in
        var screen = MTNativeScreenModel(title: "Удалённые аккаунты")

        screen.sections.append([
            MTNativeRow(id: "dc.ctrl.h", kind: .header("Пакетная очистка «собачек» (#1034)")),
            MTNativeRow(id: "dc.sel.all", kind: .action(
                title: "Выбрать все (\(st.candidates.count))",
                destructive: false,
                enabled: !st.candidates.isEmpty
            )),
            MTNativeRow(id: "dc.sel.none", kind: .action(
                title: "Снять все галочки",
                destructive: false,
                enabled: !st.selectedIds.isEmpty
            )),
            MTNativeRow(id: "dc.exec", kind: .action(
                title: "Удалить отмеченные (\(st.selectedIds.count))",
                destructive: true,
                enabled: !st.selectedIds.isEmpty
            )),
            MTNativeRow(id: "dc.f", kind: .footer("Переписки с историей ≥10 сообщений по умолчанию НЕ отмечены галочкой, чтобы вы случайно не удалили памятный диалог."))
        ])

        screen.tap["dc.sel.all"] = {
            let next = stateValue.modify { cur in
                var s = cur
                s.selectedIds = Set(cur.candidates.map { $0.peerId.toInt64() })
                return s
            }
            statePromise.set(next)
        }
        screen.tap["dc.sel.none"] = {
            let next = stateValue.modify { cur in
                var s = cur
                s.selectedIds.removeAll()
                return s
            }
            statePromise.set(next)
        }
        screen.tap["dc.exec"] = {
            let snap = stateValue.with { $0 }
            let chosen = snap.candidates.filter { snap.selectedIds.contains($0.peerId.toInt64()) }
            guard !chosen.isEmpty else { return }
            mtPresentNativeAlert(
                context: context,
                from: weakController,
                title: "Удалить выбранные «собачки» (\(chosen.count))?",
                text: "Отмеченные удалённые аккаунты будут убраны из списка контактов и диалогов.",
                confirmTitle: "Удалить (\(chosen.count))",
                destructive: true,
                confirmAction: {
                    let contactIds = chosen.filter { $0.inContacts }.map { $0.peerId }
                    let dialogIds = chosen.filter { $0.inDialogs }.map { $0.peerId }
                    if !contactIds.isEmpty {
                        let _ = context.engine.contacts.deleteContacts(peerIds: contactIds).startStandalone()
                    }
                    if !dialogIds.isEmpty {
                        let _ = context.engine.peers.removePeerChats(peerIds: dialogIds, deleteGloballyIfPossible: false).startStandalone()
                    }
                    let removedSet = Set(chosen.map { $0.peerId.toInt64() })
                    let after = stateValue.modify { cur in
                        var s = cur
                        s.candidates.removeAll { removedSet.contains($0.peerId.toInt64()) }
                        s.selectedIds.subtract(removedSet)
                        return s
                    }
                    statePromise.set(after)
                    mtPresentNativeToast(context: context, from: weakController, text: "Очищено удалённых аккаунтов: \(chosen.count) (#1034)")
                    MTMediaTokWave23Tools.appendAutomationLog(
                        module: "Чистка собачек #1034",
                        detail: "Удалено \(chosen.count) Deleted Account",
                        savedSeconds: chosen.count * 6
                    )
                }
            )
        }

        var listRows: [MTNativeRow] = [
            MTNativeRow(id: "dc.list.h", kind: .header("Найденные Deleted Account (\(st.candidates.count))"))
        ]
        if st.loading {
            listRows.append(MTNativeRow(id: "dc.loading", kind: .info("Сканирую диалоги, Архив и контакты...")))
        } else if st.candidates.isEmpty {
            listRows.append(MTNativeRow(id: "dc.empty", kind: .info("Удалённых аккаунтов («собачек») в ваших диалогах и контактах не найдено!")))
        } else {
            for item in st.candidates {
                let raw = item.peerId.toInt64()
                let rowId = "dc.item.\(raw)"
                let checked = st.selectedIds.contains(raw)
                listRows.append(MTNativeRow(
                    id: rowId,
                    kind: .check(
                        title: "Deleted Account (ID \(item.peerId.id._internalGetInt64Value()))",
                        subtitle: item.subtitle,
                        checked: checked
                    )
                ))
                screen.tap[rowId] = {
                    let next = stateValue.modify { cur in
                        var s = cur
                        if s.selectedIds.contains(raw) {
                            s.selectedIds.remove(raw)
                        } else {
                            s.selectedIds.insert(raw)
                        }
                        return s
                    }
                    statePromise.set(next)
                }
            }
        }
        screen.sections.append(listRows)
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}

// MARK: 5) #1039 Phantom Typing Journal Screen (.phantom)

private func mtMakeWave26PhantomLogController(context: AccountContext) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revCounter = Atomic<Int>(value: 0)
    let bump: () -> Void = {
        revision.set(revCounter.modify { $0 + 1 })
    }
    weak var weakController: ItemListController?

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave26Tools.loadConfig()
        let entries = MTMediaTokWave26Tools.loadPhantomTypingEntries()
        var screen = MTNativeScreenModel(title: "Фантомный набор (#1039)")

        screen.sections.append([
            MTNativeRow(id: "ph.h", kind: .header("Детектор несостоявшихся сообщений")),
            MTNativeRow(id: "ph.on", kind: .toggle(
                title: "Логировать фантомный набор / запись ГС",
                value: cfg.phantomTypingEnabled,
                enabled: true
            )),
            MTNativeRow(id: "ph.clear", kind: .action(
                title: "Очистить журнал (\(entries.count))",
                destructive: true,
                enabled: !entries.isEmpty
            )),
            MTNativeRow(id: "ph.f", kind: .footer("Фиксирует сессии набора текста или записи голосового/кружка, после окончания которых за 12 секунд собеседник так ничего и не отправил."))
        ])

        screen.toggle["ph.on"] = { isOn in
            var c = MTMediaTokWave26Tools.loadConfig()
            c.phantomTypingEnabled = isOn
            MTMediaTokWave26Tools.saveConfig(c)
            bump()
        }
        screen.tap["ph.clear"] = {
            MTMediaTokWave26Tools.clearPhantomTypingEntries()
            mtPresentNativeToast(context: context, from: weakController, text: "Журнал фантомного набора очищен")
            bump()
        }

        let df = DateFormatter()
        df.dateFormat = "HH:mm (dd.MM)"
        var logRows: [MTNativeRow] = [
            MTNativeRow(id: "ph.list.h", kind: .header("Зафиксированные сессии (\(entries.count))"))
        ]
        if entries.isEmpty {
            logRows.append(MTNativeRow(id: "ph.empty", kind: .info("Пока нет записей. Оставьте тумблер включённым — записи появятся автоматически.")))
        } else {
            for item in entries.prefix(100) {
                let timeStr = df.string(from: Date(timeIntervalSince1970: TimeInterval(item.startedUnix)))
                let line = "\(item.peerTitle)\n\(item.activityLabel) \(item.durationSeconds) сек в \(timeStr) — ничего не отправлено"
                logRows.append(MTNativeRow(id: "ph.i.\(item.id)", kind: .info(line)))
            }
        }
        screen.sections.append(logRows)
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}

// MARK: 6) #1727 Eternal Moderator Action Log Screen (.adminlog)

private struct MTEternalAdminLogScreenState: Equatable {
    var syncing: Bool = false
    var onlyDeletedPosts: Bool = false
    var entries: [MTEternalAdminLogEntry] = []
}

private func mtMakeWave26EternalAdminLogController(context: AccountContext, peerId: PeerId) -> ItemListController {
    let initial = MTEternalAdminLogScreenState(
        syncing: false,
        onlyDeletedPosts: false,
        entries: MTMediaTokWave26Tools.loadEternalAdminLog(for: peerId)
    )
    let statePromise = ValuePromise(initial, ignoreRepeated: true)
    let stateValue = Atomic(value: initial)
    weak var weakController: ItemListController?

    let triggerSync: () -> Void = {
        let s1 = stateValue.modify { cur in var c = cur; c.syncing = true; return c }
        statePromise.set(s1)
        MTMediaTokWave26Tools.syncEternalAdminLog(context: context, peerId: peerId) { added, total in
            let s2 = stateValue.modify { cur in
                var c = cur
                c.syncing = false
                c.entries = MTMediaTokWave26Tools.loadEternalAdminLog(for: peerId)
                return c
            }
            statePromise.set(s2)
            mtPresentNativeToast(
                context: context,
                from: weakController,
                text: "Вечный Админ-Лог (#1727): новых событий +\(added) (всего на диске: \(total))"
            )
        }
    }

    DispatchQueue.main.async {
        triggerSync()
    }

    let modelSignal: Signal<MTNativeScreenModel, NoError> = statePromise.get()
    |> map { st -> MTNativeScreenModel in
        let cfg = MTMediaTokWave26Tools.loadConfig()
        let isAuto = cfg.autoSyncAdminLogPeerIds.contains(peerId.toInt64())
        var screen = MTNativeScreenModel(title: "Вечный Админ-Лог")

        screen.sections.append([
            MTNativeRow(id: "al.h", kind: .header("Локальное хранилище без лимита 48 часов (#1727)")),
            MTNativeRow(id: "al.sync", kind: .action(
                title: st.syncing ? "Выкачиваю события с сервера..." : "Синхронизировать журнал сейчас",
                destructive: false,
                enabled: !st.syncing
            )),
            MTNativeRow(id: "al.auto", kind: .toggle(
                title: "Фоновая докачка этого чата каждые 15 мин",
                value: isAuto,
                enabled: true
            )),
            MTNativeRow(id: "al.delonly", kind: .toggle(
                title: "Показывать только удалённые посты",
                value: st.onlyDeletedPosts,
                enabled: true
            )),
            MTNativeRow(id: "al.f", kind: .footer("Telegram удаляет серверный журнал действий через 48 часов. MediaTok сохраняет выкачанные события, имена модераторов и полный текст снесённых постов вечно на диске устройства."))
        ])

        screen.tap["al.sync"] = {
            triggerSync()
        }
        screen.toggle["al.auto"] = { isOn in
            var c = MTMediaTokWave26Tools.loadConfig()
            let raw = peerId.toInt64()
            if isOn {
                if !c.autoSyncAdminLogPeerIds.contains(raw) {
                    c.autoSyncAdminLogPeerIds.append(raw)
                }
            } else {
                c.autoSyncAdminLogPeerIds.removeAll { $0 == raw }
            }
            MTMediaTokWave26Tools.saveConfig(c)
            statePromise.set(stateValue.with { $0 })
        }
        screen.toggle["al.delonly"] = { isOn in
            let next = stateValue.modify { cur in var c = cur; c.onlyDeletedPosts = isOn; return c }
            statePromise.set(next)
        }

        let visible = st.onlyDeletedPosts ? st.entries.filter { $0.kind == "delete" } : st.entries
        let df = DateFormatter()
        df.dateFormat = "dd.MM.yy HH:mm:ss"

        var evRows: [MTNativeRow] = [
            MTNativeRow(id: "al.ev.h", kind: .header("Сохранённые события (\(visible.count))"))
        ]
        if visible.isEmpty {
            evRows.append(MTNativeRow(
                id: "al.empty",
                kind: .info(st.syncing ? "Загружаю channelAdminLogEvents..." : "Событий пока нет (убедитесь, что у вас есть права администратора в этом канале/супергруппе).")
            ))
        } else {
            for item in visible.prefix(120) {
                let rowId = "al.ev.\(item.eventId)"
                let dateStr = df.string(from: Date(timeIntervalSince1970: TimeInterval(item.date)))
                let bodyPreview = item.deletedText.map { "\nТекст: «\(String($0.prefix(90)))»" } ?? ""
                evRows.append(MTNativeRow(
                    id: rowId,
                    kind: .disclosure(
                        title: "[\(dateStr)] \(item.adminName)",
                        label: item.kind == "delete" ? "Снёс пост" : item.kind,
                        icon: nil,
                        enabled: true
                    )
                ))
                evRows.append(MTNativeRow(
                    id: "\(rowId).txt",
                    kind: .info("\(item.summary)\(bodyPreview)")
                ))
                screen.tap[rowId] = {
                    let fullBody = item.deletedText ?? item.summary
                    let prevNote = item.previousText.map { "\n\nПредыдущая версия:\n\($0)" } ?? ""
                    mtPresentNativeAlert(
                        context: context,
                        from: weakController,
                        title: "\(item.adminName) · \(dateStr)",
                        text: "\(item.summary)\n\n\(fullBody)\(prevNote)",
                        confirmTitle: "Скопировать текст",
                        destructive: false,
                        confirmAction: {
                            UIPasteboard.general.string = fullBody
                            mtPresentNativeToast(context: context, from: weakController, text: "Текст скопирован")
                        }
                    )
                }
            }
        }
        screen.sections.append(evRows)
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}

// MARK: 7) #1749 Session Lockdown & 777000 Watchdog Screen (.lockdown)

private func mtMakeWave26LockdownController(context: AccountContext) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revCounter = Atomic<Int>(value: 0)
    let bump: () -> Void = {
        revision.set(revCounter.modify { $0 + 1 })
    }
    let auditBox = MTWave26Box<(loaded: Bool, currentAgeSec: Int, foreignCount: Int, webDesktopCount: Int)>(
        (loaded: false, currentAgeSec: 0, foreignCount: 0, webDesktopCount: 0)
    )
    let sessionsCtx = context.engine.privacy.activeSessions()
    let _ = (sessionsCtx.state
    |> filter { !$0.isLoadingMore }
    |> take(1)
    |> deliverOnMainQueue).start(next: { state in
        let nowSec = Int(Date().timeIntervalSince1970)
        var curAge = 0
        var foreign = 0
        var webDesktop = 0
        for s in state.sessions where s.hash != 0 {
            if s.isCurrent {
                curAge = s.creationDate > 0 ? max(0, nowSec - Int(s.creationDate)) : 0
            } else {
                foreign += 1
                let sig = "\(s.platform) \(s.appName) \(s.deviceModel)".lowercased()
                if sig.contains("web") || sig.contains("desktop") || sig.contains("windows") || sig.contains("macos") || sig.contains("linux") {
                    webDesktop += 1
                }
            }
        }
        auditBox.withLock {
            $0 = (loaded: true, currentAgeSec: curAge, foreignCount: foreign, webDesktopCount: webDesktop)
        }
        bump()
    })
    weak var weakController: ItemListController?

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave26Tools.loadConfig()
        let logs = MTMediaTokWave26Tools.loadLockdownLogs()
        let audit = auditBox.withLock { $0 }
        let nowSec = Int(Date().timeIntervalSince1970)
        let pauseLeft = MTMediaTokWave26Tools.remainingLockdownPauseSeconds(cfg: cfg, nowSec: nowSec)
        let isPaused = pauseLeft > 0
        var screen = MTNativeScreenModel(title: "Session Lockdown (#1749)")

        let pauseTitle: String
        if isPaused {
            let m = pauseLeft / 60
            let s = pauseLeft % 60
            pauseTitle = String(format: "Пауза активна (%d:%02d) — возобновить Lockdown", m, s)
        } else {
            pauseTitle = "Пауза Lockdown на 10 мин (для входа с другого устройства)"
        }

        let readinessInfo: String
        if audit.loaded {
            if audit.currentAgeSec >= 86400 {
                readinessInfo = "✅ Сессия старше 24ч (\(audit.currentAgeSec / 3600) ч) — серверный сброс других устройств разблокирован.\nАктивных сторонних сессий: \(audit.foreignCount) (Web/Desktop: \(audit.webDesktopCount))."
            } else if audit.currentAgeSec > 0 {
                let rem = max(0, 86400 - audit.currentAgeSec)
                let remH = rem / 3600
                let remM = (rem % 3600) / 60
                readinessInfo = "⏳ Сессии меньше 24ч — до разблокировки сброса (FRESH_RESET_AUTHORISATION_FORBIDDEN) осталось ~\(remH) ч \(remM) мин.\nАктивных сторонних сессий: \(audit.foreignCount) (Web/Desktop: \(audit.webDesktopCount))."
            } else {
                readinessInfo = "⚠️ Сервер разрешает сбрасывать другие сессии только если текущему входу >= 24ч.\nАктивных сторонних сессий: \(audit.foreignCount) (Web/Desktop: \(audit.webDesktopCount))."
            }
        } else {
            readinessInfo = "⏳ Загрузка статуса 24ч ограничения и активных сессий…"
        }

        screen.sections.append([
            MTNativeRow(id: "ld.warn.h", kind: .header("Готовность 24ч ограничения & Аудит сессий (#3195)")),
            MTNativeRow(
                id: "ld.warn.info",
                kind: .info(readinessInfo)
            )
        ])

        screen.sections.append([
            MTNativeRow(id: "ld.h", kind: .header("Мультиаккаунт-защита от угона по коду")),
            MTNativeRow(id: "ld.watch", kind: .toggle(
                title: "Сторож кодов 777000 на всех аккаунтах",
                value: cfg.loginAttackWatchdogEnabled,
                enabled: true
            )),
            MTNativeRow(id: "ld.active", kind: .toggle(
                title: "Активный Session Lockdown (авто-сброс)",
                value: cfg.sessionLockdownActive,
                enabled: true
            )),
            MTNativeRow(id: "ld.pause10m", kind: .action(
                title: pauseTitle,
                destructive: false,
                enabled: true
            )),
            MTNativeRow(id: "ld.drop.fresh", kind: .action(
                title: "Сбросить свежие чужие сессии (<24ч) сейчас",
                destructive: true,
                enabled: true
            )),
            MTNativeRow(id: "ld.drop.all", kind: .action(
                title: "Сбросить все сторонние сессии (кроме белого списка)",
                destructive: true,
                enabled: true
            )),
            MTNativeRow(id: "ld.f", kind: .footer("В режиме Session Lockdown цикл activeSessionsContext автоматически завершает новые и неподтверждённые 2FA сессии, кроме устройств из белого списка. Перед входом со своего нового телефона/ПК нажмите «Пауза на 10 мин»."))
        ])

        screen.toggle["ld.watch"] = { isOn in
            var c = MTMediaTokWave26Tools.loadConfig()
            c.loginAttackWatchdogEnabled = isOn
            MTMediaTokWave26Tools.saveConfig(c)
            bump()
        }
        screen.toggle["ld.active"] = { isOn in
            var c = MTMediaTokWave26Tools.loadConfig()
            c.sessionLockdownActive = isOn
            if isOn {
                c.lockdownPausedUntilUnix = 0
                c.lockdownEnabledAtUnix = Int(Date().timeIntervalSince1970)
            }
            MTMediaTokWave26Tools.saveConfig(c)
            mtPresentNativeToast(
                context: context,
                from: weakController,
                text: isOn ? "Session Lockdown активирован (защищены текущие и белый список)!" : "Session Lockdown выключен"
            )
            bump()
        }
        screen.tap["ld.pause10m"] = {
            if MTMediaTokWave26Tools.isLockdownPaused() {
                MTMediaTokWave26Tools.resumeLockdownNow(context: context, from: weakController)
            } else {
                MTMediaTokWave26Tools.pauseLockdownForTenMinutes(context: context, from: weakController)
            }
            bump()
        }
        screen.tap["ld.drop.fresh"] = {
            MTMediaTokWave26Tools.terminateForeignSessionsNow(context: context, onlyFresh: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { bump() }
        }
        screen.tap["ld.drop.all"] = {
            let wlNote = cfg.lockdownWhitelist.isEmpty
                ? "Все активные сеансы кроме текущего iPhone на всех подключённых аккаунтах будут разорваны."
                : "Все активные сеансы, НЕ попадающие в белый список (\(cfg.lockdownWhitelist.count) прав.), будут разорваны."
            mtPresentNativeAlert(
                context: context,
                from: weakController,
                title: "Завершить сторонние сессии?",
                text: wlNote,
                confirmTitle: "Сбросить",
                destructive: true,
                confirmAction: {
                    MTMediaTokWave26Tools.terminateForeignSessionsNow(context: context, onlyFresh: false)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { bump() }
                }
            )
        }

        // Section: Device / Client / IP Whitelist
        var wlRows: [MTNativeRow] = [
            MTNativeRow(id: "ld.wl.h", kind: .header("Белый список устройств / клиентов / IP (\(cfg.lockdownWhitelist.count))")),
            MTNativeRow(id: "ld.wl.add", kind: .action(
                title: "Добавить устройство, клиент или IP в белый список…",
                destructive: false,
                enabled: true
            )),
            MTNativeRow(id: "ld.wl.active", kind: .action(
                title: "Добавить из текущих активных сессий…",
                destructive: false,
                enabled: true
            )),
            MTNativeRow(id: "ld.wl.trustAll", kind: .action(
                title: "Доверять всем текущим сессиям (в белый список)",
                destructive: false,
                enabled: true
            ))
        ]
        if cfg.lockdownWhitelist.isEmpty {
            wlRows.append(MTNativeRow(
                id: "ld.wl.empty",
                kind: .footer("Белый список пуст. Добавьте модель устройства (например MacBook, Windows), имя клиента (MediaTok, Telegram Desktop) или IP-адрес, чтобы Lockdown никогда не сбрасывал ваши устройства.")
            ))
        } else {
            for (idx, pattern) in cfg.lockdownWhitelist.enumerated() {
                let rowId = "ld.wl.item.\(idx)"
                wlRows.append(MTNativeRow(
                    id: rowId,
                    kind: .disclosure(
                        title: pattern,
                        label: "Защищён",
                        icon: .system("checkmark.shield.fill"),
                        enabled: true
                    )
                ))
                screen.tap[rowId] = {
                    mtPresentNativeAlert(
                        context: context,
                        from: weakController,
                        title: "Убрать из белого списка?",
                        text: "Правило «\(pattern)» больше не будет защищать совпадающие сессии от Session Lockdown.",
                        confirmTitle: "Удалить",
                        destructive: true,
                        confirmAction: {
                            var c = MTMediaTokWave26Tools.loadConfig()
                            c.lockdownWhitelist.removeAll { $0.caseInsensitiveCompare(pattern) == .orderedSame }
                            MTMediaTokWave26Tools.saveConfig(c)
                            bump()
                            mtPresentNativeToast(context: context, from: weakController, text: "Правило удалено из белого списка")
                        }
                    )
                }
            }
            wlRows.append(MTNativeRow(
                id: "ld.wl.f",
                kind: .footer("Совпадение проверяется без учёта регистра по модели устройства, названию клиента, платформе и IP-адресу. Нажмите на правило, чтобы удалить его.")
            ))
        }
        screen.sections.append(wlRows)

        screen.tap["ld.wl.add"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Добавить в белый список Lockdown",
                subtitle: "Введите часть названия устройства, клиента или IP (например MacBook Pro, MediaTok, 192.168.):",
                placeholder: "MacBook / MediaTok / IP",
                characterLimit: 96,
                apply: { raw in
                    let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !clean.isEmpty else { return }
                    var c = MTMediaTokWave26Tools.loadConfig()
                    if !c.lockdownWhitelist.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
                        c.lockdownWhitelist.append(clean)
                        MTMediaTokWave26Tools.saveConfig(c)
                        bump()
                        mtPresentNativeToast(context: context, from: weakController, text: "«\(clean)» добавлено в белый список Lockdown")
                    }
                }
            )
        }

        screen.tap["ld.wl.active"] = {
            let sessionsCtx = context.engine.privacy.activeSessions()
            let _ = (sessionsCtx.state
            |> filter { !$0.isLoadingMore }
            |> take(1)
            |> deliverOnMainQueue).startStandalone(next: { state in
                let others = state.sessions.filter { !$0.isCurrent }
                guard !others.isEmpty else {
                    mtPresentNativeToast(context: context, from: weakController, text: "Других активных сессий сейчас нет")
                    return
                }
                var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = []
                for session in others.prefix(12) {
                    let model = session.deviceModel.trimmingCharacters(in: .whitespacesAndNewlines)
                    let ip = session.ip.trimmingCharacters(in: .whitespacesAndNewlines)
                    let title = ip.isEmpty
                        ? "\(session.deviceModel) · \(session.appName)"
                        : "\(session.deviceModel) · \(session.appName) (\(ip))"
                    let token = !model.isEmpty ? model : (!ip.isEmpty ? ip : session.appName)
                    buttons.append((title, false, {
                        var c = MTMediaTokWave26Tools.loadConfig()
                        if !c.lockdownWhitelist.contains(where: { $0.caseInsensitiveCompare(token) == .orderedSame }) {
                            c.lockdownWhitelist.append(token)
                            MTMediaTokWave26Tools.saveConfig(c)
                            bump()
                            mtPresentNativeToast(context: context, from: weakController, text: "Сессия «\(token)» добавлена в белый список")
                        } else {
                            mtPresentNativeToast(context: context, from: weakController, text: "«\(token)» уже в белом списке")
                        }
                    }))
                }
                mtPresentNativeActionSheet(
                    context: context,
                    from: weakController,
                    title: "Выберите сессию для защиты белым списком",
                    buttons: buttons
                )
            })
        }

        screen.tap["ld.wl.trustAll"] = {
            let sessionsCtx = context.engine.privacy.activeSessions()
            let _ = (sessionsCtx.state
            |> filter { !$0.isLoadingMore }
            |> take(1)
            |> deliverOnMainQueue).startStandalone(next: { state in
                let others = state.sessions.filter { !$0.isCurrent }
                guard !others.isEmpty else {
                    mtPresentNativeToast(context: context, from: weakController, text: "Других активных сессий сейчас нет")
                    return
                }
                var c = MTMediaTokWave26Tools.loadConfig()
                var added = 0
                for session in others {
                    let model = session.deviceModel.trimmingCharacters(in: .whitespacesAndNewlines)
                    let ip = session.ip.trimmingCharacters(in: .whitespacesAndNewlines)
                    let token = !model.isEmpty ? model : (!ip.isEmpty ? ip : session.appName)
                    if !token.isEmpty && !c.lockdownWhitelist.contains(where: { $0.caseInsensitiveCompare(token) == .orderedSame }) {
                        c.lockdownWhitelist.append(token)
                        added += 1
                    }
                }
                if added > 0 {
                    MTMediaTokWave26Tools.saveConfig(c)
                    bump()
                    mtPresentNativeToast(context: context, from: weakController, text: "В белый список добавлено сессий: \(added)")
                } else {
                    mtPresentNativeToast(context: context, from: weakController, text: "Все текущие сессии уже в белом списке")
                }
            })
        }

        let df = DateFormatter()
        df.dateFormat = "dd.MM HH:mm:ss"
        var logRows: [MTNativeRow] = [
            MTNativeRow(id: "ld.log.h", kind: .header("Журнал Lockdown (\(logs.count))"))
        ]
        if logs.isEmpty {
            logRows.append(MTNativeRow(id: "ld.empty", kind: .info("Сброшенных подозрительных сессий пока не было.")))
        } else {
            for (idx, entry) in logs.prefix(50).enumerated() {
                let ts = df.string(from: Date(timeIntervalSince1970: TimeInterval(entry.timestamp)))
                logRows.append(MTNativeRow(
                    id: "ld.l.\(idx)",
                    kind: .info("[\(ts)] \(entry.accountLabel)\n\(entry.deviceSummary) · \(entry.ipAndRegion)")
                ))
            }
        }
        screen.sections.append(logRows)
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}

// MARK: 8) Built-in Working MTProto / SOCKS5 Proxies Screen (.proxy)

private func mtMakeWave26BuiltInProxiesController(context: AccountContext) -> ItemListController {
    let nodesPromise = ValuePromise<[MTBuiltInProxyNode]>(MTMediaTokWave26Tools.loadCachedBuiltInProxies(), ignoreRepeated: false)
    let scanningPromise = ValuePromise<Bool>(false, ignoreRepeated: false)
    weak var weakController: ItemListController?

    let proxySettingsSignal: Signal<ProxySettings, NoError> = context.sharedContext.accountManager.sharedData(keys: [SharedDataKeys.proxySettings])
    |> map { sharedData -> ProxySettings in
        return sharedData.entries[SharedDataKeys.proxySettings]?.get(ProxySettings.self) ?? ProxySettings.defaultSettings
    }

    let triggerScan: () -> Void = {
        scanningPromise.set(true)
        MTMediaTokWave26Tools.fetchAndProbeLiveProxies(context: context) { probed in
            nodesPromise.set(probed)
            scanningPromise.set(false)
            let alive = probed.filter { ($0.pingMs ?? -1) >= 0 }.count
            mtPresentNativeToast(
                context: context,
                from: weakController,
                text: alive > 0
                    ? "Найдено живых прокси: \(alive) из \(probed.count)"
                    : "Живые публичные прокси не ответили — используйте импорт tg://proxy?..."
            )
        }
    }

    let modelSignal: Signal<MTNativeScreenModel, NoError> = combineLatest(
        queue: .mainQueue(),
        proxySettingsSignal,
        nodesPromise.get(),
        scanningPromise.get()
    )
    |> map { proxySettings, nodes, isScanning -> MTNativeScreenModel in
        var screen = MTNativeScreenModel(title: "Встроенные прокси MediaTok")

        let statusText: String
        if proxySettings.enabled, let active = proxySettings.activeServer {
            let kind: String
            switch active.connection {
            case .mtp: kind = "MTProto"
            case .socks5: kind = "SOCKS5"
            case .web: kind = "WebProxy"
            }
            statusText = "🟢 Активен \(kind): \(active.host):\(active.port)"
        } else {
            statusText = "⚪️ Прокси выключен (прямое подключение)"
        }

        screen.sections.append([
            MTNativeRow(id: "px.h", kind: .header("Мгновенный обход блокировок без VPN-сертификата")),
            MTNativeRow(id: "px.status", kind: .info(statusText)),
            MTNativeRow(id: "px.auto1tap", kind: .action(
                title: isScanning ? "Проверяю живые MTProto прокси…" : "Подключить лучший живой прокси (1 тап)",
                destructive: false,
                enabled: !isScanning
            )),
            MTNativeRow(id: "px.refresh", kind: .action(
                title: isScanning ? "Сканирование серверов…" : "Подтянуть и пропинговать живые MTProto / SOCKS5",
                destructive: false,
                enabled: !isScanning
            )),
            MTNativeRow(id: "px.import", kind: .action(
                title: "Авто-импорт tg://proxy / tg://socks ссылки…",
                destructive: false,
                enabled: true
            )),
            MTNativeRow(id: "px.disable", kind: .action(
                title: "Отключить прокси (прямое соединение)",
                destructive: true,
                enabled: proxySettings.enabled
            )),
            MTNativeRow(id: "px.f", kind: .footer("Встроенные MTProto и SOCKS5 прокси работают напрямую внутри движка Telegram на ЛЮБОМ сертификате подписи (AltStore, SideStore, ESign, Feather, TrollStore) без платного Apple NetworkExtension VPN entitlement."))
        ])

        screen.tap["px.auto1tap"] = {
            scanningPromise.set(true)
            MTMediaTokWave26Tools.connectBestBuiltInProxyOneTap(context: context, from: weakController) { probed in
                nodesPromise.set(probed)
                scanningPromise.set(false)
            }
        }
        screen.tap["px.refresh"] = {
            triggerScan()
        }
        screen.tap["px.import"] = {
            let pasteboardHint = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let prefill = (pasteboardHint.hasPrefix("tg://") || pasteboardHint.contains("t.me/proxy") || pasteboardHint.contains("t.me/socks")) ? pasteboardHint : ""
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Импорт прокси (MTProto / SOCKS5)",
                subtitle: "Вставьте tg://proxy?server=...&port=...&secret=..., https://t.me/proxy?..., tg://socks?... или host:port:",
                value: prefill,
                placeholder: "tg://proxy?server=...&port=443&secret=ee...",
                characterLimit: 512,
                apply: { raw in
                    guard let parsed = MTMediaTokWave26Tools.parseBuiltInProxyLink(raw) else {
                        mtPresentNativeToast(context: context, from: weakController, text: "Не удалось распознать ссылку tg://proxy или tg://socks")
                        return
                    }
                    mtPresentNativeToast(context: context, from: weakController, text: "Проверяю доступность \(parsed.host):\(parsed.port)…")
                    MTMediaTokWave26Tools.probeProxyTcpLatency(host: parsed.host, port: parsed.port, timeout: 3.0) { ms in
                        DispatchQueue.main.async {
                            var checked = parsed
                            checked.pingMs = ms ?? -1
                            MTMediaTokWave26Tools.applyBuiltInProxyNode(checked, context: context, from: weakController, openTgUrlFallback: true)
                            var updatedList = MTMediaTokWave26Tools.loadCachedBuiltInProxies()
                            updatedList.removeAll { $0.host == checked.host && $0.port == checked.port }
                            updatedList.insert(checked, at: 0)
                            nodesPromise.set(updatedList)
                        }
                    }
                }
            )
        }
        screen.tap["px.disable"] = {
            MTMediaTokWave26Tools.disableBuiltInProxy(context: context, from: weakController)
        }

        // Section: Live Verified Proxies
        let aliveCount = nodes.filter { ($0.pingMs ?? -1) >= 0 }.count
        var listRows: [MTNativeRow] = [
            MTNativeRow(id: "px.list.h", kind: .header("Проверенные прокси (живых: \(aliveCount) / \(nodes.count))"))
        ]
        if nodes.isEmpty {
            listRows.append(MTNativeRow(
                id: "px.list.empty",
                kind: .info("Нажмите «Подтянуть и пропинговать живые MTProto / SOCKS5», чтобы загрузить актуальный список и измерить задержку до каждого сервера.")
            ))
        } else {
            for (idx, node) in nodes.prefix(25).enumerated() {
                let rowId = "px.node.\(idx)"
                let badge: String
                if let ms = node.pingMs {
                    if ms >= 0 {
                        badge = ms < 150 ? "🟢 \(ms) мс" : "🟡 \(ms) мс"
                    } else {
                        badge = "🔴 недоступен"
                    }
                } else {
                    badge = "⚪️ кэш"
                }
                let isActive = proxySettings.enabled
                    && proxySettings.activeServer?.host == node.host
                    && proxySettings.activeServer?.port == node.port
                let prefix = isActive ? "✓ " : ""
                listRows.append(MTNativeRow(
                    id: rowId,
                    kind: .disclosure(
                        title: "\(prefix)\(node.label) · \(node.host):\(node.port)",
                        label: badge,
                        icon: .system(node.isMtProto ? "bolt.shield.fill" : "network"),
                        enabled: true
                    )
                ))
                screen.tap[rowId] = {
                    MTMediaTokWave26Tools.applyBuiltInProxyNode(node, context: context, from: weakController, openTgUrlFallback: true)
                }
            }
        }
        screen.sections.append(listRows)
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}
