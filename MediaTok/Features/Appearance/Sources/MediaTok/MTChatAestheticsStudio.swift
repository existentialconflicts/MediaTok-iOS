import Foundation
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ItemListUI
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings
import MTFeaturesShared

private final class MTStudioLockBox<T>: @unchecked Sendable {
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

private final class MTPendingWallpaperPickTarget {
    let context: AccountContext
    let peerIdInt64: Int64?
    weak var sourceController: ViewController?

    init(context: AccountContext, peerIdInt64: Int64?, sourceController: ViewController?) {
        self.context = context
        self.peerIdInt64 = peerIdInt64
        self.sourceController = sourceController
    }
}

private struct MTStudioRuntimeState {
    var activePickerCoordinator: NSObject?
    var pendingPicks: [UUID: MTPendingWallpaperPickTarget] = [:]
    var swatchImageCache: [String: UIImage] = [:]
    var settingsDisposable: Disposable?
    var changeObserver: NSObjectProtocol?
}

private func mtRgbColor(_ rgb: UInt32, alpha: CGFloat = 1.0) -> UIColor {
    let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
    let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
    let b = CGFloat(rgb & 0xFF) / 255.0
    return UIColor(red: r, green: g, blue: b, alpha: alpha)
}

private func mtColorToRgb24(_ color: UIColor) -> UInt32 {
    var r: CGFloat = 0.0
    var g: CGFloat = 0.0
    var b: CGFloat = 0.0
    var a: CGFloat = 0.0
    if color.getRed(&r, green: &g, blue: &b, alpha: &a) {
        let ri = UInt32(min(255, max(0, Int((r * 255.0).rounded()))))
        let gi = UInt32(min(255, max(0, Int((g * 255.0).rounded()))))
        let bi = UInt32(min(255, max(0, Int((b * 255.0).rounded()))))
        return (ri << 16) | (gi << 8) | bi
    }
    var white: CGFloat = 0.0
    if color.getWhite(&white, alpha: &a) {
        let wi = UInt32(min(255, max(0, Int((white * 255.0).rounded()))))
        return (wi << 16) | (wi << 8) | wi
    }
    return 0x2979FF
}

private func mtHexLabel(_ rgb: UInt32) -> String {
    return String(format: "#%06X", rgb & 0xFFFFFF)
}

public enum MTChatAestheticsStudio {
    static let studioTab = MTMenuTabID("appearance.appleGoogleStudio")

    private static let runtime = MTStudioLockBox(MTStudioRuntimeState())

    public static func register() {
        MTChatAestheticsCore.prewarmGlobalWallpaperIfNeeded()
        var isFirstEmission = true
        let disp = (combineLatest(
            MTAppearanceSettings.wallpaper4kEnabled.signal,
            MTAppearanceSettings.wallpaper4kTilt.signal,
            MTAppearanceSettings.wallpaper4kSoftDim.signal,
            MTAppearanceSettings.wallpaperGradientSpec.signal
        )
        |> deliverOnMainQueue).start(next: { _, _, _, _ in
            if isFirstEmission {
                isFirstEmission = false
                return
            }
            MTChatAestheticsCore.notifyChanged()
        })
        let observer = NotificationCenter.default.addObserver(
            forName: MTChatAestheticsCore.didChangeNotification,
            object: nil,
            queue: .main
        ) { _ in
            MTWallpaper4kHooks.bumpRevision()
        }
        runtime.withLock { state in
            state.settingsDisposable?.dispose()
            state.settingsDisposable = disp
            if let oldObserver = state.changeObserver {
                NotificationCenter.default.removeObserver(oldObserver)
            }
            state.changeObserver = observer
        }

        MTMemoryHooks.registerPurger({ _ in
            MTChatAestheticsCore.clearMemoryCaches()
            MTChatAestheticsStudio.runtime.withLock { state in
                state.swatchImageCache.removeAll()
            }
        })

        MTPeerInfoHooks.customProfileColors.register({ _, isMyProfile in
            return MTChatAestheticsCore.resolvedPersonalProfileColors(isMyProfile: isMyProfile)
        }, order: 100)

        MTChatScreenHooks.willSendText.register({ request, _ in
            return MTChatAestheticsStudio.interceptChatCommand(request)
        }, order: 42)

        MTWallpaper4kHooks.globalState.register({
            let hasFile = MTChatAestheticsCore.hasGlobalWallpaperFile
            let dims = hasFile ? MTChatAestheticsCore.peerWallpaperDimensionsText(peerIdInt64: nil) : nil
            return MTWallpaper4kHooks.GlobalState(
                hasFile: hasFile,
                isEnabled: MTAppearanceSettings.wallpaper4kEnabled.value,
                dimensionsText: dims,
                tiltEnabled: MTAppearanceSettings.wallpaper4kTilt.value,
                softDimEnabled: MTAppearanceSettings.wallpaper4kSoftDim.value,
                activeStyleLabel: MTChatAestheticsStudio.activeSummaryLabel
            )
        }, order: 0)

        MTWallpaper4kHooks.peerState.register({ peerId in
            let pid = peerId.toInt64()
            let hasCustom = MTChatAestheticsCore.hasPeerWallpaper(peerIdInt64: pid)
            let dims = hasCustom ? MTChatAestheticsCore.peerWallpaperDimensionsText(peerIdInt64: pid) : nil
            return MTWallpaper4kHooks.PeerState(hasCustomWallpaper: hasCustom, dimensionsText: dims)
        }, order: 0)

        MTWallpaper4kHooks.presentGlobalPicker.register({ context, controller in
            MTChatAestheticsStudio.presentGlobalWallpaperSheet(context: context, from: controller)
        }, order: 0)

        MTWallpaper4kHooks.presentPeerPicker.register({ context, peerId, controller in
            MTChatAestheticsStudio.presentPeerWallpaperSheet(
                context: context,
                peerId: peerId,
                from: controller,
                includeStudioLink: false
            )
        }, order: 0)

        MTWallpaper4kHooks.presentStudio.register({ context, controller in
            MTChatAestheticsStudio.presentStudio(context: context, from: controller)
        }, order: 0)

        MTWallpaper4kHooks.setGlobalEnabled.register({ enabled in
            MTAppearanceSettings.wallpaper4kEnabled.set(enabled)
            MTChatAestheticsCore.notifyChanged()
            MTThemeHooks.invalidate()
        }, order: 0)

        MTWallpaper4kHooks.setGlobalTilt.register({ enabled in
            MTAppearanceSettings.wallpaper4kTilt.set(enabled)
            MTChatAestheticsCore.notifyChanged()
        }, order: 0)

        MTWallpaper4kHooks.setGlobalSoftDim.register({ enabled in
            MTAppearanceSettings.wallpaper4kSoftDim.set(enabled)
            MTChatAestheticsCore.notifyChanged()
        }, order: 0)

        MTWallpaper4kHooks.removeGlobal.register({ context, controller in
            MTChatAestheticsCore.removeGlobalWallpaper4k()
            MTThemeHooks.invalidate()
            mtPresentNativeToast(context: context, from: controller, text: "Глобальные 4K-обои удалены")
        }, order: 0)

        MTWallpaper4kHooks.removePeer.register({ context, peerId, controller in
            MTChatAestheticsCore.removePeerWallpaper4k(peerIdInt64: peerId.toInt64())
            MTThemeHooks.invalidate()
            mtPresentNativeToast(context: context, from: controller, text: "Индивидуальные 4K-обои этого чата сброшены")
        }, order: 0)
    }

    // MARK: - Summary Labels & Swatches

    public static var activeSummaryLabel: String {
        let spec = MTChatAestheticsCore.activeStyle
        if spec.id != "off" {
            if spec.isCustom {
                return spec.title
            }
            switch spec.id {
            case "apple_sakura_sky": return "Sakura & Sky"
            case "apple_imessage": return "iMessage"
            case "apple_indigo_aurora": return "Indigo Pro"
            case "apple_obsidian": return "Obsidian"
            case "google_gemini": return "Gemini"
            case "google_material_ocean": return "Ocean"
            case "google_material_rose": return "Blossom"
            case "google_labs_mono": return "Labs Mono"
            default: return spec.title
            }
        }
        if MTChatAestheticsCore.isWallpaperGradientActive {
            return "Mesh"
        }
        return "Стандарт"
    }

