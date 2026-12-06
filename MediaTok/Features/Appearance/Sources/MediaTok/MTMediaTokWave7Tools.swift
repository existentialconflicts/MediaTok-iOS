import Foundation
import UIKit
import QuartzCore
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import Display
import ItemListUI
import ContextUI
import UniversalMediaPlayer
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings

/// MediaTok Wave 7 (Roadmap Wave 1 — Foundation, Stability & UX):
/// - #493 Safe Mode (automatic crash-streak guard + manual Safe Mode reset)
/// - #416 Force Reconnect (instant Telegram MTProto network reset)
/// - #490 Spotlight Command Palette (universal searchable MediaTok launcher)
/// - #371 Synced LRC Lyrics (`lrclib.net` real-time karaoke lyrics synced to Telegram music player)
/// - #379 Confirm Before Sending Voice Message (`mediatok.voice.confirm_send.v1`)
/// - #377 Optional Fake Voice Duration (`mediatok.voice.fake_duration.v1`: 0:00, 1:00, 59:59, 99:59, custom)
/// - #491 "What's New" Screen (`b3775`) + #492 "Report Bug / Idea" Diagnostics
public enum MTMediaTokWave7Tools {
    public static var currentBuildNumber: String {
        if let v = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
            let trimmed = v.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return "3864"
    }

    private static let safeModeStreakKey = "mediatok.safemode.streak.v1"
    private static let whatsNewLastSeenKey = "mediatok.whatsnew.last_seen_build.v1"
    public static let voiceConfirmSendKey = "mediatok.voice.confirm_send.v1"
    public static let voiceFakeDurationKey = "mediatok.voice.fake_duration.v1"
    public static let antiCasinoEnabledKey = "mt_anti_casino_enabled"

    private static let stateLock = NSLock()
    private static var _safeModeActivatedOnLaunch = false
    private static var hasCheckedSafeMode = false
    private static var cachedAntiCasinoEnabled: Bool?
    private static var extraSpotlightProviders: [(AccountContext, @escaping (@escaping () -> Void) -> Void) -> [MTSpotlightCommandItem]] = []

    public static func registerExtraSpotlightItemsProvider(
        _ provider: @escaping (AccountContext, @escaping (@escaping () -> Void) -> Void) -> [MTSpotlightCommandItem]
    ) {
        MTMediaTokWave7Tools.stateLock.lock()
        MTMediaTokWave7Tools.extraSpotlightProviders.append(provider)
        MTMediaTokWave7Tools.stateLock.unlock()
    }

    fileprivate static func snapshotExtraSpotlightProviders() -> [(AccountContext, @escaping (@escaping () -> Void) -> Void) -> [MTSpotlightCommandItem]] {
        MTMediaTokWave7Tools.stateLock.lock()
        let copy = MTMediaTokWave7Tools.extraSpotlightProviders
        MTMediaTokWave7Tools.stateLock.unlock()
        return copy
    }

    public static var safeModeActivatedOnLaunch: Bool {
        MTMediaTokWave7Tools.stateLock.lock()
        let v = MTMediaTokWave7Tools._safeModeActivatedOnLaunch
        MTMediaTokWave7Tools.stateLock.unlock()
        return v
    }

    public static var isAntiCasinoEnabled: Bool {
        get {
            MTMediaTokWave7Tools.stateLock.lock()
            if let cached = MTMediaTokWave7Tools.cachedAntiCasinoEnabled {
                MTMediaTokWave7Tools.stateLock.unlock()
                return cached
            }
            MTMediaTokWave7Tools.stateLock.unlock()
            let loaded = UserDefaults.standard.bool(forKey: MTMediaTokWave7Tools.antiCasinoEnabledKey)
            MTMediaTokWave7Tools.stateLock.lock()
            MTMediaTokWave7Tools.cachedAntiCasinoEnabled = loaded
            MTMediaTokWave7Tools.stateLock.unlock()
            return loaded
        }
        set {
            MTMediaTokWave7Tools.stateLock.lock()
            MTMediaTokWave7Tools.cachedAntiCasinoEnabled = newValue
            MTMediaTokWave7Tools.stateLock.unlock()
            UserDefaults.standard.set(newValue, forKey: MTMediaTokWave7Tools.antiCasinoEnabledKey)
            DispatchQueue.main.async {
                MTMessageDecorationHooks.redrawAll()
            }
        }
    }

    private static let casinoDirectTokens: [String] = [
        "1win", "1xbet", "1хбет", "melbet", "мелбет", "mostbet", "мостбет",
        "vulkan", "вулкан", "pin-up", "pinup", "пин-ап", "пинап",
        "vavada", "вавада", "joycasino", "джойказино", "azino777", "азино777", "azino 777",
        "catcasino", "dragonmoney", "dragon money", "fonbet", "фонбет",
        "winline", "винлайн", "betboom", "parimatch", "париматч",
        "stake.com", "bc.game", "roobet", "rollbit", "ramenbet",
        "казино", "casino", "слоты", "слотах", "слотов", "слотами",
        "фриспин", "freespin", "free spin", "бездепозит",
        "бонус казино", "казино бонус", "бонус к депозиту", "бонус на первый депозит",
        "игровые автоматы", "игровые слоты", "крути слоты", "крутить слоты",
        "занос в слотах", "фрибет", "freebet", "вейджер", "отыгрыш бонуса",
        "букмекерская контора", "рулетка на деньги"
    ]

    private static let casinoWordTokens: [String] = [
        "slots", "slot", "jackpot", "джекпот", "up-x", "upx"
    ]

    private static func containsWholeWord(_ haystack: String, word: String) -> Bool {
        var searchRange = haystack.startIndex ..< haystack.endIndex
        while let range = haystack.range(of: word, options: [], range: searchRange) {
            let beforeOk: Bool
            if range.lowerBound == haystack.startIndex {
                beforeOk = true
            } else {
                let prev = haystack[haystack.index(before: range.lowerBound)]
                beforeOk = !(prev.isLetter || prev.isNumber)
            }
            let afterOk: Bool
            if range.upperBound == haystack.endIndex {
                afterOk = true
            } else {
                let next = haystack[range.upperBound]
                afterOk = !(next.isLetter || next.isNumber)
            }
            if beforeOk && afterOk {
                return true
            }
            searchRange = range.upperBound ..< haystack.endIndex
        }
        return false
    }

    public static func mtIsCasinoSpam(text: String) -> Bool {
        guard !text.isEmpty else { return false }
        if text.contains("🎰") {
            return true
        }
        let lower = text.lowercased()
        for token in casinoDirectTokens {
            if lower.contains(token) {
                return true
            }
        }
        for word in casinoWordTokens {
            if containsWholeWord(lower, word: word) {
                return true
            }
        }
        return false
    }

    public static func isCasinoBlocked(text: String) -> Bool {
        guard MTMediaTokWave7Tools.isAntiCasinoEnabled else { return false }
        return MTMediaTokWave7Tools.mtIsCasinoSpam(text: text)
    }

    public static func isCasinoMessageBlocked(_ message: Message) -> Bool {
        guard MTMediaTokWave7Tools.isAntiCasinoEnabled else { return false }
        if !message.flags.contains(.Incoming) && message.id.peerId.namespace == Namespaces.Peer.CloudUser {
            return false
        }
        if MTMediaTokWave7Tools.mtIsCasinoSpam(text: message.text) {
            return true
        }
        for media in message.media {
            if let dice = media as? TelegramMediaDice, dice.emoji == "🎰" {
                return true
            }
            if let webpage = media as? TelegramMediaWebpage, case let .Loaded(content) = webpage.content {
                if MTMediaTokWave7Tools.mtIsCasinoSpam(text: content.url) {
                    return true
                }
                if let title = content.title, MTMediaTokWave7Tools.mtIsCasinoSpam(text: title) {
                    return true
                }
                if let body = content.text, MTMediaTokWave7Tools.mtIsCasinoSpam(text: body) {
                    return true
                }
                if let site = content.websiteName, MTMediaTokWave7Tools.mtIsCasinoSpam(text: site) {
                    return true
                }
            }
        }
        return false
    }

    public static func toggleAntiCasinoShield(context: AccountContext) {
        let next = !MTMediaTokWave7Tools.isAntiCasinoEnabled
        MTMediaTokWave7Tools.isAntiCasinoEnabled = next
        MTMediaTokWave5Tools.showToast(
            context: context,
            text: next ? "Анти-Казино щит включён: спам казино и 🎰 скрывается" : "Анти-Казино щит выключен"
        )
    }

    public static var isVoiceConfirmEnabled: Bool {
        get { return UserDefaults.standard.bool(forKey: MTMediaTokWave7Tools.voiceConfirmSendKey) }
        set { UserDefaults.standard.set(newValue, forKey: MTMediaTokWave7Tools.voiceConfirmSendKey) }
    }

    /// 0 = off, -1 = fake 0:00, >0 = custom duration in seconds (e.g. 5999 = 99:59).
    public static var fakeVoiceDurationSeconds: Int {
        get { return UserDefaults.standard.integer(forKey: MTMediaTokWave7Tools.voiceFakeDurationKey) }
        set { UserDefaults.standard.set(newValue, forKey: MTMediaTokWave7Tools.voiceFakeDurationKey) }
    }

    public static var fakeVoiceDurationLabel: String {
        let val = MTMediaTokWave7Tools.fakeVoiceDurationSeconds
        if val == 0 {
            return "Выкл"
        }
        if val < 0 {
            return "0:00"
        }
        let mins = val / 60
        let secs = val % 60
        return String(format: "%d:%02d", mins, secs)
    }

    public static var voiceSummaryLabel: String {
        let confirmPart = MTMediaTokWave7Tools.isVoiceConfirmEnabled ? "✓" : ""
        let fakePart = MTMediaTokWave7Tools.fakeVoiceDurationSeconds != 0 ? MTMediaTokWave7Tools.fakeVoiceDurationLabel : ""
        if !confirmPart.isEmpty && !fakePart.isEmpty {
            return "\(confirmPart) \(fakePart)"
        }
        if !confirmPart.isEmpty {
            return "ПОДТВ."
        }
        if !fakePart.isEmpty {
            return fakePart
        }
        return "ГС"
    }

    public static func register() {
        MTMediaTokWave7Tools.runStartupSafeModeGuard()

        // Chat inline commands: .cmd / .spot (Spotlight), .lyrics (LRC Lyrics), .reconnect (Force Reconnect), .whatsnew
        MTChatScreenHooks.willSendText.register({ request, _ in
            return MTMediaTokWave7Tools.interceptCommands(request)
        }, order: 26)

        // Send button long-press menu: Spotlight prioritized inline; secondary tools fold into overflow sheet
        MTChatScreenHooks.sendMenuItems.register({ sendContext in
            return MTMediaTokWave7Tools.sendMenuItems(sendContext)
        }, order: 10)

        // Anti-Casino Shield: hide casino/slots/betting spam & 🎰 posts when enabled
        MTChatScreenHooks.hidesMessage.register({ message, _, _ in
            return MTMediaTokWave7Tools.isCasinoMessageBlocked(message)
        }, order: 59)
    }

    // MARK: - #493 Safe Mode

    private static func runStartupSafeModeGuard() {
        MTMediaTokWave7Tools.stateLock.lock()
        guard !MTMediaTokWave7Tools.hasCheckedSafeMode else {
            MTMediaTokWave7Tools.stateLock.unlock()
            return
        }
        MTMediaTokWave7Tools.hasCheckedSafeMode = true
        MTMediaTokWave7Tools.stateLock.unlock()

        let defaults = UserDefaults.standard
        let streak = defaults.integer(forKey: MTMediaTokWave7Tools.safeModeStreakKey) + 1
        if streak >= 3 {
            MTMediaTokWave7Tools.stateLock.lock()
            MTMediaTokWave7Tools._safeModeActivatedOnLaunch = true
            MTMediaTokWave7Tools.stateLock.unlock()
            MTMediaTokWave7Tools.applySafeModeVisualReset()
            defaults.set(0, forKey: MTMediaTokWave7Tools.safeModeStreakKey)
        } else {
            defaults.set(streak, forKey: MTMediaTokWave7Tools.safeModeStreakKey)
            DispatchQueue.main.asyncAfter(deadline: .now() + 12.0) {
                UserDefaults.standard.set(0, forKey: MTMediaTokWave7Tools.safeModeStreakKey)
            }
        }
    }

    public static func applySafeModeVisualReset() {
        MTAppearanceSettings.fontFamily.set("system")
        MTAppearanceSettings.chatTextFont.set("")
        MTAppearanceSettings.edgeStyle.set(MTEdgeStyle.off.rawValue)
        MTAppearanceSettings.chatBackground.set(false)
        MTAppearanceSettings.profileBackground.set(false)
        MTAppearanceSettings.snow.set(false)
        MTAppearanceSettings.bubbleEditor.set(false)
    }

