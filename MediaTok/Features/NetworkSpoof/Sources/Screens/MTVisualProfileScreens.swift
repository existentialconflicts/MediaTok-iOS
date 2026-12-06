import Foundation
import UIKit
import CoreText
import ObjectiveC
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers
import ImageIO
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ChatListUI
import ContextUI
import AppBundle
import MTCore
import MTHooks
import MTSettingsUI

private let mtVisualMaxAvatarDimension: Int = 3840

private final class MTVisualPhotoPickerBox: NSObject, PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    static var associatedKey: UInt8 = 0
    private let completion: (Data, Data?, Int, Int) -> Void

    init(completion: @escaping (Data, Data?, Int, Int) -> Void) {
        self.completion = completion
        super.init()
    }

    private func finish(_ picker: PHPickerViewController? = nil) {
        if let picker {
            objc_setAssociatedObject(picker, &MTVisualPhotoPickerBox.associatedKey, nil, .OBJC_ASSOCIATION_ASSIGN)
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else {
            self.finish(picker)
            return
        }
        let completion = self.completion
        if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
            provider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { url, _ in
                guard let url else {
                    DispatchQueue.main.async { self.finish(picker) }
                    return
                }
                let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                guard fileSize > 0, fileSize <= 25 * 1024 * 1024,
                      let videoData = try? Data(contentsOf: url),
                      !videoData.isEmpty else {
                    DispatchQueue.main.async {
                        self.finish(picker)
                    }
                    return
                }
                let encodedCover = mtVisualExtractVideoCover4k(from: url)
                DispatchQueue.main.async {
                    if let (coverData, width, height) = encodedCover {
                        completion(coverData, videoData, width, height)
                    }
                    self.finish(picker)
                }
            }
            return
        }
        guard provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) else {
            self.finish(picker)
            return
        }
        provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
            guard let url else {
                DispatchQueue.main.async {
                    self.finish(picker)
                }
                return
            }
            let encoded = mtVisualEncode4kAvatar(from: url)
            DispatchQueue.main.async {
                if let (data, width, height) = encoded {
                    completion(data, nil, width, height)
                }
                self.finish(picker)
            }
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        self.finish(presentationController.presentedViewController as? PHPickerViewController)
    }
}

private func mtVisualExtractVideoCover4k(from url: URL) -> (Data, Int, Int)? {
    let asset = AVURLAsset(url: url)
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: CGFloat(mtVisualMaxAvatarDimension), height: CGFloat(mtVisualMaxAvatarDimension))
    guard let cgImage = (try? generator.copyCGImage(at: .zero, actualTime: nil))
            ?? (try? generator.copyCGImage(at: CMTime(seconds: 0.1, preferredTimescale: 600), actualTime: nil)) else {
        return nil
    }
    let hasAlpha: Bool
    switch cgImage.alphaInfo {
    case .none, .noneSkipFirst, .noneSkipLast:
        hasAlpha = false
    default:
        hasAlpha = true
    }
    let mutableData = NSMutableData()
    let targetType: CFString = (hasAlpha ? UTType.png.identifier : UTType.jpeg.identifier) as CFString
    guard let destination = CGImageDestinationCreateWithData(mutableData, targetType, 1, nil) else {
        return nil
    }
    if hasAlpha {
        CGImageDestinationAddImage(destination, cgImage, nil)
    } else {
        let destOptions: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.94
        ]
        CGImageDestinationAddImage(destination, cgImage, destOptions as CFDictionary)
    }
    guard CGImageDestinationFinalize(destination) else {
        return nil
    }
    return (mutableData as Data, cgImage.width, cgImage.height)
}

private func mtVisualEncode4kAvatar(from url: URL) -> (Data, Int, Int)? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
        return nil
    }
    let thumbOptions: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: mtVisualMaxAvatarDimension
    ]
    guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
        return nil
    }
    let hasAlpha: Bool
    switch cgImage.alphaInfo {
    case .none, .noneSkipFirst, .noneSkipLast:
        hasAlpha = false
    default:
        hasAlpha = true
    }
    let mutableData = NSMutableData()
    let targetType: CFString = (hasAlpha ? UTType.png.identifier : UTType.jpeg.identifier) as CFString
    guard let destination = CGImageDestinationCreateWithData(mutableData, targetType, 1, nil) else {
        return nil
    }
    if hasAlpha {
        CGImageDestinationAddImage(destination, cgImage, nil)
    } else {
        let destOptions: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.94
        ]
        CGImageDestinationAddImage(destination, cgImage, destOptions as CFDictionary)
    }
    guard CGImageDestinationFinalize(destination) else {
        return nil
    }
    return (mutableData as Data, cgImage.width, cgImage.height)
}

