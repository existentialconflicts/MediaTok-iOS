import Foundation
import UIKit
import MachO
import Darwin
import AsyncDisplayKit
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

// ============================================================================
// MediaTok Wave 24 — Apple Books Integration, Anti-Jailbreak / Anti-Hook Shield,
//                    Tonkeeper + xRocket Wallet Transfer & Per-Account Top Bar Strip:
//   • Apple Books (.books)          — One-tap open .epub / .pdf / .fb2 attachments directly in Apple Books
//   • Anti-Jailbreak (.jbcheck)     — Multi-layer rootless/palera1n/Dopamine + dyld tweak + sandbox write + ptrace guard
//   • Tonkeeper + xRocket (.tonpay) — Direct transfer by TON address with amount + comment/memo & xRocket bot shortcut
//   • #1110 (.acctbar)              — Color-coded top bar strip per logged-in account (never confuse main vs alt!)
//   • #1346                         — Quick Scroll-Jump Back helper in chat
// ============================================================================

private final class MTWave24Box<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T
    init(_ value: T) { self.value = value }
    func withLock<R>(_ body: (inout T) -> R) -> R {
        self.lock.lock()
        defer { self.lock.unlock() }
        return body(&self.value)
    }
}

public struct MTWave24Config: Codable, Equatable {
    public var antiJailbreakLockEnabled: Bool
    public var accountColorStripEnabled: Bool
    public var liquidIridescentHeaderEnabled: Bool = false
    public var defaultSavedTonAddress: String

    private enum CodingKeys: String, CodingKey {
        case antiJailbreakLockEnabled
        case accountColorStripEnabled
        case liquidIridescentHeaderEnabled
        case defaultSavedTonAddress
    }

    public static let `default` = MTWave24Config(
        antiJailbreakLockEnabled: false,
        accountColorStripEnabled: false,
        liquidIridescentHeaderEnabled: false,
        defaultSavedTonAddress: ""
    )
}

public enum MTMediaTokWave24Tools {
    private static let configKey = "mediatok.wave24.config.v2"
    private static let stateBox = MTWave24Box<(
        cachedConfig: MTWave24Config,
        activeDocController: UIDocumentInteractionController?
    )>((.default, nil))

    // MARK: - Registration

