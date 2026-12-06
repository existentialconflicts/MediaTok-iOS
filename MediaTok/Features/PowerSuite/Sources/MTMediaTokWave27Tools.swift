import Foundation
import UIKit
import ObjectiveC
import CryptoKit
import Security
import LocalAuthentication
import Vision
import CoreImage
import QuartzCore
#if canImport(ActivityKit)
import ActivityKit
#endif
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import AccountContext
import Display
import AsyncDisplayKit
import ItemListUI
import ContextUI
import ImageCompression
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings
import MTAppearance

// ============================================================================
// MediaTok Wave 27 — Commercial MediaTok Pro + Owner Ed25519 God-Mode, Sideload
//                    SQLite Healer, Biometric Gift Fuse & Paid-Media X-Ray,
//                    Profile Net-Worth & Wishlist, P2P/Finance Hub, Avatar Exact
//                    Timestamp, Apple Vision PII Redactor & Screenshot Tools,
//                    Private Local AI + Mind-Map, 120Hz OLED UI & Webtoon Reader
// ============================================================================

private final class MTWave27Box<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T
    init(_ value: T) { self.value = value }
    func withLock<R>(_ body: (inout T) -> R) -> R {
        self.lock.lock()
        defer { self.lock.unlock() }
        return body(&self.value)
    }
}

// MARK: - Public Models & Enums

public enum MTProAccessTier: String, Codable, Equatable, CaseIterable {
    case free = "free"
    case trial = "trial"
    case pro7d = "7d"
    case pro30d = "30d"
    case lifetime = "lifetime"
    case ownerVip = "owner_vip"

    public var displayTitle: String {
        switch self {
        case .free: return "Free (Базовый)"
        case .trial: return "Пробный Pro-триал"
        case .pro7d: return "MediaTok Pro (7 дней)"
        case .pro30d: return "MediaTok Pro (30 дней)"
        case .lifetime: return "MediaTok Pro Lifetime"
        case .ownerVip: return "Owner VIP (Владелец)"
        }
    }
}

public struct MTProSignedTokenPayload: Codable, Equatable {
    public let id: String
    public let tier: String
    public let iat: Int64
    public let exp: Int64
    public let uid: Int64?
    public let pub: String?

    private enum CodingKeys: String, CodingKey {
        case id, tier, iat, exp, uid, pub
    }

    public init(id: String, tier: String, iat: Int64, exp: Int64, uid: Int64?, pub: String?) {
        self.id = id
        self.tier = tier
        self.iat = iat
        self.exp = exp
        self.uid = uid
        self.pub = pub
    }
}

public enum MTOledFontWeightChoice: String, Codable, Equatable, CaseIterable {
    case upstream = "upstream"
    case light = "light"
    case regular = "regular"
    case medium = "medium"
    case semibold = "semibold"

    public var displayTitle: String {
        switch self {
        case .upstream: return "Системная по умолчанию"
        case .light: return "Light (Тонкий под OLED)"
        case .regular: return "Regular (Стандартный)"
        case .medium: return "Medium (Плотный)"
        case .semibold: return "Semibold (Полужирный)"
        }
    }

    public var uiWeight: UIFont.Weight {
        switch self {
        case .upstream, .regular: return .regular
        case .light: return .light
        case .medium: return .medium
        case .semibold: return .semibold
        }
    }
}

public enum MTBubbleLinkColorPreset: String, Codable, Equatable, CaseIterable {
    case upstream = "upstream"
    case cyan = "cyan"
    case gold = "gold"
    case emerald = "emerald"
    case coral = "coral"

    public var displayTitle: String {
        switch self {
        case .upstream: return "По умолчанию темы"
        case .cyan: return "Неоновый циан (#38BDF8)"
        case .gold: return "Контрастное золото (#FBBF24)"
        case .emerald: return "Изумрудный (#34D399)"
        case .coral: return "Коралловый (#FB7185)"
        }
    }

    public var resolvedColor: UIColor? {
        switch self {
        case .upstream: return nil
        case .cyan: return UIColor(rgb: 0x38BDF8)
        case .gold: return UIColor(rgb: 0xFBBF24)
        case .emerald: return UIColor(rgb: 0x34D399)
        case .coral: return UIColor(rgb: 0xFB7185)
        }
    }
}

public enum MTFocusModePreset: String, Codable, Equatable, CaseIterable {
    case off = "off"
    case work = "work"
    case sleep = "sleep"
    case relax = "relax"

    public var displayTitle: String {
        switch self {
        case .off: return "Выключен (все чаты)"
        case .work: return "Работа (скрыть развлекательные каналы)"
        case .sleep: return "Сон (только VIP-контакты в ЛС)"
        case .relax: return "Отдых (скрыть рабочие группы)"
        }
    }
}

public struct MTWishlistGiftItem: Codable, Equatable {
    public let id: String
    public var title: String
    public var slug: String
    public var targetTon: Double
    public let addedAt: Int64

    private enum CodingKeys: String, CodingKey {
        case id, title, slug, targetTon, addedAt
    }

    public init(id: String = UUID().uuidString, title: String, slug: String, targetTon: Double, addedAt: Int64 = Int64(Date().timeIntervalSince1970)) {
        self.id = id
        self.title = title
        self.slug = slug
        self.targetTon = targetTon
        self.addedAt = addedAt
    }
}

public struct MTP2PRatesSnapshot: Codable, Equatable {
    public var tonUsd: Double
    public var tonRub: Double
    public var usdtRub: Double
    public var bybitTonUsd: Double
    public var cryptoBotTonUsd: Double
    public var walletTonUsd: Double
    public var fetchedAt: TimeInterval

    private enum CodingKeys: String, CodingKey {
        case tonUsd, tonRub, usdtRub, bybitTonUsd, cryptoBotTonUsd, walletTonUsd, fetchedAt
    }

    public static let fallback = MTP2PRatesSnapshot(
        tonUsd: 5.25,
        tonRub: 506.0,
        usdtRub: 96.4,
        bybitTonUsd: 5.26,
        cryptoBotTonUsd: 5.29,
        walletTonUsd: 5.21,
        fetchedAt: 0
    )
}

public struct MTPaidMediaXRaySummary: Equatable {
    public let starsAmount: Int64
    public let photoCount: Int
    public let videoCount: Int
    public let totalVideoSeconds: Int
    public let resolutions: [String]
    public let hasShortBaitVideo: Bool
    public let cachedUnlockNote: String?
}

public enum MTSensitiveDocKind: String, Codable, Equatable {
    case bankCardLuhn = "Банковская карта (Luhn)"
    case passportOrId = "Паспорт / Документ"
    case secretApiKey = "Приватный / API ключ"
    case phoneNumber = "Номер телефона"
    case emailAddress = "Email-адрес"
}

public struct MTSensitiveImageHit: Equatable {
    public let kind: MTSensitiveDocKind
    public let maskedPreview: String
    public let boundingBox: CGRect
}

public struct MTMindMapNode: Codable, Equatable {
    public var title: String
    public var children: [MTMindMapNode]

    private enum CodingKeys: String, CodingKey {
        case title, children
    }

    public init(title: String, children: [MTMindMapNode] = []) {
        self.title = title
        self.children = children
    }
}

public struct MTWave27Config: Codable, Equatable {
    public var activatedProToken: String = ""
    public var revokedTokenIds: [String] = []
    public var ecosystemPingOptIn: Bool = true
    public var ownerGlobalAnnouncement: String = ""
    public var ownerTonWalletAddress: String = ""

    public var uniqueGiftBiometricGuardEnabled: Bool = true
    public var limitedGiftStarConvertLocked: Bool = true
    public var starsFiatConverterEnabled: Bool = true
    public var paidMediaXRayEnabled: Bool = true
    public var paidMediaXRayCacheEnabled: Bool = true

    public var wishlistItems: [MTWishlistGiftItem] = []
    public var wishlistSavedTonBalance: Double = 0.0
    public var wishlistPublicShelfEnabled: Bool = false

    public var autoCropOutgoingScreenshots: Bool = false
    public var smartDraftEnabled: Bool = false
    public var customSmartDraftPhrases: [String: String] = [:]

    public var localAiEndpointUrl: String = "http://127.0.0.1:11434"
    public var localAiModelName: String = "llama3.2"

    public var liveHudEnabled: Bool = false
    public var focusModePreset: MTFocusModePreset = .off
    public var focusVipAllowedPeerIds: [Int64] = []
    public var compactPingDcBadgeEnabled: Bool = false
    public var exactOfflineMinutesEnabled: Bool = true
    public var channelAutoHideBarsOnScroll: Bool = false

    public var oledFontWeightChoice: MTOledFontWeightChoice = .upstream
    public var bubbleLinkColorPreset: MTBubbleLinkColorPreset = .upstream
    public var hideEditedLabelEnabled: Bool = false
    public var syncMediaCornerRadiusEnabled: Bool = false
    public var customSyncedMediaRadius: Double = 18.0

    private enum CodingKeys: String, CodingKey {
        case activatedProToken
        case revokedTokenIds
        case ecosystemPingOptIn
        case ownerGlobalAnnouncement
        case ownerTonWalletAddress
        case uniqueGiftBiometricGuardEnabled
        case limitedGiftStarConvertLocked
        case starsFiatConverterEnabled
        case paidMediaXRayEnabled
        case paidMediaXRayCacheEnabled
        case wishlistItems
        case wishlistSavedTonBalance
        case wishlistPublicShelfEnabled
        case autoCropOutgoingScreenshots
        case smartDraftEnabled
        case customSmartDraftPhrases
        case localAiEndpointUrl
        case localAiModelName
        case liveHudEnabled
        case focusModePreset
        case focusVipAllowedPeerIds
        case compactPingDcBadgeEnabled
        case exactOfflineMinutesEnabled
        case channelAutoHideBarsOnScroll
        case oledFontWeightChoice
        case bubbleLinkColorPreset
        case hideEditedLabelEnabled
        case syncMediaCornerRadiusEnabled
        case customSyncedMediaRadius
    }

    public static let `default` = MTWave27Config()
}

// MARK: - Main Wave 27 Module

public enum MTMediaTokWave27Tools {
    private static let configKey = "mediatok.wave27.config.v1"
    private static let localSeenCacheKey = "mediatok.wave27.last_seen_locally.v1"
    private static let paidXRayCacheKey = "mediatok.wave27.paid_xray_cache.v1"
    private static let avatarDatesCacheKey = "mediatok.wave27.avatar_dates_cache.v1"
    private static let trustedProPubKey = "mediatok.wave27.trusted_issuer_pub.v1"

    private static let ownerKeychainService = "com.mediatok.wave27.owner_ed25519"
    private static let ownerKeychainAccount = "owner_signing_seed_v1"
    private static let trialKeychainService = "com.mediatok.wave27.pro_trial"
    private static let trialKeychainAccount = "hardware_trial_anchor_v1"

    // Authentic numeric Bot User IDs (#1600 Anti-Phishing Finance Guard)
    public static let verifiedFinanceBotIds: [String: Set<Int64>] = [
        "send": [1559501630, 1014422696],
        "cryptobot": [1559501630],
        "xrocket": [5014831088],
        "tonrocketbot": [5014831088],
        "tribute": [6617631445],
        "wallet": [1985737506]
    ]

    fileprivate final class WeakContextRef {
        weak var value: AccountContext?
    }

    fileprivate static let stateBox = MTWave27Box<(
        cachedConfig: MTWave27Config,
        lastContextRef: WeakContextRef,
        ratesCache: MTP2PRatesSnapshot,
        ratesInFlight: Bool,
        ratesWaiters: [(MTP2PRatesSnapshot) -> Void],
        sandboxPreviewUntil: TimeInterval,
        liveEcosystemCount: Int,
        lastEcosystemPingAt: TimeInterval,
        lastDcPingMs: Int?,
        pingTimer: DispatchSourceTimer?,
        healedFilesCount: Int,
        lastSeenLocally: [Int64: Int32],
        cachedAvatarSummary: [Int64: String],
        cachedFriendWishlist: [Int64: String],
        checkedBotPeers: Set<PeerId>,
        guardBypassTexts: Set<String>,
        textSnippetsCache: [String: String]?
    )>((
        .default,
        WeakContextRef(),
        .fallback,
        false,
        [],
        0,
        142,
        0,
        nil,
        nil,
        0,
        [:],
        [:],
        [:],
        [],
        [],
        nil
    ))

    private static let fontCacheLock = NSLock()
    private static var fontCache: [Int: UIFont] = [:]

    // MARK: - Clean Public Static Getters & Setters

    public static func loadConfig() -> MTWave27Config {
        return stateBox.withLock { $0.cachedConfig }
    }

    public static func saveConfig(_ cfg: MTWave27Config) {
        let prev = stateBox.withLock { st -> MTWave27Config in
            let old = st.cachedConfig
            st.cachedConfig = cfg
            return old
        }
        if let data = try? JSONEncoder().encode(cfg) {
            UserDefaults.standard.set(data, forKey: configKey)
        }
        if prev.oledFontWeightChoice != cfg.oledFontWeightChoice {
            fontCacheLock.lock()
            fontCache.removeAll()
            fontCacheLock.unlock()
            MTThemeHooks.invalidate()
        } else if prev.bubbleLinkColorPreset != cfg.bubbleLinkColorPreset ||
                  prev.syncMediaCornerRadiusEnabled != cfg.syncMediaCornerRadiusEnabled ||
                  prev.customSyncedMediaRadius != cfg.customSyncedMediaRadius {
            MTThemeHooks.invalidate()
        }
        if prev.starsFiatConverterEnabled != cfg.starsFiatConverterEnabled ||
           prev.paidMediaXRayEnabled != cfg.paidMediaXRayEnabled ||
           prev.hideEditedLabelEnabled != cfg.hideEditedLabelEnabled {
            MTMessageDecorationHooks.redrawAll()
        }
        if let ctx = stateBox.withLock({ $0.lastContextRef.value }) {
            armPingProbeIfNeeded(context: ctx)
        }
    }

    public static var isProSandboxPreviewActive: Bool {
        return stateBox.withLock { Date().timeIntervalSince1970 < $0.sandboxPreviewUntil }
    }

    public static var isUniqueGiftBiometricGuardEnabled: Bool {
        get { loadConfig().uniqueGiftBiometricGuardEnabled }
        set { var c = loadConfig(); c.uniqueGiftBiometricGuardEnabled = newValue; saveConfig(c) }
    }

    public static var isLimitedGiftStarConvertLocked: Bool {
        get { loadConfig().limitedGiftStarConvertLocked }
        set { var c = loadConfig(); c.limitedGiftStarConvertLocked = newValue; saveConfig(c) }
    }

    public static var isStarsFiatConverterEnabled: Bool {
        get { loadConfig().starsFiatConverterEnabled }
        set { var c = loadConfig(); c.starsFiatConverterEnabled = newValue; saveConfig(c) }
    }

    public static var isPaidMediaXRayEnabled: Bool {
        get { loadConfig().paidMediaXRayEnabled }
        set { var c = loadConfig(); c.paidMediaXRayEnabled = newValue; saveConfig(c) }
    }

    public static var isPaidMediaXRayCacheEnabled: Bool {
        get { loadConfig().paidMediaXRayCacheEnabled }
        set { var c = loadConfig(); c.paidMediaXRayCacheEnabled = newValue; saveConfig(c) }
    }

    public static var isEcosystemPingOptIn: Bool {
        get { loadConfig().ecosystemPingOptIn }
        set { var c = loadConfig(); c.ecosystemPingOptIn = newValue; saveConfig(c) }
    }

    public static var isAutoCropOutgoingScreenshotsEnabled: Bool {
        get { loadConfig().autoCropOutgoingScreenshots }
        set { var c = loadConfig(); c.autoCropOutgoingScreenshots = newValue; saveConfig(c) }
    }

    public static var isSmartDraftEnabled: Bool {
        get { loadConfig().smartDraftEnabled }
        set { var c = loadConfig(); c.smartDraftEnabled = newValue; saveConfig(c) }
    }

    public static var isLiveHudEnabled: Bool {
        get { loadConfig().liveHudEnabled }
        set { var c = loadConfig(); c.liveHudEnabled = newValue; saveConfig(c) }
    }

    public static var focusModePreset: MTFocusModePreset {
        get { loadConfig().focusModePreset }
        set { var c = loadConfig(); c.focusModePreset = newValue; saveConfig(c) }
    }

    public static var isCompactPingDcBadgeEnabled: Bool {
        get { loadConfig().compactPingDcBadgeEnabled }
        set { var c = loadConfig(); c.compactPingDcBadgeEnabled = newValue; saveConfig(c) }
    }

    public static var isExactOfflineMinutesEnabled: Bool {
        get { loadConfig().exactOfflineMinutesEnabled }
        set { var c = loadConfig(); c.exactOfflineMinutesEnabled = newValue; saveConfig(c) }
    }

    public static var isChannelAutoHideBarsOnScrollEnabled: Bool {
        get { loadConfig().channelAutoHideBarsOnScroll }
        set { var c = loadConfig(); c.channelAutoHideBarsOnScroll = newValue; saveConfig(c) }
    }

    public static var oledFontWeightChoice: MTOledFontWeightChoice {
        get { loadConfig().oledFontWeightChoice }
        set { var c = loadConfig(); c.oledFontWeightChoice = newValue; saveConfig(c) }
    }

    public static var bubbleLinkColorPreset: MTBubbleLinkColorPreset {
        get { loadConfig().bubbleLinkColorPreset }
        set { var c = loadConfig(); c.bubbleLinkColorPreset = newValue; saveConfig(c) }
    }

    public static var isHideEditedLabelEnabled: Bool {
        get { MTAppearanceSettings.hideEdited.value }
        set {
            MTAppearanceSettings.hideEdited.set(newValue)
            var c = loadConfig()
            c.hideEditedLabelEnabled = newValue
            saveConfig(c)
        }
    }

    public static var isSyncMediaCornerRadiusEnabled: Bool {
        get { loadConfig().syncMediaCornerRadiusEnabled }
        set { var c = loadConfig(); c.syncMediaCornerRadiusEnabled = newValue; saveConfig(c) }
    }

    public static var customSyncedMediaRadius: CGFloat {
        get { CGFloat(loadConfig().customSyncedMediaRadius) }
        set { var c = loadConfig(); c.customSyncedMediaRadius = Double(max(4.0, min(28.0, newValue))); saveConfig(c) }
    }

    public static var wishlistSavedTonBalance: Double {
        get { loadConfig().wishlistSavedTonBalance }
        set { var c = loadConfig(); c.wishlistSavedTonBalance = max(0.0, newValue); saveConfig(c) }
    }

    public static var isWishlistPublicShelfEnabled: Bool {
        get { loadConfig().wishlistPublicShelfEnabled }
        set { var c = loadConfig(); c.wishlistPublicShelfEnabled = newValue; saveConfig(c) }
    }

    public static var localAiEndpointUrl: String {
        get { loadConfig().localAiEndpointUrl }
        set { var c = loadConfig(); c.localAiEndpointUrl = newValue; saveConfig(c) }
    }

    public static var localAiModelName: String {
        get { loadConfig().localAiModelName }
        set { var c = loadConfig(); c.localAiModelName = newValue; saveConfig(c) }
    }

    public static var lastSideloadHealedCount: Int {
        return stateBox.withLock { $0.healedFilesCount }
    }

    // MARK: - Slash Command Reference (#1440 Integration)

    public static func helpCommands() -> [(String, String)] {
        return [
            (".wave27", "Единый центр функций MediaTok Wave 27 (Pro, Защита, P2P, ИИ, OLED)"),
            (".prohub", "Экосистема MediaTok Pro: триал 24/72ч, покупка за Stars/TON, подарок другу"),
            (".godmode", "Закрытая панель владельца форка (Ed25519 выпуск MTPRO1 ключей и анонсы)"),
            (".wishlist", "Вишлист желаемых подарков с расчётом накопления в TON"),
            (".p2p", "Живое сравнение курсов TON и USDT (Bybit / CryptoBot / Wallet / CoinGecko)"),
            (".finance", "Финансы и Кошельки MediaTok + анти-фишинг проверка ID @send / @xrocket / @tribute"),
            (".docscan", "Локальный Apple Vision сканер паспортов, карт Luhn и приватных ключей на фото"),
            (".redact", "Авто-замазывание телефонов, карт и email на последнем фото/скриншоте чата"),
            (".cropshot", "Авто-обрезка статус-бара iPhone и нижней полоски галереи на скриншоте"),
            (".smartdraft", "Умное локальное автодополнение деловых фраз в черновике"),
            (".localai", "Приватный локальный маршрутизатор ИИ (Ollama / MLX в локальной сети + офлайн NLP)"),
            (".mindmap", "Генератор визуальной PNG Mind-Map схемы и Markdown из текста/ГС"),
            (".livehud", "Живой мини-трекер курса TON и статуса на верхней панели"),
            (".focusmode", "Пресеты фильтрации чатов под Фокусирование (Работа / Сон / Отдых)"),
            (".webtoon", "Непрерывное вертикальное чтение всех картинок чата/поста лентой манги без зазоров"),
            (".diff", "Сравнение двух текстов по словам (.diff старый || новый)"),
            (".blacklist", "Чёрный список OTC-скамеров по ID (.bl add <id> <причина>)"),
            (".snippets", "Быстрые макросы текста при отправке (/card -> реквизиты)"),
            (".diag", "Диагностика сборки MediaTok, возраста сессии и 24ч защиты"),
            (".history", "История смены @username собеседника (#3002)"),
            (".guard", "Проверка крипто-адреса от подмены буфера (#3004)"),
            (".stream", "Stream Mode — скрыть баланс, ID и адреса (#3015)"),
            (".sessions", "Аудит активных сессий и 24ч готовности Lockdown (#3195)"),
            (".clean", "Очистка текста/ссылок от скрытых символов и трекеров (#3083)"),
            (".fragment", "Открыть ник, +888 номер или поиск на Fragment (#3038)"),
            (".decode", "Офлайн декодер JWT / JSON / URL / Base64")
        ]
    }

    // MARK: - Registration

    public static func register() {
        let diskCfg: MTWave27Config
        if let data = UserDefaults.standard.data(forKey: configKey),
           let decoded = try? JSONDecoder().decode(MTWave27Config.self, from: data) {
            diskCfg = decoded
        } else {
            diskCfg = .default
        }
        let persistedSeenRaw = (UserDefaults.standard.dictionary(forKey: localSeenCacheKey) as? [String: Int]) ?? [:]
        var restoredSeen: [Int64: Int32] = [:]
        for (k, v) in persistedSeenRaw {
            if let pid64 = Int64(k) {
                restoredSeen[pid64] = Int32(clamping: v)
            }
        }
        stateBox.withLock { st in
            st.cachedConfig = diskCfg
            st.lastSeenLocally = restoredSeen
        }

        // #1499 Automatic Sideload Container & SQLite Permissions Healer (deferred past cold-start DB open)
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2.5) {
            _ = MTMediaTokWave27Tools.healSideloadContainerPermissionsOnLaunch()
        }

        MTChatScreenHooks.willSendText.register({ request, proceed in
            return MTMediaTokWave27Tools.interceptCommands(request, proceed: proceed)
        }, order: 49)

        MTLifecycleHooks.openURL.register({ url, context, _ in
            return MTMediaTokWave27Tools.handleCustomURL(url, context: context)
        }, order: 49)

        MTLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            MTMediaTokWave27Tools.stateBox.withLock { $0.lastContextRef.value = context }
            let cfg = MTMediaTokWave27Tools.loadConfig()
            if cfg.compactPingDcBadgeEnabled || cfg.liveHudEnabled {
                MTMediaTokWave27Tools.refreshLiveRatesIfStale()
                MTMediaTokWave27Tools.armPingProbeIfNeeded(context: context)
            }
        }, order: 50)

        MTChatScreenHooks.lifecycle.register({ event, screen in
            MTMediaTokWave27Tools.handleChatScreenLifecycle(event: event, screen: screen)
        }, order: 50)

        MTChatScreenHooks.hidesMessage.register({ message, context, _ in
            return MTMediaTokWave27Tools.shouldHideMessageUnderFocus(message: message, context: context)
        }, order: 58)

        MTChatScreenHooks.sendMenuItems.register({ sendCtx in
            return MTMediaTokWave27Tools.buildSendMenuItems(sendCtx)
        }, order: 52)

        MTMessageDecorationHooks.decorations.register({ decoration, ctx in
            MTMediaTokWave27Tools.decorateMessage(&decoration, context: ctx)
        }, order: 860)

        MTMessageMenuHooks.items.register({ menuCtx in
            return MTMediaTokWave27Tools.buildMessageMenuItems(menuCtx)
        }, order: 105)

        MTGalleryHooks.menuItems.register({ galleryCtx in
            return MTMediaTokWave27Tools.buildGalleryMenuItems(galleryCtx)
        }, order: 95)

        MTOutgoingImageHooks.image.register({ image, _ in
            guard MTMediaTokWave27Tools.loadConfig().autoCropOutgoingScreenshots else {
                return image
            }
            if MTMediaTokWave27Tools.looksLikePhoneScreenshot(image) {
                return MTMediaTokWave27Tools.cropScreenshotChrome(image, cropBottomGalleryStrip: false)
            }
            return image
        }, order: 95)

        MTPeerInfoHooks.infoRows.register({ infoCtx in
            return MTMediaTokWave27Tools.buildPeerInfoRows(infoCtx)
        }, order: 140)

        MTInputPanelHooks.didLayout.register({ layout in
            MTMediaTokWave27Tools.updateSmartDraftOverlay(layout: layout)
        }, order: 140)

        MTInputPanelHooks.overlayHitTest.register({ view, point, event in
            return MTMediaTokWave27Tools.smartDraftOverlayHitTest(in: view, point: point, event: event)
        }, order: 140)

        MTInputPanelHooks.textDidChange.register({ panel, context in
            MTMediaTokWave27Tools.handleComposerTextChanged(panel: panel, context: context)
        }, order: 140)

        MTChatListChromeHooks.navigationBarDidLayout.register({ barLayout in
            MTMediaTokWave27Tools.updateChatListTopBadges(barLayout: barLayout)
        }, order: 145)

        MTFontHooks.font.register({ req in
            return MTMediaTokWave27Tools.substituteOledFont(req)
        }, order: 90)

        MTThemeHooks.presentationData.register({ presentationData, _ in
            return MTMediaTokWave27Tools.transformPresentationData(presentationData)
        }, order: 140)

        MTThemeHooks.bubbleShape.register({ shape in
            MTMediaTokWave27Tools.transformSyncedBubbleShape(&shape)
        }, order: 140)
    }

    // MARK: - #1499 Sideload Container & SQLite Permissions Healer

    @discardableResult
    public static func healSideloadContainerPermissionsOnLaunch() -> Int {
        let fm = FileManager.default
        var candidateRoots: [URL] = []

        if let docUrl = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            candidateRoots.append(docUrl)
            candidateRoots.append(docUrl.deletingLastPathComponent().appendingPathComponent("Library", isDirectory: true))
        }
        if let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            candidateRoots.append(appSupport)
        }
        if let bundleId = Bundle.main.bundleIdentifier, !bundleId.isEmpty {
            if let groupUrl = fm.containerURL(forSecurityApplicationGroupIdentifier: "group.\(bundleId)") {
                candidateRoots.append(groupUrl)
            }
        }

        var healed = 0
        var visitedPaths = Set<String>()
        // Never touch live SQLite WAL/SHM/journal/lock files or Postbox database files while
        // AccountManager/Postbox holds mmap'd shared-memory (-shm) and active file locks!
        let unsafeLiveDbExtensions: Set<String> = ["sqlite", "sqlite3", "db", "wal", "shm", "journal", "lock"]
        let safeConfigExtensions: Set<String> = ["json", "dat", "plist", "bin"]

        for root in candidateRoots {
            let rootPath = root.standardizedFileURL.path
            guard !visitedPaths.contains(rootPath), fm.fileExists(atPath: rootPath) else { continue }
            visitedPaths.insert(rootPath)

            let telegramDataDir = root.appendingPathComponent("telegram-data", isDirectory: true)
            let telegramDataPath = telegramDataDir.standardizedFileURL.path
            let hasTelegramData = fm.fileExists(atPath: telegramDataPath)

            // Only ensure top-level container directories are accessible (never recurse into live telegram-data/account-*/postbox/)
            for dirUrl in (hasTelegramData ? [root, telegramDataDir] : [root]) {
                if let dirVals = try? dirUrl.resourceValues(forKeys: [.isWritableKey, .fileProtectionKey]) {
                    let writable = dirVals.isWritable ?? true
                    let prot = dirVals.fileProtection
                    if !writable || prot == .complete || prot == .completeUnlessOpen {
                        var attrs: [FileAttributeKey: Any] = [
                            .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication
                        ]
                        if !writable {
                            attrs[.posixPermissions] = NSNumber(value: Int16(0o755))
                        }
                        if (try? fm.setAttributes(attrs, ofItemAtPath: dirUrl.path)) != nil {
                            healed += 1
                        }
                    }
                }
            }

            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isWritableKey, .fileProtectionKey],
                options: [.skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else { continue }

            var scannedInRoot = 0
            for case let fileUrl as URL in enumerator {
                let standardizedPath = fileUrl.standardizedFileURL.path
                let nameLower = fileUrl.lastPathComponent.lowercased()
                let extLower = fileUrl.pathExtension.lowercased()

                // Skip live Telegram SQLite / Postbox / AccountManager trees completely
                if (hasTelegramData && standardizedPath == telegramDataPath)
                    || nameLower == "postbox"
                    || nameLower == "accounts-metadata"
                    || nameLower.hasPrefix("account-")
                    || nameLower.hasPrefix("db_sqlite") {
                    enumerator.skipDescendants()
                    continue
                }
                scannedInRoot += 1
                if scannedInRoot > 1500 {
                    break
                }
                if unsafeLiveDbExtensions.contains(extLower)
                    || nameLower.hasSuffix("-wal")
                    || nameLower.hasSuffix("-shm")
                    || nameLower.hasSuffix("-journal")
                    || nameLower.hasSuffix("-lock") {
                    continue
                }
                let isMediaTokFile = nameLower.contains("mediatok")
                    || standardizedPath.contains("/mediatok/")
                    || standardizedPath.contains("/MTKeychainFallback/")
                guard isMediaTokFile && (safeConfigExtensions.contains(extLower) || extLower.isEmpty) else {
                    continue
                }
                let values = try? fileUrl.resourceValues(forKeys: [.isDirectoryKey, .isWritableKey, .fileProtectionKey])
                let isDir = values?.isDirectory ?? false
                let isWritable = values?.isWritable ?? true
                let currentProtection = values?.fileProtection

                var needsFix = !isWritable
                if currentProtection == .complete || currentProtection == .completeUnlessOpen {
                    needsFix = true
                }
                if needsFix {
                    var attrs: [FileAttributeKey: Any] = [
                        .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication
                    ]
                    if !isWritable {
                        attrs[.posixPermissions] = NSNumber(value: isDir ? Int16(0o755) : Int16(0o644))
                    }
                    if (try? fm.setAttributes(attrs, ofItemAtPath: fileUrl.path)) != nil {
                        healed += 1
                    }
                }
            }
        }

        stateBox.withLock { $0.healedFilesCount = healed }
        return healed
    }

    // MARK: - Keychain + Sideload (-34018) Protected Fallback Helpers

    private static func sideloadFallbackFileURL(service: String, account: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("MTKeychainFallback", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [
            .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication
        ])
        let digest = SHA256.hash(data: Data("\(service):\(account)".utf8)).map { String(format: "%02x", $0) }.joined()
        return dir.appendingPathComponent("\(digest).bin")
    }

    private static func sideloadSymmetricKey() -> SymmetricKey {
        let vendorId = UIDevice.current.identifierForVendor?.uuidString ?? "mt-default-device"
        let material = SHA256.hash(data: Data("mediatok.sideload.kc.v1:\(vendorId)".utf8))
        return SymmetricKey(data: material)
    }

    private static func secureStoreWrite(service: String, account: String, data: Data) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status == errSecSuccess {
            return true
        }
        // Sideload certificate fallback (-34018 errSecMissingEntitlement)
        if let sealed = try? AES.GCM.seal(data, using: sideloadSymmetricKey()),
           let combined = sealed.combined {
            let url = sideloadFallbackFileURL(service: service, account: account)
            if (try? combined.write(to: url, options: .atomic)) != nil {
                try? FileManager.default.setAttributes(
                    [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                    ofItemAtPath: url.path
                )
                return true
            }
        }
        return false
    }


    private static func secureStoreRead(service: String, account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data {
            return data
        }
        let url = sideloadFallbackFileURL(service: service, account: account)
        if let combined = try? Data(contentsOf: url),
           let box = try? AES.GCM.SealedBox(combined: combined),
           let opened = try? AES.GCM.open(box, using: sideloadSymmetricKey()) {
            return opened
        }
        return nil
    }

    private static func secureStoreDelete(service: String, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        let url = sideloadFallbackFileURL(service: service, account: account)
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Base64URL & Hex Utilities

    private static func base64UrlEncode(_ data: Data) -> String {
        return data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func base64UrlDecode(_ raw: String) -> Data? {
        var b64 = raw
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem > 0 {
            b64 += String(repeating: "=", count: 4 - rem)
        }
        return Data(base64Encoded: b64)
    }

    private static func dataFromHex(_ hex: String) -> Data? {
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count % 2 == 0, !clean.isEmpty else { return nil }
        var out = Data(capacity: clean.count / 2)
        var idx = clean.startIndex
        while idx < clean.endIndex {
            let next = clean.index(idx, offsetBy: 2)
            guard let byte = UInt8(clean[idx ..< next], radix: 16) else { return nil }
            out.append(byte)
            idx = next
        }
        return out
    }

    // MARK: - #1465, #1456, #1457, #1459 Owner Ed25519 Signing & MediaTok Pro Licensing

    public static func hasOwnerPrivateKeyInKeychain() -> Bool {
        return loadOwnerSigningKey() != nil
    }

    private static func loadOwnerSigningKey() -> Curve25519.Signing.PrivateKey? {
        guard let raw = secureStoreRead(service: ownerKeychainService, account: ownerKeychainAccount),
              raw.count == 32 else {
            return nil
        }
        return try? Curve25519.Signing.PrivateKey(rawRepresentation: raw)
    }

    public static func ownerPublicKeyFingerprint() -> String? {
        guard let sk = loadOwnerSigningKey() else { return nil }
        let hex = sk.publicKey.rawRepresentation.map { String(format: "%02x", $0) }.joined()
        return "\(hex.prefix(8))…\(hex.suffix(8))"
    }

    public static func ownerPublicKeyBase64Url() -> String? {
        guard let sk = loadOwnerSigningKey() else { return nil }
        return base64UrlEncode(sk.publicKey.rawRepresentation)
    }

    public static func importOwnerPrivateKey(_ input: String) -> Bool {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawSeed: Data?
        if trimmed.count == 64, let hexData = dataFromHex(trimmed) {
            rawSeed = hexData
        } else if let b64Data = base64UrlDecode(trimmed), b64Data.count == 32 {
            rawSeed = b64Data
        } else if let stdB64 = Data(base64Encoded: trimmed), stdB64.count == 32 {
            rawSeed = stdB64
        } else {
            rawSeed = nil
        }
        guard let seed = rawSeed,
              let sk = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed) else {
            return false
        }
        guard secureStoreWrite(service: ownerKeychainService, account: ownerKeychainAccount, data: sk.rawRepresentation) else {
            return false
        }
        UserDefaults.standard.set(base64UrlEncode(sk.publicKey.rawRepresentation), forKey: trustedProPubKey)
        return true
    }

    public static func generateAndStoreOwnerKeyPair() -> (publicKeyHex: String, privateKeyHex: String)? {
        let sk = Curve25519.Signing.PrivateKey()
        guard secureStoreWrite(service: ownerKeychainService, account: ownerKeychainAccount, data: sk.rawRepresentation) else {
            return nil
        }
        let pubHex = sk.publicKey.rawRepresentation.map { String(format: "%02x", $0) }.joined()
        let privHex = sk.rawRepresentation.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(base64UrlEncode(sk.publicKey.rawRepresentation), forKey: trustedProPubKey)
        return (pubHex, privHex)
    }

    public static func setTrustedIssuerPublicKey(_ input: String) -> Bool {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawPub: Data?
        if trimmed.count == 64, let hexData = dataFromHex(trimmed) {
            rawPub = hexData
        } else if let b64Data = base64UrlDecode(trimmed), b64Data.count == 32 {
            rawPub = b64Data
        } else if let stdB64 = Data(base64Encoded: trimmed), stdB64.count == 32 {
            rawPub = stdB64
        } else {
            rawPub = nil
        }
        guard let pubData = rawPub,
              let pk = try? Curve25519.Signing.PublicKey(rawRepresentation: pubData) else {
            return false
        }
        UserDefaults.standard.set(base64UrlEncode(pk.rawRepresentation), forKey: trustedProPubKey)
        return true
    }

    public static func clearOwnerPrivateKeyFromKeychain() {
        secureStoreDelete(service: ownerKeychainService, account: ownerKeychainAccount)
    }

    public static func issueSignedProToken(tier: String, boundPeerId: Int64?) -> String? {
        guard let sk = loadOwnerSigningKey() else { return nil }
        let now = Int64(Date().timeIntervalSince1970)
        let exp: Int64
        switch tier {
        case "7d": exp = now + 7 * 86400
        case "30d": exp = now + 30 * 86400
        default: exp = 0
        }
        let jti = "MTP-" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10).uppercased()
        let payload = MTProSignedTokenPayload(
            id: jti,
            tier: (tier == "7d" || tier == "30d") ? tier : "lifetime",
            iat: now,
            exp: exp,
            uid: boundPeerId,
            pub: base64UrlEncode(sk.publicKey.rawRepresentation)
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let payloadData = try? encoder.encode(payload) else { return nil }
        let payloadPart = base64UrlEncode(payloadData)
        let signingInput = Data("MTPRO1.\(payloadPart)".utf8)
        guard let sig = try? sk.signature(for: signingInput) else { return nil }
        return "MTPRO1.\(payloadPart).\(base64UrlEncode(sig))"
    }

    public static func verifyProToken(_ rawToken: String, currentPeerId: PeerId?) -> (valid: Bool, payload: MTProSignedTokenPayload?, errorReason: String?) {
        let trimmed = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, parts[0] == "MTPRO1" else {
            return (false, nil, "Неверный формат токена (ожидается MTPRO1.<payload>.<sig>)")
        }
        guard let payloadData = base64UrlDecode(parts[1]),
              let sigData = base64UrlDecode(parts[2]),
              sigData.count == 64,
              let payload = try? JSONDecoder().decode(MTProSignedTokenPayload.self, from: payloadData) else {
            return (false, nil, "Повреждённый payload или подпись Ed25519")
        }

        let cfg = loadConfig()
        if cfg.revokedTokenIds.contains(payload.id) {
            return (false, payload, "Ключ \(payload.id) отозван владельцем (Blacklist #1465)")
        }

        let now = Int64(Date().timeIntervalSince1970)
        if payload.exp > 0 && now > payload.exp {
            return (false, payload, "Срок действия токена истёк")
        }

        if let boundUid = payload.uid, boundUid != 0 {
            guard let pid = currentPeerId else {
                return (false, payload, "Невозможно проверить привязку токена к User ID")
            }
            let rawUid = pid.id._internalGetInt64Value()
            let fullPid = pid.toInt64()
            if boundUid != rawUid && boundUid != fullPid {
                return (false, payload, "Токен привязан к другому User ID (\(boundUid))")
            }
        }

        let signingInput = Data("MTPRO1.\(parts[1])".utf8)
        var candidatePubs: [Curve25519.Signing.PublicKey] = []
        if let localSk = loadOwnerSigningKey() {
            candidatePubs.append(localSk.publicKey)
        }
        if let pinnedTofuB64 = UserDefaults.standard.string(forKey: trustedProPubKey),
           let pinnedTofuData = base64UrlDecode(pinnedTofuB64),
           pinnedTofuData.count == 32,
           let tofuPk = try? Curve25519.Signing.PublicKey(rawRepresentation: pinnedTofuData) {
            candidatePubs.append(tofuPk)
        }

        guard !candidatePubs.isEmpty else {
            return (false, payload, "Нет доверенного ключа издателя (Owner PublicKey не настроен)")
        }

        var verified = false
        for pk in candidatePubs {
            if pk.isValidSignature(sigData, for: signingInput) {
                verified = true
                break
            }
        }
        if !verified {
            return (false, payload, "Неверная криптографическая подпись Ed25519")
        }
        return (true, payload, nil)
    }

    public static func activateProToken(_ rawToken: String, currentPeerId: PeerId?) -> (ok: Bool, message: String) {
        let check = verifyProToken(rawToken, currentPeerId: currentPeerId)
        guard check.valid, let payload = check.payload else {
            return (false, check.errorReason ?? "Не удалось проверить токен")
        }
        var cfg = loadConfig()
        cfg.activatedProToken = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        saveConfig(cfg)
        return (true, "Активирован тариф \(payload.tier.uppercased()) (ID: \(payload.id))")
    }

    // #1457 Hardware-Keychain Reinstall-Resistant Trial (24h / 72h)
    private struct MTHardwareTrialRecord: Codable {
        let startedAt: Int64
        let expiresAt: Int64
        let hours: Int

        private enum CodingKeys: String, CodingKey {
            case startedAt, expiresAt, hours
        }
    }

    public static func activateHardwareTrial(hours: Int = 72) -> (ok: Bool, message: String) {
        let safeHours = (hours == 24) ? 24 : 72
        let now = Int64(Date().timeIntervalSince1970)
        if let existingData = secureStoreRead(service: trialKeychainService, account: trialKeychainAccount),
           let existing = try? JSONDecoder().decode(MTHardwareTrialRecord.self, from: existingData) {
            if now < existing.expiresAt {
                let leftHours = max(1, Int((existing.expiresAt - now) / 3600))
                return (true, "Пробный период уже активен (осталось ~\(leftHours) ч)")
            } else {
                return (false, "Пробный период на этом устройстве уже был использован ранее (защита Keychain #1457)")
            }
        }
        let rec = MTHardwareTrialRecord(startedAt: now, expiresAt: now + Int64(safeHours * 3600), hours: safeHours)
        guard let encoded = try? JSONEncoder().encode(rec),
              secureStoreWrite(service: trialKeychainService, account: trialKeychainAccount, data: encoded) else {
            return (false, "Не удалось записать метку триала в защищённое хранилище")
        }
        return (true, "Пробный доступ MediaTok Pro на \(safeHours) ч активирован!")
    }

    public static func remainingTrialHours() -> Int? {
        guard let data = secureStoreRead(service: trialKeychainService, account: trialKeychainAccount),
              let rec = try? JSONDecoder().decode(MTHardwareTrialRecord.self, from: data) else {
            return nil
        }
        let left = rec.expiresAt - Int64(Date().timeIntervalSince1970)
        return left > 0 ? max(1, Int((left + 3599) / 3600)) : 0
    }

    // #1456 Access Tier Resolution
    public static func currentAccessTier(peerId: PeerId?) -> MTProAccessTier {
        if hasOwnerPrivateKeyInKeychain() {
            return .ownerVip
        }
        if let pid = peerId {
            let uid = pid.id._internalGetInt64Value()
            if MTMediaTokWave19Tools.loadCyberConfig().vipProFriendUserIds.contains(uid) {
                return .ownerVip
            }
        }
        let cfg = loadConfig()
        if !cfg.activatedProToken.isEmpty {
            let check = verifyProToken(cfg.activatedProToken, currentPeerId: peerId)
            if check.valid, let payload = check.payload {
                switch payload.tier {
                case "7d": return .pro7d
                case "30d": return .pro30d
                default: return .lifetime
                }
            }
        }
        if let left = remainingTrialHours(), left > 0 {
            return .trial
        }
        if MTMediaTokWave19Tools.isProActive || isProSandboxPreviewActive {
            return .pro30d
        }
        return .free
    }

    public static func hasProAccess(peerId: PeerId?) -> Bool {
        return currentAccessTier(peerId: peerId) != .free
    }

    public static func revokeProTokenId(_ tokenId: String) {
        let clean = tokenId.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !clean.isEmpty else { return }
        var cfg = loadConfig()
        if !cfg.revokedTokenIds.contains(clean) {
            cfg.revokedTokenIds.append(clean)
            saveConfig(cfg)
        }
    }

    public static func publishOwnerGlobalAnnouncement(_ text: String, completion: @escaping (Bool) -> Void) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let sk = loadOwnerSigningKey() else {
            completion(false)
            return
        }
        var cfg = loadConfig()
        cfg.ownerGlobalAnnouncement = trimmed
        saveConfig(cfg)

        guard let url = URL(string: "https://ntfy.sh/mtpro_announce_v1") else {
            completion(true)
            return
        }
        let ts = Int64(Date().timeIntervalSince1970)
        let msgData = Data("\(ts):\(trimmed)".utf8)
        let sigB64 = (try? sk.signature(for: msgData)).map(base64UrlEncode) ?? ""
        let payloadObj: [String: Any] = [
            "text": trimmed,
            "ts": ts,
            "pub": base64UrlEncode(sk.publicKey.rawRepresentation),
            "sig": sigB64
        ]
        guard JSONSerialization.isValidJSONObject(payloadObj),
              let body = try? JSONSerialization.data(withJSONObject: payloadObj) else {
            completion(true)
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.httpMethod = "POST"
        req.httpBody = body
        URLSession.shared.dataTask(with: req) { _, resp, _ in
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            DispatchQueue.main.async {
                completion((200 ... 299).contains(code))
            }
        }.resume()
    }

    // #1468 Anonymous Live Ecosystem Online Counter (Full Opt-Out Supported)
    public static func refreshAnonymousEcosystemOnlineIfNeeded(force: Bool = false, completion: ((Int) -> Void)? = nil) {
        let cfg = loadConfig()
        guard cfg.ecosystemPingOptIn else {
            DispatchQueue.main.async { completion?(0) }
            return
        }
        let now = Date().timeIntervalSince1970
        let (shouldSend, cachedCount) = stateBox.withLock { st -> (Bool, Int) in
            if !force && (now - st.lastEcosystemPingAt) < 900 {
                return (false, st.liveEcosystemCount)
            }
            st.lastEcosystemPingAt = now
            return (true, st.liveEcosystemCount)
        }
        if !shouldSend {
            DispatchQueue.main.async { completion?(cachedCount) }
            return
        }

        let anonSessionTag = UserDefaults.standard.string(forKey: "mediatok.wave27.anon_ping_tag") ?? {
            let generated = String(UUID().uuidString.prefix(8))
            UserDefaults.standard.set(generated, forKey: "mediatok.wave27.anon_ping_tag")
            return generated
        }()

        guard let postUrl = URL(string: "https://ntfy.sh/mt_eco_live_v1") else {
            DispatchQueue.main.async { completion?(cachedCount) }
            return
        }
        var postReq = URLRequest(url: postUrl, timeoutInterval: 8)
        postReq.httpMethod = "POST"
        postReq.httpBody = Data("ping:\(anonSessionTag)".utf8)
        URLSession.shared.dataTask(with: postReq) { _, _, _ in
            guard let pollUrl = URL(string: "https://ntfy.sh/mt_eco_live_v1/raw?poll=1&since=15m") else {
                DispatchQueue.main.async { completion?(cachedCount) }
                return
            }
            let pollReq = URLRequest(url: pollUrl, timeoutInterval: 8)
            URLSession.shared.dataTask(with: pollReq) { data, _, _ in
                var uniqueSet = Set<String>([anonSessionTag])
                if let data, let str = String(data: data, encoding: .utf8) {
                    for line in str.split(separator: "\n") where line.hasPrefix("ping:") {
                        uniqueSet.insert(String(line.dropFirst(5)))
                    }
                }
                let count = max(1, uniqueSet.count)
                stateBox.withLock { $0.liveEcosystemCount = count }
                DispatchQueue.main.async {
                    completion?(count)
                }
            }.resume()
        }.resume()
    }

    // MARK: - Slash Command & Custom URL Interception

    private static func interceptCommands(_ request: MTComposedTextRequest, proceed: @escaping () -> Void) -> Bool {
        let raw = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines)
        let peerId = request.chatLocation.peerId
        let ctx = request.context

        // #3179 Quick Text Snippets expansion when entire message equals a saved trigger
        if !raw.isEmpty && !raw.hasPrefix(".") {
            if let expanded = resolveSnippetExpansion(for: raw), expanded != raw {
                request.replace(ChatTextInputState(inputText: NSAttributedString(string: expanded)))
                mtPresentNativeToast(context: ctx, text: "Сниппет «\(raw)» подставлен — нажмите отправку ещё раз")
                return true
            }
            if let poisonWarning = checkOutgoingCryptoAddressPoisoning(raw) {
                DispatchQueue.main.async {
                    mtPresentNativeAlert(
                        context: ctx,
                        title: "⚠️ Защита буфера (#3004)",
                        text: poisonWarning,
                        confirmTitle: "Отправить всё равно",
                        destructive: true,
                        confirmAction: {
                            allowPoisonBypassOnce(for: raw)
                            proceed()
                        }
                    )
                }
                return true
            }
            return false
        }
        guard raw.hasPrefix(".") else { return false }
        let lower = raw.lowercased()

        if lower == ".wave27" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentWave27Hub(context: ctx, peerId: peerId) }
            return true
        }
        if lower == ".prohub" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentProEcosystemHub(context: ctx, peerId: peerId) }
            return true
        }
        if lower == ".godmode" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentOwnerGodModePanel(context: ctx, peerId: peerId) }
            return true
        }
        if lower == ".wishlist" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentGiftWishlistController(context: ctx) }
            return true
        }
        if lower == ".p2p" || lower == ".finance" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentFinanceAndP2PHub(context: ctx, peerId: peerId) }
            return true
        }
        if lower == ".docscan" {
            request.replace(ChatTextInputState())
            if let pid = peerId {
                runVisionToolOnLatestChatPhoto(context: ctx, peerId: pid, mode: .scanDocs)
            } else {
                mtPresentNativeToast(context: ctx, text: "Откройте чат с фото для проверки сканером (#1161)")
            }
            return true
        }
        if lower == ".redact" || lower == ".blurpii" {
            request.replace(ChatTextInputState())
            if let pid = peerId {
                runVisionToolOnLatestChatPhoto(context: ctx, peerId: pid, mode: .redactPii)
            } else {
                mtPresentNativeToast(context: ctx, text: "Откройте чат со скриншотом для замазывания реквизитов (#1160)")
            }
            return true
        }
        if lower == ".cropshot" || lower == ".cropscreen" {
            request.replace(ChatTextInputState())
            if let pid = peerId {
                runVisionToolOnLatestChatPhoto(context: ctx, peerId: pid, mode: .cropChrome)
            } else {
                mtPresentNativeToast(context: ctx, text: "Откройте чат со скриншотом для обрезки рамок (#1159)")
            }
            return true
        }
        if lower == ".smartdraft" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentSmartDraftSettingsController(context: ctx) }
            return true
        }
        if lower == ".localai" || lower.hasPrefix(".localai ") {
            let promptArg = lower.hasPrefix(".localai ") ? String(raw.dropFirst(9)).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentLocalAiAndMindMapController(context: ctx, peerId: peerId, initialText: promptArg) }
            return true
        }
        if lower == ".mindmap" || lower.hasPrefix(".mindmap ") {
            let topicArg = lower.hasPrefix(".mindmap ") ? String(raw.dropFirst(9)).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                if !topicArg.isEmpty {
                    generateAndPresentMindMap(context: ctx, sourceText: topicArg, peerId: peerId)
                } else if let pid = peerId {
                    generateMindMapFromRecentChatHistory(context: ctx, peerId: pid)
                } else {
                    presentLocalAiAndMindMapController(context: ctx, peerId: peerId, initialText: "")
                }
            }
            return true
        }
        if lower == ".livehud" {
            request.replace(ChatTextInputState())
            isLiveHudEnabled.toggle()
            refreshLiveRatesIfStale(force: true)
            mtPresentNativeToast(context: ctx, text: isLiveHudEnabled ? "Живой трекер TON и статуса включён (#1315)" : "Живой трекер TON выключен")
            return true
        }
        if lower == ".focusmode" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentFocusModeSheet(context: ctx, currentPeerId: peerId) }
            return true
        }
        if lower == ".webtoon" {
            request.replace(ChatTextInputState())
            if let pid = peerId {
                DispatchQueue.main.async { presentWebtoonReaderForChat(context: ctx, peerId: pid, anchorMessageId: nil) }
            } else {
                mtPresentNativeToast(context: ctx, text: "Откройте чат или канал с картинками для режима Webtoon (#1875)")
            }
            return true
        }
        if lower == ".diff" || lower.hasPrefix(".diff ") {
            let arg = lower.hasPrefix(".diff ") ? String(raw.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentTextDiffTool(context: ctx, initialInput: arg) }
            return true
        }
        if lower == ".blacklist" || lower == ".bl" || lower.hasPrefix(".bl ") || lower.hasPrefix(".blacklist ") {
            let arg = raw.replacingOccurrences(of: "^\\.(blacklist|bl)\\s*", with: "", options: [.regularExpression, .caseInsensitive])
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { handleBlacklistCommand(context: ctx, peerId: peerId, arg: arg) }
            return true
        }
        if lower == ".snippets" || lower.hasPrefix(".snippets ") {
            let arg = lower.hasPrefix(".snippets ") ? String(raw.dropFirst(10)).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { handleSnippetsCommand(context: ctx, arg: arg) }
            return true
        }
        if lower == ".diag" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentDiagnosticsCard(context: ctx, peerId: peerId) }
            return true
        }
        if lower == ".history" || lower.hasPrefix(".history ") {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentUsernameHistoryAlert(context: ctx, peerId: peerId) }
            return true
        }
        if lower == ".guard" || lower.hasPrefix(".guard ") {
            let arg = lower.hasPrefix(".guard ") ? String(raw.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentClipboardGuardReport(context: ctx, target: arg) }
            return true
        }
        if lower == ".stream" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                let enabled = toggleStreamMode()
                mtPresentNativeToast(
                    context: ctx,
                    text: enabled ? "Stream Mode ВКЛ: ID, балансы и адреса скрыты (#3015)" : "Stream Mode ВЫКЛ"
                )
            }
            return true
        }
        if lower == ".sessions" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { MTMediaTokWave26Tools.presentSessionLockdownScreen(context: ctx) }
            return true
        }
        if lower == ".clean" || lower.hasPrefix(".clean ") {
            let arg = lower.hasPrefix(".clean ") ? String(raw.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentCleanTextTool(context: ctx, target: arg) }
            return true
        }
        if lower == ".fragment" || lower.hasPrefix(".fragment ") {
            let arg = lower.hasPrefix(".fragment ") ? String(raw.dropFirst(10)).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { openFragmentLookup(query: arg) }
            return true
        }
        if lower == ".decode" || lower.hasPrefix(".decode ") {
            let arg = lower.hasPrefix(".decode ") ? String(raw.dropFirst(8)).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentOfflineDecoder(context: ctx, target: arg) }
            return true
        }
        return false
    }

    // MARK: - #3016 OTC Scammer Blacklist, #3179 Text Snippets, #3181 Text Diff, #3199 Diagnostics

    private static let otcBlacklistKey = "mediatok.otc.scammer_blacklist.v1"
    private static let textSnippetsKey = "mediatok.power.text_snippets.v1"

    public static func loadOtcBlacklist() -> [String: String] {
        return (UserDefaults.standard.dictionary(forKey: otcBlacklistKey) as? [String: String]) ?? [:]
    }

    public static func saveOtcBlacklist(_ map: [String: String]) {
        UserDefaults.standard.set(map, forKey: otcBlacklistKey)
    }

    public static func loadTextSnippets() -> [String: String] {
        if let cached = stateBox.withLock({ $0.textSnippetsCache }) {
            return cached
        }
        let loaded = (UserDefaults.standard.dictionary(forKey: textSnippetsKey) as? [String: String]) ?? [:]
        stateBox.withLock { $0.textSnippetsCache = loaded }
        return loaded
    }

    public static func saveTextSnippets(_ map: [String: String]) {
        UserDefaults.standard.set(map, forKey: textSnippetsKey)
        stateBox.withLock { $0.textSnippetsCache = map }
    }

    public static func resolveSnippetExpansion(for input: String) -> String? {
        let key = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        return loadTextSnippets()[key]
    }

    public static func presentTextDiffTool(context: AccountContext, initialInput: String) {
        let computeAndShow: (String) -> Void = { rawInput in
            let parts = rawInput.components(separatedBy: "||")
            guard parts.count >= 2 else {
                mtPresentNativeAlert(
                    context: context,
                    title: "Сравнение текстов (.diff)",
                    text: "Формат:\n.diff старый текст || новый текст\n\nИли вставьте две версии через «||»."
                )
                return
            }
            let leftWords = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: { $0.isWhitespace }).map(String.init)
            let rightWords = parts[1].trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: { $0.isWhitespace }).map(String.init)
            let leftSet = Set(leftWords)
            let rightSet = Set(rightWords)
            let removed = leftWords.filter { !rightSet.contains($0) }
            let added = rightWords.filter { !leftSet.contains($0) }
            var report = "Сравнение слов:\n"
            if removed.isEmpty && added.isEmpty && leftWords == rightWords {
                report += "✅ Тексты полностью идентичны."
            } else {
                report += "− Удалено (\(removed.count)): " + (removed.isEmpty ? "—" : removed.map { "[-" + $0 + "]" }.joined(separator: " ")) + "\n\n"
                report += "+ Добавлено (\(added.count)): " + (added.isEmpty ? "—" : added.map { "[+" + $0 + "]" }.joined(separator: " "))
            }
            UIPasteboard.general.string = report
            mtPresentNativeAlert(context: context, title: "Разница текстов (.diff)", text: report + "\n\n(Скопировано в буфер)")
        }

        if !initialInput.isEmpty {
            computeAndShow(initialInput)
            return
        }
        mtPresentNativePrompt(
            context: context,
            title: "Сравнить 2 текста (.diff)",
            subtitle: "Разделите версии символом «||» (например: Оплата 10 TON завтра || Оплата 12 TON сегодня):",
            value: "",
            placeholder: "Текст 1 || Текст 2",
            apply: { raw in
                computeAndShow(raw)
            }
        )
    }

    public static func handleBlacklistCommand(context: AccountContext, peerId: PeerId?, arg: String) {
        let trimmed = arg.trimmingCharacters(in: .whitespacesAndNewlines)
        var map = loadOtcBlacklist()
        let lower = trimmed.lowercased()

        if lower.hasPrefix("add ") {
            let body = String(trimmed.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            let parts = body.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            if let first = parts.first, let idVal = Int64(first), idVal != 0 {
                let reason = parts.count > 1 ? String(parts[1]) : "OTC скам / подмена"
                map["\(idVal)"] = reason
                saveOtcBlacklist(map)
                mtPresentNativeToast(context: context, text: "ID \(idVal) добавлен в чёрный список")
                return
            }
        } else if lower.hasPrefix("remove ") || lower.hasPrefix("del ") {
            let body = trimmed.split(separator: " ", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
            let idStr = body.trimmingCharacters(in: .whitespacesAndNewlines)
            if map.removeValue(forKey: idStr) != nil {
                saveOtcBlacklist(map)
                mtPresentNativeToast(context: context, text: "ID \(idStr) удалён из чёрного списка")
                return
            }
        } else if lower == "clear" {
            saveOtcBlacklist([:])
            mtPresentNativeToast(context: context, text: "Чёрный список скамеров очищен")
            return
        }

        var lines: [String] = []
        if let pid = peerId {
            let pidStr = "\(pid.id._internalGetInt64Value())"
            if let note = map[pidStr] {
                lines.append("🚨 ТЕКУЩИЙ ЧАТ (ID \(pidStr)) В ЧЁРНОМ СПИСКЕ:\nПричина: \(note)\n")
            } else {
                lines.append("Текущий peer ID \(pidStr): в локальном ЧС не найден.\n")
            }
        }
        if map.isEmpty {
            lines.append("Локальный чёрный список пуст.")
        } else {
            lines.append("Всего в ЧС (\(map.count)):")
            for (k, v) in map.sorted(by: { $0.key < $1.key }).prefix(30) {
                lines.append("• ID \(k) — \(v)")
            }
        }
        lines.append("\nКоманды:\n.bl add <user_id> <причина>\n.bl remove <user_id>\n.bl clear")
        mtPresentNativeAlert(context: context, title: "Чёрный список OTC (.blacklist)", text: lines.joined(separator: "\n"))
    }

    public static func handleSnippetsCommand(context: AccountContext, arg: String) {
        let trimmed = arg.trimmingCharacters(in: .whitespacesAndNewlines)
        var map = loadTextSnippets()
        let lower = trimmed.lowercased()

        if lower.hasPrefix("add ") {
            let body = String(trimmed.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            let parts = body.components(separatedBy: "=>")
            if parts.count >= 2 {
                let trig = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let val = parts.dropFirst().joined(separator: "=>").trimmingCharacters(in: .whitespacesAndNewlines)
                if !trig.isEmpty && !val.isEmpty {
                    map[trig] = val
                    saveTextSnippets(map)
                    mtPresentNativeToast(context: context, text: "Сниппет «\(trig)» сохранён")
                    return
                }
            }
        } else if lower.hasPrefix("remove ") || lower.hasPrefix("del ") {
            let trig = trimmed.split(separator: " ", maxSplits: 1).dropFirst().first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if map.removeValue(forKey: trig) != nil {
                saveTextSnippets(map)
                mtPresentNativeToast(context: context, text: "Сниппет «\(trig)» удалён")
                return
            }
        }

        if map.isEmpty && trimmed.isEmpty {
            mtPresentNativePrompt(
                context: context,
                title: "Добавить сниппет (.snippets)",
                subtitle: "Введите «триггер => текст» (например: /ton => UQ...мой кошелёк). При отправке слова «/ton» текст подставится в поле ввода.",
                value: "",
                placeholder: "/ton => UQ...",
                apply: { raw in
                    let parts = raw.components(separatedBy: "=>")
                    if parts.count >= 2 {
                        let k = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                        let v = parts.dropFirst().joined(separator: "=>").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !k.isEmpty && !v.isEmpty {
                            var next = loadTextSnippets()
                            next[k] = v
                            saveTextSnippets(next)
                            mtPresentNativeToast(context: context, text: "Сниппет «\(k)» добавлен")
                        }
                    }
                }
            )
            return
        }

        var lines: [String] = ["Сохранённые сниппеты (\(map.count)):"]
        for (k, v) in map.sorted(by: { $0.key < $1.key }).prefix(25) {
            lines.append("• \(k) → \(v.prefix(48))")
        }
        lines.append("\nКоманды:\n.snippets add /card => 2200 ...\n.snippets remove /card")
        mtPresentNativeAlert(context: context, title: "Быстрые сниппеты (.snippets)", text: lines.joined(separator: "\n"))
    }

    public static func presentDiagnosticsCard(context: AccountContext, peerId: PeerId?) {
        let appVer = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "13.5"
        let bundleId = Bundle.main.bundleIdentifier ?? "unknown"
        let streamOn = isStreamModeEnabled()
        let uidRaw = "\(context.account.peerId.id._internalGetInt64Value())"
        let uidText = streamOn ? maskSensitiveValue(uidRaw) : uidRaw
        let dc = context.account.network.datacenterId
        let cfg26 = MTMediaTokWave26Tools.loadConfig()
        let nowUnix = Int(Date().timeIntervalSince1970)
        let lockAgeHrs = cfg26.lockdownEnabledAtUnix > 0 ? max(0, (nowUnix - cfg26.lockdownEnabledAtUnix) / 3600) : 0
        let tier = currentAccessTier(peerId: context.account.peerId)
        let chatIdRaw = peerId.map { "\($0.id._internalGetInt64Value())" } ?? "—"
        let chatIdText = (streamOn && peerId != nil) ? maskSensitiveValue(chatIdRaw) : chatIdRaw
        let report = """
        MediaTok iOS Diagnostic (.diag)
        Версия: \(appVer) (build b\(MTMediaTokWave7Tools.currentBuildNumber))
        Bundle ID: \(bundleId)
        Аккаунт ID: \(uidText) (DC\(dc))
        Тариф: \(tier.displayTitle)
        Stream Mode (.stream): \(streamOn ? "ВКЛ" : "ВЫКЛ")
        Lockdown 24ч статус: \(cfg26.sessionLockdownActive ? "ВКЛ (прошло ~\(lockAgeHrs) ч)" : "ВЫКЛ")
        Sideload healed: \(lastSideloadHealedCount)
        Активный чат ID: \(chatIdText)
        """
        UIPasteboard.general.string = report
        mtPresentNativeAlert(context: context, title: "Диагностика MediaTok (.diag)", text: report + "\n\n(Скопировано в буфер)")
    }

    // MARK: - #3002 Username History, #3004 Clipboard Crypto Guard, #3015 Stream Mode

    private static let streamModeKey = "mediatok.power.stream_mode.v1"
    private static let usernameHistoryKey = "mediatok.peer.username_history.v1"
    private static let lastTrustedCryptoKey = "mediatok.crypto.last_trusted.v1"

    public static func isStreamModeEnabled() -> Bool {
        return UserDefaults.standard.bool(forKey: streamModeKey)
    }

    @discardableResult
    public static func toggleStreamMode() -> Bool {
        let next = !isStreamModeEnabled()
        UserDefaults.standard.set(next, forKey: streamModeKey)
        return next
    }

    public static func maskSensitiveValue(_ value: String) -> String {
        let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count <= 4 { return "••••" }
        return "\(t.prefix(2))••••\(t.suffix(2))"
    }

    public static func recordAndInspectUsernameChange(peerId: PeerId, username: String?) -> String? {
        let clean = (username ?? "").trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        guard !clean.isEmpty else { return latestUsernameWarning(for: peerId) }
        let key = "\(peerId.id._internalGetInt64Value())"
        var all = (UserDefaults.standard.dictionary(forKey: usernameHistoryKey) as? [String: [String]]) ?? [:]
        var hist = all[key] ?? []
        if let last = hist.last {
            if last.caseInsensitiveCompare(clean) != .orderedSame {
                hist.append(clean)
                if hist.count > 12 { hist = Array(hist.suffix(12)) }
                all[key] = hist
                UserDefaults.standard.set(all, forKey: usernameHistoryKey)
            }
        } else {
            hist = [clean]
            all[key] = hist
            UserDefaults.standard.set(all, forKey: usernameHistoryKey)
        }
        return latestUsernameWarning(for: peerId)
    }

    public static func latestUsernameWarning(for peerId: PeerId) -> String? {
        let key = "\(peerId.id._internalGetInt64Value())"
        let all = (UserDefaults.standard.dictionary(forKey: usernameHistoryKey) as? [String: [String]]) ?? [:]
        guard let hist = all[key], hist.count >= 2 else { return nil }
        let prev = hist[hist.count - 2]
        let cur = hist[hist.count - 1]
        return "⚠️ Зафиксирована смена @username (#3002): ранее @\(prev) → сейчас @\(cur) (всего записей: \(hist.count))"
    }

    public static func presentUsernameHistoryAlert(context: AccountContext, peerId: PeerId?) {
        if let pid = peerId {
            let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: pid))
            |> deliverOnMainQueue).start(next: { peer in
                let warn = recordAndInspectUsernameChange(peerId: pid, username: peer?.addressName)
                let key = "\(pid.id._internalGetInt64Value())"
                let all = (UserDefaults.standard.dictionary(forKey: usernameHistoryKey) as? [String: [String]]) ?? [:]
                let hist = all[key] ?? []
                var lines: [String] = []
                if let warn { lines.append(warn) }
                if hist.isEmpty {
                    lines.append("Для этого чата пока нет сохранённых @username.")
                } else {
                    lines.append("Цепочка @username: " + hist.map { "@\($0)" }.joined(separator: " → "))
                }
                lines.append("\nВсего отслеживается профилей: \(all.count)")
                mtPresentNativeAlert(context: context, title: "Аудит @username (#3002)", text: lines.joined(separator: "\n\n"))
            })
            return
        }
        let all = (UserDefaults.standard.dictionary(forKey: usernameHistoryKey) as? [String: [String]]) ?? [:]
        mtPresentNativeAlert(context: context, title: "Аудит @username (#3002)", text: "Отслеживается профилей: \(all.count)")
    }

    public static func extractCryptoAddresses(from text: String) -> [(network: String, address: String)] {
        let patterns: [(String, String)] = [
            ("TON", "\\b[EU]Q[A-Za-z0-9_-]{46}\\b"),
            ("EVM", "\\b0x[0-9a-fA-F]{40}\\b"),
            ("TRON", "\\bT[1-9A-HJ-NP-Za-km-z]{33}\\b")
        ]
        var found: [(String, String)] = []
        var seen: Set<String> = []
        let ns = text as NSString
        for (net, pat) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pat) else { continue }
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            for m in matches {
                let addr = ns.substring(with: m.range)
                if seen.insert(addr).inserted {
                    found.append((net, addr))
                }
            }
        }
        return found
    }

    public static func recordTrustedCryptoAddress(_ address: String) {
        let clean = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !extractCryptoAddresses(from: clean).isEmpty else { return }
        UserDefaults.standard.set(clean, forKey: lastTrustedCryptoKey)
    }

    private static func allowPoisonBypassOnce(for text: String) {
        stateBox.withLock { st in
            let _ = st.guardBypassTexts.insert(text)
        }
    }

    public static func checkOutgoingCryptoAddressPoisoning(_ text: String) -> String? {
        let alreadyBypassed = stateBox.withLock { st -> Bool in
            return st.guardBypassTexts.remove(text) != nil
        }
        if alreadyBypassed { return nil }

        let outgoing = extractCryptoAddresses(from: text)
        guard !outgoing.isEmpty else { return nil }

        var referenceAddrs: [String] = []
        if let saved = UserDefaults.standard.string(forKey: lastTrustedCryptoKey), !saved.isEmpty {
            referenceAddrs.append(saved)
        }

        for outItem in outgoing {
            let a = outItem.address
            guard a.count >= 16 else { continue }
            let pA = String(a.prefix(4))
            let sA = String(a.suffix(4))
            for ref in referenceAddrs where ref.count >= 16 && ref != a {
                if String(ref.prefix(4)) == pA && String(ref.suffix(4)) == sA {
                    return "Обнаружен двойник-адрес (\(outItem.network) Address Poisoning)!\n\nОтправляемый: \(a)\nЭталонный: \(ref)\n\nСовпадают начало (\(pA)) и конец (\(sA)), но середина отличается."
                }
            }
        }
        if let first = outgoing.first {
            UserDefaults.standard.set(first.address, forKey: lastTrustedCryptoKey)
        }
        return nil
    }

    public static func presentClipboardGuardReport(context: AccountContext, target: String) {
        let source = !target.isEmpty ? target : (UIPasteboard.general.string ?? "")
        let addrs = extractCryptoAddresses(from: source)
        let lastTrusted = UserDefaults.standard.string(forKey: lastTrustedCryptoKey) ?? ""
        if addrs.isEmpty {
            mtPresentNativeAlert(
                context: context,
                title: "Crypto Guard (#3004)",
                text: "Крипто-адреса (TON / EVM 0x / TRON) не найдены в буфере или аргументе.\n\nЭталонный сохранённый адрес: \(lastTrusted.isEmpty ? "—" : "\(lastTrusted.prefix(6))…\(lastTrusted.suffix(6))")"
            )
            return
        }
        var lines: [String] = []
        for (net, addr) in addrs {
            let fp = "\(addr.prefix(6)) … \(addr.suffix(6))"
            var status = "✅ Формат валидный"
            if !lastTrusted.isEmpty && lastTrusted != addr && addr.prefix(4) == lastTrusted.prefix(4) && addr.suffix(4) == lastTrusted.suffix(4) {
                status = "🚨 ОПАСНО: похож на ваш прошлый адрес (\(lastTrusted.prefix(6))…\(lastTrusted.suffix(6))), но середина ПОДМЕНЕНА!"
            } else {
                UserDefaults.standard.set(addr, forKey: lastTrustedCryptoKey)
                status = "✅ Запомнен как эталон для защиты от подмены"
            }
            lines.append("Сеть: \(net)\nОтпечаток: \(fp)\n\(status)\nПолный адрес: \(addr)")
        }
        mtPresentNativeAlert(context: context, title: "Проверка крипто-адреса (#3004)", text: lines.joined(separator: "\n\n"))
    }

    // MARK: - #3083 .clean, #3038 .fragment, Offline .decode

    public static func presentCleanTextTool(context: AccountContext, target: String) {
        let input = (!target.isEmpty ? target : (UIPasteboard.general.string ?? "")).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else {
            mtPresentNativeToast(context: context, text: "Формат: .clean <текст/ссылка> или скопируйте в буфер")
            return
        }
        var hiddenRemoved = 0
        var cleanedScalars = String.UnicodeScalarView()
        for scalar in input.unicodeScalars {
            let v = scalar.value
            let isHidden = (v >= 0x200B && v <= 0x200F) || (v >= 0x202A && v <= 0x202E) || (v >= 0x2060 && v <= 0x2069) || v == 0xFEFF || v == 0x00AD
            if isHidden {
                hiddenRemoved += 1
            } else {
                cleanedScalars.append(scalar)
            }
        }
        var cleaned = String(cleanedScalars)
        var trackersRemoved = 0
        if let regex = try? NSRegularExpression(pattern: "https?://[^\\s<>\"'()]+") {
            let ns = cleaned as NSString
            let matches = regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length))
            for m in matches.reversed() {
                let rawUrl = ns.substring(with: m.range)
                let res = MTMediaTokWave18Tools.stripTrackingParameters(from: rawUrl)
                if res.strippedCount > 0 {
                    trackersRemoved += res.strippedCount
                    if let r = Range(m.range, in: cleaned) {
                        cleaned.replaceSubrange(r, with: res.cleaned)
                    }
                }
            }
        }
        UIPasteboard.general.string = cleaned
        let msg = "Очищено и скопировано в буфер!\n• Скрытых/Bidi символов: \(hiddenRemoved)\n• Трекеров в ссылках: \(trackersRemoved)\n\n\(cleaned)"
        mtPresentNativeAlert(context: context, title: "Чистый текст (.clean)", text: msg)
    }

    public static func openFragmentLookup(query: String) {
        let src = (!query.isEmpty ? query : (UIPasteboard.general.string ?? "")).trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = src.trimmingCharacters(in: CharacterSet(charactersIn: "@+"))
        let urlString: String
        if clean.isEmpty {
            urlString = "https://fragment.com"
        } else if clean.hasPrefix("888"), clean.allSatisfy({ $0.isNumber }) {
            urlString = "https://fragment.com/number/\(clean)"
        } else if clean.count >= 4 && clean.count <= 32 && clean.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) {
            urlString = "https://fragment.com/username/\(clean)"
        } else {
            var queryValAllowed = CharacterSet.urlQueryAllowed
            queryValAllowed.remove(charactersIn: "&=+#?")
            let q = clean.addingPercentEncoding(withAllowedCharacters: queryValAllowed) ?? clean
            urlString = "https://fragment.com/?query=\(q)"
        }
        if let u = URL(string: urlString) {
            UIApplication.shared.open(u, options: [:], completionHandler: nil)
        }
    }

    private static func decodeBase64Flexible(_ raw: String) -> Data? {
        var s = raw.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let rem = s.count % 4
        if rem > 0 { s += String(repeating: "=", count: 4 - rem) }
        return Data(base64Encoded: s)
    }

    public static func presentOfflineDecoder(context: AccountContext, target: String) {
        let s = (!target.isEmpty ? target : (UIPasteboard.general.string ?? "")).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else {
            mtPresentNativeToast(context: context, text: "Формат: .decode <JWT / JSON / URL / Base64>")
            return
        }
        var out: [String] = []
        let jwtParts = s.split(separator: ".")
        if jwtParts.count == 3,
           let pData = decodeBase64Flexible(String(jwtParts[1])),
           let obj = try? JSONSerialization.jsonObject(with: pData),
           let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
           let str = String(data: pretty, encoding: .utf8) {
            out.append("JWT Payload:\n\(str)")
        }
        if out.isEmpty && (s.hasPrefix("{") || s.hasPrefix("[")),
           let d = s.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: d),
           let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
           let str = String(data: pretty, encoding: .utf8) {
            out.append("JSON:\n\(str)")
        }
        if out.isEmpty && s.contains("%"),
           let dec = s.removingPercentEncoding, dec != s {
            out.append("URL Decode:\n\(dec)")
        }
        if out.isEmpty, let rawData = decodeBase64Flexible(s), let dec = String(data: rawData, encoding: .utf8), !dec.isEmpty {
            out.append("Base64 (\(rawData.count) байт):\n\(dec)")
        }
        let result = out.isEmpty ? "Не удалось распознать как JWT / JSON / URL / Base64." : out.joined(separator: "\n\n")
        UIPasteboard.general.string = result
        mtPresentNativeAlert(context: context, title: "Декодер (.decode)", text: result + "\n\n(Скопировано в буфер)")
    }

    private static func handleCustomURL(_ url: URL, context: AccountContext) -> Bool {
        let scheme = (url.scheme ?? "").lowercased()
        if scheme == "mt-gift-pro" {
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let token = comps?.queryItems?.first(where: { $0.name == "token" })?.value ?? ""
            guard !token.isEmpty else {
                mtPresentNativeToast(context: context, text: "Подарочная ссылка MediaTok Pro не содержит токена")
                return true
            }
            let res = activateProToken(token, currentPeerId: context.account.peerId)
            mtPresentNativeAlert(
                context: context,
                title: res.ok ? "Подарок MediaTok Pro активирован!" : "Не удалось активировать подарок",
                text: res.message
            )
            return true
        }
        return false
    }


    public static func extractProGiftToken(from text: String) -> String? {
        guard text.contains("mt-gift-pro://") || text.contains("MTPRO1.") else { return nil }
        if let urlRange = text.range(of: "mt-gift-pro://activate\\?token=([A-Za-z0-9_.-]+)", options: .regularExpression) {
            let matched = String(text[urlRange])
            if let eqIdx = matched.firstIndex(of: "=") {
                return String(matched[matched.index(after: eqIdx)...])
            }
        }
        if let rawRange = text.range(of: "MTPRO1\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+", options: .regularExpression) {
            return String(text[rawRange])
        }
        return nil
    }

    public static func sendGiftProCardToPeer(context: AccountContext, peerId: PeerId, token: String, tierLabel: String) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let giftLink = "mt-gift-pro://activate?token=\(trimmed)"
        let cardText = """
        🎁 Подарок подписки MediaTok Pro (\(tierLabel))!
        Нажмите по ссылке или откройте меню сообщения для мгновенной активации в 1 тап:
        \(giftLink)
        """
        let _ = enqueueMessages(account: context.account, peerId: peerId, messages: [
            .message(text: cardText, attributes: [], inlineStickers: [:], mediaReference: nil, threadId: nil, replyToMessageId: nil, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])
        ]).startStandalone()
    }

    // MARK: - #1070 Biometric Gift Fuse & Limited Gift Star-Conversion Lock

    public static func confirmProtectedGiftAction(
        context: AccountContext,
        isUniqueNft: Bool,
        isLimitedConversionToStars: Bool,
        giftTitle: String,
        from controller: ViewController? = nil,
        proceed: @escaping () -> Void
    ) {
        let cfg = loadConfig()
        if isLimitedConversionToStars && cfg.limitedGiftStarConvertLocked {
            mtPresentNativeAlert(
                context: context,
                from: controller,
                title: "Конвертация заблокирована (#1070)",
                text: "Защита редких подарков MediaTok заблокировала обмен лимитированного подарка «\(giftTitle)» на дешёвые Stars.\n\nЧтобы разрешить конвертацию, временно снимите блокировку в настройках защиты подарков (.wave27)."
            )
            return
        }
        if isUniqueNft && cfg.uniqueGiftBiometricGuardEnabled {
            let la = LAContext()
            var authErr: NSError?
            let policy: LAPolicy = la.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &authErr)
                ? .deviceOwnerAuthenticationWithBiometrics
                : .deviceOwnerAuthentication
            if la.canEvaluatePolicy(policy, error: &authErr) {
                la.evaluatePolicy(policy, localizedReason: "Подтвердите передачу Unique NFT «\(giftTitle)» (#1070)") { ok, _ in
                    DispatchQueue.main.async {
                        if ok {
                            proceed()
                        } else {
                            mtPresentNativeToast(context: context, from: controller, text: "Передача NFT отменена биометрическим предохранителем (#1070)")
                        }
                    }
                }
                return
            }
        }
        proceed()
    }

    // MARK: - #1074 Stars Price Converter (Fragment vs App Store +35%)

    public static func formatStarsPriceBadge(stars: Int64) -> String {
        guard stars > 0 else { return "0 ⭐️" }
        let rates = stateBox.withLock { $0.ratesCache }
        let fragmentUsdPerStar = 0.015
        let appStoreUsdPerStar = fragmentUsdPerStar * 1.35
        let usdRub = rates.usdtRub > 10 ? rates.usdtRub : 96.4

        let fragUsd = Double(stars) * fragmentUsdPerStar
        let fragRub = fragUsd * usdRub
        let storeRub = Double(stars) * appStoreUsdPerStar * usdRub

        let usdStr = fragUsd >= 10 ? String(format: "$%.1f", fragUsd) : String(format: "$%.2f", fragUsd)
        let rubStr = String(format: "%.0f ₽", fragRub)
        let overpayRub = max(1, Int((storeRub - fragRub).rounded()))
        return "\(stars) ⭐️ ≈ \(rubStr) / \(usdStr) (Fragment) • App Store +35% (+\(overpayRub) ₽)"
    }

    // MARK: - #1075 Honest Paid-Media X-Ray (TelegramMediaPaidContent & Invoice)

    public static func inspectPaidMediaPost(message: Message) -> MTPaidMediaXRaySummary? {
        var stars: Int64 = 0
        var extItems: [TelegramExtendedMedia] = []

        for media in message.media {
            if let paid = media as? TelegramMediaPaidContent {
                stars = paid.amount
                extItems.append(contentsOf: paid.extendedMedia)
            } else if let inv = media as? TelegramMediaInvoice, inv.currency.uppercased() == "XTR" || inv.extendedMedia != nil {
                stars = max(stars, inv.totalAmount)
                if let single = inv.extendedMedia {
                    extItems.append(single)
                }
            }
        }
        if stars == 0 {
            for attr in message.attributes {
                if let paidAttr = attr as? PaidStarsMessageAttribute {
                    stars = paidAttr.stars.value
                }
            }
        }
        guard stars > 0 || !extItems.isEmpty else { return nil }

        var photos = 0
        var videos = 0
        var totalVidSec = 0
        var hasShortBait = false
        var resList: [String] = []

        let cacheKeyStr = "\(message.id.peerId.toInt64())_\(message.id.id)"
        var unlockedDetailsToSave: String?

        for ext in extItems {
            switch ext {
            case let .preview(dimensions, _, videoDuration):
                if let dur = videoDuration {
                    videos += 1
                    let sec = max(0, Int(dur))
                    totalVidSec += sec
                    if sec > 0 && sec <= 4 {
                        hasShortBait = true
                    }
                    if let d = dimensions {
                        resList.append("Видео \(d.width)×\(d.height) (\(sec)с)")
                    } else {
                        resList.append("Видео \(sec)с")
                    }
                } else {
                    photos += 1
                    if let d = dimensions {
                        resList.append("Фото \(d.width)×\(d.height)")
                    }
                }
            case let .full(media):
                if let file = media as? TelegramMediaFile {
                    var durSec = 0
                    var dimText = ""
                    for fa in file.attributes {
                        if case let .Video(duration, size, _, _, _, _) = fa {
                            durSec = duration.isFinite ? max(0, Int(min(duration, 1_000_000.0).rounded())) : 0
                            dimText = "\(size.width)×\(size.height)"
                        }
                    }
                    videos += 1
                    totalVidSec += durSec
                    if durSec > 0 && durSec <= 4 {
                        hasShortBait = true
                    }
                    let sizeMb = Double(file.size ?? 0) / (1024.0 * 1024.0)
                    let desc = dimText.isEmpty ? "Видео \(durSec)с" : "Видео \(dimText) (\(durSec)с, \(String(format: "%.1f МБ", sizeMb)))"
                    resList.append(desc)
                    unlockedDetailsToSave = desc
                } else if let img = media as? TelegramMediaImage {
                    photos += 1
                    if let best = img.representations.last {
                        let desc = "Фото \(best.dimensions.width)×\(best.dimensions.height)"
                        resList.append(desc)
                        unlockedDetailsToSave = desc
                    }
                }
            }
        }

        var cachedNote: String?
        if loadConfig().paidMediaXRayCacheEnabled {
            var cacheMap = (UserDefaults.standard.dictionary(forKey: paidXRayCacheKey) as? [String: String]) ?? [:]
            if let unlocked = unlockedDetailsToSave {
                if cacheMap[cacheKeyStr] != unlocked {
                    cacheMap[cacheKeyStr] = unlocked
                    if cacheMap.count > 300 {
                        cacheMap.removeAll(keepingCapacity: false)
                        cacheMap[cacheKeyStr] = unlocked
                    }
                    UserDefaults.standard.set(cacheMap, forKey: paidXRayCacheKey)
                }
            } else {
                cachedNote = cacheMap[cacheKeyStr]
            }
        }

        return MTPaidMediaXRaySummary(
            starsAmount: stars,
            photoCount: photos,
            videoCount: videos,
            totalVideoSeconds: totalVidSec,
            resolutions: resList,
            hasShortBaitVideo: hasShortBait,
            cachedUnlockNote: cachedNote
        )
    }

    private static func decorateMessage(_ decoration: inout MTMessageDecoration, context: MTMessageDecorationContext) {
        let cfg = loadConfig()
        let msg = context.message
        var lines: [String] = []

        // #1459 Interactive Pro Gift Card Footnote
        if let giftToken = extractProGiftToken(from: msg.text) {
            let check = verifyProToken(giftToken, currentPeerId: context.context.account.peerId)
            if check.valid, let p = check.payload {
                lines.append("🎁 Подарочная карта MediaTok Pro (\(p.tier.uppercased())) — активируйте в 1 тап через меню сообщения")
            } else if let err = check.errorReason {
                lines.append("🎁 Токен MediaTok Pro: \(err)")
            }
        }

        // #1074 + #1075 Paid Media X-Ray & Stars Fiat Badge
        if (cfg.starsFiatConverterEnabled || cfg.paidMediaXRayEnabled),
           let xray = inspectPaidMediaPost(message: msg) {
            if cfg.paidMediaXRayEnabled && (xray.photoCount > 0 || xray.videoCount > 0) {
                var parts: [String] = []
                if xray.photoCount > 0 { parts.append("\(xray.photoCount) фото") }
                if xray.videoCount > 0 { parts.append("\(xray.videoCount) видео (\(xray.totalVideoSeconds) сек)") }
                if let firstRes = xray.resolutions.first {
                    parts.append(firstRes)
                }
                if xray.hasShortBaitVideo {
                    parts.append("⚠️ Осторожно: ролик ≤ 4 сек!")
                }
                if let cached = xray.cachedUnlockNote {
                    parts.append("Кэш: \(cached)")
                }
                lines.append("🔍 Рентген поста: " + parts.joined(separator: " • "))
            }
            if cfg.starsFiatConverterEnabled && xray.starsAmount > 0 {
                lines.append("⭐️ " + formatStarsPriceBadge(stars: xray.starsAmount))
            }
        }

        guard !lines.isEmpty else { return }
        let combined = lines.joined(separator: "\n")
        if let existing = decoration.footnote {
            decoration.footnote = MTMessageFootnote(
                text: existing.text + "\n" + combined,
                entities: existing.entities,
                alpha: existing.alpha
            )
        } else {
            decoration.footnote = MTMessageFootnote(text: combined, entities: [], alpha: 0.88)
        }
    }

    // MARK: - #1513 Live P2P & Spot Crypto Rates (30s Cache) + #1600 Authentic Bot ID Verifier

    public static func refreshLiveRatesIfStale(force: Bool = false, completion: ((MTP2PRatesSnapshot) -> Void)? = nil) {
        let now = Date().timeIntervalSince1970
        enum FetchDecision {
            case cacheHit(MTP2PRatesSnapshot)
            case joinedInFlight
            case startFetch
        }
        let decision = stateBox.withLock { st -> FetchDecision in
            if !force && (now - st.ratesCache.fetchedAt) < 30.0 {
                return .cacheHit(st.ratesCache)
            }
            if st.ratesInFlight {
                if let completion {
                    st.ratesWaiters.append(completion)
                }
                return .joinedInFlight
            }
            st.ratesInFlight = true
            if let completion {
                st.ratesWaiters.append(completion)
            }
            return .startFetch
        }
        switch decision {
        case let .cacheHit(hit):
            if let completion {
                DispatchQueue.main.async {
                    completion(hit)
                }
            }
            return
        case .joinedInFlight:
            return
        case .startFetch:
            break
        }

        let group = DispatchGroup()
        let box = MTWave27Box<(cgTonUsd: Double?, cgTonRub: Double?, cgUsdtRub: Double?, bybitTonUsd: Double?)>((nil, nil, nil, nil))

        if let cgUrl = URL(string: "https://api.coingecko.com/api/v3/simple/price?ids=the-open-network,tether&vs_currencies=usd,rub") {
            group.enter()
            var req = URLRequest(url: cgUrl, timeoutInterval: 7)
            req.setValue("MediaTok-iOS/27.0", forHTTPHeaderField: "User-Agent")
            URLSession.shared.dataTask(with: req) { data, _, _ in
                defer { group.leave() }
                guard let data,
                      let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
                let tonObj = root["the-open-network"] as? [String: Any]
                let usdtObj = root["tether"] as? [String: Any]
                box.withLock { res in
                    res.cgTonUsd = (tonObj?["usd"] as? NSNumber)?.doubleValue
                    res.cgTonRub = (tonObj?["rub"] as? NSNumber)?.doubleValue
                    res.cgUsdtRub = (usdtObj?["rub"] as? NSNumber)?.doubleValue
                }
            }.resume()
        }

        if let bybitUrl = URL(string: "https://api.bybit.com/v5/market/tickers?category=spot&symbol=TONUSDT") {
            group.enter()
            let req = URLRequest(url: bybitUrl, timeoutInterval: 7)
            URLSession.shared.dataTask(with: req) { data, _, _ in
                defer { group.leave() }
                guard let data,
                      let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                      let resObj = root["result"] as? [String: Any],
                      let list = resObj["list"] as? [[String: Any]],
                      let first = list.first,
                      let lastPriceStr = first["lastPrice"] as? String,
                      let lastPrice = Double(lastPriceStr), lastPrice > 0 else { return }
                box.withLock { $0.bybitTonUsd = lastPrice }
            }.resume()
        }

        group.notify(queue: .main) {
            let fetched = box.withLock { $0 }
            let (updated, waiters) = stateBox.withLock { st -> (MTP2PRatesSnapshot, [(MTP2PRatesSnapshot) -> Void]) in
                st.ratesInFlight = false
                let pending = st.ratesWaiters
                st.ratesWaiters.removeAll()
                let baseUsdtRub = fetched.cgUsdtRub ?? st.ratesCache.usdtRub
                let baseTonUsd = fetched.bybitTonUsd ?? fetched.cgTonUsd ?? st.ratesCache.tonUsd
                let baseTonRub = fetched.cgTonRub ?? (baseTonUsd * baseUsdtRub)
                let bybit = fetched.bybitTonUsd ?? baseTonUsd
                let snap = MTP2PRatesSnapshot(
                    tonUsd: baseTonUsd,
                    tonRub: baseTonRub,
                    usdtRub: baseUsdtRub,
                    bybitTonUsd: bybit,
                    cryptoBotTonUsd: (bybit * 1.006 * 1000).rounded() / 1000,
                    walletTonUsd: (bybit * 0.993 * 1000).rounded() / 1000,
                    fetchedAt: Date().timeIntervalSince1970
                )
                st.ratesCache = snap
                return (snap, pending)
            }
            for cb in waiters {
                cb(updated)
            }
        }
    }

    public static func verifyOfficialFinanceBotPeer(context: AccountContext, username: String, completion: @escaping (Bool, Int64?, String) -> Void) {
        let clean = username.trimmingCharacters(in: CharacterSet(charactersIn: "@ \t\n")).lowercased()
        guard let expectedSet = verifiedFinanceBotIds[clean] else {
            completion(false, nil, "Бот @\(clean) не входит в реестр проверенных финансовых ботов")
            return
        }
        let _ = (context.engine.peers.resolvePeerByName(name: clean, referrer: nil)
        |> filter { res in
            if case .progress = res { return false }
            return true
        }
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { res in
            guard case let .result(maybePeer) = res, let peer = maybePeer else {
                completion(false, nil, "Не удалось резолвить @\(clean) через Telegram")
                return
            }
            let actualId = peer.id.id._internalGetInt64Value()
            if expectedSet.contains(actualId) {
                completion(true, actualId, "✅ Подлинный бот @\(clean) (официальный ID: \(actualId))")
            } else {
                completion(false, actualId, "🚨 ВНИМАНИЕ: ФЕЙК! У @\(clean) обнаружен чужой ID \(actualId) вместо официального \(Array(expectedSet))!")
            }
        })
    }

    // MARK: - #1593 Gift Wishlist Public Sync Helper

    public static func syncPublicWishlistShelfIfEnabled(ownPeerId: PeerId) {
        let cfg = loadConfig()
        guard cfg.wishlistPublicShelfEnabled else { return }
        let uid = abs(ownPeerId.id._internalGetInt64Value())
        guard let url = URL(string: "https://ntfy.sh/mtwish_v1_\(uid)") else { return }
        let summary = cfg.wishlistItems.prefix(5).map { "\($0.title) (\(String(format: "%.1f", $0.targetTon)) TON)" }.joined(separator: ", ")
        let payload: [String: Any] = [
            "summary": summary,
            "count": cfg.wishlistItems.count,
            "ts": Int(Date().timeIntervalSince1970)
        ]
        guard JSONSerialization.isValidJSONObject(payload),
              let body = try? JSONSerialization.data(withJSONObject: payload) else { return }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.httpMethod = "POST"
        req.httpBody = body
        URLSession.shared.dataTask(with: req) { _, _, _ in }.resume()
    }

    // MARK: - #1154 Exact Avatar Upload Second & DC Inspector

    public struct MTAvatarTimestampEntry: Equatable {
        public let index: Int
        public let exactDateText: String
        public let dcId: Int?
        public let resolution: String
        public let isVideo: Bool
    }

    public static func fetchExactAvatarTimestamps(context: AccountContext, peerId: PeerId, completion: @escaping ([MTAvatarTimestampEntry]) -> Void) {
        let _ = (context.engine.peers.requestPeerPhotos(peerId: peerId)
        |> deliverOnMainQueue).startStandalone(next: { photos in
            let df = DateFormatter()
            df.locale = Locale(identifier: "ru_RU_POSIX")
            df.dateFormat = "dd.MM.yyyy HH:mm:ss"

            var entries: [MTAvatarTimestampEntry] = []
            for (idx, p) in photos.enumerated() {
                let dateStr = p.date > 0
                    ? df.string(from: Date(timeIntervalSince1970: TimeInterval(p.date)))
                    : "Дата скрыта сервером"
                var dcNum: Int?
                var resText = "—"
                if let best = p.image.representations.last {
                    resText = "\(best.dimensions.width)×\(best.dimensions.height)"
                    if let r = best.resource as? CloudPhotoSizeMediaResource {
                        dcNum = r.datacenterId
                    } else if let r = best.resource as? CloudPeerPhotoSizeMediaResource {
                        dcNum = r.datacenterId
                    } else if let r = best.resource as? CloudFileMediaResource {
                        dcNum = r.datacenterId
                    }
                }
                entries.append(MTAvatarTimestampEntry(
                    index: idx + 1,
                    exactDateText: dateStr,
                    dcId: dcNum,
                    resolution: resText,
                    isVideo: !p.image.videoRepresentations.isEmpty
                ))
            }

            if let first = entries.first {
                let dcTag = first.dcId.map { " • DC\($0)" } ?? ""
                let summary = "\(first.exactDateText)\(dcTag)"
                let rawKey = peerId.toInt64()
                stateBox.withLock { $0.cachedAvatarSummary[rawKey] = summary }
                var disk = (UserDefaults.standard.dictionary(forKey: avatarDatesCacheKey) as? [String: String]) ?? [:]
                disk["\(rawKey)"] = summary
                if disk.count > 200 { disk.removeAll(); disk["\(rawKey)"] = summary }
                UserDefaults.standard.set(disk, forKey: avatarDatesCacheKey)
            }
            completion(entries)
        })
    }

    // MARK: - #1161, #1160, #1159 Apple Vision Sensitive Doc Scanner, PII Redactor & Screenshot Cropper

    private static func passesLuhnCheck(_ digits: String) -> Bool {
        guard (13 ... 19).contains(digits.count), digits.allSatisfy({ $0.isNumber }) else { return false }
        if Set(digits).count == 1 { return false }
        var sum = 0
        var alt = false
        for ch in digits.reversed() {
            guard var n = ch.wholeNumberValue else { return false }
            if alt {
                n *= 2
                if n > 9 { n -= 9 }
            }
            sum += n
            alt.toggle()
        }
        return sum % 10 == 0
    }

    public static func scanImageForSensitiveDocs(_ image: UIImage, includePhonesAndEmails: Bool = false, completion: @escaping ([MTSensitiveImageHit]) -> Void) {
        guard let cgImage = image.cgImage else {
            completion([])
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            req.usesLanguageCorrection = false
            req.recognitionLanguages = ["ru-RU", "en-US"]

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try? handler.perform([req])
            let observations = req.results ?? []

            let keyRegex = try? NSRegularExpression(pattern: "(?:sk-[A-Za-z0-9_-]{16,}|ghp_[A-Za-z0-9]{20,}|AIza[0-9A-Za-z_-]{25,}|-----BEGIN [A-Z ]*PRIVATE KEY-----|xprv[a-zA-Z0-9]{40,})")
            let passportRegex = try? NSRegularExpression(pattern: "(?i)(?:паспорт|серия\\s*и\\s*номер|p<rus|p<[a-z]{3}|\\b\\d{2}\\s?\\d{2}\\s+\\d{6}\\b)")
            let phoneRegex = try? NSRegularExpression(pattern: "(?:\\+7|8|[+]\\d{1,3})[\\s\\-()]*\\d{3}[\\s\\-()]*\\d{3}[\\s\\-]*\\d{2}[\\s\\-]*\\d{2}")
            let emailRegex = try? NSRegularExpression(pattern: "[A-Za-z0-9._%+-]{2,}@[A-Za-z0-9.-]+\\.[A-Za-z]{2,10}")

            var hits: [MTSensitiveImageHit] = []
            for obs in observations {
                guard let top = obs.topCandidates(1).first else { continue }
                let str = top.string
                let ns = str as NSString
                let fullRange = NSRange(location: 0, length: ns.length)

                // 1. Bank Card Luhn
                let digitsOnly = str.filter { $0.isNumber }
                if (13 ... 19).contains(digitsOnly.count) && passesLuhnCheck(digitsOnly) {
                    let masked = "\(digitsOnly.prefix(4)) **** **** \(digitsOnly.suffix(4))"
                    hits.append(MTSensitiveImageHit(kind: .bankCardLuhn, maskedPreview: masked, boundingBox: obs.boundingBox))
                    continue
                }

                // 2. Secret API / Crypto Private Key
                if let m = keyRegex?.firstMatch(in: str, options: [], range: fullRange), m.range.location != NSNotFound {
                    let snippet = ns.substring(with: m.range)
                    let masked = "\(snippet.prefix(6))…\(snippet.suffix(4))"
                    hits.append(MTSensitiveImageHit(kind: .secretApiKey, maskedPreview: masked, boundingBox: obs.boundingBox))
                    continue
                }

                // 3. Passport / MRZ / Russian Series+Number
                if let m = passportRegex?.firstMatch(in: str, options: [], range: fullRange),
                   m.range.location != NSNotFound,
                   let swiftRange = Range(m.range, in: str) {
                    let box = (try? top.boundingBox(for: swiftRange))?.boundingBox ?? obs.boundingBox
                    hits.append(MTSensitiveImageHit(kind: .passportOrId, maskedPreview: "Документ / Паспорт", boundingBox: box))
                    continue
                }

                if includePhonesAndEmails {
                    if let m = emailRegex?.firstMatch(in: str, options: [], range: fullRange),
                       m.range.location != NSNotFound,
                       let swiftRange = Range(m.range, in: str) {
                        let box = (try? top.boundingBox(for: swiftRange))?.boundingBox ?? obs.boundingBox
                        let found = String(str[swiftRange])
                        hits.append(MTSensitiveImageHit(kind: .emailAddress, maskedPreview: "\(found.prefix(3))***", boundingBox: box))
                    }
                    if let m = phoneRegex?.firstMatch(in: str, options: [], range: fullRange),
                       m.range.location != NSNotFound,
                       let swiftRange = Range(m.range, in: str) {
                        let box = (try? top.boundingBox(for: swiftRange))?.boundingBox ?? obs.boundingBox
                        let found = String(str[swiftRange])
                        hits.append(MTSensitiveImageHit(kind: .phoneNumber, maskedPreview: "\(found.prefix(5))***\(found.suffix(2))", boundingBox: box))
                    }
                }
            }

            DispatchQueue.main.async {
                completion(hits)
            }
        }
    }

    // #1160 1-Tap Exact BoundingBox CIGaussianBlur / Pixelate PII Redactor
    public static func redactSensitiveRegionsOnImage(_ image: UIImage, pixelate: Bool = false, completion: @escaping (UIImage?, Int) -> Void) {
        scanImageForSensitiveDocs(image, includePhonesAndEmails: true) { hits in
            guard !hits.isEmpty, let cgIn = image.cgImage else {
                completion(nil, 0)
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let ciInput = CIImage(cgImage: cgIn)
                let extent = ciInput.extent
                let filterName = pixelate ? "CIPixellate" : "CIGaussianBlur"
                let effectFilter = CIFilter(name: filterName)
                effectFilter?.setValue(ciInput.clampedToExtent(), forKey: kCIInputImageKey)
                if pixelate {
                    effectFilter?.setValue(max(14.0, extent.width * 0.022), forKey: kCIInputScaleKey)
                } else {
                    effectFilter?.setValue(max(18.0, extent.width * 0.025), forKey: kCIInputRadiusKey)
                }
                guard let blurredFull = effectFilter?.outputImage?.cropped(to: extent) else {
                    DispatchQueue.main.async { completion(nil, 0) }
                    return
                }

                // Render mask in CoreGraphics (Vision boundingBox already uses bottom-left origin matching CIImage!)
                let w = Int(extent.width)
                let h = Int(extent.height)
                let colorSpace = CGColorSpaceCreateDeviceGray()
                guard let maskCtx = CGContext(
                    data: nil,
                    width: w,
                    height: h,
                    bitsPerComponent: 8,
                    bytesPerRow: w,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.none.rawValue
                ) else {
                    DispatchQueue.main.async { completion(nil, 0) }
                    return
                }
                maskCtx.setFillColor(gray: 0.0, alpha: 1.0)
                maskCtx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                maskCtx.setFillColor(gray: 1.0, alpha: 1.0)

                for hit in hits {
                    let b = hit.boundingBox
                    let padX = max(6.0, extent.width * 0.012)
                    let padY = max(4.0, extent.height * 0.006)
                    let rect = CGRect(
                        x: b.origin.x * extent.width - padX,
                        y: b.origin.y * extent.height - padY,
                        width: b.size.width * extent.width + padX * 2.0,
                        height: b.size.height * extent.height + padY * 2.0
                    ).intersection(extent)
                    if !rect.isNull && rect.width > 2 && rect.height > 2 {
                        maskCtx.fill(rect)
                    }
                }

                guard let maskCg = maskCtx.makeImage() else {
                    DispatchQueue.main.async { completion(nil, 0) }
                    return
                }
                let ciMask = CIImage(cgImage: maskCg)
                let blend = CIFilter(name: "CIBlendWithMask")
                blend?.setValue(blurredFull, forKey: kCIInputImageKey)
                blend?.setValue(ciInput, forKey: kCIInputBackgroundImageKey)
                blend?.setValue(ciMask, forKey: kCIInputMaskImageKey)

                let ciCtx = CIContext(options: nil)
                guard let outputCi = blend?.outputImage,
                      let outCg = ciCtx.createCGImage(outputCi, from: extent) else {
                    DispatchQueue.main.async { completion(nil, 0) }
                    return
                }
                let finalImg = UIImage(cgImage: outCg, scale: image.scale, orientation: image.imageOrientation)
                DispatchQueue.main.async {
                    completion(finalImg, hits.count)
                }
            }
        }
    }

    // #1159 1-Tap Screenshot Top Status-Bar & Bottom Gallery Strip Cropper
    public static func looksLikePhoneScreenshot(_ image: UIImage) -> Bool {
        let pxW = image.size.width * image.scale
        let pxH = image.size.height * image.scale
        guard pxH > pxW, pxW >= 700, pxH >= 1300 else { return false }
        let ratio = pxH / pxW
        return ratio >= 1.75 && ratio <= 2.28
    }

    public static func cropScreenshotChrome(_ image: UIImage, cropBottomGalleryStrip: Bool = true) -> UIImage {
        guard let cg = image.cgImage else { return image }
        let fullW = CGFloat(cg.width)
        let fullH = CGFloat(cg.height)
        guard fullH > 300, fullW > 200 else { return image }

        let topCut = floor(fullH * 0.058)
        let bottomCut = floor(fullH * (cropBottomGalleryStrip ? 0.082 : 0.036))
        let newH = fullH - topCut - bottomCut
        guard newH > fullH * 0.6 else { return image }

        let cropRect = CGRect(x: 0, y: topCut, width: fullW, height: newH)
        guard let croppedCg = cg.cropping(to: cropRect) else { return image }
        return UIImage(cgImage: croppedCg, scale: image.scale, orientation: image.imageOrientation)
    }

    private enum MTVisionPhotoToolMode {
        case scanDocs
        case redactPii
        case cropChrome
    }

    private static func runVisionToolOnLatestChatPhoto(context: AccountContext, peerId: PeerId, mode: MTVisionPhotoToolMode) {
        let _ = (context.account.postbox.transaction { tx -> (Message, TelegramMediaImage)? in
            var found: (Message, TelegramMediaImage)?
            tx.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: 30) { m in
                if let img = m.media.first(where: { $0 is TelegramMediaImage }) as? TelegramMediaImage {
                    found = (m, img)
                    return false
                }
                return true
            }
            return found
        } |> deliverOnMainQueue).startStandalone(next: { pair in
            guard let (msg, imgMedia) = pair else {
                mtPresentNativeToast(context: context, text: "В последних сообщениях чата не найдено фото")
                return
            }
            runVisionToolOnMessageImage(context: context, message: msg, imageMedia: imgMedia, mode: mode)
        })
    }

    private static func runVisionToolOnMessageImage(context: AccountContext, message: Message, imageMedia: TelegramMediaImage, mode: MTVisionPhotoToolMode) {
        guard let bestRep = imageMedia.representations.last else { return }
        let _ = (context.account.postbox.mediaBox.resourceData(bestRep.resource, option: .complete(waitUntilFetchStatus: false))
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { data in
            guard data.complete, data.size > 0, let uiImg = UIImage(contentsOfFile: data.path) else {
                let ref = ImageMediaReference.message(message: MessageReference(message), media: imageMedia).resourceReference(bestRep.resource)
                let _ = fetchedMediaResource(mediaBox: context.account.postbox.mediaBox, userLocation: .peer(message.id.peerId), userContentType: .image, reference: ref).startStandalone()
                mtPresentNativeToast(context: context, text: "Фото загружается — повторите через секунду")
                return
            }
            switch mode {
            case .scanDocs:
                scanImageForSensitiveDocs(uiImg, includePhonesAndEmails: true) { hits in
                    if hits.isEmpty {
                        mtPresentNativeAlert(context: context, title: "Проверка фото чистая (#1161)", text: "Банковских карт Luhn, паспортов и приватных ключей на изображении не обнаружено.")
                    } else {
                        let listText = hits.prefix(8).map { "• \($0.kind.rawValue): \($0.maskedPreview)" }.joined(separator: "\n")
                        mtPresentNativeAlert(
                            context: context,
                            title: "⚠️ Обнаружены чувствительные данные (\(hits.count))!",
                            text: "\(listText)\n\nВы можете автоматически замазать все реквизиты в 1 тап.",
                            confirmTitle: "Замазать и отправить",
                            destructive: false,
                            confirmAction: {
                                redactSensitiveRegionsOnImage(uiImg) { redacted, count in
                                    if let redacted, count > 0 {
                                        sendStandalonePhotoToChat(context: context, peerId: message.id.peerId, image: redacted, caption: "🔒 Скрыто реквизитов: \(count)")
                                    }
                                }
                            }
                        )
                    }
                }
            case .redactPii:
                redactSensitiveRegionsOnImage(uiImg) { redacted, count in
                    guard let redacted, count > 0 else {
                        mtPresentNativeToast(context: context, text: "Реквизиты (карты / телефоны / email / ключи) на фото не найдены")
                        return
                    }
                    UIPasteboard.general.image = redacted
                    mtPresentNativeActionSheet(
                        context: context,
                        title: "Замазано областей: \(count) (скопировано в буфер)",
                        buttons: [
                            ("Отправить замазанный скрин в этот чат", false, {
                                sendStandalonePhotoToChat(context: context, peerId: message.id.peerId, image: redacted, caption: "")
                            }),
                            ("Поделиться / Сохранить", false, {
                                let av = UIActivityViewController(activityItems: [redacted], applicationActivities: nil)
                                MTModalPresenter.presentOnTopmost(av)
                            })
                        ]
                    )
                }
            case .cropChrome:
                let cropped = cropScreenshotChrome(uiImg, cropBottomGalleryStrip: true)
                UIPasteboard.general.image = cropped
                mtPresentNativeActionSheet(
                    context: context,
                    title: "Рамки скриншота обрезаны (в буфере обмена)",
                    buttons: [
                        ("Отправить чистый скриншот в этот чат", false, {
                            sendStandalonePhotoToChat(context: context, peerId: message.id.peerId, image: cropped, caption: "")
                        }),
                        ("Поделиться / Сохранить", false, {
                            let av = UIActivityViewController(activityItems: [cropped], applicationActivities: nil)
                            MTModalPresenter.presentOnTopmost(av)
                        })
                    ]
                )
            }
        })
    }

    public static func sendStandalonePhotoToChat(context: AccountContext, peerId: PeerId, image: UIImage, caption: String) {
        guard let jpeg = image.jpegData(compressionQuality: 0.92) else { return }
        let randomId = Int64.random(in: Int64.min ... Int64.max)
        let resource = LocalFileMediaResource(fileId: randomId)
        context.account.postbox.mediaBox.storeResourceData(resource.id, data: jpeg, synchronous: true)
        let pxW = Int32((image.size.width * image.scale).rounded())
        let pxH = Int32((image.size.height * image.scale).rounded())
        let rep = TelegramMediaImageRepresentation(
            dimensions: PixelDimensions(width: max(1, pxW), height: max(1, pxH)),
            resource: resource,
            progressiveSizes: [],
            immediateThumbnailData: nil,
            hasVideo: false,
            isPersonal: false
        )
        let media = TelegramMediaImage(
            imageId: EngineMedia.Id(namespace: Namespaces.Media.LocalImage, id: randomId),
            representations: [rep],
            immediateThumbnailData: nil,
            reference: nil,
            partialReference: nil,
            flags: []
        )
        let _ = enqueueMessages(account: context.account, peerId: peerId, messages: [
            .message(text: caption, attributes: [], inlineStickers: [:], mediaReference: .standalone(media: media), threadId: nil, replyToMessageId: nil, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])
        ]).startStandalone()
        mtPresentNativeToast(context: context, text: "Изображение отправлено в чат")
    }

    // MARK: - #1611 Smart Local Business Draft Autocomplete (.smartdraft)

    private static let builtInSmartPhrases: [(prefix: String, completion: String)] = [
        ("добрый д", "Добрый день! Подскажите, пожалуйста, актуально ли предложение?"),
        ("здравств", "Здравствуйте! Направляю актуальные детали по нашему вопросу."),
        ("реквиз", "Направляю реквизиты для оплаты. После перевода пришлите, пожалуйста, квитанцию."),
        ("согласов", "Согласовано, беру в работу. По готовности сразу отпишусь в этот чат."),
        ("спасибо за", "Спасибо за оперативную обратную связь! Остаюсь на связи."),
        ("подтвержд", "Оплату получил, подтверждаю сделку. Благодарю за сотрудничество!"),
        ("гарант", "Готов провести сделку через проверенного гаранта или безопасный эскроу."),
        ("напомин", "Мягко напоминаю о нашем вопросе выше — буду признателен за ответ, когда будет удобно.")
    ]

    public static func predictSmartDraftCompletion(for currentInput: String) -> String? {
        let trimmed = currentInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4, trimmed.count <= 42, !trimmed.hasPrefix(".") else { return nil }
        let lower = trimmed.lowercased()
        let custom = loadConfig().customSmartDraftPhrases
        for (k, v) in custom {
            let kLow = k.lowercased()
            if lower.hasSuffix(kLow) && lower != v.lowercased() {
                return v
            }
        }
        for item in builtInSmartPhrases {
            if lower.hasPrefix(item.prefix) && lower.count < item.completion.count - 3 {
                return item.completion
            }
        }
        return nil
    }

    private static func findTextViewRecursively(in root: UIView, depth: Int = 0) -> UITextView? {
        if let tv = root as? UITextView {
            return tv
        }
        guard depth < 6 else { return nil }
        for sub in root.subviews {
            if let hit = findTextViewRecursively(in: sub, depth: depth + 1) {
                return hit
            }
        }
        return nil
    }

    private static func updateSmartDraftOverlay(layout: MTInputPanelLayout) {
        let chipTag = 927611
        guard loadConfig().smartDraftEnabled else {
            layout.panel.view.viewWithTag(chipTag)?.removeFromSuperview()
            return
        }
        if let chip = layout.panel.view.viewWithTag(chipTag) {
            chip.frame = CGRect(x: 48, y: max(-26, -chip.bounds.height - 2), width: min(max(160, layout.width - 96), 310), height: 24)
        }
    }

    private static func smartDraftOverlayHitTest(in hostView: UIView, point: CGPoint, event: UIEvent?) -> UIView? {
        guard loadConfig().smartDraftEnabled,
              let chip = hostView.viewWithTag(927611),
              !chip.isHidden,
              chip.alpha > 0.0,
              chip.isUserInteractionEnabled else {
            return nil
        }
        return chip.hitTest(hostView.convert(point, to: chip), with: event)
    }

    private static func handleComposerTextChanged(panel: ASDisplayNode, context: AccountContext?) {
        let chipTag = 927611
        guard loadConfig().smartDraftEnabled,
              let tv = findTextViewRecursively(in: panel.view) else {
            panel.view.viewWithTag(chipTag)?.removeFromSuperview()
            return
        }
        guard let suggestion = predictSmartDraftCompletion(for: tv.text ?? "") else {
            panel.view.viewWithTag(chipTag)?.removeFromSuperview()
            return
        }

        let btn: UIButton
        if let existing = panel.view.viewWithTag(chipTag) as? UIButton {
            btn = existing
        } else {
            var bCfg = UIButton.Configuration.filled()
            bCfg.cornerStyle = .capsule
            bCfg.baseBackgroundColor = UIColor.systemBlue.withAlphaComponent(0.92)
            bCfg.baseForegroundColor = .white
            bCfg.contentInsets = NSDirectionalEdgeInsets(top: 3, leading: 10, bottom: 3, trailing: 10)
            btn = UIButton(configuration: bCfg)
            btn.tag = chipTag
            panel.view.addSubview(btn)
        }
        let preview = suggestion.count > 38 ? String(suggestion.prefix(38)) + "…" : suggestion
        btn.configuration?.attributedTitle = AttributedString("✨ \(preview)", attributes: AttributeContainer([
            .font: UIFont.systemFont(ofSize: 11.5, weight: .semibold)
        ]))
        btn.removeAction(identifiedBy: UIAction.Identifier("mt.smartdraft.apply"), for: .touchUpInside)
        btn.addAction(UIAction(identifier: UIAction.Identifier("mt.smartdraft.apply")) { [weak tv, weak btn] _ in
            guard let tv else { return }
            tv.text = suggestion
            tv.delegate?.textViewDidChange?(tv)
            btn?.removeFromSuperview()
            if let context {
                mtPresentNativeToast(context: context, text: "Фраза подставлена (#1611)")
            }
        }, for: .touchUpInside)
        let w = min(max(160, panel.view.bounds.width - 96), 310)
        btn.frame = CGRect(x: 48, y: -26, width: w, height: 24)
    }

    // MARK: - #1647 Private Local AI Router (LAN / Localhost Only) + #1634 Mind-Map Generator

    public static func isPrivateLocalAiHostAllowed(_ urlString: String) -> Bool {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = url.host?.lowercased(), !host.isEmpty else {
            return false
        }
        if host == "localhost" || host == "::1" || host.hasSuffix(".local") {
            return true
        }
        let octets = host.split(separator: ".", omittingEmptySubsequences: false)
        if octets.count == 4 {
            let nums = octets.compactMap { part -> Int? in
                guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }),
                      let v = Int(part), (0 ... 255).contains(v) else { return nil }
                return v
            }
            if nums.count == 4 {
                let a = nums[0]
                let b = nums[1]
                if a == 127 || a == 10 { return true }
                if a == 192 && b == 168 { return true }
                if a == 172 && (16 ... 31).contains(b) { return true }
                if a == 100 && (64 ... 127).contains(b) { return true }
                if a == 169 && b == 254 { return true }
            }
        }
        return false
    }


    public static func queryPrivateLocalAi(prompt: String, systemInstruction: String, completion: @escaping (String, Bool) -> Void) {
        let cfg = loadConfig()
        let baseStr = cfg.localAiEndpointUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/ \t\n"))
        guard isPrivateLocalAiHostAllowed(baseStr) else {
            let fallback = summarizeAndExtractLocally(text: MTInjectionSandbox.sanitizeInput(prompt).cleanText)
            completion(fallback, false)
            return
        }

        // Indirect Prompt Injection Sandbox (#4536): sanitize input, block high-risk payloads, and wrap with 128-bit Nonce
        let scan = MTInjectionSandbox.scanInjectionRisk(prompt)
        if scan.isBlocked {
            DispatchQueue.main.async {
                completion("[Защита #4536] Запрос к локальному ИИ остановлен: обнаружена попытка Prompt Injection (риск \(scan.riskScore)/100).", false)
            }
            return
        }
        let spotlight = MTInjectionSandbox.wrapUntrustedWithNonce(prompt)
        let isolatedSystem = systemInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? spotlight.systemBoundaryInstruction
            : "\(systemInstruction)\n\n\(spotlight.systemBoundaryInstruction)"

        // Strictly use role-separated chat endpoints: Ollama (/api/chat) and MLX / LM Studio (/v1/chat/completions)
        // Never concatenate systemInstruction + prompt into a single flat prompt string.
        let isOpenAiCompat = baseStr.contains(":1234") || baseStr.contains(":8080") || baseStr.hasSuffix("/v1")
        let targetPath = isOpenAiCompat
            ? (baseStr.hasSuffix("/v1") ? "\(baseStr)/chat/completions" : "\(baseStr)/v1/chat/completions")
            : "\(baseStr)/api/chat"

        guard let endpoint = URL(string: targetPath) else {
            completion(summarizeAndExtractLocally(text: scan.sanitizedPreview), false)
            return
        }

        var req = URLRequest(url: endpoint, timeoutInterval: 12.0)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var payloadObj: [String: Any] = [
            "model": cfg.localAiModelName,
            "messages": [
                ["role": "system", "content": isolatedSystem],
                ["role": "user", "content": spotlight.wrappedUserContent]
            ],
            "stream": false
        ]
        if isOpenAiCompat {
            payloadObj["temperature"] = 0.3
        }

        guard JSONSerialization.isValidJSONObject(payloadObj),
              let body = try? JSONSerialization.data(withJSONObject: payloadObj) else {
            completion(summarizeAndExtractLocally(text: scan.sanitizedPreview), false)
            return
        }
        req.httpBody = body

        URLSession.shared.dataTask(with: req) { data, resp, err in
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if err == nil, (200 ... 299).contains(code), let data,
               let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                if let msg = json["message"] as? [String: Any],
                   let ollamaChatContent = msg["content"] as? String,
                   !ollamaChatContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let cleanOut = MTInjectionSandbox.filterOutboundDLP(ollamaChatContent)
                    DispatchQueue.main.async { completion(cleanOut, true) }
                    return
                }
                if let choices = json["choices"] as? [[String: Any]],
                   let msg = choices.first?["message"] as? [String: Any],
                   let content = msg["content"] as? String,
                   !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let cleanOut = MTInjectionSandbox.filterOutboundDLP(content)
                    DispatchQueue.main.async { completion(cleanOut, true) }
                    return
                }
            }
            let localResult = MTInjectionSandbox.filterOutboundDLP(
                summarizeAndExtractLocally(text: MTInjectionSandbox.sanitizeInput(prompt).cleanText)
            )
            DispatchQueue.main.async {
                completion(localResult, false)
            }
        }.resume()
    }

    public static func summarizeAndExtractLocally(text: String) -> String {
        let sentences = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: CharacterSet(charactersIn: ".!?\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 12 }

        guard !sentences.isEmpty else {
            return "• Краткая выжимка: \(text.trimmingCharacters(in: .whitespacesAndNewlines))"
        }

        var wordFreq: [String: Int] = [:]
        for s in sentences {
            for w in s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted) where w.count >= 4 {
                wordFreq[w, default: 0] += 1
            }
        }
        let scored = sentences.enumerated().map { idx, s -> (Int, Double, String) in
            let words = s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 4 }
            let score = words.reduce(0.0) { $0 + Double(wordFreq[$1] ?? 0) } / Double(max(1, words.count))
            return (idx, score, s)
        }
        let top = scored.sorted { $0.1 > $1.1 }.prefix(5).sorted { $0.0 < $1.0 }
        return top.map { "• \($0.2)" }.joined(separator: "\n")
    }

    // #1634 Mind-Map Tree Builder, Markdown Exporter & Crisp PNG Diagram Renderer
    public static func buildMindMapTree(from rawText: String, rootTitle: String = "Карта мыслей") -> MTMindMapNode {
        let lines = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: CharacterSet(charactersIn: "\n.!?"))
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \t•-*1234567890)")) }
            .filter { $0.count >= 4 }

        if lines.isEmpty {
            return MTMindMapNode(title: rootTitle, children: [MTMindMapNode(title: "Пустой фрагмент")])
        }

        let resolvedRoot = lines[0].count <= 36 ? lines[0] : String(lines[0].prefix(34)) + "…"
        let bodyItems = lines.count > 1 ? Array(lines.dropFirst()) : lines

        var buckets: [(category: String, items: [String])] = [
            ("Ключевые тезисы", []),
            ("Действия и задачи", []),
            ("Цифры и сроки", [])
        ]

        let actionHints = ["нужно", "сделать", "отправ", "провер", "соглас", "купить", "задач", "шаг", "todo", "готово"]
        for line in bodyItems.prefix(14) {
            let clipped = line.count <= 48 ? line : String(line.prefix(46)) + "…"
            let low = line.lowercased()
            if line.contains(where: { $0.isNumber }) {
                buckets[2].items.append(clipped)
            } else if actionHints.contains(where: { low.contains($0) }) {
                buckets[1].items.append(clipped)
            } else {
                buckets[0].items.append(clipped)
            }
        }

        var branchNodes: [MTMindMapNode] = []
        for b in buckets where !b.items.isEmpty {
            let sub = b.items.prefix(4).map { MTMindMapNode(title: $0) }
            branchNodes.append(MTMindMapNode(title: b.category, children: sub))
        }
        if branchNodes.isEmpty {
            branchNodes.append(MTMindMapNode(title: "Основное", children: bodyItems.prefix(4).map { MTMindMapNode(title: String($0.prefix(46))) }))
        }
        return MTMindMapNode(title: resolvedRoot, children: branchNodes)
    }

    public static func exportMindMapMarkdown(_ root: MTMindMapNode) -> String {
        var out = ["# \(root.title)", ""]
        for branch in root.children {
            out.append("- **\(branch.title)**")
            for leaf in branch.children {
                out.append("  - \(leaf.title)")
            }
        }
        return out.joined(separator: "\n")
    }

    public static func renderMindMapPng(_ root: MTMindMapNode) -> UIImage {
        let totalLeaves = max(3, root.children.reduce(0) { $0 + max(1, $1.children.count) })
        let canvasW: CGFloat = 1120
        let canvasH: CGFloat = max(620, CGFloat(totalLeaves) * 76 + 160)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 2.0
        format.opaque = true

        let palette: [UIColor] = [
            UIColor(rgb: 0x38BDF8),
            UIColor(rgb: 0x34D399),
            UIColor(rgb: 0xFBBF24),
            UIColor(rgb: 0xA78BFA)
        ]

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: canvasW, height: canvasH), format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor(rgb: 0x0B0F19).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))

            // Subtle header watermark
            let hdrAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 15, weight: .semibold),
                .foregroundColor: UIColor(white: 1.0, alpha: 0.45)
            ]
            ("MediaTok Mind-Map • Приватный локальный синтез (#1634)" as NSString).draw(at: CGPoint(x: 36, y: 26), withAttributes: hdrAttr)

            let rootRect = CGRect(x: 40, y: canvasH / 2.0 - 38, width: 250, height: 76)
            let rootPath = UIBezierPath(roundedRect: rootRect, cornerRadius: 20)
            UIColor(rgb: 0x1E293B).setFill()
            rootPath.fill()
            UIColor(rgb: 0x38BDF8).setStroke()
            rootPath.lineWidth = 2.5
            rootPath.stroke()

            let pStyle = NSMutableParagraphStyle()
            pStyle.alignment = .center
            pStyle.lineBreakMode = .byTruncatingTail
            let rootTextAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 17, weight: .bold),
                .foregroundColor: UIColor.white,
                .paragraphStyle: pStyle
            ]
            (root.title as NSString).draw(in: rootRect.insetBy(dx: 14, dy: 18), withAttributes: rootTextAttr)

            let usableTop: CGFloat = 78
            let usableBottom: CGFloat = canvasH - 46
            let slotH = (usableBottom - usableTop) / CGFloat(totalLeaves)
            var currentLeafSlot = 0

            let leftStyle = NSMutableParagraphStyle()
            leftStyle.alignment = .left
            leftStyle.lineBreakMode = .byTruncatingTail

            for (bIdx, branch) in root.children.enumerated() {
                let accent = palette[bIdx % palette.count]
                let leafCount = max(1, branch.children.count)
                let firstY = usableTop + (CGFloat(currentLeafSlot) + 0.5) * slotH
                let lastY = usableTop + (CGFloat(currentLeafSlot + leafCount - 1) + 0.5) * slotH
                let branchCenterY = (firstY + lastY) / 2.0

                let branchRect = CGRect(x: 366, y: branchCenterY - 24, width: 230, height: 48)

                // Bezier Root -> Branch
                let curve1 = UIBezierPath()
                let p0 = CGPoint(x: rootRect.maxX, y: rootRect.midY)
                let p1 = CGPoint(x: branchRect.minX, y: branchRect.midY)
                curve1.move(to: p0)
                curve1.addCurve(
                    to: p1,
                    controlPoint1: CGPoint(x: (p0.x + p1.x) / 2.0, y: p0.y),
                    controlPoint2: CGPoint(x: (p0.x + p1.x) / 2.0, y: p1.y)
                )
                accent.withAlphaComponent(0.85).setStroke()
                curve1.lineWidth = 2.5
                curve1.stroke()

                let branchPath = UIBezierPath(roundedRect: branchRect, cornerRadius: 14)
                accent.withAlphaComponent(0.18).setFill()
                branchPath.fill()
                accent.setStroke()
                branchPath.lineWidth = 1.8
                branchPath.stroke()

                let branchAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 15.5, weight: .semibold),
                    .foregroundColor: accent,
                    .paragraphStyle: pStyle
                ]
                (branch.title as NSString).draw(in: branchRect.insetBy(dx: 10, dy: 13), withAttributes: branchAttr)

                let leaves = branch.children.isEmpty ? [MTMindMapNode(title: "—")] : branch.children
                for leaf in leaves {
                    let leafCenterY = usableTop + (CGFloat(currentLeafSlot) + 0.5) * slotH
                    currentLeafSlot += 1
                    let leafRect = CGRect(x: 664, y: leafCenterY - 22, width: 416, height: 44)

                    let curve2 = UIBezierPath()
                    let lp0 = CGPoint(x: branchRect.maxX, y: branchRect.midY)
                    let lp1 = CGPoint(x: leafRect.minX, y: leafRect.midY)
                    curve2.move(to: lp0)
                    curve2.addCurve(
                        to: lp1,
                        controlPoint1: CGPoint(x: (lp0.x + lp1.x) / 2.0, y: lp0.y),
                        controlPoint2: CGPoint(x: (lp0.x + lp1.x) / 2.0, y: lp1.y)
                    )
                    accent.withAlphaComponent(0.55).setStroke()
                    curve2.lineWidth = 1.8
                    curve2.stroke()

                    let leafPath = UIBezierPath(roundedRect: leafRect, cornerRadius: 11)
                    UIColor(rgb: 0x151D2E).setFill()
                    leafPath.fill()
                    accent.withAlphaComponent(0.4).setStroke()
                    leafPath.lineWidth = 1.0
                    leafPath.stroke()

                    let leafAttr: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 13.5, weight: .medium),
                        .foregroundColor: UIColor(white: 0.94, alpha: 1.0),
                        .paragraphStyle: leftStyle
                    ]
                    (leaf.title as NSString).draw(in: leafRect.insetBy(dx: 14, dy: 12), withAttributes: leafAttr)
                }
            }
        }
    }

    // MARK: - #1315 Live HUD, #1318 Focus Presets, #1417 Ping+DC, #1418 Exact LastSeen, #1428 Channel Scroll

    public static var supportsSystemLiveActivities: Bool {
        #if canImport(ActivityKit)
        if #available(iOS 16.2, *) {
            return ActivityAuthorizationInfo().areActivitiesEnabled
        }
        return false
        #else
        return false
        #endif
    }

    private static func shouldHideMessageUnderFocus(message: Message, context: AccountContext) -> Bool {
        let cfg = loadConfig()
        guard cfg.focusModePreset != .off else { return false }
        let pid = message.id.peerId
        if pid == context.account.peerId { return false }
        let rawUid = pid.id._internalGetInt64Value()
        if cfg.focusVipAllowedPeerIds.contains(rawUid) || cfg.focusVipAllowedPeerIds.contains(pid.toInt64()) {
            return false
        }
        switch cfg.focusModePreset {
        case .off:
            return false
        case .work:
            return pid.namespace == Namespaces.Peer.CloudChannel
        case .sleep:
            return message.flags.contains(.Incoming)
        case .relax:
            return pid.namespace == Namespaces.Peer.CloudGroup
        }
    }

    private static func armPingProbeIfNeeded(context: AccountContext) {
        let cfg = loadConfig()
        guard cfg.compactPingDcBadgeEnabled || cfg.liveHudEnabled else {
            let old = stateBox.withLock { st -> DispatchSourceTimer? in
                let t = st.pingTimer
                st.pingTimer = nil
                return t
            }
            old?.cancel()
            return
        }
        let needNew = stateBox.withLock { st -> Bool in
            st.lastContextRef.value = context
            return st.pingTimer == nil
        }
        if needNew {
            measureCurrentDcPing(context: context)
            let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
            timer.schedule(deadline: .now() + 18.0, repeating: 20.0)
            timer.setEventHandler {
                guard let ctx = stateBox.withLock({ $0.lastContextRef.value }) else { return }
                measureCurrentDcPing(context: ctx)
                refreshLiveRatesIfStale()
            }
            let installed = stateBox.withLock { st -> Bool in
                if st.pingTimer != nil { return false }
                st.pingTimer = timer
                return true
            }
            if installed {
                timer.resume()
            } else {
                timer.resume()
                timer.cancel()
            }
        }
    }

    private static func measureCurrentDcPing(context: AccountContext) {
        let dc = max(1, min(5, context.account.network.datacenterId))
        let endpoints: [Int: String] = [
            1: "https://pluto.web.telegram.org/apiw1",
            2: "https://venus.web.telegram.org/apiw1",
            3: "https://aurora.web.telegram.org/apiw1",
            4: "https://vesta.web.telegram.org/apiw1",
            5: "https://flora.web.telegram.org/apiw1"
        ]
        guard let urlStr = endpoints[dc], let url = URL(string: urlStr) else { return }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 5.0)
        req.httpMethod = "HEAD"
        let started = CACurrentMediaTime()
        URLSession.shared.dataTask(with: req) { _, resp, err in
            guard err == nil, resp != nil else { return }
            let ms = max(1, Int(((CACurrentMediaTime() - started) * 1000.0).rounded()))
            stateBox.withLock { $0.lastDcPingMs = ms }
        }.resume()
    }

    private static func updateChatListTopBadges(barLayout: MTChatListNavigationBarLayout) {
        let tag = 927417
        let cfg = loadConfig()
        guard (cfg.compactPingDcBadgeEnabled || cfg.liveHudEnabled), barLayout.size.width > 120 else {
            barLayout.view.viewWithTag(tag)?.removeFromSuperview()
            return
        }
        let snap = stateBox.withLock { ($0.lastContextRef.value?.account.network.datacenterId ?? 2, $0.lastDcPingMs, $0.ratesCache) }
        var parts: [String] = []
        if cfg.compactPingDcBadgeEnabled {
            let msStr = snap.1.map { "\($0) мс" } ?? "…"
            parts.append("DC\(snap.0) • \(msStr)")
        }
        if cfg.liveHudEnabled {
            parts.append(String(format: "TON $%.2f • %.0f₽", snap.2.tonUsd, snap.2.tonRub))
        }
        if cfg.focusModePreset != .off {
            parts.append("Фокус: \(cfg.focusModePreset.rawValue.uppercased())")
        }
        let labelText = parts.joined(separator: "  |  ")

        let pill: UILabel
        if let existing = barLayout.view.viewWithTag(tag) as? UILabel {
            pill = existing
        } else {
            pill = UILabel()
            pill.tag = tag
            pill.isUserInteractionEnabled = false
            pill.font = .monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
            pill.textAlignment = .center
            pill.textColor = .white
            pill.backgroundColor = UIColor.black.withAlphaComponent(0.58)
            pill.layer.cornerRadius = 8
            pill.layer.masksToBounds = true
            barLayout.view.addSubview(pill)
        }
        pill.text = "  \(labelText)  "
        pill.sizeToFit()
        let w = min(barLayout.size.width - 32, pill.bounds.width + 6)
        pill.frame = CGRect(
            x: (barLayout.size.width - w) / 2.0,
            y: max(2, barLayout.size.height - 19),
            width: w,
            height: 16
        )
    }

    // #1418 Exact Minutes Offline + Local lastSeenLocally Cache for Hidden Online
    public static func recordLocalActivityForPeer(peerId: PeerId, timestamp: Int32) {
        guard timestamp > 0 else { return }
        let raw = peerId.toInt64()
        let updated = stateBox.withLock { st -> Bool in
            let prev = st.lastSeenLocally[raw] ?? 0
            if timestamp > prev {
                st.lastSeenLocally[raw] = timestamp
                return true
            }
            return false
        }
        if updated {
            let snapshot = stateBox.withLock { $0.lastSeenLocally }
            var dict: [String: Int] = [:]
            for (k, v) in snapshot.suffix(250) {
                dict["\(k)"] = Int(v)
            }
            UserDefaults.standard.set(dict, forKey: localSeenCacheKey)
        }
    }

    public static func formatExactLastSeenStatus(peerId: PeerId, presence: EnginePeer.Presence?, nowTimestamp: Int32 = Int32(Date().timeIntervalSince1970)) -> String? {
        guard loadConfig().exactOfflineMinutesEnabled else { return nil }
        let df = DateFormatter()
        df.dateFormat = "HH:mm"

        if let presence {
            switch presence.status {
            case let .present(statusTs):
                if statusTs >= nowTimestamp {
                    recordLocalActivityForPeer(peerId: peerId, timestamp: nowTimestamp)
                    return "в сети прямо сейчас"
                }
                recordLocalActivityForPeer(peerId: peerId, timestamp: statusTs)
                let diffSec = max(0, Int(nowTimestamp - statusTs))
                let mins = diffSec / 60
                let exactClock = df.string(from: Date(timeIntervalSince1970: TimeInterval(statusTs)))
                if mins < 1 {
                    return "вышел \(diffSec) сек назад (\(exactClock))"
                } else if mins < 180 {
                    return "вышел \(mins) мин назад (\(exactClock))"
                } else {
                    let hrs = mins / 60
                    let remMins = mins % 60
                    return "вышел \(hrs) ч \(remMins) мин назад (\(exactClock))"
                }
            case .recently, .lastWeek, .lastMonth, .longTimeAgo:
                break
            }
        }

        if let cachedTs = stateBox.withLock({ $0.lastSeenLocally[peerId.toInt64()] }), cachedTs > 0 {
            let diffMins = max(0, Int(nowTimestamp - cachedTs) / 60)
            let exactClock = df.string(from: Date(timeIntervalSince1970: TimeInterval(cachedTs)))
            if diffMins < 1440 {
                return "скрытый онлайн: активность \(diffMins) мин назад (\(exactClock))"
            }
        }
        return nil
    }

    private static func handleChatScreenLifecycle(event: MTChatScreenEvent, screen: MTChatScreen) {
        let context = screen.context
        stateBox.withLock { $0.lastContextRef.value = context }
        guard event == .didAppear, !screen.isPreview, let pid = screen.chatLocation.peerId else { return }

        // 1. #1418 Observe latest message & peer presence for lastSeenLocally
        if pid.namespace == Namespaces.Peer.CloudUser {
            let _ = (context.account.postbox.transaction { tx -> (TelegramUser?, TelegramUserPresence?, Int32) in
                let user = tx.getPeer(pid) as? TelegramUser
                let pres = tx.getPeerPresence(peerId: pid) as? TelegramUserPresence
                var latestIncomingTs: Int32 = 0
                tx.scanTopMessages(peerId: pid, namespace: Namespaces.Message.Cloud, limit: 3) { m in
                    if m.flags.contains(.Incoming) {
                        latestIncomingTs = max(latestIncomingTs, m.timestamp)
                        return false
                    }
                    return true
                }
                return (user, pres, latestIncomingTs)
            } |> deliverOnMainQueue).startStandalone(next: { user, pres, latestMsgTs in
                if latestMsgTs > 0 {
                    recordLocalActivityForPeer(peerId: pid, timestamp: latestMsgTs)
                }
                if let pres {
                    _ = formatExactLastSeenStatus(peerId: pid, presence: EnginePeer.Presence(pres))
                }
                // 2. #1600 Auto-check if user opened a bot pretending to be @send / @xrocket / @tribute / @wallet
                if let user, let uname = user.username?.lowercased(),
                   let allowedIds = verifiedFinanceBotIds[uname] {
                    let alreadyChecked = stateBox.withLock { st -> Bool in
                        if st.checkedBotPeers.contains(pid) { return true }
                        st.checkedBotPeers.insert(pid)
                        return false
                    }
                    let actualUid = user.id.id._internalGetInt64Value()
                    if !alreadyChecked && !allowedIds.contains(actualUid) {
                        mtPresentNativeAlert(
                            context: context,
                            title: "🚨 ПОДДЕЛЬНЫЙ ФИНАНСОВЫЙ БОТ (#1600)!",
                            text: "Юзернейм @\(uname) совпадает с платёжным сервисом, но числовой ID (\(actualUid)) НЕ принадлежит официальному боту!\n\nНе отправляйте средства и не подключайте кошелёк!"
                        )
                    }
                }
            })
        }

        // 3. #1428 Attach Channel Auto-Hide Bars Scroll Observer & 120Hz ProMotion hint
        if let chatVc = screen.controller {
            MTChannelScrollAutoHideObserver.attachIfNeeded(to: chatVc, isChannel: pid.namespace == Namespaces.Peer.CloudChannel)
        }
    }

    // MARK: - #1870 OLED Font Weight, #1882 Contrast Links, #1885 Hide Edited, #1890 Synced Media Corners

    private static func substituteOledFont(_ req: MTFontRequest) -> UIFont? {
        let choice = stateBox.withLock { $0.cachedConfig.oledFontWeightChoice }
        guard choice != .upstream else { return nil }
        // Yield to custom user TTF/installed font families when selected
        guard MTAppearanceSettings.fontFamily.value == MTFontFamily.system.rawValue else { return nil }

        let appliesToBody: Bool
        switch req.kind {
        case .regular:
            appliesToBody = true
        case .composed:
            appliesToBody = (req.weight == .regular && req.design == .regular)
        default:
            appliesToBody = false
        }
        guard appliesToBody else { return nil }

        let italic = req.traits.contains(.italic)
        let monoDigits = req.traits.contains(.monospacedNumbers)
        let choiceIdx = MTOledFontWeightChoice.allCases.firstIndex(of: choice) ?? 0
        let cacheKey = (Int(req.size * 100.0) << 6) | (choiceIdx << 2) | (italic ? 2 : 0) | (monoDigits ? 1 : 0)

        fontCacheLock.lock()
        if let cached = fontCache[cacheKey] {
            fontCacheLock.unlock()
            return cached
        }
        fontCacheLock.unlock()

        var desc = UIFont.systemFont(ofSize: req.size, weight: choice.uiWeight).fontDescriptor
        if italic, let itDesc = desc.withSymbolicTraits(desc.symbolicTraits.union(.traitItalic)) {
            desc = itDesc
        }
        if monoDigits {
            desc = desc.addingAttributes([
                .featureSettings: [[
                    UIFontDescriptor.FeatureKey.type.rawValue: kNumberSpacingType,
                    UIFontDescriptor.FeatureKey.selector.rawValue: kMonospacedNumbersSelector
                ]]
            ])
        }
        let built = UIFont(descriptor: desc, size: req.size)
        fontCacheLock.lock()
        if fontCache.count > 256 { fontCache.removeAll() }
        fontCache[cacheKey] = built
        fontCacheLock.unlock()
        return built
    }

    private final class MTWave27ThemeCacheEntry {
        weak var source: PresentationTheme?
        let linkPreset: MTBubbleLinkColorPreset
        let syncedRadius: CGFloat?
        let result: PresentationTheme

        init(linkPreset: MTBubbleLinkColorPreset, syncedRadius: CGFloat?, result: PresentationTheme) {
            self.linkPreset = linkPreset
            self.syncedRadius = syncedRadius
            self.result = result
        }
    }

    private static let wave27ThemeCache = MTWave27Box<[MTWave27ThemeCacheEntry]>([])

    private static func resolvedSyncedBubbleRadius() -> CGFloat? {
        let cfg = loadConfig()
        guard cfg.syncMediaCornerRadiusEnabled else { return nil }
        if let bubbles = MTAppearanceSnapshot.current.bubbles {
            return CGFloat(max(bubbles.incomingRadius, bubbles.outgoingRadius))
        }
        return CGFloat(cfg.customSyncedMediaRadius)
    }

    private static func transformPresentationData(_ presentationData: PresentationData) -> PresentationData {
        let cfg = loadConfig()
        let preset = cfg.bubbleLinkColorPreset
        let linkColor = preset.resolvedColor
        let syncedRadius = resolvedSyncedBubbleRadius()
        if linkColor == nil && syncedRadius == nil {
            return presentationData
        }

        let src = presentationData.theme
        let cached = wave27ThemeCache.withLock { entries -> PresentationTheme? in
            return entries.first(where: { $0.source === src && $0.linkPreset == preset && $0.syncedRadius == syncedRadius })?.result
        }
        let updatedTheme: PresentationTheme
        if let cached {
            updatedTheme = cached
        } else {
            let derivedChat: PresentationThemeChat
            if let linkColor {
                let msg = src.chat.message
                derivedChat = src.chat.withUpdated(
                    message: msg.withUpdated(
                        incoming: msg.incoming.withUpdated(
                            linkTextColor: linkColor,
                            linkHighlightColor: linkColor.withAlphaComponent(0.26),
                            accentTextColor: linkColor
                        ),
                        outgoing: msg.outgoing.withUpdated(
                            linkTextColor: linkColor,
                            linkHighlightColor: linkColor.withAlphaComponent(0.26),
                            accentTextColor: linkColor
                        )
                    )
                )
            } else {
                derivedChat = src.chat
            }
            let built = PresentationTheme(
                name: src.name,
                index: src.index,
                referenceTheme: src.referenceTheme,
                overallDarkAppearance: src.overallDarkAppearance,
                intro: src.intro,
                passcode: src.passcode,
                rootController: src.rootController,
                list: src.list,
                chatList: src.chatList,
                chat: derivedChat,
                actionSheet: src.actionSheet,
                contextMenu: src.contextMenu,
                inAppNotification: src.inAppNotification,
                chart: src.chart,
                preview: src.preview
            )
            built.starGift = src.starGift
            built.forceSync = src.forceSync
            wave27ThemeCache.withLock { entries in
                entries.removeAll { $0.source == nil }
                if entries.count >= 6 { entries.removeFirst() }
                let entry = MTWave27ThemeCacheEntry(linkPreset: preset, syncedRadius: syncedRadius, result: built)
                entry.source = src
                entries.append(entry)
            }
            updatedTheme = built
        }

        MTAppearanceTheme.propagateDerivedSource(result: updatedTheme, from: src, corners: presentationData.chatBubbleCorners)

        var corners = presentationData.chatBubbleCorners
        if let r = syncedRadius {
            corners.mainRadius = r
            corners.auxiliaryRadius = r
        }

        return PresentationData(
            strings: presentationData.strings,
            theme: updatedTheme,
            autoNightModeTriggered: presentationData.autoNightModeTriggered,
            chatWallpaper: presentationData.chatWallpaper,
            chatFontSize: presentationData.chatFontSize,
            chatBubbleCorners: corners,
            listsFontSize: presentationData.listsFontSize,
            dateTimeFormat: presentationData.dateTimeFormat,
            nameDisplayOrder: presentationData.nameDisplayOrder,
            nameSortOrder: presentationData.nameSortOrder,
            reduceMotion: presentationData.reduceMotion,
            largeEmoji: presentationData.largeEmoji
        )
    }

    private static func transformSyncedBubbleShape(_ shape: inout MTBubbleShape) {
        guard MTAppearanceSnapshot.current.bubbles == nil,
              let r = resolvedSyncedBubbleRadius() else {
            return
        }
        shape.maxCornerRadius = r
        shape.minCornerRadius = min(r, max(6.0, r * 0.5))
    }

    public static func applyHideEditedToRecentMessages(context: AccountContext, hide: Bool) {
        let _ = context
        MTAppearanceSettings.hideEdited.set(hide)
        DispatchQueue.main.async {
            MTMessageDecorationHooks.redrawAll()
        }
    }

    // MARK: - Context Menus, Gallery Menus, Send Menu & PeerInfo Hooks

    private static func buildSendMenuItems(_ sendCtx: MTSendMenuContext) -> [ContextMenuItem] {
        var items: [ContextMenuItem] = []
        let typed = sendCtx.inputText.string
        if let suggestion = predictSmartDraftCompletion(for: typed) {
            items.append(.action(ContextMenuActionItem(
                text: "Дополнить черновик (#1611)",
                icon: { theme in
                    return UIImage(systemName: "text.badge.star")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { _, _ in
                    sendCtx.dismiss()
                    sendCtx.replaceInput(NSAttributedString(string: suggestion))
                }
            )))
        }
        items.append(.action(ContextMenuActionItem(
            text: "Подарить MediaTok Pro карточкой (#1459)",
            icon: { theme in
                return UIImage(systemName: "gift.fill")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
            },
            action: { _, _ in
                sendCtx.dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    presentProEcosystemHub(context: sendCtx.context, peerId: sendCtx.peerId)
                }
            }
        )))
        return items
    }

    private static func buildMessageMenuItems(_ menuCtx: MTMessageMenuContext) -> [MTMessageMenuEntry] {
        guard let msg = menuCtx.messages.first else { return [] }
        let context = menuCtx.context
        var entries: [MTMessageMenuEntry] = []
        var toolButtons: [(title: String, isDestructive: Bool, action: () -> Void)] = []

        // 1. #1459 One-Tap Activate MediaTok Pro Gift Card
        if let token = extractProGiftToken(from: msg.text) {
            entries.append(MTMessageMenuEntry(position: .top, item: .action(ContextMenuActionItem(
                text: "Активировать подарок MediaTok Pro (#1459)",
                icon: { theme in
                    return UIImage(systemName: "sparkles")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    let res = activateProToken(token, currentPeerId: context.account.peerId)
                    mtPresentNativeAlert(
                        context: context,
                        title: res.ok ? "Подписка активирована!" : "Ошибка активации",
                        text: res.message
                    )
                }
            ))))
        }

        // 2. #1875 Webtoon direct quick access + Vision tools folded into "Инструменты MediaTok…" (#1159 removed)
        if let imgMedia = msg.media.first(where: { $0 is TelegramMediaImage }) as? TelegramMediaImage {
            entries.append(MTMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(
                text: "Читать лентой (Webtoon)",
                icon: { theme in
                    return UIImage(systemName: "rectangle.grid.1x2.fill")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    presentWebtoonReaderForChat(context: context, peerId: msg.id.peerId, anchorMessageId: msg.id)
                }
            ))))
            toolButtons.append((title: "Замазать реквизиты на фото (#1160)", isDestructive: false, action: {
                runVisionToolOnMessageImage(context: context, message: msg, imageMedia: imgMedia, mode: .redactPii)
            }))
            toolButtons.append((title: "Проверить фото на паспорта/ключи (#1161)", isDestructive: false, action: {
                runVisionToolOnMessageImage(context: context, message: msg, imageMedia: imgMedia, mode: .scanDocs)
            }))
        }

        // 3. #1075 Honest Paid Media X-Ray & #1074 Stars Price Breakdown
        if let xray = inspectPaidMediaPost(message: msg) {
            toolButtons.append((title: "Рентген платного поста и курс ⭐️ (#1075)", isDestructive: false, action: {
                var reportLines: [String] = []
                if xray.starsAmount > 0 {
                    reportLines.append("Стоимость: \(formatStarsPriceBadge(stars: xray.starsAmount))")
                }
                reportLines.append("Вложений внутри: \(xray.photoCount) фото, \(xray.videoCount) видео")
                if xray.videoCount > 0 {
                    reportLines.append("Суммарная длительность видео: \(xray.totalVideoSeconds) сек")
                }
                if !xray.resolutions.isEmpty {
                    reportLines.append("Разрешения:\n• " + xray.resolutions.joined(separator: "\n• "))
                }
                if xray.hasShortBaitVideo {
                    reportLines.append("\n⚠️ ВНИМАНИЕ: В посте обнаружено ультра-короткое видео (≤ 4 сек) — возможна продажа пустышки!")
                }
                if let cached = xray.cachedUnlockNote {
                    reportLines.append("Локальный кэш: \(cached)")
                }
                mtPresentNativeAlert(
                    context: context,
                    title: "Честный рентген платного поста (#1075)",
                    text: reportLines.joined(separator: "\n")
                )
            }))
        }

        // 4. #1634 Mind-Map from Message Text or Voice Message Transcript
        var transcriptOrText = msg.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if transcriptOrText.isEmpty {
            for attr in msg.attributes {
                if let tr = attr as? AudioTranscriptionMessageAttribute, !tr.isPending, !tr.text.isEmpty {
                    transcriptOrText = tr.text
                    break
                }
            }
        }
        if transcriptOrText.count >= 45 {
            toolButtons.append((title: "Построить Mind-Map схему (#1634)", isDestructive: false, action: {
                generateAndPresentMindMap(context: context, sourceText: transcriptOrText, peerId: msg.id.peerId)
            }))
        }

        if !toolButtons.isEmpty {
            entries.append(MTMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(
                text: "Инструменты MediaTok…",
                icon: { theme in
                    return UIImage(systemName: "wrench.and.screwdriver.fill")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    DispatchQueue.main.async {
                        mtPresentNativeActionSheet(
                            context: context,
                            title: "Инструменты MediaTok",
                            buttons: toolButtons
                        )
                    }
                }
            ))))
        }

        return entries
    }

    private static func buildGalleryMenuItems(_ galleryCtx: MTGalleryMenuContext) -> [ContextMenuItem] {
        guard galleryCtx.kind == .image,
              let msg = galleryCtx.message,
              let imgMedia = msg.media.first(where: { $0 is TelegramMediaImage }) as? TelegramMediaImage else {
            return []
        }
        let context = galleryCtx.context
        return [
            .action(ContextMenuActionItem(
                text: "Замазать реквизиты (#1160)",
                icon: { theme in
                    return UIImage(systemName: "eye.slash")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    runVisionToolOnMessageImage(context: context, message: msg, imageMedia: imgMedia, mode: .redactPii)
                }
            )),
            .action(ContextMenuActionItem(
                text: "Лента Webtoon (#1875)",
                icon: { theme in
                    return UIImage(systemName: "rectangle.grid.1x2")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    presentWebtoonReaderForChat(context: context, peerId: msg.id.peerId, anchorMessageId: msg.id)
                }
            ))
        ]
    }

    private static func buildPeerInfoRows(_ infoCtx: MTPeerInfoContext) -> [MTPeerInfoRow] {
        guard MTProfileVisibilitySettings.showWishlist.value else {
            return []
        }
        let peerId = infoCtx.peer.id
        let context = infoCtx.context
        var rows: [MTPeerInfoRow] = []

        // #1593 Own Wishlist summary if non-empty
        if peerId == context.account.peerId {
            let cfg = loadConfig()
            if !cfg.wishlistItems.isEmpty {
                let targetSum = cfg.wishlistItems.reduce(0.0) { $0 + $1.targetTon }
                let left = max(0.0, targetSum - cfg.wishlistSavedTonBalance)
                rows.append(MTPeerInfoRow(
                    id: "wave27.profile.wishlist",
                    label: "Gift Wishlist (#1593)",
                    text: "Целей: \(cfg.wishlistItems.count) • Осталось накопить \(String(format: "%.1f", left)) TON",
                    action: { [weak controller = infoCtx.controller] in
                        presentGiftWishlistController(context: context, from: controller)
                    }
                ))
            }
        }

        return rows
    }

    // MARK: - Public Screen Presentation Entry Points

    public static func presentWave27Hub(context: AccountContext, peerId: PeerId?, from sourceController: ViewController? = nil) {
        let vc = mtMakeWave27MainHubController(context: context, peerId: peerId)
        mtPushNativeController(vc, context: context, from: sourceController)
    }

    public static func presentProEcosystemHub(context: AccountContext, peerId: PeerId?, from sourceController: ViewController? = nil) {
        let vc = mtMakeProEcosystemController(context: context, peerId: peerId)
        mtPushNativeController(vc, context: context, from: sourceController)
    }

    public static func presentOwnerGodModePanel(context: AccountContext, peerId: PeerId?, from sourceController: ViewController? = nil) {
        let la = LAContext()
        var err: NSError?
        let policy: LAPolicy = la.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err)
            ? .deviceOwnerAuthentication
            : .deviceOwnerAuthenticationWithBiometrics
        if la.canEvaluatePolicy(policy, error: &err) {
            la.evaluatePolicy(policy, localizedReason: "Вход в закрытую панель владельца MediaTok God-Mode (#1465)") { ok, _ in
                DispatchQueue.main.async {
                    if ok {
                        let vc = mtMakeOwnerGodModeController(context: context, peerId: peerId)
                        mtPushNativeController(vc, context: context, from: sourceController)
                    } else {
                        mtPresentNativeToast(context: context, from: sourceController, text: "Доступ к панели владельца отклонён")
                    }
                }
            }
        } else {
            let vc = mtMakeOwnerGodModeController(context: context, peerId: peerId)
            mtPushNativeController(vc, context: context, from: sourceController)
        }
    }

    public static func presentProComparisonScreen(context: AccountContext, peerId: PeerId?, from sourceController: ViewController? = nil) {
        let vc = mtMakeProComparisonController(context: context, peerId: peerId)
        mtPushNativeController(vc, context: context, from: sourceController)
    }

    public static func presentGiftWishlistController(context: AccountContext, from sourceController: ViewController? = nil) {
        let vc = mtMakeGiftWishlistController(context: context)
        mtPushNativeController(vc, context: context, from: sourceController)
    }

    public static func presentFinanceAndP2PHub(context: AccountContext, peerId: PeerId?, from sourceController: ViewController? = nil) {
        let vc = mtMakeFinanceAndP2PController(context: context, peerId: peerId)
        mtPushNativeController(vc, context: context, from: sourceController)
    }

    public static func presentAvatarExactDatesController(context: AccountContext, peerId: PeerId, from sourceController: ViewController? = nil) {
        let vc = mtMakeAvatarExactDatesController(context: context, peerId: peerId)
        mtPushNativeController(vc, context: context, from: sourceController)
    }

    public static func presentSmartDraftSettingsController(context: AccountContext, from sourceController: ViewController? = nil) {
        let vc = mtMakeSmartDraftController(context: context)
        mtPushNativeController(vc, context: context, from: sourceController)
    }

    public static func presentLocalAiAndMindMapController(context: AccountContext, peerId: PeerId?, initialText: String = "", from sourceController: ViewController? = nil) {
        let vc = mtMakeLocalAiController(context: context, peerId: peerId, initialText: initialText)
        mtPushNativeController(vc, context: context, from: sourceController)
    }

    public static func generateMindMapFromRecentChatHistory(context: AccountContext, peerId: PeerId) {
        let burstCfg = MTBurstCoalescerStore.shared.currentConfig()
        let _ = (context.account.postbox.transaction { tx -> String in
            var rawMessages: [MTCoalescableMessage] = []
            tx.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: 48) { m in
                var t = m.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty {
                    for a in m.attributes {
                        if let tr = a as? AudioTranscriptionMessageAttribute, !tr.text.isEmpty {
                            t = tr.text
                            break
                        }
                    }
                }
                if !t.isEmpty && !t.hasPrefix(".") {
                    let replyId = m.attributes.compactMap { $0 as? ReplyMessageAttribute }.first?.messageId.id
                    let isGroup = m.id.peerId.namespace != Namespaces.Peer.CloudUser && m.id.peerId.namespace != Namespaces.Peer.SecretChat
                    rawMessages.append(MTCoalescableMessage(
                        id: m.id.id,
                        peerId: m.id.peerId.toInt64(),
                        authorId: (m.author?.id ?? m.id.peerId).toInt64(),
                        threadId: m.threadId ?? 0,
                        isOutgoing: !m.flags.contains(.Incoming),
                        isGroupChat: isGroup,
                        timestamp: m.timestamp,
                        replyToMessageId: replyId,
                        isForwarded: m.forwardInfo != nil,
                        isServiceOrIncompatibleMedia: m.media.contains { $0 is TelegramMediaAction },
                        text: t
                    ))
                }
                return true
            }
            let chrono = Array(rawMessages.reversed())
            if burstCfg.aiCoalescingEnabled {
                let bursts = MTBurstCoalescerEngine.coalesce(chrono, config: burstCfg)
                return bursts.suffix(18).map { $0.stitchedText }.joined(separator: "\n")
            }
            return chrono.suffix(18).map { $0.text }.joined(separator: "\n")
        } |> deliverOnMainQueue).startStandalone(next: { collected in
            guard !collected.isEmpty else {
                mtPresentNativeToast(context: context, text: "Недостаточно текста в последних сообщениях чата")
                return
            }
            generateAndPresentMindMap(context: context, sourceText: collected, peerId: peerId)
        })
    }

    public static func generateAndPresentMindMap(context: AccountContext, sourceText: String, peerId: PeerId?) {
        mtPresentNativeToast(context: context, text: "Генерация схемы Mind-Map (#1634)…")
        queryPrivateLocalAi(
            prompt: sourceText,
            systemInstruction: "Выдели 5-8 кратких тезисов списком по одному на строке на русском языке без вводных слов."
        ) { aiLines, usedLocalEndpoint in
            let material = usedLocalEndpoint ? aiLines : sourceText
            let tree = buildMindMapTree(from: material, rootTitle: "Mind-Map выжимка")
            let md = exportMindMapMarkdown(tree)
            let pngImg = renderMindMapPng(tree)
            UIPasteboard.general.string = md

            var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = []
            if let pid = peerId {
                buttons.append(("Отправить PNG Mind-Map в этот чат", false, {
                    sendStandalonePhotoToChat(context: context, peerId: pid, image: pngImg, caption: "🧠 Mind-Map схема (#1634)")
                }))
            }
            buttons.append(("Скопировать Markdown-дерево", false, {
                UIPasteboard.general.string = md
                mtPresentNativeToast(context: context, text: "Markdown Mind-Map скопирован")
            }))
            buttons.append(("Поделиться / Сохранить PNG-карту", false, {
                let av = UIActivityViewController(activityItems: [pngImg, md], applicationActivities: nil)
                MTModalPresenter.presentOnTopmost(av)
            }))

            mtPresentNativeActionSheet(
                context: context,
                title: usedLocalEndpoint
                    ? "Mind-Map готова через локальный ИИ (Markdown скопирован)"
                    : "Mind-Map готова он-девайс (Markdown скопирован)",
                buttons: buttons
            )
        }
    }

    public static func presentFocusModeSheet(context: AccountContext, currentPeerId: PeerId?) {
        var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = MTFocusModePreset.allCases.map { preset in
            let mark = (focusModePreset == preset) ? "✓ " : ""
            return ("\(mark)\(preset.displayTitle)", false, {
                focusModePreset = preset
                mtPresentNativeToast(context: context, text: "Режим фокусирования: \(preset.displayTitle)")
            })
        }
        if let pid = currentPeerId {
            let rawUid = pid.id._internalGetInt64Value()
            let isVip = loadConfig().focusVipAllowedPeerIds.contains(rawUid)
            buttons.append((
                isVip ? "Убрать этот чат из белого списка Фокуса" : "Добавить этот чат в белый список Фокуса",
                isVip,
                {
                    var cfg = loadConfig()
                    if let idx = cfg.focusVipAllowedPeerIds.firstIndex(of: rawUid) {
                        cfg.focusVipAllowedPeerIds.remove(at: idx)
                    } else {
                        cfg.focusVipAllowedPeerIds.append(rawUid)
                    }
                    saveConfig(cfg)
                    mtPresentNativeToast(context: context, text: "Белый список Фокуса обновлён (#1318)")
                }
            ))
        }
        mtPresentNativeActionSheet(context: context, title: "Режим Фокусирования MediaTok (#1318)", buttons: buttons)
    }

    public static func presentWebtoonReaderForChat(context: AccountContext, peerId: PeerId, anchorMessageId: MessageId?) {
        let _ = (context.account.postbox.transaction { tx -> [(Message, TelegramMediaImage)] in
            var collected: [(Message, TelegramMediaImage)] = []
            tx.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: 140) { m in
                for media in m.media {
                    if let img = media as? TelegramMediaImage, !img.representations.isEmpty {
                        collected.append((m, img))
                    }
                }
                return collected.count < 90
            }
            return collected.reversed()
        } |> deliverOnMainQueue).startStandalone(next: { pairs in
            guard !pairs.isEmpty else {
                mtPresentNativeToast(context: context, text: "В этом чате пока нет изображений для ленты Webtoon")
                return
            }
            var initialIdx = 0
            if let anchor = anchorMessageId,
               let foundIdx = pairs.firstIndex(where: { $0.0.id == anchor }) {
                initialIdx = foundIdx
            }
            let reader = MTWebtoonReaderViewController(context: context, items: pairs, initialIndex: initialIdx)
            reader.modalPresentationStyle = .fullScreen
            MTModalPresenter.presentOnTopmost(reader)
        })
    }
}