private final class MTVisualDocumentPickerBox: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
    static var associatedKey: UInt8 = 0
    private let completion: (Data, Data?, Int, Int) -> Void

    init(completion: @escaping (Data, Data?, Int, Int) -> Void) {
        self.completion = completion
        super.init()
    }

    private func finish(_ picker: UIDocumentPickerViewController? = nil) {
        if let picker {
            objc_setAssociatedObject(picker, &MTVisualDocumentPickerBox.associatedKey, nil, .OBJC_ASSOCIATION_ASSIGN)
        }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else {
            self.finish(controller)
            return
        }
        let completion = self.completion
        let accessed = url.startAccessingSecurityScopedResource()
        DispatchQueue.global(qos: .userInitiated).async {
            defer {
                if accessed {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            let ext = url.pathExtension.lowercased()
            let isVideo = ["mp4", "mov", "m4v"].contains(ext)
            if isVideo {
                let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                if fileSize > 0, fileSize <= 25 * 1024 * 1024,
                   let videoData = try? Data(contentsOf: url), !videoData.isEmpty,
                   let (coverData, width, height) = mtVisualExtractVideoCover4k(from: url) {
                    DispatchQueue.main.async {
                        completion(coverData, videoData, width, height)
                    }
                }
            } else if let (data, width, height) = mtVisualEncode4kAvatar(from: url) {
                DispatchQueue.main.async {
                    completion(data, nil, width, height)
                }
            }
            DispatchQueue.main.async {
                self.finish(controller)
            }
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        self.finish(controller)
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        self.finish(presentationController.presentedViewController as? UIDocumentPickerViewController)
    }
}

private final class MTVisualSquareCropViewController: UIViewController, UIScrollViewDelegate {
    private let image: UIImage
    private let onComplete: (UIImage) -> Void
    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let overlayMaskLayer = CAShapeLayer()
    private let overlayBorderLayer = CAShapeLayer()
    private let overlayView = UIView()
    private let cancelButton = UIButton(type: .system)
    private let doneButton = UIButton(type: .system)
    private let titleLabel = UILabel()
    private var didConfigureInitialZoom = false
    private var cropRect: CGRect = .zero

    init(image: UIImage, onComplete: @escaping (UIImage) -> Void) {
        self.image = image
        self.onComplete = onComplete
        super.init(nibName: nil, bundle: nil)
        self.modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .black

        self.scrollView.delegate = self
        self.scrollView.showsVerticalScrollIndicator = false
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.bouncesZoom = true
        self.scrollView.alwaysBounceVertical = true
        self.scrollView.alwaysBounceHorizontal = true
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.view.addSubview(self.scrollView)

        self.imageView.image = self.image
        self.imageView.frame = CGRect(origin: .zero, size: self.image.size)
        self.scrollView.addSubview(self.imageView)
        self.scrollView.contentSize = self.image.size

        self.overlayView.isUserInteractionEnabled = false
        self.overlayMaskLayer.fillRule = .evenOdd
        self.overlayMaskLayer.fillColor = UIColor.black.withAlphaComponent(0.62).cgColor
        self.overlayView.layer.addSublayer(self.overlayMaskLayer)

        self.overlayBorderLayer.fillColor = UIColor.clear.cgColor
        self.overlayBorderLayer.strokeColor = UIColor.white.withAlphaComponent(0.85).cgColor
        self.overlayBorderLayer.lineWidth = 1.5
        self.overlayView.layer.addSublayer(self.overlayBorderLayer)
        self.view.addSubview(self.overlayView)

        self.titleLabel.text = "Кадрирование аватара"
        self.titleLabel.textColor = .white
        self.titleLabel.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        self.titleLabel.textAlignment = .center
        self.view.addSubview(self.titleLabel)

        self.cancelButton.setTitle("Отмена", for: .normal)
        self.cancelButton.setTitleColor(.white, for: .normal)
        self.cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 16.0, weight: .regular)
        self.cancelButton.addTarget(self, action: #selector(self.cancelTapped), for: .touchUpInside)
        self.view.addSubview(self.cancelButton)

        self.doneButton.setTitle("Готово", for: .normal)
        self.doneButton.setTitleColor(UIColor(red: 0.25, green: 0.62, blue: 1.0, alpha: 1.0), for: .normal)
        self.doneButton.titleLabel?.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        self.doneButton.addTarget(self, action: #selector(self.doneTapped), for: .touchUpInside)
        self.view.addSubview(self.doneButton)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = self.view.bounds
        guard bounds.width > 40.0, bounds.height > 40.0 else { return }

        self.scrollView.frame = bounds
        self.overlayView.frame = bounds

        let side = min(bounds.width - 32.0, bounds.height - 200.0)
        let rect = CGRect(
            x: floor((bounds.width - side) * 0.5),
            y: floor((bounds.height - side) * 0.5),
            width: side,
            height: side
        )
        self.cropRect = rect

        let outer = UIBezierPath(rect: bounds)
        let circle = UIBezierPath(ovalIn: rect)
        outer.append(circle)
        self.overlayMaskLayer.path = outer.cgPath
        self.overlayBorderLayer.path = circle.cgPath

        let safeTop = self.view.safeAreaInsets.top
        let safeBottom = max(self.view.safeAreaInsets.bottom, 16.0)
        self.titleLabel.frame = CGRect(x: 20.0, y: safeTop + 12.0, width: bounds.width - 40.0, height: 24.0)
        let btnY = bounds.height - safeBottom - 48.0
        self.cancelButton.frame = CGRect(x: 20.0, y: btnY, width: 100.0, height: 44.0)
        self.doneButton.frame = CGRect(x: bounds.width - 120.0, y: btnY, width: 100.0, height: 44.0)

        let imgW = max(1.0, self.image.size.width)
        let imgH = max(1.0, self.image.size.height)
        let minScale = max(rect.width / imgW, rect.height / imgH)
        self.scrollView.minimumZoomScale = minScale
        self.scrollView.maximumZoomScale = max(minScale * 6.0, 4.0)
        self.scrollView.contentInset = UIEdgeInsets(
            top: rect.minY,
            left: rect.minX,
            bottom: bounds.height - rect.maxY,
            right: bounds.width - rect.maxX
        )

        if !self.didConfigureInitialZoom {
            self.didConfigureInitialZoom = true
            self.scrollView.zoomScale = minScale
            let scaledW = imgW * minScale
            let scaledH = imgH * minScale
            self.scrollView.contentOffset = CGPoint(
                x: -rect.minX + max(0.0, (scaledW - rect.width) * 0.5),
                y: -rect.minY + max(0.0, (scaledH - rect.height) * 0.5)
            )
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return self.imageView
    }

    @objc private func cancelTapped() {
        self.dismiss(animated: true)
    }

    @objc private func doneTapped() {
        let zoom = max(0.0001, self.scrollView.zoomScale)
        let visibleX = (self.scrollView.contentOffset.x + self.cropRect.minX) / zoom
        let visibleY = (self.scrollView.contentOffset.y + self.cropRect.minY) / zoom
        let visibleW = self.cropRect.width / zoom
        let visibleH = self.cropRect.height / zoom

        let imgW = self.image.size.width
        let imgH = self.image.size.height
        let clampedX = max(0.0, min(imgW - 1.0, visibleX))
        let clampedY = max(0.0, min(imgH - 1.0, visibleY))
        let clampedSide = max(1.0, min(min(imgW - clampedX, imgH - clampedY), min(visibleW, visibleH)))
        let outSide = min(CGFloat(mtVisualMaxAvatarDimension), max(512.0, round(clampedSide * self.image.scale)))

        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = false
        let cropped = UIGraphicsImageRenderer(size: CGSize(width: outSide, height: outSide), format: fmt).image { _ in
            let scaleFactor = outSide / clampedSide
            let drawRect = CGRect(
                x: -clampedX * scaleFactor,
                y: -clampedY * scaleFactor,
                width: imgW * scaleFactor,
                height: imgH * scaleFactor
            )
            self.image.draw(in: drawRect)
        }
        let callback = self.onComplete
        self.dismiss(animated: true) {
            callback(cropped)
        }
    }
}

private func mtEncodeCroppedUIImage4k(_ image: UIImage) -> (Data, Int, Int)? {
    guard let cgImage = image.cgImage else {
        return nil
    }
    let hasAlpha: Bool
    switch cgImage.alphaInfo {
    case .none, .noneSkipFirst, .noneSkipLast:
        hasAlpha = false
    default:
        hasAlpha = true
    }
    let mutableData = NSMutableData()
    let targetType: CFString = (hasAlpha ? UTType.png.identifier : UTType.jpeg.identifier) as CFString
    guard let destination = CGImageDestinationCreateWithData(mutableData, targetType, 1, nil) else {
        return nil
    }
    if hasAlpha {
        CGImageDestinationAddImage(destination, cgImage, nil)
    } else {
        let destOptions: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.94]
        CGImageDestinationAddImage(destination, cgImage, destOptions as CFDictionary)
    }
    guard CGImageDestinationFinalize(destination) else {
        return nil
    }
    return (mutableData as Data, cgImage.width, cgImage.height)
}

private func mtPresentVisualPhotoPicker(context: AccountContext? = nil, from controller: ViewController?, allowCropChoice: Bool = false, completion: @escaping (Data, Data?, Int, Int) -> Void) {
    let preferredRoot = controller?.view.window?.rootViewController ?? controller
    guard preferredRoot != nil else {
        return
    }
    let handlePicked: (Data, Data?, Int, Int, Bool) -> Void = { data, videoData, width, height, shouldCrop in
        if shouldCrop, videoData == nil, let uiImg = UIImage(data: data) {
            let cropVC = MTVisualSquareCropViewController(image: uiImg) { croppedImage in
                if let (croppedData, cw, ch) = mtEncodeCroppedUIImage4k(croppedImage) {
                    completion(croppedData, nil, cw, ch)
                } else {
                    completion(data, nil, width, height)
                }
            }
            MTModalPresenter.presentOnTopmost(cropVC, preferredRoot: preferredRoot)
        } else {
            completion(data, videoData, width, height)
        }
    }
    let openGallery: (Bool) -> Void = { shouldCrop in
        var configuration = PHPickerConfiguration()
        configuration.selectionLimit = 1
        configuration.filter = shouldCrop ? .images : .any(of: [.images, .videos])
        let picker = PHPickerViewController(configuration: configuration)
        let box = MTVisualPhotoPickerBox { data, videoData, width, height in
            handlePicked(data, videoData, width, height, shouldCrop)
        }
        objc_setAssociatedObject(picker, &MTVisualPhotoPickerBox.associatedKey, box, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        picker.delegate = box
        picker.presentationController?.delegate = box
        MTModalPresenter.presentOnTopmost(picker, preferredRoot: preferredRoot)
    }
    let openFiles: (Bool) -> Void = { shouldCrop in
        let types: [UTType] = shouldCrop ? [.image] : [.image, .movie]
        let docPicker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        let box = MTVisualDocumentPickerBox { data, videoData, width, height in
            handlePicked(data, videoData, width, height, shouldCrop)
        }
        objc_setAssociatedObject(docPicker, &MTVisualDocumentPickerBox.associatedKey, box, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        docPicker.delegate = box
        docPicker.presentationController?.delegate = box
        MTModalPresenter.presentOnTopmost(docPicker, preferredRoot: preferredRoot)
    }

    if allowCropChoice, let context {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let sheet = ActionSheetController(presentationData: presentationData)
        sheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetTextItem(title: "Аватар (Визуал 4K)"),
                ActionSheetButtonItem(title: "Выбрать фото и кадрировать", color: .accent, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                    openGallery(true)
                }),
                ActionSheetButtonItem(title: "Фото или 4K-видео из Галереи (оригинал)", color: .accent, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                    openGallery(false)
                }),
                ActionSheetButtonItem(title: "Из приложения «Файлы» (с кадрированием)", color: .accent, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                    openFiles(true)
                }),
                ActionSheetButtonItem(title: "Из приложения «Файлы» (оригинал / видео)", color: .accent, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                    openFiles(false)
                })
            ]),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: presentationData.strings.Common_Cancel, color: .accent, font: .bold, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                })
            ])
        ])
        if let controller {
            controller.present(sheet, in: .window(.root))
        } else {
            context.sharedContext.mainWindow?.present(sheet, on: .root)
        }
        return
    }
    openGallery(false)
}

