import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ItemListUI
import PresentationDataUtils
import AlertUI
import MTCore
import MTHooks
import MTSettingsUI
import MTFeaturesShared

extension MTMenuTabID {
    static let ghostActivities = MTMenuTabID("ghostMode.activities")
}

extension MTMenuSectionID {
    static let ghostActivitiesMain = MTMenuSectionID("ghostMode.activities.main")
    static let ghostExceptionTypes = MTMenuSectionID("ghostMode.exceptions.types")
}

/// Rows of the «Приватность» category: preview, the ghost-mode group and its rows, the
/// exceptions and send-delay tabs, «Следы»; plus «Скрыть сообщения заблокированных» in the
/// «Сообщения › Чаты» section where MediaTok spec puts it.
enum MTGhostMenu {
    static func register() {
        MTGhostPreview.register()
        MTGhostMenu.registerGhostSection()
        MTGhostMenu.registerActivitiesTab()
        MTGhostMenu.registerExceptionsTab()
        MTGhostMenu.registerSendDelayTab()
        MTGhostMenu.registerSendDelayRuntimeHooks()
        MTGhostMenu.registerTraces()
        MTGhostMenu.registerChatsSection()
    }

    // MARK: Ghost mode

    private static func registerGhostSection() {
        let section = MTMenuSectionID.privacyGhostMode

        MTMenuRegistry.register(MTMenuRow(
            id: "ghostMode.group",
            section: section,
            order: 100,
            title: { MTStrings.GhostMode.Menu.group },
            subtitle: { MTStrings.GhostMode.Menu.groupInfo },
            kind: .expandableGroup(master: .account(MTGhostSettings.isEnabled), children: [
                MTMenuRow(id: "ghostMode.hideReadReceipts", section: section, order: 100, title: { MTStrings.GhostMode.Menu.hideReadReceipts }, subtitle: { MTStrings.GhostMode.Menu.hideReadReceiptsInfo }, kind: .toggle(.account(MTGhostSettings.hideReadReceipts)), searchKeywords: { [MTStrings.GhostMode.Menu.keywordRead] }),
                MTMenuRow(id: "ghostMode.hideStoryViews", section: section, order: 200, title: { MTStrings.GhostMode.Menu.hideStoryViews }, subtitle: { MTStrings.GhostMode.Menu.hideStoryViewsInfo }, kind: .toggle(.account(MTGhostSettings.hideStoryViews)), searchKeywords: { [MTStrings.GhostMode.Menu.keywordStories] }),
                MTMenuRow(id: "ghostMode.hideOnline", section: section, order: 300, title: { MTStrings.GhostMode.Menu.hideOnline }, subtitle: { MTStrings.GhostMode.Menu.hideOnlineInfo }, kind: .toggle(.account(MTGhostSettings.hideOnline)), searchKeywords: { [MTStrings.GhostMode.Menu.keywordOnline] }),
                MTMenuRow(id: "ghostMode.hideTyping", section: section, order: 400, title: { MTStrings.GhostMode.Menu.hideTyping }, subtitle: { MTStrings.GhostMode.Menu.hideTypingInfo }, kind: .toggle(.account(MTGhostSettings.hideTyping)), searchKeywords: { [MTStrings.GhostMode.Menu.keywordTyping] })
            ]),
            searchKeywords: { [MTStrings.GhostMode.Menu.keywordGhost] }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "ghostMode.readOnAction",
            section: section,
            order: 300,
            title: { MTStrings.GhostMode.Menu.readOnAction },
            subtitle: { MTStrings.GhostMode.Menu.readOnActionInfo },
            kind: .toggle(.account(MTGhostSettings.readOnAction)),
            isEnabled: { context in
                return MTGhostSettings.isEnabled.value(for: context.accountID)
            }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "ghostMode.alwaysOnline",
            section: section,
            order: 400,
            title: { MTStrings.GhostMode.Menu.alwaysOnline },
            subtitle: { MTStrings.GhostMode.Menu.alwaysOnlineInfo },
            kind: .toggle(.account(MTGhostSettings.alwaysOnline)),
            searchKeywords: { [MTStrings.GhostMode.Menu.keywordOnline] },
            // Grey while ghost mode hides "online": the switch must not look active when it is not.
            isEnabled: { context in
                return !MTGhostPolicy.isFunctionOn(.online, account: context.accountID)
            }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "ghostMode.shadowIgnoreManager",
            section: section,
            order: 650,
            title: { "Теневой игнор — показать / сбросить скрытых" },
            subtitle: { "Список скрытых пиров (#1035) и возврат видимости сообщений в ЛС в 1 тап" },
            icon: .system("eye.slash.circle"),
            kind: .action({ context in
                context.push(MTGhostMenu.makeShadowIgnoreManagerController(context: context.context))
            }),
            searchKeywords: { ["теневой", "игнор", "скрытые", "1035", "лс", "сообщения", "вернуть"] },
            label: { _ in
                let count = MTGhostMenu.loadShadowIgnoredAuthorIds().count
                return count > 0 ? "\(count)" : "Нет"
            }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "ghostMode.readLocally",
            section: section,
            order: 700,
            title: { MTStrings.GhostMode.Menu.readLocally },
            subtitle: { MTStrings.GhostMode.Menu.readLocallyInfo },
            icon: .bundle("Chat/Context Menu/ReadAll"),
            kind: .action({ context in
                MTGhostMenu.confirm(context, title: MTStrings.GhostMode.Menu.readLocallyConfirmTitle, text: MTStrings.GhostMode.Menu.readLocallyConfirmText, action: MTStrings.GhostMode.Menu.readLocally, perform: {
                    let accountContext = context.context
                    let _ = (MTGhostReadAll.readLocally(context: accountContext)
                    |> deliverOnMainQueue).start(next: { count in
                        context.presentToast(MTStrings.GhostMode.Menu.readLocallyDone(count: count))
                    })
                })
            }),
            searchKeywords: { [MTStrings.GhostMode.Menu.keywordRead] },
            label: { context in
                let count = MTGhostReadLedger.shared.localReadCount(account: context.accountID)
                return count > 0 ? "\(count)" : nil
            }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "ghostMode.readOnServer",
            section: section,
            order: 800,
            title: { MTStrings.GhostMode.Menu.readOnServer },
            subtitle: { MTStrings.GhostMode.Menu.readOnServerInfo },
            icon: .bundle("Chat/Context Menu/MarkAsRead"),
            kind: .action({ context in
                MTGhostMenu.confirm(context, title: MTStrings.GhostMode.Menu.readOnServerConfirmTitle, text: MTStrings.GhostMode.Menu.readOnServerConfirmText, action: MTStrings.GhostMode.Menu.readOnServer, perform: {
                    let accountContext = context.context
                    let _ = (MTGhostReadAll.readOnServer(context: accountContext)
                    |> deliverOnMainQueue).start(next: { count in
                        context.presentToast(MTStrings.GhostMode.Menu.readOnServerDone(count: count))
                    })
                })
            }),
            searchKeywords: { [MTStrings.GhostMode.Menu.keywordRead] },
            label: { context in
                let pending = MTGhostReadLedger.shared.pendingKeys(account: context.accountID)
                let count = pending.kept.count + pending.local.count
                return count > 0 ? "\(count)" : nil
            }
        ))
    }