    static func wallpaperPresetSwatchImage(preset: MTChatAestheticsCore.MTWallpaperGradientPreset, borderColor: UIColor) -> UIImage? {
        let key = "wpmesh_\(preset.id)_\(borderColor.argb)"
        if let cached = runtime.withLock({ $0.swatchImageCache[key] }) {
            return cached
        }
        let size = CGSize(width: 28.0, height: 28.0)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: size, format: fmt).image { rendererCtx in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1.0, dy: 1.0)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 9.0)
            rendererCtx.cgContext.saveGState()
            path.addClip()
            if let cg = MTChatAestheticsCore.renderMeshWallpaperCGImage(
                stopsRGB: preset.stopsRGB,
                angleDegrees: preset.angleDegrees,
                width: 56,
                height: 56
            ) {
                UIImage(cgImage: cg).draw(in: rect)
            } else {
                mtRgbColor(preset.stopsRGB.first ?? 0x2563EB).setFill()
                rendererCtx.fill(rect)
            }
            rendererCtx.cgContext.restoreGState()
            borderColor.withAlphaComponent(0.22).setStroke()
            path.lineWidth = 1.0
            path.stroke()
        }
        runtime.withLock { state in
            if state.swatchImageCache.count >= 64 {
                state.swatchImageCache.removeAll()
            }
            state.swatchImageCache[key] = img
        }
        return img
    }

    static func styleSwatchImage(styleId: String, borderColor: UIColor) -> UIImage? {
        let rev = MTAppearanceSettings.aestheticsRevision.value
        let key = "\(styleId)_\(rev)_\(borderColor.argb)"
        if let cached = runtime.withLock({ $0.swatchImageCache[key] }) {
            return cached
        }
        let size = CGSize(width: 28.0, height: 28.0)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: size, format: fmt).image { rendererCtx in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1.0, dy: 1.0)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 9.0)
            rendererCtx.cgContext.saveGState()
            path.addClip()
            if styleId == "off" {
                UIColor(rgb: 0x3A3D47).setFill()
                rendererCtx.fill(rect)
            } else if let cg = MTChatAestheticsCore.bubbleTextureCGImage(
                styleId: styleId,
                mode: .gradient,
                incoming: false,
                isDarkTheme: true
            ) {
                UIImage(cgImage: cg).draw(in: rect)
            } else {
                UIColor(rgb: MTChatAestheticsCore.style(for: styleId).accentRGB).setFill()
                rendererCtx.fill(rect)
            }
            rendererCtx.cgContext.restoreGState()
            borderColor.withAlphaComponent(0.22).setStroke()
            path.lineWidth = 1.0
            path.stroke()
        }
        runtime.withLock { state in
            if state.swatchImageCache.count >= 48 {
                state.swatchImageCache.removeAll()
            }
            state.swatchImageCache[key] = img
        }
        return img
    }

    // MARK: - Navigation & Command Shortcuts

    public static func presentStudio(context: AccountContext, from sourceController: ViewController? = nil) {
        guard let controller = mtMakeTabController(context: context, tabId: studioTab) else {
            return
        }
        mtPushNativeController(controller, context: context, from: sourceController)
    }

    public static func presentPersonalProfileColors(
        context: AccountContext,
        from sourceController: ViewController? = nil
    ) {
        DispatchQueue.main.async {
            guard let host = MTModalPresenter.topmostViewController() else {
                return
            }
            let vc = MTPersonalProfileColorsViewController(context: context, sourceController: sourceController)
            let nav = UINavigationController(rootViewController: vc)
            nav.modalPresentationStyle = .pageSheet
            if let sheet = nav.sheetPresentationController {
                sheet.detents = [.large()]
                sheet.prefersGrabberVisible = true
            }
            host.present(nav, animated: true)
        }
    }

    public static func presentThemeCreator(
        context: AccountContext,
        editingTheme: MTCustomAestheticTheme?,
        from sourceController: ViewController? = nil
    ) {
        DispatchQueue.main.async {
            guard let host = MTModalPresenter.topmostViewController() else {
                return
            }
            let creator = MTCustomThemeCreatorViewController(
                context: context,
                editingTheme: editingTheme,
                sourceController: sourceController
            )
            let nav = UINavigationController(rootViewController: creator)
            nav.modalPresentationStyle = .pageSheet
            if let sheet = nav.sheetPresentationController {
                sheet.detents = [.large()]
                sheet.prefersGrabberVisible = true
            }
            host.present(nav, animated: true)
        }
    }

    public static func presentThemeCreatorForActiveStyle(context: AccountContext) {
        let active = MTChatAestheticsCore.activeStyle
        if let existing = MTChatAestheticsCore.customTheme(for: active.id) {
            presentThemeCreator(context: context, editingTheme: existing)
            return
        }
        let cloned = MTCustomAestheticTheme(
            id: "",
            title: "\(active.title) Custom",
            outgoingStopsRGB: active.outgoingStopsRGB.count >= 2 ? active.outgoingStopsRGB : [0x2979FF, 0x7056F5],
            angleDegrees: active.angleDegrees,
            accentRGB: active.accentRGB,
            incomingDarkRGB: active.incomingDarkRGB,
            incomingLightRGB: active.incomingLightRGB,
            outgoingTextRGB: active.outgoingTextRGB,
            glassAlpha: active.glassAlpha,
            sheenStrength: active.sheenStrength
        )
        presentThemeCreator(context: context, editingTheme: cloned)
    }

    public static func importThemeFromClipboard(context: AccountContext) {
        let clip = UIPasteboard.general.string ?? ""
        guard let imported = MTChatAestheticsCore.importThemeCode(clip) else {
            mtPresentNativeToast(context: context, from: nil, text: "В буфере обмена нет валидного кода mt-theme://")
            return
        }
        MTChatAestheticsCore.upsertCustomTheme(imported)
        MTAppearanceSettings.aestheticsStyle.set(imported.id)
        MTThemeHooks.invalidate()
        mtPresentNativeToast(context: context, from: nil, text: "Тема «\(imported.title)» импортирована и применена")
    }

    private static func interceptChatCommand(_ request: MTComposedTextRequest) -> Bool {
        let raw = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.hasPrefix(".") else {
            return false
        }
        let lower = raw.lowercased()
        guard lower == ".4k" || lower == ".style" || lower == ".wallpaper4k" || lower == ".theme" else {
            return false
        }
        request.replace(ChatTextInputState())
        let peerId = request.chatLocation.peerId
        let context = request.context
        DispatchQueue.main.async {
            if lower == ".theme" {
                presentThemeCreator(context: context, editingTheme: nil)
            } else if let peerId {
                presentPeerWallpaperSheet(context: context, peerId: peerId, includeStudioLink: true)
            } else {
                presentStudio(context: context)
            }
        }
        return true
    }

    // MARK: - Per-Chat & Global 4K Pickers (Photos + Files -> Interactive Crop Editor)

    public static func presentGlobalWallpaperSheet(
        context: AccountContext,
        from controller: ViewController? = nil
    ) {
        var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = [
            ("Выбрать и обрезать 4K-обои из Фото", false, { [weak controller] in
                pickFromPhotos(context: context, peerIdInt64: nil, from: controller)
            }),
            ("Выбрать и обрезать из Файлов iPhone", false, { [weak controller] in
                pickFromFiles(context: context, peerIdInt64: nil, from: controller)
            })
        ]
        if MTChatAestheticsCore.hasGlobalWallpaperFile {
            buttons.append(("Удалить глобальные 4K-обои", true, { [weak controller] in
                MTChatAestheticsCore.removeGlobalWallpaper4k()
                MTThemeHooks.invalidate()
                mtPresentNativeToast(context: context, from: controller, text: "Глобальные 4K-обои удалены")
            }))
        }
        mtPresentNativeActionSheet(
            context: context,
            from: controller,
            title: "4K-обои во всех чатах (с кадрированием и без сжатия)",
            buttons: buttons
        )
    }

    public static func presentPeerWallpaperSheet(
        context: AccountContext,
        peerId: EnginePeer.Id,
        from controller: ViewController? = nil,
        includeStudioLink: Bool = true
    ) {
        let pid = peerId.toInt64()
        var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = [
            ("Выбрать и обрезать 4K-обои из Фото", false, { [weak controller] in
                pickFromPhotos(context: context, peerIdInt64: pid, from: controller)
            }),
            ("Выбрать и обрезать из Файлов iPhone", false, { [weak controller] in
                pickFromFiles(context: context, peerIdInt64: pid, from: controller)
            })
        ]
        if includeStudioLink {
            buttons.append(("Конструктор тем и градиентов", false, { [weak controller] in
                presentThemeCreator(context: context, editingTheme: nil, from: controller)
            }))
            buttons.append(("Открыть студию 4K-обоев и стилей", false, { [weak controller] in
                presentStudio(context: context, from: controller)
            }))
        }
        if MTChatAestheticsCore.hasPeerWallpaper(peerIdInt64: pid) {
            buttons.append(("Сбросить индивидуальные 4K-обои чата", true, { [weak controller] in
                MTChatAestheticsCore.removePeerWallpaper4k(peerIdInt64: pid)
                MTThemeHooks.invalidate()
                mtPresentNativeToast(context: context, from: controller, text: "Индивидуальные 4K-обои этого чата сброшены")
            }))
        }
        mtPresentNativeActionSheet(
            context: context,
            from: controller,
            title: "4K-обои для этого чата (с кадрированием и без сжатия)",
            buttons: buttons
        )
    }

    public static func pickGlobalFromPhotos(menuContext: MTMenuContext) {
        pickFromPhotos(context: menuContext.context, peerIdInt64: nil, from: nil)
    }

    public static func pickGlobalFromFiles(menuContext: MTMenuContext) {
        pickFromFiles(context: menuContext.context, peerIdInt64: nil, from: nil)
    }

    private static func registerPendingPick<T: NSObject>(
        context: AccountContext,
        peerIdInt64: Int64?,
        sourceController: ViewController?,
        coordinatorBuilder: (UUID, Int64?) -> T
    ) -> T {
        let token = UUID()
        let coordinator = coordinatorBuilder(token, peerIdInt64)
        runtime.withLock { state in
            state.pendingPicks[token] = MTPendingWallpaperPickTarget(
                context: context,
                peerIdInt64: peerIdInt64,
                sourceController: sourceController
            )
            state.activePickerCoordinator = coordinator
        }
        return coordinator
    }

    private static func pickFromPhotos(context: AccountContext, peerIdInt64: Int64?, from controller: ViewController?) {
        guard let host = MTModalPresenter.topmostViewController() else {
            return
        }
        var config = PHPickerConfiguration()
        config.selectionLimit = 1
        config.filter = .images
        config.preferredAssetRepresentationMode = .current

        let coordinator = registerPendingPick(context: context, peerIdInt64: peerIdInt64, sourceController: controller) { token, pid in
            MTPhoto4kPickerCoordinator(token: token, peerIdInt64: pid)
        }
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = coordinator
        host.present(picker, animated: true)
    }

    private static func pickFromFiles(context: AccountContext, peerIdInt64: Int64?, from controller: ViewController?) {
        guard let host = MTModalPresenter.topmostViewController() else {
            return
        }
        let coordinator = registerPendingPick(context: context, peerIdInt64: peerIdInt64, sourceController: controller) { token, pid in
            MTDocument4kPickerCoordinator(token: token, peerIdInt64: pid)
        }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.image], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = coordinator
        host.present(picker, animated: true)
    }

    fileprivate static func handlePickedImageData(_ data: Data?, token: UUID, peerIdInt64: Int64?) {
        guard let data, !data.isEmpty else {
            DispatchQueue.main.async {
                completePickOnMain(token: token, dims: nil, emptyData: true)
            }
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let previewCG = MTChatAestheticsCore.decodePreviewCGImage(from: data, maxDimension: 2048)
            DispatchQueue.main.async {
                guard let previewCG else {
                    completePickOnMain(token: token, dims: nil, emptyData: false)
                    return
                }
                presentCropEditorOnMain(
                    imageData: data,
                    previewImage: UIImage(cgImage: previewCG),
                    token: token,
                    peerIdInt64: peerIdInt64
                )
            }
        }
    }

    private static func presentCropEditorOnMain(
        imageData: Data,
        previewImage: UIImage,
        token: UUID,
        peerIdInt64: Int64?
    ) {
        guard let host = MTModalPresenter.topmostViewController() else {
            // Fallback: apply directly if no host controller is available
            commitCroppedWallpaper(imageData: imageData, cropRect: nil, token: token, peerIdInt64: peerIdInt64)
            return
        }
        let cropVC = MTWallpaper4kCropViewController(
            previewImage: previewImage,
            initialDim: MTAppearanceSettings.wallpaper4kSoftDim.value,
            initialTilt: MTAppearanceSettings.wallpaper4kTilt.value,
            onCancel: {
                cancelPick(token: token)
            },
            onApply: { normalizedCropRect, dimEnabled, tiltEnabled in
                MTAppearanceSettings.wallpaper4kSoftDim.set(dimEnabled)
                MTAppearanceSettings.wallpaper4kTilt.set(tiltEnabled)
                commitCroppedWallpaper(
                    imageData: imageData,
                    cropRect: normalizedCropRect,
                    token: token,
                    peerIdInt64: peerIdInt64
                )
            }
        )
        cropVC.modalPresentationStyle = .fullScreen
        host.present(cropVC, animated: true)
    }

    private static func commitCroppedWallpaper(
        imageData: Data,
        cropRect: CGRect?,
        token: UUID,
        peerIdInt64: Int64?
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            let dims: (width: Int, height: Int)?
            if let peerIdInt64 {
                dims = MTChatAestheticsCore.savePeerWallpaper4k(
                    imageData: imageData,
                    peerIdInt64: peerIdInt64,
                    cropNormalizedRect: cropRect
                )
            } else {
                dims = MTChatAestheticsCore.saveGlobalWallpaper4k(
                    imageData: imageData,
                    cropNormalizedRect: cropRect
                )
            }
            DispatchQueue.main.async {
                completePickOnMain(token: token, dims: dims, emptyData: false)
            }
        }
    }

    private static func completePickOnMain(token: UUID, dims: (width: Int, height: Int)?, emptyData: Bool) {
        let target = runtime.withLock { state -> MTPendingWallpaperPickTarget? in
            state.activePickerCoordinator = nil
            return state.pendingPicks.removeValue(forKey: token)
        }
        guard let target else {
            return
        }
        if emptyData {
            mtPresentNativeToast(context: target.context, from: target.sourceController, text: "Не удалось прочитать файл изображения")
            return
        }
        guard let dims else {
            mtPresentNativeToast(context: target.context, from: target.sourceController, text: "Формат файла не поддерживается")
            return
        }
        MTThemeHooks.invalidate()
        let scopeText = (target.peerIdInt64 == nil) ? "во всех чатах" : "для этого чата"
        mtPresentNativeToast(
            context: target.context,
            from: target.sourceController,
            text: "4K-обои (\(dims.width)x\(dims.height)) применены \(scopeText)"
        )
    }

    fileprivate static func cancelPick(token: UUID) {
        runtime.withLock { state in
            state.activePickerCoordinator = nil
            state.pendingPicks.removeValue(forKey: token)
        }
    }
}

// MARK: - Full-Screen Interactive 4K Wallpaper Crop & Preview Controller

private final class MTWallpaper4kCropViewController: UIViewController, UIScrollViewDelegate {
    private let previewImage: UIImage
    private var dimEnabled: Bool
    private var tiltEnabled: Bool
    private let onCancel: () -> Void
    private let onApply: (CGRect?, Bool, Bool) -> Void

    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let dimView = UIView()
    private let previewOverlay = UIView()
    private let topBar = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
    private let bottomBar = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
    private let dimButton = UIButton(type: .system)
    private let tiltButton = UIButton(type: .system)
    private let hintLabel = UILabel()
    private var didConfigureInitialZoom = false
    private var lastBoundsSize: CGSize = .zero

