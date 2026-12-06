import Foundation
import UIKit
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import MTCore
import MTHooks
import MTSettingsUI
import MTFeaturesShared

/// Display mode for incoming messages matched by the keyword filter (`chats.keywords`).
public enum MTKeywordFilterDisplayMode: String, CaseIterable {
    /// Completely hide matched incoming messages from chat history (default).
    case hide = "hide"
    /// Replace text with a compact 1-line stub ("🚫 Скрыто фильтром").
    case collapse = "collapse"
    /// Render with translucent blur (spoiler overlay + reduced alpha).
    case dim = "dim"
}

/// The «Чаты» section: unlimited search history, hard keyword filter modes, and Anti-Casino Shield.
public enum MTChatsHandlers {
    /// «История поиска без лимита» keeps up to 100,000 recent chats (effectively unlimited; upstream: 20).
    public static let recentSearchCeiling = 100_000

    /// Shared UserDefaults key synchronized with Anti-Casino Shield across modules.
    public static let antiCasinoUserDefaultsKey = "mt_anti_casino_enabled"

    /// How messages matching `chats.keywords` are displayed (default: complete hide).
    public static let keywordFilterMode = MTSetting<String>(
        "chats.keywordFilterMode",
        default: MTKeywordFilterDisplayMode.hide.rawValue
    )

    /// Anti-Casino Shield setting (synced bidirectionally with `UserDefaults` `"mt_anti_casino_enabled"`).
    public static let antiCasino = MTSetting<Bool>("chats.antiCasino", default: false)

    private static var antiCasinoSettingDisposable: Disposable?
    private static var antiCasinoDefaultsObserver: NSObjectProtocol?

    private static let casinoKeywords: [String] = [
        "1win",
        "1xbet",
        "1хбет",
        "melbet",
        "мелбет",
        "mostbet",
        "мостбет",
        "pin-up",
        "pinup",
        "пин-ап",
        "пинап",
        "vulkan",
        "вулкан",
        "фриспин",
        "freespin",
        "казино бонус",
        "бонус казино",
        "онлайн казино",
        "онлайн-казино",
        "слоты",
        "vavada",
        "вавада",
        "azino777",
        "азино777",
        "joycasino",
        "джойказино",
        "dragon money",
        "play fortuna",
        "jetton casino",
        "бонус на первый депозит"
    ]

    public static var currentKeywordFilterMode: MTKeywordFilterDisplayMode {
        return MTKeywordFilterDisplayMode(rawValue: MTChatsHandlers.keywordFilterMode.value) ?? .hide
    }

    public static var isAntiCasinoEnabled: Bool {
        if UserDefaults.standard.object(forKey: MTChatsHandlers.antiCasinoUserDefaultsKey) != nil {
            return UserDefaults.standard.bool(forKey: MTChatsHandlers.antiCasinoUserDefaultsKey)
        }
        return MTChatsHandlers.antiCasino.value
    }

    /// Returns true if text contains slot-machine spam (`🎰`) or known casino/gambling spam triggers.
    public static func isCasinoSpam(text: String) -> Bool {
        if text.isEmpty {
            return false
        }
        if text.contains("🎰") {
            return true
        }
        let lower = text.lowercased()
        for keyword in MTChatsHandlers.casinoKeywords {
            if lower.contains(keyword) {
                return true
            }
        }
        return false
    }

    private static func searchableText(for message: Message) -> String {
        var combined = message.text
        for media in message.media {
            if let webpage = media as? TelegramMediaWebpage, case let .Loaded(content) = webpage.content {
                if let title = content.title, !title.isEmpty {
                    combined += " " + title
                }
                if let text = content.text, !text.isEmpty {
                    combined += " " + text
                }
                if !content.url.isEmpty {
                    combined += " " + content.url
                }
            }
        }
        return combined
    }

