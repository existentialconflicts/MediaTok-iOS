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
import ContextUI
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
}

public enum MTChatAestheticsStudio {
    static let studioTab = MTMenuTabID("appearance.appleGoogleStudio")

    private static let runtime = MTStudioLockBox(MTStudioRuntimeState())

    public static func register() {
        var isFirstEmission = true
        let disp = (combineLatest(
            MTAppearanceSettings.wallpaper4kEnabled.signal,
            MTAppearanceSettings.wallpaper4kTilt.signal,
            MTAppearanceSettings.wallpaper4kSoftDim.signal
        )
        |> deliverOnMainQueue).start(next: { _, _, _ in
            if isFirstEmission {
                isFirstEmission = false
                return
            }
            MTChatAestheticsCore.notifyChanged()
        })
        runtime.withLock { state in
            state.settingsDisposable?.dispose()
            state.settingsDisposable = disp
        }

        MTChatScreenHooks.willSendText.register({ request, _ in
            return MTChatAestheticsStudio.interceptChatCommand(request)
        }, order: 42)

        MTPeerInfoHooks.menuItems.register({ info in
            guard !info.isSettings else {
                return []
            }
            let targetPeerId = (info.chatPeer ?? info.peer).id
            let hasCustom = MTChatAestheticsCore.hasPeerWallpaper(peerIdInt64: targetPeerId.toInt64())
            let itemTitle = hasCustom ? "4K-обои этого чата (установлены)" : "4K-обои для этого чата"
            let context = info.context
            let sourceVC = info.controller
            let item = ContextMenuActionItem(
                text: itemTitle,
                icon: { theme in
                    return UIImage(systemName: "photo.on.rectangle.angled")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                },
                action: { [weak sourceVC] _, dismissWithResult in
                    dismissWithResult(.default)
                    DispatchQueue.main.async {
                        MTChatAestheticsStudio.presentPeerWallpaperSheet(
                            context: context,
                            peerId: targetPeerId,
                            from: sourceVC
                        )
                    }
                }
            )
            return [.action(item)]
        }, order: 88)
    }

    // MARK: - Summary Labels & Swatches

    public static var activeSummaryLabel: String {
        let spec = MTChatAestheticsCore.activeStyle
        if spec.id != "off" {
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
        if MTChatAestheticsCore.isGlobalWallpaperActive {
            return "4K"
        }
        return "Стандарт"
    }

    static func styleSwatchImage(styleId: String, borderColor: UIColor) -> UIImage? {
        let key = "\(styleId)_\(borderColor.argb)"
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

    private static func interceptChatCommand(_ request: MTComposedTextRequest) -> Bool {
        let raw = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.hasPrefix(".") else {
            return false
        }
        let lower = raw.lowercased()
        guard lower == ".4k" || lower == ".style" || lower == ".wallpaper4k" else {
            return false
        }
        request.replace(ChatTextInputState())
        let peerId = request.chatLocation.peerId
        let context = request.context
        DispatchQueue.main.async {
            if let peerId {
                presentPeerWallpaperSheet(context: context, peerId: peerId, includeStudioLink: true)
            } else {
                presentStudio(context: context)
            }
        }
        return true
    }

    // MARK: - Per-Chat & Global 4K Pickers (Photos + Files)

    public static func presentPeerWallpaperSheet(
        context: AccountContext,
        peerId: EnginePeer.Id,
        from controller: ViewController? = nil,
        includeStudioLink: Bool = true
    ) {
        let pid = peerId.toInt64()
        var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = [
            ("Выбрать 4K-обои чата из Фото", false, { [weak controller] in
                pickFromPhotos(context: context, peerIdInt64: pid, from: controller)
            }),
            ("Выбрать оригинал из Файлов iPhone", false, { [weak controller] in
                pickFromFiles(context: context, peerIdInt64: pid, from: controller)
            })
        ]
        if includeStudioLink {
            buttons.append(("Открыть студию стилей Apple / Google", false, { [weak controller] in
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
            title: "Индивидуальные 4K-обои для этого чата (без сжатия Telegram)",
            buttons: buttons
        )
    }

    public static func pickGlobalFromPhotos(menuContext: MTMenuContext) {
        pickFromPhotos(context: menuContext.context, peerIdInt64: nil, from: nil)
    }

    public static func pickGlobalFromFiles(menuContext: MTMenuContext) {
        pickFromFiles(context: menuContext.context, peerIdInt64: nil, from: nil)
    }

    private static func registerPendingPick(
        context: AccountContext,
        peerIdInt64: Int64?,
        sourceController: ViewController?,
        coordinatorBuilder: (UUID, Int64?) -> NSObject
    ) -> NSObject {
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
        } as! MTPhoto4kPickerCoordinator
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
        } as! MTDocument4kPickerCoordinator
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.image], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = coordinator
        host.present(picker, animated: true)
    }

    fileprivate static func handlePickedImageData(_ data: Data?, token: UUID, peerIdInt64: Int64?) {
        guard let data, !data.isEmpty else {
            completePickOnMain(token: token, dims: nil, emptyData: true)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let dims: (width: Int, height: Int)?
            if let peerIdInt64 {
                dims = MTChatAestheticsCore.savePeerWallpaper4k(imageData: data, peerIdInt64: peerIdInt64)
            } else {
                dims = MTChatAestheticsCore.saveGlobalWallpaper4k(imageData: data)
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
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                if let data, !data.isEmpty {
                    MTChatAestheticsStudio.handlePickedImageData(data, token: token, peerIdInt64: peerIdInt64)
                    return
                }
                Self.fallbackLoadUIImage(provider: provider, token: token, peerIdInt64: peerIdInt64)
            }
        } else {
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