enum MTVisualProfileSupport {
    static func registerHooks() {
        // After MTGhostTraces (-100) so hiding own phone wins, ahead of MTNetworkSpoofModule (100).
        MTPeerInfoHooks.displayedPhoneNumber.register({ request in
            if let visPhone = MTVisualProfileStore.shared.phone(for: request.peerId.mtKey) {
                return .replaced(visPhone)
            }
            return nil
        }, order: 0)

        MTPeerInfoHooks.menuItems.register({ peerInfo in
            guard MTProfileVisibilitySettings.showVisual.value else {
                return []
            }
            let targetPeer = peerInfo.chatPeer ?? peerInfo.peer
            let peerId = targetPeer.id
            let context = peerInfo.context
            weak let weakController = peerInfo.controller
            return [
                .action(ContextMenuActionItem(
                    text: MTStrings.NetworkSpoof.Visual.menuItem,
                    icon: { theme in
                        return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Edit"), color: theme.contextMenu.primaryColor)
                    },
                    action: { _, f in
                        f(.dismissWithoutContent)
                        DispatchQueue.main.async {
                            let editor = mtSpoofMakeVisualEditorController(context: context, peerId: peerId)
                            if let nav = weakController?.navigationController as? NavigationController {
                                nav.pushViewController(editor)
                            } else if let weakController {
                                weakController.push(editor)
                            } else if let nav = context.sharedContext.mainWindow?.viewController as? NavigationController {
                                nav.pushViewController(editor)
                            } else {
                                context.sharedContext.mainWindow?.present(editor, on: .root)
                            }
                        }
                    }
                ))
            ]
        })

        MTMessageDecorationHooks.authorBadge.register({ message, _ in
            guard let authorId = message.author?.id else { return nil }
            guard let ov = MTVisualProfileStore.shared.override(for: authorId.mtKey) else { return nil }
            if let badge = mtRenderFullCustomBadge(for: ov) {
                return MTMessageAuthorBadge(image: badge.image, size: badge.size, tap: nil)
            }
            return nil
        }, order: 42)

        MTChatListHooks.accessoryPeers.register({ _ in
            return MTVisualProfileStore.shared.revisionSignal
            |> map { _ -> Set<EnginePeer.Id> in
                return Set(MTVisualProfileStore.shared.trackedPeerKeys.map { PeerId(mtKey: $0) })
            }
        })
    }
}

private func mtVisualBadgeTitle(_ mode: MTVisualBadgeMode) -> String {
    switch mode {
    case .default:
        return MTStrings.NetworkSpoof.Visual.badgeDefault
    case .verified:
        return MTStrings.NetworkSpoof.Visual.badgeVerified
    case .premium:
        return MTStrings.NetworkSpoof.Visual.badgePremium
    case .scam:
        return MTStrings.NetworkSpoof.Visual.badgeScam
    case .fake:
        return MTStrings.NetworkSpoof.Visual.badgeFake
    case .hide:
        return MTStrings.NetworkSpoof.Visual.badgeHide
    }
}

