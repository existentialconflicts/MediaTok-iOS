import Foundation
import UIKit
import AVFoundation
import ShazamKit
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import Display
import ContextUI
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings
import MTFeaturesShared

// ============================================================================
// MediaTok Wave 18 — ShazamKit, Scam/Phishing Detector, Ad Filter, Fake Passcode,
//                    Fake Message Card Builder & Custom Sounds:
//   #124 / .shazam    — Native Apple ShazamKit music recognizer via microphone
//   #157 / .scamcheck — Anti-Scam, IDN Homograph & Social Engineering detector (+ message menu)
//   #161 / .adfilter  — Channel Ad Post filter (#реклама, erid, casino) + clean reader
//   #210 / .fakepass  — Fake Passcode / Panic Mode (hides custom profiles/NFTs/rules cleanly)
//   #212 / .guards    — Accidental Call / Reaction / Channel Send confirmation guards
//   #227/#228 / .fakemsg — Local Fake Message / Screenshot Card Generator (PNG export)
//   #306 / .sounds    — Custom UI Sound Packs (iOS Classic, ICQ, Discord Pop, Cyberpunk)
// ============================================================================

public struct MTWave18GuardsConfig: Codable, Equatable {
    public var confirmCalls: Bool
    public var confirmDoubleTapReaction: Bool
    public var confirmChannelPost: Bool
    public var adFilterEnabled: Bool
    public var customAdKeywords: String
    public var selectedSoundPack: String // "classic", "icq", "discord", "cyberpunk", "silent"
    public var fakePasscodePin: String
    public var isPanicMaskActive: Bool

    private enum CodingKeys: String, CodingKey {
        case confirmCalls, confirmDoubleTapReaction, confirmChannelPost
        case adFilterEnabled, customAdKeywords, selectedSoundPack
        case fakePasscodePin, isPanicMaskActive
    }

    public static let `default` = MTWave18GuardsConfig(
        confirmCalls: false,
        confirmDoubleTapReaction: false,
        confirmChannelPost: false,
        adFilterEnabled: true,
        customAdKeywords: "#реклама, erid:, 2vtz, казино, промокод, реклама., рekлама",
        selectedSoundPack: "classic",
        fakePasscodePin: "",
        isPanicMaskActive: false
    )
}

public enum MTMediaTokWave18Tools {
    private static let configKey = "mediatok.wave18.guards_config.v1"
    public static let confirmDoubleTapReactionDefaultsKey = "mediatok.wave18.confirmDoubleTapReaction"
    private static let configLock = NSLock()
    private static var cachedConfig: MTWave18GuardsConfig?

    public static var isPanicMaskActive: Bool {
        return loadConfig().isPanicMaskActive
    }

    public static func register() {
        let confirmTap = loadConfig().confirmDoubleTapReaction
        if UserDefaults.standard.object(forKey: confirmDoubleTapReactionDefaultsKey) as? Bool != confirmTap {
            UserDefaults.standard.set(confirmTap, forKey: confirmDoubleTapReactionDefaultsKey)
        }

        MTChatScreenHooks.willSendText.register({ request, _ in
            return MTMediaTokWave18Tools.interceptCommands(request)
        }, order: 40)

        // #212 Channel post confirmation gate (runs after all slash commands)
        MTChatScreenHooks.willSendText.register({ request, proceed in
            return MTMediaTokWave18Tools.confirmChannelPostIfNeeded(request, proceed: proceed)
        }, order: 200)

        MTMessageMenuHooks.items.register({ menuContext in
            return MTMediaTokWave18Tools.messageMenuItems(menuContext)
        }, order: 97)
    }

    public static func loadConfig() -> MTWave18GuardsConfig {
        configLock.lock()
        var cfg: MTWave18GuardsConfig
        if let cached = cachedConfig {
            configLock.unlock()
            cfg = cached
        } else {
            configLock.unlock()
            if let data = UserDefaults.standard.data(forKey: configKey),
               let decoded = try? JSONDecoder().decode(MTWave18GuardsConfig.self, from: data) {
                cfg = decoded
            } else {
                cfg = .default
            }
            configLock.lock()
            cachedConfig = cfg
            configLock.unlock()
        }
        cfg.confirmCalls = MTGhostSettings.confirmCalls.value
        cfg.adFilterEnabled = MTMediaTokWave6Tools.isAdBlockEnabled
        return cfg
    }

    public static func saveConfig(_ cfg: MTWave18GuardsConfig) {
        configLock.lock()
        cachedConfig = cfg
        configLock.unlock()
        if let data = try? JSONEncoder().encode(cfg) {
            UserDefaults.standard.set(data, forKey: configKey)
        }
        UserDefaults.standard.set(cfg.confirmDoubleTapReaction, forKey: confirmDoubleTapReactionDefaultsKey)
        MTGhostSettings.confirmCalls.set(cfg.confirmCalls)
        MTMediaTokWave6Tools.isAdBlockEnabled = cfg.adFilterEnabled
    }

    private static func topViewController() -> UIViewController? {
        return MTModalPresenter.topmostViewController()
    }

    // MARK: - Slash Commands