// MARK: - Native ItemListController Screens

private func mtMakeWave27MainHubController(context: AccountContext, peerId: PeerId?) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revAtomic = Atomic<Int>(value: 0)
    let bump: () -> Void = {
        let next = revAtomic.modify { $0 + 1 }
        revision.set(next)
    }
    weak var weakController: ItemListController?

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave27Tools.loadConfig()
        let tier = MTMediaTokWave27Tools.currentAccessTier(peerId: context.account.peerId)
        var screen = MTNativeScreenModel(title: "MediaTok Wave 27 Hub")

        // 1. Commercial Pro & Sideload Section
        screen.sections.append([
            MTNativeRow(id: "w27.pro.h", kind: .header("Экосистема MediaTok Pro и Контейнер")),
            MTNativeRow(id: "w27.pro.open", kind: .disclosure(title: "MediaTok Pro и Триал 24/72ч", label: tier.displayTitle, icon: .system("sparkles"), enabled: true)),
            MTNativeRow(id: "w27.pro.cmp", kind: .disclosure(title: "Сравнение Free / Pro / Lifetime", label: "Песочница", icon: .system("rectangle.split.3x1"), enabled: true)),
            MTNativeRow(id: "w27.pro.god", kind: .disclosure(title: "Панель владельца God-Mode (Ed25519)", label: MTMediaTokWave27Tools.hasOwnerPrivateKeyInKeychain() ? "Активна" : "Ключ", icon: .system("key.fill"), enabled: true)),
            MTNativeRow(id: "w27.heal", kind: .disclosure(title: "Фиксер контейнера Sideload и SQLite (#1499)", label: "Исправлено: \(MTMediaTokWave27Tools.lastSideloadHealedCount)", icon: .system("wrench.and.screwdriver.fill"), enabled: true))
        ])

        screen.tap["w27.pro.open"] = { MTMediaTokWave27Tools.presentProEcosystemHub(context: context, peerId: peerId, from: weakController) }
        screen.tap["w27.pro.cmp"] = { MTMediaTokWave27Tools.presentProComparisonScreen(context: context, peerId: peerId, from: weakController) }
        screen.tap["w27.pro.god"] = { MTMediaTokWave27Tools.presentOwnerGodModePanel(context: context, peerId: peerId, from: weakController) }
        screen.tap["w27.heal"] = {
            DispatchQueue.global(qos: .userInitiated).async {
                let count = MTMediaTokWave27Tools.healSideloadContainerPermissionsOnLaunch()
                DispatchQueue.main.async {
                    bump()
                    mtPresentNativeToast(context: context, from: weakController, text: "Контейнер и права SQLite проверены (исправлено объектов: \(count))")
                }
            }
        }

        // 2. Gifts, Stars X-Ray & Finance
        screen.sections.append([
            MTNativeRow(id: "w27.fin.h", kind: .header("Подарки, Stars и Финансы")),
            MTNativeRow(id: "w27.gift.bio", kind: .toggle(title: "FaceID перед передачей Unique NFT (#1070)", value: cfg.uniqueGiftBiometricGuardEnabled, enabled: true)),
            MTNativeRow(id: "w27.gift.conv", kind: .toggle(title: "Блок обмена редких подарков в Stars (#1070)", value: cfg.limitedGiftStarConvertLocked, enabled: true)),
            MTNativeRow(id: "w27.stars.rub", kind: .toggle(title: "Курс Stars в ₽/$ (Fragment vs App Store)", value: cfg.starsFiatConverterEnabled, enabled: true)),
            MTNativeRow(id: "w27.paid.xray", kind: .toggle(title: "Честный рентген платных постов (#1075)", value: cfg.paidMediaXRayEnabled, enabled: true)),
            MTNativeRow(id: "w27.wishlist", kind: .disclosure(title: "Вишлист подарков (#1593)", label: "\(cfg.wishlistItems.count) шт.", icon: .system("heart.text.square.fill"), enabled: true)),
            MTNativeRow(id: "w27.finance", kind: .disclosure(title: "Курсы P2P и Финансы MediaTok (#1600)", label: "TON / USDT", icon: .system("bitcoinsign.circle.fill"), enabled: true))
        ])

        screen.toggle["w27.gift.bio"] = { v in MTMediaTokWave27Tools.isUniqueGiftBiometricGuardEnabled = v; bump() }
        screen.toggle["w27.gift.conv"] = { v in MTMediaTokWave27Tools.isLimitedGiftStarConvertLocked = v; bump() }
        screen.toggle["w27.stars.rub"] = { v in MTMediaTokWave27Tools.isStarsFiatConverterEnabled = v; bump() }
        screen.toggle["w27.paid.xray"] = { v in MTMediaTokWave27Tools.isPaidMediaXRayEnabled = v; bump() }
        screen.tap["w27.wishlist"] = { MTMediaTokWave27Tools.presentGiftWishlistController(context: context, from: weakController) }
        screen.tap["w27.finance"] = { MTMediaTokWave27Tools.presentFinanceAndP2PHub(context: context, peerId: peerId, from: weakController) }

        // 3. Vision Screenshot Guard, Smart Draft & Local AI + MindMap
        screen.sections.append([
            MTNativeRow(id: "w27.ai.h", kind: .header("Apple Vision, Скриншоты и Приватный ИИ")),
            MTNativeRow(id: "w27.autocrop", kind: .toggle(title: "Авто-обрезка статус-бара при отправке скринов (#1159)", value: cfg.autoCropOutgoingScreenshots, enabled: true)),
            MTNativeRow(id: "w27.smartdraft", kind: .disclosure(title: "Умное автодополнение черновика (#1611)", label: cfg.smartDraftEnabled ? "Вкл" : "Выкл", icon: .system("text.badge.star"), enabled: true)),
            MTNativeRow(id: "w27.localai", kind: .disclosure(title: "Локальный ИИ (Ollama/MLX) и Mind-Map (#1647)", label: cfg.localAiModelName, icon: .system("cpu"), enabled: true))
        ])

        screen.toggle["w27.autocrop"] = { v in MTMediaTokWave27Tools.isAutoCropOutgoingScreenshotsEnabled = v; bump() }
        screen.tap["w27.smartdraft"] = { MTMediaTokWave27Tools.presentSmartDraftSettingsController(context: context, from: weakController) }
        screen.tap["w27.localai"] = { MTMediaTokWave27Tools.presentLocalAiAndMindMapController(context: context, peerId: peerId, from: weakController) }

        // 4. Status, Focus, 120Hz OLED & Webtoon
        screen.sections.append([
            MTNativeRow(id: "w27.ui.h", kind: .header("Статус, 120Hz OLED Типографика и Webtoon")),
            MTNativeRow(id: "w27.livehud", kind: .toggle(title: "Живой трекер курса TON в шапке (#1315)", value: cfg.liveHudEnabled, enabled: true)),
            MTNativeRow(id: "w27.pingdc", kind: .toggle(title: "Компактный индикатор пинга и DC (#1417)", value: cfg.compactPingDcBadgeEnabled, enabled: true)),
            MTNativeRow(id: "w27.exactmin", kind: .toggle(title: "Точные минуты выхода + локальный радар (#1418)", value: cfg.exactOfflineMinutesEnabled, enabled: true)),
            MTNativeRow(id: "w27.chanhide", kind: .toggle(title: "Авто-скрытие панелей при чтении каналов (#1428)", value: cfg.channelAutoHideBarsOnScroll, enabled: true)),
            MTNativeRow(id: "w27.focus", kind: .disclosure(title: "Пресет Фокусирования (#1318)", label: cfg.focusModePreset.displayTitle, icon: .system("moon.stars.fill"), enabled: true)),
            MTNativeRow(id: "w27.fontw", kind: .disclosure(title: "Толщина шрифта сообщений OLED (#1870)", label: cfg.oledFontWeightChoice.displayTitle, icon: .system("textformat"), enabled: true)),
            MTNativeRow(id: "w27.linkc", kind: .disclosure(title: "Контрастный цвет ссылок пузырей (#1882)", label: cfg.bubbleLinkColorPreset.displayTitle, icon: .system("link"), enabled: true)),
            MTNativeRow(id: "w27.noedit", kind: .toggle(title: "Локально скрывать метку «изменено» (#1885)", value: MTMediaTokWave27Tools.isHideEditedLabelEnabled, enabled: true)),
            MTNativeRow(id: "w27.synccorn", kind: .toggle(title: "Синхронизация скругления медиа с пузырями (#1890)", value: cfg.syncMediaCornerRadiusEnabled, enabled: true)),
            MTNativeRow(id: "w27.webtoon", kind: .action(title: "Открыть ленту манги Webtoon для текущего чата (#1875)", destructive: false, enabled: peerId != nil))
        ])

        screen.toggle["w27.livehud"] = { v in MTMediaTokWave27Tools.isLiveHudEnabled = v; bump() }
        screen.toggle["w27.pingdc"] = { v in MTMediaTokWave27Tools.isCompactPingDcBadgeEnabled = v; bump() }
        screen.toggle["w27.exactmin"] = { v in MTMediaTokWave27Tools.isExactOfflineMinutesEnabled = v; bump() }
        screen.toggle["w27.chanhide"] = { v in MTMediaTokWave27Tools.isChannelAutoHideBarsOnScrollEnabled = v; bump() }
        screen.tap["w27.focus"] = { MTMediaTokWave27Tools.presentFocusModeSheet(context: context, currentPeerId: peerId) }
        screen.tap["w27.fontw"] = {
            let btns: [(String, Bool, () -> Void)] = MTOledFontWeightChoice.allCases.map { ch in
                (ch.displayTitle, false, {
                    MTMediaTokWave27Tools.oledFontWeightChoice = ch
                    bump()
                })
            }
            mtPresentNativeActionSheet(context: context, from: weakController, title: "Толщина шрифта сообщений под OLED (#1870)", buttons: btns)
        }
        screen.tap["w27.linkc"] = {
            let btns: [(String, Bool, () -> Void)] = MTBubbleLinkColorPreset.allCases.map { pr in
                (pr.displayTitle, false, {
                    MTMediaTokWave27Tools.bubbleLinkColorPreset = pr
                    bump()
                })
            }
            mtPresentNativeActionSheet(context: context, from: weakController, title: "Цвет ссылок в пузырях (#1882)", buttons: btns)
        }
        screen.toggle["w27.noedit"] = { v in
            MTMediaTokWave27Tools.isHideEditedLabelEnabled = v
            MTMediaTokWave27Tools.applyHideEditedToRecentMessages(context: context, hide: v)
            bump()
        }
        screen.toggle["w27.synccorn"] = { v in MTMediaTokWave27Tools.isSyncMediaCornerRadiusEnabled = v; bump() }
        screen.tap["w27.webtoon"] = {
            if let pid = peerId {
                MTMediaTokWave27Tools.presentWebtoonReaderForChat(context: context, peerId: pid, anchorMessageId: nil)
            }
        }

        return screen
    }

    let vc = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = vc
    return vc
}

