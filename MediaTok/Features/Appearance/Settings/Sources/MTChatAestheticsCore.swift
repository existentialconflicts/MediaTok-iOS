import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import MTCore

public enum MTChatBubbleRenderMode: String, CaseIterable, Equatable, Sendable {
    case gradient = "gradient"
    case glass = "glass"

    public static func resolved(_ raw: String) -> MTChatBubbleRenderMode {
        return MTChatBubbleRenderMode(rawValue: raw) ?? .gradient
    }
}

public struct MTChatAestheticStyleSpec: Equatable, Sendable {
    public enum Brand: String, Equatable, Sendable {
        case standard
        case apple
        case google
    }

    public let id: String
    public let brand: Brand
    public let title: String
    public let subtitle: String
    public let outgoingStopsRGB: [UInt32]
    public let accentRGB: UInt32
    public let incomingDarkRGB: UInt32
    public let incomingLightRGB: UInt32
    public let outgoingTextRGB: UInt32
    public let outgoingSecondaryAlpha: Double
}

public enum MTChatAestheticsCore {
    public static let didChangeNotification = Notification.Name("mediatok_chat_aesthetics_changed_v1")
    private static let peerMapDefaultsKey = "mediatok_wallpaper4k_peers_v1"

    public static let maxPixelDimension: Int = 3840

    public static let allStyles: [MTChatAestheticStyleSpec] = [
        MTChatAestheticStyleSpec(
            id: "off",
            brand: .standard,
            title: "Стандартная тема Telegram",
            subtitle: "Базовые цвета текущей темы без обработки бабблов",
            outgoingStopsRGB: [],
            accentRGB: 0x0A84FF,
            incomingDarkRGB: 0x1C1C22,
            incomingLightRGB: 0xFFFFFF,
            outgoingTextRGB: 0xFFFFFF,
            outgoingSecondaryAlpha: 0.76
        ),
        // Apple Signature Collection
        MTChatAestheticStyleSpec(
            id: "apple_sakura_sky",
            brand: .apple,
            title: "Apple Sakura & Sky",
            subtitle: "Небесно-голубой, чистый ирис и розовая сакура без серой дымки",
            outgoingStopsRGB: [0x218BFF, 0x6266F5, 0xD85098],
            accentRGB: 0x4C8DFF,
            incomingDarkRGB: 0x171922,
            incomingLightRGB: 0xF4F6FB,
            outgoingTextRGB: 0xFFFFFF,
            outgoingSecondaryAlpha: 0.82
        ),
        MTChatAestheticStyleSpec(
            id: "apple_imessage",
            brand: .apple,
            title: "Apple iMessage Blue",
            subtitle: "Фирменный глубокий синий градиент iOS с оптическим объёмом",
            outgoingStopsRGB: [0x309CFF, 0x0A84FF, 0x005EE6],
            accentRGB: 0x0A84FF,
            incomingDarkRGB: 0x1C1C21,
            incomingLightRGB: 0xEFEFF4,
            outgoingTextRGB: 0xFFFFFF,
            outgoingSecondaryAlpha: 0.80
        ),
        MTChatAestheticStyleSpec(
            id: "apple_indigo_aurora",
            brand: .apple,
            title: "Apple Indigo Pro",
            subtitle: "Спокойный полуночный индиго и мягкий фиолетовый тон",
            outgoingStopsRGB: [0x4568F2, 0x5E5CE6, 0x8A4FE0],
            accentRGB: 0x6E6BF2,
            incomingDarkRGB: 0x181923,
            incomingLightRGB: 0xF3F4FA,
            outgoingTextRGB: 0xFFFFFF,
            outgoingSecondaryAlpha: 0.80
        ),
        MTChatAestheticStyleSpec(
            id: "apple_obsidian",
            brand: .apple,
            title: "Apple Titanium Obsidian",
            subtitle: "Тёмный титановый минимализм, весь акцент на твоих 4K-обоях",
            outgoingStopsRGB: [0x323540, 0x23262F, 0x181A21],
            accentRGB: 0x64AEFF,
            incomingDarkRGB: 0x14161B,
            incomingLightRGB: 0xF2F4F8,
            outgoingTextRGB: 0xF8F9FC,
            outgoingSecondaryAlpha: 0.74
        ),
        // Google Signature Collection
        MTChatAestheticStyleSpec(
            id: "google_gemini",
            brand: .google,
            title: "Google Gemini Aurora",
            subtitle: "Эталонный перцептивный переход Google: сапфир, индиго и фламинго",
            outgoingStopsRGB: [0x2979FF, 0x7056F5, 0xC648D9, 0xE04D8A],
            accentRGB: 0x6889FF,
            incomingDarkRGB: 0x171922,
            incomingLightRGB: 0xF4F6FC,
            outgoingTextRGB: 0xFFFFFF,
            outgoingSecondaryAlpha: 0.82
        ),
        MTChatAestheticStyleSpec(
            id: "google_material_ocean",
            brand: .google,
            title: "Google Material Ocean",
            subtitle: "Чистый лазурно-сапфировый градиент Pixel Material You",
            outgoingStopsRGB: [0x0999E2, 0x2563EB, 0x4945DF],
            accentRGB: 0x3898FF,
            incomingDarkRGB: 0x161A22,
            incomingLightRGB: 0xF2F6FC,
            outgoingTextRGB: 0xFFFFFF,
            outgoingSecondaryAlpha: 0.80
        ),
        MTChatAestheticStyleSpec(
            id: "google_material_rose",
            brand: .google,
            title: "Google Material Blossom",
            subtitle: "Тёплый рубиново-сакуровый тон без кислотного неона",
            outgoingStopsRGB: [0xB84586, 0xCF4A72, 0xDA5E56],
            accentRGB: 0xE86F9A,
            incomingDarkRGB: 0x1D171D,
            incomingLightRGB: 0xFAF3F6,
            outgoingTextRGB: 0xFFFFFF,
            outgoingSecondaryAlpha: 0.80
        ),
        MTChatAestheticStyleSpec(
            id: "google_labs_mono",
            brand: .google,
            title: "Google Labs Monochrome",
            subtitle: "Строгая графитовая эстетика Google Labs без лишних красок",
            outgoingStopsRGB: [0x262932, 0x181A20, 0x121317],
            accentRGB: 0x9AA0AC,
            incomingDarkRGB: 0x141519,
            incomingLightRGB: 0xEFF2F7,
            outgoingTextRGB: 0xF8F9FC,
            outgoingSecondaryAlpha: 0.72
        )
    ]

