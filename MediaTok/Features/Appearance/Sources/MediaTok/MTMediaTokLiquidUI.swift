import Foundation
import UIKit
import ObjectiveC
import PhotosUI
import UniformTypeIdentifiers
import Display
import SwiftSignalKit
import TelegramPresentationData
import AccountContext
import ItemListUI
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings
import MTFeaturesShared

/// Clean Chat Interface Studio: Zero-Bloat 1-Tap Preset (#110), Compact Density (#107),
/// Custom Read Checkmarks (#108), Built-in Guard / Counter Shortcuts (#71/#58), and 4K 60 FPS Video Toggle (#83).
public enum MTMediaTokLiquidUI {
    static let liquidPresetKey = "mediatok.liquid_glass.preset.v1"
    static let zeroBloatKey = "mediatok.ui.zero_bloat.v1"
    static let compactModeKey = "mediatok.ui.compact_mode.v1"
    static let checkmarkStyleKey = "mediatok.checkmarks.style.v1"
    static let checkmarkPngRevKey = "mediatok.checkmarks.png_rev.v1"
    static let video4k60Key = "mediatok.video.4k60.v1"
    private static let smearMigrationKey = "mediatok.liquid_glass.cleaned.v2"

    static let checkmarkStyles: [(id: String, title: String)] = [
        ("default", "Классика Telegram (✓✓)"),
        ("minimal", "Минимал-точка (●)"),
        ("custom_png", "Своя картинка PNG")
    ]

    private static let validCheckmarkStyleIds: Set<String> = ["default", "minimal", "custom_png"]

    static func register() {
        // Auto-heal broken edge blur/cyan smear from legacy Liquid Glass presets
        if !UserDefaults.standard.bool(forKey: MTMediaTokLiquidUI.smearMigrationKey) {
            UserDefaults.standard.set(true, forKey: MTMediaTokLiquidUI.smearMigrationKey)
            if MTMediaTokLiquidUI.currentLiquidPreset != "off" {
                UserDefaults.standard.set("off", forKey: MTMediaTokLiquidUI.liquidPresetKey)
                DispatchQueue.main.async {
                    MTMediaTokLiquidUI.applyMediaTokGlobalSettings([
                        "appearance.edges.style": MTEdgeStyle.off.rawValue,
                        "appearance.edges.color": ""
                    ])
                    MTThemeHooks.invalidate()
                }
            }
        }
        // Migrate removed legacy checkmark styles (bolt/fire/diamond/eyes/heart/star) back to Telegram classic
        if let storedStyle = UserDefaults.standard.string(forKey: MTMediaTokLiquidUI.checkmarkStyleKey) {
            if !MTMediaTokLiquidUI.validCheckmarkStyleIds.contains(storedStyle) {
                UserDefaults.standard.set("default", forKey: MTMediaTokLiquidUI.checkmarkStyleKey)
            }
            DispatchQueue.main.async {
                MTThemeHooks.invalidate()
            }
        }
    }

    static var currentLiquidPreset: String {
        return UserDefaults.standard.string(forKey: MTMediaTokLiquidUI.liquidPresetKey) ?? "off"
    }

    static var isZeroBloatEnabled: Bool {
        return UserDefaults.standard.bool(forKey: MTMediaTokLiquidUI.zeroBloatKey)
    }

    static var isCompactModeEnabled: Bool {
        return UserDefaults.standard.bool(forKey: MTMediaTokLiquidUI.compactModeKey)
    }

    static var currentCheckmarkStyle: String {
        let raw = UserDefaults.standard.string(forKey: MTMediaTokLiquidUI.checkmarkStyleKey) ?? "default"
        return MTMediaTokLiquidUI.validCheckmarkStyleIds.contains(raw) ? raw : "default"
    }