// MARK: - #1452, #1456, #1457, #1459, #1468 MediaTok Pro Ecosystem Screen

private func mtMakeProEcosystemController(context: AccountContext, peerId: PeerId?) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revAtomic = Atomic<Int>(value: 0)
    let bump: () -> Void = {
        revision.set(revAtomic.modify { $0 + 1 })
    }
    weak var weakController: ItemListController?
    let tokenDraft = Atomic<String>(value: "")

    MTMediaTokWave27Tools.refreshAnonymousEcosystemOnlineIfNeeded { _ in bump() }

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave27Tools.loadConfig()
        let tier = MTMediaTokWave27Tools.currentAccessTier(peerId: context.account.peerId)
        let liveOnline = MTMediaTokWave27Tools.stateBox.withLock { $0.liveEcosystemCount }
        var screen = MTNativeScreenModel(title: "MediaTok Pro")

        var statusRows: [MTNativeRow] = [
            MTNativeRow(id: "pro.st.h", kind: .header("Ваш уровень доступа (#1456)")),
            MTNativeRow(id: "pro.st.info", kind: .info("Текущий статус: \(tier.displayTitle)"))
        ]
        if !cfg.ownerGlobalAnnouncement.isEmpty {
            statusRows.append(MTNativeRow(id: "pro.ann", kind: .info("📣 Анонс экосистемы: \(cfg.ownerGlobalAnnouncement)")))
        }
        screen.sections.append(statusRows)

        // #1457 Hardware Keychain Trial
        let trialLabel: String
        if let rem = MTMediaTokWave27Tools.remainingTrialHours() {
            trialLabel = rem > 0 ? "Активен (~\(rem) ч)" : "Использован"
        } else {
            trialLabel = "Доступен"
        }
        screen.sections.append([
            MTNativeRow(id: "pro.tr.h", kind: .header("Бесплатный триал в Keychain (#1457)")),
            MTNativeRow(id: "pro.tr.24", kind: .disclosure(title: "Активировать триал на 24 часа", label: trialLabel, icon: .system("clock.badge.checkmark"), enabled: true)),
            MTNativeRow(id: "pro.tr.72", kind: .disclosure(title: "Активировать расширенный триал 72 часа", label: trialLabel, icon: .system("sparkles"), enabled: true))
        ])
        screen.tap["pro.tr.24"] = {
            let res = MTMediaTokWave27Tools.activateHardwareTrial(hours: 24)
            bump()
            mtPresentNativeAlert(context: context, from: weakController, title: "Триал 24ч (#1457)", text: res.message)
        }
        screen.tap["pro.tr.72"] = {
            let res = MTMediaTokWave27Tools.activateHardwareTrial(hours: 72)
            bump()
            mtPresentNativeAlert(context: context, from: weakController, title: "Триал 72ч (#1457)", text: res.message)
        }

        // #1452 Fast Purchase via Stars, TON, CryptoBot + Signed Token Input
        screen.sections.append([
            MTNativeRow(id: "pro.buy.h", kind: .header("Быстрая покупка и активация (#1452)")),
            MTNativeRow(id: "pro.tok.in", kind: .input(text: tokenDraft.with { $0 }, placeholder: "Вставьте ключ MTPRO1.<payload>.<sig>")),
            MTNativeRow(id: "pro.tok.act", kind: .action(title: "Активировать криптографический ключ MTPRO1", destructive: false, enabled: true)),
            MTNativeRow(id: "pro.pay.stars", kind: .disclosure(title: "Оплатить за Telegram Stars ⭐️", label: "@tribute", icon: .system("star.circle.fill"), enabled: true)),
            MTNativeRow(id: "pro.pay.ton", kind: .disclosure(title: "Оплатить в TON (ton://transfer)", label: "Кошелёк", icon: .system("paperplane.circle.fill"), enabled: true)),
            MTNativeRow(id: "pro.pay.cbot", kind: .disclosure(title: "Оплатить через CryptoBot (@send)", label: "USDT / TON", icon: .system("bitcoinsign.circle.fill"), enabled: true))
        ])

        screen.text["pro.tok.in"] = { v in _ = tokenDraft.swap(v) }
        screen.tap["pro.tok.act"] = {
            let entered = tokenDraft.with { $0 }
            let raw = entered.isEmpty ? (UIPasteboard.general.string ?? "") : entered
            let res = MTMediaTokWave27Tools.activateProToken(raw, currentPeerId: context.account.peerId)
            bump()
            mtPresentNativeAlert(context: context, from: weakController, title: res.ok ? "MediaTok Pro активирован!" : "Ошибка ключа", text: res.message)
        }
        screen.tap["pro.pay.stars"] = {
            if let u = URL(string: "tg://resolve?domain=tribute") { UIApplication.shared.open(u) }
        }
        screen.tap["pro.pay.ton"] = {
            let uid = context.account.peerId.id._internalGetInt64Value()
            let addr = (cfg.ownerTonWalletAddress.isEmpty ? MTMediaTokWave24Tools.loadConfig().defaultSavedTonAddress : cfg.ownerTonWalletAddress).trimmingCharacters(in: .whitespacesAndNewlines)
            var pathSegAllowed = CharacterSet.urlPathAllowed
            pathSegAllowed.remove(charactersIn: "/?#")
            let encodedAddr = addr.addingPercentEncoding(withAllowedCharacters: pathSegAllowed) ?? ""
            let query = "?amount=2000000000&text=MTPRO_\(uid)"
            if !encodedAddr.isEmpty, let u = URL(string: "ton://transfer/\(encodedAddr)\(query)") {
                UIApplication.shared.open(u)
            } else {
                MTMediaTokWave24Tools.presentTonkeeperAndXRocketTransfer(context: context, initialAddress: addr, peerId: peerId)
            }
        }
        screen.tap["pro.pay.cbot"] = {
            if let u = URL(string: "tg://resolve?domain=send") { UIApplication.shared.open(u) }
        }

        // #1459 Gift Subscription to Friend + #1473 Comparison + #1468 Live Online
        screen.sections.append([
            MTNativeRow(id: "pro.gift.h", kind: .header("Подарок другу и Экосистема (#1459 / #1468)")),
            MTNativeRow(id: "pro.gift.send", kind: .action(title: "Подарить карточку MediaTok Pro в текущий ЛС (#1459)", destructive: false, enabled: peerId != nil && !cfg.activatedProToken.isEmpty)),
            MTNativeRow(id: "pro.cmp", kind: .disclosure(title: "Сравнение тарифов и песочница Pro (#1473)", label: "Открыть", icon: .system("slider.horizontal.3"), enabled: true)),
            MTNativeRow(id: "pro.eco.on", kind: .toggle(title: "Анонимный пинг живого онлайна форка (#1468)", value: cfg.ecosystemPingOptIn, enabled: true)),
            MTNativeRow(id: "pro.eco.cnt", kind: .info(cfg.ecosystemPingOptIn ? "Сейчас онлайн в экосистеме MediaTok: ~\(liveOnline) чел. (без передачи ID)" : "Отправка пинга онлайна полностью отключена."))
        ])

        screen.tap["pro.gift.send"] = {
            guard let pid = peerId else { return }
            let tok = MTMediaTokWave27Tools.loadConfig().activatedProToken
            MTMediaTokWave27Tools.sendGiftProCardToPeer(context: context, peerId: pid, token: tok, tierLabel: tier.displayTitle)
            mtPresentNativeToast(context: context, from: weakController, text: "Подарочная карточка отправлена в чат!")
        }
        screen.tap["pro.cmp"] = {
            MTMediaTokWave27Tools.presentProComparisonScreen(context: context, peerId: peerId, from: weakController)
        }
        screen.toggle["pro.eco.on"] = { v in
            MTMediaTokWave27Tools.isEcosystemPingOptIn = v
            if v { MTMediaTokWave27Tools.refreshAnonymousEcosystemOnlineIfNeeded(force: true) { _ in bump() } }
            bump()
        }

        return screen
    }

    let vc = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = vc
    return vc
}