    static func confirm(_ context: MTMenuContext, title: String, text: String, action: String, perform: @escaping () -> Void) {
        let presentationData = context.presentationData
        let alert = textAlertController(context: context.context, title: title, text: text, actions: [
            TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
            TextAlertAction(type: .defaultAction, title: action, action: perform)
        ])
        context.present(alert)
    }

    // MARK: Activity statuses

    static func activityTitle(_ kind: MTGhostActivityKind) -> String {
        switch kind {
        case .typingText:
            return MTStrings.GhostMode.Activity.typingText
        case .recordingVoice:
            return MTStrings.GhostMode.Activity.recordingVoice
        case .recordingInstantVideo:
            return MTStrings.GhostMode.Activity.recordingInstantVideo
        case .uploadingInstantVideo:
            return MTStrings.GhostMode.Activity.uploadingInstantVideo
        case .uploadingVideo:
            return MTStrings.GhostMode.Activity.uploadingVideo
        case .uploadingPhoto:
            return MTStrings.GhostMode.Activity.uploadingPhoto
        case .uploadingFile:
            return MTStrings.GhostMode.Activity.uploadingFile
        case .choosingSticker:
            return MTStrings.GhostMode.Activity.choosingSticker
        case .playingGame:
            return MTStrings.GhostMode.Activity.playingGame
        case .speakingInGroupCall:
            return MTStrings.GhostMode.Activity.speakingInGroupCall
        case .interactingWithEmoji:
            return MTStrings.GhostMode.Activity.interactingWithEmoji
        case .seeingEmojiInteraction:
            return MTStrings.GhostMode.Activity.seeingEmojiInteraction
        }
    }

