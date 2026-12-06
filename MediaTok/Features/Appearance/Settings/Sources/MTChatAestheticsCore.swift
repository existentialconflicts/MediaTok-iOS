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
        case custom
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
    public let angleDegrees: Double
    public let glassAlpha: Double
    public let sheenStrength: Double
    public let isCustom: Bool

    public init(
        id: String,
        brand: Brand,
        title: String,
        subtitle: String,
        outgoingStopsRGB: [UInt32],
        accentRGB: UInt32,
        incomingDarkRGB: UInt32,
        incomingLightRGB: UInt32,
        outgoingTextRGB: UInt32,
        outgoingSecondaryAlpha: Double,
        angleDegrees: Double = 135.0,
        glassAlpha: Double = 0.56,
        sheenStrength: Double = 0.024,
        isCustom: Bool = false
    ) {
        self.id = id
        self.brand = brand
        self.title = title
        self.subtitle = subtitle
        self.outgoingStopsRGB = outgoingStopsRGB
        self.accentRGB = accentRGB
        self.incomingDarkRGB = incomingDarkRGB
        self.incomingLightRGB = incomingLightRGB
        self.outgoingTextRGB = outgoingTextRGB
        self.outgoingSecondaryAlpha = outgoingSecondaryAlpha
        self.angleDegrees = angleDegrees
        self.glassAlpha = glassAlpha
        self.sheenStrength = sheenStrength
        self.isCustom = isCustom
    }
}

public struct MTCustomAestheticTheme: Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var outgoingStopsRGB: [UInt32]
    public var angleDegrees: Double
    public var accentRGB: UInt32
    public var incomingDarkRGB: UInt32
    public var incomingLightRGB: UInt32
    public var outgoingTextRGB: UInt32
    public var glassAlpha: Double
    public var sheenStrength: Double

    public init(
        id: String,
        title: String,
        outgoingStopsRGB: [UInt32],
        angleDegrees: Double = 135.0,
        accentRGB: UInt32 = 0x4C8DFF,
        incomingDarkRGB: UInt32 = 0x171922,
        incomingLightRGB: UInt32 = 0xF4F6FB,
        outgoingTextRGB: UInt32 = 0xFFFFFF,
        glassAlpha: Double = 0.56,
        sheenStrength: Double = 0.024
    ) {
        self.id = id
        self.title = title
        self.outgoingStopsRGB = outgoingStopsRGB
        self.angleDegrees = angleDegrees
        self.accentRGB = accentRGB
        self.incomingDarkRGB = incomingDarkRGB
        self.incomingLightRGB = incomingLightRGB
        self.outgoingTextRGB = outgoingTextRGB
        self.glassAlpha = glassAlpha
        self.sheenStrength = sheenStrength
    }

    public func asStyleSpec() -> MTChatAestheticStyleSpec {
        let clampedStops = outgoingStopsRGB.isEmpty ? [0x2979FF, 0x7056F5] : Array(outgoingStopsRGB.prefix(4))
        let angleInt = Int(angleDegrees.rounded())
        return MTChatAestheticStyleSpec(
            id: self.id,
            brand: .custom,
            title: self.title.isEmpty ? "Моя тема" : self.title,
            subtitle: "Свой OKLCH градиент (\(clampedStops.count) цв., \(angleInt)°)",
            outgoingStopsRGB: clampedStops,
            accentRGB: self.accentRGB,
            incomingDarkRGB: self.incomingDarkRGB,
            incomingLightRGB: self.incomingLightRGB,
            outgoingTextRGB: self.outgoingTextRGB,
            outgoingSecondaryAlpha: 0.80,
            angleDegrees: self.angleDegrees,
            glassAlpha: min(0.88, max(0.24, self.glassAlpha)),
            sheenStrength: min(0.08, max(0.0, self.sheenStrength)),
            isCustom: true
        )
    }
}

public enum MTChatAestheticsCore {
    public static let didChangeNotification = Notification.Name("mediatok_chat_aesthetics_changed_v1")
    private static let peerMapDefaultsKey = "mediatok_wallpaper4k_peers_v1"
    private static let customThemesDefaultsKey = "mediatok_custom_aesthetics_themes_v1"

