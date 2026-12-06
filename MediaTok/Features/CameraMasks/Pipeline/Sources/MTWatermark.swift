import Foundation
import UIKit
import CoreText
import CoreVideo
import MTCore

/// Text and look of a watermark, shared by photos and round videos.
public struct MTWatermarkStyle: Equatable {
    public var text: String
    public var font: MTWatermarkFont
    /// 0.1…1.
    public var opacity: CGFloat
    public var color: MTWatermarkColor

    public init(text: String, font: MTWatermarkFont, opacity: CGFloat, color: MTWatermarkColor) {
        self.text = text
        self.font = font
        self.opacity = opacity
        self.color = color
    }
}

/// Snapshot of the round-video watermark settings.
public struct MTRoundWatermarkConfig: Equatable {
    public var style: MTWatermarkStyle
    public var position: MTRoundWatermarkPosition
    /// % of the side, 2…12.
    public var sizePercent: CGFloat

    public init(style: MTWatermarkStyle, position: MTRoundWatermarkPosition, sizePercent: CGFloat) {
        self.style = style
        self.position = position
        self.sizePercent = sizePercent
    }

    /// nil when the watermark is off or has no text.
    public static func current() -> MTRoundWatermarkConfig? {
        guard MTRoundVideoSettings.watermark.value else {
            return nil
        }
        return MTRoundWatermarkConfig.make(
            text: MTRoundVideoSettings.watermarkText.value,
            font: MTRoundVideoSettings.watermarkFont.value,
            position: MTRoundVideoSettings.watermarkPosition.value,
            size: MTRoundVideoSettings.watermarkSize.value,
            opacity: MTRoundVideoSettings.watermarkOpacity.value,
            color: MTRoundVideoSettings.watermarkColor.value
        )
    }

    /// Builds a config from raw values (the menu preview passes slider drafts here).
    public static func make(text: String, font: String, position: String, size: Double, opacity: Double, color: String) -> MTRoundWatermarkConfig? {
        let trimmed = MTWatermarkDrawing.normalizedText(text, maxLength: MTWatermarkDrawing.roundMaxLength)
        if trimmed.isEmpty {
            return nil
        }
        return MTRoundWatermarkConfig(
            style: MTWatermarkStyle(
                text: trimmed,
                font: MTWatermarkFont(rawValue: font) ?? .bold,
                opacity: CGFloat(max(10.0, min(100.0, opacity)) / 100.0),
                color: MTWatermarkColor(rawValue: color) ?? .white
            ),
            position: MTRoundWatermarkPosition(rawValue: position) ?? .bottom,
            sizePercent: CGFloat(max(2.0, min(12.0, size)))
        )
    }
}

/// Snapshot of the photo watermark settings. Read once per photo.
public struct MTPhotoWatermarkConfig: Equatable {
    public var style: MTWatermarkStyle
    public var position: MTPhotoWatermarkPosition
    /// % of the short side, 2…12.
    public var sizePercent: CGFloat
    public var tiled: Bool

    public init(style: MTWatermarkStyle, position: MTPhotoWatermarkPosition, sizePercent: CGFloat, tiled: Bool) {
        self.style = style
        self.position = position
        self.sizePercent = sizePercent
        self.tiled = tiled
    }

    /// The `MTOutgoingImageHooks.image` handler of the app and of the share extension: the photo
    /// with the current watermark, or as it is when the mark is off.
    public static func applyCurrent(to image: UIImage) -> UIImage {
        guard let config = MTPhotoWatermarkConfig.current() else {
            return image
        }
        return config.apply(to: image)
    }

    public static func current() -> MTPhotoWatermarkConfig? {
        guard MTPhotoWatermarkSettings.enabled.value else {
            return nil
        }
        return MTPhotoWatermarkConfig.make(
            text: MTPhotoWatermarkSettings.text.value,
            font: MTPhotoWatermarkSettings.font.value,
            position: MTPhotoWatermarkSettings.position.value,
            size: MTPhotoWatermarkSettings.size.value,
            opacity: MTPhotoWatermarkSettings.opacity.value,
            color: MTPhotoWatermarkSettings.color.value,
            tiled: MTPhotoWatermarkSettings.tiled.value
        )
    }

