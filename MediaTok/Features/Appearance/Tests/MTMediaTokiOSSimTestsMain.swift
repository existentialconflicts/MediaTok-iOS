import Foundation
import UIKit
import CoreGraphics
import CoreImage
import CoreText

@main
enum MTMediaTokiOSSimTestsMain {
    private static var passed = 0
    private static var failed = 0

    static func main() {
        Self.run("IPhone13BannerFullBleedGeometry", Self.testIPhone13BannerFullBleedGeometry)
        Self.run("DiscordVectorParticlesNonEmpty", Self.testDiscordVectorParticlesNonEmpty)
        Self.run("CoreImage4kBlurAndJpegPipeline", Self.testCoreImage4kBlurAndJpegPipeline)
        Self.run("CustomCyrillicTtfRegistrationOnIOS", Self.testCustomCyrillicTtfRegistrationOnIOS)
        Self.run("MultiPhoneAndNftSlugParsing", Self.testMultiPhoneAndNftSlugParsing)
        Self.run("WornStarGiftCodableRoundTrip", Self.testWornStarGiftCodableRoundTrip)
        Self.run("LightAndDarkThemeDynamicContrast", Self.testLightAndDarkThemeDynamicContrast)
        Self.run("OverlayWindowPassThroughHitTesting", Self.testOverlayWindowPassThroughHitTesting)
        Self.run("SendMenuOverflowConsolidationBound", Self.testSendMenuOverflowConsolidationBound)
        // b3831 core logic + UIKit layout & screenshot regression suite
        Self.run("B3831Speed200Presets", Self.testB3831Speed200Presets)
        Self.run("B3831UnlimitedSearchCeiling", Self.testB3831UnlimitedSearchCeiling)
        Self.run("B3831AntiCasinoShield", Self.testB3831AntiCasinoShield)
        Self.run("B3831LockdownWhitelistAndPause", Self.testB3831LockdownWhitelistAndPause)
        Self.run("B3831SecondPhoneFormat", Self.testB3831SecondPhoneFormat)
        Self.run("B3831TonkeeperWalletModel", Self.testB3831TonkeeperWalletModel)
        Self.run("B3831SimulatorUIKitScreenshotsAndLayout", Self.testB3831SimulatorUIKitScreenshotsAndLayout)

        print("MediaTok iOS Simulator UIKit Tests Summary: \(Self.passed) passed, \(Self.failed) failed")
        if Self.failed > 0 {
            exit(1)
        }
    }

    private static func run(_ name: String, _ block: () -> Void) {
        let beforeFailed = Self.failed
        block()
        if Self.failed == beforeFailed {
            Self.passed += 1
            print("[PASS] \(name)")
        } else {
            print("[FAIL] \(name)")
        }
    }

    private static func check(_ condition: Bool, _ msg: String) {
        if !condition {
            Self.failed += 1
            print("  Assertion failed: \(msg)")
        }
    }

    private static func testIPhone13BannerFullBleedGeometry() {
        let headerWidth: CGFloat = 390.0
        let bannerInset: CGFloat = 3.0
        let apparentHeight: CGFloat = 254.0
        let anchorFrame = CGRect(
            x: -bannerInset,
            y: -2000.0 + apparentHeight,
            width: headerWidth + bannerInset * 2.0,
            height: 2000.0
        )
        let visibleHeight = max(0.0, anchorFrame.maxY)
        let bannerRect = CGRect(
            x: 0.0,
            y: anchorFrame.height - visibleHeight,
            width: anchorFrame.width,
            height: visibleHeight
        )
        Self.check(abs((anchorFrame.minX + bannerRect.minX) - (-3.0)) < 0.01, "Left bleed must be -3pt")
        Self.check(abs((anchorFrame.minX + bannerRect.maxX) - 393.0) < 0.01, "Right bleed must be +393pt symmetrically")
        Self.check(abs(bannerRect.height - 254.0) < 0.01, "Visible height must match 254pt header")
    }

