import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramPresentationData
import AppBundle
import MTCore

/// The explicit icon layer of «Наборы иконок»: builds ONE immutable table «asset name → image»
/// from the enabled packs (first pack wins), off the main thread, and publishes it with one atomic
/// store (`MTAppBundleSetImageOverrides`). `UIImage(bundleImageName:)` answers from that table
/// with a single atomic load — no lock, no lookup in pack files, nothing at all while no pack is
/// enabled. Each pack image is fitted once into the stock asset's canvas, so layouts do not move.
/// Images that Telegram caches in `static let`s keep the old glyph until the next launch (the
/// screen says so; nothing restarts the app).
final class MTIconPackResolver {
    static let shared = MTIconPackResolver()

    private let disposable = MetaDisposable()
    private var appliedCount: Int = 0

    private init() {
    }

    func register() {
        // Re-apply on every change of the enabled list or of the packs' files.
        // With no pack enabled nothing is read from disk at all.
        self.disposable.set((InterfaceSettings.iconPacks.signal
        |> mapToSignal { enabledIds -> Signal<[String: UIImage], NoError> in
            if enabledIds.isEmpty {
                return .single([:])
            }
            return MTIconPackStorage.shared.packs
            |> deliverOn(mtInterfaceQueue)
            |> map { packs -> [String: UIImage] in
                return MTIconPackResolver.buildTable(enabledIds: enabledIds, packs: packs)
            }
        }
        |> deliverOnMainQueue).start(next: { [weak self] table in
            guard let self else {
                return
            }
            let previous = self.appliedCount
            self.appliedCount = table.count
            if table.isEmpty && previous == 0 {
                return
            }
            MTAppBundleSetImageOverrides(table.isEmpty ? nil : table)
            // Screens rebuild their glyphs from a new theme instance (see InterfaceTheme).
            let _ = InterfaceTheme.iconRevision.modify { $0 + 1 }
            MTThemeHooks.invalidate()
        }))
    }

    /// Forces a rebuild (after a migration).
    func apply() {
        MTIconPackStorage.shared.reload()
    }

    static func buildTable(enabledIds: [String], packs: [MTIconPack]) -> [String: UIImage] {
        if enabledIds.isEmpty {
            return [:]
        }
        let packsById = Dictionary(packs.map { ($0.id, $0) }, uniquingKeysWith: { lhs, _ in lhs })
        let ordered = enabledIds.compactMap { packsById[$0] }
        if ordered.isEmpty {
            return [:]
        }
        var table: [String: UIImage] = [:]
        for (asset, androidNames) in MTIconPackMapTable.androidNamesByAsset {
            for pack in ordered {
                var url: URL?
                for name in androidNames where !MTIconPackMapTable.blacklist.contains(name) {
                    if let candidate = pack.fileURL(androidName: name) {
                        url = candidate
                        break
                    }
                }
                guard let url, let image = MTIconPackResolver.decode(url, forStockAsset: asset) else {
                    continue
                }
                table[asset] = MTIconPackResolver.fitted(image, toStockAsset: asset)
                break
            }
        }
        return table
    }

    /// A pack's picture decoded only as large as the stock asset's canvas in pixels (never the whole
    /// file: a huge PNG used to be decoded in full on every launch). Off the main thread.
    static func decode(_ url: URL, forStockAsset asset: String) -> UIImage? {
        var maxPixelSize = 256
        if let stock = UIImage(named: asset, in: getAppBundle(), compatibleWith: nil) {
            maxPixelSize = max(1, Int(ceil(max(stock.size.width, stock.size.height) * stock.scale)))
        }
        return MTImageDecoding.thumbnail(url: url, maxPixelSize: maxPixelSize, maxSourcePixels: MTImageDecoding.maxIconSourcePixels)
    }