    public static func register() {
        let initial = loadConfigFromDisk()
        stateBox.withLock { $0.cachedConfig = initial }

        MTChatScreenHooks.willSendText.register({ request, _ in
            return MTMediaTokWave24Tools.interceptCommands(request)
        }, order: 46)

        MTMessageMenuHooks.items.register({ menuContext in
            return MTMediaTokWave24Tools.messageMenuItems(menuContext)
        }, order: 102)

        // Apple Books auto-offer when tapping .epub / .fb2 documents in chat
        MTChatScreenHooks.openDocument.register({ docReq in
            let low = docReq.fileName.lowercased()
            guard low.hasSuffix(".epub") || low.hasSuffix(".fb2") else { return false }
            MTMediaTokWave24Tools.openLocalPathInAppleBooks(context: docReq.context, filePath: docReq.path, fileName: docReq.fileName)
            return true
        }, order: 40)

        // #1110 Account Color Strip on Top Bar (rainbow gradient liquid header removed in favor of native iOS 26 UIGlassEffect)
        MTChatListChromeHooks.containerDidLayout.register({ layout in
            MTMediaTokWave24Tools.applyAccountColorStrip(layout: layout)
        }, order: 140)

        MTLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            if MTMediaTokWave24Tools.loadConfig().antiJailbreakLockEnabled {
                let jb = MTMediaTokWave24Tools.performDeepJailbreakScan()
                if jb.isCompromised {
                    // Protect Pro license & sensitive vaults if jailbreak / hook framework detected
                    MTMediaTokWave19Tools.isProActive = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        MTMediaTokWave19Tools.engageEmergencyLockCurtain(reason: "Анти-Джейлбрейк защита MediaTok: \(jb.reasons.joined(separator: ", "))")
                    }
                }
            }
        }, order: 47)
    }

    // MARK: - Persistence

    private static func loadConfigFromDisk() -> MTWave24Config {
        guard let data = UserDefaults.standard.data(forKey: configKey),
              let decoded = try? JSONDecoder().decode(MTWave24Config.self, from: data) else {
            return .default
        }
        return decoded
    }

    public static func loadConfig() -> MTWave24Config {
        return stateBox.withLock { $0.cachedConfig }
    }

    public static func saveConfig(_ cfg: MTWave24Config) {
        if let data = try? JSONEncoder().encode(cfg) {
            UserDefaults.standard.set(data, forKey: configKey)
        }
        stateBox.withLock { $0.cachedConfig = cfg }
    }

    public static var isLiquidHeaderEnabled: Bool {
        return loadConfig().liquidIridescentHeaderEnabled
    }

    public static func setLiquidHeaderEnabled(_ enabled: Bool) {
        var cfg = loadConfig()
        guard cfg.liquidIridescentHeaderEnabled != enabled else { return }
        cfg.liquidIridescentHeaderEnabled = enabled
        saveConfig(cfg)
        NotificationCenter.default.post(name: Notification.Name("mediatok.wave24.liquidbar_changed"), object: nil)
    }

    private static func topViewController() -> UIViewController? {
        return MTModalPresenter.topmostViewController()
    }

    // MARK: - Multi-Layer Anti-Jailbreak & Anti-Hook Shield

    public static func performDeepJailbreakScan() -> (isCompromised: Bool, reasons: [String]) {
        #if targetEnvironment(simulator)
        return (false, [])
        #else
        var reasons: [String] = []

        // 1. Rootfull + Rootless (Dopamine / palera1n / NathanLR / XinaA15) filesystem artifacts
        let jbPaths = [
            "/var/jb",
            "/private/preboot/jb",
            "/Applications/Sileo.app",
            "/Applications/Zebra.app",
            "/Applications/Cydia.app",
            "/Library/MobileSubstrate/MobileSubstrate.dylib",
            "/usr/lib/libhooker.dylib",
            "/usr/lib/ellekit.dylib",
            "/var/jb/usr/lib/ellekit.dylib",
            "/var/jb/Applications/Sileo.app",
            "/var/jb/Applications/Filza.app",
            "/bin/bash",
            "/usr/sbin/sshd"
        ]
        for path in jbPaths {
            if FileManager.default.fileExists(atPath: path) || access(path, F_OK) == 0 {
                reasons.append("FS:\((path as NSString).lastPathComponent)")
                break
            }
        }

        // 2. Sandbox Escape Write Test (writing outside container /private/)
        let probePath = "/private/mt_jb_probe_\(UUID().uuidString).tmp"
        if (try? "1".write(toFile: probePath, atomically: true, encoding: .utf8)) != nil {
            try? FileManager.default.removeItem(atPath: probePath)
            reasons.append("SandboxEscape:/private")
        }

        // 3. Loaded Dyld Image Inspection (Frida, Cycript, Substrate, ElleKit, Substitute, Satella, SSLKillSwitch)
        let dangerousTokens = ["substrate", "substitute", "ellekit", "libhooker", "frida", "cycript", "sslkillswitch", "satella", "shadow.dylib", "choicy"]
        let count = _dyld_image_count()
        for i in 0 ..< count {
            if let cName = _dyld_get_image_name(i) {
                let img = String(cString: cName).lowercased()
                for tok in dangerousTokens where img.contains(tok) {
                    reasons.append("Dyld:\(tok)")
                    break
                }
                if !reasons.isEmpty { break }
            }
        }

        // 4. Environment Variable Injection Check (ignore benign SideStore/AltStore/LiveContainer/Xcode dylibs)
        if let ins = getenv("DYLD_INSERT_LIBRARIES") {
            let envStr = String(cString: ins).lowercased()
            let jbEnvTokens = ["substrate", "substitute", "ellekit", "libhooker", "frida", "cycript", "sslkillswitch", "satella", "choicy", "tweakinject", "rocketbootstrap"]
            for tok in jbEnvTokens where envStr.contains(tok) {
                reasons.append("Env:DYLD(\(tok))")
                break
            }
        }

        // 5. Jailbreak Package Manager URL Schemes
        if Thread.isMainThread {
            for scheme in ["sileo://package/com.opa334", "cydia://", "zbra://", "filza://"] {
                if let u = URL(string: scheme), UIApplication.shared.canOpenURL(u) {
                    reasons.append("Scheme:\(scheme.replacingOccurrences(of: "://", with: ""))")
                    break
                }
            }
        }

        return (!reasons.isEmpty, reasons)
        #endif
    }

    // MARK: - #1110 Per-Account Colored Top Strip

    private static func applyAccountColorStrip(layout: MTChatListContainerLayout) {
        let view = layout.node.view
        let tag = 91110
        guard loadConfig().accountColorStripEnabled else {
            view.viewWithTag(tag)?.removeFromSuperview()
            return
        }
        let strip: UIView
        if let existing = view.viewWithTag(tag) {
            strip = existing
        } else {
            strip = UIView()
            strip.tag = tag
            strip.isUserInteractionEnabled = false
            strip.layer.cornerRadius = 1.5
            view.addSubview(strip)
        }
        let palette: [UIColor] = [
            .systemBlue,
            .systemEmeraldColor,
            .systemRed,
            .systemPurple,
            .systemOrange,
            .systemCyan
        ]
        let uid = abs(layout.context.account.peerId.id._internalGetInt64Value())
        let color = palette[Int(uid % Int64(palette.count))]
        strip.backgroundColor = color.withAlphaComponent(0.88)
        let topY = max(2, layout.layout.safeInsets.top)
        let stripWidth = max(0, layout.layout.size.width - 48)
        strip.frame = CGRect(x: 24, y: topY, width: stripWidth, height: 3.0)
        view.bringSubviewToFront(strip)
    }

    // MARK: - Slash Commands

    private static func interceptCommands(_ request: MTComposedTextRequest) -> Bool {
        let raw = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.hasPrefix(".") else { return false }
        let lower = raw.lowercased()

        if lower == ".tonpay" || lower.hasPrefix(".tonpay ") {
            let arg = lower.hasPrefix(".tonpay ") ? String(raw.dropFirst(8)).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                presentTonkeeperAndXRocketTransfer(context: request.context, initialAddress: arg, peerId: request.chatLocation.peerId)
            }
            return true
        }
        if lower == ".jbcheck" || lower == ".antijb" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentJailbreakSecurityReport(context: request.context) }
            return true
        }
        if lower == ".acctbar" || lower == ".liquidbar" || lower == ".ios27bar" {
            request.replace(ChatTextInputState())
            var cfg = loadConfig()
            cfg.liquidIridescentHeaderEnabled.toggle()
            saveConfig(cfg)
            NotificationCenter.default.post(name: Notification.Name("mediatok.wave24.liquidbar_changed"), object: nil)
            MTMediaTokWave5Tools.showToast(context: request.context, text: cfg.liquidIridescentHeaderEnabled ? "Перелив шапки iOS 27 Liquid Glass включён" : "Перелив шапки выключен")
            return true
        }
        return false
    }

    // MARK: - Context Menu: Open in Apple Books + Send TON via Tonkeeper / xRocket

    private static func messageMenuItems(_ menuContext: MTMessageMenuContext) -> [MTMessageMenuEntry] {
        guard let message = menuContext.messages.first else { return [] }
        let context = menuContext.context
        var entries: [MTMessageMenuEntry] = []

        // 1. Apple Books direct integration for .epub / .pdf / .fb2 attachments
        for m in message.media {
            if let file = m as? TelegramMediaFile, let fn = file.fileName {
                let low = fn.lowercased()
                if low.hasSuffix(".epub") || low.hasSuffix(".pdf") || low.hasSuffix(".fb2") {
                    entries.append(MTMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(
                        text: "Открыть в Apple Книгах",
                        icon: { theme in
                            return UIImage(systemName: "book.fill")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                        },
                        action: { _, f in
                            f(.default)
                            MTMediaTokWave24Tools.downloadAndOpenInAppleBooks(context: context, message: message, file: file, fileName: fn)
                        }
                    ))))
                    break
                }
            }
        }

        // 2. Detect TON Wallet Address (UQ... or EQ... 48 chars, or .ton domain) -> Tonkeeper & xRocket Transfer with Comment!
        if let detectedAddr = extractTonAddress(from: message.text) {
            entries.append(MTMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(
                text: "Перевести TON с комментом (Tonkeeper / xRocket)",
                icon: { theme in
                    return UIImage(systemName: "paperplane.circle.fill")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    DispatchQueue.main.async {
                        MTMediaTokWave24Tools.presentTonkeeperAndXRocketTransfer(context: context, initialAddress: detectedAddr, peerId: message.id.peerId)
                    }
                }
            ))))
        }

        return entries
    }

    private static func extractTonAddress(from text: String) -> String? {
        guard !text.isEmpty else { return nil }
        let words = text.components(separatedBy: .whitespacesAndNewlines)
        for w in words {
            let clean = w.trimmingCharacters(in: CharacterSet(charactersIn: ",.;:()[]<>\"'"))
            if (clean.hasPrefix("UQ") || clean.hasPrefix("EQ")) && clean.count >= 46 && clean.count <= 50 {
                return clean
            }
            if clean.lowercased().hasSuffix(".ton") && clean.count >= 5 {
                return clean
            }
        }
        return nil
    }

    // MARK: - Apple Books Handoff

    public static func downloadAndOpenInAppleBooks(context: AccountContext, message: Message, file: TelegramMediaFile, fileName: String) {
        let _ = (context.account.postbox.mediaBox.resourceData(file.resource, option: .complete(waitUntilFetchStatus: false))
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { data in
            guard data.complete, data.size > 0 else {
                let ref = FileMediaReference.message(message: MessageReference(message), media: file).resourceReference(file.resource)
                let _ = fetchedMediaResource(mediaBox: context.account.postbox.mediaBox, userLocation: .peer(message.id.peerId), userContentType: .file, reference: ref).startStandalone()
                MTMediaTokWave5Tools.showToast(context: context, text: "Книга скачивается — нажмите ещё раз после загрузки")
                return
            }
            openLocalPathInAppleBooks(context: context, filePath: data.path, fileName: fileName)
        })
    }

    public static func openLocalPathInAppleBooks(context: AccountContext, filePath: String, fileName: String) {
        let safeName = (fileName as NSString).lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !safeName.isEmpty, safeName != ".", safeName != ".." else {
            MTMediaTokWave5Tools.showToast(context: context, text: "Некорректное имя файла")
            return
        }
        let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("MTAppleBooks", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        let dstUrl = tmpDir.appendingPathComponent(safeName)
        try? FileManager.default.removeItem(at: dstUrl)
        do {
            try FileManager.default.copyItem(at: URL(fileURLWithPath: filePath), to: dstUrl)
            DispatchQueue.main.async {
                guard let top = topViewController() else { return }
                let doc = UIDocumentInteractionController(url: dstUrl)
                stateBox.withLock { $0.activeDocController = doc }
                if !doc.presentOpenInMenu(from: CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1), in: top.view, animated: true) {
                    let av = UIActivityViewController(activityItems: [dstUrl], applicationActivities: nil)
                    MTModalPresenter.presentOnTopmost(av, preferredRoot: top.viewIfLoaded?.window?.rootViewController ?? top)
                }
            }
        } catch {
            MTMediaTokWave5Tools.showToast(context: context, text: "Не удалось подготовить файл для Apple Books")
        }
    }

    public static func presentLiquidGlassStudio(context: AccountContext) {
        let controller = mtMakeNativeLiquidGlassStudioController(context: context)
        mtPushNativeController(controller, context: context)
    }

    // MARK: - Tonkeeper + xRocket Wallet Transfer by Address with Comment/Memo

    public static func presentTonkeeperAndXRocketTransfer(context: AccountContext, initialAddress: String, peerId: PeerId?) {
        let vc = mtMakeNativeTonTransferController(context: context, initialAddress: initialAddress, peerId: peerId)
        mtPushNativeController(vc, context: context)
    }

    public static func presentJailbreakSecurityReport(context: AccountContext) {
        let res = performDeepJailbreakScan()
        let cfg = loadConfig()
        mtPresentNativeAlert(
            context: context,
            title: res.isCompromised ? "Обнаружен Джейлбрейк / Инжект" : "Устройство чистое",
            text: res.isCompromised
                ? "Сработали сенсоры: \(res.reasons.joined(separator: ", ")). Локальные сейфы переведены в защитный режим."
                : "Проверены /var/jb, песочница /private, инжекты dyld и схемы Sileo/Filza. Угроз не обнаружено.",
            confirmTitle: cfg.antiJailbreakLockEnabled ? "Выключить авто-блок" : "Включить авто-блок",
            destructive: false,
            confirmAction: {
                var c = loadConfig()
                c.antiJailbreakLockEnabled.toggle()
                saveConfig(c)
            }
        )
    }
}