    private static func interceptCommands(_ request: MTComposedTextRequest) -> Bool {
        let raw = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.hasPrefix(".") else { return false }
        let lower = raw.lowercased()
        let peerId = request.chatLocation.peerId

        if lower == ".shazam" || lower == ".track" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentShazamRecognizer(context: request.context) }
            return true
        }
        if lower == ".scamcheck" || lower.hasPrefix(".scamcheck ") {
            let text = lower.hasPrefix(".scamcheck ") ? String(raw.dropFirst(11)).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentScamReport(context: request.context, text: text.isEmpty ? (UIPasteboard.general.string ?? "") : text) }
            return true
        }
        if lower == ".adfilter" || lower == ".cleanfeed" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentAdCleanFeed(context: request.context, peerId: peerId) }
            return true
        }
        if lower == ".fakepass" || lower == ".panic" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentFakePasscodeManager(context: request.context) }
            return true
        }
        if lower == ".guards" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentGuardsAndSounds(context: request.context) }
            return true
        }
        if lower == ".sounds" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentGuardsAndSounds(context: request.context) }
            return true
        }
        if lower == ".fakemsg" || lower == ".fakechat" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentFakeMessageBuilder(context: request.context) }
            return true
        }

        return false
    }

    private static func confirmChannelPostIfNeeded(_ request: MTComposedTextRequest, proceed: @escaping () -> Void) -> Bool {
        guard loadConfig().confirmChannelPost else { return false }
        guard let peerId = request.chatLocation.peerId, peerId.namespace == Namespaces.Peer.CloudChannel else {
            return false
        }
        let raw = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, !raw.hasPrefix(".") else { return false }

        let context = request.context
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).startStandalone(next: { peer in
            guard case let .channel(channel) = peer, case .broadcast = channel.info else {
                proceed()
                return
            }
            mtPresentNativeAlert(
                context: context,
                title: "Опубликовать пост в канале?",
                text: "Канал: \(channel.title)\nСообщение увидят все подписчики.",
                confirmTitle: "Опубликовать",
                destructive: false,
                confirmAction: {
                    proceed()
                }
            )
        })
        return true
    }

    // MARK: - Message Context Menu (#157 Scam / Phishing Link Inspector — ONLY when message has a link)

    public struct ExtractedMessageLink: Equatable, Sendable {
        public let url: String
        public let displayText: String?
        public let source: String
    }

    public static func extractLinks(from message: Message) -> [ExtractedMessageLink] {
        var result: [ExtractedMessageLink] = []
        var seen = Set<String>()

        func appendLink(_ raw: String, displayText: String? = nil, source: String) {
            let trimmed = raw.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "()[]<>\"'.,!?;")))
            guard !trimmed.isEmpty, trimmed.count <= 2048 else { return }
            let lowerTrimmed = trimmed.lowercased()
            let normalized: String
            if lowerTrimmed.hasPrefix("http://")
                || lowerTrimmed.hasPrefix("https://")
                || lowerTrimmed.hasPrefix("tg://")
                || lowerTrimmed.hasPrefix("ton://")
                || lowerTrimmed.hasPrefix("javascript:")
                || lowerTrimmed.hasPrefix("data:")
                || lowerTrimmed.hasPrefix("file:")
                || lowerTrimmed.hasPrefix("vbscript:")
                || lowerTrimmed.hasPrefix("about:") {
                normalized = trimmed
            } else {
                normalized = "https://\(trimmed)"
            }
            let dedupKey = "\(normalized.lowercased())|\((displayText ?? "").lowercased())"
            guard !seen.contains(dedupKey) else { return }
            seen.insert(dedupKey)
            result.append(ExtractedMessageLink(url: normalized, displayText: displayText, source: source))
        }

        let nsText = message.text as NSString
        for attr in message.attributes {
            if let entitiesAttr = attr as? TextEntitiesMessageAttribute {
                for entity in entitiesAttr.entities {
                    let lower = max(0, min(entity.range.lowerBound, nsText.length))
                    let upper = max(lower, min(entity.range.upperBound, nsText.length))
                    let snippet = upper > lower ? nsText.substring(with: NSRange(location: lower, length: upper - lower)) : ""
                    switch entity.type {
                    case .Url:
                        if !snippet.isEmpty {
                            appendLink(snippet, displayText: nil, source: "Текст")
                        }
                    case let .TextUrl(url):
                        appendLink(url, displayText: snippet.isEmpty ? nil : snippet, source: "Скрытая ссылка")
                    default:
                        break
                    }
                }
            } else if let markup = attr as? ReplyMarkupMessageAttribute {
                for row in markup.rows {
                    for button in row.buttons {
                        if case let .url(url) = button.action {
                            appendLink(url, displayText: button.title.isEmpty ? nil : button.title, source: "Кнопка")
                        }
                    }
                }
            }
        }

        for media in message.media {
            if let webpage = media as? TelegramMediaWebpage, case let .Loaded(content) = webpage.content {
                if !content.url.isEmpty {
                    appendLink(content.url, displayText: nil, source: "Превью")
                }
            }
        }

        // Plain-text URL fallback (handles links even if entities were stripped)
        if !message.text.isEmpty {
            for found in extractPlainUrls(from: message.text) {
                let alreadyHasSameUrl = result.contains { $0.url.caseInsensitiveCompare(found) == .orderedSame }
                if !alreadyHasSameUrl {
                    appendLink(found, displayText: nil, source: "Текст")
                }
            }
        }

        return result
    }

    private static let plainUrlRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(?:https?://[^\s<>\"'()]+|(?:^|(?<=[\s(\"'«]))(?:(?:[a-zA-Z0-9\u0400-\u04FF-]+\.)+(?:com|org|net|ru|su|me|io|tg|ton|xyz|top|click|site|online|shop|app|dev|cc|gg|tv|co|info|biz|pro|vip|icu|cfd|sbs|tk|ml|ga|cf|gq|buzz|pw|uk|de|fr|ua|kz|by|uz|ai|ly|gd|to)(?:/[^\s<>\"'()]*)?))"#,
        options: [.caseInsensitive]
    )

    private static func extractPlainUrls(from text: String) -> [String] {
        guard let regex = plainUrlRegex else { return [] }
        let ns = text as NSString
        let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        var out: [String] = []
        for m in matches.prefix(12) {
            let raw = ns.substring(with: m.range).trimmingCharacters(in: CharacterSet(charactersIn: "()[]<>\"'.,!?;:"))
            guard raw.contains("."), !raw.contains("@") || raw.lowercased().hasPrefix("http") else { continue }
            let normalized = (raw.lowercased().hasPrefix("http://") || raw.lowercased().hasPrefix("https://")) ? raw : "https://\(raw)"
            if !out.contains(where: { $0.caseInsensitiveCompare(normalized) == .orderedSame }) {
                out.append(normalized)
            }
        }
        return out
    }

    private static func messageMenuItems(_ menuContext: MTMessageMenuContext) -> [MTMessageMenuEntry] {
        guard let message = menuContext.messages.first else { return [] }
        let links = MTMediaTokWave18Tools.extractLinks(from: message)
        guard !links.isEmpty else { return [] }
        let context = menuContext.context
        let msgText = message.text

        return [
            MTMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(
                text: "Проверить на фишинг",
                icon: { theme in
                    return UIImage(systemName: "exclamationmark.shield")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    MTMediaTokWave18Tools.presentPhishingInspector(context: context, links: links, messageText: msgText)
                }
            )))
        ]
    }

    // MARK: - #157 Deep Scam / Phishing / Homograph / Threat-Intel Link Inspector

    private static let knownShorteners: Set<String> = [
        "bit.ly", "tinyurl.com", "t.co", "goo.gl", "clck.ru", "goo.su", "cutt.ly", "is.gd",
        "rb.gy", "rebrand.ly", "vk.cc", "ow.ly", "buff.ly", "shorturl.at", "u.to", "tiny.cc",
        "surl.li", "soo.gd", "lnkd.in", "shrtco.de", "qps.ru", "cli.co"
    ]

    private static let riskyTlds: Set<String> = [
        ".xyz", ".top", ".click", ".buzz", ".tk", ".ml", ".ga", ".cf", ".gq",
        ".cfd", ".sbs", ".icu", ".vip", ".cyou", ".monster", ".pw", ".rest",
        ".cam", ".fit", ".loan", ".work", ".zip", ".mov", ".link", ".ph",
        ".shop", ".store", ".live", ".club", ".ws"
    ]

    private static let brandTargets: [(keyword: String, officialDomains: [String], displayName: String)] = [
        ("telegram", ["telegram.org", "telegram.me", "t.me", "cdn-telegram.org"], "Telegram"),
        ("telegra", ["telegram.org", "telegram.me", "telegra.ph"], "Telegram"),
        ("fragment", ["fragment.com"], "Fragment"),
        ("tonkeeper", ["tonkeeper.com"], "Tonkeeper"),
        ("getgems", ["getgems.io"], "Getgems"),
        ("cryptobot", ["t.me", "cryptobot.me"], "CryptoBot"),
        ("binance", ["binance.com", "binance.us"], "Binance"),
        ("bybit", ["bybit.com"], "Bybit"),
        ("okx", ["okx.com"], "OKX"),
        ("metamask", ["metamask.io"], "MetaMask"),
        ("phantom", ["phantom.app", "phantom.com"], "Phantom"),
        ("sberbank", ["sberbank.ru", "sberbank.com", "sber.ru"], "Сбербанк"),
        ("tinkoff", ["tinkoff.ru", "tbank.ru"], "Т-Банк"),
        ("tbank", ["tbank.ru"], "Т-Банк"),
        ("gosuslugi", ["gosuslugi.ru"], "Госуслуги"),
        ("steam", ["steampowered.com", "steamcommunity.com", "steamstatic.com"], "Steam"),
        ("discord", ["discord.com", "discord.gg", "discordapp.com"], "Discord"),
        ("appleid", ["apple.com", "icloud.com"], "Apple ID"),
        ("icloud", ["icloud.com", "apple.com"], "iCloud")
    ]

    private static let phishingPathKeywords: [(String, String, Int)] = [
        ("seed", "Ключевое слово seed в ссылке (риск кражи кошелька)", 55),
        ("mnemonic", "Ключевое слово mnemonic в ссылке (риск кражи кошелька)", 55),
        ("drainer", "Упоминание drainer в адресе", 75),
        ("airdrop", "Приманка airdrop в ссылке", 35),
        ("claim", "Приманка claim/получения приза в ссылке", 30),
        ("free-premium", "Приманка бесплатного Telegram Premium", 60),
        ("tg-premium", "Поддельный подарок Telegram Premium", 60),
        ("nitro", "Приманка бесплатного Nitro", 45),
        ("wallet-connect", "Подозрительное подключение кошелька", 45),
        ("connect-wallet", "Подозрительное подключение кошелька", 45),
        ("verify-account", "Запрос верификации аккаунта", 50),
        ("auth-code", "Запрос кода авторизации", 55),
        ("steam-gift", "Фейк-подарок Steam", 55),
        ("vote", "Схема «проголосуй по ссылке»", 30)
    ]

    public static func stripTrackingParameters(from urlString: String) -> (cleaned: String, strippedCount: Int) {
        let trackers: Set<String> = [
            "fbclid", "yclid", "gclid", "dclid", "msclkid", "ttclid", "twclid",
            "mc_cid", "mc_eid", "igshid", "igsh", "si", "_openstat", "yclid",
            "ref_src", "ref", "share_id", "tt_from", "from_sp", "spm", "Feature", "feature"
        ]
        guard var comps = URLComponents(string: urlString),
              let items = comps.queryItems, !items.isEmpty else {
            return (urlString, 0)
        }
        var kept: [URLQueryItem] = []
        var removed = 0
        for item in items {
            let low = item.name.lowercased()
            if low.hasPrefix("utm_") || trackers.contains(low) {
                removed += 1
            } else {
                kept.append(item)
            }
        }
        guard removed > 0 else { return (urlString, 0) }
        comps.queryItems = kept.isEmpty ? nil : kept
        return (comps.string ?? urlString, removed)
    }

    public static func inspectTextAnomalies(_ text: String) -> [(score: Int, reason: String)] {
        var findings: [(Int, String)] = []
        var bidiCount = 0
        var zeroWidthCount = 0
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x202A...0x202E).contains(v) || (0x2066...0x2069).contains(v) {
                bidiCount += 1
            } else if v == 0x200B || v == 0x200C || v == 0x200D || v == 0x2060 || v == 0xFEFF {
                zeroWidthCount += 1
            }
        }
        if bidiCount > 0 {
            findings.append((85, "Скрытое Bidi/RLO-переворачивание текста (\(bidiCount) симв.) — частая маскировка имени .exe/.apk под фото/PDF"))
        }
        if zeroWidthCount >= 3 {
            findings.append((25, "В тексте скрыты невидимые zero-width символы (\(zeroWidthCount) шт.) — возможная водяная метка утечки"))
        }
        let lower = text.lowercased()
        let dangerExts = [".exe", ".apk", ".scr", ".bat", ".cmd", ".vbs", ".lnk", ".msi", ".ps1", ".hta"]
        let decoyExts = [".pdf", ".jpg", ".jpeg", ".png", ".docx", ".xlsx", ".mp4", ".mov", ".txt", ".zip", ".rar"]
        outer: for decoy in decoyExts {
            for danger in dangerExts {
                if lower.contains(decoy + danger) {
                    findings.append((90, "Опасное двойное расширение файла (\(decoy)\(danger)) — маскировка исполняемого файла"))
                    break outer
                }
            }
        }
        return findings
    }

    public static func extractTonAddress(from text: String) -> String? {
        let tokens = text.components(separatedBy: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;()[]<>\"'")))
        for raw in tokens {
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if (t.hasPrefix("EQ") || t.hasPrefix("UQ")) && t.count == 48 {
                let validChars = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_+/")
                if t.unicodeScalars.allSatisfy({ validChars.contains($0) }) {
                    return t
                }
            }
        }
        return nil
    }

    private static func extractHost(from rawUrl: String) -> String {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if let comps = URLComponents(string: trimmed), let h = comps.host, !h.isEmpty {
            return h.lowercased()
        }
        var s = trimmed.lowercased()
        if let schemeIdx = s.range(of: "://") {
            s = String(s[schemeIdx.upperBound...])
        }
        if let slashIdx = s.firstIndex(of: "/") { s = String(s[..<slashIdx]) }
        if let qIdx = s.firstIndex(of: "?") { s = String(s[..<qIdx]) }
        if let hashIdx = s.firstIndex(of: "#") { s = String(s[..<hashIdx]) }
        if let atIdx = s.lastIndex(of: "@") {
            s = String(s[s.index(after: atIdx)...])
        }
        if s.hasPrefix("["), let closeIdx = s.firstIndex(of: "]") {
            return String(s[s.index(after: s.startIndex)..<closeIdx])
        }
        if let colonIdx = s.firstIndex(of: ":") { s = String(s[..<colonIdx]) }
        return s
    }

    private static func registrableDomain(from host: String) -> String {
        let clean = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let parts = clean.split(separator: ".").map(String.init)
        guard parts.count >= 2 else { return clean }
        let twoLevelSuffixes: Set<String> = ["co.uk", "org.uk", "com.au", "com.br", "com.tr", "co.jp", "com.ua", "ru.com", "net.ru", "org.ru", "com.ru"]
        let lastTwo = parts.suffix(2).joined(separator: ".")
        if twoLevelSuffixes.contains(lastTwo), parts.count >= 3 {
            return parts.suffix(3).joined(separator: ".")
        }
        return lastTwo
    }

    private static func isIpAddressHost(_ host: String) -> Bool {
        if host.contains(":") { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let n = Int(part) else { return false }
            return (0...255).contains(n)
        }
    }

    private static func isOfficialDomain(_ host: String, officialList: [String]) -> Bool {
        for off in officialList {
            if host == off || host.hasSuffix(".\(off)") {
                return true
            }
        }
        return false
    }

    private static func inspectSingleLinkLocal(_ link: ExtractedMessageLink, finalUrl: String? = nil) -> (score: Int, reasons: [String], isIpLogger: Bool, isShortener: Bool) {
        let targetUrl = finalUrl ?? link.url
        let host = extractHost(from: targetUrl)
        let lowerUrl = targetUrl.lowercased()
        var score = 0
        var reasons: [String] = []
        var isIpLogger = false
        var isShortener = false

        func add(_ pts: Int, _ msg: String) {
            if !reasons.contains(msg) {
                score += pts
                reasons.append(msg)
            }
        }

        // 1. Dangerous scheme
        if lowerUrl.hasPrefix("javascript:") || lowerUrl.hasPrefix("data:") || lowerUrl.hasPrefix("file:") || lowerUrl.hasPrefix("vbscript:") || lowerUrl.hasPrefix("about:") {
            add(95, "Опасная схема ссылки (\(lowerUrl.prefix(14)))")
        }

        // 2. Hidden anchor spoofing (TextUrl shows a different domain than actual URL, even with spaces!)
        if let display = link.displayText?.trimmingCharacters(in: .whitespacesAndNewlines), !display.isEmpty {
            let realReg = registrableDomain(from: host)
            var candidateHosts: [String] = []
            let dispLower = display.lowercased()
            if dispLower.contains(".") && !dispLower.contains(" ") {
                candidateHosts.append(extractHost(from: dispLower.hasPrefix("http") ? dispLower : "https://\(dispLower)"))
            } else {
                for embedded in extractPlainUrls(from: display) {
                    candidateHosts.append(extractHost(from: embedded))
                }
            }
            for dispHost in candidateHosts {
                let dispReg = registrableDomain(from: dispHost)
                if !dispReg.isEmpty && !realReg.isEmpty && dispReg != realReg {
                    add(85, "Скрытая подмена ссылки: показано «\(dispHost)», а ведёт на «\(host)»")
                    break
                }
            }
        }

        // 3. IP-logger blacklist
        if let loggerHost = MTMediaTokCoreLogic.detectIpLoggerHost(text: targetUrl, extraUrls: [targetUrl]) {
            isIpLogger = true
            add(90, "Известный IP-логгер (\(loggerHost)) — может раскрыть ваш IP-адрес")
        }

        // 4. IDN Homograph (Cyrillic + Latin mix) & Punycode
        let hasLat = host.unicodeScalars.contains { ($0.value >= 65 && $0.value <= 90) || ($0.value >= 97 && $0.value <= 122) }
        let hasCyr = host.unicodeScalars.contains { (0x0400 ... 0x04FF).contains($0.value) }
        if hasLat && hasCyr {
            add(85, "Подмена символов (кириллица + латиница / гомоглиф) в домене \(host)")
        } else if host.contains("xn--") {
            add(55, "Punycode-домен (\(host)) — возможна маскировка под известный сайт")
        }

        // 5. Credentials / @ trick in authority (including non-ASCII/IDN URLs where URLComponents may fail)
        var hasAtAuthority = false
        if let comps = URLComponents(string: targetUrl), comps.user != nil || comps.password != nil {
            hasAtAuthority = true
        } else if let schemeRange = lowerUrl.range(of: "://") {
            let afterScheme = lowerUrl[schemeRange.upperBound...]
            let authority = afterScheme.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
            if authority.contains("@") {
                hasAtAuthority = true
            }
        }
        if hasAtAuthority {
            add(70, "В адресе использован «@» для маскировки настоящего домена")
        }

        // 6. Raw IP host
        if !host.isEmpty && isIpAddressHost(host) {
            add(55, "Ссылка ведёт напрямую на IP-адрес (\(host)) вместо домена")
        }

        // 7. Brand impersonation / typosquatting
        if !host.isEmpty {
            let normalizedHost = host
                .replacingOccurrences(of: "0", with: "o")
                .replacingOccurrences(of: "1", with: "l")
                .replacingOccurrences(of: "3", with: "e")
            for target in brandTargets {
                if (host.contains(target.keyword) || normalizedHost.contains(target.keyword)) && !isOfficialDomain(host, officialList: target.officialDomains) {
                    add(70, "Похож на поддельный сайт \(target.displayName) (домен \(host))")
                    break
                }
            }
            let coreVerdict = MTMediaTokCoreLogic.inspectUrlForPhishing(targetUrl)
            if coreVerdict.isSuspicious, let r = coreVerdict.reason {
                add(55, r)
            }
        }

        // 8. Risky / high-abuse TLDs
        var hasRiskyTld = false
        for tld in riskyTlds where host.hasSuffix(tld) {
            hasRiskyTld = true
            add(35, "Доменная зона повышенного риска (\(tld))")
            break
        }

        // 9. Phishing / drainer path or query keywords
        var hasLurePath = false
        for (kw, desc, pts) in phishingPathKeywords where lowerUrl.contains(kw) {
            hasLurePath = true
            add(pts, desc)
        }
        if hasRiskyTld && hasLurePath {
            add(25, "Комбинация рискованного домена и фишингового пути")
        }

        // 10. Shortener
        if knownShorteners.contains(host) || knownShorteners.contains(registrableDomain(from: host)) {
            isShortener = true
            if finalUrl == nil {
                add(20, "Сокращатель ссылок (\(host)) — скрывает конечный адрес")
            }
        }

        // 11. Unencrypted HTTP
        if lowerUrl.hasPrefix("http://") {
            add(15, "Незащищённое соединение HTTP (без шифрования HTTPS)")
        }

        return (min(100, score), reasons, isIpLogger, isShortener)
    }

    public static func analyzeScamRisk(_ text: String) -> (score: Int, verdict: String, reasons: [String]) {
        let lower = text.lowercased().replacingOccurrences(of: "ё", with: "е")
        var score = 0
        var reasons: [String] = []

        let scamPhrases: [(String, String, Int)] = [
            ("сид-фраз", "Запрос сид-фразы (seed phrase) — 100% кража кошелька", 80),
            ("seed phrase", "Запрос seed phrase — кража кошелька", 80),
            ("12 слов", "Запрос 12 слов восстановления кошелька", 70),
            ("24 слова", "Запрос 24 слов восстановления кошелька", 70),
            ("проголосуй за", "Классическая схема угона аккаунта («проголосуй за знакомую»)", 65),
            ("бесплатный premium", "Приманка «Бесплатный Telegram Premium»", 55),
            ("подарил вам telegram premium", "Фишинговый фейк-подарок Premium", 65),
            ("срочно переведи", "Давление срочностью (социальная инженерия)", 40),
            ("подключи кошелек", "Возможный TonConnect/WalletConnect дрейнер", 45),
            ("airdrop claim", "Подозрительный клейм аирдропа", 45),
            ("удвоим ton", "Скам-обещание удвоения крипты", 75),
            ("код из sms", "Попытка выманить код входа", 70),
            ("код подтверждения", "Возможная попытка выманить код входа", 45)
        ]

        for (needle, reason, pts) in scamPhrases where lower.contains(needle) {
            score += pts
            reasons.append(reason)
        }
        for anomaly in inspectTextAnomalies(text) where !reasons.contains(anomaly.reason) {
            score += anomaly.score
            reasons.append(anomaly.reason)
        }

        for url in extractPlainUrls(from: text) {
            let linkRes = inspectSingleLinkLocal(ExtractedMessageLink(url: url, displayText: nil, source: "Текст"))
            score = max(score, min(100, score + linkRes.score))
            for r in linkRes.reasons where !reasons.contains(r) {
                reasons.append(r)
            }
        }

        let clamped = min(100, score)
        let verdict: String
        if clamped >= 55 {
            verdict = "ОПАСНО: Фишинг / Скам (\(clamped)/100)"
        } else if clamped >= 25 {
            verdict = "Подозрительно (\(clamped)/100)"
        } else {
            verdict = "Угроз не обнаружено (\(clamped)/100)"
        }
        return (clamped, verdict, reasons)
    }

    public static func presentScamReport(context: AccountContext, text: String) {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else {
            mtPresentNativeToast(context: context, text: "Передайте текст или ссылку после .scamcheck")
            return
        }
        let plainLinks = extractPlainUrls(from: input).map {
            ExtractedMessageLink(url: $0, displayText: nil, source: "Текст")
        }
        if !plainLinks.isEmpty {
            presentPhishingInspector(context: context, links: plainLinks, messageText: input)
            return
        }
        let res = analyzeScamRisk(input)
        let detail = res.reasons.isEmpty
            ? "Признаков фишинга, IP-логгеров и социальной инженерии не найдено."
            : res.reasons.map { "• \($0)" }.joined(separator: "\n")
        mtPresentNativeAlert(context: context, title: res.verdict, text: detail)
    }

    private final class MTPhishingNoRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }

    private struct MTPhishingLiveState: Equatable, Sendable {
        var isChecking: Bool
        var originalUrl: String
        var finalUrl: String
        var redirectHops: Int
        var cloudflareStatus: String
        var cloudflareBlocked: Bool
        var domainAgeLabel: String
        var domainAgeRiskPoints: Int
        var domainAgeReason: String?
        var httpsStatus: String
        var tonAddress: String?
        var tonWalletStatus: String
        var score: Int
        var reasons: [String]
        var extraLinksCount: Int
    }

    private final class MTPhishingStateBox: @unchecked Sendable {
        let promise: ValuePromise<MTPhishingLiveState>
        private let atom: Atomic<MTPhishingLiveState>
        private let genAtom = Atomic<Int>(value: 0)

        init(initial: MTPhishingLiveState) {
            self.promise = ValuePromise<MTPhishingLiveState>(initial, ignoreRepeated: false)
            self.atom = Atomic<MTPhishingLiveState>(value: initial)
        }

        func nextGeneration() -> Int {
            return self.genAtom.modify { $0 + 1 }
        }

        func isCurrentGeneration(_ gen: Int) -> Bool {
            return self.genAtom.with { $0 } == gen
        }

        func update(_ mutate: @escaping @Sendable (inout MTPhishingLiveState) -> Void) {
            let next = self.atom.modify { cur in
                var copy = cur
                mutate(&copy)
                return copy
            }
            DispatchQueue.main.async {
                self.promise.set(next)
            }
        }
    }

    private final class MTPhishingSyncBox<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var valueStorage: T

        init(_ value: T) {
            self.valueStorage = value
        }

        func set(_ newValue: T) {
            self.lock.lock()
            self.valueStorage = newValue
            self.lock.unlock()
        }

        func get() -> T {
            self.lock.lock()
            let copy = self.valueStorage
            self.lock.unlock()
            return copy
        }
    }

    public static func presentPhishingInspector(context: AccountContext, links: [ExtractedMessageLink], messageText: String) {
        guard let primary = links.first else {
            mtPresentNativeToast(context: context, text: "Ссылки в сообщении не найдены")
            return
        }

        // Compute instant local baseline across all links + message text
        let textRes = analyzeScamRisk(messageText)
        let localPrimary = inspectSingleLinkLocal(primary)
        var computedScore = max(localPrimary.score, textRes.score)
        var computedReasons = localPrimary.reasons
        for r in textRes.reasons where !computedReasons.contains(r) {
            computedReasons.append(r)
        }
        for extra in links.dropFirst().prefix(4) {
            let er = inspectSingleLinkLocal(extra)
            computedScore = max(computedScore, er.score)
            for r in er.reasons where !computedReasons.contains(r) {
                computedReasons.append(r)
            }
        }
        let baseScore = min(100, computedScore)
        let baseReasons = computedReasons
        let primaryIsIpLogger = localPrimary.isIpLogger

        let initialHttps = primary.url.lowercased().hasPrefix("https://")
            ? "HTTPS (шифруется)"
            : (primary.url.lowercased().hasPrefix("http://") ? "HTTP (без шифрования)" : "Спец-схема")

        let detectedTon = extractTonAddress(from: messageText) ?? extractTonAddress(from: primary.url)
        let initialState = MTPhishingLiveState(
            isChecking: !primaryIsIpLogger,
            originalUrl: primary.url,
            finalUrl: primary.url,
            redirectHops: 0,
            cloudflareStatus: primaryIsIpLogger ? "Пропущено (IP-логгер)" : "Проверка…",
            cloudflareBlocked: false,
            domainAgeLabel: primaryIsIpLogger ? "Пропущено (IP-логгер)" : "Проверка…",
            domainAgeRiskPoints: 0,
            domainAgeReason: nil,
            httpsStatus: initialHttps,
            tonAddress: detectedTon,
            tonWalletStatus: detectedTon != nil ? "Проверка кошелька TON…" : "Не найден",
            score: baseScore,
            reasons: baseReasons,
            extraLinksCount: max(0, links.count - 1)
        )

        let stateBox = MTPhishingStateBox(initial: initialState)

        let startLiveChecks: @Sendable () -> Void = {
            let gen = stateBox.nextGeneration()
            if primaryIsIpLogger {
                return
            }
            stateBox.update {
                $0.isChecking = true
                $0.cloudflareStatus = "Проверка…"
                $0.domainAgeLabel = "Проверка…"
            }

            DispatchQueue.global(qos: .userInitiated).async {
                // Step 1: Safe redirect chain unwrap (max 5 hops, HEAD, no cookies, SSRF & IP-logger guard on every hop)
                var currentUrlStr = primary.url
                var hops = 0
                var blockedReason: String? = nil

                if let firstUrl = URL(string: currentUrlStr),
                   let sc = firstUrl.scheme?.lowercased(),
                   (sc == "http" || sc == "https") {
                    for _ in 0..<5 {
                        guard let u = URL(string: currentUrlStr),
                              let s = u.scheme?.lowercased(), (s == "http" || s == "https"),
                              let h = u.host, !h.isEmpty else {
                            break
                        }
                        if MTMediaTokCoreLogic.detectIpLoggerHost(text: currentUrlStr, extraUrls: [currentUrlStr]) != nil {
                            blockedReason = "Редирект ведёт на IP-логгер (\(h)) — переход остановлен"
                            break
                        }
                        if MTMediaTokWave12Tools.isBlockedOrPrivateHost(h, resolveDNS: true) {
                            blockedReason = "Редирект ведёт на локальный/приватный хост (\(h))"
                            break
                        }

                        let probeHop = { (targetU: URL, method: String) -> (nextUrl: String?, statusCode: Int) in
                            let sem = DispatchSemaphore(value: 0)
                            let nextLocBox = MTPhishingSyncBox<String?>(nil)
                            let statusBox = MTPhishingSyncBox<Int>(0)
                            let cfg = URLSessionConfiguration.ephemeral
                            cfg.httpShouldSetCookies = false
                            cfg.httpCookieAcceptPolicy = .never
                            let delegate = MTPhishingNoRedirectDelegate()
                            let session = URLSession(configuration: cfg, delegate: delegate, delegateQueue: nil)
                            var req = URLRequest(url: targetU, timeoutInterval: 4.0)
                            req.httpMethod = method
                            req.setValue("MediaTok-LinkGuard/1.0", forHTTPHeaderField: "User-Agent")
                            if method == "GET" {
                                req.setValue("bytes=0-0", forHTTPHeaderField: "Range")
                            }
                            session.dataTask(with: req) { _, response, _ in
                                defer {
                                    session.finishTasksAndInvalidate()
                                    sem.signal()
                                }
                                if let http = response as? HTTPURLResponse {
                                    statusBox.set(http.statusCode)
                                    if (300...399).contains(http.statusCode),
                                       let loc = http.value(forHTTPHeaderField: "Location"),
                                       let resolved = URL(string: loc, relativeTo: targetU)?.absoluteURL.absoluteString {
                                        nextLocBox.set(resolved)
                                    }
                                }
                            }.resume()
                            if sem.wait(timeout: .now() + 4.5) == .timedOut {
                                session.invalidateAndCancel()
                            }
                            return (nextLocBox.get(), statusBox.get())
                        }

                        var hopRes = probeHop(u, "HEAD")
                        if hopRes.nextUrl == nil && (hopRes.statusCode == 405 || hopRes.statusCode == 501) {
                            hopRes = probeHop(u, "GET")
                        }

                        if let nextUrl = hopRes.nextUrl, nextUrl != currentUrlStr {
                            currentUrlStr = nextUrl
                            hops += 1
                        } else {
                            break
                        }
                    }
                    // Guard final hop after loop exit too (e.g. 5th hop target)
                    if blockedReason == nil,
                       let finalU = URL(string: currentUrlStr),
                       let fs = finalU.scheme?.lowercased(), (fs == "http" || fs == "https"),
                       let fh = finalU.host, !fh.isEmpty {
                        if MTMediaTokCoreLogic.detectIpLoggerHost(text: currentUrlStr, extraUrls: [currentUrlStr]) != nil {
                            blockedReason = "Редирект ведёт на IP-логгер (\(fh)) — переход остановлен"
                        } else if MTMediaTokWave12Tools.isBlockedOrPrivateHost(fh, resolveDNS: true) {
                            blockedReason = "Редирект ведёт на локальный/приватный хост (\(fh))"
                        }
                    }
                }

                let finalTarget = currentUrlStr
                let finalHost = extractHost(from: finalTarget)
                let finalLocal = inspectSingleLinkLocal(primary, finalUrl: finalTarget)
                let finalLower = finalTarget.lowercased()
                let isFinalHttp = finalLower.hasPrefix("http://") || finalLower.hasPrefix("https://")
                let finalHttps = finalLower.hasPrefix("https://")
                    ? "HTTPS (шифруется)"
                    : (finalLower.hasPrefix("http://") ? "HTTP (без шифрования)" : "Спец-схема")

                var mergedScore = max(baseScore, finalLocal.score)
                var mergedReasons = baseReasons
                for r in finalLocal.reasons where !mergedReasons.contains(r) {
                    mergedReasons.append(r)
                }
                if let br = blockedReason {
                    mergedScore = max(mergedScore, 90)
                    if !mergedReasons.contains(br) { mergedReasons.insert(br, at: 0) }
                }

                // Step 2 & 3 in parallel: Cloudflare Security 1.1.1.2 DoH + RDAP Domain Age
                let group = DispatchGroup()
                let cfLabelBox = MTPhishingSyncBox<String>("Недоступно")
                let cfBlockedBox = MTPhishingSyncBox<Bool>(false)
                let rdapLabelBox = MTPhishingSyncBox<String>("Неизвестно")
                let rdapPointsBox = MTPhishingSyncBox<Int>(0)
                let rdapReasonBox = MTPhishingSyncBox<String?>(nil)
                let tonStatusBox = MTPhishingSyncBox<String>(detectedTon != nil ? "Не удалось загрузить" : "Не найден")
                let tonScamBox = MTPhishingSyncBox<Bool>(false)

                if let tonAddr = detectedTon,
                   let encTon = tonAddr.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                   let tonUrl = URL(string: "https://tonapi.io/v2/accounts/\(encTon)") {
                    group.enter()
                    var req = URLRequest(url: tonUrl, timeoutInterval: 5.0)
                    req.setValue("application/json", forHTTPHeaderField: "Accept")
                    req.setValue("MediaTok-LinkGuard/1.0", forHTTPHeaderField: "User-Agent")
                    URLSession.shared.dataTask(with: req) { data, _, _ in
                        defer { group.leave() }
                        guard let data,
                              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                            return
                        }
                        let nano: Double
                        if let n = json["balance"] as? NSNumber {
                            nano = n.doubleValue
                        } else if let s = json["balance"] as? String, let d = Double(s) {
                            nano = d
                        } else {
                            nano = 0.0
                        }
                        let tonBal = nano / 1_000_000_000.0
                        let status = (json["status"] as? String) ?? "unknown"
                        let isScam = (json["is_scam"] as? Bool) == true
                        let nameTag = (json["name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                        if isScam {
                            tonScamBox.set(true)
                        }
                        let tagPart = nameTag.map { " · \($0)" } ?? ""
                        let scamPrefix = isScam ? "СКАМ · " : ""
                        tonStatusBox.set(String(format: "%@%.2f TON (%@)%@", scamPrefix, tonBal, status, tagPart))
                    }.resume()
                }

                if blockedReason == nil && isFinalHttp && !finalHost.isEmpty && finalHost.contains(".") && !isIpAddressHost(finalHost) {
                    // 2a. Cloudflare Security (1.1.1.2) phishing/malware DNS blocklist
                    var dohAllowed = CharacterSet.urlQueryAllowed
                    dohAllowed.remove(charactersIn: "&=+#?")
                    if let encodedHost = finalHost.addingPercentEncoding(withAllowedCharacters: dohAllowed),
                       let cfUrl = URL(string: "https://security.cloudflare-dns.com/dns-query?name=\(encodedHost)&type=A") {
                        group.enter()
                        var req = URLRequest(url: cfUrl, timeoutInterval: 5.0)
                        req.setValue("application/dns-json", forHTTPHeaderField: "Accept")
                        URLSession.shared.dataTask(with: req) { data, _, _ in
                            defer { group.leave() }
                            guard let data,
                                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                                return
                            }
                            let answers = (json["Answer"] as? [[String: Any]]) ?? []
                            let comments = (json["Comment"] as? [String]) ?? []
                            let hasZeroIp = answers.contains { ($0["data"] as? String) == "0.0.0.0" }
                            let hasCensored = comments.contains {
                                let l = $0.lowercased()
                                return l.contains("censored") || l.contains("ede(16)") || l.contains("malware") || l.contains("phishing")
                            }
                            if hasZeroIp || hasCensored {
                                cfBlockedBox.set(true)
                                cfLabelBox.set("УГРОЗА (заблокирован)")
                            } else {
                                cfLabelBox.set("Чисто")
                            }
                        }.resume()
                    }

                    // 2b. RDAP Domain Registration Age
                    let regDomain = registrableDomain(from: finalHost)
                    if let encodedReg = regDomain.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                       let rdapUrl = URL(string: "https://rdap.org/domain/\(encodedReg)") {
                        group.enter()
                        var req = URLRequest(url: rdapUrl, timeoutInterval: 5.5)
                        req.setValue("application/rdap+json", forHTTPHeaderField: "Accept")
                        req.setValue("MediaTok-LinkGuard/1.0", forHTTPHeaderField: "User-Agent")
                        URLSession.shared.dataTask(with: req) { data, _, _ in
                            defer { group.leave() }
                            guard let data,
                                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                                  let events = json["events"] as? [[String: Any]] else {
                                return
                            }
                            guard let regEvent = events.first(where: { ($0["eventAction"] as? String) == "registration" }),
                                  let dateStr = regEvent["eventDate"] as? String else {
                                return
                            }
                            let iso = ISO8601DateFormatter()
                            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                            let isoBasic = ISO8601DateFormatter()
                            isoBasic.formatOptions = [.withInternetDateTime]
                            guard let regDate = iso.date(from: dateStr) ?? isoBasic.date(from: dateStr) else {
                                return
                            }
                            let days = max(0, Int(Date().timeIntervalSince(regDate) / 86400.0))
                            let shortDate = String(dateStr.prefix(10))
                            if days < 14 {
                                rdapLabelBox.set("Свежий (\(days) дн. · \(shortDate))")
                                rdapPointsBox.set(45)
                                rdapReasonBox.set("Очень свежий домен (создан \(days) дн. назад, \(shortDate)) — частый признак фишинга")
                            } else if days < 60 {
                                rdapLabelBox.set("Новый (\(days) дн. · \(shortDate))")
                                rdapPointsBox.set(25)
                                rdapReasonBox.set("Новый домен (создан \(days) дн. назад, \(shortDate))")
                            } else if days >= 365 {
                                let years = days / 365
                                rdapLabelBox.set("\(years) г. (\(shortDate))")
                            } else {
                                rdapLabelBox.set("\(days) дн. (\(shortDate))")
                            }
                        }.resume()
                    }
                } else {
                    cfLabelBox.set("Пропущено (IP)")
                    rdapLabelBox.set("Нет домена")
                }

                _ = group.wait(timeout: .now() + 6.5)
                guard stateBox.isCurrentGeneration(gen) else { return }

                let cfBlocked = cfBlockedBox.get()
                let cfLabel = cfLabelBox.get()
                let rdapLabel = rdapLabelBox.get()
                let rdapPts = rdapPointsBox.get()
                let rdapReason = rdapReasonBox.get()
                let tonStatus = tonStatusBox.get()
                let tonScam = tonScamBox.get()

                if cfBlocked {
                    mergedScore = max(mergedScore, 95)
                    let r = "Домен находится в базе фишинга/малвари Cloudflare Security (1.1.1.2)!"
                    if !mergedReasons.contains(r) { mergedReasons.insert(r, at: 0) }
                }
                if tonScam {
                    mergedScore = max(mergedScore, 95)
                    let r = "TON-кошелёк помечен как SCAM в реестре TonAPI!"
                    if !mergedReasons.contains(r) { mergedReasons.insert(r, at: 0) }
                }
                if rdapPts > 0 {
                    mergedScore = min(100, mergedScore + rdapPts)
                    if let rr = rdapReason, !mergedReasons.contains(rr) {
                        mergedReasons.append(rr)
                    }
                }

                let finalScore = min(100, mergedScore)
                let finalReasons = mergedReasons
                let finalHops = hops
                stateBox.update {
                    $0.isChecking = false
                    $0.finalUrl = finalTarget
                    $0.redirectHops = finalHops
                    $0.cloudflareStatus = cfLabel
                    $0.cloudflareBlocked = cfBlocked
                    $0.domainAgeLabel = rdapLabel
                    $0.domainAgeRiskPoints = rdapPts
                    $0.domainAgeReason = rdapReason
                    $0.httpsStatus = finalHttps
                    $0.tonWalletStatus = tonStatus
                    $0.score = finalScore
                    $0.reasons = finalReasons
                }
            }
        }

        let modelSignal: Signal<MTNativeScreenModel, NoError> = stateBox.promise.get()
        |> map { st in
            var model = MTNativeScreenModel(title: "Проверка на фишинг")

            let verdictTitle: String
            let verdictIcon: String
            if st.score >= 55 || st.cloudflareBlocked {
                verdictTitle = "ОПАСНО: Фишинг / Скам"
                verdictIcon = "xmark.shield.fill"
            } else if st.score >= 25 {
                verdictTitle = "Подозрительно"
                verdictIcon = "exclamationmark.shield.fill"
            } else if st.isChecking {
                verdictTitle = "Идёт проверка…"
                verdictIcon = "shield.lefthalf.filled"
            } else {
                verdictTitle = "Безопасно"
                verdictIcon = "checkmark.shield.fill"
            }

            let hostPreview = extractHost(from: st.finalUrl)
            var summarySection: [MTNativeRow] = [
                .init(id: "ph_hdr", kind: .header("Результат")),
                .init(id: "ph_verdict", kind: .disclosure(
                    title: verdictTitle,
                    label: "Риск \(st.score)/100",
                    icon: .system(verdictIcon),
                    enabled: true
                )),
                .init(id: "ph_host", kind: .disclosure(
                    title: "Домен",
                    label: hostPreview.isEmpty ? "—" : hostPreview,
                    icon: .system("globe"),
                    enabled: true
                ))
            ]
            if st.redirectHops > 0 {
                summarySection.append(.init(id: "ph_redir", kind: .disclosure(
                    title: "Редиректы",
                    label: "\(st.redirectHops) переход(а)",
                    icon: .system("arrow.triangle.branch"),
                    enabled: true
                )))
            }
            if st.extraLinksCount > 0 {
                summarySection.append(.init(id: "ph_more", kind: .info("В сообщении ещё ссылок: \(st.extraLinksCount) — все проверены локально.")))
            }
            let urlFooter = st.finalUrl != st.originalUrl
                ? "Исходная: \(st.originalUrl)\nКонечная: \(st.finalUrl)"
                : "Ссылка: \(st.originalUrl)"
            summarySection.append(.init(id: "ph_url_ftr", kind: .footer(urlFooter)))
            model.sections.append(summarySection)

            var liveRows: [MTNativeRow] = [
                .init(id: "live_hdr", kind: .header("Живая проверка безопасности")),
                .init(id: "live_cf", kind: .disclosure(
                    title: "Cloudflare Security (1.1.1.2)",
                    label: st.cloudflareStatus,
                    icon: .system(st.cloudflareBlocked ? "exclamationmark.octagon.fill" : "lock.shield"),
                    enabled: false
                )),
                .init(id: "live_age", kind: .disclosure(
                    title: "Возраст домена (RDAP)",
                    label: st.domainAgeLabel,
                    icon: .system("calendar"),
                    enabled: false
                )),
                .init(id: "live_https", kind: .disclosure(
                    title: "Шифрование",
                    label: st.httpsStatus,
                    icon: .system("lock"),
                    enabled: false
                ))
            ]
            if let tonAddr = st.tonAddress {
                liveRows.append(.init(id: "live_ton", kind: .disclosure(
                    title: "TON (\(tonAddr.prefix(6))…\(tonAddr.suffix(4)))",
                    label: st.tonWalletStatus,
                    icon: .system("diamond"),
                    enabled: true
                )))
            }
            model.sections.append(liveRows)

            var factorsSection: [MTNativeRow] = [
                .init(id: "fac_hdr", kind: .header("Факторы анализа"))
            ]
            if st.reasons.isEmpty {
                factorsSection.append(.init(id: "fac_clean", kind: .info(
                    st.isChecking
                        ? "Локальных угроз не найдено. Завершаем проверку DNS и возраста домена…"
                        : "Признаков фишинга, подмены символов, IP-логгеров и скама не обнаружено."
                )))
            } else {
                for (idx, reason) in st.reasons.prefix(10).enumerated() {
                    factorsSection.append(.init(id: "fac_\(idx)", kind: .info("• \(reason)")))
                }
            }
            model.sections.append(factorsSection)

            let cleanRes = stripTrackingParameters(from: st.finalUrl)
            var actionRows: [MTNativeRow] = [
                .init(id: "act_copy_url", kind: .action(title: "Скопировать конечную ссылку", destructive: false, enabled: true))
            ]
            if cleanRes.strippedCount > 0 {
                actionRows.append(.init(id: "act_copy_clean", kind: .action(
                    title: "Скопировать без трекеров (-\(cleanRes.strippedCount) UTM/ref)",
                    destructive: false,
                    enabled: true
                )))
            }
            if st.tonAddress != nil {
                actionRows.append(.init(id: "act_open_tonviewer", kind: .action(title: "Открыть кошелёк на Tonviewer", destructive: false, enabled: true)))
            }
            actionRows.append(.init(id: "act_copy_rep", kind: .action(title: "Скопировать отчёт проверки", destructive: false, enabled: true)))
            actionRows.append(.init(id: "act_recheck", kind: .action(title: st.isChecking ? "Проверка…" : "Перепроверить", destructive: false, enabled: !st.isChecking)))
            model.sections.append(actionRows)

            let buildFullReport = { () -> String in
                var lines: [String] = [
                    "MediaTok Anti-Phishing",
                    "Вердикт: \(verdictTitle) (риск \(st.score)/100)",
                    "Ссылка: \(st.originalUrl)"
                ]
                if st.finalUrl != st.originalUrl {
                    lines.append("Конечный адрес: \(st.finalUrl) (\(st.redirectHops) редирект.)")
                }
                lines.append("Cloudflare Security: \(st.cloudflareStatus)")
                lines.append("Возраст домена: \(st.domainAgeLabel)")
                lines.append("Шифрование: \(st.httpsStatus)")
                if let tonAddr = st.tonAddress {
                    lines.append("TON-кошелёк (\(tonAddr)): \(st.tonWalletStatus)")
                }
                if !st.reasons.isEmpty {
                    lines.append("Факторы:")
                    for r in st.reasons {
                        lines.append("• \(r)")
                    }
                }
                return lines.joined(separator: "\n")
            }

            model.tap["ph_verdict"] = {
                mtPresentNativeAlert(context: context, title: verdictTitle, text: buildFullReport())
            }
            model.tap["ph_host"] = {
                UIPasteboard.general.string = st.finalUrl
                mtPresentNativeToast(context: context, text: "Ссылка скопирована")
            }
            model.tap["ph_redir"] = {
                mtPresentNativeAlert(context: context, title: "Цепочка редиректов", text: "Исходная:\n\(st.originalUrl)\n\nКонечная:\n\(st.finalUrl)")
            }
            model.tap["live_ton"] = {
                if let tonAddr = st.tonAddress {
                    UIPasteboard.general.string = tonAddr
                    mtPresentNativeToast(context: context, text: "TON-адрес скопирован: \(tonAddr.prefix(8))…")
                }
            }
            model.tap["act_copy_url"] = {
                UIPasteboard.general.string = st.finalUrl
                mtPresentNativeToast(context: context, text: "Конечная ссылка скопирована")
            }
            model.tap["act_copy_clean"] = {
                UIPasteboard.general.string = cleanRes.cleaned
                mtPresentNativeToast(context: context, text: "Ссылка без трекеров скопирована")
            }
            model.tap["act_open_tonviewer"] = {
                if let tonAddr = st.tonAddress, let u = URL(string: "https://tonviewer.com/\(tonAddr)") {
                    UIApplication.shared.open(u)
                }
            }
            model.tap["act_copy_rep"] = {
                UIPasteboard.general.string = buildFullReport()
                mtPresentNativeToast(context: context, text: "Отчёт проверки скопирован")
            }
            model.tap["act_recheck"] = {
                startLiveChecks()
            }

            return model
        }

        let controller = mtMakeNativeListController(context: context, model: modelSignal)
        mtPushNativeController(controller, context: context)
        startLiveChecks()
    }

    // MARK: - #124 ShazamKit Recognizer

    public static func presentShazamRecognizer(context: AccountContext) {
        guard let top = topViewController() else { return }
        let vc = MTShazamRecognizerController(context: context)
        let nav = UINavigationController(rootViewController: vc)
        nav.modalPresentationStyle = .pageSheet
        top.present(nav, animated: true)
    }

    // MARK: - #161 Channel Ad Filter Reader

    public static func presentAdCleanFeed(context: AccountContext, peerId: PeerId?) {
        guard let peerId = peerId else {
            mtPresentNativeToast(context: context, text: "Откройте канал и введите .adfilter для просмотра чистой ленты без рекламы")
            return
        }
        let controller = mtMakeNativeAdCleanFeedController(context: context, peerId: peerId)
        mtPushNativeController(controller, context: context)
    }

    // MARK: - #210 Fake Passcode / Panic Mode

    public static func presentFakePasscodeManager(context: AccountContext) {
        let cfg = loadConfig()
        if cfg.isPanicMaskActive {
            mtPresentNativePrompt(
                context: context,
                title: "Паник-режим активен",
                subtitle: "Введите ПИН-код для выхода из маскировки (.nickfx, коллекция NFT, .vbm и .fakemsg снова станут видимы):",
                placeholder: "ПИН-код",
                characterLimit: 16,
                apply: { raw in
                    let enteredPin = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    let current = loadConfig()
                    let isPinValid = current.fakePasscodePin.isEmpty || enteredPin == current.fakePasscodePin
                    guard isPinValid else {
                        mtPresentNativeAlert(
                            context: context,
                            title: "Неверный ПИН-код",
                            text: "Введён неправильный паник-код. Паник-режим остаётся активным."
                        )
                        return
                    }
                    var updated = current
                    updated.isPanicMaskActive = false
                    saveConfig(updated)
                    mtPresentNativeToast(context: context, text: "Паник-режим выключен")
                }
            )
        } else {
            mtPresentNativePrompt(
                context: context,
                title: "Ложный пароль и Паник-режим",
                subtitle: "Задайте ПИН-код (например 4 цифры) для включения маскировки (.nickfx, NFT, .vbm и .fakemsg будут скрыты):",
                value: cfg.fakePasscodePin,
                placeholder: "ПИН-код (например 0000)",
                characterLimit: 16,
                apply: { raw in
                    var updated = loadConfig()
                    let pin = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    let effectivePin = pin.isEmpty ? updated.fakePasscodePin : pin
                    guard !effectivePin.isEmpty else {
                        mtPresentNativeAlert(
                            context: context,
                            title: "Требуется ПИН-код",
                            text: "Укажите ПИН-код перед активацией паник-режима, чтобы защитить выход."
                        )
                        return
                    }
                    updated.fakePasscodePin = effectivePin
                    updated.isPanicMaskActive = true
                    saveConfig(updated)
                    mtPresentNativeToast(context: context, text: "Паник-режим активирован")
                }
            )
        }
    }

    // MARK: - #212 Guards & #306 Custom Sounds

    public static func presentGuardsAndSounds(context: AccountContext) {
        let controller = mtMakeNativeGuardsAndSoundsController(context: context)
        mtPushNativeController(controller, context: context)
    }

    // MARK: - #227/#228 Local Fake Message Card Builder

    public static func presentFakeMessageBuilder(context: AccountContext) {
        if isPanicMaskActive {
            MTMediaTokWave5Tools.showToast(context: context, text: "Паник-режим активен: конструктор скрин-сообщений скрыт")
            return
        }
        guard let top = topViewController() else { return }
        let vc = MTFakeMessageBuilderController(context: context)
        let nav = UINavigationController(rootViewController: vc)
        nav.modalPresentationStyle = .pageSheet
        MTModalPresenter.presentOnTopmost(nav, preferredRoot: top.viewIfLoaded?.window?.rootViewController ?? top)
    }
}

