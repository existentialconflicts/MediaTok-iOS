import Foundation
import UIKit
import CoreText
import Display
import LegacyComponents
import SwiftSignalKit
import TelegramPresentationData
import MTCore
import MTHooks
import MTAppearanceSettings

/// Where a family's faces come from. Nothing is bundled: fonts that ship
/// with iOS, and fonts the user added from Files.
enum MTSystemWidthKind {
    case expanded
    case condensed
}

enum MTFontSource {
    /// A design of the system font: SF Pro Rounded, New York, SF Mono.
    case design(UIFontDescriptor.SystemDesign, properName: String)
    /// Width variants of Apple's SF Pro system font (SF Pro Expanded, SF Pro Condensed).
    case systemWidth(MTSystemWidthKind, properName: String)
    /// A family preinstalled in iOS — or a custom font registered for the process at launch — by its
    /// family name (a proper name, shown as is in every language).
    case installed(String)
}

/// The app font (custom_fonts). What the old code did on every font creation — settings reads from
/// disk, a `stat` of the imported file and `UIFont(name:)` behind a global UIFont swizzle — is gone,
/// and so are the font files:
/// - the family is fixed at launch (upstream keeps fonts in file-scope constants, a live switch would
///   mix fonts), so the menu shows «restart required» instead of calling `exit(0)`;
/// - at launch the chosen family's faces are read once from CoreText (weight, width, italic, Cyrillic)
///   and every (weight, italic) is resolved to a face; nothing is registered, nothing is read from disk;
/// - fonts reach the app through `Font` (MTFontHooks) and the legacy `TGFont`, from a cache keyed by
///   (size, weight, italic, monospaced digits): no work per layout beyond a dictionary lookup.
enum MTFonts {
    /// Menu order of the iOS families: with Cyrillic first, then without (checked with CoreText on the
    /// same families; the «no Cyrillic» mark itself is computed on the device).
    static func source(_ family: MTFontFamily) -> MTFontSource? {
        switch family {
        case .system:
            return nil
        case .rounded:
            return .design(.rounded, properName: "SF Pro Rounded")
        case .expanded:
            return .systemWidth(.expanded, properName: "SF Pro Expanded")
        case .condensed:
            return .systemWidth(.condensed, properName: "SF Pro Condensed")
        case .serif:
            return .design(.serif, properName: "New York")
        case .monospaced:
            return .design(.monospaced, properName: "SF Mono")
        case .helveticaNeue:
            return .installed("Helvetica Neue")
        case .arial:
            return .installed("Arial")
        case .avenirNext:
            return .installed("Avenir Next")
        case .gillSans:
            return .installed("Gill Sans")
        case .trebuchet:
            return .installed("Trebuchet MS")
        case .verdana:
            return .installed("Verdana")
        case .georgia:
            return .installed("Georgia")
        case .timesNewRoman:
            return .installed("Times New Roman")
        case .palatino:
            return .installed("Palatino")
        case .baskerville:
            return .installed("Baskerville")
        case .charter:
            return .installed("Charter")
        case .cochin:
            return .installed("Cochin")
        case .hoeflerText:
            return .installed("Hoefler Text")
        case .iowanOldStyle:
            return .installed("Iowan Old Style")
        case .rockwell:
            return .installed("Rockwell")
        case .americanTypewriter:
            return .installed("American Typewriter")
        case .markerFelt:
            return .installed("Marker Felt")
        case .noteworthy:
            return .installed("Noteworthy")
        case .chalkboard:
            return .installed("Chalkboard SE")
        case .menlo:
            return .installed("Menlo")
        case .courierNew:
            return .installed("Courier New")
        case .futura:
            return .installed("Futura")
        case .optima:
            return .installed("Optima")
        case .didot:
            return .installed("Didot")
        case .bodoni:
            return .installed("Bodoni 72")
        }
    }

    static var designFamilies: [MTFontFamily] {
        return MTFontFamily.allCases.filter { family in
            switch MTFonts.source(family) {
            case .design?, .systemWidth?:
                return true
            default:
                return false
            }
        }
    }

    static var installedFamilies: [MTFontFamily] {
        return MTFontFamily.allCases.filter { family in
            if case .installed = MTFonts.source(family) {
                return true
            }
            return false
        }
    }

    // MARK: Launch