    private static func checkmarksDirectory() -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base.appendingPathComponent("mediatok/checkmarks", isDirectory: true)
    }

    private static func checkmarkPngURL(forRead: Bool) -> URL? {
        return checkmarksDirectory()?.appendingPathComponent(forRead ? "read.png" : "delivered.png")
    }

    static func hasCustomCheckmarkPng(forRead: Bool) -> Bool {
        guard let url = checkmarkPngURL(forRead: forRead) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func previewCheckmarkIcon(forRead: Bool) -> MTNativeIcon? {
        guard let url = checkmarkPngURL(forRead: forRead),
              let raw = UIImage(contentsOfFile: url.path) else {
            return .system(forRead ? "checkmark.circle.fill" : "checkmark")
        }
        let targetSize = CGSize(width: 24.0, height: 24.0)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.opaque = false
        let thumb = UIGraphicsImageRenderer(size: targetSize, format: fmt).image { _ in
            let aspect = raw.size.width / max(1.0, raw.size.height)
            let drawW = aspect >= 1.0 ? targetSize.width : targetSize.width * aspect
            let drawH = aspect >= 1.0 ? targetSize.height / aspect : targetSize.height
            raw.draw(in: CGRect(
                x: (targetSize.width - drawW) / 2.0,
                y: (targetSize.height - drawH) / 2.0,
                width: drawW,
                height: drawH
            ))
        }.withRenderingMode(.alwaysOriginal)
        return MTNativeIcon(thumb)
    }

    @discardableResult
    static func saveCustomCheckmarkPng(_ image: UIImage, forRead: Bool) -> Bool {
        guard let dir = checkmarksDirectory(),
              let targetURL = checkmarkPngURL(forRead: forRead) else {
            return false
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let side: CGFloat = 64.0
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = false
        let rendered = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt).image { _ in
            let aspect = image.size.width / max(1.0, image.size.height)
            let drawW = aspect >= 1.0 ? side : side * aspect
            let drawH = aspect >= 1.0 ? side / aspect : side
            image.draw(in: CGRect(
                x: (side - drawW) / 2.0,
                y: (side - drawH) / 2.0,
                width: drawW,
                height: drawH
            ))
        }
        guard let data = rendered.pngData() else { return false }
        do {
            try data.write(to: targetURL, options: .atomic)
            let nextRev = UserDefaults.standard.integer(forKey: MTMediaTokLiquidUI.checkmarkPngRevKey) + 1
            UserDefaults.standard.set(nextRev, forKey: MTMediaTokLiquidUI.checkmarkPngRevKey)
            UserDefaults.standard.set("custom_png", forKey: MTMediaTokLiquidUI.checkmarkStyleKey)
            // Let the picker finish dismissing before every chat is re-laid out.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                MTThemeHooks.invalidate()
            }
            return true
        } catch {
            return false
        }
    }

    static func clearCustomCheckmarkPngs() {
        if let dir = checkmarksDirectory() {
            try? FileManager.default.removeItem(at: dir)
        }
        let nextRev = UserDefaults.standard.integer(forKey: MTMediaTokLiquidUI.checkmarkPngRevKey) + 1
        UserDefaults.standard.set(nextRev, forKey: MTMediaTokLiquidUI.checkmarkPngRevKey)
        MTThemeHooks.invalidate()
    }

    static var isVideo4k60Enabled: Bool {
        if UserDefaults.standard.object(forKey: MTMediaTokLiquidUI.video4k60Key) == nil { return true }
        return UserDefaults.standard.bool(forKey: MTMediaTokLiquidUI.video4k60Key)
    }

    static func readMediaTokGlobalBool(_ key: String, fallback: Bool) -> Bool {
        let data = MTSettingsStore.shared.exportData(accounts: [])
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let global = obj["global"] as? [String: Any],
              let val = global[key] as? Bool else {
            return fallback
        }
        return val
    }

    static func readMediaTokGlobalDouble(_ key: String, fallback: Double) -> Double {
        let data = MTSettingsStore.shared.exportData(accounts: [])
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let global = obj["global"] as? [String: Any] else {
            return fallback
        }
        if let val = global[key] as? Double {
            return val
        }
        if let val = global[key] as? NSNumber {
            return val.doubleValue
        }
        return fallback
    }

    static func applyMediaTokGlobalSettings(_ values: [String: Any]) {
        let root: [String: Any] = [
            "format": "mediatok.settings",
            "version": 1,
            "global": values,
            "appGroup": [:] as [String: Any],
            "accounts": [:] as [String: Any]
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: root, options: []),
              let diff = try? MTSettingsStore.shared.importPreview(data) else {
            return
        }
        MTSettingsStore.shared.applyImport(diff)
    }

    static func setLiquidPreset(_ presetId: String) {
        UserDefaults.standard.set("off", forKey: MTMediaTokLiquidUI.liquidPresetKey)
        MTMediaTokLiquidUI.applyMediaTokGlobalSettings([
            "appearance.edges.style": MTEdgeStyle.off.rawValue,
            "appearance.edges.color": "",
            "appearance.bubbles.backgroundOpacity": 100.0,
            "appearance.bubbles.outlineOpacity": 0.0
        ])
        MTThemeHooks.invalidate()
    }

    static func setZeroBloatEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: MTMediaTokLiquidUI.zeroBloatKey)
        MTMediaTokLiquidUI.applyMediaTokGlobalSettings([
            "interface.chatList.hideStories": enabled,
            "interface.chatList.hideStoryRings": enabled,
            "interface.chatList.hideProxySponsor": enabled,
            "appearance.profile.hideStarRating": enabled,
            "appearance.messages.hideViewCounts": enabled,
            "appearance.messages.hideChannelComments": enabled,
            "appearance.theme.hideSeparators": enabled
        ])
        MTThemeHooks.invalidate()
    }

    static func setCompactModeEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: MTMediaTokLiquidUI.compactModeKey)
        MTMediaTokLiquidUI.applyMediaTokGlobalSettings([
            "interface.chatList.compact": enabled,
            "interface.chatList.previewLines": enabled ? "1" : "2",
            "interface.chatList.rowScale": enabled ? "85" : "100",
            "interface.chatList.avatarScale": enabled ? "85" : "100",
            "appearance.bubbles.editor": enabled,
            "appearance.bubbles.padding": enabled ? 7.0 : 11.0,
            "appearance.bubbles.hideTails": enabled
        ])
        MTThemeHooks.invalidate()
    }

    static func setCheckmarkStyle(_ styleId: String) {
        UserDefaults.standard.set(styleId, forKey: MTMediaTokLiquidUI.checkmarkStyleKey)
        MTThemeHooks.invalidate()
    }

    static func setVideo4k60Enabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: MTMediaTokLiquidUI.video4k60Key)
    }

    public static func presentStudio(context: MTMenuContext) {
        let controller = MTMediaTokLiquidUI.makeStudioController(accountContext: context.context)
        if context.navigationController != nil {
            context.push(controller)
        } else {
            mtPushNativeController(controller, context: context.context)
        }
    }

    static func makeStudioController(accountContext: AccountContext) -> ItemListController {
        let revision = ValuePromise<Int>(0, ignoreRepeated: false)
        var revCount = 0
        let bump: () -> Void = {
            revCount += 1
            revision.set(revCount)
        }

        weak var weakController: ItemListController?
        let modelSignal: Signal<MTNativeScreenModel, NoError> = combineLatest(revision.get(), MTSettingsStore.shared.revision)
        |> map { _, _ -> MTNativeScreenModel in
            var screen = MTNativeScreenModel(title: "Интерфейс и Галочки")

            let activeCheckmark = MTMediaTokLiquidUI.currentCheckmarkStyle
            let activeCheckmarkTitle = MTMediaTokLiquidUI.checkmarkStyles.first(where: { $0.id == activeCheckmark })?.title ?? "Стандартные"

            // Section 0: Zero-Bloat / Compact / Counter
            let zeroBloat = MTMediaTokLiquidUI.isZeroBloatEnabled
            let compact = MTMediaTokLiquidUI.isCompactModeEnabled
            let charCounter = MTMediaTokLiquidUI.readMediaTokGlobalBool("interface.inputBar.characterCounter", fallback: false)

            screen.sections.append([
                MTNativeRow(id: "ui.header", kind: .header("Чистый интерфейс и плотность")),
                MTNativeRow(id: "ui.zeroBloat", kind: .toggle(title: "Zero-Bloat (убрать всё лишнее)", value: zeroBloat, enabled: true)),
                MTNativeRow(id: "ui.compact", kind: .toggle(title: "Компактный режим чатов", value: compact, enabled: true)),
                MTNativeRow(id: "ui.charCounter", kind: .toggle(title: "Счётчик символов при вводе", value: charCounter, enabled: true)),
                MTNativeRow(id: "ui.footer", kind: .footer("Zero-Bloat скрывает Сторис, кольца, звёздный рейтинг, спонсоров прокси, счётчики просмотров и разделители."))
            ])

            screen.toggle["ui.zeroBloat"] = { isOn in
                MTMediaTokLiquidUI.setZeroBloatEnabled(isOn)
                bump()
                mtPresentNativeToast(context: accountContext, from: weakController, text: isOn ? "Режим Zero-Bloat включён" : "Режим Zero-Bloat выключен")
            }
            screen.toggle["ui.compact"] = { isOn in
                MTMediaTokLiquidUI.setCompactModeEnabled(isOn)
                bump()
                mtPresentNativeToast(context: accountContext, from: weakController, text: isOn ? "Компактный режим включён" : "Компактный режим выключен")
            }
            screen.toggle["ui.charCounter"] = { isOn in
                MTMediaTokLiquidUI.applyMediaTokGlobalSettings(["interface.inputBar.characterCounter": isOn])
                bump()
                mtPresentNativeToast(context: accountContext, from: weakController, text: isOn ? "Счётчик символов включён" : "Счётчик символов выключен")
            }

            // Section 1: Read Checkmark Style (3 clean styles: Telegram classic, Minimal dot, Custom PNG)
            var checkRows: [MTNativeRow] = [
                MTNativeRow(id: "checks.header", kind: .header("Галочки прочтения")),
                MTNativeRow(id: "checks.picker", kind: .disclosure(title: "Стиль галочек", label: activeCheckmarkTitle, icon: nil, enabled: true))
            ]
            if activeCheckmark == "custom_png" {
                let hasDelivered = MTMediaTokLiquidUI.hasCustomCheckmarkPng(forRead: false)
                let hasRead = MTMediaTokLiquidUI.hasCustomCheckmarkPng(forRead: true)
                checkRows.append(MTNativeRow(
                    id: "checks.png.delivered",
                    kind: .disclosure(
                        title: "PNG «Доставлено»",
                        label: hasDelivered ? "Задана" : "Выбрать…",
                        icon: MTMediaTokLiquidUI.previewCheckmarkIcon(forRead: false),
                        enabled: true
                    )
                ))
                checkRows.append(MTNativeRow(
                    id: "checks.png.read",
                    kind: .disclosure(
                        title: "PNG «Прочитано»",
                        label: hasRead ? "Задана" : "Выбрать…",
                        icon: MTMediaTokLiquidUI.previewCheckmarkIcon(forRead: true),
                        enabled: true
                    )
                ))
                if hasDelivered || hasRead {
                    checkRows.append(MTNativeRow(
                        id: "checks.png.clear",
                        kind: .action(title: "Очистить свои PNG-галочки", destructive: true, enabled: true)
                    ))
                }
            }
            checkRows.append(MTNativeRow(
                id: "checks.footer",
                kind: .footer("Доступны 3 чистых стиля: Классика Telegram (✓✓), Минимал-точка (●) и Своя картинка PNG (отдельно для «доставлено» и «прочитано»).")
            ))
            screen.sections.append(checkRows)
            screen.tap["checks.picker"] = {
                let buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = MTMediaTokLiquidUI.checkmarkStyles.map { style in
                    return (
                        title: style.title,
                        isDestructive: false,
                        action: {
                            MTMediaTokLiquidUI.setCheckmarkStyle(style.id)
                            bump()
                            mtPresentNativeToast(context: accountContext, from: weakController, text: "Стиль галочек: \(style.title)")
                        }
                    )
                }
                mtPresentNativeActionSheet(context: accountContext, from: weakController, title: "Выберите стиль галочек прочтения", buttons: buttons)
            }
            screen.tap["checks.png.delivered"] = {
                mtPresentCheckmarkPhotoPicker(from: weakController) { image in
                    let ok = MTMediaTokLiquidUI.saveCustomCheckmarkPng(image, forRead: false)
                    bump()
                    mtPresentNativeToast(
                        context: accountContext,
                        from: weakController,
                        text: ok ? "PNG «Доставлено» установлена" : "Не удалось сохранить картинку"
                    )
                }
            }
            screen.tap["checks.png.read"] = {
                mtPresentCheckmarkPhotoPicker(from: weakController) { image in
                    let ok = MTMediaTokLiquidUI.saveCustomCheckmarkPng(image, forRead: true)
                    bump()
                    mtPresentNativeToast(
                        context: accountContext,
                        from: weakController,
                        text: ok ? "PNG «Прочитано» установлена" : "Не удалось сохранить картинку"
                    )
                }
            }
            screen.tap["checks.png.clear"] = {
                MTMediaTokLiquidUI.clearCustomCheckmarkPngs()
                bump()
                mtPresentNativeToast(context: accountContext, from: weakController, text: "Свои PNG-галочки очищены")
            }

            // Section 2: Reset
            screen.sections.append([
                MTNativeRow(id: "video.reset", kind: .action(title: "Сбросить настройки раздела", destructive: true, enabled: true))
            ])
            screen.tap["video.reset"] = {
                mtPresentNativeAlert(
                    context: accountContext,
                    from: weakController,
                    title: "Сбросить настройки?",
                    text: "Вернуть стандартные галочки и плотность списка чатов?",
                    confirmTitle: "Сбросить",
                    destructive: true,
                    confirmAction: {
                        MTMediaTokLiquidUI.setLiquidPreset("off")
                        MTMediaTokLiquidUI.setZeroBloatEnabled(false)
                        MTMediaTokLiquidUI.setCompactModeEnabled(false)
                        MTMediaTokLiquidUI.clearCustomCheckmarkPngs()
                        MTMediaTokLiquidUI.setCheckmarkStyle("default")
                        bump()
                        mtPresentNativeToast(context: accountContext, from: weakController, text: "Настройки сброшены по умолчанию")
                    }
                )
            }

            return screen
        }

        let controller = mtMakeNativeListController(context: accountContext, model: modelSignal)
        weakController = controller
        return controller
    }
}