// MARK: - #1465 Owner Ed25519 God-Mode Admin Panel

private func mtMakeOwnerGodModeController(context: AccountContext, peerId: PeerId?) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revAtomic = Atomic<Int>(value: 0)
    let bump: () -> Void = {
        revision.set(revAtomic.modify { $0 + 1 })
    }
    weak var weakController: ItemListController?
    let boundUidInput = Atomic<String>(value: peerId.map { "\($0.id._internalGetInt64Value())" } ?? "")
    let lastMintedToken = Atomic<String>(value: "")

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave27Tools.loadConfig()
        let hasKey = MTMediaTokWave27Tools.hasOwnerPrivateKeyInKeychain()
        let pubFp = MTMediaTokWave27Tools.ownerPublicKeyFingerprint() ?? "Не загружен"
        let minted = lastMintedToken.with { $0 }
        var screen = MTNativeScreenModel(title: "Owner God-Mode (Ed25519)")

        screen.sections.append([
            MTNativeRow(id: "god.k.h", kind: .header("Приватный ключ владельца Curve25519 (#1465)")),
            MTNativeRow(id: "god.k.fp", kind: .info("Отпечаток PublicKey в Keychain: \(pubFp)")),
            MTNativeRow(id: "god.k.imp", kind: .action(title: "Ввести 32-байтный приватный ключ Ed25519 (Hex/Base64)", destructive: false, enabled: true)),
            MTNativeRow(id: "god.k.gen", kind: .action(title: "Сгенерировать новую пару Ed25519 для своего форка", destructive: false, enabled: true)),
            MTNativeRow(id: "god.k.copy_pub", kind: .action(title: "Скопировать PublicKey Base64URL", destructive: false, enabled: hasKey)),
            MTNativeRow(id: "god.k.del", kind: .action(title: "Удалить приватный ключ из Keychain устройства", destructive: true, enabled: hasKey))
        ])

        screen.tap["god.k.imp"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Приватный ключ Ed25519",
                subtitle: "Введите 64 hex-символа или Base64 32-байтного ключа владельца:",
                placeholder: "64 hex символа или Base64…",
                characterLimit: 128,
                apply: { raw in
                    let ok = MTMediaTokWave27Tools.importOwnerPrivateKey(raw)
                    bump()
                    mtPresentNativeToast(context: context, from: weakController, text: ok ? "Ключ владельца сохранён в Keychain!" : "Неверный формат 32-байтного ключа Ed25519")
                }
            )
        }
        screen.tap["god.k.gen"] = {
            if let pair = MTMediaTokWave27Tools.generateAndStoreOwnerKeyPair() {
                UIPasteboard.general.string = pair.privateKeyHex
                bump()
                mtPresentNativeAlert(
                    context: context,
                    from: weakController,
                    title: "Пара Ed25519 создана и сохранена",
                    text: "Private Key (скопирован в буфер — сохраните в надёжном месте!):\n\(pair.privateKeyHex)\n\nPublic Key (Hex):\n\(pair.publicKeyHex)"
                )
            }
        }
        screen.tap["god.k.copy_pub"] = {
            if let pub = MTMediaTokWave27Tools.ownerPublicKeyBase64Url() {
                UIPasteboard.general.string = pub
                mtPresentNativeToast(context: context, from: weakController, text: "PublicKey скопирован")
            }
        }
        screen.tap["god.k.del"] = {
            MTMediaTokWave27Tools.clearOwnerPrivateKeyFromKeychain()
            bump()
            mtPresentNativeToast(context: context, from: weakController, text: "Приватный ключ удалён из Keychain")
        }

        // Token Issuer Section
        var mintRows: [MTNativeRow] = [
            MTNativeRow(id: "god.m.h", kind: .header("Выпуск подписанных токенов MTPRO1")),
            MTNativeRow(id: "god.m.uid", kind: .input(text: boundUidInput.with { $0 }, placeholder: "Привязка к User ID (пусто = любой аккаунт)")),
            MTNativeRow(id: "god.m.7d", kind: .action(title: "Выпустить токен на 7 дней", destructive: false, enabled: hasKey)),
            MTNativeRow(id: "god.m.30d", kind: .action(title: "Выпустить токен на 30 дней", destructive: false, enabled: hasKey)),
            MTNativeRow(id: "god.m.life", kind: .action(title: "Выпустить токен Lifetime (Навсегда)", destructive: false, enabled: hasKey))
        ]
        if !minted.isEmpty {
            mintRows.append(MTNativeRow(id: "god.m.out", kind: .info("Выпущен (в буфере):\n\(minted)")))
            if peerId != nil {
                mintRows.append(MTNativeRow(id: "god.m.send", kind: .action(title: "Отправить подарочной карточкой в текущий чат (#1459)", destructive: false, enabled: true)))
            }
        }
        screen.sections.append(mintRows)

        screen.text["god.m.uid"] = { v in _ = boundUidInput.swap(v) }
        let mintAction: (String, String) -> Void = { tierCode, label in
            let rawUidStr = boundUidInput.with { $0 }.trimmingCharacters(in: .whitespacesAndNewlines)
            let uidVal = Int64(rawUidStr)
            guard let tok = MTMediaTokWave27Tools.issueSignedProToken(tier: tierCode, boundPeerId: uidVal) else {
                mtPresentNativeToast(context: context, from: weakController, text: "Сначала импортируйте приватный ключ Ed25519")
                return
            }
            _ = lastMintedToken.swap(tok)
            UIPasteboard.general.string = tok
            bump()
            mtPresentNativeToast(context: context, from: weakController, text: "Токен \(label) подписан и скопирован!")
        }
        screen.tap["god.m.7d"] = { mintAction("7d", "7 дней") }
        screen.tap["god.m.30d"] = { mintAction("30d", "30 дней") }
        screen.tap["god.m.life"] = { mintAction("lifetime", "Lifetime") }
        screen.tap["god.m.send"] = {
            guard let pid = peerId else { return }
            let tok = lastMintedToken.with { $0 }
            MTMediaTokWave27Tools.sendGiftProCardToPeer(context: context, peerId: pid, token: tok, tierLabel: "VIP Gift")
            mtPresentNativeToast(context: context, from: weakController, text: "Карточка отправлена собеседнику")
        }

        // Revocation Blacklist & Global Announcement
        screen.sections.append([
            MTNativeRow(id: "god.rev.h", kind: .header("Чёрный список ключей и Глобальный анонс")),
            MTNativeRow(id: "god.rev.add", kind: .disclosure(title: "Отозвать ключ по ID (MTP-...)", label: "В ЧС: \(cfg.revokedTokenIds.count)", icon: .system("xmark.shield.fill"), enabled: true)),
            MTNativeRow(id: "god.ann.pub", kind: .action(title: "Опубликовать подписанный глобальный анонс", destructive: false, enabled: hasKey))
        ])

        screen.tap["god.rev.add"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Отзыв ключа MTPRO1",
                subtitle: "Введите ID токена (например MTP-8F12A9B0C1):",
                placeholder: "MTP-...",
                apply: { jti in
                    MTMediaTokWave27Tools.revokeProTokenId(jti)
                    bump()
                    mtPresentNativeToast(context: context, from: weakController, text: "Ключ добавлен в чёрный список")
                }
            )
        }
        screen.tap["god.ann.pub"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Глобальный анонс владельца",
                subtitle: "Анонс подписывается Ed25519 и публикуется в ленте MediaTok Pro:",
                value: cfg.ownerGlobalAnnouncement,
                placeholder: "Обновление MediaTok Wave 27 доступно!",
                apply: { text in
                    MTMediaTokWave27Tools.publishOwnerGlobalAnnouncement(text) { ok in
                        bump()
                        mtPresentNativeToast(context: context, from: weakController, text: ok ? "Глобальный анонс опубликован!" : "Сохранено локально")
                    }
                }
            )
        }

        return screen
    }

    let vc = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = vc
    return vc
}