func mtSpoofMakeVisualListController(context: AccountContext) -> ViewController {
    weak var weakController: ViewController?
    let push: (ViewController) -> Void = { screen in
        if let nav = weakController?.navigationController as? NavigationController {
            nav.pushViewController(screen)
        } else if let nav = context.sharedContext.mainWindow?.viewController as? NavigationController {
            nav.pushViewController(screen)
        }
    }

    let peersSignal = MTVisualProfileStore.shared.revisionSignal
    |> mapToSignal { _ -> Signal<(EnginePeer?, [EnginePeer.Id: EnginePeer], [(key: MTPeerKey, value: MTVisualPeerOverride)]), NoError> in
        let entries = MTVisualProfileStore.shared.allOverrides()
        var ids = Set<EnginePeer.Id>()
        ids.insert(context.account.peerId)
        for item in entries {
            ids.insert(PeerId(mtKey: item.key))
        }
        return context.engine.data.get(EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Peer.init)))
        |> map { mapResult -> (EnginePeer?, [EnginePeer.Id: EnginePeer], [(key: MTPeerKey, value: MTVisualPeerOverride)]) in
            var peers: [EnginePeer.Id: EnginePeer] = [:]
            for (id, peer) in mapResult {
                if let peer {
                    peers[id] = peer
                }
            }
            return (peers[context.account.peerId], peers, entries)
        }
    }

    let model = combineLatest(queue: .mainQueue(), peersSignal, MTLocalization.shared.languageCodeSignal)
    |> map { peersBundle, _ -> MTSpoofScreenModel in
        let (_, peers, _) = peersBundle
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        var model = MTSpoofScreenModel(title: MTStrings.NetworkSpoof.Visual.tabTitle)

        model.sections.append([
            MTSpoofRow(id: "self", kind: .disclosure(title: MTStrings.NetworkSpoof.Visual.editSelf, label: "")),
            MTSpoofRow(id: "pick", kind: .action(title: MTStrings.NetworkSpoof.Visual.pickPeer, destructive: false, enabled: true)),
            MTSpoofRow(id: "footer", kind: .footer(MTStrings.NetworkSpoof.Visual.listFooter))
        ])
        model.tap["self"] = {
            push(mtSpoofMakeVisualEditorController(context: context, peerId: context.account.peerId))
        }
        model.tap["pick"] = {
            let picker = context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(
                context: context,
                filter: [.excludeSavedMessages, .excludeSecretChats, .doNotSearchMessages],
                hasContactSelector: false,
                title: MTStrings.NetworkSpoof.Visual.pickPeer
            ))
            picker.peerSelected = { [weak picker] peer, _ in
                picker?.dismiss()
                push(mtSpoofMakeVisualEditorController(context: context, peerId: peer.id))
            }
            push(picker)
        }

        let configured = MTVisualProfileStore.shared.allOverrides()
        if !configured.isEmpty {
            var rows: [MTSpoofRow] = [MTSpoofRow(id: "configured.header", kind: .header(MTStrings.NetworkSpoof.Visual.listHeader))]
            for entry in configured {
                let peerId = PeerId(mtKey: entry.key)
                let origTitle = peers[peerId]?.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder) ?? MTStrings.NetworkSpoof.Profiles.unknownPeer
                let label = !entry.value.name.isEmpty ? entry.value.name : origTitle
                let rowId = "peer.\(entry.key.stringValue)"
                rows.append(MTSpoofRow(id: rowId, kind: .disclosure(title: origTitle, label: label == origTitle ? "" : label)))
                model.tap[rowId] = {
                    push(mtSpoofMakeVisualEditorController(context: context, peerId: peerId))
                }
            }
            model.sections.append(rows)
        }

        return model
    }

    let controller = mtSpoofMakeListController(context: context, model: model)
    weakController = controller
    return controller
}