    public static func make(text: String, font: String, position: String, size: Double, opacity: Double, color: String, tiled: Bool) -> MTPhotoWatermarkConfig? {
        let trimmed = MTWatermarkDrawing.normalizedText(text, maxLength: MTWatermarkDrawing.photoMaxLength)
        if trimmed.isEmpty {
            return nil
        }
        return MTPhotoWatermarkConfig(
            style: MTWatermarkStyle(
                text: trimmed,
                font: MTWatermarkFont(rawValue: font) ?? .bold,
                opacity: CGFloat(max(10.0, min(100.0, opacity)) / 100.0),
                color: MTWatermarkColor(rawValue: color) ?? .white
            ),
            position: MTPhotoWatermarkPosition(rawValue: position) ?? .bottomRight,
            sizePercent: CGFloat(max(2.0, min(12.0, size))),
            tiled: tiled
        )
    }

    /// Draws the watermark over a photo. Thread-safe (pure CGContext + CoreText), called off the main
    /// thread by the sending paths; one render per photo.
    public func apply(to image: UIImage) -> UIImage {
        let size = image.size
        guard size.width >= 1.0, size.height >= 1.0, let srcCg = image.cgImage else {
            return image
        }
        let scale = max(1.0, image.scale)
        let pixelW = max(1, Int((size.width * scale).rounded()))
        let pixelH = max(1, Int((size.height * scale).rounded()))
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let cgContext = CGContext(
            data: nil,
            width: pixelW,
            height: pixelH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: MTWatermarkDrawing.colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return image
        }
        cgContext.scaleBy(x: scale, y: scale)
        cgContext.saveGState()
        switch image.imageOrientation {
        case .up:
            cgContext.draw(srcCg, in: CGRect(origin: .zero, size: size))
        case .down:
            cgContext.translateBy(x: size.width, y: size.height)
            cgContext.rotate(by: .pi)
            cgContext.draw(srcCg, in: CGRect(origin: .zero, size: size))
        case .left:
            cgContext.translateBy(x: size.width, y: 0.0)
            cgContext.rotate(by: .pi / 2.0)
            cgContext.draw(srcCg, in: CGRect(x: 0.0, y: 0.0, width: size.height, height: size.width))
        case .right:
            cgContext.translateBy(x: 0.0, y: size.height)
            cgContext.rotate(by: -.pi / 2.0)
            cgContext.draw(srcCg, in: CGRect(x: 0.0, y: 0.0, width: size.height, height: size.width))
        case .upMirrored:
            cgContext.translateBy(x: size.width, y: 0.0)
            cgContext.scaleBy(x: -1.0, y: 1.0)
            cgContext.draw(srcCg, in: CGRect(origin: .zero, size: size))
        case .downMirrored:
            cgContext.translateBy(x: 0.0, y: size.height)
            cgContext.scaleBy(x: 1.0, y: -1.0)
            cgContext.draw(srcCg, in: CGRect(origin: .zero, size: size))
        case .leftMirrored:
            cgContext.translateBy(x: size.width, y: size.height)
            cgContext.scaleBy(x: -1.0, y: 1.0)
            cgContext.rotate(by: -.pi / 2.0)
            cgContext.draw(srcCg, in: CGRect(x: 0.0, y: 0.0, width: size.height, height: size.width))
        case .rightMirrored:
            cgContext.scaleBy(x: -1.0, y: 1.0)
            cgContext.rotate(by: .pi / 2.0)
            cgContext.draw(srcCg, in: CGRect(x: 0.0, y: 0.0, width: size.height, height: size.width))
        @unknown default:
            cgContext.draw(srcCg, in: CGRect(origin: .zero, size: size))
        }
        cgContext.restoreGState()

        let fontSize = max(10.0, min(size.width, size.height) * self.sizePercent / 100.0)
        let prepared = MTWatermarkDrawing.makeLine(text: self.style.text, style: self.style, fontSize: fontSize)
        let textSize = prepared.size
        let margin = fontSize * 0.8

        if self.tiled {
            cgContext.saveGState()
            cgContext.translateBy(x: size.width / 2.0, y: size.height / 2.0)
            cgContext.rotate(by: CGFloat.pi / 6.0)
            let stepX = max(16.0, textSize.width + fontSize * 2.5)
            let stepY = max(16.0, textSize.height + fontSize * 2.5)
            let extent = size.width + size.height
            var y = -extent
            while y < extent {
                var x = -extent
                while x < extent {
                    cgContext.textPosition = CGPoint(x: x, y: y + prepared.descent)
                    CTLineDraw(prepared.line, cgContext)
                    x += stepX
                }
                y += stepY
            }
            cgContext.restoreGState()
        } else {
            let originX: CGFloat
            let originYTopDown: CGFloat
            switch self.position {
            case .topLeft:
                originX = margin
                originYTopDown = margin
            case .topRight:
                originX = size.width - textSize.width - margin
                originYTopDown = margin
            case .center:
                originX = (size.width - textSize.width) / 2.0
                originYTopDown = (size.height - textSize.height) / 2.0
            case .bottomLeft:
                originX = margin
                originYTopDown = size.height - textSize.height - margin
            case .bottomRight:
                originX = size.width - textSize.width - margin
                originYTopDown = size.height - textSize.height - margin
            }
            let baselineY = size.height - originYTopDown - prepared.ascent
            cgContext.textPosition = CGPoint(x: originX, y: baselineY)
            CTLineDraw(prepared.line, cgContext)
        }

        guard let outCg = cgContext.makeImage() else {
            return image
        }
        return UIImage(cgImage: outCg, scale: scale, orientation: .up)
    }
}