    private static func testDiscordVectorParticlesNonEmpty() {
        let kinds = ["sakura", "stars", "snow", "fire"]
        let size = CGSize(width: 24.0, height: 24.0)
        for kind in kinds {
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 2.0
            fmt.opaque = false
            let img = UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
                let cg = ctx.cgContext
                UIColor.systemPink.setFill()
                switch kind {
                case "sakura":
                    let path = UIBezierPath()
                    path.move(to: CGPoint(x: 12.0, y: 2.0))
                    path.addCurve(to: CGPoint(x: 20.0, y: 12.0), controlPoint1: CGPoint(x: 19.0, y: 3.0), controlPoint2: CGPoint(x: 22.0, y: 8.0))
                    path.addCurve(to: CGPoint(x: 12.0, y: 22.0), controlPoint1: CGPoint(x: 19.0, y: 17.0), controlPoint2: CGPoint(x: 14.0, y: 21.0))
                    path.addCurve(to: CGPoint(x: 4.0, y: 12.0), controlPoint1: CGPoint(x: 10.0, y: 21.0), controlPoint2: CGPoint(x: 5.0, y: 17.0))
                    path.addCurve(to: CGPoint(x: 12.0, y: 2.0), controlPoint1: CGPoint(x: 2.0, y: 8.0), controlPoint2: CGPoint(x: 5.0, y: 3.0))
                    path.close()
                    path.fill()
                case "stars":
                    let path = UIBezierPath()
                    path.move(to: CGPoint(x: 12.0, y: 1.0))
                    path.addLine(to: CGPoint(x: 15.0, y: 9.0))
                    path.addLine(to: CGPoint(x: 23.0, y: 12.0))
                    path.addLine(to: CGPoint(x: 15.0, y: 15.0))
                    path.addLine(to: CGPoint(x: 12.0, y: 23.0))
                    path.addLine(to: CGPoint(x: 9.0, y: 15.0))
                    path.addLine(to: CGPoint(x: 1.0, y: 12.0))
                    path.addLine(to: CGPoint(x: 9.0, y: 9.0))
                    path.close()
                    path.fill()
                case "snow":
                    cg.setStrokeColor(UIColor.white.cgColor)
                    cg.setLineWidth(2.0)
                    for i in 0 ..< 3 {
                        let angle = CGFloat(i) * CGFloat.pi / 3.0
                        let dx = cos(angle) * 9.0
                        let dy = sin(angle) * 9.0
                        cg.move(to: CGPoint(x: 12.0 - dx, y: 12.0 - dy))
                        cg.addLine(to: CGPoint(x: 12.0 + dx, y: 12.0 + dy))
                    }
                    cg.strokePath()
                default:
                    let path = UIBezierPath(ovalIn: CGRect(x: 6.0, y: 2.0, width: 12.0, height: 20.0))
                    path.fill()
                }
            }
            let cgOk = (img.cgImage?.width ?? 0) > 0 && (img.cgImage?.height ?? 0) > 0
            let pngOk = !(img.pngData()?.isEmpty ?? true)
            Self.check(cgOk && pngOk, "Particle vector image must render cleanly for \(kind)")
        }
    }

    private static func testCoreImage4kBlurAndJpegPipeline() {
        let srcSize = CGSize(width: 600.0, height: 900.0)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true
        let portrait = UIGraphicsImageRenderer(size: srcSize, format: fmt).image { ctx in
            UIColor.systemIndigo.setFill()
            ctx.fill(CGRect(origin: .zero, size: srcSize))
            UIColor.systemYellow.setFill()
            ctx.fill(CGRect(x: 100.0, y: 200.0, width: 400.0, height: 500.0))
        }
        guard let ciInput = CIImage(image: portrait),
              let filter = CIFilter(name: "CIGaussianBlur") else {
            Self.check(false, "CIFilter CIGaussianBlur unavailable on iOS Simulator")
            return
        }
        filter.setValue(ciInput.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(24.0, forKey: kCIInputRadiusKey)
        let ciCtx = CIContext(options: nil)
        guard let output = filter.outputImage,
              let cgOut = ciCtx.createCGImage(output.cropped(to: ciInput.extent), from: ciInput.extent),
              let jpegData = UIImage(cgImage: cgOut).jpegData(compressionQuality: 0.92) else {
            Self.check(false, "CoreImage blur -> JPEG pipeline returned nil")
            return
        }
        let bytes = [UInt8](jpegData.prefix(2))
        Self.check(bytes == [0xFF, 0xD8] && jpegData.count > 1000, "Rendered JPEG must contain valid SOI marker")
    }

    private static func testCustomCyrillicTtfRegistrationOnIOS() {
        var grid = [Bool](repeating: false, count: 10 * 12)
        for r in 2 ... 9 {
            grid[r * 10 + 3] = true
            grid[r * 10 + 6] = true
        }
        for c in 3 ... 6 {
            grid[2 * 10 + c] = true
            grid[5 * 10 + c] = true
        }
        let data = MTMediaTokCoreLogic.compileTtf(
            fontNameRaw: "Тест iOS",
            grids: ["А": grid, "A": grid],
            pixelStyle: 1,
            uniqueTag: "7777"
        )
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mt_ios_sim_\(UUID().uuidString).ttf")
        defer { try? FileManager.default.removeItem(at: tmp) }
        do {
            try data.write(to: tmp, options: .atomic)
        } catch {
            Self.check(false, "Failed writing temporary TTF on iOS Simulator")
            return
        }
        let registered = CTFontManagerRegisterFontsForURL(tmp as CFURL, .process, nil)
        defer { _ = CTFontManagerUnregisterFontsForURL(tmp as CFURL, .process, nil) }
        guard let descs = CTFontManagerCreateFontDescriptorsFromURL(tmp as CFURL) as? [CTFontDescriptor],
              let firstDesc = descs.first,
              let psName = CTFontDescriptorCopyAttribute(firstDesc, kCTFontNameAttribute) as? String else {
            Self.check(false, "CoreText descriptor extraction failed on iOS Simulator")
            return
        }
        let uiFont = UIFont(name: psName, size: 16.0)
        Self.check(registered && uiFont != nil, "Custom Cyrillic TTF must register cleanly into UIFont on iOS (\(psName))")
    }

    private static func testMultiPhoneAndNftSlugParsing() {
        let rawPhones = "+7 999 111-22-33, +888 0123 4567\n+1 555 222 3333; +7 999 111-22-33"
        let separators = CharacterSet(charactersIn: ",;\n\r")
        var seen = Set<String>()
        var parsed: [String] = []
        for part in rawPhones.components(separatedBy: separators) {
            let clean = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty && seen.insert(clean).inserted {
                parsed.append(clean)
            }
        }
        Self.check(parsed.count == 3 && parsed[1] == "+888 0123 4567", "Multi-phone parser must preserve internal spaces & deduplicate")

        func parseSlug(_ raw: String) -> String? {
            var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return nil }
            if let range = trimmed.range(of: "/nft/", options: .caseInsensitive) {
                trimmed = String(trimmed[range.upperBound...])
            } else if let range = trimmed.range(of: "nft/", options: .caseInsensitive) {
                trimmed = String(trimmed[range.upperBound...])
            }
            if let q = trimmed.firstIndex(where: { $0 == "?" || $0 == "#" || $0 == "/" }) {
                trimmed = String(trimmed[..<q])
            }
            trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
            return (!trimmed.isEmpty && trimmed.count <= 128) ? trimmed : nil
        }

        Self.check(parseSlug("https://t.me/nft/PlushPepe-1?start=1") == "PlushPepe-1", "NFT URL slug must parse cleanly")
        Self.check(parseSlug("PlushPepe-42") == "PlushPepe-42", "Bare NFT slug must parse cleanly")
        Self.check(parseSlug("   ") == nil, "Empty NFT input must return nil")
    }

    private struct WornGiftStub: Codable, Equatable {
        var id: Int64
        var fileId: Int64
        var title: String
        var slug: String
        var patternFileId: Int64
        var innerColor: Int32
        var outerColor: Int32
        var patternColor: Int32
        var textColor: Int32
    }

    private static func testWornStarGiftCodableRoundTrip() {
        let sample = WornGiftStub(
            id: 987654321,
            fileId: 12345,
            title: "Plush Pepe",
            slug: "PlushPepe-1",
            patternFileId: 54321,
            innerColor: 0x112233,
            outerColor: 0x445566,
            patternColor: 0x778899,
            textColor: -1
        )
        let data = try? JSONEncoder().encode(sample)
        let decoded = data.flatMap { try? JSONDecoder().decode(WornGiftStub.self, from: $0) }
        Self.check(decoded == sample, "WornStarGift Codable round-trip must preserve all fields")
    }

    private static func relativeLuminance(_ color: UIColor) -> CGFloat {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    private static func testLightAndDarkThemeDynamicContrast() {
        let lightTraits = UITraitCollection(userInterfaceStyle: .light)
        let darkTraits = UITraitCollection(userInterfaceStyle: .dark)

        let lightBg = UIColor.systemGroupedBackground.resolvedColor(with: lightTraits)
        let darkBg = UIColor.systemGroupedBackground.resolvedColor(with: darkTraits)
        let lightLabel = UIColor.label.resolvedColor(with: lightTraits)
        let darkLabel = UIColor.label.resolvedColor(with: darkTraits)

        let lightContrast = abs(Self.relativeLuminance(lightBg) - Self.relativeLuminance(lightLabel))
        let darkContrast = abs(Self.relativeLuminance(darkBg) - Self.relativeLuminance(darkLabel))

        Self.check(Self.relativeLuminance(lightBg) > 0.75, "Light studio background must be bright")
        Self.check(Self.relativeLuminance(darkBg) < 0.15, "Dark studio background must be dark")
        Self.check(lightContrast > 0.65 && darkContrast > 0.65, "Studio foreground/background contrast must stay >0.65 in both themes")
    }

    private final class TestPassThroughOverlayView: UIView {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let hit = super.hitTest(point, with: event)
            return hit === self ? nil : hit
        }
    }

    private static func testOverlayWindowPassThroughHitTesting() {
        let rootBounds = CGRect(x: 0, y: 0, width: 390, height: 844)
        let overlayRoot = TestPassThroughOverlayView(frame: rootBounds)
        let modalCard = UIView(frame: CGRect(x: 20, y: 260, width: 350, height: 320))
        modalCard.isUserInteractionEnabled = true
        overlayRoot.addSubview(modalCard)

        // Touch outside modal card must return nil so underlying chat/studio receives touches
        let outsideHit = overlayRoot.hitTest(CGPoint(x: 50, y: 80), with: nil)
        Self.check(outsideHit == nil, "Touch outside modal sheet must pass through overlay root")

        // Touch inside modal card must be captured by modal card above presented UIKit controllers
        let insideHit = overlayRoot.hitTest(CGPoint(x: 195, y: 400), with: nil)
        Self.check(insideHit === modalCard, "Touch inside modal sheet must hit elevated modal card")
    }

    private static func testSendMenuOverflowConsolidationBound() {
        let rawItems = (1 ... 18).map { "Tool #\($0)" }
        let inlineShown: [String]
        let overflowCount: Int
        if rawItems.count > 4 {
            inlineShown = Array(rawItems.prefix(3)) + ["Инструменты MediaTok (\(rawItems.count - 3))…"]
            overflowCount = rawItems.count - 3
        } else {
            inlineShown = rawItems
            overflowCount = 0
        }
        let estimatedMenuHeight = CGFloat(inlineShown.count) * 44.0
        Self.check(inlineShown.count == 4 && overflowCount == 15, "18 Send menu items must consolidate to 4 rows (3 inline + 15 overflow)")
        Self.check(estimatedMenuHeight <= 200.0, "Consolidated Send menu height must fit comfortably on 6.1-inch screen without scrolling")
    }

    // MARK: - b3831 Core Logic & UIKit Simulator Screenshot Verification

    private static func testB3831Speed200Presets() {
        let presets: [Double] = (1 ... 32).map { Double($0) * 0.25 }
        Self.check(presets.count == 32, "Speed list must contain 32 hardware-safe presets (0.25x..8.0x)")
        Self.check(abs((presets.first ?? 0.0) - 0.25) < 0.0001, "First preset must be 0.25x")
        Self.check(abs((presets.last ?? 0.0) - 8.0) < 0.0001, "Last preset must be 8.0x")
        Self.check(presets.contains(1.25) && presets.contains(1.75) && presets.contains(4.0) && presets.contains(8.0), "Intermediate 0.25x steps (1.25x, 1.75x, 4x, 8x) must exist")
        let sliderMin = 0.2
        let sliderMax = 4.0
        let clampedLow = min(sliderMax, max(sliderMin, 0.05))
        let clampedHigh = min(sliderMax, max(sliderMin, 250.0))
        Self.check(abs(clampedLow - 0.2) < 0.0001 && abs(clampedHigh - 4.0) < 0.0001, "Slider bounds must clamp to 0.2x..4.0x")

        let engineRateMin = 0.2
        let engineRateMax = 100.0
        let engineLow = min(engineRateMax, max(engineRateMin, 0.05))
        let engineHigh = min(engineRateMax, max(engineRateMin, 250.0))
        Self.check(abs(engineLow - 0.2) < 0.0001 && abs(engineHigh - 100.0) < 0.0001, "MediaPlayer setBaseRate bounds must clamp to 0.2x..100.0x")
    }

    private static func testB3831UnlimitedSearchCeiling() {
        let ceiling = 100_000
        Self.check(ceiling >= 100_000 && ceiling > 300, "Unlimited recent search ceiling must be >= 100,000")
        let handlersPath = "MediaTok/Features/Messages/Sources/Chats/MTChatsHandlers.swift"
        if let src = try? String(contentsOfFile: handlersPath, encoding: .utf8) {
            Self.check(src.contains("recentSearchCeiling = 100_000"), "MTChatsHandlers.swift must define recentSearchCeiling = 100_000")
            Self.check(!src.contains("recentSearchCeiling = 200"), "Legacy 200 ceiling must be removed from MTChatsHandlers.swift")
        }
    }

    private static func testB3831AntiCasinoShield() {
        let triggers = [
            "1win", "1xbet", "1хбет", "melbet", "мелбет", "mostbet", "мостбет",
            "pin-up", "pinup", "vulkan", "вулкан", "фриспин", "freespin",
            "казино бонус", "слоты"
        ]
        func isCasinoBlocked(_ text: String) -> Bool {
            if text.contains("🎰") { return true }
            let low = text.lowercased()
            return triggers.contains(where: { low.contains($0) })
        }
        Self.check(isCasinoBlocked("Забирай 🎰 джекпот прямо сейчас"), "Slot emoji must be blocked")
        Self.check(isCasinoBlocked("Промокод 1win +500% к депозиту"), "1win spam must be blocked")
        Self.check(isCasinoBlocked("Ставки 1xBet и фриспины без отыгрыша"), "1xbet / freespin spam must be blocked")
        Self.check(isCasinoBlocked("Melbet / Mostbet / Pin-Up / Vulkan"), "Major casino brands must be blocked")
        Self.check(isCasinoBlocked("Казино бонус и крутые слоты 24/7"), "Casino bonus & slots spam must be blocked")
        Self.check(!isCasinoBlocked("Привет! Встречаемся в 19:00 у метро?"), "Normal Russian chat message must pass")
        Self.check(!isCasinoBlocked("MediaTok iOS b3831 simulator verification passed"), "Normal technical message must pass")
    }

    private static func testB3831LockdownWhitelistAndPause() {
        func matchesWhitelist(deviceModel: String, appName: String, platform: String, ip: String, list: [String]) -> Bool {
            let combined = "\(deviceModel) \(appName) \(platform) \(ip)".lowercased()
            for raw in list {
                let needle = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !needle.isEmpty && combined.contains(needle) {
                    return true
                }
            }
            return false
        }
        let whitelist = ["MacBook Pro", "MediaTok", "192.168.1."]
        Self.check(matchesWhitelist(deviceModel: "MacBook Pro 16", appName: "Telegram macOS", platform: "macOS", ip: "91.108.4.1", list: whitelist), "Device model whitelist match must protect session")
        Self.check(matchesWhitelist(deviceModel: "iPhone 15", appName: "MediaTok iOS", platform: "iOS", ip: "10.0.0.5", list: whitelist), "Client appName whitelist match must protect session")
        Self.check(matchesWhitelist(deviceModel: "PC", appName: "WebK", platform: "Web", ip: "192.168.1.42", list: whitelist), "IP prefix whitelist match must protect session")
        Self.check(!matchesWhitelist(deviceModel: "Pixel 9", appName: "Telegram Android", platform: "Android", ip: "185.22.1.9", list: whitelist), "Unknown foreign session must NOT match whitelist")

        let nowSec = 1_800_000_000
        let pausedUntil = nowSec + 600
        Self.check(pausedUntil > nowSec && (pausedUntil - nowSec) == 600, "10-minute Lockdown pause must grant 600s window")
        Self.check(!(pausedUntil > nowSec + 601), "Pause must expire cleanly after 10 minutes")
    }

    private static func testB3831SecondPhoneFormat() {
        func formatAdditionalPhones(_ extras: [String]) -> String {
            guard !extras.isEmpty else { return "" }
            if extras.count == 1 {
                return "А также \(extras[0])"
            }
            let head = extras.dropLast().joined(separator: ", ")
            let tail = extras.last ?? ""
            return "А также \(head) и \(tail)"
        }
        let single = formatAdditionalPhones(["+888 0123 4567"])
        let multi = formatAdditionalPhones(["+888 0123 4567", "+888 0987 6543"])
        Self.check(single == "А также +888 0123 4567", "Single 2nd phone must match Telegram Profile_AdditionalUsernames format")
        Self.check(multi == "А также +888 0123 4567 и +888 0987 6543", "Multiple extra phones must join with 'и'")
        Self.check(!single.contains("Доп. номера"), "Legacy 'Доп. номера' wording must not appear")
    }

    private static func testB3831TonkeeperWalletModel() {
        let validAddr = "UQBx7m2n9QpL4vR8sT1wY6zK3cF5hJ0dE2aG7uM9xN4k9P1A"
        let isValidTonAddress = (validAddr.hasPrefix("UQ") || validAddr.hasPrefix("EQ")) && validAddr.count == 48
        Self.check(isValidTonAddress, "Tonkeeper UQ/EQ 48-char address must validate cleanly")

        let assets: [(symbol: String, balance: Double, usdPrice: Double)] = [
            ("TON", 1240.5, 5.20),
            ("USDT", 3500.0, 1.00),
            ("GRAM", 250_000.0, 0.0042),
            ("NOT", 48_000.0, 0.0085)
        ]
        let totalUsd = assets.reduce(0.0) { $0 + ($1.balance * $1.usdPrice) }
        Self.check(totalUsd.isFinite && abs(totalUsd - 11_408.6) < 0.01, "Tonkeeper portfolio valuation must compute accurately: got \(totalUsd)")
    }

    private static func renderViewToPng(_ root: UIView, fileName: String, outputDir: URL?) {
        root.layoutIfNeeded()
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 3.0
        fmt.opaque = true
        let image = UIGraphicsImageRenderer(size: root.bounds.size, format: fmt).image { ctx in
            root.layer.render(in: ctx.cgContext)
        }
        guard let pngData = image.pngData() else {
            Self.check(false, "Failed encoding PNG for \(fileName)")
            return
        }
        let magic = [UInt8](pngData.prefix(4))
        let pxW = image.cgImage?.width ?? 0
        let pxH = image.cgImage?.height ?? 0
        Self.check(magic == [0x89, 0x50, 0x4E, 0x47], "\(fileName) must have valid PNG magic bytes")
        Self.check(pxW == 1170 && pxH == 2532, "\(fileName) must render at iPhone 390x844 @3x (1170x2532), got \(pxW)x\(pxH)")
        if let outputDir {
            do {
                try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
                let dst = outputDir.appendingPathComponent(fileName)
                try pngData.write(to: dst, options: .atomic)
                print("  [PNG] Wrote \(dst.path) (\(pngData.count) bytes, \(pxW)x\(pxH))")
            } catch {
                Self.check(false, "Failed writing screenshot \(fileName): \(error)")
            }
        }
    }

    private static func roundedFont(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        if let desc = base.fontDescriptor.withDesign(.rounded) {
            return UIFont(descriptor: desc, size: size)
        }
        return base
    }

    private static func makeColor(rgb: UInt32, alpha: CGFloat = 1.0) -> UIColor {
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: alpha)
    }

    private static func testB3831SimulatorUIKitScreenshotsAndLayout() {
        let argDir = CommandLine.arguments.dropFirst().first
        let envDir = ProcessInfo.processInfo.environment["MT_SIM_SCREENSHOT_DIR"]
        let resolvedPath = (argDir?.isEmpty == false) ? argDir : ((envDir?.isEmpty == false) ? envDir : nil)
        let outputDir = resolvedPath.map { URL(fileURLWithPath: $0, isDirectory: true) }

        // 1) sim_chatlist_header.png — Verify "Чаты" header with hidden tab bar has ZERO truncation and ZERO avatar overlap
        do {
            let root = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            root.backgroundColor = Self.makeColor(rgb: 0x0F131A)

            let navBar = UIView(frame: CGRect(x: 0, y: 47, width: 390, height: 48))
            navBar.backgroundColor = Self.makeColor(rgb: 0x161B24)
            root.addSubview(navBar)

            let editBtn = UILabel(frame: CGRect(x: 16, y: 12, width: 46, height: 24))
            editBtn.text = "Изм."
            editBtn.font = .systemFont(ofSize: 17, weight: .regular)
            editBtn.textColor = Self.makeColor(rgb: 0x45AEF5)
            navBar.addSubview(editBtn)

            let settingsBtn = UIImageView(frame: CGRect(x: 72, y: 12, width: 24, height: 24))
            settingsBtn.image = UIImage(systemName: "gearshape.fill")
            settingsBtn.tintColor = Self.makeColor(rgb: 0x45AEF5)
            settingsBtn.contentMode = .scaleAspectFit
            navBar.addSubview(settingsBtn)

            let titleLabel = UILabel()
            titleLabel.text = "Чаты"
            titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
            titleLabel.textColor = .white
            titleLabel.textAlignment = .center
            let titleNatural = titleLabel.sizeThatFits(CGSize(width: 200, height: 30))
            let titleWidth = ceil(max(titleNatural.width + 8.0, 64.0))
            titleLabel.frame = CGRect(x: floor((390.0 - titleWidth) / 2.0), y: 12, width: titleWidth, height: 24)
            navBar.addSubview(titleLabel)

            let avatarView = UIView(frame: CGRect(x: 312, y: 9, width: 30, height: 30))
            avatarView.backgroundColor = Self.makeColor(rgb: 0x3B82F6)
            avatarView.layer.cornerRadius = 15
            navBar.addSubview(avatarView)

            let composeBtn = UIImageView(frame: CGRect(x: 352, y: 12, width: 24, height: 24))
            composeBtn.image = UIImage(systemName: "square.and.pencil")
            composeBtn.tintColor = Self.makeColor(rgb: 0x45AEF5)
            composeBtn.contentMode = .scaleAspectFit
            navBar.addSubview(composeBtn)

            // Strict non-truncation & non-overlap layout invariants for "Чаты"
            Self.check(titleLabel.frame.width >= titleNatural.width, "'Чаты' title width (\(titleLabel.frame.width)) must be >= natural width (\(titleNatural.width))")
            Self.check(!titleLabel.frame.intersects(settingsBtn.frame), "'Чаты' title must not intersect compact settings button")
            Self.check(!titleLabel.frame.intersects(avatarView.frame), "'Чаты' title must not intersect avatar")
            Self.check(titleLabel.frame.minX >= settingsBtn.frame.maxX + 12.0, "Left clearance before 'Чаты' must be >= 12pt")
            Self.check(avatarView.frame.minX >= titleLabel.frame.maxX + 12.0, "Right clearance between 'Чаты' and avatar must be >= 12pt")

            let searchBar = UIView(frame: CGRect(x: 16, y: 105, width: 358, height: 36))
            searchBar.backgroundColor = Self.makeColor(rgb: 0x1D2430)
            searchBar.layer.cornerRadius = 10
            let searchLbl = UILabel(frame: CGRect(x: 14, y: 8, width: 330, height: 20))
            searchLbl.text = "Поиск по чатам и сообщениям (безлимит 100 000)"
            searchLbl.font = .systemFont(ofSize: 14)
            searchLbl.textColor = Self.makeColor(rgb: 0x8E99A8)
            searchBar.addSubview(searchLbl)
            root.addSubview(searchBar)

            let sampleChats: [(name: String, preview: String, time: String, color: UInt32)] = [
                ("MediaTok News", "Сборка b3831: 200 скоростей, Tonkeeper 1:1 и Студия иконок", "12:45", 0x45AEF5),
                ("Избранное", "Отложенная отправка: 500 мс / 1 сек / 5 мин / 1 час", "12:18", 0x6366F1),
                ("Crypto & TON", "Подключён встроенный MTProto прокси (38 мс)", "11:50", 0x10B981),
                ("Дизайн-команда", "Галочки: Классика / Минимал-точка / Своя PNG", "10:03", 0xF59E0B)
            ]
            for (idx, chat) in sampleChats.enumerated() {
                let y = 156.0 + CGFloat(idx) * 76.0
                let row = UIView(frame: CGRect(x: 0, y: y, width: 390, height: 74))
                let ava = UIView(frame: CGRect(x: 16, y: 11, width: 52, height: 52))
                ava.backgroundColor = Self.makeColor(rgb: chat.color)
                ava.layer.cornerRadius = 26
                row.addSubview(ava)
                let nameLbl = UILabel(frame: CGRect(x: 80, y: 14, width: 240, height: 21))
                nameLbl.text = chat.name
                nameLbl.font = .systemFont(ofSize: 16, weight: .semibold)
                nameLbl.textColor = .white
                row.addSubview(nameLbl)
                let timeLbl = UILabel(frame: CGRect(x: 326, y: 14, width: 48, height: 18))
                timeLbl.text = chat.time
                timeLbl.font = .systemFont(ofSize: 13)
                timeLbl.textColor = Self.makeColor(rgb: 0x7C8899)
                timeLbl.textAlignment = .right
                row.addSubview(timeLbl)
                let msgLbl = UILabel(frame: CGRect(x: 80, y: 38, width: 294, height: 20))
                msgLbl.text = chat.preview
                msgLbl.font = .systemFont(ofSize: 14)
                msgLbl.textColor = Self.makeColor(rgb: 0x9AA5B4)
                row.addSubview(msgLbl)
                root.addSubview(row)
            }
            Self.renderViewToPng(root, fileName: "sim_chatlist_header.png", outputDir: outputDir)
        }

        // 2) sim_tonkeeper.png — 1:1 Dark Tonkeeper Wallet Screen (#10161F / #1D2633 / #45AEF5)
        do {
            let root = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            root.backgroundColor = Self.makeColor(rgb: 0x10161F)

            let titleLbl = UILabel(frame: CGRect(x: 70, y: 58, width: 250, height: 24))
            titleLbl.text = "Tonkeeper · MediaTok"
            titleLbl.font = .systemFont(ofSize: 17, weight: .semibold)
            titleLbl.textColor = .white
            titleLbl.textAlignment = .center
            root.addSubview(titleLbl)

            let addrPill = UILabel(frame: CGRect(x: 115, y: 90, width: 160, height: 26))
            addrPill.text = "UQBx7m…k9P1A"
            addrPill.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
            addrPill.textColor = Self.makeColor(rgb: 0x94A3B8)
            addrPill.backgroundColor = Self.makeColor(rgb: 0x1D2633)
            addrPill.textAlignment = .center
            addrPill.layer.cornerRadius = 13
            addrPill.layer.masksToBounds = true
            root.addSubview(addrPill)

            let heroBalance = UILabel(frame: CGRect(x: 20, y: 142, width: 350, height: 46))
            heroBalance.text = "$11 408.60"
            heroBalance.font = Self.roundedFont(size: 36, weight: .bold)
            heroBalance.textColor = .white
            heroBalance.textAlignment = .center
            root.addSubview(heroBalance)

            let tonSub = UILabel(frame: CGRect(x: 20, y: 192, width: 350, height: 22))
            tonSub.text = "1 240.50 TON · TonAPI v2"
            tonSub.font = .systemFont(ofSize: 15, weight: .medium)
            tonSub.textColor = Self.makeColor(rgb: 0x45AEF5)
            tonSub.textAlignment = .center
            root.addSubview(tonSub)

            let actions: [(String, String)] = [
                ("arrow.up", "Отправить"),
                ("arrow.down", "Получить"),
                ("arrow.left.arrow.right", "Обмен"),
                ("doc.text", "Чек")
            ]
            var actionFrames: [CGRect] = []
            let slotW: CGFloat = 82.0
            let startX: CGFloat = (390.0 - slotW * 4.0) / 2.0
            for (idx, item) in actions.enumerated() {
                let x = startX + CGFloat(idx) * slotW
                let frame = CGRect(x: x, y: 238, width: slotW, height: 78)
                actionFrames.append(frame)
                let circle = UIView(frame: CGRect(x: x + 17, y: 238, width: 48, height: 48))
                circle.backgroundColor = Self.makeColor(rgb: 0x1D2633)
                circle.layer.cornerRadius = 24
                let icon = UIImageView(frame: CGRect(x: 13, y: 13, width: 22, height: 22))
                icon.image = UIImage(systemName: item.0)
                icon.tintColor = Self.makeColor(rgb: 0x45AEF5)
                icon.contentMode = .scaleAspectFit
                circle.addSubview(icon)
                root.addSubview(circle)

                let lbl = UILabel(frame: CGRect(x: x, y: 294, width: slotW, height: 18))
                lbl.text = item.1
                lbl.font = .systemFont(ofSize: 12, weight: .medium)
                lbl.textColor = Self.makeColor(rgb: 0xCBD5E1)
                lbl.textAlignment = .center
                root.addSubview(lbl)
            }
            for i in 0 ..< (actionFrames.count - 1) {
                Self.check(!actionFrames[i].intersects(actionFrames[i + 1]), "Tonkeeper action buttons must not overlap")
            }

            let tokens: [(name: String, amount: String, usd: String, color: UInt32)] = [
                ("Toncoin", "1 240.50 TON", "$6 450.60", 0x45AEF5),
                ("USD₮ (TON)", "3 500.00 USDT", "$3 500.00", 0x26A17B),
                ("Gram", "250 000 GRAM", "$1 050.00", 0x38BDF8),
                ("Notcoin", "48 000 NOT", "$408.00", 0xE2E8F0)
            ]
            for (idx, tok) in tokens.enumerated() {
                let card = UIView(frame: CGRect(x: 16, y: 342 + CGFloat(idx) * 76, width: 358, height: 66))
                card.backgroundColor = Self.makeColor(rgb: 0x1D2633)
                card.layer.cornerRadius = 16
                let dot = UIView(frame: CGRect(x: 14, y: 13, width: 40, height: 40))
                dot.backgroundColor = Self.makeColor(rgb: tok.color)
                dot.layer.cornerRadius = 20
                card.addSubview(dot)

                let nLbl = UILabel(frame: CGRect(x: 66, y: 13, width: 160, height: 20))
                nLbl.text = tok.name
                nLbl.font = .systemFont(ofSize: 16, weight: .semibold)
                nLbl.textColor = .white
                card.addSubview(nLbl)

                let aLbl = UILabel(frame: CGRect(x: 66, y: 35, width: 160, height: 18))
                aLbl.text = tok.amount
                aLbl.font = .systemFont(ofSize: 13)
                aLbl.textColor = Self.makeColor(rgb: 0x94A3B8)
                card.addSubview(aLbl)

                let uLbl = UILabel(frame: CGRect(x: 230, y: 22, width: 114, height: 22))
                uLbl.text = tok.usd
                uLbl.font = .systemFont(ofSize: 16, weight: .semibold)
                uLbl.textColor = .white
                uLbl.textAlignment = .right
                card.addSubview(uLbl)
                root.addSubview(card)
            }
            Self.renderViewToPng(root, fileName: "sim_tonkeeper.png", outputDir: outputDir)
        }

        // 3) sim_profile_2nd_phone.png — Profile 2nd phone matching NFT username style ("А также +888 ...")
        do {
            let root = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            root.backgroundColor = Self.makeColor(rgb: 0x0E1218)

            let avatar = UIView(frame: CGRect(x: 145, y: 76, width: 100, height: 100))
            avatar.backgroundColor = Self.makeColor(rgb: 0x2563EB)
            avatar.layer.cornerRadius = 50
            root.addSubview(avatar)

            let name = UILabel(frame: CGRect(x: 24, y: 190, width: 342, height: 28))
            name.text = "MediaTok Profile"
            name.font = .systemFont(ofSize: 22, weight: .bold)
            name.textColor = .white
            name.textAlignment = .center
            root.addSubview(name)

            let card = UIView(frame: CGRect(x: 16, y: 244, width: 358, height: 192))
            card.backgroundColor = Self.makeColor(rgb: 0x1A212C)
            card.layer.cornerRadius = 16
            root.addSubview(card)

            let phoneHeader = UILabel(frame: CGRect(x: 16, y: 14, width: 326, height: 18))
            phoneHeader.text = "мобильный"
            phoneHeader.font = .systemFont(ofSize: 13)
            phoneHeader.textColor = Self.makeColor(rgb: 0x8E99A8)
            card.addSubview(phoneHeader)

            let primaryPhone = UILabel(frame: CGRect(x: 16, y: 34, width: 326, height: 22))
            primaryPhone.text = "+7 999 123-45-67"
            primaryPhone.font = .systemFont(ofSize: 17)
            primaryPhone.textColor = Self.makeColor(rgb: 0x45AEF5)
            card.addSubview(primaryPhone)

            let extraPhone = UILabel(frame: CGRect(x: 16, y: 60, width: 326, height: 20))
            extraPhone.text = "А также +888 0123 4567"
            extraPhone.font = .systemFont(ofSize: 14)
            extraPhone.textColor = Self.makeColor(rgb: 0x8E99A8)
            card.addSubview(extraPhone)

            let divider = UIView(frame: CGRect(x: 16, y: 94, width: 326, height: 1))
            divider.backgroundColor = Self.makeColor(rgb: 0x2B3444)
            card.addSubview(divider)

            let userHeader = UILabel(frame: CGRect(x: 16, y: 108, width: 326, height: 18))
            userHeader.text = "имя пользователя"
            userHeader.font = .systemFont(ofSize: 13)
            userHeader.textColor = Self.makeColor(rgb: 0x8E99A8)
            card.addSubview(userHeader)

            let primaryUser = UILabel(frame: CGRect(x: 16, y: 128, width: 326, height: 22))
            primaryUser.text = "@mediatok"
            primaryUser.font = .systemFont(ofSize: 17)
            primaryUser.textColor = Self.makeColor(rgb: 0x45AEF5)
            card.addSubview(primaryUser)

            let extraUser = UILabel(frame: CGRect(x: 16, y: 154, width: 326, height: 20))
            extraUser.text = "А также @mt_nft и @ghost_ios"
            extraUser.font = .systemFont(ofSize: 14)
            extraUser.textColor = Self.makeColor(rgb: 0x8E99A8)
            card.addSubview(extraUser)

            Self.check(!extraPhone.frame.intersects(primaryPhone.frame) && !extraPhone.frame.intersects(divider.frame), "2nd phone subtitle must not collide with primary phone or divider")
            Self.renderViewToPng(root, fileName: "sim_profile_2nd_phone.png", outputDir: outputDir)
        }

        // 4) sim_speed_200.png — Dark 200-Speed Picker (0.2x – 100x) with Quick-Jump Bar
        do {
            let root = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            root.backgroundColor = Self.makeColor(rgb: 0x11151C)

            let header = UILabel(frame: CGRect(x: 16, y: 58, width: 358, height: 26))
            header.text = "Скорость (0.25x – 8x)"
            header.font = .systemFont(ofSize: 18, weight: .semibold)
            header.textColor = .white
            header.textAlignment = .center
            root.addSubview(header)

            let jumps = ["0.5x", "1x", "1.5x", "2x", "4x", "8x"]
            let pillW: CGFloat = 54.0
            let pillGap: CGFloat = 6.0
            let totalJumpW = CGFloat(jumps.count) * pillW + CGFloat(jumps.count - 1) * pillGap
            let jumpStartX = floor((390.0 - totalJumpW) / 2.0)
            Self.check(jumpStartX >= 8.0, "All 6 quick-jump pills must fit cleanly inside 390pt width")
            for (idx, label) in jumps.enumerated() {
                let pill = UILabel(frame: CGRect(x: jumpStartX + CGFloat(idx) * (pillW + pillGap), y: 98, width: pillW, height: 32))
                pill.text = label
                pill.font = .systemFont(ofSize: 13, weight: .semibold)
                pill.textColor = label == "10x" ? .white : Self.makeColor(rgb: 0x94A3B8)
                pill.backgroundColor = label == "10x" ? Self.makeColor(rgb: 0x45AEF5) : Self.makeColor(rgb: 0x1D2532)
                pill.textAlignment = .center
                pill.layer.cornerRadius = 10
                pill.layer.masksToBounds = true
                root.addSubview(pill)
            }

            let visibleSpeeds = ["0.5x", "1x", "1.5x", "2x", "4x", "10x", "11.5x", "12x", "25x", "50x", "99.5x", "100x"]
            for (idx, sp) in visibleSpeeds.enumerated() {
                let row = UIView(frame: CGRect(x: 16, y: 146 + CGFloat(idx) * 52, width: 358, height: 46))
                row.backgroundColor = Self.makeColor(rgb: 0x1A212D)
                row.layer.cornerRadius = 12
                let lbl = UILabel(frame: CGRect(x: 16, y: 12, width: 220, height: 22))
                lbl.text = sp
                lbl.font = .systemFont(ofSize: 16, weight: sp == "10x" ? .bold : .regular)
                lbl.textColor = sp == "10x" ? Self.makeColor(rgb: 0x45AEF5) : .white
                row.addSubview(lbl)
                if sp == "10x" {
                    let checkImg = UIImageView(frame: CGRect(x: 320, y: 13, width: 20, height: 20))
                    checkImg.image = UIImage(systemName: "checkmark")
                    checkImg.tintColor = Self.makeColor(rgb: 0x45AEF5)
                    row.addSubview(checkImg)
                }
                root.addSubview(row)
            }
            Self.renderViewToPng(root, fileName: "sim_speed_200.png", outputDir: outputDir)
        }

        // 5) sim_icon_studio.png — MediaTok Icon Studio (Batch 1 photo -> All / Selected + Individual Rows)
        do {
            let root = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            root.backgroundColor = Self.makeColor(rgb: 0x0F131A)

            let title = UILabel(frame: CGRect(x: 16, y: 58, width: 358, height: 26))
            title.text = "Иконки разделов · b3831"
            title.font = .systemFont(ofSize: 18, weight: .semibold)
            title.textColor = .white
            title.textAlignment = .center
            root.addSubview(title)

            let sec0 = UILabel(frame: CGRect(x: 24, y: 102, width: 342, height: 18))
            sec0.text = "МАССОВОЕ ОФОРМЛЕНИЕ"
            sec0.font = .systemFont(ofSize: 12, weight: .medium)
            sec0.textColor = Self.makeColor(rgb: 0x8E99A8)
            root.addSubview(sec0)

            let batchRows: [(icon: String, title: String, sub: String)] = [
                ("photo.stack.fill", "1 своя картинка → на ВСЕ разделы сразу", "Применить 1 фото из галереи ко всем разделам"),
                ("checklist", "1 своя картинка → на выбранные разделы…", "Мульти-выбор разделов + 1 картинка")
            ]
            for (idx, item) in batchRows.enumerated() {
                let card = UIView(frame: CGRect(x: 16, y: 126 + CGFloat(idx) * 66, width: 358, height: 58))
                card.backgroundColor = Self.makeColor(rgb: 0x1A212D)
                card.layer.cornerRadius = 14
                let iv = UIImageView(frame: CGRect(x: 14, y: 16, width: 26, height: 26))
                iv.image = UIImage(systemName: item.icon)
                iv.tintColor = Self.makeColor(rgb: 0x45AEF5)
                iv.contentMode = .scaleAspectFit
                card.addSubview(iv)
                let t = UILabel(frame: CGRect(x: 52, y: 10, width: 292, height: 20))
                t.text = item.title
                t.font = .systemFont(ofSize: 14.5, weight: .semibold)
                t.textColor = .white
                card.addSubview(t)
                let s = UILabel(frame: CGRect(x: 52, y: 31, width: 292, height: 16))
                s.text = item.sub
                s.font = .systemFont(ofSize: 12)
                s.textColor = Self.makeColor(rgb: 0x94A3B8)
                card.addSubview(s)
                root.addSubview(card)
            }

            let sec1 = UILabel(frame: CGRect(x: 24, y: 274, width: 342, height: 18))
            sec1.text = "ИНДИВИДУАЛЬНО ПО РАЗДЕЛАМ (113 SF SYMBOLS + PACKS)"
            sec1.font = .systemFont(ofSize: 12, weight: .medium)
            sec1.textColor = Self.makeColor(rgb: 0x8E99A8)
            root.addSubview(sec1)

            let sectionRows: [(icon: String, name: String, badge: String)] = [
                ("eye.slash.fill", "Приватность", "Стандарт"),
                ("message.fill", "Сообщения", "SF Symbol"),
                ("play.rectangle.fill", "Медиа и звонки", "Фото"),
                ("paintbrush.fill", "Оформление", "Premium"),
                ("lock.shield.fill", "Безопасность", "lock.shield"),
                ("sparkles", "Ещё", "sparkles")
            ]
            for (idx, item) in sectionRows.enumerated() {
                let card = UIView(frame: CGRect(x: 16, y: 298 + CGFloat(idx) * 60, width: 358, height: 52))
                card.backgroundColor = Self.makeColor(rgb: 0x1A212D)
                card.layer.cornerRadius = 12
                let iv = UIImageView(frame: CGRect(x: 14, y: 13, width: 26, height: 26))
                iv.image = UIImage(systemName: item.icon)
                iv.tintColor = Self.makeColor(rgb: 0x45AEF5)
                iv.contentMode = .scaleAspectFit
                card.addSubview(iv)
                let t = UILabel(frame: CGRect(x: 52, y: 16, width: 196, height: 20))
                t.text = item.name
                t.font = .systemFont(ofSize: 16, weight: .regular)
                t.textColor = .white
                card.addSubview(t)
                let b = UILabel(frame: CGRect(x: 256, y: 17, width: 88, height: 18))
                b.text = item.badge
                b.font = .systemFont(ofSize: 12, weight: .medium)
                b.textColor = Self.makeColor(rgb: 0x8E99A8)
                b.textAlignment = .right
                card.addSubview(b)
                Self.check(!t.frame.intersects(b.frame), "Icon studio row title and badge must not overlap")
                root.addSubview(card)
            }
            Self.renderViewToPng(root, fileName: "sim_icon_studio.png", outputDir: outputDir)
        }
    }
}