    public static func style(for id: String) -> MTChatAestheticStyleSpec {
        return allStyles.first(where: { $0.id == id }) ?? allStyles[0]
    }

    public static var activeStyle: MTChatAestheticStyleSpec {
        return style(for: MTAppearanceSettings.aestheticsStyle.value)
    }

    public static var activeBubbleMode: MTChatBubbleRenderMode {
        return MTChatBubbleRenderMode.resolved(MTAppearanceSettings.aestheticsBubbleMode.value)
    }

    public static var isBubbleEngineActive: Bool {
        return activeStyle.id != "off"
    }

    // MARK: - 4K Wallpaper Vault (Global + Per-Chat)

    private final class LockBox<T>: @unchecked Sendable {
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

    private struct VaultState {
        var cachedPeerMap: [String: String]?
        var peerMapRevision: Int = 0
        var gradientTextureCache: [String: CGImage] = [:]
    }

    private final class CGImageBox: @unchecked Sendable {
        let image: CGImage
        init(_ image: CGImage) {
            self.image = image
        }
    }

    private final class WallpaperCacheBox: @unchecked Sendable {
        let cache: NSCache<NSString, CGImageBox>
        init() {
            let c = NSCache<NSString, CGImageBox>()
            c.countLimit = 4
            c.totalCostLimit = 96 * 1024 * 1024
            self.cache = c
        }
    }

    private static let vaultState = LockBox(VaultState())
    private static let wallpaperCacheBox = WallpaperCacheBox()