/// A round-video watermark prepared for one recording: the text is rendered once, every frame only
/// copies that small image into the frame.
public final class MTRoundVideoWatermark {
    public let side: Int
    public let image: CGImage
    /// Pixel rect in the square, top-left origin.
    public let rect: CGRect

    public init?(config: MTRoundWatermarkConfig, side: Int) {
        guard side > 0, let (image, rect) = MTWatermarkDrawing.roundOverlay(config: config, side: CGFloat(side)) else {
            return nil
        }
        self.side = side
        self.image = image
        self.rect = rect
    }

    /// Draws over a 32BGRA buffer in place. Other formats are left as they are.
    public func draw(into pixelBuffer: CVPixelBuffer) {
        guard CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_32BGRA else {
            return
        }
        guard CVPixelBufferLockBaseAddress(pixelBuffer, []) == kCVReturnSuccess else {
            return
        }
        defer {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer), width > 0, height > 0 else {
            return
        }
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(data: baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer), space: MTWatermarkDrawing.colorSpace, bitmapInfo: bitmapInfo) else {
            return
        }
        let scale = CGFloat(width) / CGFloat(self.side)
        let target = CGRect(
            x: self.rect.minX * scale,
            y: CGFloat(height) - self.rect.maxY * scale,
            width: self.rect.width * scale,
            height: self.rect.height * scale
        )
        context.interpolationQuality = .medium
        context.draw(self.image, in: target)
    }
}

enum MTWatermarkDrawing {
    static let roundMaxLength = 48
    static let photoMaxLength = 40
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    static func normalizedText(_ text: String, maxLength: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count > maxLength {
            return String(trimmed.prefix(maxLength))
        }
        return trimmed
    }