func mtSpoofMakeVisualEditorController(context: AccountContext, peerId: EnginePeer.Id) -> ViewController {
    let peerKey = peerId.mtKey
    let isSelfPeer = (peerId == context.account.peerId)
    let account = context.account.id.mt
    weak var weakController: ViewController?

    var initial = MTVisualProfileStore.shared.override(for: peerKey) ?? MTVisualPeerOverride()
    let hadStoredPhone = !initial.phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    var legacyPreFilledPhone = ""
    if isSelfPeer && !hadStoredPhone && MTNetworkSpoofSettings.fakePhoneEnabled.value(for: account) {
        let legacyFake = MTNetworkSpoofSettings.fakePhone.value(for: account).trimmingCharacters(in: .whitespacesAndNewlines)
        if !legacyFake.isEmpty {
            initial.phone = legacyFake
            legacyPreFilledPhone = legacyFake
        }
    }
    let draftAtomic = Atomic<MTVisualPeerOverride>(value: initial)
    let didEditPrimaryPhoneAtomic = Atomic<Bool>(value: false)
    let uiTick = ValuePromise<Int32>(0, ignoreRepeated: false)

    func commitCurrentDraft() {
        var value = draftAtomic.with { $0 }
        let editedPrimaryPhone = didEditPrimaryPhoneAtomic.with { $0 }
        if !editedPrimaryPhone && !hadStoredPhone && !legacyPreFilledPhone.isEmpty && value.phone == legacyPreFilledPhone {
            value.phone = ""
        }
        if isSelfPeer && editedPrimaryPhone && value.phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            MTNetworkSpoofSettings.fakePhoneEnabled.set(false, for: account)
            MTNetworkSpoofSettings.fakePhone.set("", for: account)
        }
        MTVisualProfileStore.shared.setOverride(value, for: peerKey)
    }

    let model = combineLatest(queue: .mainQueue(), uiTick.get(), MTVisualProfileStore.shared.revisionSignal, MTWallpaper4kHooks.revisionSignal, MTProfileBanner4kHooks.revisionSignal, MTLocalization.shared.languageCodeSignal)
    |> map { _, _, _, _, _ -> MTSpoofScreenModel in
        let current = draftAtomic.with { $0 }
        let avatarInfo = MTVisualProfileStore.shared.avatarInfo(for: peerKey)
        var model = MTSpoofScreenModel(title: MTStrings.NetworkSpoof.Visual.editorTitle)

        model.sections.append([
            MTSpoofRow(id: "fields.header", kind: .header(MTStrings.NetworkSpoof.Visual.fieldsHeader)),
            MTSpoofRow(id: "field.name", kind: .input(text: current.name, placeholder: MTStrings.NetworkSpoof.Visual.namePlaceholder)),
            MTSpoofRow(id: "field.username", kind: .input(text: current.username, placeholder: MTStrings.NetworkSpoof.Visual.mainUsernamePlaceholder)),
            MTSpoofRow(id: "field.also", kind: .input(text: current.alsoUsernames, placeholder: MTStrings.NetworkSpoof.Visual.alsoUsernamesPlaceholder)),
            MTSpoofRow(id: "field.phone", kind: .input(text: current.phone, placeholder: MTStrings.NetworkSpoof.Visual.phonePlaceholder)),
            MTSpoofRow(id: "field.alsoPhones", kind: .multilineInput(text: current.alsoPhones, placeholder: MTStrings.NetworkSpoof.Visual.alsoPhonesPlaceholder)),
            MTSpoofRow(id: "field.bio", kind: .multilineInput(text: current.bio, placeholder: MTStrings.NetworkSpoof.Visual.bioPlaceholder))
        ])

        model.text["field.name"] = { val in
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.name = val
                return copy
            }
        }
        model.text["field.username"] = { val in
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.username = val
                return copy
            }
        }
        model.text["field.also"] = { val in
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.alsoUsernames = val
                return copy
            }
        }
        model.text["field.phone"] = { val in
            let _ = didEditPrimaryPhoneAtomic.swap(true)
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.phone = val
                return copy
            }
        }
        model.text["field.alsoPhones"] = { val in
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.alsoPhones = val
                return copy
            }
        }
        model.text["field.bio"] = { val in
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.bio = val
                return copy
            }
        }

        var badgeRows: [MTSpoofRow] = [MTSpoofRow(id: "badge.header", kind: .header(MTStrings.NetworkSpoof.Visual.badgeHeader))]
        for mode in MTVisualBadgeMode.allCases {
            let rowId = "badge.\(mode.rawValue)"
            badgeRows.append(MTSpoofRow(id: rowId, kind: .check(title: mtVisualBadgeTitle(mode), label: "", checked: current.simultaneousBadgeMask == 0 && current.badgeMode == mode)))
            model.tap[rowId] = {
                let _ = draftAtomic.modify { cur in
                    var copy = cur
                    copy.badgeMode = mode
                    copy.simultaneousBadgeMask = 0
                    return copy
                }
                commitCurrentDraft()
                uiTick.set(Int32.random(in: 1 ... Int32.max))
            }
        }
        model.sections.append(badgeRows)

        // Full Custom Badge (any text / emoji + custom color + custom PNG icon)
        let badgeColors: [(hex: String, title: String)] = [
            ("#3390EC", "Синий Telegram"),
            ("#AF52DE", "Фиолетовый"),
            ("#FF3B30", "Красный"),
            ("#34C759", "Зелёный"),
            ("#FF9500", "Оранжевый"),
            ("#FFD700", "Золотой"),
            ("#1C1C1E", "Чёрный")
        ]
        let curColorTitle = badgeColors.first(where: { $0.hex.caseInsensitiveCompare(current.customBadgeColorHex) == .orderedSame })?.title ?? current.customBadgeColorHex
        var customBadgeRows: [MTSpoofRow] = [
            MTSpoofRow(id: "cbadge.header", kind: .header("СВОЙ КАСТОМНЫЙ ЗНАЧОК (ТЕКСТ / ЭМОДЗИ / PNG)")),
            MTSpoofRow(id: "cbadge.text", kind: .input(text: current.customBadgeText, placeholder: "Текст или эмодзи значка (напр. 👑, DEV, VIP)")),
            MTSpoofRow(id: "cbadge.color", kind: .disclosure(title: "Цвет плашки значка", label: curColorTitle)),
            MTSpoofRow(id: "cbadge.png", kind: .disclosure(title: "Своя PNG-иконка значка", label: current.customBadgeImageName.isEmpty ? "Выбрать…" : "Установлена"))
        ]
        if !current.customBadgeText.isEmpty || !current.customBadgeImageName.isEmpty {
            customBadgeRows.append(MTSpoofRow(id: "cbadge.clear", kind: .action(title: "Убрать свой кастомный значок", destructive: true, enabled: true)))
        }
        model.sections.append(customBadgeRows)
        model.text["cbadge.text"] = { val in
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.customBadgeText = String(val.prefix(12))
                return copy
            }
            commitCurrentDraft()
        }
        model.tap["cbadge.color"] = {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let sheet = ActionSheetController(presentationData: presentationData)
            let items: [ActionSheetButtonItem] = badgeColors.map { item in
                ActionSheetButtonItem(title: item.title, color: .accent, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                    let _ = draftAtomic.modify { cur in
                        var copy = cur
                        copy.customBadgeColorHex = item.hex
                        return copy
                    }
                    commitCurrentDraft()
                    uiTick.set(Int32.random(in: 1 ... Int32.max))
                })
            }
            sheet.setItemGroups([
                ActionSheetItemGroup(items: items),
                ActionSheetItemGroup(items: [ActionSheetButtonItem(title: presentationData.strings.Common_Cancel, color: .accent, action: { [weak sheet] in sheet?.dismissAnimated() })])
            ])
            weakController?.present(sheet, in: .window(.root))
        }
        model.tap["cbadge.png"] = {
            mtPresentVisualPhotoPicker(from: weakController) { data, _, _, _ in
                if let fileName = mtSaveCustomBadgePng(data: data, peerKey: peerKey) {
                    let _ = draftAtomic.modify { cur in
                        var copy = cur
                        copy.customBadgeImageName = fileName
                        return copy
                    }
                    commitCurrentDraft()
                    uiTick.set(Int32.random(in: 1 ... Int32.max))
                }
            }
        }
        model.tap["cbadge.clear"] = {
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.customBadgeText = ""
                copy.customBadgeImageName = ""
                return copy
            }
            commitCurrentDraft()
            uiTick.set(Int32.random(in: 1 ... Int32.max))
        }

        let multiBadges: [(bit: Int, id: String, title: String)] = [
            (1, "multibadge.verified", "Verified + остальные (одновременно)"),
            (2, "multibadge.premium", "Premium + остальные (одновременно)"),
            (4, "multibadge.scam", "SCAM (совместно)"),
            (8, "multibadge.fake", "FAKE (совместно)")
        ]
        var multiBadgeRows: [MTSpoofRow] = [MTSpoofRow(id: "multibadge.header", kind: .header("НЕСКОЛЬКО БЕЙДЖЕЙ ОДНОВРЕМЕННО"))]
        for mb in multiBadges {
            let isOn = (current.simultaneousBadgeMask & mb.bit) != 0
            multiBadgeRows.append(MTSpoofRow(id: mb.id, kind: .check(title: mb.title, label: "", checked: isOn)))
            model.tap[mb.id] = {
                let _ = draftAtomic.modify { cur in
                    var copy = cur
                    copy.simultaneousBadgeMask ^= mb.bit
                    return copy
                }
                commitCurrentDraft()
                uiTick.set(Int32.random(in: 1 ... Int32.max))
            }
        }
        model.sections.append(multiBadgeRows)

        // Native Telegram Emoji Status + Profile Cover Color + Background Emoji Pattern
        let statusDefaultsKey = "mediatok.premium_emoji.status_file.\(peerId.toInt64())"
        let currentStatusFileId = (UserDefaults.standard.object(forKey: statusDefaultsKey) as? NSNumber)?.int64Value ?? 0
        let profileColorNames: [(Int32, String)] = [
            (-1, "По умолчанию (Telegram)"),
            (0, "Красный"),
            (1, "Оранжевый"),
            (2, "Фиолетовый"),
            (3, "Зелёный"),
            (4, "Голубой"),
            (5, "Синий"),
            (6, "Розовый"),
            (7, "Градиент Янтарь"),
            (8, "Градиент Индиго"),
            (9, "Градиент Изумруд"),
            (10, "Градиент Аметист"),
            (11, "Градиент Коралл"),
            (12, "Градиент Бирюза"),
            (13, "Градиент Сапфир"),
            (14, "Градиент Рубин"),
            (15, "Градиент Графит")
        ]
        let activeColorTitle = profileColorNames.first(where: { $0.0 == current.profileColorIndex })?.1 ?? "Цвет #\(current.profileColorIndex)"
        var styleRows: [MTSpoofRow] = [
            MTSpoofRow(id: "style.header", kind: .header("ЭМОДЗИ-СТАТУС И ЦВЕТ ШАПКИ ПРОФИЛЯ")),
            MTSpoofRow(id: "style.emojiStatus", kind: .disclosure(title: "Премиум эмодзи-статус", label: currentStatusFileId != 0 ? "Задан" : "Выбрать"))
        ]
        model.tap["style.emojiStatus"] = {
            mtPresentPremiumEmojiPicker(context: context, title: "Эмодзи-статус") { fileId in
                UserDefaults.standard.set(NSNumber(value: fileId), forKey: statusDefaultsKey)
                MTVisualProfileStore.shared.bumpRevision()
                uiTick.set(Int32.random(in: 1 ... Int32.max))
            }
        }
        if currentStatusFileId != 0 {
            styleRows.append(MTSpoofRow(id: "style.emojiStatusClear", kind: .action(title: "Сбросить эмодзи-статус", destructive: true, enabled: true)))
            model.tap["style.emojiStatusClear"] = {
                UserDefaults.standard.removeObject(forKey: statusDefaultsKey)
                MTVisualProfileStore.shared.bumpRevision()
                uiTick.set(Int32.random(in: 1 ... Int32.max))
            }
        }
        styleRows.append(MTSpoofRow(id: "style.profileColor", kind: .disclosure(title: "Цвет шапки профиля", label: activeColorTitle)))
        model.tap["style.profileColor"] = {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let sheet = ActionSheetController(presentationData: presentationData)
            var items: [ActionSheetItem] = [ActionSheetTextItem(title: "Цвет шапки профиля (нативный Telegram)")]
            for (idx, name) in profileColorNames {
                items.append(ActionSheetCheckboxItem(title: name, label: "", value: current.profileColorIndex == idx, action: { [weak sheet] _ in
                    sheet?.dismissAnimated()
                    let _ = draftAtomic.modify { cur in
                        var copy = cur
                        copy.profileColorIndex = idx
                        return copy
                    }
                    commitCurrentDraft()
                    uiTick.set(Int32.random(in: 1 ... Int32.max))
                }))
            }
            sheet.setItemGroups([
                ActionSheetItemGroup(items: items),
                ActionSheetItemGroup(items: [
                    ActionSheetButtonItem(title: presentationData.strings.Common_Cancel, color: .accent, font: .bold, action: { [weak sheet] in
                        sheet?.dismissAnimated()
                    })
                ])
            ])
            weakController?.present(sheet, in: .window(.root))
        }
        styleRows.append(MTSpoofRow(id: "style.bgEmoji", kind: .disclosure(title: "Узор эмодзи на фоне шапки", label: current.profileBgEmojiId != 0 ? "Задан" : "Выбрать")))
        model.tap["style.bgEmoji"] = {
            mtPresentPremiumEmojiPicker(context: context, title: "Узор фона шапки") { fileId in
                let _ = draftAtomic.modify { cur in
                    var copy = cur
                    copy.profileBgEmojiId = fileId
                    if copy.profileColorIndex < 0 {
                        copy.profileColorIndex = 5
                    }
                    return copy
                }
                commitCurrentDraft()
                uiTick.set(Int32.random(in: 1 ... Int32.max))
            }
        }
        if current.profileBgEmojiId != 0 {
            styleRows.append(MTSpoofRow(id: "style.bgEmojiClear", kind: .action(title: "Убрать узор эмодзи фона", destructive: true, enabled: true)))
            model.tap["style.bgEmojiClear"] = {
                let _ = draftAtomic.modify { cur in
                    var copy = cur
                    copy.profileBgEmojiId = 0
                    return copy
                }
                commitCurrentDraft()
                uiTick.set(Int32.random(in: 1 ... Int32.max))
            }
        }
        model.sections.append(styleRows)

        let levelStr = current.visualStarLevel > 0 ? "\(current.visualStarLevel)" : ""
        let starsStr = current.visualStarsCount > 0 ? "\(current.visualStarsCount)" : ""
        let dcStr = current.customDataCenter > 0 ? "\(current.customDataCenter)" : ""
        let previewLevel = max(Int32(1), current.visualStarLevel > 0 ? current.visualStarLevel : 2)
        let previewThresholds = MTVisualProfileStore.starRatingThresholds(for: previewLevel)
        let activePreviewStars = current.visualStarsCount > 0 ? current.visualStarsCount : previewThresholds.defaultStars
        let starsToNext = max(Int64(0), previewThresholds.nextRequired - activePreviewStars)
        model.sections.append([
            MTSpoofRow(id: "meta.header", kind: .header("УРОВЕНЬ, ID, DC И ДАТА РЕГИСТРАЦИИ")),
            MTSpoofRow(id: "field.starLevel", kind: .input(text: levelStr, placeholder: "Уровень профиля (Level, напр. 99)")),
            MTSpoofRow(id: "field.starsCount", kind: .input(text: starsStr, placeholder: "Звёзды в уровне (напр. 250000)")),
            MTSpoofRow(id: "meta.starHint", kind: .footer("Lv.\(previewLevel): от \(previewThresholds.currentBase) ★ • по умолчанию \(previewThresholds.defaultStars) ★ • до Lv.\(previewLevel + 1): ещё \(starsToNext) ★ (порог \(previewThresholds.nextRequired) ★).")),
            MTSpoofRow(id: "field.regDate", kind: .input(text: current.customRegDate, placeholder: "Дата регистрации (ДД.ММ.ГГГГ ЧЧ:ММ:СС)")),
            MTSpoofRow(id: "field.customId", kind: .input(text: current.customAccountId, placeholder: "Кастомный ID аккаунта (напр. 777777)")),
            MTSpoofRow(id: "field.customDc", kind: .input(text: dcStr, placeholder: "Дата-центр DC (1–5)"))
        ])
        model.text["field.starLevel"] = { val in
            let parsed = Int32(val.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.visualStarLevel = max(0, min(999, parsed))
                return copy
            }
        }
        model.text["field.starsCount"] = { val in
            let parsed = Int64(val.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.visualStarsCount = max(0, parsed)
                return copy
            }
        }
        model.text["field.regDate"] = { val in
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.customRegDate = val
                return copy
            }
        }
        model.text["field.customId"] = { val in
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.customAccountId = val
                return copy
            }
        }
        model.text["field.customDc"] = { val in
            let parsed = Int(val.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
            let _ = draftAtomic.modify { cur in
                var copy = cur
                copy.customDataCenter = (1...5).contains(parsed) ? parsed : 0
                return copy
            }
        }

        let avatarLabel: String
        if let info = avatarInfo {
            let videoSuffix = info.videoUrl != nil ? " • 4K Video" : ""
            avatarLabel = "\(MTStrings.NetworkSpoof.Visual.avatarActive) (\(info.width)×\(info.height)\(videoSuffix))"
        } else {
            avatarLabel = MTStrings.NetworkSpoof.Visual.avatarNotSet
        }
        var avatarRows: [MTSpoofRow] = [
            MTSpoofRow(id: "avatar.header", kind: .header(MTStrings.NetworkSpoof.Visual.avatarHeader)),
            MTSpoofRow(id: "avatar.pick", kind: .disclosure(title: MTStrings.NetworkSpoof.Visual.avatarPick, label: avatarLabel))
        ]
        model.tap["avatar.pick"] = {
            commitCurrentDraft()
            mtPresentVisualPhotoPicker(context: context, from: weakController, allowCropChoice: true) { data, videoData, width, height in
                if let videoData, !videoData.isEmpty {
                    if let saved = MTVisualProfileStore.shared.saveAvatarVideoData(videoData, coverData: data, width: width, height: height, for: peerKey) {
                        let resource = LocalFileMediaResource(fileId: saved.fileId, size: Int64(data.count), isSecretRelated: false)
                        context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data, synchronous: false)
                        if saved.videoFileId != 0 {
                            let videoResource = LocalFileMediaResource(fileId: saved.videoFileId, size: Int64(videoData.count), isSecretRelated: false)
                            context.engine.resources.storeResourceData(id: EngineMediaResource.Id(videoResource.id), data: videoData, synchronous: false)
                        }
                        if peerId == context.account.peerId {
                            MTVisualProfileStore.shared.publishGlobal4kAvatar(for: peerKey, photoData: data, videoData: videoData)
                        }
                        let _ = draftAtomic.modify { cur in
                            var copy = cur
                            copy.avatarFileName = saved.url.lastPathComponent
                            copy.avatarWidth = saved.width
                            copy.avatarHeight = saved.height
                            copy.avatarFileId = saved.fileId
                            copy.avatarVideoFileName = saved.videoUrl?.lastPathComponent ?? ""
                            copy.avatarVideoFileId = saved.videoFileId
                            return copy
                        }
                        uiTick.set(Int32.random(in: 1 ... Int32.max))
                    }
                } else if let saved = MTVisualProfileStore.shared.saveAvatarData(data, width: width, height: height, for: peerKey) {
                    let resource = LocalFileMediaResource(fileId: saved.fileId, size: Int64(data.count), isSecretRelated: false)
                    context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data, synchronous: false)
                    if peerId == context.account.peerId {
                        MTVisualProfileStore.shared.publishGlobal4kAvatar(for: peerKey, photoData: data, videoData: nil)
                    }
                    let _ = draftAtomic.modify { cur in
                        var copy = cur
                        copy.avatarFileName = saved.url.lastPathComponent
                        copy.avatarWidth = saved.width
                        copy.avatarHeight = saved.height
                        copy.avatarFileId = saved.fileId
                        copy.avatarVideoFileName = ""
                        copy.avatarVideoFileId = 0
                        return copy
                    }
                    uiTick.set(Int32.random(in: 1 ... Int32.max))
                }
            }
        }
        if avatarInfo != nil {
            avatarRows.append(MTSpoofRow(id: "avatar.remove", kind: .action(title: MTStrings.NetworkSpoof.Visual.avatarRemove, destructive: true, enabled: true)))
            model.tap["avatar.remove"] = {
                commitCurrentDraft()
                MTVisualProfileStore.shared.removeAvatar(for: peerKey)
                let _ = draftAtomic.modify { cur in
                    var copy = cur
                    copy.avatarFileName = ""
                    copy.avatarWidth = 0
                    copy.avatarHeight = 0
                    copy.avatarFileId = 0
                    copy.avatarVideoFileName = ""
                    copy.avatarVideoFileId = 0
                    return copy
                }
                uiTick.set(Int32.random(in: 1 ... Int32.max))
            }
        }
        model.sections.append(avatarRows)

        let hasPeerBanner = MTProfileBanner4kHooks.hasBanner(peerId: peerId)
        var bannerRows: [MTSpoofRow] = [
            MTSpoofRow(id: "banner4k.header", kind: .header("Баннер шапки профиля (4K)")),
            MTSpoofRow(
                id: "banner4k.pick",
                kind: .disclosure(
                    title: isSelfPeer ? "Баннер моего профиля (4K)" : "Добавить баннер в этот профиль (4K)",
                    label: hasPeerBanner ? "Установлен" : "Выбрать"
                )
            )
        ]
        model.tap["banner4k.pick"] = {
            commitCurrentDraft()
            MTProfileBanner4kHooks.openBannerPicker(context: context, peerId: peerId, from: weakController)
        }
        if hasPeerBanner {
            bannerRows.append(MTSpoofRow(id: "banner4k.remove", kind: .action(title: "Удалить баннер профиля", destructive: true, enabled: true)))
            model.tap["banner4k.remove"] = {
                MTProfileBanner4kHooks.deleteBanner(context: context, peerId: peerId, from: weakController)
            }
        }
        bannerRows.append(MTSpoofRow(id: "banner4k.fullEditor", kind: .disclosure(title: "Шрифт карточки и интеграции профиля", label: "Открыть")))
        model.tap["banner4k.fullEditor"] = {
            commitCurrentDraft()
            MTProfileBanner4kHooks.openAppearanceEditor(context: context, peerId: peerId, from: weakController)
        }
        model.sections.append(bannerRows)

        let peerWp = MTWallpaper4kHooks.currentPeerState(peerId: peerId)
        var chatWpRows: [MTSpoofRow] = [
            MTSpoofRow(id: "chatwp.header", kind: .header(isSelfPeer ? "4K-обои чатов (без сжатия)" : "4K-обои этого чата (без сжатия)"))
        ]
        if isSelfPeer {
            let globalWp = MTWallpaper4kHooks.currentGlobalState()
            let globalLabel = globalWp.hasFile ? (globalWp.isEnabled ? (globalWp.dimensionsText ?? "4K") : "Выкл") : "Выбрать"
            chatWpRows.append(MTSpoofRow(id: "chatwp.global", kind: .disclosure(title: "4K-обои во всех чатах", label: globalLabel)))
            model.tap["chatwp.global"] = {
                commitCurrentDraft()
                MTWallpaper4kHooks.openGlobalPicker(context: context, from: weakController)
            }
        }
        let peerWpLabel = peerWp.hasCustomWallpaper ? (peerWp.dimensionsText ?? "Установлены") : "По умолчанию"
        chatWpRows.append(MTSpoofRow(
            id: "chatwp.pick",
            kind: .disclosure(
                title: isSelfPeer ? "4K-обои в Избранном" : "Выбрать и обрезать 4K-обои чата",
                label: peerWpLabel
            )
        ))
        model.tap["chatwp.pick"] = {
            commitCurrentDraft()
            MTWallpaper4kHooks.openPeerPicker(context: context, peerId: peerId, from: weakController)
        }
        if peerWp.hasCustomWallpaper {
            chatWpRows.append(MTSpoofRow(id: "chatwp.remove", kind: .action(title: "Удалить 4K-обои этого чата", destructive: true, enabled: true)))
            model.tap["chatwp.remove"] = {
                MTWallpaper4kHooks.deletePeer(context: context, peerId: peerId, from: weakController)
            }
        }
        chatWpRows.append(MTSpoofRow(id: "chatwp.footer", kind: .footer("Исходник до 3840px с ручным кадрированием хранится локально без сжатия Telegram.")))
        model.sections.append(chatWpRows)

        model.sections.append([
            MTSpoofRow(id: "reset", kind: .action(title: MTStrings.NetworkSpoof.Visual.resetAll, destructive: true, enabled: true))
        ])
        model.tap["reset"] = {
            let prevBadgeName = draftAtomic.with { $0.customBadgeImageName }
            let empty = MTVisualPeerOverride()
            let _ = didEditPrimaryPhoneAtomic.swap(true)
            let _ = draftAtomic.swap(empty)
            if isSelfPeer {
                MTNetworkSpoofSettings.fakePhoneEnabled.set(false, for: account)
                MTNetworkSpoofSettings.fakePhone.set("", for: account)
            }
            UserDefaults.standard.removeObject(forKey: statusDefaultsKey)
            if let badgeDir = mtCustomBadgeDirectory() {
                if let safePrev = mtSanitizedBadgeFileName(prevBadgeName) {
                    try? FileManager.default.removeItem(at: badgeDir.appendingPathComponent(safePrev))
                }
                let badgePrefix = "badge_\(peerKey.stringValue)_"
                if let files = try? FileManager.default.contentsOfDirectory(atPath: badgeDir.path) {
                    for fileName in files where fileName.hasPrefix(badgePrefix) {
                        if let safeName = mtSanitizedBadgeFileName(fileName) {
                            try? FileManager.default.removeItem(at: badgeDir.appendingPathComponent(safeName))
                        }
                    }
                }
            }
            mtFullCustomBadgeCache.removeAllObjects()
            if MTProfileBanner4kHooks.hasBanner(peerId: peerId) {
                MTProfileBanner4kHooks.deleteBanner(context: context, peerId: peerId, from: weakController)
            }
            MTVisualProfileStore.shared.setOverride(empty, for: peerKey)
            MTVisualProfileStore.shared.bumpRevision()
            MTPeerInfoHooks.invalidateLayout()
            uiTick.set(Int32.random(in: 1 ... Int32.max))
        }

        model.rightButton = (MTStrings.NetworkSpoof.done, {
            weakController?.view.endEditing(true)
            commitCurrentDraft()
            _ = (weakController?.navigationController as? NavigationController)?.popViewController(animated: true)
        })

        return model
    }

    let controller = mtSpoofMakeListController(context: context, model: model)
    weakController = controller
    controller.willDisappear = { _ in
        commitCurrentDraft()
    }
    return controller
}