    public static func clearMemoryCaches() {
        wallpaperCacheBox.cache.removeAllObjects()
        vaultState.withLock { state in
            state.gradientTextureCache.removeAll()
        }
    }

    public static func vaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("mediatok/wallpaper4k", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func globalFileURL() -> URL {
        return vaultDirectory().appendingPathComponent("global_4k.jpg")
    }

    private static func loadPeerMap(in state: inout VaultState) -> [String: String] {
        if let cached = state.cachedPeerMap {
            return cached
        }
        let stored = (UserDefaults.standard.dictionary(forKey: peerMapDefaultsKey) as? [String: String]) ?? [:]
        state.cachedPeerMap = stored
        return stored
    }

    public static var hasGlobalWallpaperFile: Bool {
        return FileManager.default.fileExists(atPath: globalFileURL().path)
    }

    public static var isGlobalWallpaperActive: Bool {
        return MTAppearanceSettings.wallpaper4kEnabled.value && MTAppearanceSettings.wallpaper4kVersion.value > 0 && hasGlobalWallpaperFile
    }

    public static func hasPeerWallpaper(peerIdInt64: Int64) -> Bool {
        let key = "\(peerIdInt64)"
        let fileName = vaultState.withLock { state in
            loadPeerMap(in: &state)[key]
        }
        guard let fileName, !fileName.isEmpty else {
            return false
        }
        return FileManager.default.fileExists(atPath: vaultDirectory().appendingPathComponent(fileName).path)
    }

    public static func resolvedWallpaperURL(peerIdInt64: Int64?) -> URL? {
        if let peerIdInt64 {
            let key = "\(peerIdInt64)"
            let fileName = vaultState.withLock { state in
                loadPeerMap(in: &state)[key]
            }
            if let fileName, !fileName.isEmpty {
                let url = vaultDirectory().appendingPathComponent(fileName)
                if FileManager.default.fileExists(atPath: url.path) {
                    return url
                }
            }
        }
        if isGlobalWallpaperActive {
            let url = globalFileURL()
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }

    public static func currentWallpaperRevisionToken(peerIdInt64: Int64?) -> String {
        let (peerRev, peerFile) = vaultState.withLock { state -> (Int, String) in
            let file = peerIdInt64.flatMap { loadPeerMap(in: &state)["\($0)"] } ?? ""
            return (state.peerMapRevision, file)
        }
        let globalEnabled = MTAppearanceSettings.wallpaper4kEnabled.value ? 1 : 0
        let globalVer = MTAppearanceSettings.wallpaper4kVersion.value
        let tilt = MTAppearanceSettings.wallpaper4kTilt.value ? 1 : 0
        let dim = MTAppearanceSettings.wallpaper4kSoftDim.value ? 1 : 0
        return "g\(globalEnabled)_\(globalVer)_t\(tilt)_d\(dim)_p\(peerRev)_\(peerFile)"
    }

    public static func cachedWallpaperCGImage(for url: URL) -> CGImage? {
        let key = wallpaperCacheKey(for: url)
        return wallpaperCacheBox.cache.object(forKey: key)?.image
    }

    public static func decodeWallpaperCGImageSync(for url: URL) -> CGImage? {
        let key = wallpaperCacheKey(for: url)
        if let hit = wallpaperCacheBox.cache.object(forKey: key)?.image {
            return hit
        }
        let decoded: CGImage? = autoreleasepool {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
                return nil
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelDimension,
                kCGImageSourceShouldCacheImmediately: true
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        if let decoded {
            let cost = max(1, decoded.width * decoded.height * 4)
            wallpaperCacheBox.cache.setObject(CGImageBox(decoded), forKey: key, cost: cost)
        }
        return decoded
    }

    private static func wallpaperCacheKey(for url: URL) -> NSString {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let mtime = Int64(((attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0.0) * 1000.0)
        return "\(url.path)#\(size)#\(mtime)" as NSString
    }

    @discardableResult
    public static func saveGlobalWallpaper4k(imageData: Data) -> (width: Int, height: Int)? {
        guard let dims = write4kNormalizedJpeg(imageData: imageData, destination: globalFileURL()) else {
            return nil
        }
        let nextVer = MTAppearanceSettings.wallpaper4kVersion.value + 1
        MTAppearanceSettings.wallpaper4kVersion.set(nextVer)
        MTAppearanceSettings.wallpaper4kEnabled.set(true)
        notifyChanged()
        return dims
    }

    public static func removeGlobalWallpaper4k() {
        try? FileManager.default.removeItem(at: globalFileURL())
        MTAppearanceSettings.wallpaper4kEnabled.set(false)
        MTAppearanceSettings.wallpaper4kVersion.set(0)
        wallpaperCacheBox.cache.removeAllObjects()
        notifyChanged()
    }

    @discardableResult
    public static func savePeerWallpaper4k(imageData: Data, peerIdInt64: Int64) -> (width: Int, height: Int)? {
        let key = "\(peerIdInt64)"
        let fileName = "peer_\(peerIdInt64)_\(Int(Date().timeIntervalSince1970)).jpg"
        let dst = vaultDirectory().appendingPathComponent(fileName)
        guard let dims = write4kNormalizedJpeg(imageData: imageData, destination: dst) else {
            return nil
        }
        let oldFileToDelete = vaultState.withLock { state -> String? in
            var map = loadPeerMap(in: &state)
            let old = map[key]
            map[key] = fileName
            state.cachedPeerMap = map
            state.peerMapRevision &+= 1
            UserDefaults.standard.set(map, forKey: peerMapDefaultsKey)
            return old
        }

        if let oldFileToDelete, oldFileToDelete != fileName {
            try? FileManager.default.removeItem(at: vaultDirectory().appendingPathComponent(oldFileToDelete))
        }
        notifyChanged()
        return dims
    }

    public static func removePeerWallpaper4k(peerIdInt64: Int64) {
        let key = "\(peerIdInt64)"
        let oldFileToDelete = vaultState.withLock { state -> String? in
            var map = loadPeerMap(in: &state)
            let old = map.removeValue(forKey: key)
            state.cachedPeerMap = map
            state.peerMapRevision &+= 1
            UserDefaults.standard.set(map, forKey: peerMapDefaultsKey)
            return old
        }

        if let oldFileToDelete {
            try? FileManager.default.removeItem(at: vaultDirectory().appendingPathComponent(oldFileToDelete))
        }
        notifyChanged()
    }

    public static func peerWallpaperDimensionsText(peerIdInt64: Int64?) -> String? {
        guard let url = resolvedWallpaperURL(peerIdInt64: peerIdInt64),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int else {
            return nil
        }
        return "\(w)x\(h)"
    }

    private static func write4kNormalizedJpeg(imageData: Data, destination: URL) -> (width: Int, height: Int)? {
        return autoreleasepool {
            guard let source = CGImageSourceCreateWithData(imageData as CFData, nil) else {
                return nil
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelDimension,
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                return nil
            }
            let tempURL = destination.deletingLastPathComponent().appendingPathComponent("tmp_\(UUID().uuidString).jpg")
            guard let dest = CGImageDestinationCreateWithURL(tempURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
                return nil
            }
            let encodeProps: [CFString: Any] = [
                kCGImageDestinationLossyCompressionQuality: 0.96
            ]
            CGImageDestinationAddImage(dest, cgImage, encodeProps as CFDictionary)
            guard CGImageDestinationFinalize(dest) else {
                try? FileManager.default.removeItem(at: tempURL)
                return nil
            }
            if FileManager.default.fileExists(atPath: destination.path) {
                try? FileManager.default.removeItem(at: destination)
            }
            do {
                try FileManager.default.moveItem(at: tempURL, to: destination)
                return (cgImage.width, cgImage.height)
            } catch {
                try? FileManager.default.removeItem(at: tempURL)
                return nil
            }
        }
    }

    public static func notifyChanged() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    // MARK: - Perceptual OKLab / OKLCH Color Science & Cached 2D Bubble Textures

    private struct OKLCH {
        var l: Double
        var c: Double
        var h: Double
    }

    @inline(__always)
    private static func srgbToLinear(_ x: Double) -> Double {
        if x <= 0.04045 {
            return x / 12.92
        }
        return pow((x + 0.055) / 1.055, 2.4)
    }

    @inline(__always)
    private static func linearToSrgb(_ x: Double) -> Double {
        let clamped = min(1.0, max(0.0, x))
        if clamped <= 0.0031308 {
            return 12.92 * clamped
        }
        return 1.055 * pow(clamped, 1.0 / 2.4) - 0.055
    }

    private static func rgbToOKLCH(_ rgb: UInt32) -> OKLCH {
        let sr = Double((rgb >> 16) & 0xFF) / 255.0
        let sg = Double((rgb >> 8) & 0xFF) / 255.0
        let sb = Double(rgb & 0xFF) / 255.0

        let r = srgbToLinear(sr)
        let g = srgbToLinear(sg)
        let b = srgbToLinear(sb)

        let l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
        let m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
        let s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b

        let l_ = cbrt(max(0.0, l))
        let m_ = cbrt(max(0.0, m))
        let s_ = cbrt(max(0.0, s))

        let okL = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
        let okA = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
        let okB = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_

        let chroma = hypot(okA, okB)
        let hue = chroma < 1e-5 ? 0.0 : atan2(okB, okA)
        return OKLCH(l: okL, c: chroma, h: hue)
    }

    private static func oklchToPremultipliedRGBA(_ color: OKLCH, alpha: Double) -> (UInt8, UInt8, UInt8, UInt8) {
        let clampedL = min(1.0, max(0.0, color.l))
        var chroma = max(0.0, color.c)
        var lr = 0.0
        var lg = 0.0
        var lb = 0.0

        for _ in 0 ..< 4 {
            let okA = chroma * cos(color.h)
            let okB = chroma * sin(color.h)

            let l_ = clampedL + 0.3963377774 * okA + 0.2158037573 * okB
            let m_ = clampedL - 0.1055613458 * okA - 0.0638541728 * okB
            let s_ = clampedL - 0.0894841775 * okA - 1.2914855480 * okB

            let l = l_ * l_ * l_
            let m = m_ * m_ * m_
            let s = s_ * s_ * s_

            lr = +4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
            lg = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
            lb = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s

            if lr >= -0.002 && lr <= 1.002 && lg >= -0.002 && lg <= 1.002 && lb >= -0.002 && lb <= 1.002 {
                break
            }
            chroma *= 0.88
        }

        let a = min(1.0, max(0.0, alpha))
        let sr = linearToSrgb(lr) * a
        let sg = linearToSrgb(lg) * a
        let sb = linearToSrgb(lb) * a

        let r8 = UInt8(min(255, max(0, Int((sr * 255.0).rounded()))))
        let g8 = UInt8(min(255, max(0, Int((sg * 255.0).rounded()))))
        let b8 = UInt8(min(255, max(0, Int((sb * 255.0).rounded()))))
        let a8 = UInt8(min(255, max(0, Int((a * 255.0).rounded()))))
        return (r8, g8, b8, a8)
    }

    private static func interpolateOKLCH(_ stops: [OKLCH], t rawT: Double) -> OKLCH {
        guard !stops.isEmpty else {
            return OKLCH(l: 0.5, c: 0.0, h: 0.0)
        }
        if stops.count == 1 {
            return stops[0]
        }
        let t = min(1.0, max(0.0, rawT))
        let scaled = t * Double(stops.count - 1)
        let idx = min(stops.count - 2, max(0, Int(floor(scaled))))
        let localT = scaled - Double(idx)
        // Hermite smoothstep eliminates visible Mach-band seams between multi-stop segments.
        let smoothT = localT * localT * (3.0 - 2.0 * localT)

        let c0 = stops[idx]
        let c1 = stops[idx + 1]
        let l = c0.l + (c1.l - c0.l) * smoothT
        let c = c0.c + (c1.c - c0.c) * smoothT

        let h: Double
        if c0.c < 1e-4 {
            h = c1.h
        } else if c1.c < 1e-4 {
            h = c0.h
        } else {
            var dh = c1.h - c0.h
            if dh > Double.pi {
                dh -= 2.0 * Double.pi
            } else if dh < -Double.pi {
                dh += 2.0 * Double.pi
            }
            h = c0.h + dh * smoothT
        }
        return OKLCH(l: l, c: c, h: h)
    }

    /// Generates (or fetches from memory cache) a silky 2D perceptual OKLCH bubble texture.
    public static func bubbleTextureCGImage(
        styleId: String,
        mode: MTChatBubbleRenderMode,
        incoming: Bool,
        isDarkTheme: Bool
    ) -> CGImage? {
        let spec = style(for: styleId)
        guard spec.id != "off" else {
            return nil
        }
        if incoming && mode != .glass {
            return nil
        }
        let cacheKey = "\(spec.id)#\(mode.rawValue)#\(incoming ? "in" : "out")#\(isDarkTheme ? "d" : "l")"
        if let existing = vaultState.withLock({ $0.gradientTextureCache[cacheKey] }) {
            return existing
        }

        let rgbStops: [UInt32]
        let alpha: Double
        let sheenStrength: Double

        if incoming {
            // Smoked obsidian translucent glass for incoming bubbles over 4K wallpaper:
            // always crisp and legible over both bright sky and dark artwork.
            rgbStops = [0x1D202A, 0x151821, 0x11131A]
            alpha = 0.66
            sheenStrength = 0.018
        } else {
            rgbStops = spec.outgoingStopsRGB
            alpha = (mode == .glass) ? 0.56 : 1.0
            sheenStrength = (mode == .glass) ? 0.032 : 0.024
        }

        let oklchStops = rgbStops.map(rgbToOKLCH)
        let side = 160
        let bytesPerRow = side * 4
        var pixels = [UInt8](repeating: 0, count: side * bytesPerRow)
        let inv = 1.0 / Double(side - 1)

        for y in 0 ..< side {
            let v = Double(y) * inv
            let rowOffset = y * bytesPerRow
            for x in 0 ..< side {
                let u = Double(x) * inv
                // Diagonal perceptual ramp across every bubble + soft upper-left optical luster
                let diag = min(1.0, max(0.0, 0.58 * u + 0.50 * v - 0.04))
                var sample = interpolateOKLCH(oklchStops, t: diag)
                let distTopLeft = hypot(u - 0.16, v - 0.12)
                let sheen = max(0.0, 1.0 - distTopLeft * 1.35) * sheenStrength
                sample.l = min(0.96, sample.l + sheen)

                let (r8, g8, b8, a8) = oklchToPremultipliedRGBA(sample, alpha: alpha)
                let p = rowOffset + x * 4
                pixels[p] = r8
                pixels[p + 1] = g8
                pixels[p + 2] = b8
                pixels[p + 3] = a8
            }
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo: UInt32 = (alpha >= 0.999)
            ? CGImageAlphaInfo.noneSkipLast.rawValue
            : CGImageAlphaInfo.premultipliedLast.rawValue

        var created: CGImage?
        pixels.withUnsafeMutableBytes { rawBuf in
            guard let baseAddress = rawBuf.baseAddress else { return }
            if let ctx = CGContext(
                data: baseAddress,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) {
                created = ctx.makeImage()
            }
        }

        if let created {
            vaultState.withLock { state in
                if state.gradientTextureCache.count >= 24 {
                    state.gradientTextureCache.removeAll()
                }
                state.gradientTextureCache[cacheKey] = created
            }
        }
        return created
    }

    /// Generates an 8-point perceptual OKLCH swatch array for preview icons or theme fallbacks.
    public static func perceptualMidpointRGB(for styleId: String) -> UInt32 {
        let spec = style(for: styleId)
        guard !spec.outgoingStopsRGB.isEmpty else {
            return spec.accentRGB
        }
        let stops = spec.outgoingStopsRGB.map(rgbToOKLCH)
        let mid = interpolateOKLCH(stops, t: 0.5)
        let (r, g, b, _) = oklchToPremultipliedRGBA(mid, alpha: 1.0)
        return (UInt32(r) << 16) | (UInt32(g) << 8) | UInt32(b)
    }
}