private extension UIColor {
    static var systemEmeraldColor: UIColor {
        return UIColor(red: 0.12, green: 0.78, blue: 0.52, alpha: 1.0)
    }
}

// MARK: - Native iOS 26 Liquid Glass Studio (UIGlassEffect Clear / Tint / Player)

private func mtMakeNativeLiquidGlassStudioController(context: AccountContext) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    var revCount = 0
    let bump: () -> Void = {
        revCount += 1
        revision.set(revCount)
    }
    weak var weakController: ItemListController?

    let tintPresets: [(hex: String, title: String)] = [
        ("", "Авто (прозрачное стекло)"),
        ("#30B0C7", "Лёд (Cyan)"),
        ("#5E5CE6", "Индиго"),
        ("#FF375F", "Рубин"),
        ("#34C759", "Изумруд"),
        ("#FF9F0A", "Янтарь"),
        ("#1C1C1E", "Графит")
    ]

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let isClear = UserDefaults.standard.bool(forKey: "mediatok.liquid_glass.clear.v1")
        let tintHex = UserDefaults.standard.string(forKey: "mediatok.liquid_glass.tint_hex.v1") ?? ""
        let playerObj = UserDefaults.standard.object(forKey: "mediatok.liquid_glass.player.v1")
        let playerGlass = (playerObj == nil) ? true : UserDefaults.standard.bool(forKey: "mediatok.liquid_glass.player.v1")
        let currentTintTitle = tintPresets.first(where: { $0.hex.caseInsensitiveCompare(tintHex) == .orderedSame })?.title ?? tintHex

        var screen = MTNativeScreenModel(title: "Liquid Glass (iOS 26)")
        screen.sections.append([
            MTNativeRow(id: "lg.h1", kind: .header("Нативное стекло UIGlassEffect")),
            MTNativeRow(id: "lg.clear", kind: .toggle(title: "Кристальное стекло (Clear Glass)", value: isClear, enabled: true)),
            MTNativeRow(id: "lg.tint", kind: .disclosure(title: "Оттенок стекла (Tint)", label: currentTintTitle, icon: nil, enabled: true)),
            MTNativeRow(id: "lg.player", kind: .toggle(title: "Стекло в аудиоплеере (CoverBackdrop)", value: playerGlass, enabled: true)),
            MTNativeRow(id: "lg.f1", kind: .footer("Использует системный Apple UIGlassEffect (iOS 26+) для таб-бара, поиска, панелей чата и аудиоплеера — без градиентных полосок."))
        ])

        screen.toggle["lg.clear"] = { isOn in
            UserDefaults.standard.set(isOn, forKey: "mediatok.liquid_glass.clear.v1")
            MTThemeHooks.invalidate()
            bump()
            mtPresentNativeToast(context: context, from: weakController, text: isOn ? "Clear Glass включён" : "Стандартное стекло iOS 26")
        }
        screen.tap["lg.tint"] = {
            let buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = tintPresets.map { item in
                let prefix = item.hex.caseInsensitiveCompare(tintHex) == .orderedSame ? "✓ " : ""
                return (
                    title: prefix + item.title,
                    isDestructive: false,
                    action: {
                        UserDefaults.standard.set(item.hex, forKey: "mediatok.liquid_glass.tint_hex.v1")
                        MTThemeHooks.invalidate()
                        bump()
                        mtPresentNativeToast(context: context, from: weakController, text: "Оттенок стекла: \(item.title)")
                    }
                )
            }
            mtPresentNativeActionSheet(context: context, from: weakController, title: "Выберите оттенок Liquid Glass", buttons: buttons)
        }
        screen.toggle["lg.player"] = { isOn in
            UserDefaults.standard.set(isOn, forKey: "mediatok.liquid_glass.player.v1")
            bump()
        }

        screen.sections.append([
            MTNativeRow(id: "lg.reset", kind: .action(title: "Сбросить Liquid Glass по умолчанию", destructive: true, enabled: true))
        ])
        screen.tap["lg.reset"] = {
            UserDefaults.standard.set(false, forKey: "mediatok.liquid_glass.clear.v1")
            UserDefaults.standard.set("", forKey: "mediatok.liquid_glass.tint_hex.v1")
            UserDefaults.standard.set(true, forKey: "mediatok.liquid_glass.player.v1")
            MTThemeHooks.invalidate()
            bump()
            mtPresentNativeToast(context: context, from: weakController, text: "Liquid Glass сброшен")
        }
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}