    /// The family currently applied (live-updated when `MTAppearanceSettings.fontFamily` changes).
    private(set) static var launchFamily: MTFontFamily = .system
    /// The custom font currently applied, if one is.
    private(set) static var launchCustomFont: MTCustomFont?
    /// The bundled MediaTok font currently applied, if one is.
    private(set) static var launchBundledFont: MTBundledFont?
    private static var launchSource: MTFontSource?
    /// Installed family: the face for each (weight, italic), index `weight.rawValue * 2 + (italic ? 1 : 0)`.
    /// Protected by `cacheLock`.
    private static var resolvedFaces: [MTResolvedFace] = []
    private static var fontSettingDisposable: Disposable?
    private static var cacheGeneration: Int = 0

    static func reloadActiveFont() {
        MTCustomFonts.cleanUp()
        let value = MTAppearanceSettings.fontFamily.value
        var nextFamily: MTFontFamily = .system
        var nextCustomFont: MTCustomFont?
        var nextBundledFont: MTBundledFont?
        var nextSource: MTFontSource?
        var nextFaces: [MTResolvedFace] = []

        if let customFont = MTCustomFonts.font(forSettingValue: value) {
            if let familyName = MTCustomFonts.registerForLaunch(customFont),
               let faces = MTFonts.resolveFaces(familyName: familyName) {
                nextFaces = faces
                nextCustomFont = customFont
                nextSource = .installed(familyName)
            } else {
                MTLog.warning("appearance", "custom font is unreadable, using the system font")
                MTCustomFonts.remove(customFont)
            }
        } else if let bundledFont = MTMediaTokFonts.font(forSettingValue: value) {
            if let familyName = MTMediaTokFonts.registerForLaunch(bundledFont),
               let faces = MTFonts.resolveFaces(familyName: familyName) {
                nextFaces = faces
                nextBundledFont = bundledFont
                nextSource = .installed(familyName)
            } else {
                MTLog.warning("appearance", "bundled font is unreadable, using the system font")
            }
        } else if MTCustomFonts.isCustomValue(value) || MTMediaTokFonts.isBundledValue(value) {
            // A removed custom font (or one from an imported settings file): the system font.
            MTAppearanceSettings.fontFamily.reset()
        } else {
            let family = MTFontFamily.resolved(value)
            if let familySource = MTFonts.source(family) {
                switch familySource {
                case let .design(design, _):
                    if UIFont.systemFont(ofSize: 17.0).fontDescriptor.withDesign(design) != nil {
                        nextFamily = family
                        nextSource = familySource
                    } else {
                        MTLog.warning("appearance", "system font design is not available, using the system font")
                    }
                case .systemWidth:
                    if #available(iOS 16.0, *) {
                        nextFamily = family
                        nextSource = familySource
                    } else {
                        MTLog.warning("appearance", "system font width variant requires iOS 16+, using the system font")
                    }
                case let .installed(name):
                    if let faces = MTFonts.resolveFaces(familyName: name) {
                        nextFamily = family
                        nextFaces = faces
                        nextSource = familySource
                    } else {
                        MTLog.warning("appearance", "font family is not installed, using the system font")
                    }
                }
            }
        }