    private static func registerActivitiesTab() {
        // Shown only while «Не отправлять «печатает»» is on: an empty tab has no link (no dead screen).
        MTMenuRegistry.register(
            tab: MTMenuTabDescriptor(
                id: .ghostActivities,
                parent: .category(.privacy),
                title: { MTStrings.GhostMode.Menu.activities },
                topView: MTMenuTopView(content: .emoji("✍️"), text: { MTStrings.GhostMode.Menu.activitiesInfo }),
                searchKeywords: { [MTStrings.GhostMode.Menu.keywordTyping] }
            ),
            linkIn: .privacyGhostMode,
            order: 200,
            subtitle: { MTStrings.GhostMode.Menu.activitiesInfo },
            icon: .bundle("Chat/Context Menu/Edit"),
            label: { context in
                let account = context.accountID
                var shown = 0
                for kind in MTGhostActivityKind.allCases where MTGhostSettings.shownActivity(kind).value(for: account) {
                    shown += 1
                }
                return MTStrings.GhostMode.Menu.activitiesShown(shown: "\(shown)", total: "\(MTGhostActivityKind.allCases.count)")
            }
        )
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: .ghostActivitiesMain,
            screen: .tab(.ghostActivities),
            order: 200,
            header: { MTStrings.GhostMode.Menu.activitiesHeader },
            footer: { _ in MTStrings.GhostMode.Menu.activitiesFooter },
            isVisible: { context in
                return MTGhostSettings.hideTyping.value(for: context.accountID)
            }
        ))
        var order = 100
        for kind in MTGhostActivityKind.allCases {
            MTMenuRegistry.register(MTMenuRow(
                id: "ghostMode.activityShown.\(kind.rawValue)",
                section: .ghostActivitiesMain,
                order: order,
                title: { MTGhostMenu.activityTitle(kind) },
                kind: .toggle(.account(MTGhostSettings.shownActivity(kind)))
            ))
            order += 100
        }
    }

    // MARK: Exceptions

    /// MediaTok spec: «Чаты / Папки / Типы» as a segment in the navbar of the skeleton's tab. Chats and
    /// folders are runtime rows of their sections (MTGhostExceptionRows); the types are settings.
    private static func registerExceptionsTab() {
        let tab = MTMenuTabID.privacyGhostExceptions
        MTMenuRegistry.register(segments: [
            MTMenuSegment(id: "chats", title: { MTStrings.GhostMode.Exceptions.chats }),
            MTMenuSegment(id: "folders", title: { MTStrings.GhostMode.Exceptions.folders }),
            MTMenuSegment(id: "types", title: { MTStrings.GhostMode.Exceptions.typesSegment })
        ], for: tab)

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTGhostExceptionRows.chatsSection,
            screen: .tab(tab),
            order: 300,
            segment: "chats",
            footer: { _ in MTStrings.GhostMode.Exceptions.chatsInfo }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "ghostMode.exceptions.add",
            section: MTGhostExceptionRows.chatsSection,
            order: 100,
            title: { MTStrings.GhostMode.Exceptions.add },
            icon: .bundle("Chat/Context Menu/AddUser"),
            kind: .action({ context in
                MTGhostExceptionRows.presentPicker(context)
            }),
            searchKeywords: { [MTStrings.GhostMode.Exceptions.chatsInfo] },
            label: { context in
                let count = MTGhostSettings.exceptions.value(for: context.accountID).count
                return count > 0 ? "\(count)" : nil
            }
        ))
        MTMenuRegistry.register(dynamicRowsIn: MTGhostExceptionRows.chatsSection, { context in
            return MTGhostExceptionRows.chatRows(context)
        })

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTGhostExceptionRows.foldersSection,
            screen: .tab(tab),
            order: 400,
            segment: "folders",
            header: { MTStrings.GhostMode.Exceptions.foldersInfo },
            footer: { _ in MTStrings.GhostMode.Exceptions.foldersFooter }
        ))
        MTMenuRegistry.register(dynamicRowsIn: MTGhostExceptionRows.foldersSection, { context in
            return MTGhostExceptionRows.folderRows(context)
        })

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: .ghostExceptionTypes,
            screen: .tab(tab),
            order: 500,
            segment: "types",
            header: { MTStrings.GhostMode.Exceptions.typesHeader },
            footer: { _ in MTStrings.GhostMode.Exceptions.typesFooter }
        ))
        MTMenuRegistry.register(MTMenuRow(id: "ghostMode.exceptAllChannels", section: .ghostExceptionTypes, order: 100, title: { MTStrings.GhostMode.Exceptions.allChannels }, kind: .toggle(.account(MTGhostSettings.exceptAllChannels))))
        MTMenuRegistry.register(MTMenuRow(id: "ghostMode.exceptAllGroups", section: .ghostExceptionTypes, order: 200, title: { MTStrings.GhostMode.Exceptions.allGroups }, kind: .toggle(.account(MTGhostSettings.exceptAllGroups))))
    }

    // MARK: Send delay (100 ms – 1 hour + custom ms/s/m/h input)

    private static let sendDelayPresets: [(title: String, seconds: Double)] = [
        ("100 мс", 0.1),
        ("500 мс", 0.5),
        ("1 сек", 1.0),
        ("3 сек", 3.0),
        ("5 сек", 5.0),
        ("15 сек", 15.0),
        ("30 сек", 30.0),
        ("1 мин", 60.0),
        ("5 мин", 300.0),
        ("1 час", 3600.0)
    ]

    static func formatSendDelay(_ seconds: Double) -> String {
        if !seconds.isFinite || seconds <= 0.0 {
            return "Выкл"
        }
        if seconds < 1.0 {
            let ms = Int((seconds * 1000.0).rounded())
            return "\(ms) мс"
        }
        if seconds < 60.0 {
            let rounded = (seconds * 10.0).rounded() / 10.0
            if abs(rounded - rounded.rounded()) < 0.001 {
                return MTStrings.GhostMode.SendDelay.seconds(count: Int(rounded.rounded()))
            }
            return String(format: "%.1f сек", rounded)
        }
        let totalSec = Int(seconds.rounded())
        if totalSec % 3600 == 0 {
            return "\(totalSec / 3600) ч"
        }
        if totalSec % 60 == 0 && totalSec < 3600 {
            return "\(totalSec / 60) мин"
        }
        if totalSec >= 3600 {
            let h = totalSec / 3600
            let m = (totalSec % 3600) / 60
            return m > 0 ? "\(h) ч \(m) мин" : "\(h) ч"
        }
        let m = totalSec / 60
        let s = totalSec % 60
        return "\(m) мин \(s) сек"
    }

    /// Parses custom delay strings like `"250мс"`, `"500ms"`, `"2.5с"`, `"10"`, `"5м"`, `"1ч"`.
    static func parseSendDelaySeconds(_ raw: String) -> Double? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty else {
            return nil
        }
        let pattern = "^([0-9]+(?:\\.[0-9]+)?)\\s*(мс|ms|msec|ч|час|часа|часов|h|hr|hrs|hour|hours|м|мин|минут|минуты|минута|m|min|mins|minute|minutes|с|сек|секунд|секунды|секунда|s|sec|secs|second|seconds)?$"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []),
              let match = regex.firstMatch(in: cleaned, options: [], range: NSRange(location: 0, length: (cleaned as NSString).length)),
              match.range(at: 1).location != NSNotFound else {
            return nil
        }
        let ns = cleaned as NSString
        guard let value = Double(ns.substring(with: match.range(at: 1))), value.isFinite, value > 0 else {
            return nil
        }
        let unit: String
        if match.numberOfRanges >= 3 && match.range(at: 2).location != NSNotFound {
            unit = ns.substring(with: match.range(at: 2))
        } else {
            unit = "s"
        }
        let multiplier: Double
        if unit == "мс" || unit.hasPrefix("ms") {
            multiplier = 0.001
        } else if unit.hasPrefix("ч") || unit.hasPrefix("h") {
            multiplier = 3600.0
        } else if unit.hasPrefix("м") || unit.hasPrefix("m") {
            multiplier = 60.0
        } else {
            multiplier = 1.0
        }
        let seconds = value * multiplier
        return max(0.05, min(86_400.0, seconds))
    }

    private static func presentCustomSendDelayPrompt(_ context: MTMenuContext) {
        let current = MTGhostSettings.sendDelaySeconds.value(for: context.accountID)
        context.presentPrompt(
            title: "Своя задержка отправки",
            subtitle: "Укажите время в мс / сек / мин / ч (например 250мс, 2.5с, 15с, 3м, 1ч):",
            value: MTGhostMenu.formatSendDelay(current),
            placeholder: "500мс / 5с / 1м / 1ч",
            characterLimit: 24,
            apply: { raw in
                guard let parsed = MTGhostMenu.parseSendDelaySeconds(raw) else {
                    context.presentToast("Неверный формат. Пример: 250мс, 3с, 5м или 1ч")
                    return
                }
                MTGhostSettings.sendDelaySeconds.set(parsed, for: context.accountID)
                context.presentToast("Задержка отправки: \(MTGhostMenu.formatSendDelay(parsed))")
            }
        )
    }

    private static func registerSendDelayTab() {
        let main = MTMenuSectionID.main(of: .privacySendDelay)
        MTMenuRegistry.register(MTMenuRow(
            id: "sendDelay.isEnabled",
            section: main,
            order: 100,
            title: { MTStrings.GhostMode.SendDelay.toggle },
            subtitle: { MTStrings.GhostMode.SendDelay.toggleInfo },
            kind: .toggle(.account(MTGhostSettings.sendDelayEnabled))
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "sendDelay.seconds",
            section: main,
            order: 200,
            title: { MTStrings.GhostMode.SendDelay.delay },
            subtitle: { "100 мс / 500 мс / 1с / 3с / 5с / 15с / 30с / 1м / 5м / 1ч + свой ввод" },
            kind: .action({ context in
                var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = MTGhostMenu.sendDelayPresets.map { preset in
                    return (preset.title, false, {
                        MTGhostSettings.sendDelaySeconds.set(preset.seconds, for: context.accountID)
                        context.presentToast("Задержка отправки: \(preset.title)")
                    })
                }
                buttons.append(("Свой ввод (мс / сек / мин / ч)…", false, {
                    MTGhostMenu.presentCustomSendDelayPrompt(context)
                }))
                context.presentActionSheet(
                    title: "Задержка перед отправкой",
                    buttons: buttons
                )
            }),
            isVisible: { context in
                return MTGhostSettings.sendDelayEnabled.value(for: context.accountID)
            },
            label: { context in
                let val = MTGhostSettings.sendDelaySeconds.value(for: context.accountID)
                return MTGhostMenu.formatSendDelay(val)
            }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "sendDelay.customInput",
            section: main,
            order: 300,
            title: { "Ввести своё время (мс / сек / мин / ч)…" },
            icon: .system("timer"),
            kind: .action({ context in
                MTGhostMenu.presentCustomSendDelayPrompt(context)
            }),
            isVisible: { context in
                return MTGhostSettings.sendDelayEnabled.value(for: context.accountID)
            }
        ))
    }

    private final class PendingDelayBox: @unchecked Sendable {
        private let lock = NSLock()
        private var map: [Int64: (until: TimeInterval, text: String, work: DispatchWorkItem)] = [:]
        func schedule(peerKey: Int64, text: String, now: TimeInterval, delay: Double, action: @escaping () -> Void) -> Bool {
            lock.lock()
            if let existing = map[peerKey], existing.text == text, now < existing.until {
                lock.unlock()
                return false
            }
            let oldWork = map[peerKey]?.work
            let item = DispatchWorkItem(block: action)
            map[peerKey] = (until: now + delay + 0.5, text: text, work: item)
            lock.unlock()
            oldWork?.cancel()
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
            return true
        }
        func finish(peerKey: Int64) {
            lock.lock()
            map.removeValue(forKey: peerKey)
            lock.unlock()
        }
    }
    private static let pendingDelayBox = PendingDelayBox()

    private static func registerSendDelayRuntimeHooks() {
        // Sub-12s granular delays (100ms, 500ms, 1s, 3s, 5s, custom) run on an exact client-side timer.
        MTChatScreenHooks.willSendText.register({ request, proceed in
            let account = request.context.account.id.mt
            guard MTGhostSettings.sendDelayEnabled.value(for: account) else {
                return false
            }
            if case let .peer(peerId) = request.chatLocation, peerId == request.context.account.peerId {
                return false
            }
            let delay = MTGhostSettings.sendDelaySeconds.value(for: account)
            guard delay.isFinite && delay > 0.0 && delay < 12.0 else {
                return false
            }
            let peerKey: Int64 = request.chatLocation.peerId?.toInt64() ?? 0
            let textSnapshot = request.state.inputText.string
            let now = Date().timeIntervalSinceReferenceDate
            let box = pendingDelayBox
            _ = box.schedule(peerKey: peerKey, text: textSnapshot, now: now, delay: delay) {
                box.finish(peerKey: peerKey)
                proceed()
            }
            return true
        }, order: 120)

        // Override MTGhostCoreHandlers.sendDelay (order 100) so:
        // - sub-12s delays are NOT clamped up to 12s (server sends schedule_date < 10s ahead immediately),
        // - long delays (5 min / 1 hour / custom up to 24h) are NOT clamped down to 180s.
        MTOutgoingHooks.sendDelay.register({ request in
            guard let accountId = MTAccountHooks.accountId(forAccountPeerId: request.accountPeerId) else {
                return nil
            }
            let account = accountId.mt
            guard MTGhostSettings.sendDelayEnabled.value(for: account) else {
                return nil
            }
            if MTSendDelayPolicy.mustSendImmediately(request.attributes) {
                return nil
            }
            if request.peerId == request.accountPeerId || request.peerId.namespace == Namespaces.Peer.SecretChat {
                return nil
            }
            if let peer = request.peer {
                if let user = peer as? TelegramUser, user.botInfo != nil {
                    return nil
                }
            } else if MTGhostPeerTraits.shared.isBot(request.peerId, account: account) {
                return nil
            }
            let rawDelay = MTGhostSettings.sendDelaySeconds.value(for: account)
            guard rawDelay.isFinite && rawDelay > 0.0 else {
                return nil
            }
            if rawDelay < 12.0 {
                return Int32(request.serverTime + 1.0)
            }
            return Int32(request.serverTime + min(86_400.0, rawDelay))
        }, order: 50)
    }

    // MARK: Traces

    private static func registerTraces() {
        // Call confirmation is always ON by default; no redundant toggle row.
        MTMenuRegistry.register(MTMenuRow(id: "ghostMode.warnBeforeStories", section: .privacyTraces, order: 200, title: { MTStrings.GhostMode.Traces.warnBeforeStories }, subtitle: { MTStrings.GhostMode.Traces.warnBeforeStoriesInfo }, kind: .toggle(.global(MTGhostSettings.warnBeforeStories))))
        MTMenuRegistry.register(MTMenuRow(id: "ghostMode.hidePhoneInSettings", section: .privacyTraces, order: 300, title: { MTStrings.GhostMode.Traces.hidePhone }, subtitle: { MTStrings.GhostMode.Traces.hidePhoneInfo }, kind: .toggle(.global(MTGhostSettings.hidePhoneInSettings))))
    }

    // MARK: Messages › Chats

    private static func registerChatsSection() {
        MTMenuRegistry.register(MTMenuRow(
            id: "ghostMode.hideBlockedMessages",
            section: .messagesChats,
            order: 450,
            title: { MTStrings.GhostMode.Blocked.toggle },
            subtitle: { MTStrings.GhostMode.Blocked.toggleInfo },
            kind: .toggle(.account(MTGhostSettings.hideBlockedMessages))
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "ghostMode.chats.shadowIgnoreManager",
            section: .messagesChats,
            order: 452,
            title: { "Теневой игнор — показать / сбросить скрытых" },
            subtitle: { "Вернуть видимость сообщений скрытого человека в ЛС в 1 тап (#1035)" },
            icon: .system("eye.slash.circle"),
            kind: .action({ context in
                context.push(MTGhostMenu.makeShadowIgnoreManagerController(context: context.context))
            }),
            searchKeywords: { ["теневой", "игнор", "скрытые", "1035", "лс", "сообщения", "вернуть"] },
            label: { _ in
                let count = MTGhostMenu.loadShadowIgnoredAuthorIds().count
                return count > 0 ? "\(count)" : "Нет"
            }
        ))
    }

    // MARK: Shadow Ignore (#1035) Manager (reads/updates `mediatok.wave23.config.v1` JSON safely)

    private static let wave23ConfigKey = "mediatok.wave23.config.v1"
    private static let shadowIgnoreDidChangeNotification = Notification.Name("mediatok.wave23.shadowIgnoreDidChange")

    static func loadShadowIgnoredAuthorIds() -> [Int64] {
        guard let data = UserDefaults.standard.data(forKey: MTGhostMenu.wave23ConfigKey),
              let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let rawArray = dict["shadowIgnoredAuthorIds"] as? [Any] else {
            return []
        }
        var result: [Int64] = []
        var seen = Set<Int64>()
        for item in rawArray {
            let val: Int64?
            if let num = item as? NSNumber {
                val = num.int64Value
            } else if let i64 = item as? Int64 {
                val = i64
            } else if let i = item as? Int {
                val = Int64(i)
            } else {
                val = nil
            }
            if let val, seen.insert(val).inserted {
                result.append(val)
            }
        }
        return result
    }

    @discardableResult
    static func updateShadowIgnoredAuthorIds(_ transform: ([Int64]) -> [Int64]) -> [Int64] {
        let current = MTGhostMenu.loadShadowIgnoredAuthorIds()
        let updated = transform(current)
        var dict: [String: Any] = [:]
        if let data = UserDefaults.standard.data(forKey: MTGhostMenu.wave23ConfigKey),
           let existing = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            dict = existing
        }
        dict["shadowIgnoredAuthorIds"] = updated.map { NSNumber(value: $0) }
        if let encoded = try? JSONSerialization.data(withJSONObject: dict, options: []) {
            UserDefaults.standard.set(encoded, forKey: MTGhostMenu.wave23ConfigKey)
        }
        NotificationCenter.default.post(name: MTGhostMenu.shadowIgnoreDidChangeNotification, object: nil)
        MTMessageDecorationHooks.redrawAll()
        return updated
    }

    private struct ShadowIgnoreListArguments {
        let context: AccountContext
        let unhidePeer: (Int64, EnginePeer?, String) -> Void
        let clearAll: () -> Void
    }

    private enum ShadowIgnoreListEntry: ItemListNodeEntry {
        case header(Int32, String)
        case clearAll(Int32, String, Bool)
        case peerRow(Int32, Int, Int64, EnginePeer?, String)
        case empty(Int32, String)
        case footer(Int32, String)

        var section: ItemListSectionId {
            switch self {
            case let .header(s, _),
                 let .clearAll(s, _, _),
                 let .peerRow(s, _, _, _, _),
                 let .empty(s, _),
                 let .footer(s, _):
                return ItemListSectionId(s)
            }
        }

        var stableId: String {
            switch self {
            case let .header(s, _): return "h_\(s)"
            case .clearAll: return "clear_all"
            case let .peerRow(_, _, rawId, _, _): return "peer_\(rawId)"
            case .empty: return "empty"
            case let .footer(s, _): return "f_\(s)"
            }
        }

        static func == (lhs: ShadowIgnoreListEntry, rhs: ShadowIgnoreListEntry) -> Bool {
            switch lhs {
            case let .header(ls, lt):
                if case let .header(rs, rt) = rhs { return ls == rs && lt == rt }
                return false
            case let .clearAll(ls, lt, le):
                if case let .clearAll(rs, rt, re) = rhs { return ls == rs && lt == rt && le == re }
                return false
            case let .peerRow(ls, li, lid, lp, ltitle):
                if case let .peerRow(rs, ri, rid, rp, rtitle) = rhs {
                    return ls == rs && li == ri && lid == rid && lp == rp && ltitle == rtitle
                }
                return false
            case let .empty(ls, lt):
                if case let .empty(rs, rt) = rhs { return ls == rs && lt == rt }
                return false
            case let .footer(ls, lt):
                if case let .footer(rs, rt) = rhs { return ls == rs && lt == rt }
                return false
            }
        }

        static func < (lhs: ShadowIgnoreListEntry, rhs: ShadowIgnoreListEntry) -> Bool {
            if lhs.section != rhs.section {
                return lhs.section < rhs.section
            }
            func rank(_ entry: ShadowIgnoreListEntry) -> Int {
                switch entry {
                case .header: return 0
                case .clearAll: return 1
                case let .peerRow(_, idx, _, _, _): return 10 + idx
                case .empty: return 10
                case .footer: return 10000
                }
            }
            return rank(lhs) < rank(rhs)
        }

        func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
            let args = arguments as! ShadowIgnoreListArguments
            switch self {
            case let .header(_, text):
                return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
            case let .clearAll(_, title, enabled):
                return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: enabled ? .destructive : .disabled, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                    if enabled {
                        args.clearAll()
                    }
                })
            case let .peerRow(_, _, rawId, peer, displayTitle):
                if let peer {
                    return ItemListDisclosureItem(
                        presentationData: presentationData,
                        systemStyle: .glass,
                        context: args.context,
                        iconPeer: peer,
                        title: displayTitle,
                        label: "Вернуть",
                        sectionId: self.section,
                        style: .blocks,
                        disclosureStyle: .none,
                        action: {
                            args.unhidePeer(rawId, peer, displayTitle)
                        }
                    )
                }
                return ItemListDisclosureItem(
                    presentationData: presentationData,
                    systemStyle: .glass,
                    title: displayTitle,
                    label: "Вернуть",
                    sectionId: self.section,
                    style: .blocks,
                    disclosureStyle: .none,
                    action: {
                        args.unhidePeer(rawId, nil, displayTitle)
                    }
                )
            case let .empty(_, text):
                return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
            case let .footer(_, text):
                return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
            }
        }
    }

    static func makeShadowIgnoreManagerController(context: AccountContext) -> ItemListController {
        let revision = ValuePromise<Int>(0, ignoreRepeated: false)
        let revCounter = Atomic<Int>(value: 0)
        let bump: () -> Void = {
            revision.set(revCounter.modify { $0 + 1 })
        }

        let resolvedPeersSignal: Signal<[(rawId: Int64, peer: EnginePeer?, title: String)], NoError> = revision.get()
        |> mapToSignal { _ -> Signal<[(rawId: Int64, peer: EnginePeer?, title: String)], NoError> in
            let ids = MTGhostMenu.loadShadowIgnoredAuthorIds()
            guard !ids.isEmpty else {
                return .single([])
            }
            return context.account.postbox.transaction { tx -> [(rawId: Int64, peer: EnginePeer?, title: String)] in
                return ids.map { rawId in
                    let directPeer = tx.getPeer(PeerId(rawId))
                    let userPeer = directPeer ?? tx.getPeer(PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(rawId)))
                    let enginePeer = userPeer.map(EnginePeer.init)
                    let title: String
                    if let enginePeer {
                        if let username = enginePeer.addressName, !username.isEmpty {
                            title = "\(enginePeer.compactDisplayTitle) (@\(username))"
                        } else {
                            title = enginePeer.compactDisplayTitle
                        }
                    } else {
                        title = "ID \(rawId)"
                    }
                    return (rawId: rawId, peer: enginePeer, title: title)
                }
            }
        }

        let arguments = ShadowIgnoreListArguments(
            context: context,
            unhidePeer: { rawId, peer, displayTitle in
                var idsToDrop = Set<Int64>([rawId])
                if let peer {
                    idsToDrop.insert(peer.id.toInt64())
                    idsToDrop.insert(peer.id.id._internalGetInt64Value())
                }
                let _ = MTGhostMenu.updateShadowIgnoredAuthorIds { list in
                    list.filter { !idsToDrop.contains($0) }
                }
                bump()
                mtGhostToast(context: context, text: "Сообщения «\(displayTitle)» снова видны в ЛС и группах")
            },
            clearAll: {
                let _ = MTGhostMenu.updateShadowIgnoredAuthorIds { _ in [] }
                bump()
                mtGhostToast(context: context, text: "Теневой игнор очищен: все скрытые сообщения снова видны")
            }
        )

        let stateSignal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, resolvedPeersSignal)
        |> map { presentationData, items -> (ItemListControllerState, (ItemListNodeState, Any)) in
            var entries: [ShadowIgnoreListEntry] = []
            entries.append(.header(0, "Управление теневым игнором (#1035)"))
            entries.append(.clearAll(0, "Сбросить всех скрытых (\(items.count))", !items.isEmpty))
            entries.append(.footer(0, "Если у вас внезапно пропали сообщения человека в ЛС при выключенном скрытии заблокированных — проверьте список ниже и нажмите на пользователя, чтобы в 1 тап вернуть видимость."))

            entries.append(.header(1, "Скрытые пользователи (\(items.count))"))
            if items.isEmpty {
                entries.append(.empty(1, "Список теневого игнора пуст — никакие сообщения в ЛС не скрыты."))
            } else {
                for (idx, item) in items.enumerated() {
                    entries.append(.peerRow(1, idx, item.rawId, item.peer, item.title))
                }
            }

            let itemListPresentationData = ItemListPresentationData(presentationData)
            let controllerState = ItemListControllerState(
                presentationData: itemListPresentationData,
                title: .text("Теневой игнор"),
                leftNavigationButton: nil,
                rightNavigationButton: nil,
                backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back),
                animateChanges: false
            )
            let listState = ItemListNodeState(
                presentationData: itemListPresentationData,
                entries: entries,
                style: .blocks,
                animateChanges: true
            )
            return (controllerState, (listState, arguments))
        }

        return ItemListController(context: context, state: stateSignal)
    }
}