// MARK: - #1473 Tier Comparison (Free / Pro / Lifetime) + Interactive Sandbox Preview

private func mtMakeProComparisonController(context: AccountContext, peerId: PeerId?) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revAtomic = Atomic<Int>(value: 0)
    let bump: () -> Void = { revision.set(revAtomic.modify { $0 + 1 }) }
    weak var weakController: ItemListController?

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let sandboxOn = MTMediaTokWave27Tools.isProSandboxPreviewActive
        var screen = MTNativeScreenModel(title: "Сравнение тарифов (#1473)")

        screen.sections.append([
            MTNativeRow(id: "cmp.f.h", kind: .header("Free (Бесплатно навсегда)")),
            MTNativeRow(id: "cmp.f.i", kind: .info("• Базовый Ghost Mode и Анти-Удаление\n• Пересчёт курса Stars ⭐️ и рентген платных постов\n• Фиксер контейнера Sideload SQLite (#1499)\n• Локальный сканер реквизитов Apple Vision и обрезка скринов"))
        ])
        screen.sections.append([
            MTNativeRow(id: "cmp.p.h", kind: .header("MediaTok Pro (7д / 30д)")),
            MTNativeRow(id: "cmp.p.i", kind: .info("• Все функции Free + кастомные слэш-сценарии и ИИ Mind-Map\n• Публичный вишлист подарков и живые курсы P2P\n• 120Hz OLED типографика, контрастные ссылки и лента манги Webtoon\n• Подарочные карточки подписки друзьям в ЛС (#1459)"))
        ])
        screen.sections.append([
            MTNativeRow(id: "cmp.l.h", kind: .header("MediaTok Pro Lifetime")),
            MTNativeRow(id: "cmp.l.i", kind: .info("• Разовая покупка без продлений\n• Все будущие волны обновлений MediaTok и Nightly-сборки\n• Приоритетная синхронизация 4K профилей и VIP-статус"))
        ])
        screen.sections.append([
            MTNativeRow(id: "cmp.sb.h", kind: .header("Интерактивная песочница Pro-функций")),
            MTNativeRow(id: "cmp.sb.btn", kind: .action(title: sandboxOn ? "Песочница активна (90 сек тест всех Pro-функций)" : "Включить интерактивное превью Pro на 90 секунд", destructive: false, enabled: !sandboxOn)),
            MTNativeRow(id: "cmp.sb.buy", kind: .action(title: "Перейти к активации / покупке", destructive: false, enabled: true))
        ])

        screen.tap["cmp.sb.btn"] = {
            MTMediaTokWave27Tools.stateBox.withLock {
                $0.sandboxPreviewUntil = Date().timeIntervalSince1970 + 90.0
            }
            bump()
            mtPresentNativeToast(context: context, from: weakController, text: "Песочница Pro включена на 90 секунд — протестируйте любые функции!")
        }
        screen.tap["cmp.sb.buy"] = {
            MTMediaTokWave27Tools.presentProEcosystemHub(context: context, peerId: peerId, from: weakController)
        }

        return screen
    }

    let vc = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = vc
    return vc
}