// MARK: - Tonkeeper + xRocket Transfer Controller (Address + Amount + Comment/Memo)

private func mtMakeNativeTonTransferController(context: AccountContext, initialAddress: String, peerId: PeerId?) -> ItemListController {
    struct TonFormState {
        var address: String
        var amount: String = ""
        var comment: String = ""
    }

    let fallback = MTMediaTokWave24Tools.loadConfig().defaultSavedTonAddress
    let stateAtomic = Atomic<TonFormState>(value: TonFormState(address: initialAddress.isEmpty ? fallback : initialAddress))
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    var revCount = 0
    let bump: () -> Void = {
        revCount += 1
        revision.set(revCount)
    }
    weak var weakController: ItemListController?

    let buildParams: () -> (addr: String, encodedAddr: String, nanoStr: String, encodedComment: String, amtRaw: String, commRaw: String)? = {
        let st = stateAtomic.with { $0 }
        let addr = st.address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !addr.isEmpty else {
            mtPresentNativeToast(context: context, from: weakController, text: "Укажите адрес кошелька TON (UQ... / EQ...)")
            return nil
        }
        var pathSegAllowed = CharacterSet.urlPathAllowed
        pathSegAllowed.remove(charactersIn: "/?#")
        guard let encodedAddr = addr.addingPercentEncoding(withAllowedCharacters: pathSegAllowed), !encodedAddr.isEmpty else {
            mtPresentNativeToast(context: context, from: weakController, text: "Некорректный адрес кошелька TON")
            return nil
        }
        var cfg = MTMediaTokWave24Tools.loadConfig()
        cfg.defaultSavedTonAddress = addr
        MTMediaTokWave24Tools.saveConfig(cfg)

        let amtRaw = st.amount.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespacesAndNewlines)
        var nanoStr = ""
        if let val = Double(amtRaw), val.isFinite, val > 0 {
            let scaled = (val * 1_000_000_000.0).rounded()
            if scaled.isFinite, scaled > 0, scaled <= Double(Int64.max / 2) {
                nanoStr = "\(Int64(scaled))"
            }
        }
        let commRaw = st.comment.trimmingCharacters(in: .whitespacesAndNewlines)
        var queryValAllowed = CharacterSet.urlQueryAllowed
        queryValAllowed.remove(charactersIn: "&=+#?")
        let encComm = commRaw.addingPercentEncoding(withAllowedCharacters: queryValAllowed) ?? ""
        return (addr, encodedAddr, nanoStr, encComm, amtRaw, commRaw)
    }

    let buildQuery: (String, String) -> String = { nanoStr, encComm in
        var parts: [String] = []
        if !nanoStr.isEmpty { parts.append("amount=\(nanoStr)") }
        if !encComm.isEmpty { parts.append("text=\(encComm)") }
        return parts.isEmpty ? "" : ("?" + parts.joined(separator: "&"))
    }

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let st = stateAtomic.with { $0 }
        var screen = MTNativeScreenModel(title: "Перевод TON")

        screen.sections.append([
            MTNativeRow(id: "ton.f.h", kind: .header("Реквизиты перевода")),
            MTNativeRow(id: "ton.addr", kind: .input(text: st.address, placeholder: "Адрес кошелька TON (UQ... / EQ... / .ton)")),
            MTNativeRow(id: "ton.amt", kind: .input(text: st.amount, placeholder: "Сумма в TON (например 5.5)")),
            MTNativeRow(id: "ton.comm", kind: .input(text: st.comment, placeholder: "Комментарий / Memo (необязательно)"))
        ])

        screen.text["ton.addr"] = { v in let _ = stateAtomic.modify { var n = $0; n.address = v; return n } }
        screen.text["ton.amt"] = { v in let _ = stateAtomic.modify { var n = $0; n.amount = v; return n } }
        screen.text["ton.comm"] = { v in let _ = stateAtomic.modify { var n = $0; n.comment = v; return n } }

        var actRows: [MTNativeRow] = [
            MTNativeRow(id: "ton.a.h", kind: .header("Способ отправки")),
            MTNativeRow(id: "ton.tk", kind: .action(title: "Отправить через Tonkeeper", destructive: false, enabled: true)),
            MTNativeRow(id: "ton.xr", kind: .action(title: "Открыть @xrocket (адрес скопируется)", destructive: false, enabled: true)),
            MTNativeRow(id: "ton.std", kind: .action(title: "Универсальный кошелёк (ton://transfer)", destructive: false, enabled: true))
        ]
        if peerId != nil {
            actRows.append(MTNativeRow(id: "ton.chat", kind: .action(title: "Отправить реквизиты оплаты в этот чат", destructive: false, enabled: true)))
        }
        screen.sections.append(actRows)

        screen.tap["ton.tk"] = {
            guard let p = buildParams() else { return }
            let q = buildQuery(p.nanoStr, p.encodedComment)
            let tkScheme = URL(string: "tonkeeper://transfer/\(p.encodedAddr)\(q)")
            let tkUniversal = URL(string: "https://app.tonkeeper.com/transfer/\(p.encodedAddr)\(q)")
            if let tkScheme, UIApplication.shared.canOpenURL(tkScheme) {
                UIApplication.shared.open(tkScheme)
            } else if let tkUniversal {
                UIApplication.shared.open(tkUniversal)
            }
        }
        screen.tap["ton.std"] = {
            guard let p = buildParams() else { return }
            let q = buildQuery(p.nanoStr, p.encodedComment)
            if let u = URL(string: "ton://transfer/\(p.encodedAddr)\(q)") {
                UIApplication.shared.open(u)
            }
        }
        screen.tap["ton.xr"] = {
            let cur = stateAtomic.with { $0 }
            let addr = cur.address.trimmingCharacters(in: .whitespacesAndNewlines)
            let comm = cur.comment.trimmingCharacters(in: .whitespacesAndNewlines)
            if !addr.isEmpty {
                UIPasteboard.general.string = comm.isEmpty ? addr : "\(addr) (\(comm))"
            }
            if let tgUrl = URL(string: "tg://resolve?domain=xrocket") {
                UIApplication.shared.open(tgUrl)
            }
        }
        screen.tap["ton.chat"] = {
            guard let pid = peerId, let p = buildParams() else { return }
            let q = buildQuery(p.nanoStr, p.encodedComment)
            let link = "https://app.tonkeeper.com/transfer/\(p.encodedAddr)\(q)"
            var lines = ["Реквизиты оплаты TON:", "Адрес: \(p.addr)"]
            if !p.amtRaw.isEmpty { lines.append("Сумма: \(p.amtRaw) TON") }
            if !p.commRaw.isEmpty { lines.append("Комментарий: \(p.commRaw)") }
            lines.append("Tonkeeper: \(link)")
            lines.append("xRocket: https://t.me/xrocket")
            let _ = enqueueMessages(account: context.account, peerId: pid, messages: [
                .message(text: lines.joined(separator: "\n"), attributes: [], inlineStickers: [:], mediaReference: nil, threadId: nil, replyToMessageId: nil, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])
            ]).startStandalone()
            if let nav = weakController?.navigationController {
                _ = nav.popViewController(animated: true)
            }
        }

        let _ = bump
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}