        MTFonts.cacheLock.lock()
        MTFonts.launchFamily = nextFamily
        MTFonts.launchCustomFont = nextCustomFont
        MTFonts.launchBundledFont = nextBundledFont
        MTFonts.launchSource = nextSource
        MTFonts.resolvedFaces = nextFaces
        MTFonts.cache.removeAll()
        MTFonts.cacheGeneration &+= 1
        MTFonts.cacheLock.unlock()
    }

    static func register() {
        MTFonts.reloadActiveFont()

        MTFontHooks.font.register({ request in
            return MTFonts.font(for: request)
        }, order: 100)
        TGFontSetSubstitution({ size, weight, italic in
            // TGFont weights: 0 regular, 1 light, 2 medium, 3 semibold, 4 bold.
            let fontWeight: MTFontWeight
            switch weight {
            case 1:
                fontWeight = .light
            case 2:
                fontWeight = .medium
            case 3:
                fontWeight = .semibold
            case 4:
                fontWeight = .bold
            default:
                fontWeight = .regular
            }
            return MTFonts.font(size: size, weight: fontWeight, italic: italic, monospacedDigits: false)
        })

        var lastAppliedValue = MTAppearanceSettings.fontFamily.value
        MTFonts.fontSettingDisposable?.dispose()
        MTFonts.fontSettingDisposable = (MTAppearanceSettings.fontFamily.signal
        |> deliverOnMainQueue).start(next: { newValue in
            if newValue == lastAppliedValue {
                return
            }
            lastAppliedValue = newValue
            MTFonts.reloadActiveFont()
            MTThemeHooks.invalidate()
        })
    }

    /// One CoreText pass over the family's faces (≤ 14), then the nearest face for every
    /// (weight, italic). Faces without Latin letters (ornaments) are skipped; condensed or expanded
    /// faces and, in a family that has Cyrillic, faces without it are taken only when nothing closer
    /// exists — so heavy text in Avenir Next stays Cyrillic instead of falling back per letter.
    private static func resolveFaces(familyName: String) -> [MTResolvedFace]? {
        var faces: [MTFontFace] = []
        for name in UIFont.fontNames(forFamilyName: familyName).sorted() {
            let font = CTFontCreateWithName(name as CFString, 17.0, nil)
            guard MTFonts.covers(font, characters: [0x0041, 0x0061]) else {
                continue
            }
            let traits = CTFontCopyTraits(font) as NSDictionary
            let weight = (traits[kCTFontWeightTrait as String] as? NSNumber)?.doubleValue ?? 0.0
            let width = (traits[kCTFontWidthTrait as String] as? NSNumber)?.doubleValue ?? 0.0
            faces.append(MTFontFace(
                name: name,
                weight: CGFloat(weight),
                isItalic: CTFontGetSymbolicTraits(font).contains(.traitItalic),
                isStandardWidth: abs(width) < 0.01,
                hasCyrillic: MTFonts.hasCyrillic(font)
            ))
        }
        if faces.isEmpty {
            return nil
        }
        let familyHasCyrillic = faces.contains(where: { $0.hasCyrillic })
        var result: [MTResolvedFace] = []
        for weight in MTFontWeight.allCases {
            for italic in [false, true] {
                var best = faces[0]
                var bestScore = CGFloat.greatestFiniteMagnitude
                for face in faces {
                    var score = abs(face.weight - weight.value)
                    if face.isItalic != italic {
                        score += 2.0
                    }
                    if !face.isStandardWidth {
                        score += 1.0
                    }
                    if familyHasCyrillic && !face.hasCyrillic {
                        score += 0.5
                    }
                    if score < bestScore {
                        best = face
                        bestScore = score
                    }
                }
                // No italic face in the family (Marker Felt, Noteworthy…): a slanted upright one, so
                // italic in messages stays visible.
                result.append(MTResolvedFace(name: best.name, isOblique: italic && !best.isItalic))
            }
        }
        return result
    }

    static func covers(_ font: CTFont, characters: [UniChar]) -> Bool {
        var characters = characters
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        return CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count)
    }

    /// «Ж ж Я я».
    static func hasCyrillic(_ font: CTFont) -> Bool {
        return MTFonts.covers(font, characters: [0x0416, 0x0436, 0x042F, 0x044F])
    }

    // MARK: Fonts

    private static let cacheLock = NSLock()
    private static var cache: [Int: UIFont] = [:]

    static func font(for request: MTFontRequest) -> UIFont? {
        switch request.kind {
        case .monospace:
            return nil
        case .composed:
            switch request.design {
            case .regular, .round:
                break
            case .serif, .monospace, .camera:
                return nil
            }
            let weight: MTFontWeight
            switch request.weight {
            case .thin:
                weight = .thin
            case .light:
                weight = .light
            case .regular:
                weight = .regular
            case .medium:
                weight = .medium
            case .semibold:
                weight = .semibold
            case .bold:
                weight = .bold
            case .heavy:
                weight = .heavy
            }
            return MTFonts.font(size: request.size, weight: weight, italic: request.traits.contains(.italic), monospacedDigits: request.traits.contains(.monospacedNumbers))
        case .regular:
            return MTFonts.font(size: request.size, weight: .regular, italic: false, monospacedDigits: false)
        case .light:
            return MTFonts.font(size: request.size, weight: .light, italic: false, monospacedDigits: false)
        case .italic:
            return MTFonts.font(size: request.size, weight: .regular, italic: true, monospacedDigits: false)
        case .medium:
            return MTFonts.font(size: request.size, weight: .medium, italic: false, monospacedDigits: false)
        case .semibold:
            return MTFonts.font(size: request.size, weight: .semibold, italic: false, monospacedDigits: false)
        case .bold:
            return MTFonts.font(size: request.size, weight: .bold, italic: false, monospacedDigits: false)
        case .heavy:
            return MTFonts.font(size: request.size, weight: .heavy, italic: false, monospacedDigits: false)
        case .semiboldItalic:
            return MTFonts.font(size: request.size, weight: .semibold, italic: true, monospacedDigits: false)
        case .mediumItalic:
            return MTFonts.font(size: request.size, weight: .medium, italic: true, monospacedDigits: false)
        }
    }

    static func font(size: CGFloat, weight: MTFontWeight, italic: Bool, monospacedDigits: Bool) -> UIFont? {
        guard size.isFinite, size > 0.0, size < 10000.0 else {
            return nil
        }
        let key = (Int(size * 100.0) << 5) | (weight.rawValue << 2) | (italic ? 2 : 0) | (monospacedDigits ? 1 : 0)
        MTFonts.cacheLock.lock()
        guard let source = MTFonts.launchSource else {
            MTFonts.cacheLock.unlock()
            return nil
        }
        if let font = MTFonts.cache[key] {
            MTFonts.cacheLock.unlock()
            return font
        }
        let facesSnapshot = MTFonts.resolvedFaces
        let generation = MTFonts.cacheGeneration
        MTFonts.cacheLock.unlock()

        var descriptor: UIFontDescriptor
        switch source {
        case let .design(design, _):
            descriptor = UIFont.systemFont(ofSize: size, weight: weight.uiWeight).fontDescriptor
            if let designed = descriptor.withDesign(design) {
                descriptor = designed
            }
            if italic, let slanted = descriptor.withSymbolicTraits(descriptor.symbolicTraits.union(.traitItalic)) {
                descriptor = slanted
            }
        case let .systemWidth(widthKind, _):
            if #available(iOS 16.0, *) {
                let uiWidth: UIFont.Width = (widthKind == .expanded) ? .expanded : .condensed
                descriptor = UIFont.systemFont(ofSize: size, weight: weight.uiWeight, width: uiWidth).fontDescriptor
            } else {
                descriptor = UIFont.systemFont(ofSize: size, weight: weight.uiWeight).fontDescriptor
            }
            if italic, let slanted = descriptor.withSymbolicTraits(descriptor.symbolicTraits.union(.traitItalic)) {
                descriptor = slanted
            }
        case .installed:
            let index = weight.rawValue * 2 + (italic ? 1 : 0)
            guard index < facesSnapshot.count else {
                return nil
            }
            let face = facesSnapshot[index]
            guard let base = UIFont(name: face.name, size: size) else {
                return nil
            }
            descriptor = base.fontDescriptor
            if face.isOblique {
                descriptor = descriptor.addingAttributes([
                    .matrix: NSValue(cgAffineTransform: CGAffineTransform(a: 1.0, b: 0.0, c: 0.2, d: 1.0, tx: 0.0, ty: 0.0))
                ])
            }
        }
        if monospacedDigits {
            descriptor = descriptor.addingAttributes([
                .featureSettings: [[
                    UIFontDescriptor.FeatureKey.type.rawValue: kNumberSpacingType,
                    UIFontDescriptor.FeatureKey.selector.rawValue: kMonospacedNumbersSelector
                ]]
            ])
        }
        let font = UIFont(descriptor: descriptor, size: size)

        MTFonts.cacheLock.lock()
        if MTFonts.cacheGeneration == generation {
            MTFonts.cache[key] = font
        }
        MTFonts.cacheLock.unlock()
        return font
    }

    // MARK: Menu (main thread)

    private static var sampleCache: [String: UIImage] = [:]
    private static var menuFaceCache: [MTFontFamily: MTMenuFace] = [:]

    static func clearTransientCaches(aggressive: Bool) {
        MTFonts.cacheLock.lock()
        if aggressive {
            MTFonts.cache.removeAll()
        }
        MTFonts.cacheLock.unlock()
        MTMediaTokFonts.clearMenuFontCache()
        let clearMain = {
            MTFonts.sampleCache.removeAll()
            if aggressive {
                MTFonts.menuFaceCache.removeAll()
            }
        }
        if Thread.isMainThread {
            clearMain()
        } else {
            DispatchQueue.main.async(execute: clearMain)
        }
    }

    /// The family's regular face as the menu needs it: one CoreText lookup per family, cached for the
    /// life of the process (the set of installed fonts does not change while the app runs).
    private static func menuFace(_ family: MTFontFamily) -> MTMenuFace {
        if let cached = MTFonts.menuFaceCache[family] {
            return cached
        }
        let face: MTMenuFace
        switch MTFonts.source(family) {
        case .none:
            face = MTMenuFace(isAvailable: true, hasCyrillic: true, descriptor: UIFont.systemFont(ofSize: 20.0).fontDescriptor)
        case let .design(design, _)?:
            if let descriptor = UIFont.systemFont(ofSize: 20.0).fontDescriptor.withDesign(design) {
                face = MTMenuFace(isAvailable: true, hasCyrillic: MTFonts.hasCyrillic(UIFont(descriptor: descriptor, size: 20.0) as CTFont), descriptor: descriptor)
            } else {
                face = MTMenuFace(isAvailable: false, hasCyrillic: false, descriptor: nil)
            }
        case let .systemWidth(widthKind, _)?:
            if #available(iOS 16.0, *) {
                let uiWidth: UIFont.Width = (widthKind == .expanded) ? .expanded : .condensed
                let font = UIFont.systemFont(ofSize: 20.0, weight: .regular, width: uiWidth)
                face = MTMenuFace(isAvailable: true, hasCyrillic: MTFonts.hasCyrillic(font as CTFont), descriptor: font.fontDescriptor)
            } else {
                face = MTMenuFace(isAvailable: false, hasCyrillic: false, descriptor: nil)
            }
        case let .installed(name)?:
            if UIFont.fontNames(forFamilyName: name).isEmpty {
                face = MTMenuFace(isAvailable: false, hasCyrillic: false, descriptor: nil)
            } else {
                let descriptor = UIFontDescriptor(fontAttributes: [.family: name])
                face = MTMenuFace(isAvailable: true, hasCyrillic: MTFonts.hasCyrillic(UIFont(descriptor: descriptor, size: 20.0) as CTFont), descriptor: descriptor)
            }
        }
        MTFonts.menuFaceCache[family] = face
        return face
    }

    /// Not every iOS version carries every family: a missing one has no row.
    static func isAvailable(_ family: MTFontFamily) -> Bool {
        return MTFonts.menuFace(family).isAvailable
    }

    static func hasCyrillic(_ family: MTFontFamily) -> Bool {
        return MTFonts.menuFace(family).hasCyrillic
    }

    /// The choice the menu shows: the stored family, or the system font when the value is unknown
    /// (a removed font) or the family is missing on this device — exactly what `register()` applies.
    /// `.system` while a custom font is chosen: check `selectedCustomFont` first.
    static var selectedFamily: MTFontFamily {
        let family = MTFontFamily.resolved(MTAppearanceSettings.fontFamily.value)
        return MTFonts.isAvailable(family) ? family : .system
    }

    static var selectedCustomFont: MTCustomFont? {
        return MTCustomFonts.font(forSettingValue: MTAppearanceSettings.fontFamily.value)
    }

    static var selectedBundledFont: MTBundledFont? {
        return MTMediaTokFonts.font(forSettingValue: MTAppearanceSettings.fontFamily.value)
    }

    /// Font changes apply live through `MTThemeHooks.invalidate()`.
    static var needsRestart: Bool {
        return false
    }

    /// The name of the chosen font (the font row's value in «Сообщения»).
    static var selectedDisplayName: String {
        if let selectedCustomFont = MTFonts.selectedCustomFont {
            return selectedCustomFont.familyName
        }
        if let selectedBundledFont = MTFonts.selectedBundledFont {
            return selectedBundledFont.displayName
        }
        return MTFonts.displayName(MTFonts.selectedFamily)
    }

    /// A sample of a bundled MediaTok font, drawn from its bundle file. Cached per (slug, color, text).
    static func sampleImage(bundledFont: MTBundledFont, color: UIColor) -> UIImage? {
        let sample = MTStrings.Appearance.Font.sample
        let cacheKey = "bundled_\(bundledFont.slug)_\(color.argb)_\(sample)"
        if let image = MTFonts.sampleCache[cacheKey] {
            return image
        }
        guard let font = MTMediaTokFonts.menuFont(bundledFont, size: 20.0) else {
            return nil
        }
        let image = MTFonts.renderSample(sample, font: font, color: color)
        MTFonts.sampleCache[cacheKey] = image
        return image
    }

    /// A sample of a custom font, drawn from its file. Cached per (file, color, text).
    static func sampleImage(customFont: MTCustomFont, color: UIColor) -> UIImage? {
        let sample = MTStrings.Appearance.Font.sample
        let cacheKey = "custom_\(customFont.fileName)_\(color.argb)_\(sample)"
        if let image = MTFonts.sampleCache[cacheKey] {
            return image
        }
        guard let font = MTCustomFonts.menuFont(customFont, size: 20.0) else {
            return nil
        }
        let image = MTFonts.renderSample(sample, font: font, color: color)
        MTFonts.sampleCache[cacheKey] = image
        return image
    }

    static func hasCyrillic(_ customFont: MTCustomFont) -> Bool {
        guard let font = MTCustomFonts.menuFont(customFont, size: 20.0) else {
            return false
        }
        return MTFonts.hasCyrillic(font as CTFont)
    }

    private static func renderSample(_ sample: String, font: UIFont, color: UIColor) -> UIImage {
        let text = NSAttributedString(string: sample, attributes: [.font: font, .foregroundColor: color])
        let size = CGSize(width: 64.0, height: 28.0)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            let bounds = text.boundingRect(with: size, options: [.usesLineFragmentOrigin], context: nil)
            text.draw(at: CGPoint(x: 0.0, y: floor((size.height - bounds.height) / 2.0)))
        }
    }

    /// A sample of a family for the menu, drawn with the family's regular face. Cached per
    /// (family, color, text).
    static func sampleImage(family: MTFontFamily, color: UIColor) -> UIImage? {
        let sample = MTStrings.Appearance.Font.sample
        let cacheKey = "\(family.rawValue)_\(color.argb)_\(sample)"
        if let image = MTFonts.sampleCache[cacheKey] {
            return image
        }
        guard let descriptor = MTFonts.menuFace(family).descriptor else {
            return nil
        }
        let image = MTFonts.renderSample(sample, font: UIFont(descriptor: descriptor, size: 20.0), color: color)
        MTFonts.sampleCache[cacheKey] = image
        return image
    }

    static func displayName(_ family: MTFontFamily) -> String {
        switch family {
        case .system:
            return MTStrings.Appearance.Font.system
        case .rounded:
            return MTStrings.Appearance.Font.rounded
        case .expanded:
            return "Широкий Apple"
        case .condensed:
            return "Компактный Apple"
        case .serif:
            return MTStrings.Appearance.Font.serif
        case .monospaced:
            return MTStrings.Appearance.Font.monospaced
        default:
            if case let .installed(name)? = MTFonts.source(family) {
                return name
            }
            return family.rawValue
        }
    }

    /// Apple's name of the system font or of its design (shown as is in every language); nil for an
    /// installed family, whose title already is its name.
    static func properName(_ family: MTFontFamily) -> String? {
        if family == .system {
            return "SF Pro"
        }
        switch MTFonts.source(family) {
        case let .design(_, properName)?, let .systemWidth(_, properName)?:
            return properName
        default:
            return nil
        }
    }

    /// The row's second line: the proper name of a system design, and «no Cyrillic» where Russian
    /// text would fall back to the system font letter by letter.
    static func detail(_ family: MTFontFamily) -> String? {
        var parts: [String] = []
        if let properName = MTFonts.properName(family) {
            parts.append(properName)
        }
        if !MTFonts.hasCyrillic(family) {
            parts.append(MTStrings.Appearance.Font.noCyrillic)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

enum MTFontWeight: Int, CaseIterable {
    case thin = 0
    case light
    case regular
    case medium
    case semibold
    case bold
    case heavy

    var uiWeight: UIFont.Weight {
        switch self {
        case .thin:
            return .thin
        case .light:
            return .light
        case .regular:
            return .regular
        case .medium:
            return .medium
        case .semibold:
            return .semibold
        case .bold:
            return .bold
        case .heavy:
            return .heavy
        }
    }

    /// CoreText's normalized weight (`kCTFontWeightTrait`, the same scale as `UIFont.Weight`).
    var value: CGFloat {
        return self.uiWeight.rawValue
    }
}

private struct MTFontFace {
    let name: String
    let weight: CGFloat
    let isItalic: Bool
    let isStandardWidth: Bool
    let hasCyrillic: Bool
}

private struct MTResolvedFace {
    let name: String
    /// Italic was asked for and the family has none: the face is slanted by a matrix.
    let isOblique: Bool
}

private struct MTMenuFace {
    let isAvailable: Bool
    let hasCyrillic: Bool
    let descriptor: UIFontDescriptor?
}