// MARK: - #124 ShazamKit Controller

private final class MTShazamRecognizerController: UIViewController, SHSessionDelegate {
    private let context: AccountContext
    private let session = SHSession()
    private var audioEngine = AVAudioEngine()

    private let statusLabel = UILabel()
    private let resultLabel = UILabel()
    private let listenButton = UIButton(type: .system)
    private var isListening = false

    init(context: AccountContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    deinit {
        if self.isListening {
            self.audioEngine.inputNode.removeTap(onBus: 0)
            self.audioEngine.stop()
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "ShazamKit Распознавание"
        self.view.backgroundColor = .systemGroupedBackground
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Закрыть", style: .plain, target: self, action: #selector(closeTapped))
        self.session.delegate = self

        self.statusLabel.text = "Нажмите «Слушать», чтобы определить играющий трек"
        self.statusLabel.font = .systemFont(ofSize: 15, weight: .medium)
        self.statusLabel.textColor = .secondaryLabel
        self.statusLabel.textAlignment = .center
        self.statusLabel.numberOfLines = 0
        self.statusLabel.translatesAutoresizingMaskIntoConstraints = false

        self.resultLabel.text = ""
        self.resultLabel.font = .systemFont(ofSize: 20, weight: .bold)
        self.resultLabel.textAlignment = .center
        self.resultLabel.numberOfLines = 0
        self.resultLabel.translatesAutoresizingMaskIntoConstraints = false

        var cfg = UIButton.Configuration.filled()
        cfg.title = "Слушать трек (ShazamKit)"
        cfg.image = UIImage(systemName: "shazam.logo.fill")
        cfg.imagePadding = 8
        cfg.cornerStyle = .capsule
        self.listenButton.configuration = cfg
        self.listenButton.addTarget(self, action: #selector(toggleListening), for: .touchUpInside)
        self.listenButton.translatesAutoresizingMaskIntoConstraints = false

        self.view.addSubview(self.statusLabel)
        self.view.addSubview(self.resultLabel)
        self.view.addSubview(self.listenButton)

        NSLayoutConstraint.activate([
            self.statusLabel.centerYAnchor.constraint(equalTo: self.view.centerYAnchor, constant: -60),
            self.statusLabel.leadingAnchor.constraint(equalTo: self.view.leadingAnchor, constant: 24),
            self.statusLabel.trailingAnchor.constraint(equalTo: self.view.trailingAnchor, constant: -24),

            self.resultLabel.topAnchor.constraint(equalTo: self.statusLabel.bottomAnchor, constant: 16),
            self.resultLabel.leadingAnchor.constraint(equalTo: self.view.leadingAnchor, constant: 24),
            self.resultLabel.trailingAnchor.constraint(equalTo: self.view.trailingAnchor, constant: -24),

            self.listenButton.topAnchor.constraint(equalTo: self.resultLabel.bottomAnchor, constant: 28),
            self.listenButton.centerXAnchor.constraint(equalTo: self.view.centerXAnchor),
            self.listenButton.heightAnchor.constraint(equalToConstant: 52)
        ])
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        self.stopListening()
    }

    @objc private func toggleListening() {
        if self.isListening {
            self.stopListening()
        } else {
            self.startListening()
        }
    }

    private func startListening() {
        let audioSession = AVAudioSession.sharedInstance()
        audioSession.requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                guard let self else { return }
                guard granted else {
                    self.statusLabel.text = "Нет доступа к микрофону. Разрешите микрофон в Настройках iOS."
                    MTMediaTokWave5Tools.showToast(context: self.context, text: "Нет доступа к микрофону")
                    return
                }
                self.beginAudioEngineListening()
            }
        }
    }

    private func beginAudioEngineListening() {
        do {
            if self.isListening {
                self.audioEngine.inputNode.removeTap(onBus: 0)
                self.audioEngine.stop()
                self.isListening = false
            }
            let audioSession = AVAudioSession.sharedInstance()
            var btOptions: AVAudioSession.CategoryOptions = [.defaultToSpeaker, .mixWithOthers, .allowBluetoothA2DP]
            #if canImport(AlarmKit)
            btOptions.insert(.allowBluetoothHFP)
            #else
            btOptions.insert(.allowBluetooth)
            #endif
            try audioSession.setCategory(.playAndRecord, mode: .default, options: btOptions)
            try audioSession.setActive(true)
            self.audioEngine = AVAudioEngine()
            let inputNode = self.audioEngine.inputNode
            let tapFormat = inputNode.outputFormat(forBus: 0)
            guard tapFormat.sampleRate > 0 && tapFormat.channelCount > 0 else {
                self.statusLabel.text = "Микрофон недоступен (формат \(Int(tapFormat.sampleRate)) Hz, \(tapFormat.channelCount) ch)."
                return
            }
            inputNode.removeTap(onBus: 0)
            let session = self.session
            inputNode.installTap(onBus: 0, bufferSize: 2048, format: tapFormat) { [weak session] buffer, time in
                guard buffer.frameLength > 0 else { return }
                session?.matchStreamingBuffer(buffer, at: time)
            }
            self.audioEngine.prepare()
            do {
                try self.audioEngine.start()
            } catch {
                inputNode.removeTap(onBus: 0)
                throw error
            }
            self.isListening = true
            self.statusLabel.text = "Слушаю аудио через ShazamKit..."
            var cfg = self.listenButton.configuration ?? UIButton.Configuration.filled()
            cfg.title = "Остановить"
            cfg.baseBackgroundColor = .systemRed
            self.listenButton.configuration = cfg
        } catch {
            self.statusLabel.text = "Ошибка микрофона: \(error.localizedDescription)"
        }
    }

    private func stopListening() {
        if self.isListening {
            self.audioEngine.inputNode.removeTap(onBus: 0)
            self.audioEngine.stop()
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
            self.isListening = false
            var cfg = self.listenButton.configuration ?? UIButton.Configuration.filled()
            cfg.title = "Слушать трек (ShazamKit)"
            cfg.baseBackgroundColor = .systemBlue
            self.listenButton.configuration = cfg
        }
    }

    func session(_ session: SHSession, didFind match: SHMatch) {
        guard let item = match.mediaItems.first else { return }
        let title = item.title ?? "Неизвестный трек"
        let artist = item.artist ?? ""
        let full = artist.isEmpty ? title : "\(artist) — \(title)"
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.stopListening()
            self.statusLabel.text = "Трек распознан и скопирован в буфер обмена!"
            self.resultLabel.text = full
            UIPasteboard.general.string = full
            MTMediaTokWave5Tools.showToast(context: self.context, text: "Найдено: \(full)")
        }
    }