private func mtCustomBadgeDirectory() -> URL? {
    guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
        return nil
    }
    let dir = base.appendingPathComponent("mediatok/custom_badges", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

private func mtSaveCustomBadgePng(data: Data, peerKey: MTPeerKey) -> String? {
    guard let img = UIImage(data: data), let dir = mtCustomBadgeDirectory() else {
        return nil
    }
    let side: CGFloat = 64.0
    let fmt = UIGraphicsImageRendererFormat()
    fmt.opaque = false
    fmt.scale = 1.0
    let rendered = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt).image { _ in
        let aspect = img.size.width / max(1.0, img.size.height)
        let w = aspect >= 1.0 ? side : side * aspect
        let h = aspect >= 1.0 ? side / aspect : side
        img.draw(in: CGRect(x: (side - w) / 2.0, y: (side - h) / 2.0, width: w, height: h))
    }
    guard let png = rendered.pngData() else { return nil }
    let fileName = "badge_\(peerKey.stringValue)_\(Int(Date().timeIntervalSince1970)).png"
    let url = dir.appendingPathComponent(fileName)
    do {
        try png.write(to: url, options: .atomic)
        return fileName
    } catch {
        return nil
    }
}

private func mtParseBadgeColor(_ hex: String) -> UIColor {
    let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
    guard clean.count == 6, let val = UInt32(clean, radix: 16) else {
        return UIColor(red: 0.20, green: 0.56, blue: 0.93, alpha: 1.0)
    }
    return UIColor(
        red: CGFloat((val >> 16) & 0xFF) / 255.0,
        green: CGFloat((val >> 8) & 0xFF) / 255.0,
        blue: CGFloat(val & 0xFF) / 255.0,
        alpha: 1.0
    )
}