    /// Detects whether an icon pack image is a full-color graphic/photo (as opposed to a
    /// transparent monochrome stencil) so colorful icons keep their real colors instead of being
    /// masked into a solid monochrome square by `generateTintedImage`.
    private static func isColorfulOrOpaquePhoto(_ image: UIImage) -> Bool {
        guard let cgImage = image.cgImage else {
            return false
        }
        let sampleW = 16
        let sampleH = 16
        var pixels = [UInt8](repeating: 0, count: sampleW * sampleH * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let drew: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress,
                  let ctx = CGContext(
                    data: base,
                    width: sampleW,
                    height: sampleH,
                    bitsPerComponent: 8,
                    bytesPerRow: sampleW * 4,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
                  ) else {
                return false
            }
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleW, height: sampleH))
            return true
        }
        guard drew else {
            return false
        }
        var opaqueCount = 0
        var colorfulCount = 0
        let total = sampleW * sampleH
        for i in 0 ..< total {
            let r = Int(pixels[i * 4])
            let g = Int(pixels[i * 4 + 1])
            let b = Int(pixels[i * 4 + 2])
            let a = Int(pixels[i * 4 + 3])
            if a > 220 {
                opaqueCount += 1
            }
            if a > 40 {
                let spread = max(r, max(g, b)) - min(r, min(g, b))
                if spread > 28 {
                    colorfulCount += 1
                }
            }
        }
        // Full-bleed opaque photo (>85% opaque) OR visibly colorful (>6% saturated pixels)
        return (opaqueCount * 100 >= total * 85) || (colorfulCount * 100 >= total * 6)
    }

    /// The pack image drawn into the stock asset's canvas (same point size and scale), centered
    /// and fitted. Monochrome stencils stay `.alwaysTemplate` so theme tinting works; colorful
    /// graphics and photos become `.alwaysOriginal` (with rounded corners when opaque) so they
    /// never collapse into a solid tinted rectangle.
    static func fitted(_ image: UIImage, toStockAsset asset: String) -> UIImage {
        let isColorful = MTIconPackResolver.isColorfulOrOpaquePhoto(image)
        guard let stock = UIImage(named: asset, in: getAppBundle(), compatibleWith: nil) else {
            return isColorful ? image.withRenderingMode(.alwaysOriginal) : image.withRenderingMode(.alwaysTemplate)
        }
        let size = stock.size
        if size.width <= 0.0 || size.height <= 0.0 {
            return isColorful ? image.withRenderingMode(.alwaysOriginal) : image
        }
        let fitted = generateImage(size, scale: stock.scale, rotatedContext: { contextSize, context in
            context.clear(CGRect(origin: CGPoint(), size: contextSize))
            let scale = min(contextSize.width / max(1.0, image.size.width), contextSize.height / max(1.0, image.size.height))
            let drawSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let drawRect = CGRect(origin: CGPoint(x: (contextSize.width - drawSize.width) * 0.5, y: (contextSize.height - drawSize.height) * 0.5), size: drawSize)
            if isColorful {
                let radius = min(drawRect.width, drawRect.height) * 0.22
                let clipPath = UIBezierPath(roundedRect: drawRect, cornerRadius: radius).cgPath
                context.addPath(clipPath)
                context.clip()
            }
            UIGraphicsPushContext(context)
            image.draw(in: drawRect)
            UIGraphicsPopContext()
        }) ?? image
        if isColorful {
            return fitted.withRenderingMode(.alwaysOriginal)
        }
        return stock.renderingMode == .alwaysTemplate ? fitted.withRenderingMode(.alwaysTemplate) : fitted
    }

    /// Four sample icons of a pack for the 2×2 preview (or Telegram's own when the pack has none).
    static let previewAssets = ["Chat List/Tabs/IconChats", "Chat List/Tabs/IconSettings", "Chat/Context Menu/Copy", "Chat/Context Menu/Delete"]

    static func previewImages(pack: MTIconPack?) -> [UIImage] {
        var result: [UIImage] = []
        for asset in MTIconPackResolver.previewAssets {
            var image: UIImage?
            if let pack, let names = MTIconPackMapTable.androidNamesByAsset[asset] {
                for name in names {
                    if let url = pack.fileURL(androidName: name), let decoded = MTIconPackResolver.decode(url, forStockAsset: asset) {
                        image = MTIconPackResolver.fitted(decoded, toStockAsset: asset)
                        break
                    }
                }
            }
            if image == nil {
                image = UIImage(named: asset, in: getAppBundle(), compatibleWith: nil)
            }
            if let image {
                result.append(image)
            }
        }
        return result
    }
}