    public static func presentSafeModeConfirmation(context: AccountContext) {
        mtPresentNativeAlert(
            context: context,
            title: "Безопасный режим (Safe Mode)",
            text: "Сбросит кастомный шрифт на системный SF Pro и отключит видео-обои чата/профиля, снег и редактор пузырей. Ваши чаты, подарки и стикеры не пострадают.",
            confirmTitle: "Сбросить визуал",
            destructive: true,
            confirmAction: {
                MTMediaTokWave7Tools.applySafeModeVisualReset()
                UserDefaults.standard.set(0, forKey: MTMediaTokWave7Tools.safeModeStreakKey)
                MTMediaTokWave5Tools.showToast(context: context, text: "Safe Mode применён: шрифт и видео-обои сброшены")
            }
        )
    }

    // MARK: - #416 Force Reconnect

    public static func forceReconnect(context: AccountContext) {
        let account = context.account
        let network = account.network
        network.dropConnectionStatus()
        network.shouldKeepConnection.set(.single(false))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak account] in
            guard let account else { return }
            let shouldBeMaster = combineLatest(account.shouldBeServiceTaskMaster.get(), account.postbox.isMasterClient())
            |> map { [weak account] shouldBeMaster, isMaster -> Bool in
                if shouldBeMaster == .always && !isMaster {
                    account?.postbox.becomeMasterClient()
                }
                return (shouldBeMaster == .now || shouldBeMaster == .always) && isMaster
            }
            |> distinctUntilChanged
            account.network.shouldKeepConnection.set(shouldBeMaster)
            account.resetStateManagement()
        }
        MTMediaTokWave5Tools.showToast(context: context, text: "Переподключение к серверам Telegram...")
    }

    // MARK: - #379 Confirm Voice Send & #377 Fake Voice Duration

    public static func presentVoiceToolsSheet(context: AccountContext) {
        let confirmState = MTMediaTokWave7Tools.isVoiceConfirmEnabled ? "ВКЛ" : "ВЫКЛ"
        let fakeState = MTMediaTokWave7Tools.fakeVoiceDurationLabel
        let toggleTitle = MTMediaTokWave7Tools.isVoiceConfirmEnabled
            ? "Подтверждать отправку ГС: ВКЛ (выключить)"
            : "Подтверждать отправку ГС: ВЫКЛ (включить)"
        mtPresentNativeActionSheet(
            context: context,
            title: "Инструменты голосовых (ГС)\nПодтверждение: \(confirmState) · Фейк-длительность: \(fakeState)",
            buttons: [
                (title: toggleTitle, isDestructive: false, action: {
                    MTMediaTokWave7Tools.isVoiceConfirmEnabled.toggle()
                    let st = MTMediaTokWave7Tools.isVoiceConfirmEnabled ? "ВКЛ" : "ВЫКЛ"
                    MTMediaTokWave5Tools.showToast(context: context, text: "Подтверждение отправки ГС: \(st)")
                }),
                (title: "Фейк-длительность: Выкл (реальная)", isDestructive: false, action: {
                    MTMediaTokWave7Tools.fakeVoiceDurationSeconds = 0
                    MTMediaTokWave5Tools.showToast(context: context, text: "Фейк-длительность ГС отключена")
                }),
                (title: "Фейк-длительность: 0:00", isDestructive: false, action: {
                    MTMediaTokWave7Tools.fakeVoiceDurationSeconds = -1
                    MTMediaTokWave5Tools.showToast(context: context, text: "Длительность ГС: 0:00")
                }),
                (title: "Фейк-длительность: 1:00", isDestructive: false, action: {
                    MTMediaTokWave7Tools.fakeVoiceDurationSeconds = 60
                    MTMediaTokWave5Tools.showToast(context: context, text: "Длительность ГС: 1:00")
                }),
                (title: "Фейк-длительность: 59:59", isDestructive: false, action: {
                    MTMediaTokWave7Tools.fakeVoiceDurationSeconds = 3599
                    MTMediaTokWave5Tools.showToast(context: context, text: "Длительность ГС: 59:59")
                }),
                (title: "Фейк-длительность: 99:59", isDestructive: false, action: {
                    MTMediaTokWave7Tools.fakeVoiceDurationSeconds = 5999
                    MTMediaTokWave5Tools.showToast(context: context, text: "Длительность ГС: 99:59")
                }),
                (title: "Своя длительность (в секундах)...", isDestructive: false, action: {
                    MTMediaTokWave7Tools.presentCustomFakeDurationAlert(context: context)
                })
            ]
        )
    }

    private static func presentCustomFakeDurationAlert(context: AccountContext) {
        let cur = MTMediaTokWave7Tools.fakeVoiceDurationSeconds
        mtPresentNativePrompt(
            context: context,
            title: "Своя длительность ГС",
            subtitle: "Число секунд (например: 5999 для 99:59, 0 — выкл):",
            value: cur > 0 ? "\(cur)" : "",
            placeholder: "5999",
            characterLimit: 8
        ) { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if let seconds = Int(trimmed), seconds >= 0 {
                let clamped = min(seconds, 86399)
                MTMediaTokWave7Tools.fakeVoiceDurationSeconds = clamped
                MTMediaTokWave5Tools.showToast(context: context, text: "Фейк-длительность ГС: \(MTMediaTokWave7Tools.fakeVoiceDurationLabel)")
            } else {
                MTMediaTokWave5Tools.showToast(context: context, text: "Введите корректное число секунд")
            }
        }
    }

    // MARK: - #491 What's New & #492 Report Bug / Idea

    public static func presentWhatsNew(context: AccountContext) {
        UserDefaults.standard.set(MTMediaTokWave7Tools.currentBuildNumber, forKey: MTMediaTokWave7Tools.whatsNewLastSeenKey)
        DispatchQueue.main.async {
            let safeBadge = MTMediaTokWave7Tools.safeModeActivatedOnLaunch
                ? "\nВнимание: в этом запуске сработал Safe Mode — проверь шрифт/обои."
                : ""
            let body = """
            MediaTok iOS • Build b\(MTMediaTokWave7Tools.currentBuildNumber) (Волны 1–28):

            • Примерочная профиля (Sandbox) — живой превью темы, рамки, эффекта, погоды и статуса до сохранения
            • Красивый градиентный QR-код профиля с бейджем MediaTok
            • Скачивание любого стикерпака в ZIP-архив (долгое нажатие на стикер)
            • Обратный поиск фото (Google Lens / Yandex / SauceNAO) из меню фото
            • Размытие лиц на фото в 1 тап через Apple Vision AI
            • Сканер документов → PDF + Подпись PDF пальцем
            • Живая погода города в профиле (Open-Meteo) + Спуфинг батареи
            • Spotlight + LRC-тексты песен + Force Reconnect + ГС + Safe Mode\(safeBadge)
            """
            mtPresentNativeAlert(
                context: context,
                title: "Что нового в MediaTok b\(MTMediaTokWave7Tools.currentBuildNumber)",
                text: body,
                confirmTitle: "Сообщить о баге / идее",
                confirmAction: {
                    MTMediaTokWave7Tools.presentFeedbackSheet(context: context)
                }
            )
        }
    }

    public static func buildDiagnosticsSummary() -> String {
        var sysinfo = utsname()
        uname(&sysinfo)
        let machine = withUnsafePointer(to: &sysinfo.machine) { ptr -> String in
            return ptr.withMemoryRebound(to: CChar.self, capacity: 1) { cStr in
                return String(cString: cStr)
            }
        }
        let ramGB = String(format: "%.1f GB", Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0)
        let iosVer = UIDevice.current.systemVersion
        let appVer = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "13.5"
        let stickerCount = MTStickerVaultStore.shared.count
        return """
        --- MediaTok Diagnostics ---
        Build: MediaTok iOS \(appVer) (b\(MTMediaTokWave7Tools.currentBuildNumber))
        Device: \(machine) | iOS \(iosVer) | RAM: \(ramGB) | Battery: \(MTMediaTokWave8Tools.effectiveBatteryDescription)
        SafeModeOnLaunch: \(MTMediaTokWave7Tools.safeModeActivatedOnLaunch)
        VoiceConfirm: \(MTMediaTokWave7Tools.isVoiceConfirmEnabled) | FakeVoice: \(MTMediaTokWave7Tools.fakeVoiceDurationLabel)
        StickerVault: \(stickerCount) | AdBlock: \(MTMediaTokWave6Tools.isAdBlockEnabled) | AntiCasino: \(MTMediaTokWave7Tools.isAntiCasinoEnabled)
        ----------------------------
        """
    }

    public static func presentFeedbackSheet(context: AccountContext) {
        DispatchQueue.main.async {
            let diag = MTMediaTokWave7Tools.buildDiagnosticsSummary()
            UIPasteboard.general.string = diag
            mtPresentNativeAlert(
                context: context,
                title: "Сообщить о баге / идее",
                text: "Диагностика скопирована в буфер обмена!\n\n\(diag)",
                confirmTitle: "Поделиться",
                confirmAction: {
                    let share = UIActivityViewController(activityItems: [diag], applicationActivities: nil)
                    MTMediaTokWave7Tools.configurePopoverIfNeeded(share)
                    MTMediaTokWave5Tools.presentOnRoot(share)
                }
            )
        }
    }

    // MARK: - #490 Spotlight Command Palette Launcher

    public static func presentSpotlightPalette(accountContext: AccountContext, menuContext: MTMenuContext? = nil) {
        DispatchQueue.main.async {
            let controller = mtMakeNativeSpotlightPaletteController(accountContext: accountContext, menuContext: menuContext)
            mtPushNativeController(controller, context: accountContext)
        }
    }

    // MARK: - #371 Synced LRC Lyrics Launcher

    public static func presentLyricsViewer(context: AccountContext, initialQuery: String? = nil) {
        DispatchQueue.main.async {
            let vc = MTLyricsViewController(context: context, initialQuery: initialQuery)
            vc.overrideUserInterfaceStyle = .dark
            let nav = UINavigationController(rootViewController: vc)
            nav.overrideUserInterfaceStyle = .dark
            nav.modalPresentationStyle = .pageSheet
            MTMediaTokWave5Tools.presentOnRoot(nav)
        }
    }

    // MARK: - Quick Tools Sheet (for Settings quick row)

    public static func presentWave7QuickHub(context: MTMenuContext) {
        context.presentActionSheet(
            title: "Инструменты MediaTok b\(MTMediaTokWave7Tools.currentBuildNumber)",
            buttons: [
                (title: "Палитра команд (Spotlight)", isDestructive: false, action: {
                    MTMediaTokWave7Tools.presentSpotlightPalette(accountContext: context.context, menuContext: context)
                }),
                (title: "Текст песни (LRC)", isDestructive: false, action: {
                    MTMediaTokWave7Tools.presentLyricsViewer(context: context.context)
                }),
                (title: "Переподключить сеть (Force Reconnect)", isDestructive: false, action: {
                    MTMediaTokWave7Tools.forceReconnect(context: context.context)
                }),
                (title: "Голосовые: Подтверждение / Фейк-длительность", isDestructive: false, action: {
                    MTMediaTokWave7Tools.presentVoiceToolsSheet(context: context.context)
                }),
                (title: MTMediaTokWave7Tools.isAntiCasinoEnabled ? "Анти-Казино щит: ВКЛ (выключить)" : "Анти-Казино щит: ВЫКЛ (включить)", isDestructive: false, action: {
                    MTMediaTokWave7Tools.toggleAntiCasinoShield(context: context.context)
                }),
                (title: "Что нового в b\(MTMediaTokWave7Tools.currentBuildNumber)", isDestructive: false, action: {
                    MTMediaTokWave7Tools.presentWhatsNew(context: context.context)
                }),
                (title: "Сообщить о баге / идее", isDestructive: false, action: {
                    MTMediaTokWave7Tools.presentFeedbackSheet(context: context.context)
                }),
                (title: "Безопасный режим (Safe Mode)", isDestructive: true, action: {
                    MTMediaTokWave7Tools.presentSafeModeConfirmation(context: context.context)
                })
            ]
        )
    }

    // MARK: - Inline Commands & Send Menu

    private static func interceptCommands(_ request: MTComposedTextRequest) -> Bool {
        let raw = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return false }
        let lower = raw.lowercased()

        if lower == ".cmd" || lower == ".spot" || lower == ".spotlight" {
            request.replace(ChatTextInputState())
            MTMediaTokWave7Tools.presentSpotlightPalette(accountContext: request.context, menuContext: nil)
            return true
        }

        if lower == ".reconnect" || lower == ".reconn" {
            request.replace(ChatTextInputState())
            MTMediaTokWave7Tools.forceReconnect(context: request.context)
            return true
        }

        if lower == ".lyrics" || lower.hasPrefix(".lyrics ") || lower == ".lrc" || lower.hasPrefix(".lrc ") {
            request.replace(ChatTextInputState())
            let query: String?
            if lower.hasPrefix(".lyrics ") {
                query = String(raw.dropFirst(8)).trimmingCharacters(in: .whitespacesAndNewlines)
            } else if lower.hasPrefix(".lrc ") {
                query = String(raw.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                query = nil
            }
            MTMediaTokWave7Tools.presentLyricsViewer(context: request.context, initialQuery: (query?.isEmpty ?? true) ? nil : query)
            return true
        }

        if lower == ".whatsnew" {
            request.replace(ChatTextInputState())
            MTMediaTokWave7Tools.presentWhatsNew(context: request.context)
            return true
        }

        if lower == ".anticasino" || lower == ".nocasino" {
            request.replace(ChatTextInputState())
            MTMediaTokWave7Tools.toggleAntiCasinoShield(context: request.context)
            return true
        }

        return false
    }

    private static func sendMenuItems(_ sendContext: MTSendMenuContext) -> [ContextMenuItem] {
        var entries: [ContextMenuItem] = []
        let ctx = sendContext.context
        let dismiss = sendContext.dismiss

        entries.append(.action(ContextMenuActionItem(
            text: "Палитра команд MediaTok",
            icon: { theme in
                return UIImage(systemName: "magnifyingglass")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
            },
            action: { contextController, _ in
                contextController?.dismiss(completion: nil)
                dismiss()
                MTMediaTokWave7Tools.presentSpotlightPalette(accountContext: ctx, menuContext: nil)
            }
        )))

        entries.append(.action(ContextMenuActionItem(
            text: "Текст песни (LRC)",
            icon: { theme in
                return UIImage(systemName: "music.note.list")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
            },
            action: { contextController, _ in
                contextController?.dismiss(completion: nil)
                dismiss()
                MTMediaTokWave7Tools.presentLyricsViewer(context: ctx)
            }
        )))

        entries.append(.action(ContextMenuActionItem(
            text: "Переподключить сеть",
            icon: { theme in
                return UIImage(systemName: "arrow.triangle.2.circlepath")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
            },
            action: { contextController, _ in
                contextController?.dismiss(completion: nil)
                dismiss()
                MTMediaTokWave7Tools.forceReconnect(context: ctx)
            }
        )))

        entries.append(.action(ContextMenuActionItem(
            text: "ГС: Подтверждение / 99:59",
            icon: { theme in
                return UIImage(systemName: "mic.badge.plus")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
            },
            action: { contextController, _ in
                contextController?.dismiss(completion: nil)
                dismiss()
                MTMediaTokWave7Tools.presentVoiceToolsSheet(context: ctx)
            }
        )))

        return entries
    }

    private static func configurePopoverIfNeeded(_ vc: UIViewController) {
        if let pop = vc.popoverPresentationController {
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            let win = scene?.windows.first(where: { $0.isKeyWindow }) ?? scene?.windows.first
            pop.sourceView = win
            if let win {
                pop.sourceRect = CGRect(x: win.bounds.midX, y: win.bounds.midY, width: 1, height: 1)
            }
            pop.permittedArrowDirections = []
        }
    }
}