    static func ctFont(_ font: MTWatermarkFont, size: CGFloat) -> CTFont {
        switch font {
        case .regular:
            return CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("HelveticaNeue" as CFString, size, nil)
        case .bold:
            return CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil) ?? CTFontCreateWithName("HelveticaNeue-Bold" as CFString, size, nil)
        case .mono:
            return CTFontCreateWithName("Menlo-Bold" as CFString, size, nil)
        case .italic:
            return CTFontCreateWithName("HelveticaNeue-Italic" as CFString, size, nil)
        }
    }

    static func fillCGColor(_ color: MTWatermarkColor, alpha: CGFloat) -> CGColor {
        let components: [CGFloat]
        switch color {
        case .white:
            components = [1.0, 1.0, 1.0, alpha]
        case .black:
            components = [0.0, 0.0, 0.0, alpha]
        case .red:
            components = [1.0, 0.23, 0.19, alpha]
        case .yellow:
            components = [1.0, 0.84, 0.0, alpha]
        }
        return CGColor(colorSpace: MTWatermarkDrawing.colorSpace, components: components) ?? UIColor.white.cgColor
    }

    static func makeLine(text: String, style: MTWatermarkStyle, fontSize: CGFloat) -> (line: CTLine, size: CGSize, ascent: CGFloat, descent: CGFloat) {
        let fill = MTWatermarkDrawing.fillCGColor(style.color, alpha: style.opacity)
        let strokeColor = MTWatermarkDrawing.fillCGColor(style.color == .white ? .black : .white, alpha: style.opacity * 0.8)
        let ctFont = MTWatermarkDrawing.ctFont(style.font, size: fontSize)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): fill,
            NSAttributedString.Key(kCTStrokeColorAttributeName as String): strokeColor,
            NSAttributedString.Key(kCTStrokeWidthAttributeName as String): NSNumber(value: -2.5)
        ]
        let attributed = NSAttributedString(string: text, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attributed)
        var ascent: CGFloat = 0.0
        var descent: CGFloat = 0.0
        var leading: CGFloat = 0.0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let height = max(1.0, ascent + descent + leading)
        return (line, CGSize(width: max(1.0, width), height: height), ascent, descent)
    }

    /// The text fitted into the circle of a `side`×`side` square: horizontally centred, shrunk until
    /// it fits the chord at its height. Pure CoreText + CGContext (thread-safe off main thread).
    static func roundOverlay(config: MTRoundWatermarkConfig, side: CGFloat) -> (CGImage, CGRect)? {
        let radius = side / 2.0
        let edgeInset = side * 0.14
        var fontSize = max(8.0, side * config.sizePercent / 100.0)
        var prepared = MTWatermarkDrawing.makeLine(text: config.style.text, style: config.style, fontSize: fontSize)
        for _ in 0 ..< 8 {
            let dy: CGFloat
            switch config.position {
            case .center:
                dy = prepared.size.height / 2.0
            case .top, .bottom:
                dy = radius - edgeInset
            }
            let halfChord = sqrt(max(0.0, radius * radius - dy * dy))
            let usable = max(1.0, 2.0 * halfChord - 0.5 * fontSize)
            if prepared.size.width <= usable || fontSize <= 6.0 {
                break
            }
            fontSize = max(6.0, fontSize * usable / prepared.size.width)
            prepared = MTWatermarkDrawing.makeLine(text: config.style.text, style: config.style, fontSize: fontSize)
        }
        let width = ceil(prepared.size.width) + 4.0
        let height = ceil(prepared.size.height) + 2.0
        let originY: CGFloat
        switch config.position {
        case .top:
            originY = edgeInset
        case .center:
            originY = (side - height) / 2.0
        case .bottom:
            originY = side - edgeInset - height
        }
        let rect = CGRect(x: floor((side - width) / 2.0), y: floor(originY), width: width, height: height)
        let pixelW = max(1, Int(rect.width))
        let pixelH = max(1, Int(rect.height))
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let cgContext = CGContext(
            data: nil,
            width: pixelW,
            height: pixelH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: MTWatermarkDrawing.colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }
        cgContext.textPosition = CGPoint(x: 2.0, y: 1.0 + prepared.descent)
        CTLineDraw(prepared.line, cgContext)
        guard let cgImage = cgContext.makeImage() else {
            return nil
        }
        return (cgImage, rect)
    }
}