    func session(_ session: SHSession, didNotFindMatchFor signature: SHSignature, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let error {
                self.stopListening()
                self.statusLabel.text = "Ошибка ShazamKit: \(error.localizedDescription)"
            } else {
                self.statusLabel.text = "Пока не распознано — поднесите ближе к источнику звука..."
            }
        }
    }

    @objc private func closeTapped() {
        self.stopListening()
        self.dismiss(animated: true)
    }
}

// MARK: - #161 Native Channel Ad-Free Clean Reader

private struct MTAdCleanFeedPostItem: Equatable {
    let id: Int32
    let date: String
    let text: String
}

private struct MTAdCleanFeedState: Equatable {
    var posts: [MTAdCleanFeedPostItem] = []
    var skipped: Int = 0
    var loaded: Bool = false
}

private func mtMakeNativeAdCleanFeedController(context: AccountContext, peerId: PeerId) -> ViewController {
    let statePromise = ValuePromise(MTAdCleanFeedState(), ignoreRepeated: true)

    let cfg = MTMediaTokWave18Tools.loadConfig()
    let stopWords = cfg.customAdKeywords
        .split(separator: ",")
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        .filter { !$0.isEmpty }

    let _ = (context.account.postbox.transaction { transaction -> ([MTAdCleanFeedPostItem], Int) in
        var clean: [MTAdCleanFeedPostItem] = []
        var skipped = 0
        let df = DateFormatter()
        df.dateFormat = "dd.MM HH:mm"

        transaction.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: 400) { msg in
            let txt = msg.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !txt.isEmpty else { return true }
            let low = txt.lowercased()
            if stopWords.contains(where: { low.contains($0) }) || MTMediaTokCoreLogic.isChannelAdPost(txt) {
                skipped += 1
            } else {
                clean.append(MTAdCleanFeedPostItem(
                    id: msg.id.id,
                    date: df.string(from: Date(timeIntervalSince1970: TimeInterval(msg.timestamp))),
                    text: txt
                ))
            }
            return true
        }
        return (clean, skipped)
    } |> deliverOnMainQueue).startStandalone(next: { clean, skipped in
        statePromise.set(MTAdCleanFeedState(posts: clean, skipped: skipped, loaded: true))
    })

    let modelSignal: Signal<MTNativeScreenModel, NoError> = statePromise.get()
    |> map { st in
        var model = MTNativeScreenModel(title: "Чистая лента без рекламы")

        let statusText = st.loaded
            ? "Показано постов: \(st.posts.count) · Отфильтровано рекламы: \(st.skipped)"
            : "Сканирую историю канала и скрываю рекламные посты..."
        model.sections.append([
            .init(id: "s_hdr", kind: .header("Статистика фильтрации")),
            .init(id: "s_info", kind: .info(statusText))
        ])

        var postRows: [MTNativeRow] = [.init(id: "p_hdr", kind: .header("Публикации без рекламы"))]
        if st.loaded && st.posts.isEmpty {
            postRows.append(.init(id: "p_empty", kind: .info("Чистых текстовых постов в кэше этого канала пока нет.")))
        } else {
            for p in st.posts.prefix(80) {
                let rowId = "post_\(p.id)"
                let snippet = String(p.text.prefix(260))
                postRows.append(.init(id: rowId, kind: .info("\(p.date)\n\(snippet)")))
                let copyId = "copy_\(p.id)"
                postRows.append(.init(id: copyId, kind: .action(title: "Скопировать пост (\(p.date))", destructive: false, enabled: true)))
                model.tap[copyId] = {
                    UIPasteboard.general.string = p.text
                    mtPresentNativeToast(context: context, text: "Пост скопирован в буфер обмена")
                }
            }
        }
        model.sections.append(postRows)
        return model
    }

    return mtMakeNativeListController(context: context, model: modelSignal)
}