// MARK: - #490 Spotlight Command Palette UI

private enum MTSpotlightCategory: Int, CaseIterable {
    case privacy = 0
    case profile = 1
    case media = 2
    case network = 3
    case automation = 4
    case system = 5

    var title: String {
        switch self {
        case .privacy: return "Приватность и Безопасность"
        case .profile: return "Профиль, Подарки и Оформление"
        case .media: return "Медиа, Голос и Фото"
        case .network: return "Сеть, OSINT и Крипто"
        case .automation: return "Автоматизация и Инструменты"
        case .system: return "Система и Диагностика"
        }
    }

    static func classify(_ item: MTSpotlightCommandItem) -> MTSpotlightCategory {
        let blob = (item.title + " " + item.subtitle + " " + item.keywords).lowercased()
        if blob.contains("e2e") || blob.contains("aes") || blob.contains("burn") || blob.contains("stego") || blob.contains("delme") || blob.contains("nukeall") || blob.contains("readonly") || blob.contains("fakepass") || blob.contains("cyberlock") || blob.contains("breach") || blob.contains("jbcheck") || blob.contains("scam") || blob.contains("call guard") || blob.contains("callkit") || blob.contains("blurface") || blob.contains("guards") || blob.contains("казино") || blob.contains("casino") {
            return .privacy
        }
        if blob.contains("discord") || blob.contains("sandbox") || blob.contains("myqr") || blob.contains("qr") || blob.contains("premium") || blob.contains("премиум") || blob.contains("liquid") || blob.contains("font") || blob.contains("шрифт") || blob.contains("tabbar") || blob.contains("нижнего бара") || blob.contains("shader") || blob.contains("шейдер") || blob.contains("погода") || blob.contains("weather") || blob.contains("nft") || blob.contains("подарк") || blob.contains("достижен") || blob.contains("огоньки") {
            return .profile
        }
        if blob.contains("fish audio") || blob.contains("vfx") || blob.contains("голос") || blob.contains("гс") || blob.contains("voicemod") || blob.contains("music") || blob.contains("музык") || blob.contains("lyrics") || blob.contains("songlink") || blob.contains("upscale") || blob.contains("eraser") || blob.contains("ластик") || blob.contains("trimg") || blob.contains("ocr") || blob.contains("sticker") || blob.contains("стикер") || blob.contains("tiktok") || blob.contains("procam") || blob.contains("кружк") || blob.contains("cinematic") || blob.contains("screamer") || blob.contains("heavy") {
            return .media
        }
        if blob.contains("dc") || blob.contains("vpn") || blob.contains("proxy") || blob.contains("reconnect") || blob.contains("osint") || blob.contains("xray") || blob.contains("tonpay") || blob.contains("tonkeeper") || blob.contains("wallets") || blob.contains("cryptobot") || blob.contains("xrocket") || blob.contains("tonapi") || blob.contains("rss") || blob.contains("searchall") {
            return .network
        }
        if blob.contains("firstcom") || blob.contains("promosnipe") || blob.contains("macros") || blob.contains("snippet") || blob.contains("miniapps") || blob.contains("scanpdf") || blob.contains("signpdf") || blob.contains("clipboard") || blob.contains("буфер") || blob.contains("game") || blob.contains("игр") || blob.contains("fakemsg") || blob.contains("adblock") || blob.contains("реклам") || blob.contains("язык") {
            return .automation
        }
        return .system
    }
}

public struct MTSpotlightCommandItem {
    public let symbol: String
    public let tint: UIColor
    public let title: String
    public let subtitle: String
    public let keywords: String
    public let action: () -> Void

    public init(
        symbol: String,
        tint: UIColor,
        title: String,
        subtitle: String,
        keywords: String,
        action: @escaping () -> Void
    ) {
        self.symbol = symbol
        self.tint = tint
        self.title = title
        self.subtitle = subtitle
        self.keywords = keywords
        self.action = action
    }
}