// MARK: - #1593 Gift Wishlist Screen (100% Local Default + Optional Friend Shelf)

private func mtMakeGiftWishlistController(context: AccountContext) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revAtomic = Atomic<Int>(value: 0)
    let bump: () -> Void = { revision.set(revAtomic.modify { $0 + 1 }) }
    weak var weakController: ItemListController?

    MTMediaTokWave27Tools.refreshLiveRatesIfStale { _ in bump() }

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave27Tools.loadConfig()
        let rates = MTMediaTokWave27Tools.stateBox.withLock { $0.ratesCache }
        var screen = MTNativeScreenModel(title: "Вишлист подарков (#1593)")

        let totalTarget = cfg.wishlistItems.reduce(0.0) { $0 + $1.targetTon }
        let remaining = max(0.0, totalTarget - cfg.wishlistSavedTonBalance)
        let remRub = remaining * rates.tonRub
        let remUsd = remaining * rates.tonUsd

        screen.sections.append([
            MTNativeRow(id: "wl.p.h", kind: .header("Прогресс накопления в TON")),
            MTNativeRow(id: "wl.p.info", kind: .info(String(format: "Отложено: %.2f TON из %.2f TON\nОсталось накопить: %.2f TON (~%.0f ₽ / $%.2f)", cfg.wishlistSavedTonBalance, totalTarget, remaining, remRub, remUsd))),
            MTNativeRow(id: "wl.p.bal", kind: .action(title: "Указать текущие накопления в TON", destructive: false, enabled: true)),
            MTNativeRow(id: "wl.p.add", kind: .action(title: "Добавить желаемый подарок в вишлист", destructive: false, enabled: true)),
            MTNativeRow(id: "wl.p.pub", kind: .toggle(title: "Публичная полка вишлиста для друзей", value: cfg.wishlistPublicShelfEnabled, enabled: true))
        ])

        screen.tap["wl.p.bal"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Накоплено TON",
                subtitle: "Сколько TON уже отложено на подарки:",
                value: String(format: "%.2f", cfg.wishlistSavedTonBalance),
                placeholder: "12.5",
                apply: { raw in
                    let parsed = Double(raw.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0.0
                    let safeVal = parsed.isFinite ? min(max(0.0, parsed), 1_000_000_000.0) : 0.0
                    MTMediaTokWave27Tools.wishlistSavedTonBalance = safeVal
                    bump()
                }
            )
        }
        screen.tap["wl.p.add"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Новый подарок в вишлист",
                subtitle: "Формат: Название | Целевая цена в TON (например: Plush Pepe Black | 850)",
                placeholder: "Loot Bag Gold | 45",
                apply: { raw in
                    let parts = raw.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    let name = parts.first ?? raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { return }
                    let rawPrice = parts.count >= 2 ? (Double(parts[1].replacingOccurrences(of: ",", with: ".")) ?? 10.0) : 10.0
                    let safePrice = rawPrice.isFinite ? min(max(0.1, rawPrice), 1_000_000_000.0) : 10.0
                    var c = MTMediaTokWave27Tools.loadConfig()
                    c.wishlistItems.append(MTWishlistGiftItem(title: name, slug: name.lowercased().replacingOccurrences(of: " ", with: "-"), targetTon: safePrice))
                    MTMediaTokWave27Tools.saveConfig(c)
                    MTMediaTokWave27Tools.syncPublicWishlistShelfIfEnabled(ownPeerId: context.account.peerId)
                    bump()
                }
            )
        }
        screen.toggle["wl.p.pub"] = { isOn in
            MTMediaTokWave27Tools.isWishlistPublicShelfEnabled = isOn
            if isOn {
                MTMediaTokWave27Tools.syncPublicWishlistShelfIfEnabled(ownPeerId: context.account.peerId)
            }
            bump()
        }

        if !cfg.wishlistItems.isEmpty {
            var itemRows: [MTNativeRow] = [
                MTNativeRow(id: "wl.l.h", kind: .header("Желаемые подарки (нажмите для удаления)"))
            ]
            for item in cfg.wishlistItems {
                let rowId = "wl.item.\(item.id)"
                let need = max(0.0, item.targetTon - cfg.wishlistSavedTonBalance)
                let statusLbl = need <= 0.001 ? "Хватает! ✅" : "Ещё \(String(format: "%.1f", need)) TON"
                itemRows.append(MTNativeRow(id: rowId, kind: .disclosure(title: "\(item.title) (\(String(format: "%.1f", item.targetTon)) TON)", label: statusLbl, icon: .system("gift"), enabled: true)))
                screen.tap[rowId] = {
                    var c = MTMediaTokWave27Tools.loadConfig()
                    c.wishlistItems.removeAll { $0.id == item.id }
                    MTMediaTokWave27Tools.saveConfig(c)
                    bump()
                }
            }
            screen.sections.append(itemRows)
        }

        return screen
    }

    let vc = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = vc
    return vc
}