    init(
        previewImage: UIImage,
        initialDim: Bool,
        initialTilt: Bool,
        onCancel: @escaping () -> Void,
        onApply: @escaping (CGRect?, Bool, Bool) -> Void
    ) {
        self.previewImage = previewImage
        self.dimEnabled = initialDim
        self.tiltEnabled = initialTilt
        self.onCancel = onCancel
        self.onApply = onApply
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .black

        self.scrollView.delegate = self
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.showsVerticalScrollIndicator = false
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.bouncesZoom = true
        self.scrollView.backgroundColor = .black
        self.view.addSubview(self.scrollView)

        self.imageView.image = self.previewImage
        self.imageView.contentMode = .scaleToFill
        self.scrollView.addSubview(self.imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(self.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        self.scrollView.addGestureRecognizer(doubleTap)

        self.dimView.backgroundColor = UIColor.black.withAlphaComponent(0.22)
        self.dimView.isUserInteractionEnabled = false
        self.dimView.alpha = self.dimEnabled ? 1.0 : 0.0
        self.view.addSubview(self.dimView)

        self.previewOverlay.isUserInteractionEnabled = false
        self.view.addSubview(self.previewOverlay)
        self.buildSampleBubbles()

        self.setupChromeBars()
        self.updateToggleButtons()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = self.view.bounds
        guard bounds.width > 0.0, bounds.height > 0.0 else {
            return
        }

        self.scrollView.frame = bounds
        self.dimView.frame = bounds
        self.previewOverlay.frame = bounds

        let topSafe = self.view.safeAreaInsets.top
        let bottomSafe = self.view.safeAreaInsets.bottom
        self.topBar.frame = CGRect(x: 0.0, y: 0.0, width: bounds.width, height: topSafe + 54.0)
        self.bottomBar.frame = CGRect(x: 0.0, y: bounds.height - (bottomSafe + 114.0), width: bounds.width, height: bottomSafe + 114.0)
        self.hintLabel.frame = CGRect(x: 20.0, y: self.topBar.frame.maxY + 10.0, width: bounds.width - 40.0, height: 22.0)

        if !self.didConfigureInitialZoom || self.lastBoundsSize != bounds.size {
            self.lastBoundsSize = bounds.size
            self.didConfigureInitialZoom = true
            self.configureAspectFillZoom(for: bounds.size)
        }
    }

    private func configureAspectFillZoom(for viewport: CGSize) {
        let imgW = max(1.0, self.previewImage.size.width)
        let imgH = max(1.0, self.previewImage.size.height)
        let fillScale = max(viewport.width / imgW, viewport.height / imgH)
        let fittedW = imgW * fillScale
        let fittedH = imgH * fillScale

        self.scrollView.minimumZoomScale = 1.0
        self.scrollView.maximumZoomScale = 5.0
        self.scrollView.zoomScale = 1.0
        self.imageView.frame = CGRect(x: 0.0, y: 0.0, width: fittedW, height: fittedH)
        self.scrollView.contentSize = CGSize(width: fittedW, height: fittedH)

        let offsetX = max(0.0, (fittedW - viewport.width) * 0.5)
        let offsetY = max(0.0, (fittedH - viewport.height) * 0.5)
        self.scrollView.contentOffset = CGPoint(x: offsetX, y: offsetY)
    }

    private func buildSampleBubbles() {
        let activeSpec = MTChatAestheticsCore.activeStyle
        let activeMode = MTChatAestheticsCore.activeBubbleMode

        let incomingCard = UIView()
        incomingCard.translatesAutoresizingMaskIntoConstraints = false
        incomingCard.backgroundColor = mtRgbColor(activeSpec.incomingDarkRGB, alpha: activeMode == .glass ? 0.68 : 0.92)
        incomingCard.layer.cornerRadius = 18.0
        incomingCard.layer.borderWidth = 0.75
        incomingCard.layer.borderColor = UIColor(white: 1.0, alpha: 0.14).cgColor

        let inLabel = UILabel()
        inLabel.translatesAutoresizingMaskIntoConstraints = false
        inLabel.text = "Передвигай и масштабируй фото двумя пальцами"
        inLabel.textColor = UIColor(white: 0.97, alpha: 1.0)
        inLabel.font = UIFont.systemFont(ofSize: 15.0, weight: .regular)
        inLabel.numberOfLines = 0
        incomingCard.addSubview(inLabel)

        let outgoingCard = UIImageView()
        outgoingCard.translatesAutoresizingMaskIntoConstraints = false
        outgoingCard.layer.cornerRadius = 18.0
        outgoingCard.clipsToBounds = true
        outgoingCard.layer.borderWidth = 0.75
        outgoingCard.layer.borderColor = UIColor(white: 1.0, alpha: 0.18).cgColor
        if activeSpec.id != "off",
           let cg = MTChatAestheticsCore.bubbleTextureCGImage(
               styleId: activeSpec.id,
               mode: activeMode,
               incoming: false,
               isDarkTheme: true
           ) {
            outgoingCard.image = UIImage(cgImage: cg)
            outgoingCard.contentMode = .scaleToFill
        } else {
            outgoingCard.backgroundColor = mtRgbColor(0x0A84FF, alpha: 0.94)
        }

        let outLabel = UILabel()
        outLabel.translatesAutoresizingMaskIntoConstraints = false
        outLabel.text = "Отлично, 4K без сжатия Telegram"
        outLabel.textColor = mtRgbColor(activeSpec.outgoingTextRGB)
        outLabel.font = UIFont.systemFont(ofSize: 15.0, weight: .medium)
        outLabel.numberOfLines = 0
        outgoingCard.addSubview(outLabel)

        self.previewOverlay.addSubview(incomingCard)
        self.previewOverlay.addSubview(outgoingCard)

        NSLayoutConstraint.activate([
            incomingCard.leadingAnchor.constraint(equalTo: self.previewOverlay.leadingAnchor, constant: 16.0),
            incomingCard.widthAnchor.constraint(lessThanOrEqualTo: self.previewOverlay.widthAnchor, multiplier: 0.76),
            incomingCard.bottomAnchor.constraint(equalTo: outgoingCard.topAnchor, constant: -10.0),

            inLabel.topAnchor.constraint(equalTo: incomingCard.topAnchor, constant: 10.0),
            inLabel.bottomAnchor.constraint(equalTo: incomingCard.bottomAnchor, constant: -10.0),
            inLabel.leadingAnchor.constraint(equalTo: incomingCard.leadingAnchor, constant: 13.0),
            inLabel.trailingAnchor.constraint(equalTo: incomingCard.trailingAnchor, constant: -13.0),

            outgoingCard.trailingAnchor.constraint(equalTo: self.previewOverlay.trailingAnchor, constant: -16.0),
            outgoingCard.widthAnchor.constraint(lessThanOrEqualTo: self.previewOverlay.widthAnchor, multiplier: 0.76),
            outgoingCard.bottomAnchor.constraint(equalTo: self.previewOverlay.safeAreaLayoutGuide.bottomAnchor, constant: -132.0),

            outLabel.topAnchor.constraint(equalTo: outgoingCard.topAnchor, constant: 10.0),
            outLabel.bottomAnchor.constraint(equalTo: outgoingCard.bottomAnchor, constant: -10.0),
            outLabel.leadingAnchor.constraint(equalTo: outgoingCard.leadingAnchor, constant: 13.0),
            outLabel.trailingAnchor.constraint(equalTo: outgoingCard.trailingAnchor, constant: -13.0)
        ])
    }

    private func setupChromeBars() {
        self.view.addSubview(self.topBar)
        self.view.addSubview(self.bottomBar)

        self.hintLabel.text = "Масштаб и положение сохраняются в 4K"
        self.hintLabel.textAlignment = .center
        self.hintLabel.font = UIFont.systemFont(ofSize: 12.0, weight: .medium)
        self.hintLabel.textColor = UIColor(white: 1.0, alpha: 0.80)
        self.hintLabel.layer.shadowColor = UIColor.black.cgColor
        self.hintLabel.layer.shadowOpacity = 0.65
        self.hintLabel.layer.shadowRadius = 4.0
        self.hintLabel.layer.shadowOffset = .zero
        self.hintLabel.isUserInteractionEnabled = false
        self.view.addSubview(self.hintLabel)

        let cancelBtn = UIButton(type: .system)
        cancelBtn.translatesAutoresizingMaskIntoConstraints = false
        cancelBtn.setTitle("Отмена", for: .normal)
        cancelBtn.setTitleColor(.white, for: .normal)
        cancelBtn.titleLabel?.font = UIFont.systemFont(ofSize: 16.0, weight: .regular)
        cancelBtn.addTarget(self, action: #selector(self.cancelTapped), for: .touchUpInside)

        let titleLbl = UILabel()
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        titleLbl.text = "Кадрирование 4K"
        titleLbl.textColor = .white
        titleLbl.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)

        let resetBtn = UIButton(type: .system)
        resetBtn.translatesAutoresizingMaskIntoConstraints = false
        resetBtn.setTitle("Сброс", for: .normal)
        resetBtn.setTitleColor(UIColor(white: 0.90, alpha: 1.0), for: .normal)
        resetBtn.titleLabel?.font = UIFont.systemFont(ofSize: 15.0, weight: .medium)
        resetBtn.addTarget(self, action: #selector(self.resetZoomTapped), for: .touchUpInside)

        self.topBar.contentView.addSubview(cancelBtn)
        self.topBar.contentView.addSubview(titleLbl)
        self.topBar.contentView.addSubview(resetBtn)

        NSLayoutConstraint.activate([
            cancelBtn.leadingAnchor.constraint(equalTo: self.topBar.contentView.leadingAnchor, constant: 16.0),
            cancelBtn.bottomAnchor.constraint(equalTo: self.topBar.contentView.bottomAnchor, constant: -12.0),

            titleLbl.centerXAnchor.constraint(equalTo: self.topBar.contentView.centerXAnchor),
            titleLbl.centerYAnchor.constraint(equalTo: cancelBtn.centerYAnchor),

            resetBtn.trailingAnchor.constraint(equalTo: self.topBar.contentView.trailingAnchor, constant: -16.0),
            resetBtn.centerYAnchor.constraint(equalTo: cancelBtn.centerYAnchor)
        ])

        self.stylePillButton(self.dimButton, action: #selector(self.toggleDimTapped))
        self.stylePillButton(self.tiltButton, action: #selector(self.toggleTiltTapped))

        let applyBtn = UIButton(type: .system)
        applyBtn.translatesAutoresizingMaskIntoConstraints = false
        applyBtn.setTitle("Применить 4K", for: .normal)
        applyBtn.setTitleColor(.black, for: .normal)
        applyBtn.backgroundColor = .white
        applyBtn.layer.cornerRadius = 14.0
        applyBtn.titleLabel?.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        applyBtn.addTarget(self, action: #selector(self.applyTapped), for: .touchUpInside)

        let togglesStack = UIStackView(arrangedSubviews: [self.dimButton, self.tiltButton])
        togglesStack.translatesAutoresizingMaskIntoConstraints = false
        togglesStack.axis = .horizontal
        togglesStack.spacing = 10.0
        togglesStack.distribution = .fillEqually

        self.bottomBar.contentView.addSubview(togglesStack)
        self.bottomBar.contentView.addSubview(applyBtn)

        NSLayoutConstraint.activate([
            togglesStack.topAnchor.constraint(equalTo: self.bottomBar.contentView.topAnchor, constant: 12.0),
            togglesStack.leadingAnchor.constraint(equalTo: self.bottomBar.contentView.leadingAnchor, constant: 16.0),
            togglesStack.trailingAnchor.constraint(equalTo: self.bottomBar.contentView.trailingAnchor, constant: -16.0),
            togglesStack.heightAnchor.constraint(equalToConstant: 36.0),

            applyBtn.topAnchor.constraint(equalTo: togglesStack.bottomAnchor, constant: 10.0),
            applyBtn.leadingAnchor.constraint(equalTo: self.bottomBar.contentView.leadingAnchor, constant: 16.0),
            applyBtn.trailingAnchor.constraint(equalTo: self.bottomBar.contentView.trailingAnchor, constant: -16.0),
            applyBtn.heightAnchor.constraint(equalToConstant: 46.0)
        ])
    }

    private func stylePillButton(_ button: UIButton, action: Selector) {
        button.translatesAutoresizingMaskIntoConstraints = false
        button.layer.cornerRadius = 11.0
        button.layer.borderWidth = 1.0
        button.titleLabel?.font = UIFont.systemFont(ofSize: 13.5, weight: .medium)
        button.addTarget(self, action: action, for: .touchUpInside)
    }

    private func updateToggleButtons() {
        self.dimButton.setTitle(self.dimEnabled ? "Затемнение: Вкл" : "Затемнение: Выкл", for: .normal)
        self.dimButton.backgroundColor = self.dimEnabled ? UIColor(white: 1.0, alpha: 0.24) : UIColor(white: 1.0, alpha: 0.08)
        self.dimButton.setTitleColor(.white, for: .normal)
        self.dimButton.layer.borderColor = UIColor(white: 1.0, alpha: self.dimEnabled ? 0.45 : 0.16).cgColor

        self.tiltButton.setTitle(self.tiltEnabled ? "Наклон: Вкл" : "Наклон: Выкл", for: .normal)
        self.tiltButton.backgroundColor = self.tiltEnabled ? UIColor(white: 1.0, alpha: 0.24) : UIColor(white: 1.0, alpha: 0.08)
        self.tiltButton.setTitleColor(.white, for: .normal)
        self.tiltButton.layer.borderColor = UIColor(white: 1.0, alpha: self.tiltEnabled ? 0.45 : 0.16).cgColor

        UIView.animate(withDuration: 0.18) {
            self.dimView.alpha = self.dimEnabled ? 1.0 : 0.0
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return self.imageView
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        if self.scrollView.zoomScale > 1.05 {
            self.scrollView.setZoomScale(1.0, animated: true)
            return
        }
        let tapPoint = gesture.location(in: self.imageView)
        let targetScale: CGFloat = 2.2
        let w = self.scrollView.bounds.width / targetScale
        let h = self.scrollView.bounds.height / targetScale
        let rect = CGRect(x: tapPoint.x - w * 0.5, y: tapPoint.y - h * 0.5, width: w, height: h)
        self.scrollView.zoom(to: rect, animated: true)
    }

    @objc private func resetZoomTapped() {
        self.configureAspectFillZoom(for: self.view.bounds.size)
    }

    @objc private func toggleDimTapped() {
        self.dimEnabled.toggle()
        self.updateToggleButtons()
    }

    @objc private func toggleTiltTapped() {
        self.tiltEnabled.toggle()
        self.updateToggleButtons()
    }

    @objc private func cancelTapped() {
        let cancelBlock = self.onCancel
        self.dismiss(animated: true) {
            cancelBlock()
        }
    }

    @objc private func applyTapped() {
        let cropRect = self.computeNormalizedCropRect()
        let dim = self.dimEnabled
        let tilt = self.tiltEnabled
        let applyBlock = self.onApply
        self.dismiss(animated: true) {
            applyBlock(cropRect, dim, tilt)
        }
    }

    private func computeNormalizedCropRect() -> CGRect? {
        let baseW = self.imageView.bounds.width
        let baseH = self.imageView.bounds.height
        let zoom = max(1.0, self.scrollView.zoomScale)
        guard baseW > 1.0, baseH > 1.0 else {
            return nil
        }
        let scaledW = baseW * zoom
        let scaledH = baseH * zoom
        let visOriginX = max(0.0, self.scrollView.contentOffset.x)
        let visOriginY = max(0.0, self.scrollView.contentOffset.y)
        let visW = min(scaledW - visOriginX, self.scrollView.bounds.width)
        let visH = min(scaledH - visOriginY, self.scrollView.bounds.height)
        guard visW > 1.0, visH > 1.0 else {
            return nil
        }
        return CGRect(
            x: visOriginX / scaledW,
            y: visOriginY / scaledH,
            width: visW / scaledW,
            height: visH / scaledH
        )
    }
}

// MARK: - Native Custom Theme & Perceptual OKLCH Gradient Creator

private final class MTCustomThemeCreatorViewController: UIViewController, UIColorPickerViewControllerDelegate, UITextFieldDelegate {
    private enum ColorPickTarget {
        case stop(Int)
        case incomingDark
        case outgoingText
        case accent
    }

    private struct CuratedBase {
        let title: String
        let stops: [UInt32]
        let angle: Double
        let accent: UInt32
        let incoming: UInt32
    }

    private static let curatedBases: [CuratedBase] = [
        CuratedBase(title: "Sapphire Aurora", stops: [0x2979FF, 0x625BF6, 0xC648D9], angle: 135.0, accent: 0x5E8BFF, incoming: 0x171923),
        CuratedBase(title: "Sakura Horizon", stops: [0x3B82F6, 0x8B5CF6, 0xEC4899], angle: 125.0, accent: 0xF472B6, incoming: 0x191824),
        CuratedBase(title: "Deep Emerald", stops: [0x0D9488, 0x059669, 0x1D4ED8], angle: 145.0, accent: 0x34D399, incoming: 0x141C1B),
        CuratedBase(title: "Sunset Copper", stops: [0xF97316, 0xE11D48, 0x7C3AED], angle: 135.0, accent: 0xFB7185, incoming: 0x1E161A),
        CuratedBase(title: "Midnight Cobalt", stops: [0x1E40AF, 0x4338CA, 0x0F172A], angle: 155.0, accent: 0x60A5FA, incoming: 0x12151E),
        CuratedBase(title: "Labs Graphite", stops: [0x2C303B, 0x1B1E26, 0x111318], angle: 135.0, accent: 0xA1A8B8, incoming: 0x14161B)
    ]

    private let context: AccountContext
    private weak var sourceController: ViewController?
    private let isEditingExisting: Bool
    private var draft: MTCustomAestheticTheme
    private var bubbleMode: MTChatBubbleRenderMode
    private var activeColorTarget: ColorPickTarget?
    private var presetCursor: Int = 0

    private let scrollView = UIScrollView()
    private let stackView = UIStackView()

    private let previewCanvas = UIView()
    private let previewBgImageView = UIImageView()
    private let previewIncomingBubble = UIView()
    private let previewIncomingLabel = UILabel()
    private let previewOutgoingBubble1 = UIImageView()
    private let previewOutgoingLabel1 = UILabel()
    private let previewOutgoingBubble2 = UIImageView()
    private let previewOutgoingLabel2 = UILabel()

    private let targetControl = UISegmentedControl(items: ["Фон чата", "Фон + бабблы", "Бабблы"])
    private let nameField = UITextField()
    private let gradientBarView = UIImageView()
    private let stopsRow = UIStackView()
    private let addStopButton = UIButton(type: .system)
    private let removeStopButton = UIButton(type: .system)

    private let angleValueLabel = UILabel()
    private let angleSlider = UISlider()
    private let modeControl = UISegmentedControl(items: ["Градиент", "Матовое стекло"])
    private let glassAlphaLabel = UILabel()
    private let glassAlphaSlider = UISlider()
    private let sheenLabel = UILabel()
    private let sheenSlider = UISlider()

    private let incomingColorBtn = UIButton(type: .system)
    private let textColorBtn = UIButton(type: .system)
    private let accentColorBtn = UIButton(type: .system)

    init(context: AccountContext, editingTheme: MTCustomAestheticTheme?, sourceController: ViewController?) {
        self.context = context
        self.sourceController = sourceController
        if let existing = editingTheme, existing.id.hasPrefix("custom_") {
            self.isEditingExisting = true
            self.draft = existing
        } else if let template = editingTheme {
            self.isEditingExisting = false
            self.draft = template
        } else {
            self.isEditingExisting = false
            let base = Self.curatedBases[0]
            self.draft = MTCustomAestheticTheme(
                id: "",
                title: base.title,
                outgoingStopsRGB: base.stops,
                angleDegrees: base.angle,
                accentRGB: base.accent,
                incomingDarkRGB: base.incoming,
                incomingLightRGB: 0xF4F6FB,
                outgoingTextRGB: 0xFFFFFF,
                glassAlpha: 0.56,
                sheenStrength: 0.024
            )
        }
        self.bubbleMode = MTChatAestheticsCore.activeBubbleMode
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = self.isEditingExisting ? "Редактор темы" : "Конструктор градиентов"
        self.view.backgroundColor = .systemGroupedBackground

        self.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "Отмена",
            style: .plain,
            target: self,
            action: #selector(self.cancelTapped)
        )
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "Применить",
            style: .done,
            target: self,
            action: #selector(self.saveAndApplyTapped)
        )

        self.setupLayout()
        self.rebuildStopChips()
        self.refreshPreviewAndControls()
    }

    private func setupLayout() {
        self.scrollView.translatesAutoresizingMaskIntoConstraints = false
        self.scrollView.keyboardDismissMode = .interactive
        self.view.addSubview(self.scrollView)

        self.stackView.translatesAutoresizingMaskIntoConstraints = false
        self.stackView.axis = .vertical
        self.stackView.spacing = 14.0
        self.scrollView.addSubview(self.stackView)

        NSLayoutConstraint.activate([
            self.scrollView.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor),
            self.scrollView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.scrollView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.scrollView.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),

            self.stackView.topAnchor.constraint(equalTo: self.scrollView.contentLayoutGuide.topAnchor, constant: 14.0),
            self.stackView.leadingAnchor.constraint(equalTo: self.scrollView.frameLayoutGuide.leadingAnchor, constant: 16.0),
            self.stackView.trailingAnchor.constraint(equalTo: self.scrollView.frameLayoutGuide.trailingAnchor, constant: -16.0),
            self.stackView.bottomAnchor.constraint(equalTo: self.scrollView.contentLayoutGuide.bottomAnchor, constant: -28.0)
        ])

        self.buildLivePreviewCard()
        self.buildTargetSelectorCard()
        self.buildNameCard()
        self.buildGradientStopsCard()
        self.buildAngleAndModeCard()
        self.buildDetailColorsCard()
        self.buildFooterActions()
    }

    private func makeCard() -> UIView {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor = .secondarySystemGroupedBackground
        v.layer.cornerRadius = 16.0
        return v
    }

    private func makeSectionTitle(_ text: String) -> UILabel {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text = text
        lbl.font = UIFont.systemFont(ofSize: 13.0, weight: .semibold)
        lbl.textColor = .secondaryLabel
        return lbl
    }

    private func buildLivePreviewCard() {
        self.previewCanvas.translatesAutoresizingMaskIntoConstraints = false
        self.previewCanvas.backgroundColor = mtRgbColor(0x0E1016)
        self.previewCanvas.layer.cornerRadius = 20.0
        self.previewCanvas.clipsToBounds = true
        self.previewCanvas.layer.borderWidth = 0.75
        self.previewCanvas.layer.borderColor = UIColor.separator.cgColor

        self.previewBgImageView.translatesAutoresizingMaskIntoConstraints = false
        self.previewBgImageView.contentMode = .scaleAspectFill
        self.previewBgImageView.clipsToBounds = true
        if let wpUrl = MTChatAestheticsCore.resolvedWallpaperURL(peerIdInt64: nil) {
            if let cached = MTChatAestheticsCore.cachedPreparedWallpaper(for: wpUrl) {
                self.previewBgImageView.image = UIImage(cgImage: cached.image)
                self.previewBgImageView.alpha = 0.92
            } else {
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    let prepared = MTChatAestheticsCore.prepareWallpaperSync(for: wpUrl)
                    DispatchQueue.main.async {
                        guard let self, let prepared else { return }
                        self.previewBgImageView.image = UIImage(cgImage: prepared.image)
                        self.previewBgImageView.alpha = 0.92
                    }
                }
            }
        }
        self.previewCanvas.addSubview(self.previewBgImageView)

        self.previewIncomingBubble.translatesAutoresizingMaskIntoConstraints = false
        self.previewIncomingBubble.layer.cornerRadius = 16.0
        self.previewIncomingBubble.layer.borderWidth = 0.75
        self.previewIncomingBubble.layer.borderColor = UIColor(white: 1.0, alpha: 0.14).cgColor

        self.previewIncomingLabel.translatesAutoresizingMaskIntoConstraints = false
        self.previewIncomingLabel.text = "Обычные градиенты ТГ мутные в центре"
        self.previewIncomingLabel.font = UIFont.systemFont(ofSize: 14.5, weight: .regular)
        self.previewIncomingLabel.numberOfLines = 0
        self.previewIncomingBubble.addSubview(self.previewIncomingLabel)

        self.configurePreviewOutgoing(self.previewOutgoingBubble1, label: self.previewOutgoingLabel1, text: "Здесь чистый OKLCH градиент без серой грязи")
        self.configurePreviewOutgoing(self.previewOutgoingBubble2, label: self.previewOutgoingLabel2, text: "Угол, цвета и стекло настраиваются вживую")

        self.previewCanvas.addSubview(self.previewIncomingBubble)
        self.previewCanvas.addSubview(self.previewOutgoingBubble1)
        self.previewCanvas.addSubview(self.previewOutgoingBubble2)

        NSLayoutConstraint.activate([
            self.previewCanvas.heightAnchor.constraint(equalToConstant: 204.0),

            self.previewBgImageView.topAnchor.constraint(equalTo: self.previewCanvas.topAnchor),
            self.previewBgImageView.bottomAnchor.constraint(equalTo: self.previewCanvas.bottomAnchor),
            self.previewBgImageView.leadingAnchor.constraint(equalTo: self.previewCanvas.leadingAnchor),
            self.previewBgImageView.trailingAnchor.constraint(equalTo: self.previewCanvas.trailingAnchor),

            self.previewIncomingBubble.topAnchor.constraint(equalTo: self.previewCanvas.topAnchor, constant: 16.0),
            self.previewIncomingBubble.leadingAnchor.constraint(equalTo: self.previewCanvas.leadingAnchor, constant: 14.0),
            self.previewIncomingBubble.widthAnchor.constraint(lessThanOrEqualTo: self.previewCanvas.widthAnchor, multiplier: 0.78),

            self.previewIncomingLabel.topAnchor.constraint(equalTo: self.previewIncomingBubble.topAnchor, constant: 9.0),
            self.previewIncomingLabel.bottomAnchor.constraint(equalTo: self.previewIncomingBubble.bottomAnchor, constant: -9.0),
            self.previewIncomingLabel.leadingAnchor.constraint(equalTo: self.previewIncomingBubble.leadingAnchor, constant: 12.0),
            self.previewIncomingLabel.trailingAnchor.constraint(equalTo: self.previewIncomingBubble.trailingAnchor, constant: -12.0),

            self.previewOutgoingBubble1.topAnchor.constraint(equalTo: self.previewIncomingBubble.bottomAnchor, constant: 10.0),
            self.previewOutgoingBubble1.trailingAnchor.constraint(equalTo: self.previewCanvas.trailingAnchor, constant: -14.0),
            self.previewOutgoingBubble1.widthAnchor.constraint(lessThanOrEqualTo: self.previewCanvas.widthAnchor, multiplier: 0.78),

            self.previewOutgoingBubble2.topAnchor.constraint(equalTo: self.previewOutgoingBubble1.bottomAnchor, constant: 8.0),
            self.previewOutgoingBubble2.trailingAnchor.constraint(equalTo: self.previewCanvas.trailingAnchor, constant: -14.0),
            self.previewOutgoingBubble2.widthAnchor.constraint(lessThanOrEqualTo: self.previewCanvas.widthAnchor, multiplier: 0.78)
        ])

        self.stackView.addArrangedSubview(self.previewCanvas)
    }

    private func configurePreviewOutgoing(_ bubble: UIImageView, label: UILabel, text: String) {
        bubble.translatesAutoresizingMaskIntoConstraints = false
        bubble.layer.cornerRadius = 16.0
        bubble.clipsToBounds = true
        bubble.contentMode = .scaleToFill
        bubble.layer.borderWidth = 0.75
        bubble.layer.borderColor = UIColor(white: 1.0, alpha: 0.18).cgColor

        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = text
        label.font = UIFont.systemFont(ofSize: 14.5, weight: .medium)
        label.numberOfLines = 0
        bubble.addSubview(label)

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 9.0),
            label.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -9.0),
            label.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 12.0),
            label.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -12.0)
        ])
    }

    private func buildTargetSelectorCard() {
        let card = self.makeCard()
        let titleLbl = self.makeSectionTitle("КУДА ПРИМЕНИТЬ ГРАДИЕНТ")
        self.targetControl.translatesAutoresizingMaskIntoConstraints = false
        self.targetControl.selectedSegmentIndex = self.isEditingExisting ? 1 : 0
        self.targetControl.addTarget(self, action: #selector(self.targetChanged), for: .valueChanged)

        card.addSubview(titleLbl)
        card.addSubview(self.targetControl)

        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 12.0),
            titleLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            titleLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),

            self.targetControl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 10.0),
            self.targetControl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            self.targetControl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),
            self.targetControl.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14.0)
        ])
        self.stackView.addArrangedSubview(card)
    }

    private func buildNameCard() {
        let card = self.makeCard()
        let titleLbl = self.makeSectionTitle("НАЗВАНИЕ ТЕМЫ")
        self.nameField.translatesAutoresizingMaskIntoConstraints = false
        self.nameField.text = self.draft.title
        self.nameField.placeholder = "Например: Midnight Sakura"
        self.nameField.font = UIFont.systemFont(ofSize: 16.0, weight: .medium)
        self.nameField.clearButtonMode = .whileEditing
        self.nameField.returnKeyType = .done
        self.nameField.delegate = self
        self.nameField.addTarget(self, action: #selector(self.nameChanged), for: .editingChanged)

        card.addSubview(titleLbl)
        card.addSubview(self.nameField)

        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 12.0),
            titleLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            titleLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),

            self.nameField.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 6.0),
            self.nameField.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            self.nameField.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),
            self.nameField.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12.0),
            self.nameField.heightAnchor.constraint(equalToConstant: 32.0)
        ])
        self.stackView.addArrangedSubview(card)
    }

    private func buildGradientStopsCard() {
        let card = self.makeCard()
        let titleLbl = self.makeSectionTitle("ЦВЕТА ГРАДИЕНТА (2-4 ТОЧКИ, OKLCH)")

        self.gradientBarView.translatesAutoresizingMaskIntoConstraints = false
        self.gradientBarView.layer.cornerRadius = 10.0
        self.gradientBarView.clipsToBounds = true
        self.gradientBarView.contentMode = .scaleToFill
        self.gradientBarView.layer.borderWidth = 0.75
        self.gradientBarView.layer.borderColor = UIColor.separator.cgColor

        self.stopsRow.translatesAutoresizingMaskIntoConstraints = false
        self.stopsRow.axis = .horizontal
        self.stopsRow.spacing = 8.0
        self.stopsRow.distribution = .fillEqually

        self.addStopButton.translatesAutoresizingMaskIntoConstraints = false
        self.addStopButton.setTitle("+ Добавить цвет", for: .normal)
        self.addStopButton.titleLabel?.font = UIFont.systemFont(ofSize: 13.5, weight: .semibold)
        self.addStopButton.backgroundColor = .tertiarySystemFill
        self.addStopButton.layer.cornerRadius = 10.0
        self.addStopButton.addTarget(self, action: #selector(self.addStopTapped), for: .touchUpInside)

        self.removeStopButton.translatesAutoresizingMaskIntoConstraints = false
        self.removeStopButton.setTitle("- Убрать цвет", for: .normal)
        self.removeStopButton.titleLabel?.font = UIFont.systemFont(ofSize: 13.5, weight: .medium)
        self.removeStopButton.backgroundColor = .tertiarySystemFill
        self.removeStopButton.layer.cornerRadius = 10.0
        self.removeStopButton.addTarget(self, action: #selector(self.removeStopTapped), for: .touchUpInside)

        let cycleBtn = UIButton(type: .system)
        cycleBtn.translatesAutoresizingMaskIntoConstraints = false
        cycleBtn.setTitle("Базовая палитра", for: .normal)
        cycleBtn.titleLabel?.font = UIFont.systemFont(ofSize: 13.5, weight: .medium)
        cycleBtn.backgroundColor = .tertiarySystemFill
        cycleBtn.layer.cornerRadius = 10.0
        cycleBtn.addTarget(self, action: #selector(self.cycleBasePaletteTapped), for: .touchUpInside)

        let btnRow = UIStackView(arrangedSubviews: [self.addStopButton, self.removeStopButton, cycleBtn])
        btnRow.translatesAutoresizingMaskIntoConstraints = false
        btnRow.axis = .horizontal
        btnRow.spacing = 8.0
        btnRow.distribution = .fillEqually

        card.addSubview(titleLbl)
        card.addSubview(self.gradientBarView)
        card.addSubview(self.stopsRow)
        card.addSubview(btnRow)

        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 12.0),
            titleLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            titleLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),

            self.gradientBarView.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 10.0),
            self.gradientBarView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            self.gradientBarView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),
            self.gradientBarView.heightAnchor.constraint(equalToConstant: 28.0),

            self.stopsRow.topAnchor.constraint(equalTo: self.gradientBarView.bottomAnchor, constant: 10.0),
            self.stopsRow.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            self.stopsRow.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),
            self.stopsRow.heightAnchor.constraint(equalToConstant: 52.0),

            btnRow.topAnchor.constraint(equalTo: self.stopsRow.bottomAnchor, constant: 10.0),
            btnRow.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            btnRow.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),
            btnRow.heightAnchor.constraint(equalToConstant: 36.0),
            btnRow.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14.0)
        ])

        self.stackView.addArrangedSubview(card)
    }

    private func buildAngleAndModeCard() {
        let card = self.makeCard()
        let titleLbl = self.makeSectionTitle("УГОЛ И РЕЖИМ БАББЛОВ")

        self.angleValueLabel.translatesAutoresizingMaskIntoConstraints = false
        self.angleValueLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 14.0, weight: .semibold)
        self.angleValueLabel.textColor = .label

        self.angleSlider.translatesAutoresizingMaskIntoConstraints = false
        self.angleSlider.minimumValue = 0.0
        self.angleSlider.maximumValue = 360.0
        self.angleSlider.value = Float(self.draft.angleDegrees)
        self.angleSlider.addTarget(self, action: #selector(self.angleSliderChanged), for: .valueChanged)

        let anglePresets = UIStackView()
        anglePresets.translatesAutoresizingMaskIntoConstraints = false
        anglePresets.axis = .horizontal
        anglePresets.spacing = 8.0
        anglePresets.distribution = .fillEqually
        for deg in [0, 45, 90, 135, 180] {
            let b = UIButton(type: .system)
            b.setTitle("\(deg)°", for: .normal)
            b.tag = deg
            b.titleLabel?.font = UIFont.monospacedDigitSystemFont(ofSize: 13.0, weight: .medium)
            b.backgroundColor = .tertiarySystemFill
            b.layer.cornerRadius = 8.0
            b.addTarget(self, action: #selector(self.quickAngleTapped(_:)), for: .touchUpInside)
            anglePresets.addArrangedSubview(b)
        }

        self.modeControl.translatesAutoresizingMaskIntoConstraints = false
        self.modeControl.selectedSegmentIndex = (self.bubbleMode == .glass) ? 1 : 0
        self.modeControl.addTarget(self, action: #selector(self.modeChanged), for: .valueChanged)

        self.glassAlphaLabel.translatesAutoresizingMaskIntoConstraints = false
        self.glassAlphaLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .medium)
        self.glassAlphaLabel.textColor = .label

        self.glassAlphaSlider.translatesAutoresizingMaskIntoConstraints = false
        self.glassAlphaSlider.minimumValue = 0.25
        self.glassAlphaSlider.maximumValue = 0.85
        self.glassAlphaSlider.value = Float(self.draft.glassAlpha)
        self.glassAlphaSlider.addTarget(self, action: #selector(self.glassAlphaChanged), for: .valueChanged)

        self.sheenLabel.translatesAutoresizingMaskIntoConstraints = false
        self.sheenLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .medium)
        self.sheenLabel.textColor = .label

        self.sheenSlider.translatesAutoresizingMaskIntoConstraints = false
        self.sheenSlider.minimumValue = 0.0
        self.sheenSlider.maximumValue = 0.08
        self.sheenSlider.value = Float(self.draft.sheenStrength)
        self.sheenSlider.addTarget(self, action: #selector(self.sheenChanged), for: .valueChanged)

        let inner = UIStackView(arrangedSubviews: [
            titleLbl,
            self.angleValueLabel,
            self.angleSlider,
            anglePresets,
            self.modeControl,
            self.glassAlphaLabel,
            self.glassAlphaSlider,
            self.sheenLabel,
            self.sheenSlider
        ])
        inner.translatesAutoresizingMaskIntoConstraints = false
        inner.axis = .vertical
        inner.spacing = 8.0
        card.addSubview(inner)

        NSLayoutConstraint.activate([
            anglePresets.heightAnchor.constraint(equalToConstant: 30.0),
            inner.topAnchor.constraint(equalTo: card.topAnchor, constant: 12.0),
            inner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            inner.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),
            inner.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14.0)
        ])
        self.stackView.addArrangedSubview(card)
    }

    private func buildDetailColorsCard() {
        let card = self.makeCard()
        let titleLbl = self.makeSectionTitle("ВХОДЯЩИЕ, ТЕКСТ И АКЦЕНТ")

        self.configureColorButton(self.incomingColorBtn, action: #selector(self.pickIncomingColorTapped))
        self.configureColorButton(self.textColorBtn, action: #selector(self.pickTextColorTapped))
        self.configureColorButton(self.accentColorBtn, action: #selector(self.pickAccentColorTapped))

        let row = UIStackView(arrangedSubviews: [self.incomingColorBtn, self.textColorBtn, self.accentColorBtn])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.spacing = 8.0
        row.distribution = .fillEqually

        card.addSubview(titleLbl)
        card.addSubview(row)

        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 12.0),
            titleLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            titleLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),

            row.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 10.0),
            row.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            row.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),
            row.heightAnchor.constraint(equalToConstant: 50.0),
            row.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14.0)
        ])
        self.stackView.addArrangedSubview(card)
    }

    private func configureColorButton(_ btn: UIButton, action: Selector) {
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.layer.cornerRadius = 12.0
        btn.layer.borderWidth = 1.0
        btn.layer.borderColor = UIColor.separator.cgColor
        btn.titleLabel?.numberOfLines = 2
        btn.titleLabel?.textAlignment = .center
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 12.0, weight: .semibold)
        btn.addTarget(self, action: action, for: .touchUpInside)
    }

    private func buildFooterActions() {
        let saveBtn = UIButton(type: .system)
        saveBtn.translatesAutoresizingMaskIntoConstraints = false
        saveBtn.setTitle("Применить выбранное", for: .normal)
        saveBtn.setTitleColor(.white, for: .normal)
        saveBtn.backgroundColor = mtRgbColor(0x121317)
        saveBtn.layer.cornerRadius = 14.0
        saveBtn.titleLabel?.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        saveBtn.heightAnchor.constraint(equalToConstant: 48.0).isActive = true
        saveBtn.addTarget(self, action: #selector(self.saveAndApplyTapped), for: .touchUpInside)
        self.stackView.addArrangedSubview(saveBtn)

        let applyWpBtn = UIButton(type: .system)
        applyWpBtn.translatesAutoresizingMaskIntoConstraints = false
        applyWpBtn.setTitle("Поставить этот Mesh-градиент на фон чата", for: .normal)
        applyWpBtn.setTitleColor(.label, for: .normal)
        applyWpBtn.backgroundColor = .secondarySystemGroupedBackground
        applyWpBtn.layer.cornerRadius = 14.0
        applyWpBtn.layer.borderWidth = 1.0
        applyWpBtn.layer.borderColor = UIColor.separator.cgColor
        applyWpBtn.titleLabel?.font = UIFont.systemFont(ofSize: 15.0, weight: .semibold)
        applyWpBtn.heightAnchor.constraint(equalToConstant: 46.0).isActive = true
        applyWpBtn.addTarget(self, action: #selector(self.applyAsChatWallpaperTapped), for: .touchUpInside)
        self.stackView.addArrangedSubview(applyWpBtn)

        if MTChatAestheticsCore.isWallpaperGradientActive {
            let clearWpBtn = UIButton(type: .system)
            clearWpBtn.translatesAutoresizingMaskIntoConstraints = false
            clearWpBtn.setTitle("Сбросить градиент фона чата", for: .normal)
            clearWpBtn.setTitleColor(.systemRed, for: .normal)
            clearWpBtn.backgroundColor = .secondarySystemGroupedBackground
            clearWpBtn.layer.cornerRadius = 12.0
            clearWpBtn.titleLabel?.font = UIFont.systemFont(ofSize: 14.0, weight: .medium)
            clearWpBtn.heightAnchor.constraint(equalToConstant: 40.0).isActive = true
            clearWpBtn.addTarget(self, action: #selector(self.clearChatWallpaperGradientTapped), for: .touchUpInside)
            self.stackView.addArrangedSubview(clearWpBtn)
        }

        let copyBtn = UIButton(type: .system)
        copyBtn.translatesAutoresizingMaskIntoConstraints = false
        copyBtn.setTitle("Скопировать код темы (mt-theme://)", for: .normal)
        copyBtn.titleLabel?.font = UIFont.systemFont(ofSize: 14.5, weight: .medium)
        copyBtn.backgroundColor = .secondarySystemGroupedBackground
        copyBtn.layer.cornerRadius = 12.0
        copyBtn.heightAnchor.constraint(equalToConstant: 42.0).isActive = true
        copyBtn.addTarget(self, action: #selector(self.copyCodeTapped), for: .touchUpInside)
        self.stackView.addArrangedSubview(copyBtn)

        if self.isEditingExisting {
            let delBtn = UIButton(type: .system)
            delBtn.translatesAutoresizingMaskIntoConstraints = false
            delBtn.setTitle("Удалить эту тему", for: .normal)
            delBtn.setTitleColor(.systemRed, for: .normal)
            delBtn.titleLabel?.font = UIFont.systemFont(ofSize: 14.5, weight: .semibold)
            delBtn.backgroundColor = .secondarySystemGroupedBackground
            delBtn.layer.cornerRadius = 12.0
            delBtn.heightAnchor.constraint(equalToConstant: 42.0).isActive = true
            delBtn.addTarget(self, action: #selector(self.deleteThemeTapped), for: .touchUpInside)
            self.stackView.addArrangedSubview(delBtn)
        }
    }

    private func rebuildStopChips() {
        for sub in self.stopsRow.arrangedSubviews {
            self.stopsRow.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
        for (idx, rgb) in self.draft.outgoingStopsRGB.enumerated() {
            let btn = UIButton(type: .system)
            btn.tag = idx
            btn.backgroundColor = mtRgbColor(rgb)
            btn.layer.cornerRadius = 12.0
            btn.layer.borderWidth = 1.0
            btn.layer.borderColor = UIColor(white: 1.0, alpha: 0.28).cgColor
            btn.titleLabel?.numberOfLines = 2
            btn.titleLabel?.textAlignment = .center
            btn.titleLabel?.font = UIFont.monospacedSystemFont(ofSize: 11.0, weight: .semibold)
            btn.setTitle("Цвет \(idx + 1)\n\(mtHexLabel(rgb))", for: .normal)
            btn.setTitleColor(Self.contrastTextColor(for: rgb), for: .normal)
            btn.addTarget(self, action: #selector(self.stopChipTapped(_:)), for: .touchUpInside)
            self.stopsRow.addArrangedSubview(btn)
        }
        self.addStopButton.isEnabled = self.draft.outgoingStopsRGB.count < 4
        self.addStopButton.alpha = self.addStopButton.isEnabled ? 1.0 : 0.45
        self.removeStopButton.isEnabled = self.draft.outgoingStopsRGB.count > 2
        self.removeStopButton.alpha = self.removeStopButton.isEnabled ? 1.0 : 0.45
    }

    private static func contrastTextColor(for rgb: UInt32) -> UIColor {
        let r = Double((rgb >> 16) & 0xFF) / 255.0
        let g = Double((rgb >> 8) & 0xFF) / 255.0
        let b = Double(rgb & 0xFF) / 255.0
        let luma = 0.299 * r + 0.587 * g + 0.114 * b
        return luma > 0.62 ? mtRgbColor(0x121317) : .white
    }

    private func refreshPreviewAndControls() {
        let targetsWallpaper = (self.targetControl.selectedSegmentIndex != 2)
        if targetsWallpaper,
           let meshCG = MTChatAestheticsCore.renderMeshWallpaperCGImage(
               stopsRGB: self.draft.outgoingStopsRGB,
               angleDegrees: self.draft.angleDegrees,
               width: 140,
               height: 110
           ) {
            self.previewBgImageView.contentMode = .scaleToFill
            self.previewBgImageView.image = UIImage(cgImage: meshCG)
            self.previewBgImageView.alpha = 1.0
        } else if !targetsWallpaper {
            self.previewBgImageView.image = nil
        }

        let alpha = (self.bubbleMode == .glass) ? self.draft.glassAlpha : 1.0
        if let cg = MTChatAestheticsCore.renderCustomGradientCGImage(
            stopsRGB: self.draft.outgoingStopsRGB,
            angleDegrees: self.draft.angleDegrees,
            alpha: alpha,
            sheenStrength: self.draft.sheenStrength,
            side: 128
        ) {
            let img = UIImage(cgImage: cg)
            self.previewOutgoingBubble1.image = img
            self.previewOutgoingBubble2.image = img
        }
        if let barCG = MTChatAestheticsCore.renderCustomGradientCGImage(
            stopsRGB: self.draft.outgoingStopsRGB,
            angleDegrees: 0.0,
            alpha: 1.0,
            sheenStrength: 0.0,
            side: 96
        ) {
            self.gradientBarView.image = UIImage(cgImage: barCG)
        }

        let inAlpha: CGFloat = (self.bubbleMode == .glass) ? 0.66 : 0.94
        self.previewIncomingBubble.backgroundColor = mtRgbColor(self.draft.incomingDarkRGB, alpha: inAlpha)
        self.previewIncomingLabel.textColor = Self.contrastTextColor(for: self.draft.incomingDarkRGB)

        let midSample = self.draft.outgoingStopsRGB[self.draft.outgoingStopsRGB.count / 2]
        let safeOutTextRGB = MTChatAestheticsCore.readableTextRGB(over: midSample, preferred: self.draft.outgoingTextRGB)
        let outTextColor = mtRgbColor(safeOutTextRGB)
        self.previewOutgoingLabel1.textColor = outTextColor
        self.previewOutgoingLabel2.textColor = outTextColor

        self.angleValueLabel.text = "Угол градиента: \(Int(self.draft.angleDegrees.rounded()))°"
        self.glassAlphaLabel.text = "Прозрачность матового стекла: \(Int((self.draft.glassAlpha * 100.0).rounded()))%"
        self.glassAlphaSlider.isEnabled = (self.bubbleMode == .glass)
        self.glassAlphaSlider.alpha = (self.bubbleMode == .glass) ? 1.0 : 0.45
        self.sheenLabel.text = "Мягкий световой блик: \(Int((self.draft.sheenStrength * 1000.0).rounded()))"

        self.incomingColorBtn.backgroundColor = mtRgbColor(self.draft.incomingDarkRGB)
        self.incomingColorBtn.setTitleColor(Self.contrastTextColor(for: self.draft.incomingDarkRGB), for: .normal)
        self.incomingColorBtn.setTitle("Входящие\n\(mtHexLabel(self.draft.incomingDarkRGB))", for: .normal)

        self.textColorBtn.backgroundColor = mtRgbColor(self.draft.outgoingTextRGB)
        self.textColorBtn.setTitleColor(Self.contrastTextColor(for: self.draft.outgoingTextRGB), for: .normal)
        self.textColorBtn.setTitle("Текст\n\(mtHexLabel(self.draft.outgoingTextRGB))", for: .normal)

        self.accentColorBtn.backgroundColor = mtRgbColor(self.draft.accentRGB)
        self.accentColorBtn.setTitleColor(Self.contrastTextColor(for: self.draft.accentRGB), for: .normal)
        self.accentColorBtn.setTitle("Акцент\n\(mtHexLabel(self.draft.accentRGB))", for: .normal)
    }

    private func presentColorPicker(for target: ColorPickTarget, initialRGB: UInt32) {
        self.activeColorTarget = target
        let picker = UIColorPickerViewController()
        picker.delegate = self
        picker.supportsAlpha = false
        picker.selectedColor = mtRgbColor(initialRGB)
        self.present(picker, animated: true)
    }

    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        self.applyPickedColor(color)
    }

    private func applyPickedColor(_ color: UIColor) {
        guard let target = self.activeColorTarget else {
            return
        }
        let rgb = mtColorToRgb24(color)
        switch target {
        case let .stop(idx):
            guard idx >= 0, idx < self.draft.outgoingStopsRGB.count else { return }
            self.draft.outgoingStopsRGB[idx] = rgb
            let midRGB = self.draft.outgoingStopsRGB[self.draft.outgoingStopsRGB.count / 2]
            self.draft.outgoingTextRGB = MTChatAestheticsCore.readableTextRGB(over: midRGB, preferred: self.draft.outgoingTextRGB)
            self.rebuildStopChips()
        case .incomingDark:
            self.draft.incomingDarkRGB = rgb
        case .outgoingText:
            self.draft.outgoingTextRGB = rgb
        case .accent:
            self.draft.accentRGB = rgb
        }
        self.refreshPreviewAndControls()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    @objc private func nameChanged() {
        self.draft.title = self.nameField.text ?? ""
    }

    @objc private func stopChipTapped(_ sender: UIButton) {
        let idx = sender.tag
        guard idx >= 0, idx < self.draft.outgoingStopsRGB.count else { return }
        self.presentColorPicker(for: .stop(idx), initialRGB: self.draft.outgoingStopsRGB[idx])
    }

    @objc private func addStopTapped() {
        guard self.draft.outgoingStopsRGB.count < 4 else { return }
        let nextColor: UInt32 = (self.draft.outgoingStopsRGB.count == 2) ? 0xD85098 : 0xF59E0B
        self.draft.outgoingStopsRGB.append(nextColor)
        self.rebuildStopChips()
        self.refreshPreviewAndControls()
    }

    @objc private func removeStopTapped() {
        guard self.draft.outgoingStopsRGB.count > 2 else { return }
        self.draft.outgoingStopsRGB.removeLast()
        self.rebuildStopChips()
        self.refreshPreviewAndControls()
    }

    @objc private func cycleBasePaletteTapped() {
        self.presetCursor = (self.presetCursor + 1) % Self.curatedBases.count
        let base = Self.curatedBases[self.presetCursor]
        self.draft.outgoingStopsRGB = base.stops
        self.draft.angleDegrees = base.angle
        self.draft.accentRGB = base.accent
        self.draft.incomingDarkRGB = base.incoming
        if !self.isEditingExisting {
            self.draft.title = base.title
            self.nameField.text = base.title
        }
        self.angleSlider.value = Float(base.angle)
        self.rebuildStopChips()
        self.refreshPreviewAndControls()
    }

    @objc private func angleSliderChanged() {
        self.draft.angleDegrees = Double(self.angleSlider.value)
        self.refreshPreviewAndControls()
    }

    @objc private func quickAngleTapped(_ sender: UIButton) {
        self.draft.angleDegrees = Double(sender.tag)
        self.angleSlider.value = Float(sender.tag)
        self.refreshPreviewAndControls()
    }

    @objc private func targetChanged() {
        self.refreshPreviewAndControls()
    }

    @objc private func modeChanged() {
        self.bubbleMode = (self.modeControl.selectedSegmentIndex == 1) ? .glass : .gradient
        self.refreshPreviewAndControls()
    }

    @objc private func glassAlphaChanged() {
        self.draft.glassAlpha = Double(self.glassAlphaSlider.value)
        self.refreshPreviewAndControls()
    }

    @objc private func sheenChanged() {
        self.draft.sheenStrength = Double(self.sheenSlider.value)
        self.refreshPreviewAndControls()
    }

    @objc private func pickIncomingColorTapped() {
        self.presentColorPicker(for: .incomingDark, initialRGB: self.draft.incomingDarkRGB)
    }

    @objc private func pickTextColorTapped() {
        self.presentColorPicker(for: .outgoingText, initialRGB: self.draft.outgoingTextRGB)
    }

    @objc private func pickAccentColorTapped() {
        self.presentColorPicker(for: .accent, initialRGB: self.draft.accentRGB)
    }

    @objc private func copyCodeTapped() {
        self.draft.title = (self.nameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let code = MTChatAestheticsCore.exportThemeCode(self.draft) {
            UIPasteboard.general.string = code
            mtPresentNativeToast(context: self.context, from: self.sourceController, text: "Код темы mt-theme:// скопирован")
        }
    }

    @objc private func deleteThemeTapped() {
        let idToDelete = self.draft.id
        let ctx = self.context
        let src = self.sourceController
        self.dismiss(animated: true) {
            MTChatAestheticsCore.deleteCustomTheme(id: idToDelete)
            MTThemeHooks.invalidate()
            mtPresentNativeToast(context: ctx, from: src, text: "Пользовательская тема удалена")
        }
    }

    @objc private func cancelTapped() {
        self.dismiss(animated: true)
    }

    @objc private func applyAsChatWallpaperTapped() {
        let specStr = MTChatAestheticsCore.formatWallpaperGradientSpec(
            stopsRGB: self.draft.outgoingStopsRGB,
            angleDegrees: self.draft.angleDegrees
        )
        let ctx = self.context
        let src = self.sourceController
        self.dismiss(animated: true) {
            MTAppearanceSettings.wallpaper4kEnabled.set(false)
            MTAppearanceSettings.wallpaperGradientSpec.set(specStr)
            MTChatAestheticsCore.notifyChanged()
            MTThemeHooks.invalidate()
            mtPresentNativeToast(context: ctx, from: src, text: "OKLCH-градиент установлен фоном чатов")
        }
    }

    @objc private func clearChatWallpaperGradientTapped() {
        let ctx = self.context
        let src = self.sourceController
        self.dismiss(animated: true) {
            MTAppearanceSettings.wallpaperGradientSpec.set("off")
            MTChatAestheticsCore.notifyChanged()
            MTThemeHooks.invalidate()
            mtPresentNativeToast(context: ctx, from: src, text: "Градиент фона чатов сброшен")
        }
    }

    @objc private func saveAndApplyTapped() {
        let targetIdx = self.targetControl.selectedSegmentIndex
        if targetIdx == 0 {
            self.applyAsChatWallpaperTapped()
            return
        }
        self.draft.title = (self.nameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if self.draft.title.isEmpty {
            self.draft.title = "Моя тема"
        }
        if self.draft.id.isEmpty || !self.draft.id.hasPrefix("custom_") {
            self.draft.id = "custom_\(UUID().uuidString.prefix(8).lowercased())"
        }
        let saved = self.draft
        let mode = self.bubbleMode
        let applyWallpaperToo = (targetIdx == 1)
        let wpSpec = MTChatAestheticsCore.formatWallpaperGradientSpec(
            stopsRGB: saved.outgoingStopsRGB,
            angleDegrees: saved.angleDegrees
        )
        let ctx = self.context
        let src = self.sourceController
        self.dismiss(animated: true) {
            MTChatAestheticsCore.upsertCustomTheme(saved)
            MTAppearanceSettings.aestheticsBubbleMode.set(mode.rawValue)
            MTAppearanceSettings.aestheticsStyle.set(saved.id)
            if applyWallpaperToo {
                MTAppearanceSettings.wallpaper4kEnabled.set(false)
                MTAppearanceSettings.wallpaperGradientSpec.set(wpSpec)
                MTChatAestheticsCore.notifyChanged()
            }
            MTThemeHooks.invalidate()
            let toastText = applyWallpaperToo
                ? "Mesh-градиент и тема «\(saved.title)» применены"
                : "Тема «\(saved.title)» применена"
            mtPresentNativeToast(context: ctx, from: src, text: toastText)
        }
    }
}

// MARK: - Personal Profile Colors (Full Palette Behind Avatar)

private final class MTPersonalProfileColorsViewController: UIViewController, UIColorPickerViewControllerDelegate {
    private enum PickSlot {
        case top
        case bottom
    }

    private let context: AccountContext
    private weak var sourceController: ViewController?
    private var topRGB: UInt32
    private var bottomRGB: UInt32
    private var isEnabled: Bool
    private var scope: String
    private var activeSlot: PickSlot?

    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    private let previewCard = UIView()
    private let previewGradView = UIImageView()
    private let previewNameLabel = UILabel()
    private let previewStatusLabel = UILabel()
    private let enableSwitch = UISwitch()
    private let scopeControl = UISegmentedControl(items: ["Только мой профиль", "Все профили"])
    private let topColorBtn = UIButton(type: .system)
    private let bottomColorBtn = UIButton(type: .system)

    init(context: AccountContext, sourceController: ViewController?) {
        self.context = context
        self.sourceController = sourceController
        self.isEnabled = MTAppearanceSettings.profilePersonalColorEnabled.value
        self.scope = MTAppearanceSettings.profilePersonalColorScope.value
        self.topRGB = MTChatAestheticsCore.parseHexRGB24(MTAppearanceSettings.profilePersonalColorTop.value) ?? 0x2979FF
        self.bottomRGB = MTChatAestheticsCore.parseHexRGB24(MTAppearanceSettings.profilePersonalColorBottom.value) ?? 0x5E35B1
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Персональные цвета"
        self.view.backgroundColor = .systemGroupedBackground
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Отмена", style: .plain, target: self, action: #selector(self.cancelTapped))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Применить", style: .done, target: self, action: #selector(self.applyTapped))
        self.setupUI()
        self.refreshPreview()
    }

    private func setupUI() {
        self.scrollView.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(self.scrollView)
        self.stackView.translatesAutoresizingMaskIntoConstraints = false
        self.stackView.axis = .vertical
        self.stackView.spacing = 14.0
        self.scrollView.addSubview(self.stackView)

        NSLayoutConstraint.activate([
            self.scrollView.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor),
            self.scrollView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.scrollView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.scrollView.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),

            self.stackView.topAnchor.constraint(equalTo: self.scrollView.contentLayoutGuide.topAnchor, constant: 16.0),
            self.stackView.leadingAnchor.constraint(equalTo: self.scrollView.frameLayoutGuide.leadingAnchor, constant: 16.0),
            self.stackView.trailingAnchor.constraint(equalTo: self.scrollView.frameLayoutGuide.trailingAnchor, constant: -16.0),
            self.stackView.bottomAnchor.constraint(equalTo: self.scrollView.contentLayoutGuide.bottomAnchor, constant: -28.0)
        ])

        self.previewCard.translatesAutoresizingMaskIntoConstraints = false
        self.previewCard.layer.cornerRadius = 22.0
        self.previewCard.clipsToBounds = true
        self.previewGradView.translatesAutoresizingMaskIntoConstraints = false
        self.previewGradView.contentMode = .scaleToFill
        self.previewCard.addSubview(self.previewGradView)

        let avatarCircle = UIView()
        avatarCircle.translatesAutoresizingMaskIntoConstraints = false
        avatarCircle.backgroundColor = UIColor(white: 1.0, alpha: 0.24)
        avatarCircle.layer.cornerRadius = 38.0
        avatarCircle.layer.borderWidth = 2.0
        avatarCircle.layer.borderColor = UIColor(white: 1.0, alpha: 0.45).cgColor
        self.previewCard.addSubview(avatarCircle)

        self.previewNameLabel.translatesAutoresizingMaskIntoConstraints = false
        self.previewNameLabel.text = "MediaTok Профиль"
        self.previewNameLabel.font = UIFont.systemFont(ofSize: 20.0, weight: .bold)
        self.previewNameLabel.textAlignment = .center
        self.previewCard.addSubview(self.previewNameLabel)

        self.previewStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        self.previewStatusLabel.text = "в сети"
        self.previewStatusLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .medium)
        self.previewStatusLabel.textAlignment = .center
        self.previewCard.addSubview(self.previewStatusLabel)

        NSLayoutConstraint.activate([
            self.previewCard.heightAnchor.constraint(equalToConstant: 190.0),
            self.previewGradView.topAnchor.constraint(equalTo: self.previewCard.topAnchor),
            self.previewGradView.bottomAnchor.constraint(equalTo: self.previewCard.bottomAnchor),
            self.previewGradView.leadingAnchor.constraint(equalTo: self.previewCard.leadingAnchor),
            self.previewGradView.trailingAnchor.constraint(equalTo: self.previewCard.trailingAnchor),

            avatarCircle.centerXAnchor.constraint(equalTo: self.previewCard.centerXAnchor),
            avatarCircle.topAnchor.constraint(equalTo: self.previewCard.topAnchor, constant: 24.0),
            avatarCircle.widthAnchor.constraint(equalToConstant: 76.0),
            avatarCircle.heightAnchor.constraint(equalToConstant: 76.0),

            self.previewNameLabel.topAnchor.constraint(equalTo: avatarCircle.bottomAnchor, constant: 12.0),
            self.previewNameLabel.leadingAnchor.constraint(equalTo: self.previewCard.leadingAnchor, constant: 16.0),
            self.previewNameLabel.trailingAnchor.constraint(equalTo: self.previewCard.trailingAnchor, constant: -16.0),

            self.previewStatusLabel.topAnchor.constraint(equalTo: self.previewNameLabel.bottomAnchor, constant: 3.0),
            self.previewStatusLabel.leadingAnchor.constraint(equalTo: self.previewCard.leadingAnchor, constant: 16.0),
            self.previewStatusLabel.trailingAnchor.constraint(equalTo: self.previewCard.trailingAnchor, constant: -16.0)
        ])
        self.stackView.addArrangedSubview(self.previewCard)

        let settingsCard = UIView()
        settingsCard.translatesAutoresizingMaskIntoConstraints = false
        settingsCard.backgroundColor = .secondarySystemGroupedBackground
        settingsCard.layer.cornerRadius = 16.0

        let enableRow = UIStackView()
        enableRow.translatesAutoresizingMaskIntoConstraints = false
        enableRow.axis = .horizontal
        enableRow.alignment = .center
        let enableLbl = UILabel()
        enableLbl.text = "Свой градиент за авой"
        enableLbl.font = UIFont.systemFont(ofSize: 16.0, weight: .medium)
        self.enableSwitch.isOn = self.isEnabled
        self.enableSwitch.addTarget(self, action: #selector(self.enableSwitchChanged), for: .valueChanged)
        enableRow.addArrangedSubview(enableLbl)
        enableRow.addArrangedSubview(self.enableSwitch)

        self.scopeControl.translatesAutoresizingMaskIntoConstraints = false
        self.scopeControl.selectedSegmentIndex = (self.scope == "all") ? 1 : 0
        self.scopeControl.addTarget(self, action: #selector(self.scopeChanged), for: .valueChanged)

        self.styleColorButton(self.topColorBtn, action: #selector(self.pickTopTapped))
        self.styleColorButton(self.bottomColorBtn, action: #selector(self.pickBottomTapped))
        let colorRow = UIStackView(arrangedSubviews: [self.topColorBtn, self.bottomColorBtn])
        colorRow.translatesAutoresizingMaskIntoConstraints = false
        colorRow.axis = .horizontal
        colorRow.spacing = 10.0
        colorRow.distribution = .fillEqually

        let presetTitle = UILabel()
        presetTitle.text = "БЫСТРЫЕ ПАЛИТРЫ"
        presetTitle.font = UIFont.systemFont(ofSize: 12.0, weight: .semibold)
        presetTitle.textColor = .secondaryLabel

        let presets: [(String, UInt32, UInt32)] = [
            ("Сапфир", 0x2979FF, 0x5E35B1),
            ("Сакура", 0xD946EF, 0x6366F1),
            ("Изумруд", 0x0D9488, 0x1D4ED8),
            ("Графит", 0x2A2D38, 0x121317)
        ]
        let presetRow = UIStackView()
        presetRow.translatesAutoresizingMaskIntoConstraints = false
        presetRow.axis = .horizontal
        presetRow.spacing = 8.0
        presetRow.distribution = .fillEqually
        for (idx, p) in presets.enumerated() {
            let b = UIButton(type: .system)
            b.tag = idx
            b.setTitle(p.0, for: .normal)
            b.setTitleColor(.white, for: .normal)
            b.backgroundColor = mtRgbColor(p.1)
            b.layer.cornerRadius = 10.0
            b.titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
            b.addTarget(self, action: #selector(self.presetTapped(_:)), for: .touchUpInside)
            presetRow.addArrangedSubview(b)
        }

        let inner = UIStackView(arrangedSubviews: [enableRow, self.scopeControl, colorRow, presetTitle, presetRow])
        inner.translatesAutoresizingMaskIntoConstraints = false
        inner.axis = .vertical
        inner.spacing = 12.0
        settingsCard.addSubview(inner)

        NSLayoutConstraint.activate([
            colorRow.heightAnchor.constraint(equalToConstant: 56.0),
            presetRow.heightAnchor.constraint(equalToConstant: 36.0),
            inner.topAnchor.constraint(equalTo: settingsCard.topAnchor, constant: 14.0),
            inner.leadingAnchor.constraint(equalTo: settingsCard.leadingAnchor, constant: 14.0),
            inner.trailingAnchor.constraint(equalTo: settingsCard.trailingAnchor, constant: -14.0),
            inner.bottomAnchor.constraint(equalTo: settingsCard.bottomAnchor, constant: -14.0)
        ])
        self.stackView.addArrangedSubview(settingsCard)

        let applyBtn = UIButton(type: .system)
        applyBtn.translatesAutoresizingMaskIntoConstraints = false
        applyBtn.setTitle("Применить персональные цвета", for: .normal)
        applyBtn.setTitleColor(.white, for: .normal)
        applyBtn.backgroundColor = mtRgbColor(0x121317)
        applyBtn.layer.cornerRadius = 14.0
        applyBtn.titleLabel?.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        applyBtn.heightAnchor.constraint(equalToConstant: 48.0).isActive = true
        applyBtn.addTarget(self, action: #selector(self.applyTapped), for: .touchUpInside)
        self.stackView.addArrangedSubview(applyBtn)
    }

    private func styleColorButton(_ btn: UIButton, action: Selector) {
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.layer.cornerRadius = 12.0
        btn.layer.borderWidth = 1.0
        btn.layer.borderColor = UIColor.separator.cgColor
        btn.titleLabel?.numberOfLines = 2
        btn.titleLabel?.textAlignment = .center
        btn.titleLabel?.font = UIFont.monospacedSystemFont(ofSize: 12.0, weight: .semibold)
        btn.addTarget(self, action: action, for: .touchUpInside)
    }

    private func refreshPreview() {
        if let cg = MTChatAestheticsCore.renderCustomGradientCGImage(
            stopsRGB: [self.topRGB, self.bottomRGB],
            angleDegrees: 90.0,
            alpha: 1.0,
            sheenStrength: 0.0,
            width: 160,
            height: 200
        ) {
            self.previewGradView.image = UIImage(cgImage: cg)
        }
        let txtRGB = MTChatAestheticsCore.readableTextRGB(over: self.topRGB, preferred: 0xFFFFFF)
        let txtColor = mtRgbColor(txtRGB)
        self.previewNameLabel.textColor = txtColor
        self.previewStatusLabel.textColor = txtColor.withAlphaComponent(0.76)

        self.topColorBtn.backgroundColor = mtRgbColor(self.topRGB)
        self.topColorBtn.setTitleColor(mtRgbColor(MTChatAestheticsCore.readableTextRGB(over: self.topRGB)), for: .normal)
        self.topColorBtn.setTitle("Верх (за авой)\n\(mtHexLabel(self.topRGB))", for: .normal)

        self.bottomColorBtn.backgroundColor = mtRgbColor(self.bottomRGB)
        self.bottomColorBtn.setTitleColor(mtRgbColor(MTChatAestheticsCore.readableTextRGB(over: self.bottomRGB)), for: .normal)
        self.bottomColorBtn.setTitle("Низ (переход)\n\(mtHexLabel(self.bottomRGB))", for: .normal)
    }

    @objc private func enableSwitchChanged() {
        self.isEnabled = self.enableSwitch.isOn
    }

    @objc private func scopeChanged() {
        self.scope = (self.scopeControl.selectedSegmentIndex == 1) ? "all" : "my"
    }

    @objc private func pickTopTapped() {
        self.activeSlot = .top
        self.isEnabled = true
        self.enableSwitch.isOn = true
        let picker = UIColorPickerViewController()
        picker.delegate = self
        picker.supportsAlpha = false
        picker.selectedColor = mtRgbColor(self.topRGB)
        self.present(picker, animated: true)
    }

    @objc private func pickBottomTapped() {
        self.activeSlot = .bottom
        self.isEnabled = true
        self.enableSwitch.isOn = true
        let picker = UIColorPickerViewController()
        picker.delegate = self
        picker.supportsAlpha = false
        picker.selectedColor = mtRgbColor(self.bottomRGB)
        self.present(picker, animated: true)
    }

    @objc private func presetTapped(_ sender: UIButton) {
        let presets: [(UInt32, UInt32)] = [
            (0x2979FF, 0x5E35B1),
            (0xD946EF, 0x6366F1),
            (0x0D9488, 0x1D4ED8),
            (0x2A2D38, 0x121317)
        ]
        guard sender.tag >= 0, sender.tag < presets.count else { return }
        self.topRGB = presets[sender.tag].0
        self.bottomRGB = presets[sender.tag].1
        self.isEnabled = true
        self.enableSwitch.isOn = true
        self.refreshPreview()
    }

    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        let rgb = mtColorToRgb24(color)
        if self.activeSlot == .top {
            self.topRGB = rgb
        } else if self.activeSlot == .bottom {
            self.bottomRGB = rgb
        }
        self.refreshPreview()
    }

    @objc private func cancelTapped() {
        self.dismiss(animated: true)
    }

    @objc private func applyTapped() {
        let enabled = self.isEnabled
        let scope = self.scope
        let topHex = String(format: "%06X", self.topRGB & 0xFFFFFF)
        let bottomHex = String(format: "%06X", self.bottomRGB & 0xFFFFFF)
        let ctx = self.context
        let src = self.sourceController
        self.dismiss(animated: true) {
            MTAppearanceSettings.profilePersonalColorTop.set(topHex)
            MTAppearanceSettings.profilePersonalColorBottom.set(bottomHex)
            MTAppearanceSettings.profilePersonalColorScope.set(scope)
            MTAppearanceSettings.profilePersonalColorEnabled.set(enabled)
            MTThemeHooks.invalidate()
            let msg = enabled ? "Персональные цвета применены" : "Персональные цвета отключены"
            mtPresentNativeToast(context: ctx, from: src, text: msg)
        }
    }
}

// MARK: - Pickers (Photos + Files -> Crop Editor)

private final class MTPhoto4kPickerCoordinator: NSObject, PHPickerViewControllerDelegate {
    private let token: UUID
    private let peerIdInt64: Int64?

    init(token: UUID, peerIdInt64: Int64?) {
        self.token = token
        self.peerIdInt64 = peerIdInt64
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        let token = self.token
        let peerIdInt64 = self.peerIdInt64
        guard let provider = results.first?.itemProvider else {
            MTChatAestheticsStudio.cancelPick(token: token)
            return
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                if let url, let data = try? Data(contentsOf: url), !data.isEmpty {
                    MTChatAestheticsStudio.handlePickedImageData(data, token: token, peerIdInt64: peerIdInt64)
                    return
                }
                Self.fallbackLoadDataRepresentation(provider: provider, token: token, peerIdInt64: peerIdInt64)
            }
        } else {
            Self.fallbackLoadUIImage(provider: provider, token: token, peerIdInt64: peerIdInt64)
        }
    }

    private static func fallbackLoadDataRepresentation(provider: NSItemProvider, token: UUID, peerIdInt64: Int64?) {
        let concreteTypeId = provider.registeredTypeIdentifiers.first(where: { id in
            if let ut = UTType(id) {
                return ut.conforms(to: .image)
            }
            return false
        }) ?? UTType.image.identifier
        provider.loadDataRepresentation(forTypeIdentifier: concreteTypeId) { data, _ in
            if let data, !data.isEmpty {
                MTChatAestheticsStudio.handlePickedImageData(data, token: token, peerIdInt64: peerIdInt64)
                return
            }
            Self.fallbackLoadUIImage(provider: provider, token: token, peerIdInt64: peerIdInt64)
        }
    }

    private static func fallbackLoadUIImage(provider: NSItemProvider, token: UUID, peerIdInt64: Int64?) {
        guard provider.canLoadObject(ofClass: UIImage.self) else {
            DispatchQueue.main.async {
                MTChatAestheticsStudio.handlePickedImageData(nil, token: token, peerIdInt64: peerIdInt64)
            }
            return
        }
        provider.loadObject(ofClass: UIImage.self) { object, _ in
            let encoded = (object as? UIImage)?.jpegData(compressionQuality: 0.98)
            MTChatAestheticsStudio.handlePickedImageData(encoded, token: token, peerIdInt64: peerIdInt64)
        }
    }
}

private final class MTDocument4kPickerCoordinator: NSObject, UIDocumentPickerDelegate {
    private let token: UUID
    private let peerIdInt64: Int64?

    init(token: UUID, peerIdInt64: Int64?) {
        self.token = token
        self.peerIdInt64 = peerIdInt64
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let token = self.token
        let peerIdInt64 = self.peerIdInt64
        guard let url = urls.first else {
            MTChatAestheticsStudio.cancelPick(token: token)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let scoped = url.startAccessingSecurityScopedResource()
            let data = try? Data(contentsOf: url)
            if scoped {
                url.stopAccessingSecurityScopedResource()
            }
            try? FileManager.default.removeItem(at: url)
            MTChatAestheticsStudio.handlePickedImageData(data, token: token, peerIdInt64: peerIdInt64)
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        MTChatAestheticsStudio.cancelPick(token: self.token)
    }
}