private func mtMakeNativeSpotlightPaletteController(
    accountContext: AccountContext,
    menuContext: MTMenuContext?
) -> ItemListController {
    let queryAtomic = Atomic<String>(value: "")
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    weak var controllerRef: ItemListController?

    let runAfterDismiss: (@escaping () -> Void) -> Void = { block in
        DispatchQueue.main.async {
            if let nav = controllerRef?.navigationController as? NavigationController,
               nav.topViewController === controllerRef {
                _ = nav.popViewController(animated: true)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                block()
            }
        }
    }

    let allItems: [MTSpotlightCommandItem] = {
        let ctx = accountContext
        let mCtx = menuContext
        var items: [MTSpotlightCommandItem] = []

        items.append(MTSpotlightCommandItem(
            symbol: "waveform.badge.person.crop",
            tint: UIColor(red: 0.96, green: 0.38, blue: 0.68, alpha: 1.0),
            title: "AI Клон голоса (Fish Audio)",
            subtitle: "Клонирование голоса по образцу ГС, войслайна или аниме-персонажа",
            keywords: "fish audio клон голос аниме elevenlabs tts 506",
            action: {
                runAfterDismiss {
                    if let mCtx {
                        mCtx.open(tab: .mediaVoice)
                    } else if let nav = ctx.sharedContext.mainWindow?.viewController as? NavigationController {
                        if let url = URL(string: "mediatok://fishaudio"),
                           MTLifecycleHooks.handleURL(url, context: ctx, navigationController: nav) {
                            return
                        }
                        nav.pushViewController(mtMakeSettingsController(context: ctx))
                        MTMediaTokWave5Tools.showToast(context: ctx, text: "Открой Медиа и звонки › Голос › AI Клон голоса (Fish Audio)")
                    }
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "eye.trianglebadge.exclamationmark.fill",
            tint: UIColor(red: 0.42, green: 0.80, blue: 0.98, alpha: 1.0),
            title: "Призрачный Сейф-Фото (Стеганография)",
            subtitle: "Спрячь или извлеки секретный текст прямо из пикселей PNG (.stego)",
            keywords: "stego стеганография секрет фото png 501",
            action: {
                runAfterDismiss {
                    MTMediaTokWave12Tools.presentStegoStudio(context: ctx, initialImage: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "slider.horizontal.3",
            tint: UIColor(red: 0.68, green: 0.48, blue: 1.0, alpha: 1.0),
            title: "Голос-Студия FX (Диктор / Рация / Демон)",
            subtitle: "Изменение голоса в реальном времени и рендер .ogg (.vfx)",
            keywords: "vfx voice голос демон рация диктор робот бурундук 502",
            action: {
                runAfterDismiss {
                    MTMediaTokWave12Tools.presentVoiceFxStudio(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "flame.fill",
            tint: UIColor(red: 1.0, green: 0.42, blue: 0.28, alpha: 1.0),
            title: "Сгорающая AES-256 записка с PIN и TTL",
            subtitle: "Одноразовый секрет с таймером 10с и самоуничтожением (.burn)",
            keywords: "burn бомба записка pin aes секрет 503",
            action: {
                runAfterDismiss {
                    MTMediaTokWave12Tools.presentBurnNoteComposer(context: ctx, peerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "film.stack.fill",
            tint: UIColor(red: 0.98, green: 0.62, blue: 0.24, alpha: 1.0),
            title: "Кино-карточка цитат (1:1 / 9:16 / 16:9)",
            subtitle: "Стеклянная карточка в стиле Apple Keynote / Ray.so в HD PNG (.cinematic)",
            keywords: "cinematic карточка цитата скриншот stories 504",
            action: {
                runAfterDismiss {
                    MTMediaTokWave12Tools.presentCinematicCard(context: ctx, initialText: nil, author: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "viewfinder.rectangular",
            tint: UIColor(red: 0.22, green: 0.86, blue: 0.66, alpha: 1.0),
            title: "OSINT-Рентген (EXIF / GPS / Фишинг-ссылки)",
            subtitle: "Анализ камеры/GPS в фото и проверка редиректов/спуфинга ссылок (.xray)",
            keywords: "xray osint exif gps фишинг ссылка редирект 505",
            action: {
                runAfterDismiss {
                    MTMediaTokWave12Tools.presentOsintXRay(context: ctx, initialUrl: nil, initialImageData: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "trash.slash.fill",
            tint: UIColor(red: 0.95, green: 0.28, blue: 0.30, alpha: 1.0),
            title: "Безопасный снос своих сообщений (.delme)",
            subtitle: "FaceID + подтверждение + выбор ЛС, групп или всех чатов (#208)",
            keywords: "delme wipe удалить снос сообщения лс группы 208",
            action: {
                runAfterDismiss {
                    MTMediaTokWave13Tools.presentDelMeGate(context: ctx, currentPeerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "externaldrive.fill.badge.checkmark",
            tint: UIColor(red: 0.25, green: 0.62, blue: 1.0, alpha: 1.0),
            title: "Фильтр тяжёлых медиа по весу (.heavy)",
            subtitle: "Сортировка от самых тяжёлых: >10 / >50 / >100 МБ (#263)",
            keywords: "heavy media фильтр вес размер файлы видео 263",
            action: {
                runAfterDismiss {
                    MTMediaTokWave13Tools.presentHeavyMediaScreen(context: ctx, initialPeerId: nil)
                }
            }
        ))

        for provider in MTMediaTokWave7Tools.snapshotExtraSpotlightProviders() {
            items.append(contentsOf: provider(ctx, runAfterDismiss))
        }

        items.append(MTSpotlightCommandItem(
            symbol: "lock.shield.fill",
            tint: UIColor(red: 0.98, green: 0.65, blue: 0.18, alpha: 1.0),
            title: MTMediaTokWave13Tools.isReadOnlyLocked ? "Выключить режим «Только чтение» (FaceID)" : "Включить режим «Только чтение» (.readonly)",
            subtitle: "Блокирует отправку сообщений, когда даёшь телефон в чужие руки (#242)",
            keywords: "readonly lock только чтение блокировка защита 242",
            action: {
                runAfterDismiss {
                    MTMediaTokWave13Tools.toggleReadOnlyLock(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "person.text.rectangle.fill",
            tint: UIColor(red: 0.40, green: 0.56, blue: 1.0, alpha: 1.0),
            title: "OSINT Поиск сообщений юзера (.osintuser)",
            subtitle: "Найти все сообщения автора по общим группам и Anti-Delete (#219)",
            keywords: "osint user сообщения автор поиск группы 219",
            action: {
                runAfterDismiss {
                    MTMediaTokWave14Tools.presentOsintUserSearch(context: ctx, targetAuthorId: nil, initialQuery: "")
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "clock.arrow.circlepath",
            tint: UIColor(red: 0.96, green: 0.36, blue: 0.44, alpha: 1.0),
            title: "Глобальный журнал удалений и правок (.audit)",
            subtitle: "Все удалённые и изменённые сообщения с поиском (#205 / #244 / #245)",
            keywords: "deleted audit log удалённые изменённые журнал антиделит 205 244 245",
            action: {
                runAfterDismiss {
                    MTMediaTokWave14Tools.presentGlobalAuditLog(context: ctx, initialPeerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "speaker.slash.fill",
            tint: UIColor(red: 0.96, green: 0.34, blue: 0.44, alpha: 1.0),
            title: "Авто-снос входящих в ЛС (.mute / .unmute)",
            subtitle: "Управление активными .mute-правилами и быстрый сброс (#207)",
            keywords: "mute unmute мут автоснос снос входящие лс 207",
            action: {
                runAfterDismiss {
                    MTMediaTokWave13Tools.presentMuteManager(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "ellipsis.message.fill",
            tint: UIColor(red: 0.32, green: 0.72, blue: 1.0, alpha: 1.0),
            title: "Фейк-статус (.typing / .recvideo / .recvoice / .sticker)",
            subtitle: "Отправка реального MTProto-статуса набора, записи ГС или видео (#249)",
            keywords: "typing recvideo recvoice sticker stoptyping фейк статус печатает гс 249",
            action: {
                runAfterDismiss {
                    mtPresentRecentChatPicker(context: ctx, title: "Выберите чат для фейк-статуса") { peerId, chatTitle in
                        mtPresentNativeActionSheet(
                            context: ctx,
                            title: "Фейк-статус: \(chatTitle) (5 минут)",
                            buttons: [
                                (title: "⌨️ Печатает...", isDestructive: false, action: {
                                    MTMediaTokWave13Tools.startFakeActivity(context: ctx, peerId: peerId, activity: .typingText, label: "печатает...", minutes: 5)
                                }),
                                (title: "🎥 Записывает видео...", isDestructive: false, action: {
                                    MTMediaTokWave13Tools.startFakeActivity(context: ctx, peerId: peerId, activity: .recordingInstantVideo, label: "записывает видео...", minutes: 5)
                                }),
                                (title: "🎙 Записывает ГС...", isDestructive: false, action: {
                                    MTMediaTokWave13Tools.startFakeActivity(context: ctx, peerId: peerId, activity: .recordingVoice, label: "записывает ГС...", minutes: 5)
                                }),
                                (title: "🎨 Выбирает стикер...", isDestructive: false, action: {
                                    MTMediaTokWave13Tools.startFakeActivity(context: ctx, peerId: peerId, activity: .choosingSticker, label: "выбирает стикер...", minutes: 5)
                                }),
                                (title: "⏹ Остановить фейк-статус", isDestructive: true, action: {
                                    MTMediaTokWave13Tools.stopFakeActivity(context: ctx, peerId: peerId)
                                })
                            ]
                        )
                    }
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "square.and.arrow.up.fill",
            tint: UIColor(red: 0.24, green: 0.78, blue: 0.64, alpha: 1.0),
            title: "Экспорт диалога HTML / JSON / TXT (.exportchat)",
            subtitle: "Автономный архив переписки с поиском в тёмной теме (#272)",
            keywords: "export exportchat html json txt экспорт архив диалог 272",
            action: {
                runAfterDismiss {
                    mtPresentRecentChatPicker(context: ctx, title: "Выберите чат для экспорта") { peerId, _ in
                        MTMediaTokWave14Tools.presentExportFormatPicker(context: ctx, peerId: peerId)
                    }
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "textformat.abc.dottedunderline",
            tint: UIColor(red: 0.42, green: 0.84, blue: 0.56, alpha: 1.0),
            title: "Исправить раскладку и орфографию (.spell / .layoutfix)",
            subtitle: "Офлайн проверка RU/EN + исправление QWERTY-раскладки и пунктуации (#166)",
            keywords: "spell layoutfix autocorrect раскладка орфография текст пунктуация 166",
            action: {
                runAfterDismiss {
                    mtPresentNativePrompt(
                        context: ctx,
                        title: "Корректор текста (.spell)",
                        subtitle: "Исправление раскладки и опечаток:",
                        value: UIPasteboard.general.string ?? "",
                        placeholder: "ghbdtn vbh..."
                    ) { raw in
                        let fixed = MTMediaTokWave14Tools.fixTextSpellingAndPunctuation(raw)
                        guard !fixed.isEmpty else { return }
                        UIPasteboard.general.string = fixed
                        MTMediaTokWave5Tools.showToast(context: ctx, text: "Исправлено и скопировано: \(fixed.prefix(60))")
                    }
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "eye.slash.circle.fill",
            tint: UIColor(red: 0.62, green: 0.42, blue: 0.98, alpha: 1.0),
            title: "Режим Стримера: Блюр экрана (.streamblur)",
            subtitle: "Плавающая кнопка мгновенного размытия чатов при записи экрана (#225)",
            keywords: "streamblur sblur streamer стрим блюр размытие запись экрана 225",
            action: {
                runAfterDismiss {
                    MTMediaTokWave14Tools.toggleStreamerBlur(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "flame.fill",
            tint: UIColor(red: 1.0, green: 0.45, blue: 0.20, alpha: 1.0),
            title: "Экстренная очистка кэша (.panicclean)",
            subtitle: "Мгновенная чистка временных файлов и URLCache (#235)",
            keywords: "panic clean cache очистка кэш экстренно 235",
            action: {
                runAfterDismiss {
                    MTMediaTokWave14Tools.presentPanicCleanAlert(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "sparkles.rectangle.stack.fill",
            tint: UIColor(red: 0.54, green: 0.44, blue: 1.0, alpha: 1.0),
            title: "Студия эффектов профиля + Discord Lanyard (.nickfx)",
            subtitle: "Рамки аватара, свечение/градиент ника и Live-музыка (#3/#6/#7/#8/#10)",
            keywords: "nickfx avatar frame рамка ник градиент музыка lanyard discord 3 6 7 8 10",
            action: {
                runAfterDismiss {
                    MTMediaTokWave15Tools.presentProfileFxStudio(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "storefront.fill",
            tint: UIColor(red: 0.18, green: 0.72, blue: 0.98, alpha: 1.0),
            title: "Браузер маркета Portals NFT (.portals)",
            subtitle: "Живой поиск RU/EN, фильтры редкости <0.5% / ≤1% / Rare (#51/#52)",
            keywords: "portals nft маркет подарки редкость пепе 51 52",
            action: {
                runAfterDismiss {
                    MTMediaTokWave15Tools.presentPortalsBrowser(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "shield.lefthalf.filled.slash",
            tint: UIColor(red: 0.96, green: 0.32, blue: 0.36, alpha: 1.0),
            title: MTMediaTokWave7Tools.isAntiCasinoEnabled ? "Анти-Казино щит: ВКЛ (.anticasino)" : "Анти-Казино щит: ВЫКЛ (.anticasino)",
            subtitle: "Скрывает спам казино, слоты, 1win/1xbet/Melbet/Vulkan/Pin-Up, фриспины и 🎰",
            keywords: "anticasino nocasino casino казино слоты 1win 1xbet melbet mostbet vulkan pin-up фриспины спам фильтр щит",
            action: {
                runAfterDismiss {
                    MTMediaTokWave7Tools.toggleAntiCasinoShield(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "hammer.fill",
            tint: UIColor(red: 0.68, green: 0.36, blue: 0.96, alpha: 1.0),
            title: "Симулятор крафта NFT (.craft)",
            subtitle: "Случайный крафт редких комбинаций Модель+Фон+Узор (#83)",
            keywords: "craft крафт nft подарки 83",
            action: {
                runAfterDismiss {
                    MTMediaTokWave15Tools.presentCraftSimulator(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "qrcode",
            tint: UIColor(red: 0.22, green: 0.84, blue: 0.56, alpha: 1.0),
            title: "Экспорт/Импорт NFT в JSON и QR (.nftexport)",
            subtitle: "Перенос коллекции JSON и QR-передача NFT (#85/#86)",
            keywords: "nft json qr экспорт импорт 85 86",
            action: {
                runAfterDismiss {
                    MTMediaTokWave15Tools.presentNftJsonManager(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "moon.stars.fill",
            tint: UIColor(red: 0.36, green: 0.44, blue: 0.92, alpha: 1.0),
            title: "Режим «Ночной кинотеатр» (.cinema)",
            subtitle: "Снижение точки белого и мягкое затемнение экрана ночью (#132)",
            keywords: "cinema night dim ночной кинотеатр затемнение 132",
            action: {
                runAfterDismiss {
                    MTMediaTokWave16Tools.toggleNightCinemaMode(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "bookmark.circle.fill",
            tint: UIColor(red: 0.98, green: 0.68, blue: 0.22, alpha: 1.0),
            title: "Таймкоды-закладки видео (.vbm)",
            subtitle: "Сохраняй точные секунды и заметки к длинным видео (#134)",
            keywords: "vbm video bookmarks timecode таймкоды закладки 134",
            action: {
                runAfterDismiss {
                    MTMediaTokWave16Tools.presentVideoBookmarks(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "waveform.path",
            tint: UIColor(red: 0.20, green: 0.78, blue: 0.98, alpha: 1.0),
            title: "Редактор волны ГС — Waveform Art (.waveform)",
            subtitle: "Нарисуй любую форму волны голосового (видно всем!) (#355)",
            keywords: "waveform waveart волна голосовое гс 355",
            action: {
                runAfterDismiss {
                    MTMediaTokWave16Tools.presentWaveformArtEditor(context: ctx, peerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "music.mic",
            tint: UIColor(red: 0.94, green: 0.34, blue: 0.58, alpha: 1.0),
            title: "Аудиофайл → Голосовое сообщение (.atv)",
            subtitle: "Отправка любого .mp3/.m4a/.wav как настоящего ГС с волной (#354)",
            keywords: "atv audiotovoice mp3 voice аудио голосовое 354",
            action: {
                runAfterDismiss {
                    MTMediaTokWave16Tools.presentAudioToVoicePicker(context: ctx, peerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "speaker.wave.3.fill",
            tint: UIColor(red: 0.62, green: 0.42, blue: 0.98, alpha: 1.0),
            title: "Саундпад — Soundboard (.soundboard)",
            subtitle: "Синтез мемных звуков и мгновенная отправка как ГС (#363)",
            keywords: "soundboard sb саундпад мемы звуки голосовые 363",
            action: {
                runAfterDismiss {
                    MTMediaTokWave16Tools.presentSoundboard(context: ctx, peerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "slider.horizontal.3",
            tint: UIColor(red: 0.24, green: 0.66, blue: 1.0, alpha: 1.0),
            title: "UI & Glass Студия + Анти-телеметрия (.uistudio)",
            subtitle: "Радиус пузырей 0–26pt, стекло, локальные эмодзи (#297/#298/#308/#283/#232)",
            keywords: "uistudio glass bubbles emoji telemetry пузыри стекло эмодзи 297 298 308 283 232",
            action: {
                runAfterDismiss {
                    MTMediaTokWave17Tools.presentUiStudio(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "archivebox.fill",
            tint: UIColor(red: 0.24, green: 0.82, blue: 0.52, alpha: 1.0),
            title: "Полный бэкап настроек .mediatok (.backup)",
            subtitle: "Экспорт и импорт всей конфигурации MediaTok в один файл (#334)",
            keywords: "backup mediatok экспорт импорт бэкап конфиг 334",
            action: {
                runAfterDismiss {
                    MTMediaTokWave17Tools.presentFullBackupManager(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "shazam.logo.fill",
            tint: UIColor(red: 0.16, green: 0.56, blue: 1.0, alpha: 1.0),
            title: "ShazamKit — Распознать трек (.shazam)",
            subtitle: "Определение играющей музыки через микрофон Apple ShazamKit (#124)",
            keywords: "shazam track music шазам трек музыка 124",
            action: {
                runAfterDismiss {
                    MTMediaTokWave18Tools.presentShazamRecognizer(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "shield.lefthalf.filled.badge.checkmark",
            tint: UIColor(red: 0.96, green: 0.34, blue: 0.36, alpha: 1.0),
            title: "Детектор скама, фишинга и подмен (.scamcheck)",
            subtitle: "Анализ текста/ссылок на IDN-подмены, IP-логгеры и дрейнеры (#157)",
            keywords: "scamcheck phishing скам фишинг ссылка проверка 157",
            action: {
                runAfterDismiss {
                    MTMediaTokWave18Tools.presentScamReport(context: ctx, text: UIPasteboard.general.string ?? "")
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "key.slash.fill",
            tint: UIColor(red: 0.98, green: 0.56, blue: 0.18, alpha: 1.0),
            title: "Ложный пароль и Паник-режим (.fakepass)",
            subtitle: "Мгновенная маскировка профиля, NFT и правил по паник-коду (#210)",
            keywords: "fakepass panic ложный пароль паник маскировка 210",
            action: {
                runAfterDismiss {
                    MTMediaTokWave18Tools.presentFakePasscodeManager(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "bell.and.waves.left.and.right.fill",
            tint: UIColor(red: 0.58, green: 0.44, blue: 1.0, alpha: 1.0),
            title: "Защиты от случайных кликов и Звуки (.guards / .sounds)",
            subtitle: "Подтверждение звонков, фильтр рекламы, паки звуков ICQ/Discord (#212/#161/#306)",
            keywords: "guards sounds защита звонки звуки icq discord реклама 212 161 306",
            action: {
                runAfterDismiss {
                    MTMediaTokWave18Tools.presentGuardsAndSounds(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "bubble.left.and.text.bubble.right.fill",
            tint: UIColor(red: 0.24, green: 0.78, blue: 0.68, alpha: 1.0),
            title: "Конструктор скрин-сообщения (.fakemsg)",
            subtitle: "Локальная карточка сообщения от любого автора и времени в PNG (#227/#228)",
            keywords: "fakemsg fakechat фейк сообщение скриншот 227 228",
            action: {
                runAfterDismiss {
                    MTMediaTokWave18Tools.presentFakeMessageBuilder(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "flame.fill",
            tint: UIColor(red: 0.96, green: 0.24, blue: 0.24, alpha: 1.0),
            title: "Снос всех чатов и ТГК по паролю (.nukeall)",
            subtitle: "Полное удаление переписок и выход из каналов по секретному паролю (#1029)",
            keywords: "nukeall wipeaccount снос удалить все чаты тгк пароль 1029",
            action: {
                runAfterDismiss {
                    MTMediaTokWave19Tools.presentNukeAllScreen(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "lock.shield.fill",
            tint: UIColor(red: 0.96, green: 0.42, blue: 0.20, alpha: 1.0),
            title: "Киберзащита: Snatch Lock & USB Lockdown (.cyberlock)",
            subtitle: "Блокировка при рывке из рук (>3.6G), кабеле USB и анти-скрин в тот же чат (#801/#802/#828)",
            keywords: "cyberlock snatch usb screenshot защита рывок кабель скриншот 801 802 828",
            action: {
                runAfterDismiss {
                    MTMediaTokWave19Tools.presentCyberLockSettings(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "checkmark.shield.fill",
            tint: UIColor(red: 0.20, green: 0.80, blue: 0.54, alpha: 1.0),
            title: "Проверка утечек k-Anonymity (.breach)",
            subtitle: "Проверка пароля по базе HIBP без отправки самой строки (#823)",
            keywords: "breach hibp leak утечка пароль проверка 823",
            action: {
                runAfterDismiss {
                    MTMediaTokWave19Tools.presentBreachChecker(context: ctx, initialQuery: "")
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "crown.fill",
            tint: UIColor(red: 0.98, green: 0.76, blue: 0.18, alpha: 1.0),
            title: "MediaTok Pro: Мастер 60с и Конструктор команд (.pro)",
            subtitle: "Профили в 1 тап и создание своих слэш-модулей по лицензии Pro (#999/#1000)",
            keywords: "pro wizard builder мастер конструктор подписка 999 1000",
            action: {
                runAfterDismiss {
                    MTMediaTokWave19Tools.presentMediaTokProHub(context: ctx, peerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "phone.arrow.down.left.fill",
            tint: UIColor(red: 0.24, green: 0.72, blue: 0.98, alpha: 1.0),
            title: "Скрытие CallKit, Секундомер набора и DC (.wave20)",
            subtitle: "Скрыть звонки из iPhone, секундомер печатает, DC-точка, склейка ссылок (#776/#537/#995/#992)",
            keywords: "wave20 callrecents callkit dcheader stopwatch звонки печатает ссылки капча 776 537 995 992 503",
            action: {
                runAfterDismiss {
                    MTMediaTokWave20Tools.presentWave20Hub(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "text.badge.plus",
            tint: UIColor(red: 0.42, green: 0.84, blue: 0.62, alpha: 1.0),
            title: "Быстрые сокращения ;аббр (.macros)",
            subtitle: "Мгновенная автозамена коротких триггеров при отправке (#990)",
            keywords: "macros abbr сокращения фразы автозамена 990",
            action: {
                runAfterDismiss {
                    MTMediaTokWave20Tools.presentMacrosEditor(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "music.quarternote.3",
            tint: UIColor(red: 0.94, green: 0.36, blue: 0.66, alpha: 1.0),
            title: "Songlink — Трек на всех площадках (.songlink)",
            subtitle: "Поиск трека из буфера в Apple Music, Spotify, YouTube Music и Яндекс (#928)",
            keywords: "songlink odesli spotify apple music яндекс трек ссылка 928",
            action: {
                runAfterDismiss {
                    MTMediaTokWave20Tools.resolveSonglink(context: ctx, urlOrQuery: UIPasteboard.general.string ?? "", peerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "sparkles.tv.fill",
            tint: UIColor(red: 0.38, green: 0.68, blue: 1.0, alpha: 1.0),
            title: "Metal GPU Шейдеры & 3D Параллакс (.shaders)",
            subtitle: "Живые 60fps шейдеры CAMetalLayer, гироскоп и локальные обои на чат (#988/#986/#984)",
            keywords: "shaders metal parallax chatbg шейдеры обои гироскоп параллакс 988 986 984",
            action: {
                runAfterDismiss {
                    MTMediaTokWave21Tools.presentShaderStudio(context: ctx, peerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "music.note.house.fill",
            tint: UIColor(red: 0.98, green: 0.34, blue: 0.56, alpha: 1.0),
            title: "Офлайн Музыкальный Хаб (.music)",
            subtitle: "Плеер в стиле Apple Music, сохранение треков и история прослушиваний (#901/#923/#926)",
            keywords: "music musichub player музыка плеер офлайн 901 923 926",
            action: {
                runAfterDismiss {
                    MTMediaTokWave21Tools.presentOfflineMusicHub(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "camera.aperture",
            tint: UIColor(red: 0.18, green: 0.84, blue: 0.88, alpha: 1.0),
            title: "Pro-Камера Кружков: DualCam & Таймлапс (.procam)",
            subtitle: "Две камеры одновременно, таймлапс 2x/4x/8x, стаб, кольцевой свет и Гео-сейф (#703/#710/#712/#803)",
            keywords: "procam dualcam timelapse ringlight wave22 кружок камера таймлапс док 703 710 712 803 981",
            action: {
                runAfterDismiss {
                    MTMediaTokWave22Tools.presentWave22Hub(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "magnifyingglass.circle.fill",
            tint: UIColor(red: 0.44, green: 0.62, blue: 1.0, alpha: 1.0),
            title: "Поиск сразу по ВСЕМ аккаунтам (.searchall)",
            subtitle: "Глобальный поиск фразы одновременно по всем подключённым аккаунтам (#1107)",
            keywords: "searchall multiaccount поиск все аккаунты твинки 1107",
            action: {
                runAfterDismiss {
                    MTMediaTokWave23Tools.presentCrossAccountSearch(context: ctx, initialQuery: "")
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "crown.fill",
            tint: UIColor(red: 0.96, green: 0.78, blue: 0.16, alpha: 1.0),
            title: "MediaTok Ultimate: @tribute, VIP-друзья и Юзербот (.prostore)",
            subtitle: "Оплата @tribute, вечный Pro друзьям по ID, анти-кряк, авто-чистка 24ч и буст (#1460–#1500)",
            keywords: "prostore tribute vipfriends scrub wave23 трибьют про друзья антикряк 1475 1481 1500",
            action: {
                runAfterDismiss {
                    MTMediaTokWave23Tools.presentCommercialProSuite(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "wallet.pass.fill",
            tint: UIColor(red: 0.16, green: 0.68, blue: 0.98, alpha: 1.0),
            title: "Перевод по адресу с комментом: Tonkeeper & xRocket (.tonpay)",
            subtitle: "Быстрый перевод TON с комментарием/мемо через Tonkeeper или чек @xrocket",
            keywords: "tonpay tonkeeper xrocket ton кошелек перевод адрес коммент",
            action: {
                runAfterDismiss {
                    MTMediaTokWave24Tools.presentTonkeeperAndXRocketTransfer(context: ctx, initialAddress: "", peerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "shield.checkered",
            tint: UIColor(red: 0.22, green: 0.86, blue: 0.54, alpha: 1.0),
            title: "Анти-Джейлбрейк & Защита песочницы (.jbcheck)",
            subtitle: "Проверка Dopamine / palera1n / ElleKit / Frida / dyld инжектов + перелив шапки iOS 27",
            keywords: "jbcheck antijb jailbreak dopamine frida ios27bar джейлбрейк защита книги apple books",
            action: {
                runAfterDismiss {
                    MTMediaTokWave24Tools.presentJailbreakSecurityReport(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "bolt.bubble.fill",
            tint: UIColor(red: 1.0, green: 0.42, blue: 0.24, alpha: 1.0),
            title: "Авто-Первонах, Промо-Снайпер & OTC-Щит (.firstcom)",
            subtitle: "Коммент на новые посты со спин-текстом, ловля промокодов и защита от OTC-скама в БИО (#1002/#1005/#1065)",
            keywords: "firstcom promosnipe otcguard первонах промокод скам био 1002 1005 1065 1037",
            action: {
                runAfterDismiss {
                    MTMediaTokWave25Tools.presentWave25Hub(context: ctx, currentPeerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "book.pages.fill",
            tint: UIColor(red: 0.34, green: 0.68, blue: 1.0, alpha: 1.0),
            title: "Справочник всех команд MediaTok (.help)",
            subtitle: "Полный список всех слэш-команд с описанием на русском и копированием в 1 тап (#1440)",
            keywords: "help commands справочник команды список 1440",
            action: {
                runAfterDismiss {
                    MTMediaTokWave25Tools.presentInteractiveCommandHelp(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "character.bubble.fill",
            tint: UIColor(red: 0.32, green: 0.68, blue: 1.0, alpha: 1.0),
            title: "Переводчик текста на фото / манге (OCR)",
            subtitle: "Распознавание облачков текста и перевод поверх картинки (.trimg)",
            keywords: "ocr манга перевод фото translate image 479",
            action: {
                runAfterDismiss {
                    MTMediaTokWave11Tools.presentImageTranslator(context: ctx, initialImage: nil, peerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "wand.and.rays",
            tint: UIColor(red: 0.96, green: 0.44, blue: 0.82, alpha: 1.0),
            title: "Magic Eraser — умный ластик на фото",
            subtitle: "Стирание лишних объектов и водяных знаков пальцем (.erase)",
            keywords: "eraser ластик стереть объект фото 481",
            action: {
                runAfterDismiss {
                    MTMediaTokWave11Tools.presentMagicEraser(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "sparkles.rectangle.stack.fill",
            tint: UIColor(red: 0.44, green: 0.78, blue: 1.0, alpha: 1.0),
            title: "4K Upscale & Enhance фото",
            subtitle: "Увеличение разрешения 2×/4× и повышение резкости (.upscale)",
            keywords: "upscale 4k апскейл качество резкость фото waifu2x 482",
            action: {
                runAfterDismiss {
                    MTMediaTokWave11Tools.presentUpscaler(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "gamecontroller.fill",
            tint: UIColor(red: 0.42, green: 0.88, blue: 0.48, alpha: 1.0),
            title: "Мини-игры: Крестики-нолики & 2048",
            subtitle: "Синхронизация ходов в чате между клиентами MediaTok (.game)",
            keywords: "игры game крестики нолики 2048 467",
            action: {
                runAfterDismiss {
                    MTMediaTokWave11Tools.presentMiniGames(context: ctx, peerId: nil, initialTab: 0)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "newspaper.fill",
            tint: UIColor(red: 1.0, green: 0.58, blue: 0.24, alpha: 1.0),
            title: "Встроенный RSS-ридер",
            subtitle: "Чтение RSS/Atom лент (Habr, HN, Apple и свои) + репост в чат (.rss)",
            keywords: "rss новости ридер ленты 470",
            action: {
                runAfterDismiss {
                    MTMediaTokWave11Tools.presentRssReader(context: ctx, peerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "doc.on.clipboard.fill",
            tint: UIColor(red: 0.36, green: 0.74, blue: 0.98, alpha: 1.0),
            title: "Общий буфер обмена Телефон ↔ ПК",
            subtitle: "Мгновенная синхронизация текста между iPhone и Windows (.pcclip / .syncclip)",
            keywords: "clipboard буфер пк windows sync pcclip syncclip 419",
            action: {
                runAfterDismiss {
                    MTMediaTokWave11Tools.presentSharedClipboard(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "bolt.fill",
            tint: UIColor(red: 1.0, green: 0.80, blue: 0.22, alpha: 1.0),
            title: "Siri / Команды, Виджеты, iPad-клавиши, Миграция",
            subtitle: "URL-схемы mediatok://, Widget JSON, авто-миграция базы (.shortcuts)",
            keywords: "siri shortcuts команды виджеты клавиатура миграция 487 488 489 494",
            action: {
                runAfterDismiss {
                    MTMediaTokWave11Tools.presentEcosystemHub(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "paintpalette.fill",
            tint: UIColor(red: 0.98, green: 0.46, blue: 0.64, alpha: 1.0),
            title: "Конструктор стикерпаков (512×512 PNG)",
            subtitle: "Скруглённый стикер с подписью и прямой отправкой в @Stickers (.makesticker)",
            keywords: "sticker стикер конструктор 512 png stickers 456",
            action: {
                runAfterDismiss {
                    MTMediaTokWave10Tools.presentStickerMaker(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "puzzlepiece.extension.fill",
            tint: UIColor(red: 0.56, green: 0.52, blue: 1.0, alpha: 1.0),
            title: "Mini Apps Power Pack (#451–#455)",
            subtitle: "Блок fullscreen/вибрации, подмена платформы, мульти-окна, автокликер, DevTools",
            keywords: "miniapps миниапп fullscreen платформа автокликер devtools 451 452 453 454 455",
            action: {
                runAfterDismiss {
                    MTMediaTokWave10Tools.presentMiniAppsStudio(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "waveform.and.mic",
            tint: UIColor(red: 0.34, green: 0.84, blue: 0.78, alpha: 1.0),
            title: "Пресеты Voicemod (Экспорт / Импорт)",
            subtitle: "Обмен JSON-пресетами голоса (#380)",
            keywords: "voicemod пресеты голос экспорт импорт 380",
            action: {
                runAfterDismiss {
                    MTMediaTokWave10Tools.presentVoicemodPresetsSheet(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "antenna.radiowaves.left.and.right",
            tint: UIColor(red: 0.28, green: 0.82, blue: 0.54, alpha: 1.0),
            title: "Спидтест DC1–DC5 и монитор сети",
            subtitle: "Замер пинга дата-центров Telegram, Catbox CDN и ntfy (.dc)",
            keywords: "dc speedtest ping сеть замер пинг датацентр 406 415",
            action: {
                runAfterDismiss {
                    MTMediaTokWave9Tools.presentDcSpeedtest(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "network.badge.shield.half.filled",
            tint: UIColor(red: 0.28, green: 0.66, blue: 1.0, alpha: 1.0),
            title: "Сеть, VPN-слот, Аккаунты (∞) и Sync v2",
            subtitle: "Split Tunneling, прокси на аккаунт, клонирование, DoH, SHA-256 (.vpn)",
            keywords: "vpn split tunnel proxy прокси аккаунты клон sync doh sha256 401 402 422 423 495 417",
            action: {
                runAfterDismiss {
                    MTMediaTokWave9Tools.presentWave3NetworkHub(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "person.crop.rectangle.stack.fill",
            tint: UIColor(red: 0.76, green: 0.48, blue: 0.98, alpha: 1.0),
            title: "Примерочная профиля (MediaTok Sandbox)",
            subtitle: "Живой превью темы, рамки, эффекта, статуса и погоды до сохранения (.sandbox)",
            keywords: "sandbox примерочная профиль превью баннер рамка 499",
            action: {
                runAfterDismiss {
                    MTMediaTokWave8Tools.presentProfileSandbox(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "qrcode.viewfinder",
            tint: UIColor(red: 0.38, green: 0.78, blue: 1.0, alpha: 1.0),
            title: "Красивый QR-код профиля",
            subtitle: "Градиентная QR-карточка с бейджем MediaTok (.myqr)",
            keywords: "qr код профиль карточка градиент 466",
            action: {
                runAfterDismiss {
                    MTMediaTokWave8Tools.presentProfileQR(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "face.dashed.fill",
            tint: UIColor(red: 0.98, green: 0.54, blue: 0.38, alpha: 1.0),
            title: "Размытие лиц на фото (Apple Vision)",
            subtitle: "Автоматический поиск и размытие лиц в 1 тап (.blurface)",
            keywords: "blur face лица размытие фото приватность 460",
            action: {
                runAfterDismiss {
                    MTMediaTokWave8Tools.presentFaceBlurPicker(context: ctx, targetPeerId: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "doc.viewfinder",
            tint: UIColor(red: 0.34, green: 0.74, blue: 0.98, alpha: 1.0),
            title: "Сканер документов → PDF",
            subtitle: "Сканирование камерой в многостраничный PDF (.scanpdf)",
            keywords: "scan pdf скан документ камера 461",
            action: {
                runAfterDismiss {
                    MTMediaTokWave8Tools.presentDocumentScanner(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "signature",
            tint: UIColor(red: 0.96, green: 0.72, blue: 0.28, alpha: 1.0),
            title: "Подписать PDF пальцем",
            subtitle: "Наложение рукописной подписи на любой PDF (.signpdf)",
            keywords: "sign pdf подпись документ 462",
            action: {
                runAfterDismiss {
                    MTMediaTokWave8Tools.presentPdfFilePickerForSignature(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "cloud.sun.fill",
            tint: UIColor(red: 0.38, green: 0.82, blue: 0.98, alpha: 1.0),
            title: "Живая погода в профиле (Open-Meteo)",
            subtitle: "Подбор эффекта и статуса под погоду твоего города (.weather)",
            keywords: "weather погода город дождь снег солнце 497",
            action: {
                runAfterDismiss {
                    MTMediaTokWave8Tools.presentWeatherSetup(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "battery.100.bolt",
            tint: UIColor(red: 0.32, green: 0.88, blue: 0.48, alpha: 1.0),
            title: "Спуфинг батареи и зарядки",
            subtitle: "Подмена процента заряда в системных отчётах MediaTok",
            keywords: "battery spoof батарея зарядка спуфинг 486",
            action: {
                runAfterDismiss {
                    MTMediaTokWave8Tools.presentBatterySpoofSheet(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "music.note.list",
            tint: UIColor(red: 0.98, green: 0.38, blue: 0.56, alpha: 1.0),
            title: "Текст песни (LRC Караоке)",
            subtitle: "Синхронизация с плеером Telegram через lrclib.net (.lyrics)",
            keywords: "lyrics lrc музыка текст песни караоке спотифай spotify 371",
            action: {
                runAfterDismiss {
                    MTMediaTokWave7Tools.presentLyricsViewer(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "arrow.triangle.2.circlepath",
            tint: UIColor(red: 0.28, green: 0.72, blue: 1.0, alpha: 1.0),
            title: "Переподключить сеть (Force Reconnect)",
            subtitle: "Мгновенный сброс зависшего соединения Telegram (.reconnect)",
            keywords: "reconnect сеть интернет сброс переподключить пинг 416",
            action: {
                runAfterDismiss {
                    MTMediaTokWave7Tools.forceReconnect(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "mic.badge.plus",
            tint: UIColor(red: 0.96, green: 0.44, blue: 0.44, alpha: 1.0),
            title: "Голосовые (ГС): Подтверждение и 99:59",
            subtitle: "Подтверждать отправку ГС и настраивать фейк-длительность",
            keywords: "voice гс голосовое подтверждение 99:59 длительность 377 379",
            action: {
                runAfterDismiss {
                    MTMediaTokWave7Tools.presentVoiceToolsSheet(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "person.crop.circle.badge.sparkles",
            tint: UIColor(red: 0.54, green: 0.52, blue: 1.0, alpha: 1.0),
            title: "Визуальный профиль 4K (Discord Studio)",
            subtitle: "Баннер 4K, рамка аватара, эффекты, музыка, Steam/Roblox",
            keywords: "profile профиль баннер рамка эффект discord 4k музыка",
            action: {
                runAfterDismiss {
                    if let mCtx {
                        MTMediaTokDiscordProfile.presentOwnEditor(context: mCtx)
                    } else {
                        MTMediaTokDiscordProfile.presentEditor(context: ctx, peerId: ctx.account.peerId, isOwn: true, onDone: nil)
                    }
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "play.rectangle.on.rectangle.fill",
            tint: UIColor(red: 0.98, green: 0.34, blue: 0.52, alpha: 1.0),
            title: "TikTok-лента каналов",
            subtitle: "Вертикальная свайп-лента видео и кружков из каналов",
            keywords: "tiktok reels shorts лента видео кружки",
            action: {
                runAfterDismiss {
                    let feed = MTTikTokFeedViewController(context: ctx, navigationController: mCtx?.navigationController)
                    MTMediaTokWave5Tools.presentOnRoot(feed)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "face.smiling.inverse",
            tint: UIColor(red: 1.0, green: 0.72, blue: 0.24, alpha: 1.0),
            title: "/stickers — База 10к стикеров + ИИ",
            subtitle: "Быстрый поиск, OCR и загрузка папок по Wi-Fi",
            keywords: "stickers стикеры поиск ии wifi база",
            action: {
                runAfterDismiss {
                    if let mCtx {
                        MTMediaTokStickerVault.presentManagerFromMenu(context: mCtx)
                    } else {
                        MTMediaTokStickerVault.presentPicker(context: ctx, targetPeerId: nil, initialQuery: "")
                    }
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "dock.rectangle",
            tint: UIColor(red: 0.42, green: 0.72, blue: 0.98, alpha: 1.0),
            title: "Редактор нижнего бара",
            subtitle: "Пресеты таббара, парящий бар, скрыть вкладки",
            keywords: "tabbar таббар бар нижняя панель 110",
            action: {
                runAfterDismiss {
                    mtPushNativeController(MTMediaTokWave6Tools.makeBottomBarStudioController(context: ctx), context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "flame.circle.fill",
            tint: UIColor(red: 1.0, green: 0.48, blue: 0.20, alpha: 1.0),
            title: "Огоньки чатов (Топ серий)",
            subtitle: "Активные серии переписок и заморозки",
            keywords: "streaks огоньки серии рейтинг",
            action: {
                runAfterDismiss {
                    MTMediaTokWave5Tools.presentStreaksLeaderboard(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "arcade.stick.console.fill",
            tint: UIColor(red: 0.56, green: 0.84, blue: 0.36, alpha: 1.0),
            title: "Мини-игры MediaTok",
            subtitle: "2048 и Крестики-нолики без интернета",
            keywords: "games игры 2048 сапер minesweeper",
            action: {
                runAfterDismiss {
                    MTMediaTokWave11Tools.presentMiniGames(context: ctx, peerId: nil, initialTab: 1)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "text.badge.plus",
            tint: UIColor(red: 0.98, green: 0.74, blue: 0.26, alpha: 1.0),
            title: "Сниппеты / Макросы (.sn)",
            subtitle: "Сохранённые быстрые шаблоны текста",
            keywords: "snippets сниппеты макросы шаблоны sn",
            action: {
                runAfterDismiss {
                    MTMediaTokWave6Tools.presentSnippetsSheet(context: ctx, onPick: nil)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "star.circle.fill",
            tint: UIColor(red: 0.72, green: 0.48, blue: 1.0, alpha: 1.0),
            title: "Премиум Эмодзи (без подписки)",
            subtitle: "Клавиатура, отправка в чатах и эмодзи-статус",
            keywords: "emoji premium эмодзи премиум статус",
            action: {
                runAfterDismiss {
                    if let mCtx {
                        MTMediaTokWave5Tools.presentPremiumEmojiSheet(context: mCtx)
                    } else {
                        let enabled = MTMediaTokWave5Tools.isPremiumEmojiEnabled
                        mtPresentNativeActionSheet(
                            context: ctx,
                            title: enabled ? "✨ Премиум Эмодзи: ВКЛ" : "✨ Премиум Эмодзи: ВЫКЛ",
                            buttons: [
                                (title: enabled ? "Выключить Премиум Эмодзи" : "✨ Включить Премиум Эмодзи", isDestructive: false, action: {
                                    MTMediaTokWave5Tools.isPremiumEmojiEnabled.toggle()
                                    MTMediaTokWave5Tools.showToast(context: ctx, text: MTMediaTokWave5Tools.isPremiumEmojiEnabled ? "✨ Премиум Эмодзи включены!" : "Премиум Эмодзи выключены")
                                }),
                                (title: "🧹 Сбросить эмодзи-статус в профиле", isDestructive: true, action: {
                                    MTMediaTokWave5Tools.resetPremiumEmojiStatus(context: ctx)
                                    MTMediaTokWave5Tools.showToast(context: ctx, text: "Эмодзи-статус профиля сброшен")
                                })
                            ]
                        )
                    }
                }
            }
        ))
        items.append(MTSpotlightCommandItem(
            symbol: "cube.transparent.fill",
            tint: UIColor(red: 0.42, green: 0.86, blue: 0.98, alpha: 1.0),
            title: "Liquid Glass / Zero-Bloat / 4K 60fps",
            subtitle: "Стекло iOS 27, компактный чат, стиль галочек, видео 4K",
            keywords: "liquid glass стекло 4k 60fps bloat галочки",
            action: {
                runAfterDismiss {
                    if let mCtx {
                        MTMediaTokLiquidUI.presentStudio(context: mCtx)
                    } else if let nav = ctx.sharedContext.mainWindow?.viewController as? NavigationController {
                        nav.pushViewController(mtMakeSettingsController(context: ctx))
                        MTMediaTokWave5Tools.showToast(context: ctx, text: "Открой Оформление › Интерфейс и Видео 4K")
                    }
                }
            }
        ))
        items.append(MTSpotlightCommandItem(
            symbol: "globe",
            tint: UIColor(red: 0.34, green: 0.76, blue: 0.98, alpha: 1.0),
            title: "Студия языков (66+ пакетов)",
            subtitle: "Языковые пакеты и живой редактор всех строк",
            keywords: "lang языки перевод строки редактор",
            action: {
                runAfterDismiss {
                    if let mCtx {
                        MTMediaTokLangs.presentStudio(context: mCtx)
                    } else if let nav = ctx.sharedContext.mainWindow?.viewController as? NavigationController {
                        nav.pushViewController(mtMakeSettingsController(context: ctx))
                        MTMediaTokWave5Tools.showToast(context: ctx, text: "Открой Оформление › Студия языков")
                    }
                }
            }
        ))
        items.append(MTSpotlightCommandItem(
            symbol: "speaker.slash.fill",
            tint: UIColor(red: 0.98, green: 0.46, blue: 0.42, alpha: 1.0),
            title: "Anti-Screamer / Фильтр громких звуков",
            subtitle: "Защита от скримеров и резких звуков",
            keywords: "screamer аудио звук защита фильтр",
            action: {
                runAfterDismiss {
                    if let mCtx {
                        MTMediaTokAudioGuard.presentSettings(context: mCtx)
                    } else {
                        let cur = MTMediaTokAudioGuard.mode
                        let options: [(Int, String)] = [
                            (1, "Авто-фильтр скримеров и стонов (Рекомендуется)" + (cur == 1 ? " ✓" : "")),
                            (2, "Строгий: всегда глушить резкие частоты без наушников" + (cur == 2 ? " ✓" : "")),
                            (0, "Выключено" + (cur == 0 ? " ✓" : ""))
                        ]
                        let buttons = options.map { val, title in
                            (title: title, isDestructive: false, action: {
                                MTMediaTokAudioGuard.mode = val
                                MTMediaTokWave5Tools.showToast(context: ctx, text: "Фильтр звука: \(MTMediaTokAudioGuard.modeLabel)")
                            })
                        }
                        mtPresentNativeActionSheet(
                            context: ctx,
                            title: "🛡 Фильтр громких звуков, скримеров и стонов",
                            buttons: buttons
                        )
                    }
                }
            }
        ))
        items.append(MTSpotlightCommandItem(
            symbol: "textformat",
            tint: UIColor(red: 0.84, green: 0.56, blue: 1.0, alpha: 1.0),
            title: "Шрифты приложения и чата",
            subtitle: "Кастомные TTF/OTF шрифты и 32 стиля текста",
            keywords: "font шрифт ttf otf стиль текст",
            action: {
                runAfterDismiss {
                    if let mCtx {
                        mCtx.open(tab: MTAppearanceMenu.fontTab)
                    } else if let nav = ctx.sharedContext.mainWindow?.viewController as? NavigationController {
                        nav.pushViewController(mtMakeSettingsController(context: ctx))
                        MTMediaTokWave5Tools.showToast(context: ctx, text: "Открой Оформление › Шрифт приложения и чата")
                    }
                }
            }
        ))
        items.append(MTSpotlightCommandItem(
            symbol: "waveform.path.ecg.rectangle.fill",
            tint: UIColor(red: 0.36, green: 0.86, blue: 0.76, alpha: 1.0),
            title: "MediaTok Wrapped и Диагностика",
            subtitle: "Итоги статистики, статус модулей и защита от плеча",
            keywords: "wrapped итоги диагностика privacy статистика",
            action: {
                runAfterDismiss {
                    if let mCtx {
                        MTMediaTokWave6Tools.presentWrappedAndDiagnostics(context: mCtx)
                    } else {
                        let diag = MTMediaTokWave7Tools.buildDiagnosticsSummary()
                        mtPresentNativeActionSheet(
                            context: ctx,
                            title: "🩺 Wrapped & Диагностика MediaTok\n\(diag)",
                            buttons: [
                                (title: "☁️ Бэкап MediaTok в Избранное (ТГ)", isDestructive: false, action: {
                                    MTMediaTokWave6Tools.backupMediaTokToSavedMessages(context: ctx)
                                }),
                                (title: "🕶️ Защита от плеча", isDestructive: false, action: {
                                    MTMediaTokWave6Tools.togglePrivacyScreen()
                                })
                            ]
                        )
                    }
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "phone.down.waves.left.and.right",
            tint: UIColor(red: 0.34, green: 0.82, blue: 0.54, alpha: 1.0),
            title: "Защита от случайных звонков (Call Guard)",
            subtitle: MTMediaTokWave6Tools.isCallConfirmEnabled ? "Сейчас: ВКЛ — нажми чтобы переключить" : "Сейчас: ВЫКЛ — нажми чтобы переключить",
            keywords: "call guard звонки подтверждение защита",
            action: {
                runAfterDismiss {
                    MTMediaTokWave6Tools.isCallConfirmEnabled.toggle()
                    let st = MTMediaTokWave6Tools.isCallConfirmEnabled ? "ВКЛ" : "ВЫКЛ"
                    MTMediaTokWave5Tools.showToast(context: ctx, text: "Защита звонков: \(st)")
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "nosign",
            tint: UIColor(red: 0.98, green: 0.38, blue: 0.38, alpha: 1.0),
            title: "Анти-реклама каналов (#188)",
            subtitle: MTMediaTokWave6Tools.isAdBlockEnabled ? "Сейчас: ВКЛ — нажми чтобы переключить" : "Сейчас: ВЫКЛ — нажми чтобы переключить",
            keywords: "adblock реклама erid каналы блок",
            action: {
                runAfterDismiss {
                    MTMediaTokWave6Tools.isAdBlockEnabled.toggle()
                    let st = MTMediaTokWave6Tools.isAdBlockEnabled ? "ВКЛ" : "ВЫКЛ"
                    MTMediaTokWave5Tools.showToast(context: ctx, text: "Анти-реклама каналов: \(st)")
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "sparkles",
            tint: UIColor(red: 0.98, green: 0.78, blue: 0.30, alpha: 1.0),
            title: "Что нового в MediaTok b\(MTMediaTokWave7Tools.currentBuildNumber)",
            subtitle: "Список изменений текущей сборки",
            keywords: "whatsnew changelog нового обновление билд 491",
            action: {
                runAfterDismiss {
                    MTMediaTokWave7Tools.presentWhatsNew(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "ladybug.fill",
            tint: UIColor(red: 0.96, green: 0.50, blue: 0.34, alpha: 1.0),
            title: "Сообщить о баге / идее",
            subtitle: "Копирует диагностику устройства и сборки",
            keywords: "bug feedback баг идея диагностика репорт 492",
            action: {
                runAfterDismiss {
                    MTMediaTokWave7Tools.presentFeedbackSheet(context: ctx)
                }
            }
        ))

        items.append(MTSpotlightCommandItem(
            symbol: "checkmark.shield.fill",
            tint: UIColor(red: 0.38, green: 0.78, blue: 1.0, alpha: 1.0),
            title: "Безопасный режим (Safe Mode)",
            subtitle: "Сброс шрифта и видео-обоев без потери данных",
            keywords: "safe mode безопасный режим краш сброс 493",
            action: {
                runAfterDismiss {
                    MTMediaTokWave7Tools.presentSafeModeConfirmation(context: ctx)
                }
            }
        ))

        // Filter out dead/disabled placebo items (E2E, offline Waifu2x, fake VPN/DoH/Watch/Call IP)
        return items.filter { item in
            let low = (item.title + " " + item.keywords).lowercased()
            if low.contains("e2e") || low.contains("vpn-слот") || low.contains("split tunneling") || low.contains("dns-over-https") || low.contains("doh") || low.contains("watch") || low.contains("ip-гео") {
                return false
            }
            return true
        }
    }()

    let model = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let rawQuery = queryAtomic.with { $0 }
        let q = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matched = q.isEmpty
            ? allItems
            : allItems.filter {
                $0.title.lowercased().contains(q)
                    || $0.subtitle.lowercased().contains(q)
                    || $0.keywords.lowercased().contains(q)
            }

        var buckets: [MTSpotlightCategory: [MTSpotlightCommandItem]] = [:]
        for item in matched {
            buckets[MTSpotlightCategory.classify(item), default: []].append(item)
        }

        var screen = MTNativeScreenModel(title: "Команды MediaTok")
        screen.sections.append([
            MTNativeRow(id: "search", kind: .input(text: rawQuery, placeholder: "Поиск команд и функций..."))
        ])
        screen.text["search"] = { val in
            let _ = queryAtomic.swap(val)
            revision.set(Int.random(in: 1 ... Int.max))
        }

        if matched.isEmpty {
            screen.sections.append([
                MTNativeRow(id: "empty", kind: .info("Ничего не найдено по запросу «\(rawQuery)»"))
            ])
        } else {
            var globalIdx = 0
            for cat in MTSpotlightCategory.allCases {
                guard let list = buckets[cat], !list.isEmpty else { continue }
                var rows: [MTNativeRow] = [
                    MTNativeRow(id: "cat_\(cat.rawValue)", kind: .header("\(cat.title) (\(list.count))"))
                ]
                for item in list {
                    let rowId = "cmd_\(globalIdx)"
                    globalIdx += 1
                    rows.append(MTNativeRow(
                        id: rowId,
                        kind: .disclosure(title: item.title, label: "", icon: nil, enabled: true)
                    ))
                    screen.tap[rowId] = item.action
                }
                screen.sections.append(rows)
            }
        }
        return screen
    }

    let controller = mtMakeNativeListController(context: accountContext, model: model)
    controllerRef = controller
    return controller
}

private func mtPresentRecentChatPicker(context: AccountContext, title: String, onSelect: @escaping (PeerId, String) -> Void) {
    let _ = (context.account.postbox.transaction { transaction -> [(PeerId, String)] in
        var result: [(PeerId, String)] = []
        for entry in transaction.getTopChatListEntries(groupId: .root, count: 10) {
            let name = entry.peer?.debugDisplayTitle ?? "Чат \(entry.peerId.id._internalGetInt64Value())"
            result.append((entry.peerId, name))
        }
        return result
    } |> deliverOnMainQueue).startStandalone(next: { chats in
        guard !chats.isEmpty else {
            mtPresentNativeToast(context: context, text: "Список чатов пуст")
            return
        }
        let buttons = chats.map { (pid, name) in
            (title: name, isDestructive: false, action: { onSelect(pid, name) })
        }
        mtPresentNativeActionSheet(context: context, title: title, buttons: buttons)
    })
}

// MARK: - #371 Synced LRC Lyrics (`lrclib.net`)

private struct MTSyncedLrcLine {
    let time: Double
    let text: String
}

private enum MTLrcParser {
    static func parse(_ raw: String) -> [MTSyncedLrcLine] {
        var result: [MTSyncedLrcLine] = []
        let lines = raw.components(separatedBy: .newlines)
        guard let regex = try? NSRegularExpression(pattern: "\\[(\\d{1,2}):(\\d{2})(?:\\.(\\d{1,3}))?\\]", options: []) else {
            return []
        }
        for line in lines {
            let nsLine = line as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)
            let matches = regex.matches(in: line, options: [], range: fullRange)
            guard !matches.isEmpty else { continue }

            let lastEnd = matches.last.map { $0.range.location + $0.range.length } ?? 0
            let lyricText = nsLine.substring(from: lastEnd).trimmingCharacters(in: .whitespaces)
            let display = lyricText.isEmpty ? "♪" : lyricText

            for m in matches {
                let minStr = nsLine.substring(with: m.range(at: 1))
                let secStr = nsLine.substring(with: m.range(at: 2))
                let fracRange = m.range(at: 3)
                var frac: Double = 0.0
                if fracRange.location != NSNotFound {
                    let fStr = nsLine.substring(with: fracRange)
                    let fVal = Double(fStr) ?? 0.0
                    if fStr.count == 1 {
                        frac = fVal / 10.0
                    } else if fStr.count == 2 {
                        frac = fVal / 100.0
                    } else {
                        frac = fVal / 1000.0
                    }
                }
                let time = (Double(minStr) ?? 0.0) * 60.0 + (Double(secStr) ?? 0.0) + frac
                result.append(MTSyncedLrcLine(time: time, text: display))
            }
        }
        result.sort { $0.time < $1.time }
        return result
    }
}

public final class MTLyricsViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate {
    private let context: AccountContext
    private let initialQuery: String?

    private let headerLabel = UILabel()
    private let statusLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let searchField = UITextField()

    private var playerDisposable: Disposable?
    private var syncTimer: Foundation.Timer?
    private var currentLyricsTask: URLSessionDataTask?
    private var latestStatus: MediaPlayerStatus?
    private var currentTrackKey: String = ""
    private var syncedLines: [MTSyncedLrcLine] = []
    private var plainLines: [String] = []
    private var activeIndex: Int = -1
    private var rawLyricsText: String = ""

    public init(context: AccountContext, initialQuery: String? = nil) {
        self.context = context
        self.initialQuery = initialQuery
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.playerDisposable?.dispose()
        self.syncTimer?.invalidate()
        self.currentLyricsTask?.cancel()
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Текст песни (LRC)"
        self.view.backgroundColor = UIColor(red: 0.06, green: 0.06, blue: 0.09, alpha: 1.0)

        let searchBtn = UIBarButtonItem(barButtonSystemItem: .search, target: self, action: #selector(self.searchTapped))
        let copyBtn = UIBarButtonItem(image: UIImage(systemName: "doc.on.doc"), style: .plain, target: self, action: #selector(self.copyTapped))
        self.navigationItem.leftBarButtonItems = [searchBtn, copyBtn]
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Готово", style: .done, target: self, action: #selector(self.closeTapped))

        self.headerLabel.font = .systemFont(ofSize: 18, weight: .bold)
        self.headerLabel.textColor = .white
        self.headerLabel.numberOfLines = 2
        self.headerLabel.textAlignment = .center
        self.headerLabel.translatesAutoresizingMaskIntoConstraints = false

        self.statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        self.statusLabel.textColor = UIColor(white: 0.65, alpha: 1.0)
        self.statusLabel.textAlignment = .center
        self.statusLabel.numberOfLines = 2
        self.statusLabel.translatesAutoresizingMaskIntoConstraints = false

        self.spinner.color = .white
        self.spinner.hidesWhenStopped = true
        self.spinner.translatesAutoresizingMaskIntoConstraints = false

        self.tableView.backgroundColor = .clear
        self.tableView.separatorStyle = .none
        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.tableView.contentInset = UIEdgeInsets(top: 16, left: 0, bottom: 48, right: 0)
        self.tableView.translatesAutoresizingMaskIntoConstraints = false

        self.view.addSubview(self.headerLabel)
        self.view.addSubview(self.statusLabel)
        self.view.addSubview(self.spinner)
        self.view.addSubview(self.tableView)

        NSLayoutConstraint.activate([
            self.headerLabel.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor, constant: 12),
            self.headerLabel.leadingAnchor.constraint(equalTo: self.view.leadingAnchor, constant: 20),
            self.headerLabel.trailingAnchor.constraint(equalTo: self.view.trailingAnchor, constant: -20),
            self.statusLabel.topAnchor.constraint(equalTo: self.headerLabel.bottomAnchor, constant: 4),
            self.statusLabel.leadingAnchor.constraint(equalTo: self.view.leadingAnchor, constant: 20),
            self.statusLabel.trailingAnchor.constraint(equalTo: self.view.trailingAnchor, constant: -20),
            self.spinner.centerXAnchor.constraint(equalTo: self.view.centerXAnchor),
            self.spinner.topAnchor.constraint(equalTo: self.statusLabel.bottomAnchor, constant: 8),
            self.tableView.topAnchor.constraint(equalTo: self.statusLabel.bottomAnchor, constant: 12),
            self.tableView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.tableView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.tableView.bottomAnchor.constraint(equalTo: self.view.bottomAnchor)
        ])

        if let q = self.initialQuery, !q.isEmpty {
            self.headerLabel.text = q
            self.statusLabel.text = "Поиск текста на lrclib.net..."
            self.fetchLyrics(track: nil, artist: nil, query: q)
        } else {
            self.headerLabel.text = "Ожидание трека..."
            self.statusLabel.text = "Включи музыку в Telegram или нажми поиск"
        }

        self.subscribeToMusicPlayer()
        self.syncTimer = Foundation.Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            self.tickPlaybackHighlight()
        }
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if self.isBeingDismissed {
            self.syncTimer?.invalidate()
            self.syncTimer = nil
            self.currentLyricsTask?.cancel()
            self.currentLyricsTask = nil
        }
    }

    @objc private func closeTapped() {
        self.dismiss(animated: true)
    }

    @objc private func copyTapped() {
        guard !self.rawLyricsText.isEmpty else {
            MTMediaTokWave5Tools.showToast(context: self.context, text: "Текст ещё не загружен")
            return
        }
        UIPasteboard.general.string = self.rawLyricsText
        MTMediaTokWave5Tools.showToast(context: self.context, text: "Текст песни скопирован")
    }

    @objc private func searchTapped() {
        if self.navigationItem.titleView === self.searchField {
            self.searchField.resignFirstResponder()
            self.navigationItem.titleView = nil
            return
        }
        self.searchField.frame = CGRect(x: 0, y: 0, width: 240, height: 32)
        self.searchField.borderStyle = .roundedRect
        self.searchField.backgroundColor = UIColor(white: 0.16, alpha: 1.0)
        self.searchField.textColor = .white
        self.searchField.returnKeyType = .search
        self.searchField.clearButtonMode = .whileEditing
        self.searchField.attributedPlaceholder = NSAttributedString(
            string: "Исполнитель - Трек",
            attributes: [.foregroundColor: UIColor(white: 0.55, alpha: 1.0)]
        )
        self.searchField.delegate = self
        self.navigationItem.titleView = self.searchField
        self.searchField.becomeFirstResponder()
    }

    public func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        self.navigationItem.titleView = nil
        let q = (textField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return true }
        self.currentTrackKey = "manual:\(q)"
        self.headerLabel.text = q
        self.statusLabel.text = "Поиск на lrclib.net..."
        self.fetchLyrics(track: nil, artist: nil, query: q)
        return true
    }

    private func subscribeToMusicPlayer() {
        let signal = self.context.sharedContext.mediaManager.musicMediaPlayerState
            |> deliverOnMainQueue
        self.playerDisposable = signal.startStrict(next: { [weak self] state in
            guard let self else { return }
            guard let (_, playbackStateOrLoading, _) = state,
                  case let .state(playbackState) = playbackStateOrLoading else {
                return
            }
            self.latestStatus = playbackState.status

            if case let .music(title, performer, _, _, _) = playbackState.item.displayData {
                let cleanTitle = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanArtist = (performer ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let trackKey = "\(cleanArtist)|\(cleanTitle)"
                if !cleanTitle.isEmpty && trackKey != self.currentTrackKey && self.initialQuery == nil {
                    self.currentTrackKey = trackKey
                    self.headerLabel.text = cleanArtist.isEmpty ? cleanTitle : "\(cleanArtist) — \(cleanTitle)"
                    self.statusLabel.text = "Загрузка LRC с lrclib.net..."
                    self.fetchLyrics(track: cleanTitle, artist: cleanArtist.isEmpty ? nil : cleanArtist, query: nil)
                }
            }
        })
    }

    private func fetchLyrics(track: String?, artist: String?, query: String?) {
        self.currentLyricsTask?.cancel()
        self.currentLyricsTask = nil

        self.spinner.startAnimating()
        self.syncedLines = []
        self.plainLines = []
        self.activeIndex = -1
        self.tableView.reloadData()

        var components = URLComponents()
        components.scheme = "https"
        components.host = "lrclib.net"

        if let track, !track.isEmpty {
            components.path = "/api/get"
            var items = [URLQueryItem(name: "track_name", value: track)]
            if let artist, !artist.isEmpty {
                items.append(URLQueryItem(name: "artist_name", value: artist))
            }
            components.queryItems = items
        } else if let query, !query.isEmpty {
            components.path = "/api/search"
            components.queryItems = [URLQueryItem(name: "q", value: query)]
        } else {
            self.spinner.stopAnimating()
            return
        }

        guard let url = components.url else {
            self.spinner.stopAnimating()
            return
        }

        var req = URLRequest(url: url, timeoutInterval: 10.0)
        req.setValue("MediaTok-iOS/\(MTMediaTokWave7Tools.currentBuildNumber) (https://github.com/existentialconflicts)", forHTTPHeaderField: "User-Agent")

        let task = URLSession.shared.dataTask(with: req) { [weak self] data, _, error in
            if let nsErr = error as NSError?, nsErr.domain == NSURLErrorDomain, nsErr.code == NSURLErrorCancelled {
                return
            }
            DispatchQueue.main.async {
                guard let self else { return }
                if let data, error == nil {
                    if let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                       self.applyLrclibEntry(dict) {
                        self.spinner.stopAnimating()
                        return
                    }
                    if let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
                        let best = arr.first(where: { ($0["syncedLyrics"] as? String)?.isEmpty == false })
                            ?? arr.first(where: { ($0["plainLyrics"] as? String)?.isEmpty == false })
                        if let best, self.applyLrclibEntry(best) {
                            self.spinner.stopAnimating()
                            return
                        }
                    }
                }
                // If exact /api/get missed, automatically fall back to fuzzy /api/search once.
                if let track, !track.isEmpty {
                    let fallbackQuery = [artist, track].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
                    self.fetchLyrics(track: nil, artist: nil, query: fallbackQuery)
                } else {
                    self.spinner.stopAnimating()
                    self.statusLabel.text = "Текст не найден на lrclib.net — попробуй поиск"
                }
            }
        }
        self.currentLyricsTask = task
        task.resume()
    }

    private func applyLrclibEntry(_ dict: [String: Any]) -> Bool {
        let trackName = dict["trackName"] as? String ?? ""
        let artistName = dict["artistName"] as? String ?? ""
        if !trackName.isEmpty {
            self.headerLabel.text = artistName.isEmpty ? trackName : "\(artistName) — \(trackName)"
        }

        if let synced = dict["syncedLyrics"] as? String, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let parsed = MTLrcParser.parse(synced)
            if !parsed.isEmpty {
                self.syncedLines = parsed
                self.plainLines = []
                self.rawLyricsText = parsed.map { $0.text }.joined(separator: "\n")
                self.statusLabel.text = "Синхронизированный LRC (\(parsed.count) строк) • lrclib.net"
                self.tableView.reloadData()
                self.tickPlaybackHighlight()
                return true
            }
        }

        if let plain = dict["plainLyrics"] as? String, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lines = plain.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if !lines.isEmpty {
                self.syncedLines = []
                self.plainLines = lines
                self.rawLyricsText = plain
                self.statusLabel.text = "Текст песни (без таймкодов) • lrclib.net"
                self.tableView.reloadData()
                return true
            }
        }
        return false
    }

    private func tickPlaybackHighlight() {
        guard !self.syncedLines.isEmpty, let status = self.latestStatus else { return }
        var currentTime = status.timestamp
        if case .playing = status.status {
            let elapsed = max(0.0, CACurrentMediaTime() - status.generationTimestamp)
            currentTime += elapsed * status.baseRate
        }
        var idx = -1
        for (i, line) in self.syncedLines.enumerated() {
            if line.time <= currentTime + 0.15 {
                idx = i
            } else {
                break
            }
        }
        if idx != self.activeIndex && idx >= 0 && idx < self.syncedLines.count {
            let oldIdx = self.activeIndex
            self.activeIndex = idx
            var reload: [IndexPath] = [IndexPath(row: idx, section: 0)]
            if oldIdx >= 0 && oldIdx < self.syncedLines.count {
                reload.append(IndexPath(row: oldIdx, section: 0))
            }
            self.tableView.reloadRows(at: reload, with: .none)
            self.tableView.scrollToRow(at: IndexPath(row: idx, section: 0), at: .middle, animated: true)
        }
    }

    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return !self.syncedLines.isEmpty ? self.syncedLines.count : self.plainLines.count
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let reuseId = "MTLyricsLineCell"
        let cell = tableView.dequeueReusableCell(withIdentifier: reuseId)
            ?? UITableViewCell(style: .default, reuseIdentifier: reuseId)
        cell.backgroundColor = .clear
        cell.selectionStyle = .none
        cell.textLabel?.numberOfLines = 0
        cell.textLabel?.textAlignment = .center

        if !self.syncedLines.isEmpty {
            guard self.syncedLines.indices.contains(indexPath.row) else {
                cell.textLabel?.text = ""
                return cell
            }
            let line = self.syncedLines[indexPath.row]
            let isActive = indexPath.row == self.activeIndex
            cell.textLabel?.text = line.text
            cell.textLabel?.font = .systemFont(ofSize: isActive ? 22 : 17, weight: isActive ? .bold : .medium)
            cell.textLabel?.textColor = isActive ? .white : UIColor(white: 1.0, alpha: 0.42)
        } else {
            guard self.plainLines.indices.contains(indexPath.row) else {
                cell.textLabel?.text = ""
                return cell
            }
            cell.textLabel?.text = self.plainLines[indexPath.row]
            cell.textLabel?.font = .systemFont(ofSize: 18, weight: .medium)
            cell.textLabel?.textColor = UIColor(white: 1.0, alpha: 0.88)
        }
        return cell
    }
}