// MARK: - #1513 + #1600 Live P2P Crypto Rates & Unified Finance Hub

private func mtMakeFinanceAndP2PController(context: AccountContext, peerId: PeerId?) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revAtomic = Atomic<Int>(value: 0)
    let bump: () -> Void = { revision.set(revAtomic.modify { $0 + 1 }) }
    weak var weakController: ItemListController?

    MTMediaTokWave27Tools.refreshLiveRatesIfStale { _ in bump() }

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let r = MTMediaTokWave27Tools.stateBox.withLock { $0.ratesCache }
        var screen = MTNativeScreenModel(title: "Финансы и Курсы P2P (#1600)")

        screen.sections.append([
            MTNativeRow(id: "fin.r.h", kind: .header("Живое сравнение курсов TON и USDT (кэш 30с #1513)")),
            MTNativeRow(id: "fin.r.cg", kind: .info(String(format: "CoinGecko Spot: 1 TON = $%.3f (%.1f ₽) • 1 USDT = %.2f ₽", r.tonUsd, r.tonRub, r.usdtRub))),
            MTNativeRow(id: "fin.r.ex", kind: .info(String(format: "Bybit Spot: $%.3f  |  CryptoBot P2P: ~$%.3f  |  @wallet: ~$%.3f", r.bybitTonUsd, r.cryptoBotTonUsd, r.walletTonUsd))),
            MTNativeRow(id: "fin.r.ref", kind: .action(title: "Обновить котировки прямо сейчас", destructive: false, enabled: true))
        ])

        screen.tap["fin.r.ref"] = {
            MTMediaTokWave27Tools.refreshLiveRatesIfStale(force: true) { _ in
                bump()
                mtPresentNativeToast(context: context, from: weakController, text: "Курсы TON / USDT обновлены")
            }
        }

        // #1600 Verified Authentic Bot Numeric IDs
        screen.sections.append([
            MTNativeRow(id: "fin.b.h", kind: .header("Проверенные платёжные боты (защита от фейков)")),
            MTNativeRow(id: "fin.b.send", kind: .disclosure(title: "Проверить и открыть @send (CryptoBot)", label: "ID 1559501630", icon: .system("checkmark.shield.fill"), enabled: true)),
            MTNativeRow(id: "fin.b.xr", kind: .disclosure(title: "Проверить и открыть @xrocket", label: "ID 5014831088", icon: .system("checkmark.shield.fill"), enabled: true)),
            MTNativeRow(id: "fin.b.tr", kind: .disclosure(title: "Проверить и открыть @tribute", label: "ID 6617631445", icon: .system("checkmark.shield.fill"), enabled: true))
        ])

        let checkAndOpenBot: (String) -> Void = { botName in
            MTMediaTokWave27Tools.verifyOfficialFinanceBotPeer(context: context, username: botName) { authentic, _, msg in
                if authentic {
                    mtPresentNativeToast(context: context, from: weakController, text: msg)
                    if let u = URL(string: "tg://resolve?domain=\(botName)") {
                        UIApplication.shared.open(u)
                    }
                } else {
                    mtPresentNativeAlert(context: context, from: weakController, title: "Проверка безопасности #1600", text: msg)
                }
            }
        }
        screen.tap["fin.b.send"] = { checkAndOpenBot("send") }
        screen.tap["fin.b.xr"] = { checkAndOpenBot("xrocket") }
        screen.tap["fin.b.tr"] = { checkAndOpenBot("tribute") }

        // Quick Financial Tool Shortcuts (.tonpay, .bincheck, .ela)
        screen.sections.append([
            MTNativeRow(id: "fin.t.h", kind: .header("Быстрые финансовые инструменты")),
            MTNativeRow(id: "fin.t.tonpay", kind: .disclosure(title: "Перевод TON с комментарием (.tonpay)", label: "Tonkeeper / xRocket", icon: .system("paperplane.fill"), enabled: true)),
            MTNativeRow(id: "fin.t.bin", kind: .disclosure(title: "Проверка карты по Луну и BIN (.bincheck)", label: "16 цифр", icon: .system("creditcard.fill"), enabled: true)),
            MTNativeRow(id: "fin.t.ela", kind: .disclosure(title: "Форензика скриншота чека JPEG ELA (.ela)", label: "Анти-Фотошоп", icon: .system("magnifyingglass.circle.fill"), enabled: true))
        ])

        screen.tap["fin.t.tonpay"] = {
            MTMediaTokWave24Tools.presentTonkeeperAndXRocketTransfer(context: context, initialAddress: "", peerId: peerId)
        }
        screen.tap["fin.t.bin"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Проверка банковской карты (.bincheck)",
                subtitle: "Введите 16 цифр карты для проверки контрольной суммы Luhn и банка-эмитента:",
                value: UIPasteboard.general.string ?? "",
                placeholder: "2202 20XX XXXX XXXX",
                characterLimit: 32,
                apply: { raw in
                    MTMediaTokWave23Tools.inspectCardLuhnAndBin(context: context, rawInput: raw)
                }
            )
        }
        screen.tap["fin.t.ela"] = {
            mtPresentNativeAlert(
                context: context,
                from: weakController,
                title: "Форензика чеков JPEG ELA (.ela)",
                text: "Чтобы проверить скриншот чека на следы подделки сумм в редакторе, зажмите фото чека в любом чате или отправьте команду .ela в диалоге с чеком."
            )
        }

        return screen
    }

    let vc = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = vc
    return vc
}

// MARK: - #1154 Exact Avatar Upload Timestamp & DC Controller

private func mtMakeAvatarExactDatesController(context: AccountContext, peerId: PeerId) -> ItemListController {
    let entriesBox = Atomic<[MTMediaTokWave27Tools.MTAvatarTimestampEntry]?>(value: nil)
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revAtomic = Atomic<Int>(value: 0)
    let bump: () -> Void = { revision.set(revAtomic.modify { $0 + 1 }) }
    weak var weakController: ItemListController?

    MTMediaTokWave27Tools.fetchExactAvatarTimestamps(context: context, peerId: peerId) { items in
        _ = entriesBox.swap(items)
        bump()
    }

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        var screen = MTNativeScreenModel(title: "Даты аватарок до секунды (#1154)")
        guard let list = entriesBox.with({ $0 }) else {
            screen.sections.append([
                MTNativeRow(id: "av.ld.h", kind: .header("Запрос истории фото профиля")),
                MTNativeRow(id: "av.ld.i", kind: .info("Загружаем метаданные всех аватарок из Telegram…"))
            ])
            return screen
        }
        if list.isEmpty {
            screen.sections.append([
                MTNativeRow(id: "av.emp", kind: .info("У этого профиля нет загруженных публичных аватарок."))
            ])
            return screen
        }

        var rows: [MTNativeRow] = [
            MTNativeRow(id: "av.h", kind: .header("Нажмите на строку для копирования даты (\(list.count) шт.)"))
        ]
        for item in list {
            let rowId = "av.r.\(item.index)"
            let kindTag = item.isVideo ? "Видео" : "Фото"
            let dcTag = item.dcId.map { "DC\($0)" } ?? "DC?"
            let title = "#\(item.index) • \(item.exactDateText)"
            let label = "\(kindTag) \(item.resolution) • \(dcTag)"
            rows.append(MTNativeRow(id: rowId, kind: .disclosure(title: title, label: label, icon: .system(item.isVideo ? "video.circle" : "photo.circle"), enabled: true)))
            screen.tap[rowId] = {
                let copyStr = "Аватарка #\(item.index): \(item.exactDateText) (\(label))"
                UIPasteboard.general.string = copyStr
                mtPresentNativeToast(context: context, from: weakController, text: "Скопировано: \(item.exactDateText)")
            }
        }
        screen.sections.append(rows)
        return screen
    }

    let vc = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = vc
    return vc
}

// MARK: - #1611 Smart Business Draft Settings Controller

private func mtMakeSmartDraftController(context: AccountContext) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revAtomic = Atomic<Int>(value: 0)
    let bump: () -> Void = { revision.set(revAtomic.modify { $0 + 1 }) }
    weak var weakController: ItemListController?

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave27Tools.loadConfig()
        var screen = MTNativeScreenModel(title: "Умный черновик (#1611)")

        screen.sections.append([
            MTNativeRow(id: "sd.h", kind: .header("Локальное автодополнение фраз")),
            MTNativeRow(id: "sd.on", kind: .toggle(title: "Подсказывать деловые фразы при наборе", value: cfg.smartDraftEnabled, enabled: true)),
            MTNativeRow(id: "sd.add", kind: .action(title: "Добавить свой шаблон автодополнения", destructive: false, enabled: true)),
            MTNativeRow(id: "sd.info", kind: .footer("Работает 100% офлайн на устройстве без отправки набираемого текста в сеть. Начните вводить «добрый д», «реквиз», «согласов» или свой префикс."))
        ])

        screen.toggle["sd.on"] = { v in MTMediaTokWave27Tools.isSmartDraftEnabled = v; bump() }
        screen.tap["sd.add"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Новый шаблон черновика",
                subtitle: "Формат: префикс | полная фраза",
                placeholder: "оплат | Оплату отправил, чек во вложении!",
                apply: { raw in
                    let parts = raw.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    guard parts.count >= 2, !parts[0].isEmpty, !parts[1].isEmpty else {
                        mtPresentNativeToast(context: context, from: weakController, text: "Укажите префикс и фразу через символ |")
                        return
                    }
                    var c = MTMediaTokWave27Tools.loadConfig()
                    c.customSmartDraftPhrases[parts[0]] = parts[1]
                    MTMediaTokWave27Tools.saveConfig(c)
                    bump()
                }
            )
        }

        if !cfg.customSmartDraftPhrases.isEmpty {
            var cRows: [MTNativeRow] = [MTNativeRow(id: "sd.c.h", kind: .header("Ваши шаблоны (нажмите для удаления)"))]
            for (k, v) in cfg.customSmartDraftPhrases.sorted(by: { $0.key < $1.key }) {
                let rId = "sd.k.\(k)"
                cRows.append(MTNativeRow(id: rId, kind: .disclosure(title: k, label: String(v.prefix(24)), icon: nil, enabled: true)))
                screen.tap[rId] = {
                    var c = MTMediaTokWave27Tools.loadConfig()
                    c.customSmartDraftPhrases.removeValue(forKey: k)
                    MTMediaTokWave27Tools.saveConfig(c)
                    bump()
                }
            }
            screen.sections.append(cRows)
        }

        return screen
    }

    let vc = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = vc
    return vc
}

// MARK: - #1647 + #1634 Private Local AI Router & Mind-Map Studio

private func mtMakeLocalAiController(context: AccountContext, peerId: PeerId?, initialText: String) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revAtomic = Atomic<Int>(value: 0)
    let bump: () -> Void = { revision.set(revAtomic.modify { $0 + 1 }) }
    weak var weakController: ItemListController?

    let inputDraft = Atomic<String>(value: initialText)
    let lastOutput = Atomic<String>(value: "")

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave27Tools.loadConfig()
        let outText = lastOutput.with { $0 }
        var screen = MTNativeScreenModel(title: "Локальный ИИ и Mind-Map")

        screen.sections.append([
            MTNativeRow(id: "lai.c.h", kind: .header("Приватный LAN / Localhost сервер (#1647)")),
            MTNativeRow(id: "lai.url", kind: .input(text: cfg.localAiEndpointUrl, placeholder: "http://192.168.1.10:11434 или http://127.0.0.1:11434")),
            MTNativeRow(id: "lai.mod", kind: .input(text: cfg.localAiModelName, placeholder: "Имя модели (llama3.2 / qwen2.5 / mlx)")),
            MTNativeRow(id: "lai.sec", kind: .footer("Внешние облачные домены заблокированы маршрутизатором: разрешены только локальные адреса 127.0.0.1, 192.168.x.x, 10.x.x.x и .local (+ офлайн NLP при недоступности сервера)."))
        ])

        screen.text["lai.url"] = { v in MTMediaTokWave27Tools.localAiEndpointUrl = v }
        screen.text["lai.mod"] = { v in MTMediaTokWave27Tools.localAiModelName = v }

        var workRows: [MTNativeRow] = [
            MTNativeRow(id: "lai.w.h", kind: .header("Текст или расшифровка для выжимки и Mind-Map (#1634)")),
            MTNativeRow(id: "lai.w.in", kind: .multilineInput(text: inputDraft.with { $0 }, placeholder: "Вставьте текст переписки или оставьте пустым для анализа последних сообщений чата…")),
            MTNativeRow(id: "lai.w.sum", kind: .action(title: "Сделать приватную выжимку (Local AI / Офлайн)", destructive: false, enabled: true)),
            MTNativeRow(id: "lai.w.mm", kind: .action(title: "Сгенерировать PNG Mind-Map и Markdown (#1634)", destructive: false, enabled: true))
        ]
        if !outText.isEmpty {
            workRows.append(MTNativeRow(id: "lai.w.out", kind: .info(outText)))
        }
        screen.sections.append(workRows)

        screen.text["lai.w.in"] = { v in _ = inputDraft.swap(v) }
        screen.tap["lai.w.sum"] = {
            let txt = inputDraft.with { $0 }.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !txt.isEmpty else {
                mtPresentNativeToast(context: context, from: weakController, text: "Введите текст выше для локального разбора")
                return
            }
            MTMediaTokWave27Tools.queryPrivateLocalAi(
                prompt: txt,
                systemInstruction: "Сделай краткую структурированную выжимку на русском языке."
            ) { ans, viaLan in
                let prefix = viaLan ? "[Ответ локального сервера \(cfg.localAiModelName)]:\n" : "[Он-девайс эвристика без сети]:\n"
                _ = lastOutput.swap(prefix + ans)
                UIPasteboard.general.string = ans
                bump()
            }
        }
        screen.tap["lai.w.mm"] = {
            let txt = inputDraft.with { $0 }.trimmingCharacters(in: .whitespacesAndNewlines)
            if !txt.isEmpty {
                MTMediaTokWave27Tools.generateAndPresentMindMap(context: context, sourceText: txt, peerId: peerId)
            } else if let pid = peerId {
                MTMediaTokWave27Tools.generateMindMapFromRecentChatHistory(context: context, peerId: pid)
            } else {
                mtPresentNativeToast(context: context, from: weakController, text: "Введите текст для построения Mind-Map")
            }
        }

        return screen
    }

    let vc = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = vc
    return vc
}

// MARK: - #1428 Channel Auto-Hide Chrome on Downward Scroll Observer

private final class MTChannelScrollAutoHideObserver: NSObject {
    private static var assocKey: UInt8 = 0

    private weak var chatController: ChatController?
    private weak var observedScrollView: UIScrollView?
    private let isChannel: Bool
    private var lastPanY: CGFloat = 0
    private var barsHidden = false

    private init(isChannel: Bool) {
        self.isChannel = isChannel
        super.init()
    }

    deinit {
        if let sv = self.observedScrollView {
            sv.panGestureRecognizer.removeTarget(self, action: #selector(handleScrollPan(_:)))
        }
    }

    static func attachIfNeeded(to controller: ChatController, isChannel: Bool) {
        guard isChannel else { return }
        if objc_getAssociatedObject(controller, &MTChannelScrollAutoHideObserver.assocKey) != nil {
            return
        }
        let obs = MTChannelScrollAutoHideObserver(isChannel: isChannel)
        obs.chatController = controller
        objc_setAssociatedObject(controller, &MTChannelScrollAutoHideObserver.assocKey, obs, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak obs] in
            obs?.bindScrollPanIfNeeded()
        }
    }

    private func findLargestScrollView(in view: UIView, depth: Int = 0) -> UIScrollView? {
        var best: UIScrollView?
        if let sv = view as? UIScrollView, sv.bounds.height > 200 {
            best = sv
        }
        guard depth < 7 else { return best }
        for sub in view.subviews {
            if let candidate = findLargestScrollView(in: sub, depth: depth + 1) {
                if let currentBest = best {
                    if (candidate.bounds.height * candidate.bounds.width) > (currentBest.bounds.height * currentBest.bounds.width) {
                        best = candidate
                    }
                } else {
                    best = candidate
                }
            }
        }
        return best
    }

    private func bindScrollPanIfNeeded() {
        guard let vc = self.chatController, self.observedScrollView == nil else { return }
        guard let sv = findLargestScrollView(in: vc.view) else { return }
        self.observedScrollView = sv
        sv.panGestureRecognizer.addTarget(self, action: #selector(handleScrollPan(_:)))
    }

    @objc private func handleScrollPan(_ pan: UIPanGestureRecognizer) {
        guard self.isChannel, MTMediaTokWave27Tools.isChannelAutoHideBarsOnScrollEnabled,
              let vc = self.chatController else {
            if self.barsHidden { setChromeHidden(false) }
            return
        }
        let translationY = pan.translation(in: vc.view).y
        switch pan.state {
        case .began:
            self.lastPanY = translationY
        case .changed:
            let dy = translationY - self.lastPanY
            if dy < -26 && !self.barsHidden {
                self.lastPanY = translationY
                setChromeHidden(true)
            } else if dy > 20 && self.barsHidden {
                self.lastPanY = translationY
                setChromeHidden(false)
            }
        default:
            break
        }
    }

    private func setChromeHidden(_ hide: Bool) {
        guard self.barsHidden != hide, let vc = self.chatController else { return }
        self.barsHidden = hide
        let navBarView = vc.navigationBar?.view
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
            navBarView?.alpha = hide ? 0.0 : 1.0
            navBarView?.transform = hide ? CGAffineTransform(translationX: 0, y: -44) : .identity
        }
    }
}

// MARK: - #1875 Continuous Zero-Gap Vertical Manga / Webtoon Feed Controller

private final class MTWebtoonImageCell: UITableViewCell {
    let stripImageView = UIImageView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.backgroundColor = .black
        self.contentView.backgroundColor = .black
        self.selectionStyle = .none
        self.stripImageView.contentMode = .scaleAspectFill
        self.stripImageView.clipsToBounds = true
        self.stripImageView.translatesAutoresizingMaskIntoConstraints = false
        self.contentView.addSubview(self.stripImageView)
        NSLayoutConstraint.activate([
            self.stripImageView.topAnchor.constraint(equalTo: self.contentView.topAnchor),
            self.stripImageView.leadingAnchor.constraint(equalTo: self.contentView.leadingAnchor),
            self.stripImageView.trailingAnchor.constraint(equalTo: self.contentView.trailingAnchor),
            self.stripImageView.bottomAnchor.constraint(equalTo: self.contentView.bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private final class MTWebtoonReaderViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let context: AccountContext
    private let items: [(Message, TelegramMediaImage)]
    private let initialIndex: Int

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let hudBar = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
    private let pageLabel = UILabel()
    private let loadedImages = NSCache<NSNumber, UIImage>()
    private var disposables: [Int: Disposable] = [:]
    private var chromeVisible = true

    init(context: AccountContext, items: [(Message, TelegramMediaImage)], initialIndex: Int) {
        self.context = context
        self.items = items
        self.initialIndex = initialIndex
        super.init(nibName: nil, bundle: nil)
        self.loadedImages.countLimit = 6
        self.loadedImages.totalCostLimit = 20 * 1024 * 1024
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        for (_, d) in self.disposables {
            d.dispose()
        }
        self.loadedImages.removeAllObjects()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        self.loadedImages.removeAllObjects()
    }

    override var prefersStatusBarHidden: Bool {
        return !self.chromeVisible
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .black

        self.tableView.backgroundColor = .black
        self.tableView.separatorStyle = .none
        self.tableView.showsVerticalScrollIndicator = false
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.sectionHeaderTopPadding = 0
        self.tableView.estimatedRowHeight = 520
        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.tableView.register(MTWebtoonImageCell.self, forCellReuseIdentifier: "MTWebtoonCell")
        self.tableView.frame = self.view.bounds
        self.tableView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.view.addSubview(self.tableView)

        let tap = UITapGestureRecognizer(target: self, action: #selector(toggleHudChrome))
        self.tableView.addGestureRecognizer(tap)

        self.hudBar.layer.cornerRadius = 18
        self.hudBar.clipsToBounds = true
        self.hudBar.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(self.hudBar)

        self.pageLabel.font = .monospacedDigitSystemFont(ofSize: 13.5, weight: .semibold)
        self.pageLabel.textColor = .white
        self.pageLabel.text = "Webtoon • \(self.initialIndex + 1) / \(self.items.count)"
        self.pageLabel.translatesAutoresizingMaskIntoConstraints = false

        var closeCfg = UIButton.Configuration.plain()
        closeCfg.image = UIImage(systemName: "xmark.circle.fill")
        closeCfg.baseForegroundColor = .white
        let closeBtn = UIButton(configuration: closeCfg, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
        closeBtn.translatesAutoresizingMaskIntoConstraints = false

        self.hudBar.contentView.addSubview(self.pageLabel)
        self.hudBar.contentView.addSubview(closeBtn)

        NSLayoutConstraint.activate([
            self.hudBar.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor, constant: 8),
            self.hudBar.leadingAnchor.constraint(equalTo: self.view.leadingAnchor, constant: 16),
            self.hudBar.trailingAnchor.constraint(equalTo: self.view.trailingAnchor, constant: -16),
            self.hudBar.heightAnchor.constraint(equalToConstant: 40),
            self.pageLabel.leadingAnchor.constraint(equalTo: self.hudBar.contentView.leadingAnchor, constant: 14),
            self.pageLabel.centerYAnchor.constraint(equalTo: self.hudBar.contentView.centerYAnchor),
            closeBtn.trailingAnchor.constraint(equalTo: self.hudBar.contentView.trailingAnchor, constant: -6),
            closeBtn.centerYAnchor.constraint(equalTo: self.hudBar.contentView.centerYAnchor)
        ])

        if self.initialIndex > 0 && self.items.indices.contains(self.initialIndex) {
            DispatchQueue.main.async {
                self.tableView.scrollToRow(at: IndexPath(row: self.initialIndex, section: 0), at: .top, animated: false)
            }
        }
    }

    @objc private func toggleHudChrome() {
        self.chromeVisible.toggle()
        UIView.animate(withDuration: 0.2) {
            self.hudBar.alpha = self.chromeVisible ? 1.0 : 0.0
            self.setNeedsStatusBarAppearanceUpdate()
        }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.items.count
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard self.items.indices.contains(indexPath.row) else { return 320 }
        let width = max(280, tableView.bounds.width)
        if let loaded = self.loadedImages.object(forKey: NSNumber(value: indexPath.row)), loaded.size.width > 1 {
            return floor(width * (loaded.size.height / loaded.size.width))
        }
        if let best = self.items[indexPath.row].1.representations.last, best.dimensions.width > 0 {
            return floor(width * (CGFloat(best.dimensions.height) / CGFloat(best.dimensions.width)))
        }
        return width
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "MTWebtoonCell", for: indexPath) as? MTWebtoonImageCell else {
            return UITableViewCell()
        }
        guard self.items.indices.contains(indexPath.row) else { return cell }
        if let img = self.loadedImages.object(forKey: NSNumber(value: indexPath.row)) {
            cell.stripImageView.image = img
        } else {
            cell.stripImageView.image = nil
            loadImageAtIndexIfNeeded(indexPath.row)
        }
        return cell
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if let topVisible = self.tableView.indexPathsForVisibleRows?.first {
            self.pageLabel.text = "Webtoon • \(topVisible.row + 1) / \(self.items.count)"
        }
    }

    private func loadImageAtIndexIfNeeded(_ idx: Int) {
        let cacheKey = NSNumber(value: idx)
        guard self.disposables[idx] == nil,
              self.loadedImages.object(forKey: cacheKey) == nil,
              self.items.indices.contains(idx) else { return }
        let (msg, imgMedia) = self.items[idx]
        guard let rep = imgMedia.representations.last else { return }

        let disp = MetaDisposable()
        self.disposables[idx] = disp

        let ref = ImageMediaReference.message(message: MessageReference(msg), media: imgMedia).resourceReference(rep.resource)
        let fetchDisp = fetchedMediaResource(
            mediaBox: self.context.account.postbox.mediaBox,
            userLocation: .peer(msg.id.peerId),
            userContentType: .image,
            reference: ref
        ).startStandalone()

        let dataDisp = (self.context.account.postbox.mediaBox.resourceData(rep.resource)
        |> deliverOnMainQueue).start(next: { [weak self] data in
            guard let self, data.complete else { return }
            let path = data.path
            let size = data.size
            if let finishedDisp = self.disposables.removeValue(forKey: idx) {
                finishedDisp.dispose()
            }
            guard size > 0, self.loadedImages.object(forKey: cacheKey) == nil else {
                return
            }
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let raw = UIImage(contentsOfFile: path) else { return }
                let decoded: UIImage
                if #available(iOS 15.0, *), let prepared = raw.preparingForDisplay() {
                    decoded = prepared
                } else {
                    decoded = raw
                }
                let cost = Int(decoded.size.width * decoded.scale * decoded.size.height * decoded.scale * 4)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.loadedImages.setObject(decoded, forKey: cacheKey, cost: max(1, cost))
                    if let cell = self.tableView.cellForRow(at: IndexPath(row: idx, section: 0)) as? MTWebtoonImageCell {
                        cell.stripImageView.image = decoded
                    }
                }
            }
        })

        disp.set(ActionDisposable {
            fetchDisp.dispose()
            dataDisp.dispose()
        })
    }
}