// MARK: - #212 Guards & #306 Native Custom Sounds Controller

private func mtMakeNativeGuardsAndSoundsController(context: AccountContext) -> ViewController {
    let initial = MTMediaTokWave18Tools.loadConfig()
    let statePromise = ValuePromise(initial, ignoreRepeated: true)
    let stateValue = Atomic(value: initial)

    let soundPacks: [(key: String, title: String, effectId: String?)] = [
        ("classic", "iOS Classic", "chime"),
        ("icq", "ICQ Классика", "icq_uhoh"),
        ("discord", "Discord Pop", "vine_boom"),
        ("cyberpunk", "Cyberpunk", "laser"),
        ("silent", "Без звукового эффекта", nil)
    ]

    let modelSignal: Signal<MTNativeScreenModel, NoError> = statePromise.get()
    |> map { cfg in
        var model = MTNativeScreenModel(title: "Защиты и Звуки")

        model.sections.append([
            .init(id: "g_hdr", kind: .header("Защита от случайных нажатий")),
        // Call confirmation is enabled by default; no redundant toggle row.
            .init(id: "g_react", kind: .toggle(title: "Защита от реакции двойным тапом", value: cfg.confirmDoubleTapReaction, enabled: true)),
            .init(id: "g_chan", kind: .toggle(title: "Подтверждать посты в каналах", value: cfg.confirmChannelPost, enabled: true)),
            .init(id: "g_ads", kind: .toggle(title: "Авто-фильтр рекламы в каналах", value: cfg.adFilterEnabled, enabled: true)),
            .init(id: "g_ftr", kind: .footer("Защищает от случайного старта звонка, лайка или публикации в публичный канал."))
        ])

        model.toggle["g_calls"] = { val in
            let next = stateValue.modify { cur in var c = cur; c.confirmCalls = val; return c }
            MTMediaTokWave18Tools.saveConfig(next)
            statePromise.set(next)
        }
        model.toggle["g_react"] = { val in
            let next = stateValue.modify { cur in var c = cur; c.confirmDoubleTapReaction = val; return c }
            MTMediaTokWave18Tools.saveConfig(next)
            statePromise.set(next)
        }
        model.toggle["g_chan"] = { val in
            let next = stateValue.modify { cur in var c = cur; c.confirmChannelPost = val; return c }
            MTMediaTokWave18Tools.saveConfig(next)
            statePromise.set(next)
        }
        model.toggle["g_ads"] = { val in
            let next = stateValue.modify { cur in var c = cur; c.adFilterEnabled = val; return c }
            MTMediaTokWave18Tools.saveConfig(next)
            statePromise.set(next)
        }

        var soundRows: [MTNativeRow] = [.init(id: "s_hdr", kind: .header("Звуковой пакет уведомлений"))]
        for sp in soundPacks {
            let id = "sp_\(sp.key)"
            soundRows.append(.init(id: id, kind: .check(title: sp.title, subtitle: nil, checked: cfg.selectedSoundPack == sp.key)))
            model.tap[id] = {
                let next = stateValue.modify { cur in var c = cur; c.selectedSoundPack = sp.key; return c }
                MTMediaTokWave18Tools.saveConfig(next)
                statePromise.set(next)
                if let effectId = sp.effectId {
                    let pcm = MTMediaTokWave16Tools.synthesizeSoundEffect(id: effectId)
                    MTMediaTokWave16Tools.playPcm48kLocally(pcm)
                }
            }
        }
        model.sections.append(soundRows)

        model.sections.append([
            .init(id: "p_hdr", kind: .header("Маскировка")),
            .init(id: "panic_mgr", kind: .disclosure(title: "Ложный пароль и Паник-режим", label: cfg.isPanicMaskActive ? "Активен" : "Выкл", icon: .system("lock.shield"), enabled: true))
        ])
        model.tap["panic_mgr"] = {
            MTMediaTokWave18Tools.presentFakePasscodeManager(context: context)
        }

        return model
    }

    return mtMakeNativeListController(context: context, model: modelSignal)
}