    public static let maxCustomThemesCount: Int = 16
    public static let maxPixelDimension: Int = 3840
    public static let displayMaxPixelDimension: Int = 2560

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
        if let custom = customTheme(for: id) {
            return custom.asStyleSpec()
        }
        return allStyles.first(where: { $0.id == id }) ?? allStyles[0]
    }

    public static var customThemes: [MTCustomAestheticTheme] {
        return vaultState.withLock { state in
            loadCustomThemes(in: &state)
        }
    }

    public static func customTheme(for id: String) -> MTCustomAestheticTheme? {
        guard id.hasPrefix("custom_") else {
            return nil
        }
        return vaultState.withLock { state in
            loadCustomThemes(in: &state).first(where: { $0.id == id })
        }
    }

    public static func upsertCustomTheme(_ rawTheme: MTCustomAestheticTheme) {
        var theme = rawTheme
        if theme.id.isEmpty || !theme.id.hasPrefix("custom_") {
            theme.id = "custom_\(UUID().uuidString.prefix(8).lowercased())"
        }
        if theme.outgoingStopsRGB.count < 2 {
            theme.outgoingStopsRGB = [0x2979FF, 0x7056F5]
        } else if theme.outgoingStopsRGB.count > 4 {
            theme.outgoingStopsRGB = Array(theme.outgoingStopsRGB.prefix(4))
        }
        theme.angleDegrees = theme.angleDegrees.truncatingRemainder(dividingBy: 360.0)
        if theme.angleDegrees < 0.0 {
            theme.angleDegrees += 360.0
        }
        theme.glassAlpha = min(0.88, max(0.24, theme.glassAlpha))
        theme.sheenStrength = min(0.08, max(0.0, theme.sheenStrength))
        if theme.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            theme.title = "Моя тема"
        }

        vaultState.withLock { state in
            var list = loadCustomThemes(in: &state)
            if let idx = list.firstIndex(where: { $0.id == theme.id }) {
                list[idx] = theme
            } else {
                list.insert(theme, at: 0)
                if list.count > maxCustomThemesCount {
                    list = Array(list.prefix(maxCustomThemesCount))
                }
            }
            state.cachedCustomThemes = list
            state.gradientTextureCache.removeAll()
            if let encoded = try? JSONEncoder().encode(list) {
                UserDefaults.standard.set(encoded, forKey: customThemesDefaultsKey)
            }
        }
        performOnMainSync {
            let nextRev = MTAppearanceSettings.aestheticsRevision.value + 1
            MTAppearanceSettings.aestheticsRevision.set(nextRev)
        }
        notifyChanged()
    }

    public static func deleteCustomTheme(id: String) {
        vaultState.withLock { state in
            var list = loadCustomThemes(in: &state)
            list.removeAll(where: { $0.id == id })
            state.cachedCustomThemes = list
            state.gradientTextureCache.removeAll()
            if let encoded = try? JSONEncoder().encode(list) {
                UserDefaults.standard.set(encoded, forKey: customThemesDefaultsKey)
            }
        }
        performOnMainSync {
            if MTAppearanceSettings.aestheticsStyle.value == id {
                MTAppearanceSettings.aestheticsStyle.set("off")
            }
            let nextRev = MTAppearanceSettings.aestheticsRevision.value + 1
            MTAppearanceSettings.aestheticsRevision.set(nextRev)
        }
        notifyChanged()
    }

    public static func exportThemeCode(_ theme: MTCustomAestheticTheme) -> String? {
        guard let data = try? JSONEncoder().encode(theme) else {
            return nil
        }
        let b64 = data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "mt-theme://\(b64)"
    }

    public static func importThemeCode(_ raw: String) -> MTCustomAestheticTheme? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("mt-theme://") else {
            return nil
        }
        var payload = String(trimmed.dropFirst("mt-theme://".count))
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = payload.count % 4
        if rem > 0 {
            payload += String(repeating: "=", count: 4 - rem)
        }
        guard let data = Data(base64Encoded: payload),
              var decoded = try? JSONDecoder().decode(MTCustomAestheticTheme.self, from: data),
              decoded.outgoingStopsRGB.count >= 2 else {
            return nil
        }
        decoded.id = "custom_\(UUID().uuidString.prefix(8).lowercased())"
        return decoded
    }

    private static func loadCustomThemes(in state: inout VaultState) -> [MTCustomAestheticTheme] {
        if let cached = state.cachedCustomThemes {
            return cached
        }
        if let data = UserDefaults.standard.data(forKey: customThemesDefaultsKey),
           let decoded = try? JSONDecoder().decode([MTCustomAestheticTheme].self, from: data) {
            state.cachedCustomThemes = decoded
            return decoded
        }
        state.cachedCustomThemes = []
        return []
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
        var cachedCustomThemes: [MTCustomAestheticTheme]?
        var peerMapRevision: Int = 0
        var gradientTextureCache: [String: CGImage] = [:]
    }

    public final class PreparedWallpaper: @unchecked Sendable {
        public let image: CGImage
        public let isDark: Bool
        public let isSaturated: Bool

        public init(image: CGImage, isDark: Bool, isSaturated: Bool) {
            self.image = image
            self.isDark = isDark
            self.isSaturated = isSaturated
        }
    }

    private final class WallpaperCacheBox: @unchecked Sendable {
        let cache: NSCache<NSString, PreparedWallpaper>
        init() {
            let c = NSCache<NSString, PreparedWallpaper>()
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

    public static func cachedPreparedWallpaper(for url: URL) -> PreparedWallpaper? {
        let key = wallpaperCacheKey(for: url)
        return wallpaperCacheBox.cache.object(forKey: key)
    }

    public static func prepareWallpaperSync(for url: URL) -> PreparedWallpaper? {
        let key = wallpaperCacheKey(for: url)
        if let hit = wallpaperCacheBox.cache.object(forKey: key) {
            return hit
        }
        let decoded: CGImage? = autoreleasepool {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
                return nil
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: displayMaxPixelDimension,
                kCGImageSourceShouldCacheImmediately: true
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        guard let decoded else {
            return nil
        }
        let stats = analyzeStats(from: decoded)
        let prepared = PreparedWallpaper(image: decoded, isDark: stats.isDark, isSaturated: stats.isSaturated)
        let cost = max(1, decoded.width * decoded.height * 4)
        wallpaperCacheBox.cache.setObject(prepared, forKey: key, cost: cost)
        return prepared
    }

    public static func prewarmGlobalWallpaperIfNeeded() {
        guard isGlobalWallpaperActive else {
            return
        }
        let url = globalFileURL()
        if cachedPreparedWallpaper(for: url) != nil {
            return
        }
        DispatchQueue.global(qos: .utility).async {
            let _ = prepareWallpaperSync(for: url)
        }
    }

    private static func analyzeStats(from cgImage: CGImage) -> (isDark: Bool, isSaturated: Bool) {
        let side = 12
        let bytesPerRow = side * 4
        var pixels = [UInt8](repeating: 0, count: side * bytesPerRow)
        guard let ctx = CGContext(
            data: &pixels,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return (true, false)
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
        var topLumaSum = 0.0
        var topCount = 0
        var satSum = 0.0
        let total = side * side
        for y in 0 ..< side {
            for x in 0 ..< side {
                let off = (y * side + x) * 4
                let r = Double(pixels[off]) / 255.0
                let g = Double(pixels[off + 1]) / 255.0
                let b = Double(pixels[off + 2]) / 255.0
                if y < 2 {
                    topLumaSum += 0.299 * r + 0.587 * g + 0.114 * b
                    topCount += 1
                }
                let mx = max(r, max(g, b))
                let mn = min(r, min(g, b))
                let s = mx > 1e-4 ? (mx - mn) / mx : 0.0
                satSum += s * min(mx, 1.0 - mx) * 2.0
            }
        }
        let avgLuma = topCount > 0 ? topLumaSum / Double(topCount) : 0.4
        let avgSat = satSum / Double(total)
        return (avgLuma <= 0.55, avgSat > 0.35)
    }

    public static func cachedWallpaperCGImage(for url: URL) -> CGImage? {
        return cachedPreparedWallpaper(for: url)?.image
    }

    public static func decodeWallpaperCGImageSync(for url: URL) -> CGImage? {
        return prepareWallpaperSync(for: url)?.image
    }

    private static func wallpaperCacheKey(for url: URL) -> NSString {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let mtime = Int64(((attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0.0) * 1000.0)
        return "\(url.path)#\(size)#\(mtime)" as NSString
    }

    private static func performOnMainSync(_ body: @escaping @Sendable () -> Void) {
        if Thread.isMainThread {
            body()
        } else {
            DispatchQueue.main.async(execute: body)
        }
    }

    public static func decodePreviewCGImage(from imageData: Data, maxDimension: Int = 1800) -> CGImage? {
        return autoreleasepool {
            guard let source = CGImageSourceCreateWithData(imageData as CFData, nil) else {
                return nil
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(512, maxDimension),
                kCGImageSourceShouldCacheImmediately: true
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
    }

    @discardableResult
    public static func saveGlobalWallpaper4k(imageData: Data, cropNormalizedRect: CGRect? = nil) -> (width: Int, height: Int)? {
        let dst = globalFileURL()
        guard let dims = write4kNormalizedJpeg(imageData: imageData, destination: dst, cropNormalizedRect: cropNormalizedRect) else {
            return nil
        }
        let _ = prepareWallpaperSync(for: dst)
        performOnMainSync {
            let nextVer = MTAppearanceSettings.wallpaper4kVersion.value + 1
            MTAppearanceSettings.wallpaper4kVersion.set(nextVer)
            MTAppearanceSettings.wallpaper4kEnabled.set(true)
        }
        notifyChanged()
        return dims
    }

    public static func removeGlobalWallpaper4k() {
        try? FileManager.default.removeItem(at: globalFileURL())
        wallpaperCacheBox.cache.removeAllObjects()
        performOnMainSync {
            MTAppearanceSettings.wallpaper4kEnabled.set(false)
            MTAppearanceSettings.wallpaper4kVersion.set(0)
        }
        notifyChanged()
    }

    @discardableResult
    public static func savePeerWallpaper4k(imageData: Data, peerIdInt64: Int64, cropNormalizedRect: CGRect? = nil) -> (width: Int, height: Int)? {
        let key = "\(peerIdInt64)"
        let fileName = "peer_\(peerIdInt64)_\(Int(Date().timeIntervalSince1970)).jpg"
        let dst = vaultDirectory().appendingPathComponent(fileName)
        guard let dims = write4kNormalizedJpeg(imageData: imageData, destination: dst, cropNormalizedRect: cropNormalizedRect) else {
            return nil
        }
        let _ = prepareWallpaperSync(for: dst)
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

    private static func write4kNormalizedJpeg(imageData: Data, destination: URL, cropNormalizedRect: CGRect? = nil) -> (width: Int, height: Int)? {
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
            guard var cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                return nil
            }
            if let norm = cropNormalizedRect, norm.width > 0.01, norm.height > 0.01 {
                let imgW = CGFloat(cgImage.width)
                let imgH = CGFloat(cgImage.height)
                let clampedX = min(max(0.0, norm.origin.x), 0.99)
                let clampedY = min(max(0.0, norm.origin.y), 0.99)
                let clampedW = min(max(0.01, norm.width), 1.0 - clampedX)
                let clampedH = min(max(0.01, norm.height), 1.0 - clampedY)
                let pixelRect = CGRect(
                    x: floor(clampedX * imgW),
                    y: floor(clampedY * imgH),
                    width: max(64.0, floor(clampedW * imgW)),
                    height: max(64.0, floor(clampedH * imgH))
                ).intersection(CGRect(x: 0.0, y: 0.0, width: imgW, height: imgH))
                if pixelRect.width >= 64.0, pixelRect.height >= 64.0, let cropped = cgImage.cropping(to: pixelRect) {
                    cgImage = cropped
                }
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
        let cosH = cos(color.h)
        let sinH = sin(color.h)

        @inline(__always)
        func evalLinearRGB(_ c: Double) -> (Double, Double, Double) {
            let okA = c * cosH
            let okB = c * sinH
            let l_ = clampedL + 0.3963377774 * okA + 0.2158037573 * okB
            let m_ = clampedL - 0.1055613458 * okA - 0.0638541728 * okB
            let s_ = clampedL - 0.0894841775 * okA - 1.2914855480 * okB
            let l = l_ * l_ * l_
            let m = m_ * m_ * m_
            let s = s_ * s_ * s_
            let r = +4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
            let g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
            let b = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
            return (r, g, b)
        }

        @inline(__always)
        func inGamut(_ rgb: (Double, Double, Double)) -> Bool {
            return rgb.0 >= 0.0 && rgb.0 <= 1.0 && rgb.1 >= 0.0 && rgb.1 <= 1.0 && rgb.2 >= 0.0 && rgb.2 <= 1.0
        }

        let targetC = max(0.0, color.c)
        var rgb = evalLinearRGB(targetC)
        if !inGamut(rgb) && targetC > 1e-5 {
            // Continuous 8-step bisection onto exact sRGB gamut surface (eliminates step contour rings).
            var lo = 0.0
            var hi = targetC
            for _ in 0 ..< 8 {
                let mid = 0.5 * (lo + hi)
                if inGamut(evalLinearRGB(mid)) {
                    lo = mid
                } else {
                    hi = mid
                }
            }
            rgb = evalLinearRGB(lo)
        }

        let a = min(1.0, max(0.0, alpha))
        let sr = linearToSrgb(rgb.0) * a
        let sg = linearToSrgb(rgb.1) * a
        let sb = linearToSrgb(rgb.2) * a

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

    /// Relative sRGB luminance (0.0 = black, 1.0 = white) for guaranteed readable text contrast.
    public static func perceptualLuminance(rgb: UInt32) -> Double {
        let r = srgbToLinear(Double((rgb >> 16) & 0xFF) / 255.0)
        let g = srgbToLinear(Double((rgb >> 8) & 0xFF) / 255.0)
        let b = srgbToLinear(Double(rgb & 0xFF) / 255.0)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// Returns a readable text color over `backgroundRGB` (prevents white text on white/light colors).
    public static func readableTextRGB(over backgroundRGB: UInt32, preferred: UInt32? = nil) -> UInt32 {
        let bgL = perceptualLuminance(rgb: backgroundRGB)
        if let preferred {
            let fgL = perceptualLuminance(rgb: preferred)
            let ratio = (max(bgL, fgL) + 0.05) / (min(bgL, fgL) + 0.05)
            if ratio >= 3.2 {
                return preferred
            }
        }
        return bgL > 0.38 ? 0x121317 : 0xFFFFFF
    }

    public static func resolvedPersonalProfileColors(isMyProfile: Bool) -> (top: UInt32, bottom: UInt32, text: UInt32)? {
        guard MTAppearanceSettings.profilePersonalColorEnabled.value else {
            return nil
        }
        let scope = MTAppearanceSettings.profilePersonalColorScope.value
        if scope == "my" && !isMyProfile {
            return nil
        }
        let top = parseHexRGB24(MTAppearanceSettings.profilePersonalColorTop.value) ?? 0x2979FF
        let bottom = parseHexRGB24(MTAppearanceSettings.profilePersonalColorBottom.value) ?? 0x5E35B1
        let blendedLuma = 0.55 * perceptualLuminance(rgb: top) + 0.45 * perceptualLuminance(rgb: bottom)
        let text: UInt32 = blendedLuma > 0.42 ? 0x121317 : 0xFFFFFF
        return (top, bottom, text)
    }

    public static func parseHexRGB24(_ raw: String) -> UInt32? {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard clean.count == 6, let val = UInt32(clean, radix: 16) else {
            return nil
        }
        return val
    }

    public static func formatWallpaperGradientSpec(stopsRGB: [UInt32], angleDegrees: Double) -> String {
        let hexStops = stopsRGB.prefix(4).map { String(format: "%06X", $0 & 0xFFFFFF) }.joined(separator: ",")
        let deg = Int(angleDegrees.rounded())
        return "\(hexStops)@\(deg)"
    }

    public static func parseWallpaperGradientSpec(_ raw: String) -> (stops: [UInt32], angle: Double)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "off" else {
            return nil
        }
        let parts = trimmed.split(separator: "@", maxSplits: 1)
        let stopTokens = parts[0].split(separator: ",")
        let stops = stopTokens.compactMap { parseHexRGB24(String($0)) }
        guard stops.count >= 2 else {
            return nil
        }
        let angle = (parts.count > 1 ? Double(parts[1]) : nil) ?? 150.0
        return (stops, angle)
    }

    public struct MTWallpaperGradientPreset: Equatable, Sendable {
        public let id: String
        public let brand: MTChatAestheticStyleSpec.Brand
        public let title: String
        public let subtitle: String
        public let stopsRGB: [UInt32]
        public let angleDegrees: Double

        public var specString: String {
            return MTChatAestheticsCore.formatWallpaperGradientSpec(stopsRGB: self.stopsRGB, angleDegrees: self.angleDegrees)
        }
    }

    public static let allWallpaperGradients: [MTWallpaperGradientPreset] = [
        // Apple Mesh Wallpapers
        MTWallpaperGradientPreset(
            id: "wp_apple_mesh",
            brand: .apple,
            title: "Apple iOS Mesh",
            subtitle: "Плавный 2D mesh-градиент в стиле Apple Intelligence: сапфир, аметист и сакура",
            stopsRGB: [0x1D4ED8, 0x6D28D9, 0xEC4899, 0x0F172A],
            angleDegrees: 135.0
        ),
        MTWallpaperGradientPreset(
            id: "wp_apple_sakura",
            brand: .apple,
            title: "Apple Sakura & Sky",
            subtitle: "Небесно-голубой, чистый индиго и нежная сакура без грязной середины",
            stopsRGB: [0x0EA5E9, 0x6366F1, 0xF472B6, 0x1E1B4B],
            angleDegrees: 145.0
        ),
        MTWallpaperGradientPreset(
            id: "wp_apple_ocean",
            brand: .apple,
            title: "Apple Deep Ocean",
            subtitle: "Глубокий океанический mesh-переход в стиле iOS",
            stopsRGB: [0x0284C7, 0x1D4ED8, 0x312E81, 0x090D1F],
            angleDegrees: 120.0
        ),
        MTWallpaperGradientPreset(
            id: "wp_apple_titanium",
            brand: .apple,
            title: "Apple Titanium Pro",
            subtitle: "Тёмный титановый mesh-фон с мягким стальным свечением",
            stopsRGB: [0x2B3040, 0x181B26, 0x0E1017, 0x383E54],
            angleDegrees: 150.0
        ),
        // Google Mesh Wallpapers
        MTWallpaperGradientPreset(
            id: "wp_google_gemini",
            brand: .google,
            title: "Google Gemini Aurora",
            subtitle: "Фирменный перцептивный mesh-градиент Google Gemini: кобальт, индиго и рубин",
            stopsRGB: [0x2563EB, 0x7C3AED, 0xDB2777, 0x0F172A],
            angleDegrees: 130.0
        ),
        MTWallpaperGradientPreset(
            id: "wp_google_ocean",
            brand: .google,
            title: "Google Pixel Ocean",
            subtitle: "Свежий лазурно-синий Material You mesh-фон",
            stopsRGB: [0x06B6D4, 0x2563EB, 0x4F46E5, 0x0B1120],
            angleDegrees: 140.0
        ),
        MTWallpaperGradientPreset(
            id: "wp_google_blossom",
            brand: .google,
            title: "Google Pixel Blossom",
            subtitle: "Глубокий сливово-розовый градиент Google без кислотности",
            stopsRGB: [0x9D174D, 0xC026D3, 0x4C1D95, 0x140E21],
            angleDegrees: 155.0
        ),
        MTWallpaperGradientPreset(
            id: "wp_google_labs_light",
            brand: .google,
            title: "Google Labs Clean",
            subtitle: "Светлый воздушный mesh-градиент в стиле Google Labs",
            stopsRGB: [0xF8FAFC, 0xE2ECFA, 0xD6E4F8, 0xEEF2FF],
            angleDegrees: 135.0
        )
    ]

    public static var isWallpaperGradientActive: Bool {
        return parseWallpaperGradientSpec(MTAppearanceSettings.wallpaperGradientSpec.value) != nil
    }

    public static func preparedChatWallpaperGradient() -> PreparedWallpaper? {
        let raw = MTAppearanceSettings.wallpaperGradientSpec.value
        guard let parsed = parseWallpaperGradientSpec(raw) else {
            return nil
        }
        let cacheKey = "wpgrad_mesh2#\(raw)" as NSString
        if let hit = wallpaperCacheBox.cache.object(forKey: cacheKey) {
            return hit
        }
        guard let cg = renderMeshWallpaperCGImage(
            stopsRGB: parsed.stops,
            angleDegrees: parsed.angle,
            width: 280,
            height: 560
        ) else {
            return nil
        }
        let stats = analyzeStats(from: cg)
        let prepared = PreparedWallpaper(image: cg, isDark: stats.isDark, isSaturated: stats.isSaturated)
        wallpaperCacheBox.cache.setObject(prepared, forKey: cacheKey, cost: 280 * 560 * 4)
        return prepared
    }

    /// True 2D organic Apple/Google OKLCH Mesh Gradient with rotated anchor points and 4x4 Bayer dithering.
    public static func renderMeshWallpaperCGImage(
        stopsRGB: [UInt32],
        angleDegrees: Double,
        width rawW: Int = 280,
        height rawH: Int = 560
    ) -> CGImage? {
        let validStops = stopsRGB.isEmpty ? [0x2563EB, 0x7C3AED, 0xDB2777, 0x0F172A] : Array(stopsRGB.prefix(4))
        // Convert stops to linear OKLab (L, a, b) for true multi-anchor perceptual interpolation without gray mud.
        struct OKLabPoint {
            var x: Double
            var y: Double
            var l: Double
            var a: Double
            var b: Double
        }

        let rad = angleDegrees * Double.pi / 180.0
        let cosA = cos(rad)
        let sinA = sin(rad)
        func rotatedAnchor(_ ox: Double, _ oy: Double) -> (Double, Double) {
            let rx = ox * cosA - oy * sinA
            let ry = ox * sinA + oy * cosA
            return (0.5 + rx, 0.5 + ry)
        }

        let baseOffsets: [(Double, Double)]
        switch validStops.count {
        case 1:
            baseOffsets = [(0.0, 0.0)]
        case 2:
            baseOffsets = [(-0.42, -0.32), (0.42, 0.36)]
        case 3:
            baseOffsets = [(-0.42, -0.36), (0.44, -0.06), (-0.10, 0.44)]
        default:
            baseOffsets = [(-0.42, -0.38), (0.44, -0.26), (-0.36, 0.40), (0.42, 0.42)]
        }

        var anchors: [OKLabPoint] = []
        anchors.reserveCapacity(validStops.count)
        for (idx, rgb) in validStops.enumerated() {
            let lch = rgbToOKLCH(rgb)
            let okA = lch.c * cos(lch.h)
            let okB = lch.c * sin(lch.h)
            let off = baseOffsets[min(idx, baseOffsets.count - 1)]
            let pos = rotatedAnchor(off.0, off.1)
            anchors.append(OKLabPoint(x: pos.0, y: pos.1, l: lch.l, a: okA, b: okB))
        }

        let w = max(32, min(512, rawW))
        let h = max(32, min(768, rawH))
        let bytesPerRow = w * 4
        var pixels = [UInt8](repeating: 0, count: h * bytesPerRow)
        let invW = 1.0 / Double(w - 1)
        let invH = 1.0 / Double(h - 1)

        // 4x4 ordered Bayer matrix for zero 8-bit OLED banding
        let bayer4: [Double] = [
            0.0, 8.0, 2.0, 10.0,
            12.0, 4.0, 14.0, 6.0,
            3.0, 11.0, 1.0, 9.0,
            15.0, 7.0, 13.0, 5.0
        ]

        let anchorCount = anchors.count
        for y in 0 ..< h {
            let v = Double(y) * invH
            let rowOffset = y * bytesPerRow
            let bayerRow = (y & 3) * 4
            // Subtle organic wave warp for authentic Apple/Google mesh fluidity
            let waveX = sin(v * Double.pi * 1.35 + rad * 0.5) * 0.055
            for x in 0 ..< w {
                let u = Double(x) * invW
                let waveY = cos(u * Double.pi * 1.25 - rad * 0.5) * 0.055
                let wu = u + waveX
                let wv = v + waveY

                var sumW = 0.0
                var sumL = 0.0
                var sumA = 0.0
                var sumB = 0.0
                for i in 0 ..< anchorCount {
                    let pt = anchors[i]
                    let dx = wu - pt.x
                    let dy = wv - pt.y
                    let d2 = dx * dx + dy * dy + 0.085
                    let weight = 1.0 / (d2 * d2)
                    sumW += weight
                    sumL += pt.l * weight
                    sumA += pt.a * weight
                    sumB += pt.b * weight
                }
                let invSum = 1.0 / max(1e-9, sumW)
                let bayer = (bayer4[bayerRow + (x & 3)] / 16.0 - 0.5) * 0.0045
                let l = min(0.99, max(0.01, sumL * invSum + bayer))
                let a = sumA * invSum
                let b = sumB * invSum
                let chroma = hypot(a, b)
                let hue = chroma < 1e-5 ? 0.0 : atan2(b, a)
                let (r8, g8, b8, a8) = oklchToPremultipliedRGBA(OKLCH(l: l, c: min(0.32, chroma), h: hue), alpha: 1.0)
                let p = rowOffset + x * 4
                pixels[p] = r8
                pixels[p + 1] = g8
                pixels[p + 2] = b8
                pixels[p + 3] = a8
            }
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo: UInt32 = CGImageAlphaInfo.noneSkipLast.rawValue
        var created: CGImage?
        pixels.withUnsafeMutableBytes { rawBuf in
            guard let baseAddress = rawBuf.baseAddress else { return }
            if let ctx = CGContext(
                data: baseAddress,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) {
                created = ctx.makeImage()
            }
        }
        return created
    }

    /// Generates a direct perceptual OKLCH 2D gradient texture for any stops & angle (used by bubbles, wallpapers & Theme Creator).
    public static func renderCustomGradientCGImage(
        stopsRGB: [UInt32],
        angleDegrees: Double,
        alpha: Double = 1.0,
        sheenStrength: Double = 0.024,
        side: Int = 128
    ) -> CGImage? {
        return renderCustomGradientCGImage(
            stopsRGB: stopsRGB,
            angleDegrees: angleDegrees,
            alpha: alpha,
            sheenStrength: sheenStrength,
            width: side,
            height: side
        )
    }

    public static func renderCustomGradientCGImage(
        stopsRGB: [UInt32],
        angleDegrees: Double,
        alpha: Double = 1.0,
        sheenStrength: Double = 0.024,
        width rawW: Int,
        height rawH: Int
    ) -> CGImage? {
        let validStops = stopsRGB.isEmpty ? [0x2979FF, 0x7056F5] : stopsRGB
        let oklchStops = validStops.map(rgbToOKLCH)
        let w = max(16, min(512, rawW))
        let h = max(16, min(768, rawH))
        let bytesPerRow = w * 4
        var pixels = [UInt8](repeating: 0, count: h * bytesPerRow)
        let invW = 1.0 / Double(w - 1)
        let invH = 1.0 / Double(h - 1)

        // Convert CSS/design angle (0 = left->right, 90 = top->bottom, 135 = top-left->bottom-right)
        let rad = angleDegrees * Double.pi / 180.0
        let dx = cos(rad)
        let dy = sin(rad)
        let halfSpan = max(1e-4, abs(dx) + abs(dy))

        for y in 0 ..< h {
            let v = Double(y) * invH
            let cy = v - 0.5
            let rowOffset = y * bytesPerRow
            for x in 0 ..< w {
                let u = Double(x) * invW
                let cx = u - 0.5
                // Gentle diagonal/linear sweep with subtle ordered dithering to eliminate 8-bit OLED banding
                let proj = (cx * dx + cy * dy) / halfSpan + 0.5
                let bayer = Double(((x & 1) << 1) | (y & 1)) * 0.25 - 0.375
                let ditheredT = min(1.0, max(0.0, proj + bayer * 0.0022))
                var sample = interpolateOKLCH(oklchStops, t: ditheredT)
                if sheenStrength > 0.0005 {
                    let distTopLeft = hypot(u - 0.16, v - 0.12)
                    let sheen = max(0.0, 1.0 - distTopLeft * 1.35) * sheenStrength
                    sample.l = min(0.96, sample.l + sheen)
                }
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
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) {
                created = ctx.makeImage()
            }
        }
        return created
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
        let rev = MTAppearanceSettings.aestheticsRevision.value
        let cacheKey = "\(spec.id)#\(rev)#\(mode.rawValue)#\(incoming ? "in" : "out")#\(isDarkTheme ? "d" : "l")"
        if let existing = vaultState.withLock({ $0.gradientTextureCache[cacheKey] }) {
            return existing
        }

        let rgbStops: [UInt32]
        let alpha: Double
        let sheenStrength: Double
        let angle: Double

        if incoming {
            rgbStops = [spec.incomingDarkRGB, spec.incomingDarkRGB]
            alpha = 0.66
            sheenStrength = 0.018
            angle = 135.0
        } else {
            rgbStops = spec.outgoingStopsRGB
            alpha = (mode == .glass) ? spec.glassAlpha : 1.0
            sheenStrength = (mode == .glass) ? min(0.08, spec.sheenStrength * 1.25) : spec.sheenStrength
            angle = spec.angleDegrees
        }

        let created = renderCustomGradientCGImage(
            stopsRGB: rgbStops,
            angleDegrees: angle,
            alpha: alpha,
            sheenStrength: sheenStrength,
            side: 160
        )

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