    static func register() {
        let _ = MTChatsHandlers.keywordFilterMode
        let _ = MTChatsHandlers.antiCasino

        // Initial bidirectional sync between MTSetting("chats.antiCasino") and UserDefaults("mt_anti_casino_enabled").
        if UserDefaults.standard.object(forKey: MTChatsHandlers.antiCasinoUserDefaultsKey) != nil {
            let saved = UserDefaults.standard.bool(forKey: MTChatsHandlers.antiCasinoUserDefaultsKey)
            if MTChatsHandlers.antiCasino.value != saved {
                MTChatsHandlers.antiCasino.set(saved)
            }
        } else {
            UserDefaults.standard.set(MTChatsHandlers.antiCasino.value, forKey: MTChatsHandlers.antiCasinoUserDefaultsKey)
        }

        MTChatsHandlers.antiCasinoSettingDisposable = (MTChatsHandlers.antiCasino.signal
        |> distinctUntilChanged
        |> deliverOnMainQueue).start(next: { enabled in
            if UserDefaults.standard.object(forKey: MTChatsHandlers.antiCasinoUserDefaultsKey) == nil
                || UserDefaults.standard.bool(forKey: MTChatsHandlers.antiCasinoUserDefaultsKey) != enabled {
                UserDefaults.standard.set(enabled, forKey: MTChatsHandlers.antiCasinoUserDefaultsKey)
            }
            MTMessageDecorationHooks.redrawAll()
        })

        // IMPORTANT: never pass `queue: .main` to `UserDefaults.didChangeNotification` — NSNotificationCenter
        // uses `-[NSOperation waitUntilFinished]` synchronously on the posting thread, which deadlocks any
        // background queue (e.g. AccountManager / resetWalletLocalSecrets, org.mediatok.vless) that writes
        // UserDefaults while the main thread is blocked in `accountManager._internalAccountRecordsSync()`.
        MTChatsHandlers.antiCasinoDefaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: nil
        ) { _ in
            DispatchQueue.main.async {
                guard UserDefaults.standard.object(forKey: MTChatsHandlers.antiCasinoUserDefaultsKey) != nil else {
                    return
                }
                let udValue = UserDefaults.standard.bool(forKey: MTChatsHandlers.antiCasinoUserDefaultsKey)
                if MTChatsHandlers.antiCasino.value != udValue {
                    MTChatsHandlers.antiCasino.set(udValue)
                }
            }
        }

        // 1) Unlimited recent search history (ceiling raised from 200 -> 100,000).
        MTLimitHooks.recentSearchLimit.register({ limit in
            if MTMessagesSettings.unlimitedSearchHistory.value {
                return max(limit, MTChatsHandlers.recentSearchCeiling)
            }
            return nil
        })

        // 2) Hard message hiding for Keyword Filter (.hide mode, default) & Anti-Casino Shield.
        MTChatScreenHooks.hidesMessage.register({ message, context, _ in
            guard message.effectivelyIncoming(context.account.peerId) else {
                return false
            }
            if MTMessagesSettings.keywordFilter.value
                && MTChatsHandlers.currentKeywordFilterMode == .hide
                && MTKeywordMatcher.shared.matches(message.text) {
                return true
            }
            if MTChatsHandlers.isAntiCasinoEnabled {
                let text = MTChatsHandlers.searchableText(for: message)
                if MTChatsHandlers.isCasinoSpam(text: text) {
                    return true
                }
            }
            return false
        }, order: 60)

        // 3) Keyword filter visual modes (.collapse -> 1-line stub, .dim -> translucent blur).
        // Runs at order 350 (after MTMessageDecorations at order 300).
        MTMessageDecorationHooks.decorations.register({ decoration, context in
            let message = context.message
            guard message.effectivelyIncoming(context.context.account.peerId),
                  MTMessagesSettings.keywordFilter.value,
                  MTKeywordMatcher.shared.matches(message.text) else {
                return
            }
            switch MTChatsHandlers.currentKeywordFilterMode {
            case .hide:
                break
            case .collapse:
                decoration.textOverride = MTMessageTextOverride(text: "🚫 Скрыто фильтром", entities: [])
                decoration.alpha = 0.65
            case .dim:
                decoration.alpha = min(decoration.alpha, MTMessageDecorations.filteredAlpha)
                if !message.text.isEmpty && !decoration.revealsSpoilers {
                    let utf16Len = message.text.utf16.count
                    if utf16Len > 0 {
                        decoration.textOverride = MTMessageTextOverride(
                            text: message.text,
                            entities: [MessageTextEntity(range: 0 ..< utf16Len, type: .Spoiler)]
                        )
                    }
                }
            }
        }, order: 350)

        // 4) Settings rows in «Сообщения › Чаты» right next to «Фильтр по словам».
        MTMenuRegistry.register(MTMenuRow(
            id: "chats.keywordFilterMode",
            section: .messagesChats,
            order: 455,
            title: { "Режим фильтра по словам" },
            subtitle: { "Полное скрытие (по умолчанию), 1 строка или полупрозрачный блюр" },
            kind: .choice(.global(MTChatsHandlers.keywordFilterMode), options: [
                MTMenuChoiceOption(value: MTKeywordFilterDisplayMode.hide.rawValue, title: { "Полное скрытие" }),
                MTMenuChoiceOption(value: MTKeywordFilterDisplayMode.collapse.rawValue, title: { "Свернуть в 1 строку («Скрыто фильтром»)" }),
                MTMenuChoiceOption(value: MTKeywordFilterDisplayMode.dim.rawValue, title: { "Полупрозрачный блюр" })
            ]),
            isVisible: { _ in MTMessagesSettings.keywordFilter.value },
            searchKeywords: { ["фильтр", "слова", "скрыть", "блюр", "свернуть"] }
        ))
    }
}