private final class MTCheckmarkPhotoPickerBox: NSObject, PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    static var associatedKey: UInt8 = 0
    private let onPick: (UIImage) -> Void

    init(onPick: @escaping (UIImage) -> Void) {
        self.onPick = onPick
        super.init()
    }

    private func cleanup(_ picker: PHPickerViewController?) {
        if let picker {
            objc_setAssociatedObject(picker, &MTCheckmarkPhotoPickerBox.associatedKey, nil, .OBJC_ASSOCIATION_ASSIGN)
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else {
            self.cleanup(picker)
            return
        }
        let callback = self.onPick
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                let img = data.flatMap { UIImage(data: $0) }
                DispatchQueue.main.async {
                    if let img {
                        callback(img)
                    }
                    self.cleanup(picker)
                }
            }
        } else if provider.canLoadObject(ofClass: UIImage.self) {
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                let img = object as? UIImage
                DispatchQueue.main.async {
                    if let img {
                        callback(img)
                    }
                    self.cleanup(picker)
                }
            }
        } else {
            self.cleanup(picker)
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        self.cleanup(presentationController.presentedViewController as? PHPickerViewController)
    }
}

private func mtPresentCheckmarkPhotoPicker(from controller: ViewController?, onPick: @escaping (UIImage) -> Void) {
    var config = PHPickerConfiguration()
    config.selectionLimit = 1
    config.filter = .images
    let picker = PHPickerViewController(configuration: config)
    let box = MTCheckmarkPhotoPickerBox(onPick: onPick)
    objc_setAssociatedObject(picker, &MTCheckmarkPhotoPickerBox.associatedKey, box, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    picker.delegate = box
    picker.presentationController?.delegate = box
    let preferredRoot = controller?.view.window?.rootViewController ?? controller
    MTModalPresenter.presentOnTopmost(picker, preferredRoot: preferredRoot)
}