private let mtFullCustomBadgeCache: NSCache<NSString, UIImage> = {
    let cache = NSCache<NSString, UIImage>()
    cache.countLimit = 64
    cache.totalCostLimit = 2 * 1024 * 1024
    MTMemoryHooks.registerPurger({ _ in
        cache.removeAllObjects()
    })
    return cache
}()

private func mtSanitizedBadgeFileName(_ raw: String) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
        return nil
    }
    let base = (trimmed as NSString).lastPathComponent
    guard !base.isEmpty, base != ".", base != "..", !base.contains("/"), !base.contains("\\") else {
        return nil
    }
    return base
}

private func mtRenderFullCustomBadge(for ov: MTVisualPeerOverride) -> (image: UIImage, size: CGSize)? {
    if let badgeFileName = mtSanitizedBadgeFileName(ov.customBadgeImageName),
       let dir = mtCustomBadgeDirectory() {
        let imgKey = ("img:" + badgeFileName) as NSString
        if let cached = mtFullCustomBadgeCache.object(forKey: imgKey) {
            return (cached, CGSize(width: 18.0, height: 18.0))
        }
        let path = dir.appendingPathComponent(badgeFileName).path
        let url = URL(fileURLWithPath: path) as CFURL
        if let src = CGImageSourceCreateWithURL(url, nil) {
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 64
            ]
            if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
                let img = UIImage(cgImage: cg, scale: 3.0, orientation: .up).withRenderingMode(.alwaysOriginal)
                mtFullCustomBadgeCache.setObject(img, forKey: imgKey)
                return (img, CGSize(width: 18.0, height: 18.0))
            }
        }
    }
    let text = ov.customBadgeText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return nil }
    let cacheKey = ("txt:" + ov.customBadgeColorHex + ":" + text) as NSString
    if let cached = mtFullCustomBadgeCache.object(forKey: cacheKey) {
        return (cached, cached.size)
    }
    let bgColor = mtParseBadgeColor(ov.customBadgeColorHex)
    let font = CTFontCreateUIFontForLanguage(.system, 10.0, nil) ?? (UIFont.systemFont(ofSize: 10.0, weight: .bold) as CTFont)
    let boldFont = CTFontCreateCopyWithSymbolicTraits(font, 10.0, nil, .boldTrait, .boldTrait) ?? font
    let attrs: [CFString: Any] = [
        kCTFontAttributeName: boldFont,
        kCTForegroundColorAttributeName: UIColor.white.cgColor
    ]
    guard let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, text as CFString, attrs as CFDictionary) else {
        return nil
    }
    let line = CTLineCreateWithAttributedString(attrStr)
    var ascent: CGFloat = 0.0
    var descent: CGFloat = 0.0
    var leading: CGFloat = 0.0
    let textW = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
    let pillW = max(18.0, min(72.0, ceil(textW) + 10.0))
    let pillH: CGFloat = 15.0
    let scale: CGFloat = 3.0
    let pxW = max(1, Int(ceil(pillW * scale)))
    let pxH = max(1, Int(ceil(pillH * scale)))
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
        return nil
    }
    cg.scaleBy(x: scale, y: scale)
    let rect = CGRect(x: 0.0, y: 0.0, width: pillW, height: pillH)
    let path = CGPath(roundedRect: rect, cornerWidth: pillH * 0.5, cornerHeight: pillH * 0.5, transform: nil)
    cg.setFillColor(bgColor.cgColor)
    cg.addPath(path)
    cg.fillPath()
    cg.addPath(path)
    cg.clip()
    cg.textMatrix = .identity
    let tx = max(5.0, (pillW - textW) * 0.5)
    let ty = (pillH - (ascent + descent)) * 0.5 + descent
    cg.textPosition = CGPoint(x: tx, y: ty)
    CTLineDraw(line, cg)
    guard let cgImg = cg.makeImage() else { return nil }
    let rendered = UIImage(cgImage: cgImg, scale: scale, orientation: .up).withRenderingMode(.alwaysOriginal)
    mtFullCustomBadgeCache.setObject(rendered, forKey: cacheKey)
    return (rendered, CGSize(width: pillW, height: pillH))
}