// MARK: - #227/#228 Local Fake Message Card Builder

private final class MTFakeMessageBuilderController: UIViewController {
    private let context: AccountContext
    private let authorField = UITextField()
    private let textField = UITextField()
    private let timeField = UITextField()
    private let outgoingSwitch = UISwitch()
    private let previewCard = UIView()
    private let bubbleView = UIView()
    private let authorLbl = UILabel()
    private let bodyLbl = UILabel()
    private let timeLbl = UILabel()
    private var incomingLeadingConstraint: NSLayoutConstraint?
    private var incomingMaxTrailingConstraint: NSLayoutConstraint?
    private var outgoingTrailingConstraint: NSLayoutConstraint?
    private var outgoingMaxLeadingConstraint: NSLayoutConstraint?

    init(context: AccountContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Конструктор скрин-сообщения"
        self.view.backgroundColor = .systemGroupedBackground
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Закрыть", style: .plain, target: self, action: #selector(closeTapped))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: "В PNG", style: .done, target: self, action: #selector(exportPngTapped))

        self.previewCard.backgroundColor = UIColor(red: 0.07, green: 0.10, blue: 0.16, alpha: 1.0)
        self.previewCard.layer.cornerRadius = 18
        self.previewCard.layer.cornerCurve = .continuous
        self.previewCard.translatesAutoresizingMaskIntoConstraints = false

        self.bubbleView.backgroundColor = UIColor(red: 0.14, green: 0.21, blue: 0.34, alpha: 1.0)
        self.bubbleView.layer.cornerRadius = 16
        self.bubbleView.layer.cornerCurve = .continuous
        self.bubbleView.translatesAutoresizingMaskIntoConstraints = false

        self.authorLbl.font = .systemFont(ofSize: 13, weight: .semibold)
        self.authorLbl.textColor = .systemCyan
        self.authorLbl.translatesAutoresizingMaskIntoConstraints = false

        self.bodyLbl.font = .systemFont(ofSize: 16)
        self.bodyLbl.textColor = .white
        self.bodyLbl.numberOfLines = 0
        self.bodyLbl.translatesAutoresizingMaskIntoConstraints = false

        self.timeLbl.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        self.timeLbl.textColor = UIColor.white.withAlphaComponent(0.65)
        self.timeLbl.textAlignment = .right
        self.timeLbl.translatesAutoresizingMaskIntoConstraints = false

        self.bubbleView.addSubview(self.authorLbl)
        self.bubbleView.addSubview(self.bodyLbl)
        self.bubbleView.addSubview(self.timeLbl)
        self.previewCard.addSubview(self.bubbleView)

        let inLead = self.bubbleView.leadingAnchor.constraint(equalTo: self.previewCard.leadingAnchor, constant: 18)
        let inMaxTrail = self.bubbleView.trailingAnchor.constraint(lessThanOrEqualTo: self.previewCard.trailingAnchor, constant: -56)
        let outTrail = self.bubbleView.trailingAnchor.constraint(equalTo: self.previewCard.trailingAnchor, constant: -18)
        let outMaxLead = self.bubbleView.leadingAnchor.constraint(greaterThanOrEqualTo: self.previewCard.leadingAnchor, constant: 56)
        self.incomingLeadingConstraint = inLead
        self.incomingMaxTrailingConstraint = inMaxTrail
        self.outgoingTrailingConstraint = outTrail
        self.outgoingMaxLeadingConstraint = outMaxLead

        let centerY = self.bubbleView.centerYAnchor.constraint(equalTo: self.previewCard.centerYAnchor)
        centerY.priority = .defaultHigh

        NSLayoutConstraint.activate([
            self.previewCard.heightAnchor.constraint(greaterThanOrEqualToConstant: 150),
            centerY,
            self.bubbleView.topAnchor.constraint(greaterThanOrEqualTo: self.previewCard.topAnchor, constant: 18),
            self.bubbleView.bottomAnchor.constraint(lessThanOrEqualTo: self.previewCard.bottomAnchor, constant: -18),
            inLead,
            inMaxTrail,
            self.authorLbl.topAnchor.constraint(equalTo: self.bubbleView.topAnchor, constant: 10),
            self.authorLbl.leadingAnchor.constraint(equalTo: self.bubbleView.leadingAnchor, constant: 14),
            self.authorLbl.trailingAnchor.constraint(equalTo: self.bubbleView.trailingAnchor, constant: -14),
            self.bodyLbl.topAnchor.constraint(equalTo: self.authorLbl.bottomAnchor, constant: 4),
            self.bodyLbl.leadingAnchor.constraint(equalTo: self.bubbleView.leadingAnchor, constant: 14),
            self.bodyLbl.trailingAnchor.constraint(equalTo: self.bubbleView.trailingAnchor, constant: -14),
            self.timeLbl.topAnchor.constraint(equalTo: self.bodyLbl.bottomAnchor, constant: 4),
            self.timeLbl.leadingAnchor.constraint(equalTo: self.bubbleView.leadingAnchor, constant: 14),
            self.timeLbl.trailingAnchor.constraint(equalTo: self.bubbleView.trailingAnchor, constant: -14),
            self.timeLbl.bottomAnchor.constraint(equalTo: self.bubbleView.bottomAnchor, constant: -8)
        ])

        self.authorField.borderStyle = .roundedRect
        self.authorField.placeholder = "Имя автора"
        self.authorField.text = "Pavel Durov"
        self.authorField.addTarget(self, action: #selector(refreshCard), for: .editingChanged)

        self.textField.borderStyle = .roundedRect
        self.textField.placeholder = "Текст сообщения"
        self.textField.text = "MediaTok — лучший клиент для iOS!"
        self.textField.addTarget(self, action: #selector(refreshCard), for: .editingChanged)

        self.timeField.borderStyle = .roundedRect
        self.timeField.placeholder = "Время (например 23:59)"
        self.timeField.text = "23:59"
        self.timeField.addTarget(self, action: #selector(refreshCard), for: .editingChanged)

        self.outgoingSwitch.addTarget(self, action: #selector(refreshCard), for: .valueChanged)

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        let lbl = UILabel()
        lbl.text = "Исходящее сообщение (с галочками ✓✓)"
        lbl.font = .systemFont(ofSize: 14)
        row.addArrangedSubview(lbl)
        row.addArrangedSubview(self.outgoingSwitch)

        let stack = UIStackView(arrangedSubviews: [self.previewCard, self.authorField, self.textField, self.timeField, row])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: self.view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: self.view.trailingAnchor, constant: -16)
        ])

        self.refreshCard()
    }

    @objc private func refreshCard() {
        self.authorLbl.text = self.authorField.text ?? ""
        self.bodyLbl.text = self.textField.text ?? ""
        let t = self.timeField.text ?? "12:00"
        let isOut = self.outgoingSwitch.isOn
        self.timeLbl.text = isOut ? "\(t) ✓✓" : t
        self.bubbleView.backgroundColor = isOut
            ? UIColor(red: 0.22, green: 0.44, blue: 0.88, alpha: 1.0)
            : UIColor(red: 0.14, green: 0.21, blue: 0.34, alpha: 1.0)
        self.incomingLeadingConstraint?.isActive = !isOut
        self.incomingMaxTrailingConstraint?.isActive = !isOut
        self.outgoingTrailingConstraint?.isActive = isOut
        self.outgoingMaxLeadingConstraint?.isActive = isOut
        self.previewCard.layoutIfNeeded()
    }

    @objc private func exportPngTapped() {
        self.previewCard.layoutIfNeeded()
        let renderer = UIGraphicsImageRenderer(bounds: self.previewCard.bounds)
        let img = renderer.image { ctx in
            self.previewCard.layer.render(in: ctx.cgContext)
        }
        let share = UIActivityViewController(activityItems: [img], applicationActivities: nil)
        if let pop = share.popoverPresentationController {
            pop.sourceView = self.view
            pop.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 1, height: 1)
        }
        self.present(share, animated: true)
    }

    @objc private func closeTapped() { self.dismiss(animated: true) }
}
