import Foundation
import UIKit
import CoreImage
import CryptoKit
import Security
import AsyncDisplayKit
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import Display
import ItemListUI
import ContextUI
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings
import MTAppearance

// ============================================================================
// MediaTok Wave 28 — Visual + Real Multi-Wallets Hub & Profile ••• Integration:
//   • Gram (@gram)       — Visual (GRAM/TON/USDT + UQ... + 1:1 via @gram cheques)
//                          + Real (TonAPI v2 On-Chain TON/GRAM/USDT + Bio ton://transfer + @gram)
//   • CryptoBot (@send)  — Visual (USDT/TON/BTC/ETH/GRAM/NOT + P2P 99.8% + 1:1 via @send cheques)
//                          + Real (Official Crypto Pay API Keychain getBalance & createCheck + @send)
//   • xRocket (@xrocket) — Visual (TON/USDT/XROCK/GRAM/TRX + Multi-cheque stats + 1:1 via @xrocket)
//                          + Real (Official xRocket Pay API Keychain app/info & multi-cheque + @xrocket)
// ============================================================================

private final class MTWave28Box<T>: @unchecked Sendable {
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

// MARK: - Public Models & Enums

/// Controls which wallet replaces the built-in Settings «Деньги» (`Settings_Money`) row.
public enum MTMoneyTabProvider: String, Codable, Equatable, CaseIterable {
    case standard = "standard"
    case tonkeeper = "tonkeeper"
    case cryptobot = "cryptobot"
    case xrocket = "xrocket"
    case gram = "gram"

    public var settingsRowTitle: String {
        switch self {
        case .standard: return "Стандартный (Деньги)"
        case .tonkeeper: return "Tonkeeper"
        case .cryptobot: return "CryptoBot"
        case .xrocket: return "xRocket"
        case .gram: return "Gram Wallet"
        }
    }

    public var walletProvider: MTWalletProviderKind? {
        switch self {
        case .standard: return nil
        case .tonkeeper: return .tonkeeper
        case .cryptobot: return .cryptoBot
        case .xrocket: return .xRocket
        case .gram: return .gram
        }
    }

    public func settingsTileIcon(size: CGFloat = 30.0) -> UIImage? {
        return self.walletProvider?.brandBadgeIcon(size: size, squircle: true)
    }

    public func menuBadgeIcon(size: CGFloat = 24.0) -> UIImage? {
        return self.walletProvider?.brandBadgeIcon(size: size, squircle: self == .tonkeeper)
    }
}

public enum MTWalletProviderKind: String, Codable, Equatable, CaseIterable {
    case tonkeeper = "tonkeeper"
    case gram = "gram"
    case cryptoBot = "cryptobot"
    case xRocket = "xrocket"

    public var botUsername: String {
        switch self {
        case .tonkeeper: return "tonkeeper"
        case .gram: return "gram"
        case .cryptoBot: return "send"
        case .xRocket: return "xrocket"
        }
    }

    public var emoji: String {
        switch self {
        case .tonkeeper: return "💎"
        case .gram: return "💎"
        case .cryptoBot: return "🦋"
        case .xRocket: return "🚀"
        }
    }

    public var shortBrand: String {
        switch self {
        case .tonkeeper: return "Tonkeeper"
        case .gram: return "Gram"
        case .cryptoBot: return "CryptoBot"
        case .xRocket: return "xRocket"
        }
    }

    public var screenTitle: String {
        switch self {
        case .tonkeeper: return "Tonkeeper"
        case .gram: return "Gram (@gram)"
        case .cryptoBot: return "CryptoBot (@send)"
        case .xRocket: return "xRocket (@xrocket)"
        }
    }

    public func peerMenuTitle(isOwnProfile: Bool) -> String {
        if isOwnProfile {
            switch self {
            case .tonkeeper: return "Tonkeeper (Нативный 1:1)"
            case .gram: return "Кошелёк Gram (Визуал + Рил)"
            case .cryptoBot: return "CryptoBot @send (Визуал + Рил)"
            case .xRocket: return "xRocket @xrocket (Визуал + Рил)"
            }
        }
        switch self {
        case .tonkeeper: return "Отправить через Tonkeeper"
        case .gram: return "Отправить Gram (@gram)"
        case .cryptoBot: return "Отправить CryptoBot (@send)"
        case .xRocket: return "Отправить xRocket (@xrocket)"
        }
    }

    public var peerMenuTitle: String {
        return self.peerMenuTitle(isOwnProfile: true)
    }

    public var menuSymbolName: String {
        switch self {
        case .tonkeeper: return "diamond.fill"
        case .gram: return "diamond.fill"
        case .cryptoBot: return "paperplane.circle.fill"
        case .xRocket: return "flame.circle.fill"
        }
    }

    private static let brandBadgeCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 24
        cache.totalCostLimit = 2 * 1024 * 1024
        return cache
    }()

    public static func clearBrandBadgeCache() {
        brandBadgeCache.removeAllObjects()
    }

    /// Original-style full-color vector brand badge (Tonkeeper 1:1 dark squircle + #45AEF5 crystal,
    /// Gram crystal, CryptoBot butterfly, xRocket rocket).
    public func brandBadgeIcon(size: CGFloat = 24.0, squircle: Bool = false) -> UIImage {
        let cacheKey = "\(self.rawValue)_\(Int((size * 10.0).rounded()))_\(squircle ? 1 : 0)" as NSString
        if let cached = MTWalletProviderKind.brandBadgeCache.object(forKey: cacheKey) {
            return cached
        }
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 3.0
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(x: 0, y: 0, width: size, height: size)
            let s = size / 24.0

            // Squircle (for Settings tiles / Tonkeeper 1:1) or Circular brand gradient background
            cg.saveGState()
            let insetRect = rect.insetBy(dx: 0.4 * s, dy: 0.4 * s)
            if squircle || self == .tonkeeper {
                UIBezierPath(roundedRect: insetRect, cornerRadius: size * 0.23).addClip()
            } else {
                UIBezierPath(ovalIn: insetRect).addClip()
            }
            let colors: [CGColor]
            switch self {
            case .tonkeeper:
                colors = [
                    UIColor(red: 0.063, green: 0.086, blue: 0.122, alpha: 1.0).cgColor, // #10161F
                    UIColor(red: 0.106, green: 0.153, blue: 0.216, alpha: 1.0).cgColor  // #1B2737
                ]
            case .gram:
                colors = [
                    UIColor(red: 0.00, green: 0.65, blue: 1.00, alpha: 1.0).cgColor,
                    UIColor(red: 0.00, green: 0.48, blue: 0.85, alpha: 1.0).cgColor
                ]
            case .cryptoBot:
                colors = [
                    UIColor(red: 0.18, green: 0.72, blue: 1.00, alpha: 1.0).cgColor,
                    UIColor(red: 0.08, green: 0.49, blue: 0.90, alpha: 1.0).cgColor
                ]
            case .xRocket:
                colors = [
                    UIColor(red: 0.43, green: 0.30, blue: 1.00, alpha: 1.0).cgColor,
                    UIColor(red: 0.13, green: 0.59, blue: 0.96, alpha: 1.0).cgColor
                ]
            }
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0.0, 1.0]) {
                cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: size, y: size), options: [])
            }
            cg.restoreGState()

            switch self {
            case .tonkeeper:
                // 1:1 Tonkeeper 3-facet sky-blue crystal (#45AEF5) inside dark squircle
                let topPt = CGPoint(x: 12.0 * s, y: 4.8 * s)
                let leftPt = CGPoint(x: 4.8 * s, y: 8.6 * s)
                let rightPt = CGPoint(x: 19.2 * s, y: 8.6 * s)
                let midPt = CGPoint(x: 12.0 * s, y: 11.7 * s)
                let botPt = CGPoint(x: 12.0 * s, y: 19.5 * s)

                // Top facet (luminous highlight sky blue)
                let topFacet = UIBezierPath()
                topFacet.move(to: topPt)
                topFacet.addLine(to: rightPt)
                topFacet.addLine(to: midPt)
                topFacet.addLine(to: leftPt)
                topFacet.close()
                UIColor(red: 0.451, green: 0.788, blue: 1.000, alpha: 1.0).setFill() // #73C9FF
                topFacet.fill()

                // Left facet (Tonkeeper signature #45AEF5)
                let leftFacet = UIBezierPath()
                leftFacet.move(to: leftPt)
                leftFacet.addLine(to: midPt)
                leftFacet.addLine(to: botPt)
                leftFacet.close()
                UIColor(red: 0.271, green: 0.682, blue: 0.961, alpha: 1.0).setFill() // #45AEF5
                leftFacet.fill()

                // Right facet (deep rich cobalt blue)
                let rightFacet = UIBezierPath()
                rightFacet.move(to: rightPt)
                rightFacet.addLine(to: botPt)
                rightFacet.addLine(to: midPt)
                rightFacet.close()
                UIColor(red: 0.145, green: 0.514, blue: 0.855, alpha: 1.0).setFill() // #2583DA
                rightFacet.fill()

                // Crisp subtle specular border on dark squircle
                let border = UIBezierPath(roundedRect: insetRect.insetBy(dx: 0.35 * s, dy: 0.35 * s), cornerRadius: size * 0.22)
                UIColor(white: 1.0, alpha: 0.12).setStroke()
                border.lineWidth = 0.65 * s
                border.stroke()

            case .gram:
                // Authentic TON / Gram geometric crystal emblem
                let crystal = UIBezierPath()
                crystal.move(to: CGPoint(x: 7.4 * s, y: 7.3 * s))
                crystal.addLine(to: CGPoint(x: 16.6 * s, y: 7.3 * s))
                crystal.addQuadCurve(to: CGPoint(x: 18.0 * s, y: 9.4 * s), controlPoint: CGPoint(x: 18.4 * s, y: 7.3 * s))
                crystal.addLine(to: CGPoint(x: 12.6 * s, y: 18.3 * s))
                crystal.addQuadCurve(to: CGPoint(x: 11.4 * s, y: 18.3 * s), controlPoint: CGPoint(x: 12.0 * s, y: 19.2 * s))
                crystal.addLine(to: CGPoint(x: 6.0 * s, y: 9.4 * s))
                crystal.addQuadCurve(to: CGPoint(x: 7.4 * s, y: 7.3 * s), controlPoint: CGPoint(x: 5.6 * s, y: 7.3 * s))
                crystal.close()
                UIColor.white.setStroke()
                crystal.lineWidth = 1.75 * s
                crystal.lineJoinStyle = .round
                crystal.lineCapStyle = .round
                crystal.stroke()

                let ridge = UIBezierPath()
                ridge.move(to: CGPoint(x: 12.0 * s, y: 7.5 * s))
                ridge.addLine(to: CGPoint(x: 12.0 * s, y: 18.2 * s))
                ridge.lineWidth = 1.45 * s
                ridge.lineCapStyle = .round
                ridge.stroke()

            case .cryptoBot:
                // Authentic CryptoBot (@send) symmetrical butterfly emblem
                UIColor.white.setFill()
                // Left upper wing
                let lu = UIBezierPath()
                lu.move(to: CGPoint(x: 11.4 * s, y: 11.6 * s))
                lu.addCurve(to: CGPoint(x: 5.5 * s, y: 7.4 * s), controlPoint1: CGPoint(x: 9.8 * s, y: 7.6 * s), controlPoint2: CGPoint(x: 6.8 * s, y: 6.4 * s))
                lu.addCurve(to: CGPoint(x: 6.7 * s, y: 12.9 * s), controlPoint1: CGPoint(x: 4.5 * s, y: 8.6 * s), controlPoint2: CGPoint(x: 4.9 * s, y: 12.1 * s))
                lu.addQuadCurve(to: CGPoint(x: 11.4 * s, y: 12.7 * s), controlPoint: CGPoint(x: 9.0 * s, y: 13.4 * s))
                lu.close()
                lu.fill()

                // Right upper wing
                let ru = UIBezierPath()
                ru.move(to: CGPoint(x: 12.6 * s, y: 11.6 * s))
                ru.addCurve(to: CGPoint(x: 18.5 * s, y: 7.4 * s), controlPoint1: CGPoint(x: 14.2 * s, y: 7.6 * s), controlPoint2: CGPoint(x: 17.2 * s, y: 6.4 * s))
                ru.addCurve(to: CGPoint(x: 17.3 * s, y: 12.9 * s), controlPoint1: CGPoint(x: 19.5 * s, y: 8.6 * s), controlPoint2: CGPoint(x: 19.1 * s, y: 12.1 * s))
                ru.addQuadCurve(to: CGPoint(x: 12.6 * s, y: 12.7 * s), controlPoint: CGPoint(x: 15.0 * s, y: 13.4 * s))
                ru.close()
                ru.fill()

                // Left lower wing
                let ll = UIBezierPath()
                ll.move(to: CGPoint(x: 11.4 * s, y: 13.2 * s))
                ll.addCurve(to: CGPoint(x: 7.4 * s, y: 16.9 * s), controlPoint1: CGPoint(x: 8.8 * s, y: 13.4 * s), controlPoint2: CGPoint(x: 6.8 * s, y: 15.2 * s))
                ll.addCurve(to: CGPoint(x: 11.4 * s, y: 15.6 * s), controlPoint1: CGPoint(x: 8.3 * s, y: 18.2 * s), controlPoint2: CGPoint(x: 10.6 * s, y: 17.4 * s))
                ll.close()
                ll.fill()

                // Right lower wing
                let rl = UIBezierPath()
                rl.move(to: CGPoint(x: 12.6 * s, y: 13.2 * s))
                rl.addCurve(to: CGPoint(x: 16.6 * s, y: 16.9 * s), controlPoint1: CGPoint(x: 15.2 * s, y: 13.4 * s), controlPoint2: CGPoint(x: 17.2 * s, y: 15.2 * s))
                rl.addCurve(to: CGPoint(x: 12.6 * s, y: 15.6 * s), controlPoint1: CGPoint(x: 15.7 * s, y: 18.2 * s), controlPoint2: CGPoint(x: 13.4 * s, y: 17.4 * s))
                rl.close()
                rl.fill()

                // Central butterfly body
                let body = UIBezierPath(roundedRect: CGRect(x: 11.45 * s, y: 9.2 * s, width: 1.1 * s, height: 7.2 * s), cornerRadius: 0.55 * s)
                body.fill()

            case .xRocket:
                // Authentic xRocket diagonal rocket emblem
                UIColor.white.setFill()
                // Rocket body pointing top-right
                let hull = UIBezierPath()
                hull.move(to: CGPoint(x: 17.6 * s, y: 6.4 * s))
                hull.addCurve(to: CGPoint(x: 11.0 * s, y: 15.4 * s), controlPoint1: CGPoint(x: 17.4 * s, y: 10.2 * s), controlPoint2: CGPoint(x: 14.8 * s, y: 13.6 * s))
                hull.addLine(to: CGPoint(x: 8.6 * s, y: 13.0 * s))
                hull.addCurve(to: CGPoint(x: 17.6 * s, y: 6.4 * s), controlPoint1: CGPoint(x: 10.4 * s, y: 9.2 * s), controlPoint2: CGPoint(x: 13.8 * s, y: 6.6 * s))
                hull.close()
                hull.fill()

                // Top-left fin
                let finL = UIBezierPath()
                finL.move(to: CGPoint(x: 10.0 * s, y: 10.4 * s))
                finL.addLine(to: CGPoint(x: 6.8 * s, y: 11.0 * s))
                finL.addLine(to: CGPoint(x: 8.5 * s, y: 12.7 * s))
                finL.close()
                finL.fill()

                // Bottom-right fin
                let finR = UIBezierPath()
                finR.move(to: CGPoint(x: 13.6 * s, y: 14.0 * s))
                finR.addLine(to: CGPoint(x: 13.0 * s, y: 17.2 * s))
                finR.addLine(to: CGPoint(x: 11.3 * s, y: 15.5 * s))
                finR.close()
                finR.fill()

                // Exhaust flame
                UIColor(red: 0.72, green: 0.94, blue: 1.0, alpha: 0.95).setFill()
                let flame = UIBezierPath()
                flame.move(to: CGPoint(x: 8.5 * s, y: 13.7 * s))
                flame.addLine(to: CGPoint(x: 6.1 * s, y: 17.9 * s))
                flame.addLine(to: CGPoint(x: 10.3 * s, y: 15.5 * s))
                flame.close()
                flame.fill()

                // Porthole window
                UIColor(red: 0.28, green: 0.42, blue: 0.98, alpha: 1.0).setFill()
                UIBezierPath(ovalIn: CGRect(x: 12.5 * s, y: 9.5 * s, width: 2.3 * s, height: 2.3 * s)).fill()
            }
        }
        let rendered = img.withRenderingMode(.alwaysOriginal)
        let px = Int(size * 3.0)
        MTWalletProviderKind.brandBadgeCache.setObject(rendered, forKey: cacheKey, cost: max(1, px * px * 4))
        return rendered
    }

    public var supportedAssets: [String] {
        switch self {
        case .tonkeeper: return ["TON", "USDT", "GRAM", "NOT"]
        case .gram: return ["GRAM", "TON", "USDT"]
        case .cryptoBot: return ["USDT", "TON", "BTC", "ETH", "GRAM", "NOT"]
        case .xRocket: return ["TON", "USDT", "XROCK", "GRAM", "TRX"]
        }
    }

    public var defaultChequeAsset: String {
        switch self {
        case .tonkeeper: return "TON"
        case .gram: return "GRAM"
        case .cryptoBot: return "USDT"
        case .xRocket: return "TON"
        }
    }

    public var defaultChequeAmount: Double {
        switch self {
        case .tonkeeper: return 10.0
        case .gram: return 5000.0
        case .cryptoBot: return 50.0
        case .xRocket: return 10.0
        }
    }

    /// Vector coin icon for Tonkeeper asset cards (Toncoin, USD₮ on TON, Gram, Notcoin, generic jettons).
    public static func assetBadgeIcon(for asset: String, size: CGFloat = 40.0) -> UIImage {
        let key = asset.uppercased()
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 3.0
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(x: 0, y: 0, width: size, height: size)
            let s = size / 40.0

            switch key {
            case "TON", "TONCOIN":
                cg.saveGState()
                UIBezierPath(ovalIn: rect.insetBy(dx: 0.5 * s, dy: 0.5 * s)).addClip()
                let cols = [
                    UIColor(red: 0.00, green: 0.659, blue: 0.969, alpha: 1.0).cgColor,
                    UIColor(red: 0.00, green: 0.533, blue: 0.878, alpha: 1.0).cgColor
                ]
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols as CFArray, locations: [0, 1]) {
                    cg.drawLinearGradient(g, start: .zero, end: CGPoint(x: size, y: size), options: [])
                }
                cg.restoreGState()
                let p = UIBezierPath()
                p.move(to: CGPoint(x: 12.6 * s, y: 12.2 * s))
                p.addLine(to: CGPoint(x: 27.4 * s, y: 12.2 * s))
                p.addQuadCurve(to: CGPoint(x: 29.6 * s, y: 15.6 * s), controlPoint: CGPoint(x: 30.2 * s, y: 12.2 * s))
                p.addLine(to: CGPoint(x: 21.0 * s, y: 30.0 * s))
                p.addQuadCurve(to: CGPoint(x: 19.0 * s, y: 30.0 * s), controlPoint: CGPoint(x: 20.0 * s, y: 31.4 * s))
                p.addLine(to: CGPoint(x: 10.4 * s, y: 15.6 * s))
                p.addQuadCurve(to: CGPoint(x: 12.6 * s, y: 12.2 * s), controlPoint: CGPoint(x: 9.8 * s, y: 12.2 * s))
                p.close()
                UIColor.white.setStroke()
                p.lineWidth = 2.6 * s
                p.lineJoinStyle = .round
                p.stroke()
                let mid = UIBezierPath()
                mid.move(to: CGPoint(x: 20.0 * s, y: 12.4 * s))
                mid.addLine(to: CGPoint(x: 20.0 * s, y: 29.8 * s))
                mid.lineWidth = 2.2 * s
                mid.lineCapStyle = .round
                mid.stroke()

            case "USDT", "USD₮", "JUSDT":
                UIColor(red: 0.149, green: 0.631, blue: 0.482, alpha: 1.0).setFill() // Tether #26A17B
                UIBezierPath(ovalIn: rect.insetBy(dx: 0.5 * s, dy: 0.5 * s)).fill()
                let sym = "₮" as NSString
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 21.0 * s, weight: .bold),
                    .foregroundColor: UIColor.white
                ]
                let sz = sym.size(withAttributes: attrs)
                sym.draw(at: CGPoint(x: (size - sz.width) * 0.5, y: (size - sz.height) * 0.5 - 0.5 * s), withAttributes: attrs)
                // Mini TON network badge at bottom-right (1:1 Tonkeeper USD₮ on TON)
                let badgeR = CGRect(x: 26.0 * s, y: 26.0 * s, width: 13.5 * s, height: 13.5 * s)
                UIColor(red: 0.063, green: 0.086, blue: 0.122, alpha: 1.0).setFill()
                UIBezierPath(ovalIn: badgeR.insetBy(dx: -1.4 * s, dy: -1.4 * s)).fill()
                UIColor(red: 0.00, green: 0.596, blue: 0.918, alpha: 1.0).setFill()
                UIBezierPath(ovalIn: badgeR).fill()
                let mini = UIBezierPath()
                mini.move(to: CGPoint(x: 29.6 * s, y: 30.0 * s))
                mini.addLine(to: CGPoint(x: 35.9 * s, y: 30.0 * s))
                mini.addLine(to: CGPoint(x: 32.75 * s, y: 36.2 * s))
                mini.close()
                UIColor.white.setStroke()
                mini.lineWidth = 1.2 * s
                mini.lineJoinStyle = .round
                mini.stroke()

            case "GRAM":
                cg.saveGState()
                UIBezierPath(ovalIn: rect.insetBy(dx: 0.5 * s, dy: 0.5 * s)).addClip()
                let cols = [
                    UIColor(red: 0.16, green: 0.72, blue: 1.00, alpha: 1.0).cgColor,
                    UIColor(red: 0.00, green: 0.46, blue: 0.86, alpha: 1.0).cgColor
                ]
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols as CFArray, locations: [0, 1]) {
                    cg.drawLinearGradient(g, start: .zero, end: CGPoint(x: size, y: size), options: [])
                }
                cg.restoreGState()
                let sym = "G" as NSString
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 20.0 * s, weight: .heavy),
                    .foregroundColor: UIColor.white
                ]
                let sz = sym.size(withAttributes: attrs)
                sym.draw(at: CGPoint(x: (size - sz.width) * 0.5, y: (size - sz.height) * 0.5), withAttributes: attrs)

            case "NOT", "NOTCOIN":
                UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0).setFill()
                let oval = UIBezierPath(ovalIn: rect.insetBy(dx: 1.0 * s, dy: 1.0 * s))
                oval.fill()
                UIColor(white: 1.0, alpha: 0.25).setStroke()
                oval.lineWidth = 1.2 * s
                oval.stroke()
                let tri = UIBezierPath()
                tri.move(to: CGPoint(x: 11.8 * s, y: 13.5 * s))
                tri.addLine(to: CGPoint(x: 28.2 * s, y: 13.5 * s))
                tri.addLine(to: CGPoint(x: 20.0 * s, y: 28.5 * s))
                tri.close()
                UIColor.white.setStroke()
                tri.lineWidth = 2.6 * s
                tri.lineJoinStyle = .round
                tri.stroke()

            default:
                cg.saveGState()
                UIBezierPath(ovalIn: rect.insetBy(dx: 0.5 * s, dy: 0.5 * s)).addClip()
                let cols = [
                    UIColor(red: 0.22, green: 0.34, blue: 0.54, alpha: 1.0).cgColor,
                    UIColor(red: 0.12, green: 0.19, blue: 0.32, alpha: 1.0).cgColor
                ]
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols as CFArray, locations: [0, 1]) {
                    cg.drawLinearGradient(g, start: .zero, end: CGPoint(x: size, y: size), options: [])
                }
                cg.restoreGState()
                let sym = String(key.prefix(2)) as NSString
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 14.0 * s, weight: .bold),
                    .foregroundColor: UIColor.white
                ]
                let sz = sym.size(withAttributes: attrs)
                sym.draw(at: CGPoint(x: (size - sz.width) * 0.5, y: (size - sz.height) * 0.5), withAttributes: attrs)
            }
        }
        return img.withRenderingMode(.alwaysOriginal)
    }
}

public enum MTWalletChequeDirection: String, Codable, Equatable, CaseIterable {
    case outgoingFromMe = "outgoing"
    case incomingFromPeer = "incoming"

    public var displayTitle: String {
        switch self {
        case .outgoingFromMe: return "Исходящий чек от меня"
        case .incomingFromPeer: return "Входящий чек от собеседника"
        }
    }

    public var shortBadge: String {
        switch self {
        case .outgoingFromMe: return "↑ Исходящий"
        case .incomingFromPeer: return "↓ Входящий"
        }
    }
}

public struct MTWalletSpotRates: Codable, Equatable {
    public var tonUsd: Double
    public var tonRub: Double
    public var gramUsd: Double
    public var gramRub: Double
    public var usdtUsd: Double
    public var usdtRub: Double
    public var btcUsd: Double
    public var btcRub: Double
    public var ethUsd: Double
    public var ethRub: Double
    public var notUsd: Double
    public var notRub: Double
    public var trxUsd: Double
    public var trxRub: Double
    public var xrockUsd: Double
    public var xrockRub: Double
    public var fetchedAt: TimeInterval

    private enum CodingKeys: String, CodingKey {
        case tonUsd, tonRub, gramUsd, gramRub, usdtUsd, usdtRub
        case btcUsd, btcRub, ethUsd, ethRub, notUsd, notRub
        case trxUsd, trxRub, xrockUsd, xrockRub, fetchedAt
    }

    public static let fallback = MTWalletSpotRates(
        tonUsd: 5.25,
        tonRub: 506.10,
        gramUsd: 0.0042,
        gramRub: 0.405,
        usdtUsd: 1.00,
        usdtRub: 96.40,
        btcUsd: 94500.0,
        btcRub: 9109800.0,
        ethUsd: 3320.0,
        ethRub: 320048.0,
        notUsd: 0.0074,
        notRub: 0.713,
        trxUsd: 0.242,
        trxRub: 23.33,
        xrockUsd: 0.048,
        xrockRub: 4.63,
        fetchedAt: 0
    )

    public func unitPrice(for asset: String) -> (usd: Double, rub: Double) {
        switch asset.uppercased() {
        case "TON", "TONCOIN":
            return (tonUsd, tonRub)
        case "GRAM":
            return (gramUsd, gramRub)
        case "USDT", "USD₮", "JUSDT":
            return (usdtUsd, usdtRub)
        case "BTC", "BITCOIN":
            return (btcUsd, btcRub)
        case "ETH", "ETHEREUM":
            return (ethUsd, ethRub)
        case "NOT", "NOTCOIN":
            return (notUsd, notRub)
        case "TRX", "TRON":
            return (trxUsd, trxRub)
        case "XROCK":
            return (xrockUsd, xrockRub)
        default:
            return (0.0, 0.0)
        }
    }

    public func convert(amount: Double, asset: String) -> (usd: Double, rub: Double) {
        let p = unitPrice(for: asset)
        return (amount * p.usd, amount * p.rub)
    }

    public func sumPortfolio(_ balances: [String: Double]) -> (usd: Double, rub: Double) {
        var totalUsd = 0.0
        var totalRub = 0.0
        for (asset, qty) in balances where qty > 0 {
            let v = convert(amount: qty, asset: asset)
            totalUsd += v.usd
            totalRub += v.rub
        }
        return (totalUsd, totalRub)
    }
}

public struct MTWalletOnChainSnapshot: Codable, Equatable {
    public var address: String
    public var accountStatus: String
    public var tonBalance: Double
    public var gramBalance: Double
    public var usdtBalance: Double
    public var extraJettons: [String: Double]
    public var fetchedAt: TimeInterval

    private enum CodingKeys: String, CodingKey {
        case address, accountStatus, tonBalance, gramBalance, usdtBalance, extraJettons, fetchedAt
    }

    public init(
        address: String,
        accountStatus: String,
        tonBalance: Double,
        gramBalance: Double,
        usdtBalance: Double,
        extraJettons: [String: Double] = [:],
        fetchedAt: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.address = address
        self.accountStatus = accountStatus
        self.tonBalance = tonBalance
        self.gramBalance = gramBalance
        self.usdtBalance = usdtBalance
        self.extraJettons = extraJettons
        self.fetchedAt = fetchedAt
    }
}

public struct MTWalletHistoryEntry: Codable, Equatable {
    public let id: String
    public let timestamp: Int64
    public let provider: MTWalletProviderKind
    public let isRealMode: Bool
    public let direction: MTWalletChequeDirection
    public let asset: String
    public let amount: Double
    public let activations: Int
    public let usdValue: Double
    public let rubValue: Double
    public let peerIdRaw: Int64
    public let peerTitle: String
    public let chequeCode: String
    public let comment: String

    private enum CodingKeys: String, CodingKey {
        case id, timestamp, provider, isRealMode, direction, asset, amount
        case activations, usdValue, rubValue, peerIdRaw, peerTitle, chequeCode, comment
    }

    public init(
        id: String = UUID().uuidString,
        timestamp: Int64 = Int64(Date().timeIntervalSince1970),
        provider: MTWalletProviderKind,
        isRealMode: Bool,
        direction: MTWalletChequeDirection,
        asset: String,
        amount: Double,
        activations: Int,
        usdValue: Double,
        rubValue: Double,
        peerIdRaw: Int64,
        peerTitle: String,
        chequeCode: String,
        comment: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.provider = provider
        self.isRealMode = isRealMode
        self.direction = direction
        self.asset = asset
        self.amount = amount
        self.activations = activations
        self.usdValue = usdValue
        self.rubValue = rubValue
        self.peerIdRaw = peerIdRaw
        self.peerTitle = peerTitle
        self.chequeCode = chequeCode
        self.comment = comment
    }
}

public struct MTWave28WalletsConfig: Codable, Equatable {
    public var showPortfolioRowInAllProfiles: Bool = false

    // 0. Tonkeeper 1:1 Native Screen State
    public var tonkeeperWalletName: String = "Tonkeeper"
    public var tonkeeperVisualAddress: String = "UQBc4mK9xV2nLp7qR8tYw3zF6hJ1sD5eA0uG4vN9xKpTk"
    public var tonkeeperBalances: [String: Double] = [
        "TON": 1240.5,
        "USDT": 1850.0,
        "GRAM": 250000.0,
        "NOT": 45000.0
    ]
    public var tonkeeperUseRealApi: Bool = false
    public var tonkeeperAmoledTheme: Bool = false

    // 1. Gram (@gram) Visual State
    public var gramBalances: [String: Double] = [
        "GRAM": 250000.0,
        "TON": 42.5,
        "USDT": 350.0
    ]
    public var gramVisualAddress: String = "UQB47093oX5Xhb0xuk2lCr2RhS8rj-vul61u4W2UH5ORmGram"

    // 2. CryptoBot (@send) Visual State
    public var cryptoBotBalances: [String: Double] = [
        "USDT": 1850.0,
        "TON": 120.0,
        "BTC": 0.015,
        "ETH": 0.35,
        "GRAM": 150000.0,
        "NOT": 45000.0
    ]
    public var cryptoBotP2PDeals: Int = 348
    public var cryptoBotP2PRating: Double = 99.8

    // 3. xRocket (@xrocket) Visual State
    public var xRocketBalances: [String: Double] = [
        "TON": 85.0,
        "USDT": 640.0,
        "XROCK": 12500.0,
        "GRAM": 90000.0,
        "TRX": 1500.0
    ]
    public var xRocketMultiChequesCount: Int = 64
    public var xRocketMultiChequesActivations: Int = 1280

    // 4. Visual Cheque Composer Drafts
    public var chequeDirection: MTWalletChequeDirection = .outgoingFromMe
    public var chequeAssetByProvider: [String: String] = [
        "tonkeeper": "TON",
        "gram": "GRAM",
        "cryptobot": "USDT",
        "xrocket": "TON"
    ]
    public var chequeAmountByProvider: [String: Double] = [
        "tonkeeper": 10.0,
        "gram": 5000.0,
        "cryptobot": 50.0,
        "xrocket": 10.0
    ]
    public var chequeActivations: Int = 1
    public var chequeComment: String = ""
    public var chequePassword: String = ""

    // 5. Real Mode State (On-Chain + Cached Custodial Summaries; API tokens live in Keychain)
    public var realBoundTonAddress: String = ""
    public var manualRecipientTonAddress: String = ""
    public var lastOnChainSnapshot: MTWalletOnChainSnapshot? = nil
    public var realCryptoBotBalances: [String: Double] = [:]
    public var realCryptoBotFetchedAt: TimeInterval = 0
    public var realXRocketBalances: [String: Double] = [:]
    public var realXRocketAppName: String = ""
    public var realXRocketFetchedAt: TimeInterval = 0

    // 6. Local Operation History
    public var history: [MTWalletHistoryEntry] = []

    private enum CodingKeys: String, CodingKey {
        case showPortfolioRowInAllProfiles
        case tonkeeperWalletName, tonkeeperVisualAddress, tonkeeperBalances
        case tonkeeperUseRealApi, tonkeeperAmoledTheme
        case gramBalances, gramVisualAddress
        case cryptoBotBalances, cryptoBotP2PDeals, cryptoBotP2PRating
        case xRocketBalances, xRocketMultiChequesCount, xRocketMultiChequesActivations
        case chequeDirection, chequeAssetByProvider, chequeAmountByProvider
        case chequeActivations, chequeComment, chequePassword
        case realBoundTonAddress, manualRecipientTonAddress, lastOnChainSnapshot
        case realCryptoBotBalances, realCryptoBotFetchedAt
        case realXRocketBalances, realXRocketAppName, realXRocketFetchedAt
        case history
    }

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = MTWave28WalletsConfig()
        self.showPortfolioRowInAllProfiles = try c.decodeIfPresent(Bool.self, forKey: .showPortfolioRowInAllProfiles) ?? d.showPortfolioRowInAllProfiles
        self.tonkeeperWalletName = try c.decodeIfPresent(String.self, forKey: .tonkeeperWalletName) ?? d.tonkeeperWalletName
        self.tonkeeperVisualAddress = try c.decodeIfPresent(String.self, forKey: .tonkeeperVisualAddress) ?? d.tonkeeperVisualAddress
        self.tonkeeperBalances = try c.decodeIfPresent([String: Double].self, forKey: .tonkeeperBalances) ?? d.tonkeeperBalances
        self.tonkeeperUseRealApi = try c.decodeIfPresent(Bool.self, forKey: .tonkeeperUseRealApi) ?? d.tonkeeperUseRealApi
        self.tonkeeperAmoledTheme = try c.decodeIfPresent(Bool.self, forKey: .tonkeeperAmoledTheme) ?? d.tonkeeperAmoledTheme
        self.gramBalances = try c.decodeIfPresent([String: Double].self, forKey: .gramBalances) ?? d.gramBalances
        self.gramVisualAddress = try c.decodeIfPresent(String.self, forKey: .gramVisualAddress) ?? d.gramVisualAddress
        self.cryptoBotBalances = try c.decodeIfPresent([String: Double].self, forKey: .cryptoBotBalances) ?? d.cryptoBotBalances
        self.cryptoBotP2PDeals = try c.decodeIfPresent(Int.self, forKey: .cryptoBotP2PDeals) ?? d.cryptoBotP2PDeals
        self.cryptoBotP2PRating = try c.decodeIfPresent(Double.self, forKey: .cryptoBotP2PRating) ?? d.cryptoBotP2PRating
        self.xRocketBalances = try c.decodeIfPresent([String: Double].self, forKey: .xRocketBalances) ?? d.xRocketBalances
        self.xRocketMultiChequesCount = try c.decodeIfPresent(Int.self, forKey: .xRocketMultiChequesCount) ?? d.xRocketMultiChequesCount
        self.xRocketMultiChequesActivations = try c.decodeIfPresent(Int.self, forKey: .xRocketMultiChequesActivations) ?? d.xRocketMultiChequesActivations
        self.chequeDirection = try c.decodeIfPresent(MTWalletChequeDirection.self, forKey: .chequeDirection) ?? d.chequeDirection
        self.chequeAssetByProvider = try c.decodeIfPresent([String: String].self, forKey: .chequeAssetByProvider) ?? d.chequeAssetByProvider
        self.chequeAmountByProvider = try c.decodeIfPresent([String: Double].self, forKey: .chequeAmountByProvider) ?? d.chequeAmountByProvider
        self.chequeActivations = try c.decodeIfPresent(Int.self, forKey: .chequeActivations) ?? d.chequeActivations
        self.chequeComment = try c.decodeIfPresent(String.self, forKey: .chequeComment) ?? d.chequeComment
        self.chequePassword = try c.decodeIfPresent(String.self, forKey: .chequePassword) ?? d.chequePassword
        self.realBoundTonAddress = try c.decodeIfPresent(String.self, forKey: .realBoundTonAddress) ?? d.realBoundTonAddress
        self.manualRecipientTonAddress = try c.decodeIfPresent(String.self, forKey: .manualRecipientTonAddress) ?? d.manualRecipientTonAddress
        self.lastOnChainSnapshot = try c.decodeIfPresent(MTWalletOnChainSnapshot.self, forKey: .lastOnChainSnapshot)
        self.realCryptoBotBalances = try c.decodeIfPresent([String: Double].self, forKey: .realCryptoBotBalances) ?? d.realCryptoBotBalances
        self.realCryptoBotFetchedAt = try c.decodeIfPresent(TimeInterval.self, forKey: .realCryptoBotFetchedAt) ?? d.realCryptoBotFetchedAt
        self.realXRocketBalances = try c.decodeIfPresent([String: Double].self, forKey: .realXRocketBalances) ?? d.realXRocketBalances
        self.realXRocketAppName = try c.decodeIfPresent(String.self, forKey: .realXRocketAppName) ?? d.realXRocketAppName
        self.realXRocketFetchedAt = try c.decodeIfPresent(TimeInterval.self, forKey: .realXRocketFetchedAt) ?? d.realXRocketFetchedAt
        self.history = try c.decodeIfPresent([MTWalletHistoryEntry].self, forKey: .history) ?? d.history
    }

    public static let `default` = MTWave28WalletsConfig()

    public func visualBalances(for provider: MTWalletProviderKind) -> [String: Double] {
        switch provider {
        case .tonkeeper: return tonkeeperBalances
        case .gram: return gramBalances
        case .cryptoBot: return cryptoBotBalances
        case .xRocket: return xRocketBalances
        }
    }

    public mutating func setVisualBalance(_ value: Double, asset: String, provider: MTWalletProviderKind) {
        let clamped = max(0.0, value)
        let key = asset.uppercased()
        switch provider {
        case .tonkeeper: tonkeeperBalances[key] = clamped
        case .gram: gramBalances[key] = clamped
        case .cryptoBot: cryptoBotBalances[key] = clamped
        case .xRocket: xRocketBalances[key] = clamped
        }
    }

    public func selectedChequeAsset(for provider: MTWalletProviderKind) -> String {
        return chequeAssetByProvider[provider.rawValue] ?? provider.defaultChequeAsset
    }

    public func selectedChequeAmount(for provider: MTWalletProviderKind) -> Double {
        let val = chequeAmountByProvider[provider.rawValue] ?? provider.defaultChequeAmount
        return val > 0 ? val : provider.defaultChequeAmount
    }
}

// MARK: - Main Wave 28 Wallets Module

public enum MTMediaTokWave28Wallets {
    private static let configStorageKey = "mediatok.wave28.wallets.config.v1"
    private static let ratesStorageKey = "mediatok.wave28.wallets.rates.v1"
    public static let moneyTabProviderStorageKey = "mediatok.wave28.money_tab_provider.v1"

    private static let keychainService = "com.mediatok.wave28.wallets"
    private static let cryptoPayKeychainAccount = "crypto_pay_api_token_v1"
    private static let rocketPayKeychainAccount = "xrocket_pay_api_key_v1"

    // Official Jetton Masters on TON Mainnet
    public static let gramJettonMasterFriendly = "EQC47093oX5Xhb0xuk2lCr2RhS8rj-vul61u4W2UH5ORmG_O"
    public static let usdtJettonMasterFriendly = "EQCxE6mUtQJKFnGfaROTKOt1lZbDiiX1kCixRv7Nw2Id_sDs"
    public static let notJettonMasterFriendly = "EQAvlWFDxGF2lXm67y4yzC17wYKD9A0guwPkMs1gOsM__NOT"
    private static let gramJettonMasterRawPrefix = "0:b4ef4f77a17e5785b"

    fileprivate final class WeakContextRef {
        weak var value: AccountContext?
    }

    fileprivate static let stateBox = MTWave28Box<(
        config: MTWave28WalletsConfig,
        rates: MTWalletSpotRates,
        moneyTabProvider: MTMoneyTabProvider,
        ratesInFlight: Bool,
        ratesWaiters: [(MTWalletSpotRates) -> Void],
        lastContextRef: WeakContextRef,
        cachedBioAddresses: [Int64: String]
    )>((
        .default,
        .fallback,
        .standard,
        false,
        [],
        WeakContextRef(),
        [:]
    ))

    public static var moneyTabProvider: MTMoneyTabProvider {
        get {
            return stateBox.withLock { $0.moneyTabProvider }
        }
        set {
            stateBox.withLock { st in
                st.moneyTabProvider = newValue
                UserDefaults.standard.set(newValue.rawValue, forKey: moneyTabProviderStorageKey)
            }
            DispatchQueue.main.async {
                MTSettingsTabHooks.invalidate()
                MTPeerInfoHooks.invalidateLayout()
            }
        }
    }

    // MARK: - Registration

    public static func register() {
        let loadedCfg: MTWave28WalletsConfig
        if let raw = UserDefaults.standard.data(forKey: configStorageKey),
           let decoded = try? JSONDecoder().decode(MTWave28WalletsConfig.self, from: raw) {
            loadedCfg = decoded
        } else {
            loadedCfg = .default
        }

        let loadedRates: MTWalletSpotRates
        if let rawRates = UserDefaults.standard.data(forKey: ratesStorageKey),
           let decodedRates = try? JSONDecoder().decode(MTWalletSpotRates.self, from: rawRates) {
            loadedRates = decodedRates
        } else {
            loadedRates = .fallback
        }

        let loadedMoneyTab: MTMoneyTabProvider
        if let rawTab = UserDefaults.standard.string(forKey: moneyTabProviderStorageKey),
           let parsedTab = MTMoneyTabProvider(rawValue: rawTab) {
            loadedMoneyTab = parsedTab
        } else {
            loadedMoneyTab = .standard
        }

        stateBox.withLock { st in
            st.config = loadedCfg
            st.rates = loadedRates
            st.moneyTabProvider = loadedMoneyTab
        }

        // 0. Settings «Деньги» (Settings_Money) provider replacement hook (Tonkeeper / CryptoBot / xRocket / Gram)
        MTSettingsTabHooks.moneyTabOverride.register({ context, _ in
            return MTMediaTokWave28Wallets.buildMoneyTabOverride(context: context)
        })

        // 1. Direct injection into ••• menu of ANY profile (order: 135)
        MTPeerInfoHooks.menuItems.register({ infoCtx in
            return MTMediaTokWave28Wallets.buildPeerInfoMenuItems(infoCtx)
        }, order: 135)

        // 2. Outgoing chat commands (.tonkeeper, .tk, .gram, .send, .cryptobot, .xrocket, .wallets) (order: 84)
        MTChatScreenHooks.willSendText.register({ request, _ in
            return MTMediaTokWave28Wallets.interceptChatCommands(request)
        }, order: 84)

        // 4. Keep account context reference without firing startup network requests; rates refresh lazily on wallet open
        MTLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            MTMediaTokWave28Wallets.stateBox.withLock { $0.lastContextRef.value = context }
        }, order: 52)

        MTMemoryHooks.registerPurger({ _ in
            MTWalletProviderKind.clearBrandBadgeCache()
            MTMediaTokWave28Wallets.stateBox.withLock { st in
                if st.cachedBioAddresses.count > 64 {
                    st.cachedBioAddresses.removeAll()
                }
            }
        })

        MTLifecycleHooks.openURL.register({ url, context, _ in
            return MTMediaTokWave28Wallets.handleCustomURL(url, context: context)
        }, order: 52)
    }

    // MARK: - Slash Command Reference (.help integration)

    public static func helpCommands() -> [(String, String)] {
        return [
            (".tonkeeper", "Нативный 1:1 кошелёк Tonkeeper (Тёмная/AMOLED тема, TonAPI v2 + QR + Обмен)"),
            (".wallets", "Единый мульти-хаб кошельков Tonkeeper • Gram • CryptoBot • xRocket"),
            (".gram", "Кошелёк Gram (@gram) или .gram <сумма> [GRAM|TON|USDT] [коммент] — чек в чат"),
            (".send", "Кошелёк CryptoBot (@send) или .send <сумма> [USDT|TON|BTC|GRAM] [коммент] — чек в чат"),
            (".cryptobot", "Открыть кошелёк CryptoBot (@send) или мгновенно кинуть визуал-чек"),
            (".xrocket", "Кошелёк xRocket (@xrocket) или .xrocket <сумма> [TON|USDT|XROCK|GRAM] [коммент]")
        ]
    }

    // MARK: - Settings «Деньги» Tab Replacement Helper

    public static func tonkeeperEffectiveBalances(config: MTWave28WalletsConfig) -> (balances: [String: Double], isReal: Bool, address: String) {
        if config.tonkeeperUseRealApi, !config.realBoundTonAddress.isEmpty {
            if let snap = config.lastOnChainSnapshot {
                var map: [String: Double] = [
                    "TON": snap.tonBalance,
                    "USDT": snap.usdtBalance,
                    "GRAM": snap.gramBalance,
                    "NOT": snap.extraJettons["NOT"] ?? 0.0
                ]
                for (k, v) in snap.extraJettons where map[k] == nil {
                    map[k] = v
                }
                return (map, true, config.realBoundTonAddress)
            }
            return (["TON": 0.0, "USDT": 0.0, "GRAM": 0.0, "NOT": 0.0], true, config.realBoundTonAddress)
        }
        var map = config.tonkeeperBalances
        for asset in ["TON", "USDT", "GRAM", "NOT"] where map[asset] == nil {
            map[asset] = 0.0
        }
        return (map, false, config.tonkeeperVisualAddress)
    }

    fileprivate static func formatUsdCompact(_ usd: Double) -> String {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.groupingSeparator = " "
        nf.decimalSeparator = "."
        nf.minimumFractionDigits = usd >= 100.0 ? 0 : 2
        nf.maximumFractionDigits = usd >= 100.0 ? 0 : 2
        let str = nf.string(from: NSNumber(value: usd)) ?? String(format: "%.2f", usd)
        return "$\(str)"
    }

    fileprivate static func formatRubCompact(_ rub: Double) -> String {
        let rf = NumberFormatter()
        rf.numberStyle = .decimal
        rf.groupingSeparator = " "
        rf.maximumFractionDigits = 0
        let str = rf.string(from: NSNumber(value: rub.rounded())) ?? String(format: "%.0f", rub)
        return "\(str) ₽"
    }

    public static func moneyTabBalanceLabel(for tabProvider: MTMoneyTabProvider) -> String? {
        let (cfg, rates) = stateBox.withLock { ($0.config, $0.rates) }
        switch tabProvider {
        case .standard:
            return nil
        case .tonkeeper:
            let eff = tonkeeperEffectiveBalances(config: cfg)
            let tonAmt = eff.balances["TON"] ?? 0.0
            if tonAmt > 0.0 {
                return "\(formatCryptoAmount(tonAmt, asset: "TON")) TON"
            }
            let sum = rates.sumPortfolio(eff.balances)
            return sum.usd > 0.001 ? formatUsdCompact(sum.usd) : "0 TON"
        case .cryptobot:
            let realSum = rates.sumPortfolio(cfg.realCryptoBotBalances)
            if realSum.usd > 0.001 {
                return formatUsdCompact(realSum.usd)
            }
            let vis = rates.sumPortfolio(cfg.cryptoBotBalances)
            return vis.usd > 0.001 ? formatUsdCompact(vis.usd) : nil
        case .xrocket:
            let realSum = rates.sumPortfolio(cfg.realXRocketBalances)
            if realSum.usd > 0.001 {
                return formatUsdCompact(realSum.usd)
            }
            let vis = rates.sumPortfolio(cfg.xRocketBalances)
            return vis.usd > 0.001 ? formatUsdCompact(vis.usd) : nil
        case .gram:
            if let snap = cfg.lastOnChainSnapshot, snap.gramBalance > 0.0 || snap.tonBalance > 0.0 {
                if snap.gramBalance > 0.0 {
                    return "\(formatCryptoAmount(snap.gramBalance, asset: "GRAM")) GRAM"
                }
                return "\(formatCryptoAmount(snap.tonBalance, asset: "TON")) TON"
            }
            let vis = rates.sumPortfolio(cfg.gramBalances)
            return vis.usd > 0.001 ? formatUsdCompact(vis.usd) : nil
        }
    }

    private static func buildMoneyTabOverride(context: AccountContext) -> MTMoneyTabOverride? {
        let tab = moneyTabProvider
        guard tab != .standard, let walletProv = tab.walletProvider else {
            return nil
        }
        return MTMoneyTabOverride(
            title: tab.settingsRowTitle,
            icon: tab.settingsTileIcon(size: 30.0),
            menuIcon: tab.menuBadgeIcon(size: 24.0),
            balanceLabel: moneyTabBalanceLabel(for: tab),
            open: { ctx, sourceVC in
                MTMediaTokWave28Wallets.presentProviderWallet(context: ctx, provider: walletProv, peerId: nil, from: sourceVC)
            },
            openForPeer: { ctx, peerId, sourceVC in
                MTMediaTokWave28Wallets.presentProviderWallet(context: ctx, provider: walletProv, peerId: peerId, from: sourceVC)
            }
        )
    }

    public static func presentMoneyTabProviderPicker(
        context: AccountContext,
        from sourceController: ViewController?,
        onChanged: (() -> Void)? = nil
    ) {
        let current = moneyTabProvider
        let buttons: [(String, Bool, () -> Void)] = MTMoneyTabProvider.allCases.map { option in
            let prefix = (option == current) ? "✓ " : ""
            return ("\(prefix)\(option.settingsRowTitle)", false, {
                MTMediaTokWave28Wallets.moneyTabProvider = option
                onChanged?()
                let msg = option == .standard
                    ? "Вкладка «Деньги» возвращена к стандартному Telegram Wallet"
                    : "Вкладка «Деньги» в Настройках заменена на \(option.settingsRowTitle)"
                mtPresentNativeToast(context: context, from: sourceController, text: msg)
            })
        }
        mtPresentNativeActionSheet(
            context: context,
            from: sourceController,
            title: "Подмена вкладки «Деньги» в Настройках",
            buttons: buttons
        )
    }

    // MARK: - Thread-Safe Config & Rates Persistence

    public static func loadConfig() -> MTWave28WalletsConfig {
        return stateBox.withLock { $0.config }
    }

    public static func saveConfig(_ updated: MTWave28WalletsConfig) {
        var normalized = updated
        if normalized.history.count > 150 {
            normalized.history = Array(normalized.history.prefix(150))
        }
        let hasOverride = stateBox.withLock { st -> Bool in
            st.config = normalized
            return st.moneyTabProvider != .standard
        }
        if let data = try? JSONEncoder().encode(normalized) {
            UserDefaults.standard.set(data, forKey: configStorageKey)
        }
        if hasOverride {
            DispatchQueue.main.async {
                MTSettingsTabHooks.invalidate()
            }
        }
    }

    public static func updateConfig(_ mutate: (inout MTWave28WalletsConfig) -> Void) {
        let (next, hasOverride) = stateBox.withLock { st -> (MTWave28WalletsConfig, Bool) in
            mutate(&st.config)
            if st.config.history.count > 150 {
                st.config.history = Array(st.config.history.prefix(150))
            }
            return (st.config, st.moneyTabProvider != .standard)
        }
        if let data = try? JSONEncoder().encode(next) {
            UserDefaults.standard.set(data, forKey: configStorageKey)
        }
        if hasOverride {
            DispatchQueue.main.async {
                MTSettingsTabHooks.invalidate()
            }
        }
    }

    public static func currentRates() -> MTWalletSpotRates {
        return stateBox.withLock { $0.rates }
    }

    public static func totalCombinedVisualPortfolio() -> (usd: Double, rub: Double) {
        let (cfg, rates) = stateBox.withLock { ($0.config, $0.rates) }
        let tk = rates.sumPortfolio(cfg.tonkeeperBalances)
        let g = rates.sumPortfolio(cfg.gramBalances)
        let c = rates.sumPortfolio(cfg.cryptoBotBalances)
        let x = rates.sumPortfolio(cfg.xRocketBalances)
        return (tk.usd + g.usd + c.usd + x.usd, tk.rub + g.rub + c.rub + x.rub)
    }

    // MARK: - Keychain Storage (SecItemAdd / SecItemCopyMatching + Sideload -34018 Protected Fallback)

    private static func sideloadFallbackURL(account: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("MTWave28Keychain", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [
            .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication
        ])
        let digest = SHA256.hash(data: Data("\(keychainService):\(account)".utf8)).map { String(format: "%02x", $0) }.joined()
        return dir.appendingPathComponent("\(digest).bin")
    }

    private static func sideloadCipherKey() -> SymmetricKey {
        let vendor = UIDevice.current.identifierForVendor?.uuidString ?? "mt-wave28-device"
        let hash = SHA256.hash(data: Data("mediatok.wave28.kc.v1:\(vendor)".utf8))
        return SymmetricKey(data: hash)
    }

    private static func keychainSaveString(_ value: String, account: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            keychainDelete(account: account)
            return true
        }
        let rawData = Data(trimmed.utf8)
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(baseQuery as CFDictionary)

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = rawData
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status == errSecSuccess {
            return true
        }

        // Sideload certificate fallback (-34018 errSecMissingEntitlement)
        if let sealed = try? AES.GCM.seal(rawData, using: sideloadCipherKey()),
           let combined = sealed.combined {
            let fileUrl = sideloadFallbackURL(account: account)
            if (try? combined.write(to: fileUrl, options: .atomic)) != nil {
                try? FileManager.default.setAttributes(
                    [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                    ofItemAtPath: fileUrl.path
                )
                return true
            }
        }
        return false
    }

    private static func keychainLoadString(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, let str = String(data: data, encoding: .utf8), !str.isEmpty {
            return str
        }
        let fileUrl = sideloadFallbackURL(account: account)
        if let combined = try? Data(contentsOf: fileUrl),
           let box = try? AES.GCM.SealedBox(combined: combined),
           let opened = try? AES.GCM.open(box, using: sideloadCipherKey()),
           let str = String(data: opened, encoding: .utf8), !str.isEmpty {
            return str
        }
        return nil
    }

    private static func keychainDelete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        try? FileManager.default.removeItem(at: sideloadFallbackURL(account: account))
    }

    public static var cryptoPayApiToken: String? {
        get { keychainLoadString(account: cryptoPayKeychainAccount) }
        set { _ = keychainSaveString(newValue ?? "", account: cryptoPayKeychainAccount) }
    }

    public static var xRocketPayApiKey: String? {
        get { keychainLoadString(account: rocketPayKeychainAccount) }
        set { _ = keychainSaveString(newValue ?? "", account: rocketPayKeychainAccount) }
    }

    public static func maskedTokenSummary(_ token: String?) -> String {
        guard let t = token, !t.isEmpty else { return "Не задан" }
        if t.count <= 10 {
            return "Сохранён в Keychain"
        }
        return "\(t.prefix(5))…\(t.suffix(4)) (Keychain)"
    }

    // MARK: - Live CoinGecko USD ($) & RUB (₽) Spot Rates

    public static func refreshSpotRatesIfNeeded(force: Bool = false, completion: ((MTWalletSpotRates) -> Void)? = nil) {
        let now = Date().timeIntervalSince1970
        enum FetchDecision {
            case cacheHit(MTWalletSpotRates)
            case joinedInFlight
            case startFetch
        }
        let decision = stateBox.withLock { st -> FetchDecision in
            if !force && (now - st.rates.fetchedAt) < 45.0 {
                return .cacheHit(st.rates)
            }
            if st.ratesInFlight {
                if let completion {
                    st.ratesWaiters.append(completion)
                }
                return .joinedInFlight
            }
            st.ratesInFlight = true
            if let completion {
                st.ratesWaiters.append(completion)
            }
            return .startFetch
        }
        switch decision {
        case let .cacheHit(cached):
            if let completion {
                DispatchQueue.main.async {
                    completion(cached)
                }
            }
            return
        case .joinedInFlight:
            return
        case .startFetch:
            break
        }

        let endpoint = "https://api.coingecko.com/api/v3/simple/price?ids=the-open-network,gram,tether,bitcoin,ethereum,notcoin,tron&vs_currencies=usd,rub"
        guard let url = URL(string: endpoint) else {
            let (cached, waiters) = stateBox.withLock { st -> (MTWalletSpotRates, [(MTWalletSpotRates) -> Void]) in
                st.ratesInFlight = false
                let pending = st.ratesWaiters
                st.ratesWaiters.removeAll()
                return (st.rates, pending)
            }
            DispatchQueue.main.async {
                for cb in waiters { cb(cached) }
            }
            return
        }

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8.0)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: req) { data, _, _ in
            let prev = stateBox.withLock { $0.rates }
            var next = prev

            if let data,
               let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                func readPair(_ id: String, defUsd: Double, defRub: Double) -> (Double, Double) {
                    guard let obj = root[id] as? [String: Any] else { return (defUsd, defRub) }
                    let u = (obj["usd"] as? NSNumber)?.doubleValue ?? defUsd
                    let r = (obj["rub"] as? NSNumber)?.doubleValue ?? defRub
                    return (u > 0 ? u : defUsd, r > 0 ? r : defRub)
                }

                let ton = readPair("the-open-network", defUsd: prev.tonUsd, defRub: prev.tonRub)
                let gram = readPair("gram", defUsd: prev.gramUsd, defRub: prev.gramRub)
                let usdt = readPair("tether", defUsd: prev.usdtUsd, defRub: prev.usdtRub)
                let btc = readPair("bitcoin", defUsd: prev.btcUsd, defRub: prev.btcRub)
                let eth = readPair("ethereum", defUsd: prev.ethUsd, defRub: prev.ethRub)
                let notc = readPair("notcoin", defUsd: prev.notUsd, defRub: prev.notRub)
                let trx = readPair("tron", defUsd: prev.trxUsd, defRub: prev.trxRub)

                let fxRubPerUsd = usdt.0 > 0 ? (usdt.1 / usdt.0) : 96.4
                let xrockUsd = max(0.005, (ton.0 * 0.00915 * 10000.0).rounded() / 10000.0)
                let xrockRub = (xrockUsd * fxRubPerUsd * 100.0).rounded() / 100.0

                next = MTWalletSpotRates(
                    tonUsd: ton.0,
                    tonRub: ton.1,
                    gramUsd: gram.0,
                    gramRub: gram.1,
                    usdtUsd: usdt.0,
                    usdtRub: usdt.1,
                    btcUsd: btc.0,
                    btcRub: btc.1,
                    ethUsd: eth.0,
                    ethRub: eth.1,
                    notUsd: notc.0,
                    notRub: notc.1,
                    trxUsd: trx.0,
                    trxRub: trx.1,
                    xrockUsd: xrockUsd,
                    xrockRub: xrockRub,
                    fetchedAt: Date().timeIntervalSince1970
                )
                if let encoded = try? JSONEncoder().encode(next) {
                    UserDefaults.standard.set(encoded, forKey: ratesStorageKey)
                }
            }

            let waiters = stateBox.withLock { st -> [(MTWalletSpotRates) -> Void] in
                st.rates = next
                st.ratesInFlight = false
                let pending = st.ratesWaiters
                st.ratesWaiters.removeAll()
                return pending
            }
            DispatchQueue.main.async {
                for cb in waiters { cb(next) }
            }
        }.resume()
    }

    // MARK: - Formatting Helpers

    fileprivate static func formatCryptoAmount(_ value: Double, asset: String? = nil) -> String {
        let absVal = abs(value)
        if absVal == 0 {
            return "0"
        }
        let upper = (asset ?? "").uppercased()
        if upper == "BTC" || upper == "ETH" {
            let s = String(format: "%.6f", value)
            return trimTrailingDecimalZeros(s)
        }
        if absVal >= 1000.0 && abs(value.rounded() - value) < 0.0001 {
            let nf = NumberFormatter()
            nf.numberStyle = .decimal
            nf.groupingSeparator = " "
            nf.maximumFractionDigits = 0
            return nf.string(from: NSNumber(value: value.rounded())) ?? String(format: "%.0f", value)
        }
        if absVal >= 1.0 {
            return trimTrailingDecimalZeros(String(format: "%.2f", value))
        }
        return trimTrailingDecimalZeros(String(format: "%.4f", value))
    }

    private static func trimTrailingDecimalZeros(_ raw: String) -> String {
        guard raw.contains(".") else { return raw }
        var s = raw
        while s.hasSuffix("0") {
            s.removeLast()
        }
        if s.hasSuffix(".") {
            s.removeLast()
        }
        return s.isEmpty ? "0" : s
    }

    fileprivate static func formatFiatPair(usd: Double, rub: Double) -> String {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.groupingSeparator = " "
        nf.decimalSeparator = "."
        nf.minimumFractionDigits = usd >= 100 ? 0 : 2
        nf.maximumFractionDigits = usd >= 100 ? 0 : 2
        let usdStr = nf.string(from: NSNumber(value: usd)) ?? String(format: "%.2f", usd)

        let rf = NumberFormatter()
        rf.numberStyle = .decimal
        rf.groupingSeparator = " "
        rf.maximumFractionDigits = 0
        let rubStr = rf.string(from: NSNumber(value: rub.rounded())) ?? String(format: "%.0f", rub)
        return "$\(usdStr) • \(rubStr) ₽"
    }

    fileprivate static func parseFlexibleAmount(_ raw: String) -> Double? {
        var cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: ",", with: ".")
            .lowercased()
        guard !cleaned.isEmpty else { return nil }
        var multiplier = 1.0
        if cleaned.hasSuffix("k") || cleaned.hasSuffix("к") {
            multiplier = 1_000.0
            cleaned.removeLast()
        } else if cleaned.hasSuffix("m") || cleaned.hasSuffix("м") {
            multiplier = 1_000_000.0
            cleaned.removeLast()
        }
        guard let base = Double(cleaned), base.isFinite, base >= 0 else { return nil }
        return base * multiplier
    }

    private static func randomAlphanumeric(_ count: Int) -> String {
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789")
        var out = ""
        out.reserveCapacity(count)
        for _ in 0 ..< count {
            if let c = chars.randomElement() {
                out.append(c)
            }
        }
        return out
    }

    // MARK: - Profile Bio TON/Gram Address Auto-Discovery

    public static func extractTonWalletAddress(from text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        let pattern = "(?:EQ|UQ)[A-Za-z0-9_-]{46}"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)),
              match.range.location != NSNotFound else {
            return nil
        }
        return ns.substring(with: match.range)
    }

    private static func extractAboutText(from cachedData: CachedPeerData?) -> String? {
        if let u = cachedData as? CachedUserData {
            return u.about
        }
        if let c = cachedData as? CachedChannelData {
            return c.about
        }
        if let g = cachedData as? CachedGroupData {
            return g.about
        }
        if let cm = cachedData as? CachedCommunityData {
            return cm.about
        }
        return nil
    }

    public static func inspectPeerBioTonAddress(context: AccountContext, peerId: PeerId, completion: @escaping (String?, String?) -> Void) {
        let _ = (context.account.postbox.transaction { tx -> (String?, String?) in
            let title = tx.getPeer(peerId).map { EnginePeer($0).compactDisplayTitle }
            let about = extractAboutText(from: tx.getPeerCachedData(peerId: peerId))
            let found = extractTonWalletAddress(from: about)
            return (found, title)
        } |> deliverOnMainQueue).startStandalone(next: { found, title in
            if let found {
                stateBox.withLock { $0.cachedBioAddresses[peerId.toInt64()] = found }
            }
            completion(found, title)
        })
    }

    // MARK: - PeerInfo ••• Menu & Profile Info Rows Hooks (order: 135)

    private static func buildPeerInfoMenuItems(_ infoCtx: MTPeerInfoContext) -> [ContextMenuItem] {
        let visibleProviders = MTWalletProviderKind.allCases.filter { provider in
            switch provider {
            case .tonkeeper:
                return MTProfileVisibilitySettings.showTonkeeper.value
            case .gram:
                return MTProfileVisibilitySettings.showGramWallet.value
            case .cryptoBot:
                return MTProfileVisibilitySettings.showCryptoBot.value
            case .xRocket:
                return MTProfileVisibilitySettings.showXRocket.value
            }
        }
        guard !visibleProviders.isEmpty else {
            return []
        }

        let context = infoCtx.context
        let peerId = infoCtx.peer.id
        if let bioAddr = extractTonWalletAddress(from: extractAboutText(from: infoCtx.cachedData)) {
            stateBox.withLock { $0.cachedBioAddresses[peerId.toInt64()] = bioAddr }
        }

        let isOwnProfile = (peerId == context.account.peerId)
        return visibleProviders.map { provider in
            .action(ContextMenuActionItem(
                text: provider.peerMenuTitle(isOwnProfile: isOwnProfile),
                icon: { _ in
                    return provider.brandBadgeIcon(size: 24.0)
                },
                action: { [weak controller = infoCtx.controller] _, f in
                    f(.default)
                    presentProviderWallet(context: context, provider: provider, peerId: peerId, from: controller)
                }
            ))
        }
    }

    private static func handleCustomURL(_ url: URL, context: AccountContext) -> Bool {
        guard url.scheme?.lowercased() == "mediatok" else { return false }
        let host = (url.host ?? "").lowercased()
        switch host {
        case "wallets":
            presentMultiWalletsHub(context: context, peerId: nil)
            return true
        case "tonkeeper", "tk":
            presentTonkeeperWallet(context: context, peerId: nil)
            return true
        case "gram":
            presentProviderWallet(context: context, provider: .gram, peerId: nil)
            return true
        case "cryptobot", "send":
            presentProviderWallet(context: context, provider: .cryptoBot, peerId: nil)
            return true
        case "xrocket":
            presentProviderWallet(context: context, provider: .xRocket, peerId: nil)
            return true
        default:
            return false
        }
    }

    // MARK: - Outgoing Chat Commands (.tonkeeper, .tk, .gram, .send, .cryptobot, .xrocket, .wallets)

    private static func interceptChatCommands(_ request: MTComposedTextRequest) -> Bool {
        let raw = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.hasPrefix(".") else { return false }
        let parts = raw.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard let cmd = parts.first?.lowercased() else { return false }
        let peerId = request.chatLocation.peerId
        let context = request.context

        if cmd == ".wallets" || cmd == ".wallet" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                presentMultiWalletsHub(context: context, peerId: peerId)
            }
            return true
        }

        if cmd == ".tonkeeper" || cmd == ".tk" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                presentTonkeeperWallet(context: context, peerId: peerId)
            }
            return true
        }

        let matchedProvider: MTWalletProviderKind?
        switch cmd {
        case ".gram":
            matchedProvider = .gram
        case ".send", ".cryptobot":
            matchedProvider = .cryptoBot
        case ".xrocket":
            matchedProvider = .xRocket
        default:
            matchedProvider = nil
        }

        guard let provider = matchedProvider else {
            return false
        }

        request.replace(ChatTextInputState())

        // Bare command (.gram / .send / .cryptobot / .xrocket) -> open provider wallet screen
        if parts.count == 1 {
            DispatchQueue.main.async {
                presentProviderWallet(context: context, provider: provider, peerId: peerId)
            }
            return true
        }

        // Quick cheque injection: .gram <amount> [ASSET] [comment...]
        guard let targetPeerId = peerId else {
            DispatchQueue.main.async {
                presentProviderWallet(context: context, provider: provider, peerId: nil)
            }
            return true
        }

        guard let parsedAmount = parseFlexibleAmount(parts[1]), parsedAmount > 0 else {
            DispatchQueue.main.async {
                mtPresentNativeToast(context: context, text: "Формат: \(cmd) <сумма> [\(provider.supportedAssets.joined(separator: "|"))] [коммент]")
            }
            return true
        }

        let knownAssets: Set<String> = ["GRAM", "TON", "USDT", "BTC", "ETH", "NOT", "XROCK", "TRX"]
        var chosenAsset = provider.defaultChequeAsset
        var commentStartIndex = 2
        if parts.count >= 3 {
            let candidate = parts[2].uppercased()
            if knownAssets.contains(candidate) {
                chosenAsset = candidate
                commentStartIndex = 3
            }
        }
        let comment = parts.count > commentStartIndex
            ? parts[commentStartIndex...].joined(separator: " ")
            : ""

        DispatchQueue.main.async {
            sendVisualChequeToPeer(
                context: context,
                targetPeerId: targetPeerId,
                provider: provider,
                direction: .outgoingFromMe,
                asset: chosenAsset,
                amount: parsedAmount,
                activations: 1,
                comment: comment,
                password: "",
                from: nil,
                completion: nil
            )
        }
        return true
    }

    // MARK: - 1:1 Native Visual Cheque Injection into Postbox (StoreMessage + via @bot + Inline Button)

    private struct MTUTF16MessageBuilder {
        private(set) var text: String = ""
        private(set) var entities: [MessageTextEntity] = []

        private var utf16Length: Int {
            return (self.text as NSString).length
        }

        mutating func appendPlain(_ str: String) {
            self.text += str
        }

        mutating func appendStyled(_ str: String, type: MessageTextEntityType) {
            guard !str.isEmpty else { return }
            let start = self.utf16Length
            self.text += str
            let end = self.utf16Length
            if end > start {
                self.entities.append(MessageTextEntity(range: start ..< end, type: type))
            }
        }
    }

    public static func sendVisualChequeToPeer(
        context: AccountContext,
        targetPeerId: PeerId,
        provider: MTWalletProviderKind,
        direction: MTWalletChequeDirection,
        asset: String,
        amount: Double,
        activations: Int,
        comment: String,
        password: String,
        from sourceController: ViewController? = nil,
        completion: ((String) -> Void)? = nil
    ) {
        let cleanAsset = asset.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let safeAmount = max(0.000001, amount)
        let safeActivations = max(1, min(10_000, activations))
        let totalAmount = safeAmount * Double(safeActivations)
        let cleanComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)

        let rates = currentRates()
        let singleFiat = rates.convert(amount: safeAmount, asset: cleanAsset)
        let totalFiat = rates.convert(amount: totalAmount, asset: cleanAsset)

        let rawToken = randomAlphanumeric(10)
        let chequeCode: String
        let checkUrl: String
        let buttonTitle: String
        let fmtSingle = formatCryptoAmount(safeAmount, asset: cleanAsset)
        let fmtTotal = formatCryptoAmount(totalAmount, asset: cleanAsset)
        let fmtSingleUsd = String(format: singleFiat.usd >= 100 ? "%.0f" : "%.2f", singleFiat.usd)

        switch provider {
        case .tonkeeper:
            chequeCode = "TK-\(rawToken)"
            checkUrl = "https://app.tonkeeper.com/"
            buttonTitle = "💎 Получить \(fmtSingle) \(cleanAsset) (Tonkeeper)"
        case .gram:
            chequeCode = "GRM-\(rawToken)"
            checkUrl = "https://t.me/gram?start=check_\(rawToken)"
            buttonTitle = "💎 Получить \(fmtSingle) \(cleanAsset)"
        case .cryptoBot:
            chequeCode = "CQ\(rawToken)"
            checkUrl = "https://t.me/send?start=CQ\(rawToken)"
            buttonTitle = "🦋 Получить \(fmtSingle) \(cleanAsset) ($\(fmtSingleUsd))"
        case .xRocket:
            chequeCode = "mc_\(rawToken)"
            checkUrl = "https://t.me/xrocket?start=mc_\(rawToken)"
            buttonTitle = "🚀 Активировать чек \(fmtSingle) \(cleanAsset)"
        }

        var builder = MTUTF16MessageBuilder()
        if safeActivations > 1 {
            builder.appendStyled("\(provider.emoji) Мульти-чек на \(fmtSingle) \(cleanAsset) × \(safeActivations)", type: .Bold)
            builder.appendPlain("\nОбщий пул: ")
            builder.appendStyled("\(fmtTotal) \(cleanAsset)", type: .Bold)
            builder.appendPlain(" (")
            builder.appendStyled(formatFiatPair(usd: totalFiat.usd, rub: totalFiat.rub), type: .Italic)
            builder.appendPlain(")")
        } else {
            builder.appendStyled("\(provider.emoji) Чек на \(fmtSingle) \(cleanAsset)", type: .Bold)
            builder.appendPlain("\nСумма в валюте: ")
            builder.appendStyled(formatFiatPair(usd: singleFiat.usd, rub: singleFiat.rub), type: .Bold)
        }

        builder.appendPlain("\nАктиваций: ")
        builder.appendStyled("0/\(safeActivations)", type: .Code)
        builder.appendPlain(" • Чек: ")
        builder.appendStyled(chequeCode, type: .Code)

        if !cleanPassword.isEmpty {
            builder.appendPlain("\n")
            builder.appendStyled("🔒 Чек защищён паролем", type: .Italic)
        }
        if !cleanComment.isEmpty {
            builder.appendPlain("\n\n")
            builder.appendStyled("💬 \(cleanComment)", type: .BlockQuote(isCollapsed: false))
        }

        let builtText = builder.text
        let builtEntities = builder.entities
        let botUsername = provider.botUsername

        // Resolve real bot (@gram / @send / @xrocket) with fast 2.0s offline fallback so "via @bot" ALWAYS renders
        let resolveSignal = context.engine.peers.resolvePeerByName(name: botUsername, referrer: nil)
            |> filter { res in
                if case .progress = res { return false }
                return true
            }
            |> take(1)
            |> timeout(2.0, queue: .mainQueue(), alternate: .single(.result(nil)))

        let _ = (resolveSignal |> deliverOnMainQueue).startStandalone(next: { resolveResult in
            var resolvedBotPeerId: PeerId?
            if case let .result(maybePeer) = resolveResult, let botPeer = maybePeer {
                resolvedBotPeerId = botPeer.id
            }

            let isIncoming = (direction == .incomingFromPeer)
            let authorPeerId = isIncoming ? targetPeerId : context.account.peerId
            let flags: StoreMessageFlags = isIncoming ? [.Incoming] : []

            let replyMarkup = ReplyMarkupMessageAttribute(
                rows: [
                    ReplyMarkupRow(buttons: [
                        ReplyMarkupButton(
                            title: buttonTitle,
                            titleWhenForwarded: nil,
                            action: .url(checkUrl),
                            style: ReplyMarkupButton.Style(color: .primary, iconFileId: nil)
                        )
                    ])
                ],
                flags: [.inline],
                placeholder: nil
            )

            let attributes: [MessageAttribute] = [
                TextEntitiesMessageAttribute(entities: builtEntities),
                InlineBotMessageAttribute(peerId: resolvedBotPeerId, title: botUsername),
                replyMarkup
            ]

            let randomGlobalId = Int64.random(in: Int64.min ... Int64.max)
            let nowTs = Int32(Date().timeIntervalSince1970)

            let _ = (context.account.postbox.transaction { transaction -> String in
                let peerTitle = transaction.getPeer(targetPeerId).map { EnginePeer($0).compactDisplayTitle }
                    ?? "ID \(targetPeerId.id._internalGetInt64Value())"
                let topTs = transaction.getTopPeerMessageIndex(peerId: targetPeerId)?.timestamp ?? 0
                let effectiveTs = max(nowTs, topTs + 1)
                let (tags, globalTags) = tagsForStoreMessage(
                    incoming: isIncoming,
                    attributes: attributes,
                    media: [],
                    textEntities: builtEntities,
                    isPinned: false
                )

                let storeMessage = StoreMessage(
                    peerId: targetPeerId,
                    namespace: Namespaces.Message.Local,
                    customStableId: nil,
                    globallyUniqueId: randomGlobalId,
                    groupingKey: nil,
                    threadId: nil,
                    timestamp: effectiveTs,
                    flags: flags,
                    tags: tags,
                    globalTags: globalTags,
                    localTags: [],
                    forwardInfo: nil,
                    authorId: authorPeerId,
                    text: builtText,
                    attributes: attributes,
                    media: []
                )
                let _ = transaction.addMessages([storeMessage], location: .Random)
                return peerTitle
            } |> deliverOnMainQueue).startStandalone(next: { peerTitle in
                updateConfig { cfg in
                    let cur = cfg.visualBalances(for: provider)[cleanAsset] ?? 0.0
                    if isIncoming {
                        cfg.setVisualBalance(cur + totalAmount, asset: cleanAsset, provider: provider)
                    } else {
                        cfg.setVisualBalance(max(0.0, cur - totalAmount), asset: cleanAsset, provider: provider)
                    }
                    if provider == .xRocket && safeActivations > 1 && !isIncoming {
                        cfg.xRocketMultiChequesCount += 1
                        cfg.xRocketMultiChequesActivations += safeActivations
                    }
                    let entry = MTWalletHistoryEntry(
                        provider: provider,
                        isRealMode: false,
                        direction: direction,
                        asset: cleanAsset,
                        amount: totalAmount,
                        activations: safeActivations,
                        usdValue: totalFiat.usd,
                        rubValue: totalFiat.rub,
                        peerIdRaw: targetPeerId.toInt64(),
                        peerTitle: peerTitle,
                        chequeCode: chequeCode,
                        comment: cleanComment
                    )
                    cfg.history.insert(entry, at: 0)
                }

                let toastMsg = isIncoming
                    ? "Входящий чек +\(fmtTotal) \(cleanAsset) via @\(botUsername) добавлен в «\(peerTitle)»"
                    : "Чек \(fmtTotal) \(cleanAsset) via @\(botUsername) отправлен в «\(peerTitle)»"
                mtPresentNativeToast(
                    context: context,
                    from: sourceController,
                    text: toastMsg,
                    actionTitle: "Открыть чат",
                    action: {
                        openChatWithPeer(context: context, peerId: targetPeerId, prefillText: nil, from: sourceController)
                    }
                )
                completion?(chequeCode)
            })
        })
    }

    // MARK: - REAL Mode 1: TonAPI v2 On-Chain TON + GRAM Jetton + USDT Jetton

    private static func encodeTonAddressPathSegment(_ address: String) -> String? {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/+?")
        return address.addingPercentEncoding(withAllowedCharacters: allowed)
    }

    public static func fetchRealOnChainBalances(
        address: String,
        completion: @escaping (Result<MTWalletOnChainSnapshot, Error>) -> Void
    ) {
        let cleanAddr = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanAddr.count >= 32 else {
            let err = NSError(domain: "MTWave28", code: 400, userInfo: [NSLocalizedDescriptionKey: "Укажите корректный TON-адрес (UQ... или EQ...)"])
            DispatchQueue.main.async { completion(.failure(err)) }
            return
        }
        guard let encodedAddr = encodeTonAddressPathSegment(cleanAddr),
              let accUrl = URL(string: "https://tonapi.io/v2/accounts/\(encodedAddr)"),
              let jetUrl = URL(string: "https://tonapi.io/v2/accounts/\(encodedAddr)/jettons") else {
            let err = NSError(domain: "MTWave28", code: 400, userInfo: [NSLocalizedDescriptionKey: "Неверный формат адреса для TonAPI v2"])
            DispatchQueue.main.async { completion(.failure(err)) }
            return
        }

        let group = DispatchGroup()
        let resultBox = MTWave28Box<(
            tonNano: Double?,
            status: String,
            gram: Double,
            usdt: Double,
            extras: [String: Double],
            netError: Error?
        )>((nil, "unknown", 0.0, 0.0, [:], nil))

        group.enter()
        var accReq = URLRequest(url: accUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10.0)
        accReq.setValue("application/json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: accReq) { data, resp, err in
            defer { group.leave() }
            if let err {
                resultBox.withLock { $0.netError = err }
                return
            }
            let statusCode = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard let data,
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                let parseErr = NSError(domain: "MTWave28", code: statusCode, userInfo: [NSLocalizedDescriptionKey: "TonAPI вернул пустой ответ (HTTP \(statusCode))"])
                resultBox.withLock { $0.netError = parseErr }
                return
            }
            if statusCode >= 400 {
                let msg = (json["error"] as? String) ?? "Ошибка TonAPI (HTTP \(statusCode))"
                let apiErr = NSError(domain: "MTWave28", code: statusCode, userInfo: [NSLocalizedDescriptionKey: msg])
                resultBox.withLock { $0.netError = apiErr }
                return
            }
            let rawBalCandidate: Double
            if let n = json["balance"] as? NSNumber {
                rawBalCandidate = n.doubleValue
            } else if let s = json["balance"] as? String, let parsed = Double(s) {
                rawBalCandidate = parsed
            } else {
                rawBalCandidate = 0.0
            }
            let rawBal = (rawBalCandidate.isFinite && rawBalCandidate >= 0.0) ? rawBalCandidate : 0.0
            let st = (json["status"] as? String) ?? "active"
            resultBox.withLock { box in
                box.tonNano = rawBal
                box.status = st
            }
        }.resume()

        group.enter()
        var jetReq = URLRequest(url: jetUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10.0)
        jetReq.setValue("application/json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: jetReq) { data, _, _ in
            defer { group.leave() }
            guard let data,
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let balances = json["balances"] as? [[String: Any]] else {
                return
            }
            var gramTotal = 0.0
            var usdtTotal = 0.0
            var extras: [String: Double] = [:]

            for item in balances {
                let rawStr: String
                if let s = item["balance"] as? String {
                    rawStr = s
                } else if let n = item["balance"] as? NSNumber {
                    rawStr = n.stringValue
                } else {
                    continue
                }
                guard let rawUnits = Double(rawStr), rawUnits.isFinite, rawUnits > 0 else { continue }
                let jetton = (item["jetton"] as? [String: Any]) ?? [:]
                let symbol = ((jetton["symbol"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let symbolUpper = symbol.uppercased()
                let masterAddr = (jetton["address"] as? String) ?? ""
                let masterLower = masterAddr.lowercased()

                let isGram = symbolUpper == "GRAM"
                    || masterLower.hasPrefix(gramJettonMasterRawPrefix)
                    || masterAddr == gramJettonMasterFriendly
                let isUsdt = symbolUpper == "USDT" || symbolUpper == "USD₮" || symbolUpper == "JUSDT"

                let defaultDec = isUsdt ? 6 : 9
                let decimals = (jetton["decimals"] as? NSNumber)?.intValue ?? defaultDec
                let humanAmount = rawUnits / pow(10.0, Double(max(0, min(18, decimals))))
                guard humanAmount.isFinite, humanAmount > 0 else { continue }

                if isGram {
                    gramTotal += humanAmount
                } else if isUsdt {
                    usdtTotal += humanAmount
                } else if !symbolUpper.isEmpty && extras.count < 16 {
                    let normKey = (symbolUpper == "NOTCOIN") ? "NOT" : symbolUpper
                    extras[normKey, default: 0.0] += humanAmount
                }
            }

            resultBox.withLock { box in
                box.gram = gramTotal
                box.usdt = usdtTotal
                box.extras = extras
            }
        }.resume()

        group.notify(queue: .main) {
            let final = resultBox.withLock { $0 }
            guard let nano = final.tonNano else {
                let err = final.netError ?? NSError(domain: "MTWave28", code: -1, userInfo: [NSLocalizedDescriptionKey: "Не удалось получить баланс из TonAPI v2"])
                completion(.failure(err))
                return
            }
            let snap = MTWalletOnChainSnapshot(
                address: cleanAddr,
                accountStatus: final.status,
                tonBalance: max(0.0, nano / 1_000_000_000.0),
                gramBalance: final.gram,
                usdtBalance: final.usdt,
                extraJettons: final.extras,
                fetchedAt: Date().timeIntervalSince1970
            )
            updateConfig { cfg in
                cfg.realBoundTonAddress = cleanAddr
                cfg.lastOnChainSnapshot = snap
            }
            completion(.success(snap))
        }
    }

    public static func openRealTonOrGramTransfer(
        recipientAddress: String,
        asset: String,
        amount: Double,
        comment: String
    ) -> Bool {
        let cleanAddr = recipientAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanAddr.isEmpty,
              let encodedAddr = encodeTonAddressPathSegment(cleanAddr) else {
            return false
        }
        guard amount.isFinite, amount >= 0.0 else {
            return false
        }

        let upperAsset = asset.uppercased()
        let isGram = upperAsset == "GRAM"
        let isUsdt = upperAsset == "USDT" || upperAsset == "USD₮"
        let isNot = upperAsset == "NOT" || upperAsset == "NOTCOIN"
        let decimalsFactor: Double = isUsdt ? 1_000_000.0 : 1_000_000_000.0

        let nanoUnits: Int64
        if amount == 0.0 {
            nanoUnits = 0
        } else {
            let scaled = (amount * decimalsFactor).rounded()
            guard scaled.isFinite, scaled >= 0.0, scaled <= Double(Int64.max / 2) else {
                return false
            }
            nanoUnits = Int64(scaled)
        }

        var queryAllowed = CharacterSet.urlQueryAllowed
        queryAllowed.remove(charactersIn: "&+=?")

        var queryItems: [String] = []
        if isGram {
            queryItems.append("jetton=\(gramJettonMasterFriendly)")
        } else if isUsdt {
            queryItems.append("jetton=\(usdtJettonMasterFriendly)")
        } else if isNot {
            queryItems.append("jetton=\(notJettonMasterFriendly)")
        }
        if nanoUnits > 0 {
            queryItems.append("amount=\(nanoUnits)")
        }
        let cleanComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanComment.isEmpty,
           let encodedText = cleanComment.addingPercentEncoding(withAllowedCharacters: queryAllowed) {
            queryItems.append("text=\(encodedText)")
        }
        let querySuffix = queryItems.isEmpty ? "" : ("?" + queryItems.joined(separator: "&"))

        guard let tonUrl = URL(string: "ton://transfer/\(encodedAddr)\(querySuffix)"),
              let tonkeeperUrl = URL(string: "tonkeeper://transfer/\(encodedAddr)\(querySuffix)"),
              let tonkeeperWebFallback = URL(string: "https://app.tonkeeper.com/transfer/\(encodedAddr)\(querySuffix)") else {
            return false
        }

        UIApplication.shared.open(tonkeeperUrl, options: [:]) { opened in
            if !opened {
                UIApplication.shared.open(tonUrl, options: [:]) { openedTon in
                    if !openedTon {
                        UIApplication.shared.open(tonkeeperWebFallback, options: [:], completionHandler: nil)
                    }
                }
            }
        }
        return true
    }

    // MARK: - REAL Mode 2: Official Crypto Pay API (@send — https://pay.crypt.bot/api/...)

    public static func fetchRealCryptoBotBalances(
        completion: @escaping (Result<[String: Double], Error>) -> Void
    ) {
        guard let token = cryptoPayApiToken, !token.isEmpty else {
            let err = NSError(domain: "CryptoPay", code: 401, userInfo: [NSLocalizedDescriptionKey: "Сначала укажите ваш Crypto-Pay-API-Token (от @send -> Crypto Pay -> Create App)"])
            DispatchQueue.main.async { completion(.failure(err)) }
            return
        }
        guard let url = URL(string: "https://pay.crypt.bot/api/getBalance") else { return }

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10.0)
        req.httpMethod = "GET"
        req.setValue(token, forHTTPHeaderField: "Crypto-Pay-API-Token")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        URLSession.shared.dataTask(with: req) { data, resp, err in
            if let err {
                DispatchQueue.main.async { completion(.failure(err)) }
                return
            }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard let data,
                  let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                let e = NSError(domain: "CryptoPay", code: code, userInfo: [NSLocalizedDescriptionKey: "Некорректный ответ Crypto Pay API (HTTP \(code))"])
                DispatchQueue.main.async { completion(.failure(e)) }
                return
            }
            let ok = (root["ok"] as? Bool) ?? false
            guard ok, let items = root["result"] as? [[String: Any]] else {
                let errObj = root["error"] as? [String: Any]
                let errName = (errObj?["name"] as? String) ?? "UNAUTHORIZED"
                let e = NSError(domain: "CryptoPay", code: code, userInfo: [NSLocalizedDescriptionKey: "Ошибка Crypto Pay API: \(errName)"])
                DispatchQueue.main.async { completion(.failure(e)) }
                return
            }

            var parsed: [String: Double] = [:]
            for entry in items {
                guard let codeStr = (entry["currency_code"] as? String)?.uppercased() else { continue }
                let availStr = (entry["available"] as? String) ?? "0"
                let avail = Double(availStr) ?? (entry["available"] as? NSNumber)?.doubleValue ?? 0.0
                parsed[codeStr] = avail.isFinite ? max(0.0, avail) : 0.0
            }
            updateConfig { cfg in
                cfg.realCryptoBotBalances = parsed
                cfg.realCryptoBotFetchedAt = Date().timeIntervalSince1970
            }
            DispatchQueue.main.async {
                completion(.success(parsed))
            }
        }.resume()
    }

    public static func createRealCryptoBotChequeAndSend(
        context: AccountContext,
        targetPeerId: PeerId,
        asset: String,
        amount: Double,
        comment: String,
        from sourceController: ViewController? = nil,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        guard let token = cryptoPayApiToken, !token.isEmpty else {
            let err = NSError(domain: "CryptoPay", code: 401, userInfo: [NSLocalizedDescriptionKey: "Укажите Crypto-Pay-API-Token в секции Рил API"])
            DispatchQueue.main.async { completion(.failure(err)) }
            return
        }
        guard let url = URL(string: "https://pay.crypt.bot/api/createCheck") else { return }

        let cleanAsset = asset.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let effectiveAmount = (amount.isFinite && amount > 0) ? max(0.0001, amount) : 0.0001
        let amountStr = trimTrailingDecimalZeros(String(format: "%.6f", effectiveAmount))
        let payload: [String: Any] = [
            "asset": cleanAsset,
            "amount": amountStr
        ]

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12.0)
        req.httpMethod = "POST"
        req.setValue(token, forHTTPHeaderField: "Crypto-Pay-API-Token")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        URLSession.shared.dataTask(with: req) { data, resp, err in
            if let err {
                DispatchQueue.main.async { completion(.failure(err)) }
                return
            }
            let statusCode = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard let data,
                  let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                let e = NSError(domain: "CryptoPay", code: statusCode, userInfo: [NSLocalizedDescriptionKey: "Пустой ответ Crypto Pay createCheck (HTTP \(statusCode))"])
                DispatchQueue.main.async { completion(.failure(e)) }
                return
            }
            let ok = (root["ok"] as? Bool) ?? false
            guard (200 ... 299).contains(statusCode), ok, let resObj = root["result"] as? [String: Any] else {
                let errObj = root["error"] as? [String: Any]
                let errName = (errObj?["name"] as? String) ?? "API_ERROR (HTTP \(statusCode))"
                let e = NSError(domain: "CryptoPay", code: statusCode, userInfo: [NSLocalizedDescriptionKey: "Crypto Pay отклонил создание чека: \(errName)"])
                DispatchQueue.main.async { completion(.failure(e)) }
                return
            }

            let botCheckUrl: String
            if let u = (resObj["bot_check_url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !u.isEmpty,
               (u.lowercased().hasPrefix("https://") || u.lowercased().hasPrefix("tg://")),
               URL(string: u) != nil {
                botCheckUrl = u
            } else if let checkId = resObj["check_id"] {
                let safeId = String(describing: checkId).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
                guard !safeId.isEmpty else {
                    let e = NSError(domain: "CryptoPay", code: -2, userInfo: [NSLocalizedDescriptionKey: "Некорректный check_id в ответе Crypto Pay"])
                    DispatchQueue.main.async { completion(.failure(e)) }
                    return
                }
                botCheckUrl = "https://t.me/send?start=\(safeId)"
            } else {
                let e = NSError(domain: "CryptoPay", code: -2, userInfo: [NSLocalizedDescriptionKey: "В ответе Crypto Pay отсутствует валидный bot_check_url"])
                DispatchQueue.main.async { completion(.failure(e)) }
                return
            }

            DispatchQueue.main.async {
                deliverRealApiChequeOutgoingMessage(
                    context: context,
                    targetPeerId: targetPeerId,
                    provider: .cryptoBot,
                    asset: cleanAsset,
                    totalAmount: effectiveAmount,
                    activations: 1,
                    chequeUrl: botCheckUrl,
                    comment: comment,
                    from: sourceController
                )
                fetchRealCryptoBotBalances { _ in }
                completion(.success(botCheckUrl))
            }
        }.resume()
    }

    // MARK: - REAL Mode 3: Official xRocket Pay API (@xrocket — https://pay.xrocket.tg/...)

    public static func fetchRealXRocketBalances(
        completion: @escaping (Result<[String: Double], Error>) -> Void
    ) {
        guard let apiKey = xRocketPayApiKey, !apiKey.isEmpty else {
            let err = NSError(domain: "xRocketPay", code: 401, userInfo: [NSLocalizedDescriptionKey: "Сначала укажите ваш Rocket-Pay-Key (от @xrocket -> Rocket Pay)"])
            DispatchQueue.main.async { completion(.failure(err)) }
            return
        }
        guard let url = URL(string: "https://pay.xrocket.tg/app/info") else { return }

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10.0)
        req.httpMethod = "GET"
        req.setValue(apiKey, forHTTPHeaderField: "Rocket-Pay-Key")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        URLSession.shared.dataTask(with: req) { data, resp, err in
            if let err {
                DispatchQueue.main.async { completion(.failure(err)) }
                return
            }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard let data,
                  let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                let e = NSError(domain: "xRocketPay", code: code, userInfo: [NSLocalizedDescriptionKey: "Некорректный ответ xRocket Pay API (HTTP \(code))"])
                DispatchQueue.main.async { completion(.failure(e)) }
                return
            }
            let success = (root["success"] as? Bool) ?? false
            guard success, let dataObj = root["data"] as? [String: Any] else {
                let msg = (root["message"] as? String) ?? "Проверьте Rocket-Pay-Key"
                let e = NSError(domain: "xRocketPay", code: code, userInfo: [NSLocalizedDescriptionKey: "Ошибка xRocket Pay API: \(msg)"])
                DispatchQueue.main.async { completion(.failure(e)) }
                return
            }

            let appName = (dataObj["name"] as? String) ?? "Rocket App"
            let rawBalances = (dataObj["balances"] as? [[String: Any]]) ?? []
            var parsed: [String: Double] = [:]
            for item in rawBalances {
                guard let rawCur = (item["currency"] as? String)?.uppercased() else { continue }
                let normalizedCur = (rawCur == "TONCOIN") ? "TON" : rawCur
                let bal: Double
                if let n = item["balance"] as? NSNumber {
                    bal = n.doubleValue
                } else if let s = item["balance"] as? String, let d = Double(s) {
                    bal = d
                } else {
                    bal = 0.0
                }
                parsed[normalizedCur] = bal.isFinite ? max(0.0, bal) : 0.0
            }
            updateConfig { cfg in
                cfg.realXRocketBalances = parsed
                cfg.realXRocketAppName = appName
                cfg.realXRocketFetchedAt = Date().timeIntervalSince1970
            }
            DispatchQueue.main.async {
                completion(.success(parsed))
            }
        }.resume()
    }

    public static func createRealXRocketChequeAndSend(
        context: AccountContext,
        targetPeerId: PeerId,
        asset: String,
        amountPerUser: Double,
        activations: Int,
        comment: String,
        password: String,
        from sourceController: ViewController? = nil,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        guard let apiKey = xRocketPayApiKey, !apiKey.isEmpty else {
            let err = NSError(domain: "xRocketPay", code: 401, userInfo: [NSLocalizedDescriptionKey: "Укажите Rocket-Pay-Key в секции Рил API"])
            DispatchQueue.main.async { completion(.failure(err)) }
            return
        }
        guard let url = URL(string: "https://pay.xrocket.tg/multi-cheque") else { return }

        let cleanAsset = asset.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let apiCurrency = (cleanAsset == "TON") ? "TONCOIN" : cleanAsset
        let safeUsers = max(1, min(10_000, activations))
        let safePerUser = (amountPerUser.isFinite && amountPerUser > 0) ? max(0.0001, amountPerUser) : 0.0001

        var payload: [String: Any] = [
            "currency": apiCurrency,
            "chequePerUser": safePerUser,
            "usersNumber": safeUsers,
            "refProgram": 0,
            "sendNotifications": true,
            "enableCaptcha": false
        ]
        let cleanComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanComment.isEmpty {
            payload["description"] = cleanComment
        }
        let cleanPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanPassword.isEmpty {
            payload["password"] = cleanPassword
        }

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12.0)
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "Rocket-Pay-Key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        URLSession.shared.dataTask(with: req) { data, resp, err in
            if let err {
                DispatchQueue.main.async { completion(.failure(err)) }
                return
            }
            let statusCode = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard let data,
                  let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                let e = NSError(domain: "xRocketPay", code: statusCode, userInfo: [NSLocalizedDescriptionKey: "Пустой ответ xRocket multi-cheque (HTTP \(statusCode))"])
                DispatchQueue.main.async { completion(.failure(e)) }
                return
            }
            let success = (root["success"] as? Bool) ?? false
            guard (200 ... 299).contains(statusCode), success, let dataObj = root["data"] as? [String: Any] else {
                let msg = (root["message"] as? String) ?? "Отклонено xRocket Pay (HTTP \(statusCode))"
                let e = NSError(domain: "xRocketPay", code: statusCode, userInfo: [NSLocalizedDescriptionKey: "Ошибка создания чека xRocket: \(msg)"])
                DispatchQueue.main.async { completion(.failure(e)) }
                return
            }

            let checkLink: String
            let isSafeChequeUrl: (String) -> Bool = { raw in
                let lower = raw.lowercased()
                return (lower.hasPrefix("https://") || lower.hasPrefix("tg://")) && URL(string: raw) != nil
            }
            if let l = (dataObj["link"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !l.isEmpty, isSafeChequeUrl(l) {
                checkLink = l
            } else if let tg = (dataObj["tgLink"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !tg.isEmpty, isSafeChequeUrl(tg) {
                checkLink = tg
            } else if let idVal = dataObj["id"] {
                let safeId = String(describing: idVal).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
                guard !safeId.isEmpty else {
                    let e = NSError(domain: "xRocketPay", code: -2, userInfo: [NSLocalizedDescriptionKey: "Некорректный id чека в ответе xRocket"])
                    DispatchQueue.main.async { completion(.failure(e)) }
                    return
                }
                checkLink = "https://t.me/xrocket?start=mc_\(safeId)"
            } else {
                let e = NSError(domain: "xRocketPay", code: -2, userInfo: [NSLocalizedDescriptionKey: "В ответе xRocket отсутствует валидная ссылка чека"])
                DispatchQueue.main.async { completion(.failure(e)) }
                return
            }

            let totalAmt = safePerUser * Double(safeUsers)
            DispatchQueue.main.async {
                deliverRealApiChequeOutgoingMessage(
                    context: context,
                    targetPeerId: targetPeerId,
                    provider: .xRocket,
                    asset: cleanAsset,
                    totalAmount: totalAmt,
                    activations: safeUsers,
                    chequeUrl: checkLink,
                    comment: cleanComment,
                    from: sourceController
                )
                fetchRealXRocketBalances { _ in }
                completion(.success(checkLink))
            }
        }.resume()
    }

    private static func deliverRealApiChequeOutgoingMessage(
        context: AccountContext,
        targetPeerId: PeerId,
        provider: MTWalletProviderKind,
        asset: String,
        totalAmount: Double,
        activations: Int,
        chequeUrl: String,
        comment: String,
        from sourceController: ViewController?
    ) {
        UIPasteboard.general.string = chequeUrl
        let rates = currentRates()
        let fiat = rates.convert(amount: totalAmount, asset: asset)
        let fmtAmt = formatCryptoAmount(totalAmount, asset: asset)

        var builder = MTUTF16MessageBuilder()
        builder.appendStyled("\(provider.emoji) Чек \(provider.shortBrand): \(fmtAmt) \(asset)", type: .Bold)
        builder.appendPlain(" (")
        builder.appendStyled(formatFiatPair(usd: fiat.usd, rub: fiat.rub), type: .Italic)
        builder.appendPlain(")\n")
        builder.appendPlain(chequeUrl)
        let cleanComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanComment.isEmpty {
            builder.appendPlain("\n💬 \(cleanComment)")
        }

        let _ = enqueueMessages(account: context.account, peerId: targetPeerId, messages: [
            .message(
                text: builder.text,
                attributes: [TextEntitiesMessageAttribute(entities: builder.entities)],
                inlineStickers: [:],
                mediaReference: nil,
                threadId: nil,
                replyToMessageId: nil,
                replyToStoryId: nil,
                localGroupingKey: nil,
                correlationId: nil,
                bubbleUpEmojiOrStickersets: []
            )
        ]).startStandalone()

        let _ = (context.account.postbox.transaction { tx -> String in
            return tx.getPeer(targetPeerId).map { EnginePeer($0).compactDisplayTitle } ?? "Чат"
        } |> deliverOnMainQueue).startStandalone(next: { peerTitle in
            updateConfig { cfg in
                cfg.history.insert(MTWalletHistoryEntry(
                    provider: provider,
                    isRealMode: true,
                    direction: .outgoingFromMe,
                    asset: asset,
                    amount: totalAmount,
                    activations: activations,
                    usdValue: fiat.usd,
                    rubValue: fiat.rub,
                    peerIdRaw: targetPeerId.toInt64(),
                    peerTitle: peerTitle,
                    chequeCode: chequeUrl,
                    comment: cleanComment
                ), at: 0)
            }
            mtPresentNativeToast(
                context: context,
                from: sourceController,
                text: "РИЛ чек отправлен в «\(peerTitle)» и скопирован в буфер!",
                actionTitle: "В чат",
                action: {
                    openChatWithPeer(context: context, peerId: targetPeerId, prefillText: nil, from: sourceController)
                }
            )
        })
    }

    // MARK: - REAL Mode 4: Keyless Official Bot Quick Actions (@gram, @send, @xrocket)

    public static func openOfficialBotChat(
        context: AccountContext,
        provider: MTWalletProviderKind,
        from sourceController: ViewController? = nil
    ) {
        let username = provider.botUsername
        let resolveSignal = context.engine.peers.resolvePeerByName(name: username, referrer: nil)
            |> filter { res in
                if case .progress = res { return false }
                return true
            }
            |> take(1)
            |> timeout(3.0, queue: .mainQueue(), alternate: .single(.result(nil)))

        let _ = (resolveSignal |> deliverOnMainQueue).startStandalone(next: { res in
            if case let .result(maybePeer) = res, let botPeer = maybePeer {
                if let nav = (sourceController?.navigationController as? NavigationController)
                    ?? (context.sharedContext.mainWindow?.viewController as? NavigationController) {
                    context.sharedContext.navigateToChatController(NavigateToChatControllerParams(
                        navigationController: nav,
                        context: context,
                        chatLocation: .peer(botPeer),
                        keepStack: .always
                    ))
                    return
                }
                let chatVc = context.sharedContext.makeChatController(
                    context: context,
                    chatLocation: .peer(id: botPeer.id),
                    subject: nil,
                    botStart: nil,
                    mode: .standard(.default),
                    params: nil
                )
                mtPushNativeController(chatVc, context: context, from: sourceController)
            } else if let webUrl = URL(string: "https://t.me/\(username)") {
                UIApplication.shared.open(webUrl, options: [:], completionHandler: nil)
            }
        })
    }

    public static func copyInlineCommandAndOpenChat(
        context: AccountContext,
        targetPeerId: PeerId,
        provider: MTWalletProviderKind,
        amount: Double,
        asset: String,
        from sourceController: ViewController? = nil
    ) {
        let fmtAmt = formatCryptoAmount(amount, asset: asset)
        let inlineCmd: String
        switch provider {
        case .tonkeeper:
            inlineCmd = "ton://transfer/"
        case .cryptoBot:
            inlineCmd = "@send \(fmtAmt) \(asset.uppercased())"
        case .xRocket:
            inlineCmd = "@xrocket \(fmtAmt) \(asset.uppercased())"
        case .gram:
            inlineCmd = "@gram \(fmtAmt) \(asset.uppercased())"
        }
        UIPasteboard.general.string = inlineCmd
        openChatWithPeer(context: context, peerId: targetPeerId, prefillText: inlineCmd + " ", from: sourceController)
        mtPresentNativeToast(
            context: context,
            from: sourceController,
            text: "Инлайн-команда «\(inlineCmd)» скопирована и вставлена в чат!"
        )
    }

    fileprivate static func openChatWithPeer(
        context: AccountContext,
        peerId: PeerId,
        prefillText: String?,
        from sourceController: ViewController?
    ) {
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).startStandalone(next: { maybePeer in
            let inputState = prefillText.map { ChatTextInputState(inputText: NSAttributedString(string: $0)) }
            if let peer = maybePeer,
               let nav = (sourceController?.navigationController as? NavigationController)
                ?? (context.sharedContext.mainWindow?.viewController as? NavigationController) {
                context.sharedContext.navigateToChatController(NavigateToChatControllerParams(
                    navigationController: nav,
                    context: context,
                    chatLocation: .peer(peer),
                    subject: nil,
                    updateTextInputState: inputState,
                    activateInput: inputState != nil ? .text : nil,
                    keepStack: .always
                ))
            } else {
                let chatVc = context.sharedContext.makeChatController(
                    context: context,
                    chatLocation: .peer(id: peerId),
                    subject: nil,
                    botStart: nil,
                    mode: .standard(.default),
                    params: nil
                )
                mtPushNativeController(chatVc, context: context, from: sourceController)
            }
        })
    }

    fileprivate static func presentRecentPeerPicker(
        context: AccountContext,
        from sourceController: ViewController?,
        onSelect: @escaping (PeerId, String) -> Void
    ) {
        let _ = (context.account.postbox.transaction { tx -> [(PeerId, String)] in
            var result: [(PeerId, String)] = [(context.account.peerId, "Избранное (Saved Messages)")]
            let entries = tx.getTopChatListEntries(groupId: .root, count: 16)
            for entry in entries where entry.peerId != context.account.peerId {
                if let p = tx.getPeer(entry.peerId) {
                    result.append((entry.peerId, EnginePeer(p).compactDisplayTitle))
                }
            }
            return result
        } |> deliverOnMainQueue).startStandalone(next: { peers in
            let buttons: [(String, Bool, () -> Void)] = peers.map { pid, title in
                (title, false, {
                    onSelect(pid, title)
                })
            }
            mtPresentNativeActionSheet(
                context: context,
                from: sourceController,
                title: "Выберите получателя / чат для чека",
                buttons: buttons
            )
        })
    }

    // MARK: - Public Screen Presentation Entry Points

    public static func presentMultiWalletsHub(
        context: AccountContext,
        peerId: PeerId?,
        from sourceController: ViewController? = nil
    ) {
        let vc = mtMakeMultiWalletsHubController(context: context, initialPeerId: peerId)
        mtPushNativeController(vc, context: context, from: sourceController)
    }

    public static func presentTonkeeperWallet(
        context: AccountContext,
        peerId: PeerId?,
        from sourceController: ViewController? = nil
    ) {
        let vc = MTTonkeeperHostController(context: context, initialPeerId: peerId)
        mtPushNativeController(vc, context: context, from: sourceController)
    }

    public static func presentProviderWallet(
        context: AccountContext,
        provider: MTWalletProviderKind,
        peerId: PeerId?,
        from sourceController: ViewController? = nil
    ) {
        if provider == .tonkeeper {
            presentTonkeeperWallet(context: context, peerId: peerId, from: sourceController)
            return
        }
        let vc = mtMakeProviderWalletController(context: context, provider: provider, initialPeerId: peerId)
        mtPushNativeController(vc, context: context, from: sourceController)
    }
}

// MARK: - Native ItemListController 1: Unified Multi-Wallet Hub (Gram • CryptoBot • xRocket)

private func mtMakeMultiWalletsHubController(context: AccountContext, initialPeerId: PeerId?) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revAtomic = Atomic<Int>(value: 0)
    let bump: () -> Void = { revision.set(revAtomic.modify { $0 + 1 }) }
    weak var weakController: ItemListController?

    let selectedPeerBox = Atomic<PeerId>(value: initialPeerId ?? context.account.peerId)
    let peerTitleBox = Atomic<String>(value: "Загрузка…")
    let bioAddrBox = Atomic<String?>(value: nil)

    let reloadPeerInfo: (PeerId) -> Void = { pid in
        MTMediaTokWave28Wallets.inspectPeerBioTonAddress(context: context, peerId: pid) { bioAddr, title in
            _ = peerTitleBox.swap(pid == context.account.peerId ? "Избранное (Мой профиль)" : (title ?? "ID \(pid.id._internalGetInt64Value())"))
            _ = bioAddrBox.swap(bioAddr)
            bump()
        }
    }
    reloadPeerInfo(selectedPeerBox.with { $0 })
    MTMediaTokWave28Wallets.refreshSpotRatesIfNeeded(force: false) { _ in bump() }

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        let rates = MTMediaTokWave28Wallets.currentRates()
        let activePeerId = selectedPeerBox.with { $0 }
        let activePeerTitle = peerTitleBox.with { $0 }
        let detectedBioAddr = bioAddrBox.with { $0 }

        var screen = MTNativeScreenModel(title: "Мульти-кошельки MediaTok")
        screen.rightButton = ("Курсы", true, {
            MTMediaTokWave28Wallets.refreshSpotRatesIfNeeded(force: true) { updated in
                bump()
                mtPresentNativeToast(
                    context: context,
                    from: weakController,
                    text: String(format: "TON $%.2f • GRAM $%.4f • USDT %.1f ₽", updated.tonUsd, updated.gramUsd, updated.usdtRub)
                )
            }
        })

        // 1. Unified Portfolio Summary
        let tkEff = MTMediaTokWave28Wallets.tonkeeperEffectiveBalances(config: cfg)
        let tkVis = rates.sumPortfolio(tkEff.balances)
        let gramVis = rates.sumPortfolio(cfg.gramBalances)
        let cbotVis = rates.sumPortfolio(cfg.cryptoBotBalances)
        let xrockVis = rates.sumPortfolio(cfg.xRocketBalances)
        let totalVisUsd = tkVis.usd + gramVis.usd + cbotVis.usd + xrockVis.usd
        let totalVisRub = tkVis.rub + gramVis.rub + cbotVis.rub + xrockVis.rub

        var realTotalUsd = 0.0
        var realTotalRub = 0.0
        if let onChain = cfg.lastOnChainSnapshot {
            let t = rates.convert(amount: onChain.tonBalance, asset: "TON")
            let g = rates.convert(amount: onChain.gramBalance, asset: "GRAM")
            let u = rates.convert(amount: onChain.usdtBalance, asset: "USDT")
            realTotalUsd += t.usd + g.usd + u.usd
            realTotalRub += t.rub + g.rub + u.rub
        }
        let cbReal = rates.sumPortfolio(cfg.realCryptoBotBalances)
        let xrReal = rates.sumPortfolio(cfg.realXRocketBalances)
        realTotalUsd += cbReal.usd + xrReal.usd
        realTotalRub += cbReal.rub + xrReal.rub

        let summaryLines = [
            "Суммарный Визуал-портфель: \(MTMediaTokWave28Wallets.formatFiatPair(usd: totalVisUsd, rub: totalVisRub))",
            realTotalUsd > 0.001
                ? "Суммарный Рил-портфель: \(MTMediaTokWave28Wallets.formatFiatPair(usd: realTotalUsd, rub: realTotalRub))"
                : "Рил-портфель: подключите TON-адрес или API-ключи ниже",
            String(format: "Курсы CoinGecko: TON $%.2f (%.0f ₽) • GRAM $%.4f • BTC $%.0f", rates.tonUsd, rates.tonRub, rates.gramUsd, rates.btcUsd)
        ].joined(separator: "\n")

        let activeMoneyTab = MTMediaTokWave28Wallets.moneyTabProvider
        let activeMoneyIcon: MTNativeIcon? = activeMoneyTab.settingsTileIcon(size: 29.0).map { MTNativeIcon($0) } ?? .system("creditcard.fill")
        var portfolioRows: [MTNativeRow] = [
            MTNativeRow(id: "hub.sum.h", kind: .header("Кошельки Tonkeeper • Gram • CryptoBot • xRocket")),
            MTNativeRow(id: "hub.sum.info", kind: .info(summaryLines)),
            MTNativeRow(id: "hub.sum.moneytab", kind: .disclosure(title: "Вкладка «Деньги» в Настройках", label: activeMoneyTab.settingsRowTitle, icon: activeMoneyIcon, enabled: true)),
            MTNativeRow(id: "hub.sum.peer", kind: .disclosure(title: "Целевой чат / профиль", label: activePeerTitle, icon: .system("person.crop.circle"), enabled: true))
        ]
        if let detectedBioAddr {
            portfolioRows.append(MTNativeRow(
                id: "hub.sum.bioton",
                kind: .disclosure(
                    title: "В БИО найден TON/Gram кошелёк",
                    label: "\(detectedBioAddr.prefix(6))…\(detectedBioAddr.suffix(4))",
                    icon: .system("qrcode.viewfinder"),
                    enabled: true
                )
            ))
            screen.tap["hub.sum.bioton"] = {
                UIPasteboard.general.string = detectedBioAddr
                _ = MTMediaTokWave28Wallets.openRealTonOrGramTransfer(recipientAddress: detectedBioAddr, asset: "TON", amount: 0, comment: "")
                mtPresentNativeToast(context: context, from: weakController, text: "Адрес из БИО скопирован и открыт в TON-кошельке")
            }
        }
        screen.sections.append(portfolioRows)

        screen.tap["hub.sum.moneytab"] = {
            MTMediaTokWave28Wallets.presentMoneyTabProviderPicker(context: context, from: weakController) {
                bump()
            }
        }
        screen.tap["hub.sum.peer"] = {
            MTMediaTokWave28Wallets.presentRecentPeerPicker(context: context, from: weakController) { pid, _ in
                _ = selectedPeerBox.swap(pid)
                reloadPeerInfo(pid)
            }
        }

        // 2. Four Providers Direct Cards (Tonkeeper 1:1 + Gram + CryptoBot + xRocket)
        screen.sections.append([
            MTNativeRow(id: "hub.p.h", kind: .header("Выберите кошелёк (Визуал + Рил)")),
            MTNativeRow(
                id: "hub.p.tonkeeper",
                kind: .disclosure(
                    title: "Tonkeeper (Нативный 1:1)",
                    label: MTMediaTokWave28Wallets.formatFiatPair(usd: tkVis.usd, rub: tkVis.rub),
                    icon: MTNativeIcon(MTWalletProviderKind.tonkeeper.brandBadgeIcon(size: 29.0, squircle: true)),
                    enabled: true
                )
            ),
            MTNativeRow(
                id: "hub.p.gram",
                kind: .disclosure(
                    title: "Кошелёк Gram (@gram)",
                    label: MTMediaTokWave28Wallets.formatFiatPair(usd: gramVis.usd, rub: gramVis.rub),
                    icon: MTNativeIcon(MTWalletProviderKind.gram.brandBadgeIcon(size: 29.0)),
                    enabled: true
                )
            ),
            MTNativeRow(
                id: "hub.p.cbot",
                kind: .disclosure(
                    title: "CryptoBot (@send)",
                    label: MTMediaTokWave28Wallets.formatFiatPair(usd: cbotVis.usd, rub: cbotVis.rub),
                    icon: MTNativeIcon(MTWalletProviderKind.cryptoBot.brandBadgeIcon(size: 29.0)),
                    enabled: true
                )
            ),
            MTNativeRow(
                id: "hub.p.xrock",
                kind: .disclosure(
                    title: "xRocket (@xrocket)",
                    label: MTMediaTokWave28Wallets.formatFiatPair(usd: xrockVis.usd, rub: xrockVis.rub),
                    icon: MTNativeIcon(MTWalletProviderKind.xRocket.brandBadgeIcon(size: 29.0)),
                    enabled: true
                )
            )
        ])

        screen.tap["hub.p.tonkeeper"] = {
            MTMediaTokWave28Wallets.presentTonkeeperWallet(context: context, peerId: activePeerId, from: weakController)
        }
        screen.tap["hub.p.gram"] = {
            MTMediaTokWave28Wallets.presentProviderWallet(context: context, provider: .gram, peerId: activePeerId, from: weakController)
        }
        screen.tap["hub.p.cbot"] = {
            MTMediaTokWave28Wallets.presentProviderWallet(context: context, provider: .cryptoBot, peerId: activePeerId, from: weakController)
        }
        screen.tap["hub.p.xrock"] = {
            MTMediaTokWave28Wallets.presentProviderWallet(context: context, provider: .xRocket, peerId: activePeerId, from: weakController)
        }

        // 3. On-Chain Quick Binder (TonAPI v2)
        var onChainRows: [MTNativeRow] = [
            MTNativeRow(id: "hub.oc.h", kind: .header("Рил On-Chain кошелёк TON + GRAM + USDT (TonAPI v2)")),
            MTNativeRow(
                id: "hub.oc.addr",
                kind: .disclosure(
                    title: cfg.realBoundTonAddress.isEmpty ? "Привязать реальный адрес UQ... / EQ..." : "Адрес: \(cfg.realBoundTonAddress.prefix(8))…\(cfg.realBoundTonAddress.suffix(6))",
                    label: cfg.realBoundTonAddress.isEmpty ? "Ввести" : "Изменить",
                    icon: .system("link.circle.fill"),
                    enabled: true
                )
            )
        ]
        if let snap = cfg.lastOnChainSnapshot {
            let tVal = rates.convert(amount: snap.tonBalance, asset: "TON")
            let gVal = rates.convert(amount: snap.gramBalance, asset: "GRAM")
            let uVal = rates.convert(amount: snap.usdtBalance, asset: "USDT")
            let totUsd = tVal.usd + gVal.usd + uVal.usd
            let totRub = tVal.rub + gVal.rub + uVal.rub
            var details = "TON: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.tonBalance, asset: "TON")) • GRAM: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.gramBalance, asset: "GRAM")) • USDT: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.usdtBalance, asset: "USDT"))\nОценка On-Chain: \(MTMediaTokWave28Wallets.formatFiatPair(usd: totUsd, rub: totRub))"
            if !snap.extraJettons.isEmpty {
                let extraStr = snap.extraJettons.sorted(by: { $0.key < $1.key }).map { "\($0.key): \(MTMediaTokWave28Wallets.formatCryptoAmount($0.value, asset: $0.key))" }.joined(separator: " • ")
                details += "\nДругие жетоны: \(extraStr)"
            }
            onChainRows.append(MTNativeRow(id: "hub.oc.snap", kind: .info(details)))
        }
        onChainRows.append(MTNativeRow(
            id: "hub.oc.refresh",
            kind: .action(title: "Обновить Рил On-Chain баланс (TonAPI v2)", destructive: false, enabled: !cfg.realBoundTonAddress.isEmpty)
        ))
        screen.sections.append(onChainRows)

        screen.tap["hub.oc.addr"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Привязка TON / Gram кошелька",
                subtitle: "Введите ваш реальный адрес UQ... или EQ... (только чтение публичного баланса через TonAPI v2 без ключей):",
                value: cfg.realBoundTonAddress,
                placeholder: "UQ...",
                characterLimit: 96,
                apply: { entered in
                    let trimmed = entered.trimmingCharacters(in: .whitespacesAndNewlines)
                    MTMediaTokWave28Wallets.updateConfig { $0.realBoundTonAddress = trimmed }
                    bump()
                    guard !trimmed.isEmpty else { return }
                    MTMediaTokWave28Wallets.fetchRealOnChainBalances(address: trimmed) { res in
                        bump()
                        switch res {
                        case let .success(snap):
                            mtPresentNativeToast(context: context, from: weakController, text: "On-Chain обновлён: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.tonBalance, asset: "TON")) TON • \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.gramBalance, asset: "GRAM")) GRAM")
                        case let .failure(err):
                            mtPresentNativeAlert(context: context, from: weakController, title: "Ошибка TonAPI v2", text: err.localizedDescription)
                        }
                    }
                }
            )
        }
        screen.tap["hub.oc.refresh"] = {
            MTMediaTokWave28Wallets.fetchRealOnChainBalances(address: cfg.realBoundTonAddress) { res in
                bump()
                switch res {
                case let .success(snap):
                    mtPresentNativeToast(context: context, from: weakController, text: "Баланс обновлён: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.tonBalance, asset: "TON")) TON, \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.gramBalance, asset: "GRAM")) GRAM")
                case let .failure(err):
                    mtPresentNativeAlert(context: context, from: weakController, title: "Ошибка TonAPI v2", text: err.localizedDescription)
                }
            }
        }

        // 4. Recent Operations History across all providers (colored vector brand icons, no text emojis)
        var histRows: [MTNativeRow] = [
            MTNativeRow(id: "hub.hist.h", kind: .header("История операций (\(cfg.history.count))"))
        ]
        if cfg.history.isEmpty {
            histRows.append(MTNativeRow(id: "hub.hist.empty", kind: .info("Операций пока нет. Отправьте визуал-чек или перевод из любого кошелька выше либо командой .tonkeeper / .gram / .send / .xrocket в чате.")))
        } else {
            let df = DateFormatter()
            df.dateFormat = "dd.MM HH:mm"
            for entry in cfg.history.prefix(12) {
                let rowId = "hub.hist.\(entry.id)"
                let modeTag = entry.isRealMode ? "РИЛ" : "ВИЗУАЛ"
                let sign = entry.direction == .incomingFromPeer ? "+" : "-"
                let dateStr = df.string(from: Date(timeIntervalSince1970: TimeInterval(entry.timestamp)))
                let title = "\(sign)\(MTMediaTokWave28Wallets.formatCryptoAmount(entry.amount, asset: entry.asset)) \(entry.asset) • \(entry.peerTitle)"
                let label = "\(modeTag) • \(dateStr)"
                let brandIcon = MTNativeIcon(entry.provider.brandBadgeIcon(size: 29.0))
                histRows.append(MTNativeRow(id: rowId, kind: .disclosure(title: title, label: label, icon: brandIcon, enabled: true)))
                screen.tap[rowId] = {
                    UIPasteboard.general.string = entry.chequeCode
                    mtPresentNativeToast(context: context, from: weakController, text: "Код/ссылка скопирована: \(entry.chequeCode)")
                }
            }
            histRows.append(MTNativeRow(id: "hub.hist.clear", kind: .action(title: "Очистить историю операций", destructive: true, enabled: true)))
            screen.tap["hub.hist.clear"] = {
                MTMediaTokWave28Wallets.updateConfig { $0.history.removeAll() }
                bump()
                mtPresentNativeToast(context: context, from: weakController, text: "История операций очищена")
            }
        }
        screen.sections.append(histRows)

        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}

// MARK: - Native ItemListController 2: Dedicated Provider Wallet Screen (Gram / CryptoBot / xRocket)

private func mtMakeProviderWalletController(
    context: AccountContext,
    provider: MTWalletProviderKind,
    initialPeerId: PeerId?
) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    let revAtomic = Atomic<Int>(value: 0)
    let bump: () -> Void = { revision.set(revAtomic.modify { $0 + 1 }) }
    weak var weakController: ItemListController?

    let targetPeerBox = Atomic<PeerId>(value: initialPeerId ?? context.account.peerId)
    let targetTitleBox = Atomic<String>(value: "Загрузка…")
    let bioTonAddrBox = Atomic<String?>(value: nil)

    let refreshTargetPeer: (PeerId) -> Void = { pid in
        MTMediaTokWave28Wallets.inspectPeerBioTonAddress(context: context, peerId: pid) { addr, title in
            let resolvedTitle = (pid == context.account.peerId)
                ? "Избранное (Мой профиль)"
                : (title ?? "ID \(pid.id._internalGetInt64Value())")
            _ = targetTitleBox.swap(resolvedTitle)
            _ = bioTonAddrBox.swap(addr)
            bump()
        }
    }
    refreshTargetPeer(targetPeerBox.with { $0 })
    MTMediaTokWave28Wallets.refreshSpotRatesIfNeeded(force: false) { _ in bump() }

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        let rates = MTMediaTokWave28Wallets.currentRates()
        let targetPeerId = targetPeerBox.with { $0 }
        let targetPeerTitle = targetTitleBox.with { $0 }
        let detectedBioAddr = bioTonAddrBox.with { $0 }

        var screen = MTNativeScreenModel(title: provider.screenTitle)
        screen.rightButton = ("Хаб", true, {
            MTMediaTokWave28Wallets.presentMultiWalletsHub(context: context, peerId: targetPeerId, from: weakController)
        })

        // ====================================================================
        // SECTION 1: VISUAL PORTFOLIO & EDITABLE BALANCES + PROVIDER EXTRAS
        // ====================================================================
        let visMap = cfg.visualBalances(for: provider)
        let visTotals = rates.sumPortfolio(visMap)
        var visRows: [MTNativeRow] = [
            MTNativeRow(id: "pv.vis.h", kind: .header("Режим «Визуал» — Балансы \(provider.shortBrand)")),
            MTNativeRow(
                id: "pv.vis.tot",
                kind: .info("Суммарный баланс \(provider.shortBrand): \(MTMediaTokWave28Wallets.formatFiatPair(usd: visTotals.usd, rub: visTotals.rub))")
            )
        ]

        // Provider-specific Visual Header Row (Tonkeeper / Gram UQ address / CryptoBot P2P 99.8% / xRocket Multi-cheques)
        switch provider {
        case .tonkeeper:
            let addrShort = cfg.tonkeeperVisualAddress.count > 16
                ? "\(cfg.tonkeeperVisualAddress.prefix(8))…\(cfg.tonkeeperVisualAddress.suffix(6))"
                : cfg.tonkeeperVisualAddress
            visRows.append(MTNativeRow(
                id: "pv.vis.tk_open",
                kind: .disclosure(title: "Открыть нативный экран Tonkeeper 1:1", label: addrShort, icon: MTNativeIcon(MTWalletProviderKind.tonkeeper.brandBadgeIcon(size: 29.0, squircle: true)), enabled: true)
            ))
            screen.tap["pv.vis.tk_open"] = {
                MTMediaTokWave28Wallets.presentTonkeeperWallet(context: context, peerId: targetPeerId, from: weakController)
            }
        case .gram:
            let addrShort = cfg.gramVisualAddress.count > 16
                ? "\(cfg.gramVisualAddress.prefix(8))…\(cfg.gramVisualAddress.suffix(6))"
                : cfg.gramVisualAddress
            visRows.append(MTNativeRow(
                id: "pv.vis.gram_addr",
                kind: .disclosure(title: "Визуал-адрес Gram", label: addrShort, icon: .system("wallet.pass.fill"), enabled: true)
            ))
            screen.tap["pv.vis.gram_addr"] = {
                mtPresentNativePrompt(
                    context: context,
                    from: weakController,
                    title: "Кастомный адрес Gram (UQ...)",
                    subtitle: "Отображается в карточке визуал-кошелька Gram (скопирован в буфер при сохранении):",
                    value: cfg.gramVisualAddress,
                    placeholder: "UQ...",
                    characterLimit: 96,
                    apply: { raw in
                        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        MTMediaTokWave28Wallets.updateConfig { $0.gramVisualAddress = clean }
                        UIPasteboard.general.string = clean
                        bump()
                        mtPresentNativeToast(context: context, from: weakController, text: "Адрес Gram обновлён и скопирован")
                    }
                )
            }
        case .cryptoBot:
            visRows.append(MTNativeRow(
                id: "pv.vis.cbot_p2p",
                kind: .disclosure(
                    title: "Статистика P2P Маркета @send",
                    label: "\(cfg.cryptoBotP2PDeals) сделок • \(String(format: "%.1f%%", cfg.cryptoBotP2PRating))",
                    icon: .system("checkmark.seal.fill"),
                    enabled: true
                )
            ))
            screen.tap["pv.vis.cbot_p2p"] = {
                mtPresentNativePrompt(
                    context: context,
                    from: weakController,
                    title: "Статистика P2P (@send)",
                    subtitle: "Формат: число сделок | процент рейтинга (например: 420 | 99.8):",
                    value: "\(cfg.cryptoBotP2PDeals) | \(String(format: "%.1f", cfg.cryptoBotP2PRating))",
                    placeholder: "348 | 99.8",
                    apply: { raw in
                        let parts = raw.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        let deals = Int(parts.first ?? "") ?? cfg.cryptoBotP2PDeals
                        let parsedRating = parts.count >= 2
                            ? Double(parts[1].replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "%", with: ""))
                            : nil
                        let rating: Double
                        if let parsedRating, parsedRating.isFinite {
                            rating = parsedRating
                        } else {
                            rating = cfg.cryptoBotP2PRating
                        }
                        MTMediaTokWave28Wallets.updateConfig { st in
                            st.cryptoBotP2PDeals = max(0, deals)
                            st.cryptoBotP2PRating = max(0.0, min(100.0, rating))
                        }
                        bump()
                    }
                )
            }
        case .xRocket:
            visRows.append(MTNativeRow(
                id: "pv.vis.xr_stats",
                kind: .disclosure(
                    title: "Статистика мульти-чеков @xrocket",
                    label: "\(cfg.xRocketMultiChequesCount) чеков • \(cfg.xRocketMultiChequesActivations) акт.",
                    icon: .system("sparkles"),
                    enabled: true
                )
            ))
            screen.tap["pv.vis.xr_stats"] = {
                mtPresentNativePrompt(
                    context: context,
                    from: weakController,
                    title: "Статистика мульти-чеков (@xrocket)",
                    subtitle: "Формат: число мульти-чеков | всего активаций (например: 85 | 2500):",
                    value: "\(cfg.xRocketMultiChequesCount) | \(cfg.xRocketMultiChequesActivations)",
                    placeholder: "64 | 1280",
                    apply: { raw in
                        let parts = raw.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        let cnt = Int(parts.first ?? "") ?? cfg.xRocketMultiChequesCount
                        let acts = parts.count >= 2 ? (Int(parts[1]) ?? cfg.xRocketMultiChequesActivations) : cfg.xRocketMultiChequesActivations
                        MTMediaTokWave28Wallets.updateConfig { st in
                            st.xRocketMultiChequesCount = max(0, cnt)
                            st.xRocketMultiChequesActivations = max(0, acts)
                        }
                        bump()
                    }
                )
            }
        }

        // Editable coin rows (tap any asset -> exact PromptController input)
        for asset in provider.supportedAssets {
            let qty = visMap[asset] ?? 0.0
            let fiat = rates.convert(amount: qty, asset: asset)
            let rowId = "pv.vis.coin.\(asset)"
            let title = "\(MTMediaTokWave28Wallets.formatCryptoAmount(qty, asset: asset)) \(asset)"
            let label = MTMediaTokWave28Wallets.formatFiatPair(usd: fiat.usd, rub: fiat.rub)
            visRows.append(MTNativeRow(id: rowId, kind: .disclosure(title: title, label: label, icon: nil, enabled: true)))
            screen.tap[rowId] = {
                mtPresentNativePrompt(
                    context: context,
                    from: weakController,
                    title: "Баланс \(asset) (\(provider.shortBrand))",
                    subtitle: "Введите точную сумму (поддерживаются дробные числа, 10k, 1m):",
                    value: MTMediaTokWave28Wallets.formatCryptoAmount(qty, asset: asset).replacingOccurrences(of: " ", with: ""),
                    placeholder: "10000",
                    apply: { entered in
                        guard let parsed = MTMediaTokWave28Wallets.parseFlexibleAmount(entered) else {
                            mtPresentNativeToast(context: context, from: weakController, text: "Введите корректное число")
                            return
                        }
                        MTMediaTokWave28Wallets.updateConfig { $0.setVisualBalance(parsed, asset: asset, provider: provider) }
                        bump()
                    }
                )
            }
        }

        // Quick Presets Action Row (especially required for Gram: 10 000 / 250 000 / 1 000 000 GRAM + presets for CryptoBot & xRocket)
        visRows.append(MTNativeRow(
            id: "pv.vis.presets",
            kind: .action(
                title: provider == .gram
                    ? "Быстрые пресеты Gram (10 000 / 250 000 / 1 000 000 GRAM)"
                    : "Быстрые пресеты визуал-портфеля \(provider.shortBrand)",
                destructive: false,
                enabled: true
            )
        ))
        screen.tap["pv.vis.presets"] = {
            var presetButtons: [(String, Bool, () -> Void)] = []
            switch provider {
            case .tonkeeper:
                presetButtons.append(("1 240.5 TON + 1 850 USDT", false, {
                    MTMediaTokWave28Wallets.updateConfig { st in
                        st.setVisualBalance(1_240.5, asset: "TON", provider: .tonkeeper)
                        st.setVisualBalance(1_850.0, asset: "USDT", provider: .tonkeeper)
                    }
                    bump()
                }))
                presetButtons.append(("10 000 TON + 25 000 USDT + 1M GRAM", false, {
                    MTMediaTokWave28Wallets.updateConfig { st in
                        st.setVisualBalance(10_000.0, asset: "TON", provider: .tonkeeper)
                        st.setVisualBalance(25_000.0, asset: "USDT", provider: .tonkeeper)
                        st.setVisualBalance(1_000_000.0, asset: "GRAM", provider: .tonkeeper)
                    }
                    bump()
                }))
            case .gram:
                for presetVal in [10_000.0, 250_000.0, 1_000_000.0, 5_000_000.0] {
                    let fmt = MTMediaTokWave28Wallets.formatCryptoAmount(presetVal, asset: "GRAM")
                    let f = rates.convert(amount: presetVal, asset: "GRAM")
                    presetButtons.append(("💎 \(fmt) GRAM (\(MTMediaTokWave28Wallets.formatFiatPair(usd: f.usd, rub: f.rub)))", false, {
                        MTMediaTokWave28Wallets.updateConfig { $0.setVisualBalance(presetVal, asset: "GRAM", provider: .gram) }
                        bump()
                        mtPresentNativeToast(context: context, from: weakController, text: "Установлено \(fmt) GRAM")
                    }))
                }
            case .cryptoBot:
                presetButtons.append(("🦋 $1 000 портфель (1 000 USDT)", false, {
                    MTMediaTokWave28Wallets.updateConfig { $0.setVisualBalance(1_000.0, asset: "USDT", provider: .cryptoBot) }
                    bump()
                }))
                presetButtons.append(("🦋 $10 000 портфель (10 000 USDT + 250 TON)", false, {
                    MTMediaTokWave28Wallets.updateConfig { st in
                        st.setVisualBalance(10_000.0, asset: "USDT", provider: .cryptoBot)
                        st.setVisualBalance(250.0, asset: "TON", provider: .cryptoBot)
                    }
                    bump()
                }))
                presetButtons.append(("🦋 Whale портфель (50 000 USDT + 0.5 BTC + 1M GRAM)", false, {
                    MTMediaTokWave28Wallets.updateConfig { st in
                        st.setVisualBalance(50_000.0, asset: "USDT", provider: .cryptoBot)
                        st.setVisualBalance(0.5, asset: "BTC", provider: .cryptoBot)
                        st.setVisualBalance(1_000_000.0, asset: "GRAM", provider: .cryptoBot)
                    }
                    bump()
                }))
            case .xRocket:
                presetButtons.append(("🚀 100 TON + 25 000 XROCK", false, {
                    MTMediaTokWave28Wallets.updateConfig { st in
                        st.setVisualBalance(100.0, asset: "TON", provider: .xRocket)
                        st.setVisualBalance(25_000.0, asset: "XROCK", provider: .xRocket)
                    }
                    bump()
                }))
                presetButtons.append(("🚀 1 500 TON + 5 000 USDT + 500 000 GRAM", false, {
                    MTMediaTokWave28Wallets.updateConfig { st in
                        st.setVisualBalance(1_500.0, asset: "TON", provider: .xRocket)
                        st.setVisualBalance(5_000.0, asset: "USDT", provider: .xRocket)
                        st.setVisualBalance(500_000.0, asset: "GRAM", provider: .xRocket)
                    }
                    bump()
                }))
            }
            presetButtons.append(("Обнулить визуал-балансы \(provider.shortBrand)", true, {
                MTMediaTokWave28Wallets.updateConfig { st in
                    for a in provider.supportedAssets {
                        st.setVisualBalance(0.0, asset: a, provider: provider)
                    }
                }
                bump()
            }))
            mtPresentNativeActionSheet(context: context, from: weakController, title: "Пресеты баланса \(provider.shortBrand)", buttons: presetButtons)
        }
        screen.sections.append(visRows)

        // ====================================================================
        // SECTION 2: 1:1 NATIVE VISUAL CHEQUE COMPOSER (Postbox StoreMessage)
        // ====================================================================
        let draftAsset = cfg.selectedChequeAsset(for: provider)
        let draftAmount = cfg.selectedChequeAmount(for: provider)
        let draftActs = max(1, cfg.chequeActivations)
        let draftTotal = draftAmount * Double(draftActs)
        let draftFiat = rates.convert(amount: draftTotal, asset: draftAsset)

        let actsLabel = draftActs == 1 ? "1/1 (персональный)" : "Мульти-чек 1/\(draftActs)"
        let noteSummary: String
        if !cfg.chequeComment.isEmpty && !cfg.chequePassword.isEmpty {
            noteSummary = "Коммент + Пароль 🔒"
        } else if !cfg.chequeComment.isEmpty {
            noteSummary = String(cfg.chequeComment.prefix(18))
        } else if !cfg.chequePassword.isEmpty {
            noteSummary = "Пароль 🔒"
        } else {
            noteSummary = "Без комментария"
        }

        let sendSectionHeader = (targetPeerId != context.account.peerId)
            ? "Быстрая отправка \(provider.shortBrand) → \(targetPeerTitle)"
            : "1:1 Визуал-чек в чат (плашка via @\(provider.botUsername))"
        let sendSectionRows: [MTNativeRow] = [
            MTNativeRow(id: "pv.chk.h", kind: .header(sendSectionHeader)),
            MTNativeRow(id: "pv.chk.peer", kind: .disclosure(title: "Чат / собеседник", label: targetPeerTitle, icon: .system("bubble.left.and.bubble.right.fill"), enabled: true)),
            MTNativeRow(id: "pv.chk.dir", kind: .disclosure(title: "Направление чека", label: cfg.chequeDirection.shortBadge, icon: .system("arrow.left.arrow.right.circle.fill"), enabled: true)),
            MTNativeRow(id: "pv.chk.asset", kind: .disclosure(title: "Валюта чека", label: draftAsset, icon: .system("bitcoinsign.circle.fill"), enabled: true)),
            MTNativeRow(
                id: "pv.chk.amt",
                kind: .disclosure(
                    title: "Сумма на 1 активацию",
                    label: "\(MTMediaTokWave28Wallets.formatCryptoAmount(draftAmount, asset: draftAsset)) \(draftAsset) (\(MTMediaTokWave28Wallets.formatFiatPair(usd: draftFiat.usd, rub: draftFiat.rub)))",
                    icon: .system("plus.forwardslash.minus"),
                    enabled: true
                )
            ),
            MTNativeRow(id: "pv.chk.acts", kind: .disclosure(title: "Число активаций", label: actsLabel, icon: .system("person.2.fill"), enabled: true)),
            MTNativeRow(id: "pv.chk.note", kind: .disclosure(title: "Комментарий и пароль чека", label: noteSummary, icon: .system("lock.doc.fill"), enabled: true)),
            MTNativeRow(
                id: "pv.chk.send",
                kind: .action(
                    title: "\(provider.emoji) Отправить Визуал-чек \(MTMediaTokWave28Wallets.formatCryptoAmount(draftTotal, asset: draftAsset)) \(draftAsset) (via @\(provider.botUsername))",
                    destructive: false,
                    enabled: true
                )
            )
        ]
        if targetPeerId != context.account.peerId {
            screen.sections.insert(sendSectionRows, at: 0)
        } else {
            screen.sections.append(sendSectionRows)
        }

        screen.tap["pv.chk.peer"] = {
            MTMediaTokWave28Wallets.presentRecentPeerPicker(context: context, from: weakController) { pid, _ in
                _ = targetPeerBox.swap(pid)
                refreshTargetPeer(pid)
            }
        }
        screen.tap["pv.chk.dir"] = {
            let btns: [(String, Bool, () -> Void)] = MTWalletChequeDirection.allCases.map { dir in
                let check = (cfg.chequeDirection == dir) ? "✓ " : ""
                return ("\(check)\(dir.displayTitle)", false, {
                    MTMediaTokWave28Wallets.updateConfig { $0.chequeDirection = dir }
                    bump()
                })
            }
            mtPresentNativeActionSheet(context: context, from: weakController, title: "Кто отправляет визуал-чек в чате?", buttons: btns)
        }
        screen.tap["pv.chk.asset"] = {
            let allChoices = provider.supportedAssets + ["GRAM", "USDT", "TON", "BTC", "ETH", "NOT", "XROCK", "TRX"].filter { !provider.supportedAssets.contains($0) }
            let btns: [(String, Bool, () -> Void)] = allChoices.map { sym in
                let p = rates.unitPrice(for: sym)
                let mark = (sym == draftAsset) ? "✓ " : ""
                return ("\(mark)\(sym) (~$\(MTMediaTokWave28Wallets.formatCryptoAmount(p.usd, asset: sym)))", false, {
                    MTMediaTokWave28Wallets.updateConfig { $0.chequeAssetByProvider[provider.rawValue] = sym }
                    bump()
                })
            }
            mtPresentNativeActionSheet(context: context, from: weakController, title: "Выберите монету чека", buttons: btns)
        }
        screen.tap["pv.chk.amt"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Сумма чека в \(draftAsset)",
                subtitle: "Введите сумму одной активации чека:",
                value: MTMediaTokWave28Wallets.formatCryptoAmount(draftAmount, asset: draftAsset).replacingOccurrences(of: " ", with: ""),
                placeholder: "100",
                apply: { raw in
                    guard let val = MTMediaTokWave28Wallets.parseFlexibleAmount(raw), val > 0 else {
                        mtPresentNativeToast(context: context, from: weakController, text: "Сумма должна быть больше 0")
                        return
                    }
                    MTMediaTokWave28Wallets.updateConfig { $0.chequeAmountByProvider[provider.rawValue] = val }
                    bump()
                }
            )
        }
        screen.tap["pv.chk.acts"] = {
            var btns: [(String, Bool, () -> Void)] = [1, 5, 10, 25, 100].map { cnt in
                let lbl = cnt == 1 ? "1/1 (персональный чек)" : "Мульти-чек на \(cnt) активаций"
                return (lbl, false, {
                    MTMediaTokWave28Wallets.updateConfig { $0.chequeActivations = cnt }
                    bump()
                })
            }
            btns.append(("Ввести своё число активаций…", false, {
                mtPresentNativePrompt(
                    context: context,
                    from: weakController,
                    title: "Число активаций мульти-чека",
                    subtitle: "От 1 до 10 000 активаций:",
                    value: "\(draftActs)",
                    placeholder: "50",
                    apply: { raw in
                        if let n = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)), n >= 1 {
                            MTMediaTokWave28Wallets.updateConfig { $0.chequeActivations = min(10_000, n) }
                            bump()
                        }
                    }
                )
            }))
            mtPresentNativeActionSheet(context: context, from: weakController, title: "Активации чека", buttons: btns)
        }
        screen.tap["pv.chk.note"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Комментарий и пароль чека",
                subtitle: "Формат: комментарий | пароль (пароль необязателен, например: За дизайн! | secret777):",
                value: cfg.chequePassword.isEmpty ? cfg.chequeComment : "\(cfg.chequeComment) | \(cfg.chequePassword)",
                placeholder: "Подарок от души!",
                apply: { raw in
                    let parts = raw.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map {
                        $0.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    MTMediaTokWave28Wallets.updateConfig { st in
                        st.chequeComment = parts.first ?? ""
                        st.chequePassword = parts.count >= 2 ? parts[1] : ""
                    }
                    bump()
                }
            )
        }
        screen.tap["pv.chk.send"] = {
            MTMediaTokWave28Wallets.sendVisualChequeToPeer(
                context: context,
                targetPeerId: targetPeerId,
                provider: provider,
                direction: cfg.chequeDirection,
                asset: draftAsset,
                amount: draftAmount,
                activations: draftActs,
                comment: cfg.chequeComment,
                password: cfg.chequePassword,
                from: weakController,
                completion: { _ in
                    bump()
                }
            )
        }

        // ====================================================================
        // SECTION 3: REAL ON-CHAIN TON + GRAM + USDT & BIO TRANSFER
        // ====================================================================
        let effectiveRecipientAddr = detectedBioAddr ?? (cfg.manualRecipientTonAddress.isEmpty ? nil : cfg.manualRecipientTonAddress)
        var realChainRows: [MTNativeRow] = [
            MTNativeRow(id: "pv.rc.h", kind: .header("Режим «РИЛ» — On-Chain TON + GRAM + Перевод по адресу")),
            MTNativeRow(
                id: "pv.rc.myaddr",
                kind: .disclosure(
                    title: cfg.realBoundTonAddress.isEmpty ? "Привязать свой TON/Gram адрес" : "Мой On-Chain: \(cfg.realBoundTonAddress.prefix(7))…\(cfg.realBoundTonAddress.suffix(5))",
                    label: "TonAPI v2",
                    icon: .system("globe"),
                    enabled: true
                )
            )
        ]
        if let snap = cfg.lastOnChainSnapshot {
            let tVal = rates.convert(amount: snap.tonBalance, asset: "TON")
            let gVal = rates.convert(amount: snap.gramBalance, asset: "GRAM")
            let uVal = rates.convert(amount: snap.usdtBalance, asset: "USDT")
            let sumFiat = MTMediaTokWave28Wallets.formatFiatPair(usd: tVal.usd + gVal.usd + uVal.usd, rub: tVal.rub + gVal.rub + uVal.rub)
            realChainRows.append(MTNativeRow(
                id: "pv.rc.snap",
                kind: .info("Реальный On-Chain баланс:\n• TON: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.tonBalance, asset: "TON"))\n• GRAM: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.gramBalance, asset: "GRAM"))\n• USDT: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.usdtBalance, asset: "USDT"))\nИтого: \(sumFiat)")
            ))
        }
        realChainRows.append(MTNativeRow(
            id: "pv.rc.fetch",
            kind: .action(title: "Обновить Рил On-Chain баланс (TonAPI v2)", destructive: false, enabled: !cfg.realBoundTonAddress.isEmpty)
        ))

        let recipientLabel: String
        if let bio = detectedBioAddr {
            recipientLabel = "Из БИО: \(bio.prefix(6))…\(bio.suffix(4))"
        } else if !cfg.manualRecipientTonAddress.isEmpty {
            recipientLabel = "\(cfg.manualRecipientTonAddress.prefix(6))…\(cfg.manualRecipientTonAddress.suffix(4))"
        } else {
            recipientLabel = "Ввести UQ.../EQ..."
        }
        realChainRows.append(MTNativeRow(
            id: "pv.rc.toaddr",
            kind: .disclosure(title: "Адрес получателя для Рил-перевода", label: recipientLabel, icon: .system("qrcode"), enabled: true)
        ))
        realChainRows.append(MTNativeRow(
            id: "pv.rc.send_ton",
            kind: .action(title: "Рил перевод TON / GRAM по адресу (ton://transfer)", destructive: false, enabled: true)
        ))
        screen.sections.append(realChainRows)

        screen.tap["pv.rc.myaddr"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "Ваш реальный TON / Gram адрес",
                subtitle: "Введите публичный адрес UQ... или EQ... для живого запроса баланса TON, GRAM и USDT через TonAPI v2:",
                value: cfg.realBoundTonAddress,
                placeholder: "UQ...",
                characterLimit: 96,
                apply: { raw in
                    let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    MTMediaTokWave28Wallets.updateConfig { $0.realBoundTonAddress = clean }
                    bump()
                    guard !clean.isEmpty else { return }
                    MTMediaTokWave28Wallets.fetchRealOnChainBalances(address: clean) { res in
                        bump()
                        if case let .failure(err) = res {
                            mtPresentNativeAlert(context: context, from: weakController, title: "Ошибка TonAPI v2", text: err.localizedDescription)
                        } else {
                            mtPresentNativeToast(context: context, from: weakController, text: "Реальный On-Chain баланс обновлён!")
                        }
                    }
                }
            )
        }
        screen.tap["pv.rc.fetch"] = {
            MTMediaTokWave28Wallets.fetchRealOnChainBalances(address: cfg.realBoundTonAddress) { res in
                bump()
                switch res {
                case let .success(snap):
                    mtPresentNativeToast(context: context, from: weakController, text: "TON: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.tonBalance, asset: "TON")) • GRAM: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.gramBalance, asset: "GRAM"))")
                case let .failure(err):
                    mtPresentNativeAlert(context: context, from: weakController, title: "Ошибка TonAPI v2", text: err.localizedDescription)
                }
            }
        }
        screen.tap["pv.rc.toaddr"] = {
            mtPresentNativePrompt(
                context: context,
                from: weakController,
                title: "TON / Gram адрес получателя",
                subtitle: detectedBioAddr.map { "В БИО профиля автоматически найден адрес \($0). Можете оставить его или указать другой:" }
                    ?? "Введите адрес UQ... или EQ... получателя:",
                value: effectiveRecipientAddr ?? "",
                placeholder: "UQ...",
                characterLimit: 96,
                apply: { raw in
                    MTMediaTokWave28Wallets.updateConfig { $0.manualRecipientTonAddress = raw.trimmingCharacters(in: .whitespacesAndNewlines) }
                    bump()
                }
            )
        }
        screen.tap["pv.rc.send_ton"] = {
            let launchPickerForAddr: (String) -> Void = { addr in
                let tonAmt = (draftAsset == "TON") ? draftAmount : 1.0
                let gramAmt = (draftAsset == "GRAM") ? draftAmount : 5000.0
                mtPresentNativeActionSheet(
                    context: context,
                    from: weakController,
                    title: "Рил перевод на \(addr.prefix(8))…\(addr.suffix(6))",
                    buttons: [
                        ("Отправить \(MTMediaTokWave28Wallets.formatCryptoAmount(tonAmt, asset: "TON")) TON (Tonkeeper)", false, {
                            if !MTMediaTokWave28Wallets.openRealTonOrGramTransfer(recipientAddress: addr, asset: "TON", amount: tonAmt, comment: cfg.chequeComment) {
                                mtPresentNativeToast(context: context, from: weakController, text: "Некорректная или слишком большая сумма для перевода")
                            }
                        }),
                        ("Отправить \(MTMediaTokWave28Wallets.formatCryptoAmount(gramAmt, asset: "GRAM")) GRAM Jetton (Tonkeeper)", false, {
                            if !MTMediaTokWave28Wallets.openRealTonOrGramTransfer(recipientAddress: addr, asset: "GRAM", amount: gramAmt, comment: cfg.chequeComment) {
                                mtPresentNativeToast(context: context, from: weakController, text: "Некорректная или слишком большая сумма для перевода")
                            }
                        }),
                        ("Открыть кошелёк с пустой суммой", false, {
                            if !MTMediaTokWave28Wallets.openRealTonOrGramTransfer(recipientAddress: addr, asset: "TON", amount: 0, comment: cfg.chequeComment) {
                                mtPresentNativeToast(context: context, from: weakController, text: "Не удалось открыть ссылку кошелька")
                            }
                        })
                    ]
                )
            }

            if let addr = effectiveRecipientAddr, !addr.isEmpty {
                launchPickerForAddr(addr)
            } else {
                mtPresentNativePrompt(
                    context: context,
                    from: weakController,
                    title: "Адрес для Рил-перевода",
                    subtitle: "У собеседника в БИО не указан TON-кошелёк. Введите адрес UQ... или EQ...:",
                    value: UIPasteboard.general.string.flatMap { MTMediaTokWave28Wallets.extractTonWalletAddress(from: $0) } ?? "",
                    placeholder: "UQ...",
                    characterLimit: 96,
                    apply: { entered in
                        let clean = entered.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        MTMediaTokWave28Wallets.updateConfig { $0.manualRecipientTonAddress = clean }
                        bump()
                        launchPickerForAddr(clean)
                    }
                )
            }
        }

        // ====================================================================
        // SECTION 4: REAL CUSTODIAL API (@send Crypto Pay / @xrocket Rocket Pay) + KEYLESS BOT ACTIONS
        // ====================================================================
        var realApiRows: [MTNativeRow] = [
            MTNativeRow(id: "pv.api.h", kind: .header("Режим «РИЛ» — Официальный бот @\(provider.botUsername) и Pay API"))
        ]

        if provider == .cryptoBot {
            let hasToken = (MTMediaTokWave28Wallets.cryptoPayApiToken != nil)
            realApiRows.append(MTNativeRow(
                id: "pv.api.cbot_tok",
                kind: .disclosure(
                    title: "Crypto-Pay-API-Token",
                    label: MTMediaTokWave28Wallets.maskedTokenSummary(MTMediaTokWave28Wallets.cryptoPayApiToken),
                    icon: .system("key.fill"),
                    enabled: true
                )
            ))
            if !cfg.realCryptoBotBalances.isEmpty {
                let realFiat = rates.sumPortfolio(cfg.realCryptoBotBalances)
                let nonZero = cfg.realCryptoBotBalances
                    .filter { $0.value > 0 }
                    .sorted { $0.key < $1.key }
                    .map { "\(MTMediaTokWave28Wallets.formatCryptoAmount($0.value, asset: $0.key)) \($0.key)" }
                    .joined(separator: " • ")
                let text = nonZero.isEmpty
                    ? "Кастодиальный баланс Crypto Pay: 0.00 USDT"
                    : "Рил баланс Crypto Pay (\(MTMediaTokWave28Wallets.formatFiatPair(usd: realFiat.usd, rub: realFiat.rub))):\n\(nonZero)"
                realApiRows.append(MTNativeRow(id: "pv.api.cbot_bal", kind: .info(text)))
            }
            realApiRows.append(MTNativeRow(
                id: "pv.api.cbot_fetch",
                kind: .action(title: "Обновить Рил-баланс по API (@send getBalance)", destructive: false, enabled: hasToken)
            ))
            realApiRows.append(MTNativeRow(
                id: "pv.api.cbot_mkcheck",
                kind: .action(
                    title: "Создать РИЛ чек \(MTMediaTokWave28Wallets.formatCryptoAmount(draftAmount, asset: draftAsset)) \(draftAsset) по API и отправить в чат",
                    destructive: false,
                    enabled: hasToken
                )
            ))

            screen.tap["pv.api.cbot_tok"] = {
                mtPresentNativePrompt(
                    context: context,
                    from: weakController,
                    title: "Crypto-Pay-API-Token (@send)",
                    subtitle: "Откройте @send -> Crypto Pay -> Create App и вставьте API-токен (хранится в iOS Keychain; пустая строка — удалить):",
                    value: MTMediaTokWave28Wallets.cryptoPayApiToken ?? "",
                    placeholder: "123456:AA...",
                    characterLimit: 256,
                    apply: { entered in
                        MTMediaTokWave28Wallets.cryptoPayApiToken = entered
                        bump()
                        if !entered.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            MTMediaTokWave28Wallets.fetchRealCryptoBotBalances { res in
                                bump()
                                switch res {
                                case .success:
                                    mtPresentNativeToast(context: context, from: weakController, text: "Токен сохранён в Keychain, Рил-баланс @send загружен!")
                                case let .failure(err):
                                    mtPresentNativeAlert(context: context, from: weakController, title: "Crypto Pay API", text: err.localizedDescription)
                                }
                            }
                        } else {
                            mtPresentNativeToast(context: context, from: weakController, text: "Crypto-Pay-API-Token удалён из Keychain")
                        }
                    }
                )
            }
            screen.tap["pv.api.cbot_fetch"] = {
                MTMediaTokWave28Wallets.fetchRealCryptoBotBalances { res in
                    bump()
                    switch res {
                    case .success:
                        mtPresentNativeToast(context: context, from: weakController, text: "Реальный баланс @send обновлён по API")
                    case let .failure(err):
                        mtPresentNativeAlert(context: context, from: weakController, title: "Ошибка Crypto Pay API", text: err.localizedDescription)
                    }
                }
            }
            screen.tap["pv.api.cbot_mkcheck"] = {
                MTMediaTokWave28Wallets.createRealCryptoBotChequeAndSend(
                    context: context,
                    targetPeerId: targetPeerId,
                    asset: draftAsset,
                    amount: draftAmount,
                    comment: cfg.chequeComment,
                    from: weakController
                ) { res in
                    bump()
                    if case let .failure(err) = res {
                        mtPresentNativeAlert(context: context, from: weakController, title: "Ошибка createCheck (@send)", text: err.localizedDescription)
                    }
                }
            }
        } else if provider == .xRocket {
            let hasKey = (MTMediaTokWave28Wallets.xRocketPayApiKey != nil)
            realApiRows.append(MTNativeRow(
                id: "pv.api.xr_key",
                kind: .disclosure(
                    title: "Rocket-Pay-Key",
                    label: MTMediaTokWave28Wallets.maskedTokenSummary(MTMediaTokWave28Wallets.xRocketPayApiKey),
                    icon: .system("key.fill"),
                    enabled: true
                )
            ))
            if !cfg.realXRocketBalances.isEmpty || !cfg.realXRocketAppName.isEmpty {
                let realFiat = rates.sumPortfolio(cfg.realXRocketBalances)
                let nonZero = cfg.realXRocketBalances
                    .filter { $0.value > 0 }
                    .sorted { $0.key < $1.key }
                    .map { "\(MTMediaTokWave28Wallets.formatCryptoAmount($0.value, asset: $0.key)) \($0.key)" }
                    .joined(separator: " • ")
                let appHeader = cfg.realXRocketAppName.isEmpty ? "Rocket Pay" : cfg.realXRocketAppName
                let text = nonZero.isEmpty
                    ? "Рил приложение \(appHeader): активных балансов 0"
                    : "Рил баланс \(appHeader) (\(MTMediaTokWave28Wallets.formatFiatPair(usd: realFiat.usd, rub: realFiat.rub))):\n\(nonZero)"
                realApiRows.append(MTNativeRow(id: "pv.api.xr_bal", kind: .info(text)))
            }
            realApiRows.append(MTNativeRow(
                id: "pv.api.xr_fetch",
                kind: .action(title: "Обновить Рил-баланс по API (@xrocket app/info)", destructive: false, enabled: hasKey)
            ))
            realApiRows.append(MTNativeRow(
                id: "pv.api.xr_mkcheck",
                kind: .action(
                    title: "Создать РИЛ чек \(MTMediaTokWave28Wallets.formatCryptoAmount(draftTotal, asset: draftAsset)) \(draftAsset) по API и отправить в чат",
                    destructive: false,
                    enabled: hasKey
                )
            ))

            screen.tap["pv.api.xr_key"] = {
                mtPresentNativePrompt(
                    context: context,
                    from: weakController,
                    title: "Rocket-Pay-Key (@xrocket)",
                    subtitle: "Откройте @xrocket -> Rocket Pay -> Create App и вставьте ключ (хранится в iOS Keychain; пустая строка — удалить):",
                    value: MTMediaTokWave28Wallets.xRocketPayApiKey ?? "",
                    placeholder: " Rocket-Pay-Key...",
                    characterLimit: 256,
                    apply: { entered in
                        MTMediaTokWave28Wallets.xRocketPayApiKey = entered
                        bump()
                        if !entered.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            MTMediaTokWave28Wallets.fetchRealXRocketBalances { res in
                                bump()
                                switch res {
                                case .success:
                                    mtPresentNativeToast(context: context, from: weakController, text: "Ключ сохранён в Keychain, Рил-баланс @xrocket загружен!")
                                case let .failure(err):
                                    mtPresentNativeAlert(context: context, from: weakController, title: "xRocket Pay API", text: err.localizedDescription)
                                }
                            }
                        } else {
                            mtPresentNativeToast(context: context, from: weakController, text: "Rocket-Pay-Key удалён из Keychain")
                        }
                    }
                )
            }
            screen.tap["pv.api.xr_fetch"] = {
                MTMediaTokWave28Wallets.fetchRealXRocketBalances { res in
                    bump()
                    switch res {
                    case .success:
                        mtPresentNativeToast(context: context, from: weakController, text: "Реальный баланс @xrocket обновлён по API")
                    case let .failure(err):
                        mtPresentNativeAlert(context: context, from: weakController, title: "Ошибка xRocket Pay API", text: err.localizedDescription)
                    }
                }
            }
            screen.tap["pv.api.xr_mkcheck"] = {
                MTMediaTokWave28Wallets.createRealXRocketChequeAndSend(
                    context: context,
                    targetPeerId: targetPeerId,
                    asset: draftAsset,
                    amountPerUser: draftAmount,
                    activations: draftActs,
                    comment: cfg.chequeComment,
                    password: cfg.chequePassword,
                    from: weakController
                ) { res in
                    bump()
                    if case let .failure(err) = res {
                        mtPresentNativeAlert(context: context, from: weakController, title: "Ошибка multi-cheque (@xrocket)", text: err.localizedDescription)
                    }
                }
            }
        }

        // Keyless 1-Tap Official Bot Quick Actions (works immediately with 0 API keys!)
        realApiRows.append(MTNativeRow(
            id: "pv.api.openbot",
            kind: .disclosure(
                title: "Открыть официальный бот @\(provider.botUsername)",
                label: "Без API-ключа",
                icon: .system("arrow.up.right.circle.fill"),
                enabled: true
            )
        ))
        realApiRows.append(MTNativeRow(
            id: "pv.api.inlinecmd",
            kind: .disclosure(
                title: "Инлайн-чек @\(provider.botUsername) \(MTMediaTokWave28Wallets.formatCryptoAmount(draftAmount, asset: draftAsset)) \(draftAsset) в чат",
                label: "Буфер + Чат",
                icon: .system("doc.on.clipboard.fill"),
                enabled: true
            )
        ))
        screen.sections.append(realApiRows)

        screen.tap["pv.api.openbot"] = {
            MTMediaTokWave28Wallets.openOfficialBotChat(context: context, provider: provider, from: weakController)
        }
        screen.tap["pv.api.inlinecmd"] = {
            MTMediaTokWave28Wallets.copyInlineCommandAndOpenChat(
                context: context,
                targetPeerId: targetPeerId,
                provider: provider,
                amount: draftAmount,
                asset: draftAsset,
                from: weakController
            )
        }

        // ====================================================================
        // SECTION 5: PROVIDER OPERATION HISTORY
        // ====================================================================
        let provHistory = cfg.history.filter { $0.provider == provider }
        var histRows: [MTNativeRow] = [
            MTNativeRow(id: "pv.hist.h", kind: .header("История операций \(provider.shortBrand) (\(provHistory.count))"))
        ]
        if provHistory.isEmpty {
            histRows.append(MTNativeRow(id: "pv.hist.emp", kind: .info("Здесь отображаются все отправленные и полученные визуал-чеки и рил-чеки \(provider.shortBrand) с датой и суммой.")))
        } else {
            let df = DateFormatter()
            df.dateFormat = "dd.MM HH:mm"
            for item in provHistory.prefix(10) {
                let rId = "pv.hist.\(item.id)"
                let sign = item.direction == .incomingFromPeer ? "+" : "-"
                let mode = item.isRealMode ? "РИЛ" : "ВИЗУАЛ"
                let dt = df.string(from: Date(timeIntervalSince1970: TimeInterval(item.timestamp)))
                histRows.append(MTNativeRow(
                    id: rId,
                    kind: .disclosure(
                        title: "\(sign)\(MTMediaTokWave28Wallets.formatCryptoAmount(item.amount, asset: item.asset)) \(item.asset) → \(item.peerTitle)",
                        label: "\(mode) • \(dt)",
                        icon: MTNativeIcon(item.provider.brandBadgeIcon(size: 29.0)),
                        enabled: true
                    )
                ))
                screen.tap[rId] = {
                    UIPasteboard.general.string = item.chequeCode
                    mtPresentNativeToast(context: context, from: weakController, text: "Скопировано: \(item.chequeCode)")
                }
            }
        }
        screen.sections.append(histRows)

        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}


// MARK: - Native 1:1 Tonkeeper Dark / AMOLED Screen (Display Host + UIKit UIViewController)

private struct MTTonkeeperPalette {
    let background: UIColor
    let card: UIColor
    let pill: UIColor
    let separator: UIColor
    let primaryText: UIColor
    let secondaryText: UIColor
    let accent: UIColor
    let positive: UIColor
    let destructive: UIColor

    static let dark = MTTonkeeperPalette(
        background: UIColor(red: 0.063, green: 0.086, blue: 0.122, alpha: 1.0),   // #10161F
        card: UIColor(red: 0.114, green: 0.149, blue: 0.200, alpha: 1.0),         // #1D2633
        pill: UIColor(red: 0.133, green: 0.173, blue: 0.227, alpha: 1.0),         // #222C3A
        separator: UIColor(white: 1.0, alpha: 0.07),
        primaryText: .white,
        secondaryText: UIColor(red: 0.537, green: 0.580, blue: 0.639, alpha: 1.0), // #8994A3
        accent: UIColor(red: 0.271, green: 0.682, blue: 0.961, alpha: 1.0),       // #45AEF5
        positive: UIColor(red: 0.224, green: 0.800, blue: 0.514, alpha: 1.0),     // #39CC83
        destructive: UIColor(red: 1.000, green: 0.349, blue: 0.369, alpha: 1.0)
    )

    static let amoled = MTTonkeeperPalette(
        background: .black,                                                        // #000000
        card: UIColor(red: 0.086, green: 0.106, blue: 0.133, alpha: 1.0),         // #161B22
        pill: UIColor(red: 0.110, green: 0.129, blue: 0.157, alpha: 1.0),         // #1C2128
        separator: UIColor(white: 1.0, alpha: 0.08),
        primaryText: .white,
        secondaryText: UIColor(red: 0.545, green: 0.580, blue: 0.620, alpha: 1.0),
        accent: UIColor(red: 0.271, green: 0.682, blue: 0.961, alpha: 1.0),       // #45AEF5
        positive: UIColor(red: 0.224, green: 0.800, blue: 0.514, alpha: 1.0),
        destructive: UIColor(red: 1.000, green: 0.349, blue: 0.369, alpha: 1.0)
    )
}

private final class MTTonkeeperHostController: ViewController {
    private let context: AccountContext
    private let initialPeerId: PeerId?
    private var contentController: MTTonkeeperViewController?

    init(context: AccountContext, initialPeerId: PeerId?) {
        self.context = context
        self.initialPeerId = initialPeerId
        super.init(navigationBarPresentationData: nil)
        self.statusBar.statusBarStyle = .White
        self.navigationPresentation = .default
    }

    required init(coder aDecoder: NSCoder) {
        preconditionFailure("init(coder:) has not been implemented")
    }

    override func loadDisplayNode() {
        let rootNode = ASDisplayNode()
        rootNode.backgroundColor = MTTonkeeperPalette.dark.background
        self.displayNode = rootNode

        let tkVC = MTTonkeeperViewController(
            context: self.context,
            initialPeerId: self.initialPeerId,
            hostController: self,
            onClose: { [weak self] in
                guard let self else { return }
                if let nav = self.navigationController as? NavigationController {
                    let _ = nav.popViewController(animated: true)
                } else {
                    self.dismiss()
                }
            }
        )
        self.contentController = tkVC
        self.addChild(tkVC)
        rootNode.view.addSubview(tkVC.view)
        tkVC.didMove(toParent: self)
        self.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let bounds = CGRect(origin: .zero, size: layout.size)
        if let tkVC = self.contentController {
            tkVC.view.frame = bounds
            let topInset = layout.statusBarHeight ?? layout.safeInsets.top
            let bottomInset = layout.intrinsicInsets.bottom
            tkVC.updateExternalSafeInsets(top: topInset, bottom: bottomInset)
        }
    }
}

public final class MTTonkeeperViewController: UIViewController {
    private let context: AccountContext?
    private let targetPeerId: PeerId?
    private weak var hostController: ViewController?
    private let onClose: (() -> Void)?

    private var showRubHero: Bool = false
    private var detectedPeerBioAddress: String?
    private var externalTopInset: CGFloat = 0.0
    private var externalBottomInset: CGFloat = 0.0

    // Header views
    private let headerBar = UIView()
    private let backButton = UIButton(type: .system)
    private let walletPillButton = UIButton(type: .custom)
    private let walletPillIconView = UIImageView()
    private let walletPillTitleLabel = UILabel()
    private let walletPillChevron = UIImageView()
    private let settingsButton = UIButton(type: .system)
    private var headerTopConstraint: NSLayoutConstraint?

    // Scroll content
    private let scrollView = UIScrollView()
    private let refreshControl = UIRefreshControl()
    private let contentStack = UIStackView()

    // Hero section
    private let heroContainer = UIView()
    private let heroBalanceButton = UIButton(type: .custom)
    private let heroSubLabel = UILabel()
    private let liveDotView = UIView()
    private let addressPillButton = UIButton(type: .custom)
    private let addressLabel = UILabel()
    private let addressCopyIcon = UIImageView()

    // 4 Action buttons row
    private let actionsRow = UIStackView()
    private var actionButtonControls: [UIButton] = []
    private var actionCaptionLabels: [UILabel] = []

    // Cards
    private let assetsHeaderLabel = UILabel()
    private let assetsCardView = UIView()
    private let assetsStack = UIStackView()

    private let moneyTabHeaderLabel = UILabel()
    private let moneyTabCardView = UIButton(type: .custom)
    private let moneyTabIconView = UIImageView()
    private let moneyTabTitleLabel = UILabel()
    private let moneyTabValueLabel = UILabel()
    private let moneyTabChevronView = UIImageView()

    private let historyHeaderLabel = UILabel()
    private let historyCardView = UIView()
    private let historyStack = UIStackView()

    // In-place native QR overlay sheet
    private var qrOverlay: MTTonkeeperQROverlayView?

    private var palette: MTTonkeeperPalette {
        return MTMediaTokWave28Wallets.loadConfig().tonkeeperAmoledTheme ? .amoled : .dark
    }

    public init(
        context: AccountContext? = nil,
        initialPeerId: PeerId? = nil,
        hostController: ViewController? = nil,
        onClose: (() -> Void)? = nil
    ) {
        self.context = context
        self.targetPeerId = initialPeerId ?? context?.account.peerId
        self.hostController = hostController
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    func updateExternalSafeInsets(top: CGFloat, bottom: CGFloat) {
        self.externalTopInset = top
        self.externalBottomInset = bottom
        self.headerTopConstraint?.constant = max(top, self.view.safeAreaInsets.top) + 6.0
        self.scrollView.contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: max(bottom, self.view.safeAreaInsets.bottom) + 28.0, right: 0.0)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        self.buildHierarchy()
        self.reloadUI()

        MTMediaTokWave28Wallets.refreshSpotRatesIfNeeded(force: false) { [weak self] _ in
            self?.reloadUI()
        }

        let cfg = MTMediaTokWave28Wallets.loadConfig()
        if cfg.tonkeeperUseRealApi && !cfg.realBoundTonAddress.isEmpty {
            MTMediaTokWave28Wallets.fetchRealOnChainBalances(address: cfg.realBoundTonAddress) { [weak self] _ in
                self?.reloadUI()
            }
        }

        if let context = self.context, let peerId = self.targetPeerId, peerId != context.account.peerId {
            MTMediaTokWave28Wallets.inspectPeerBioTonAddress(context: context, peerId: peerId) { [weak self] bioAddr, _ in
                self?.detectedPeerBioAddress = bioAddr
            }
        }
    }

    public override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        let top = max(self.externalTopInset, self.view.safeAreaInsets.top)
        self.headerTopConstraint?.constant = top + 6.0
        let bottom = max(self.externalBottomInset, self.view.safeAreaInsets.bottom)
        self.scrollView.contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottom + 28.0, right: 0.0)
    }

    private static func roundedBoldFont(size: CGFloat) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: .bold)
        if let desc = base.fontDescriptor.withDesign(.rounded) {
            return UIFont(descriptor: desc, size: size)
        }
        return base
    }

    // MARK: - View Construction

    private func buildHierarchy() {
        self.view.backgroundColor = self.palette.background

        // 1. Pinned Top Bar
        self.headerBar.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(self.headerBar)

        let topConstraint = self.headerBar.topAnchor.constraint(equalTo: self.view.topAnchor, constant: max(self.externalTopInset, 44.0) + 6.0)
        self.headerTopConstraint = topConstraint

        // Back circle button
        self.backButton.translatesAutoresizingMaskIntoConstraints = false
        self.backButton.setImage(UIImage(systemName: "chevron.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16.0, weight: .semibold)), for: .normal)
        self.backButton.layer.cornerRadius = 18.0
        self.backButton.addTarget(self, action: #selector(self.backTapped), for: .touchUpInside)
        self.headerBar.addSubview(self.backButton)

        // Center Wallet Selector Pill (tap + long press)
        self.walletPillButton.translatesAutoresizingMaskIntoConstraints = false
        self.walletPillButton.layer.cornerRadius = 18.0
        self.walletPillButton.addTarget(self, action: #selector(self.walletPillTapped), for: .touchUpInside)
        let pillLongPress = UILongPressGestureRecognizer(target: self, action: #selector(self.walletPillLongPressed(_:)))
        pillLongPress.minimumPressDuration = 0.4
        self.walletPillButton.addGestureRecognizer(pillLongPress)
        self.headerBar.addSubview(self.walletPillButton)

        let pillStack = UIStackView()
        pillStack.axis = .horizontal
        pillStack.alignment = .center
        pillStack.spacing = 7.0
        pillStack.isUserInteractionEnabled = false
        pillStack.translatesAutoresizingMaskIntoConstraints = false
        self.walletPillButton.addSubview(pillStack)

        self.walletPillIconView.translatesAutoresizingMaskIntoConstraints = false
        self.walletPillIconView.contentMode = .scaleAspectFit
        self.walletPillIconView.image = MTWalletProviderKind.tonkeeper.brandBadgeIcon(size: 20.0, squircle: true)

        self.walletPillTitleLabel.font = UIFont.systemFont(ofSize: 15.0, weight: .semibold)
        self.walletPillTitleLabel.lineBreakMode = .byTruncatingTail

        self.walletPillChevron.translatesAutoresizingMaskIntoConstraints = false
        self.walletPillChevron.contentMode = .scaleAspectFit
        self.walletPillChevron.image = UIImage(systemName: "chevron.down", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11.0, weight: .bold))

        pillStack.addArrangedSubview(self.walletPillIconView)
        pillStack.addArrangedSubview(self.walletPillTitleLabel)
        pillStack.addArrangedSubview(self.walletPillChevron)

        // Right Settings gear button
        self.settingsButton.translatesAutoresizingMaskIntoConstraints = false
        self.settingsButton.setImage(UIImage(systemName: "gearshape.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16.0, weight: .semibold)), for: .normal)
        self.settingsButton.layer.cornerRadius = 18.0
        self.settingsButton.addTarget(self, action: #selector(self.settingsTapped), for: .touchUpInside)
        self.headerBar.addSubview(self.settingsButton)

        // 2. ScrollView + Pull-to-refresh
        self.scrollView.translatesAutoresizingMaskIntoConstraints = false
        self.scrollView.alwaysBounceVertical = true
        self.scrollView.showsVerticalScrollIndicator = false
        self.refreshControl.tintColor = self.palette.accent
        self.refreshControl.addTarget(self, action: #selector(self.handlePullToRefresh), for: .valueChanged)
        self.scrollView.refreshControl = self.refreshControl
        self.view.addSubview(self.scrollView)

        self.contentStack.axis = .vertical
        self.contentStack.alignment = .fill
        self.contentStack.spacing = 16.0
        self.contentStack.translatesAutoresizingMaskIntoConstraints = false
        self.scrollView.addSubview(self.contentStack)

        // 3. Hero Balance Block
        self.heroContainer.translatesAutoresizingMaskIntoConstraints = false
        self.contentStack.addArrangedSubview(self.heroContainer)

        self.heroBalanceButton.translatesAutoresizingMaskIntoConstraints = false
        self.heroBalanceButton.titleLabel?.font = Self.roundedBoldFont(size: 36.0)
        self.heroBalanceButton.titleLabel?.adjustsFontSizeToFitWidth = true
        self.heroBalanceButton.titleLabel?.minimumScaleFactor = 0.65
        self.heroBalanceButton.addTarget(self, action: #selector(self.heroBalanceTapped), for: .touchUpInside)
        self.heroContainer.addSubview(self.heroBalanceButton)

        let subRow = UIStackView()
        subRow.axis = .horizontal
        subRow.alignment = .center
        subRow.spacing = 6.0
        subRow.translatesAutoresizingMaskIntoConstraints = false
        self.heroContainer.addSubview(subRow)

        self.liveDotView.translatesAutoresizingMaskIntoConstraints = false
        self.liveDotView.layer.cornerRadius = 3.5

        self.heroSubLabel.font = UIFont.systemFont(ofSize: 15.0, weight: .medium)
        self.heroSubLabel.textAlignment = .center

        subRow.addArrangedSubview(self.liveDotView)
        subRow.addArrangedSubview(self.heroSubLabel)

        // Copyable UQ... Address Pill
        self.addressPillButton.translatesAutoresizingMaskIntoConstraints = false
        self.addressPillButton.layer.cornerRadius = 14.0
        self.addressPillButton.addTarget(self, action: #selector(self.copyAddressTapped), for: .touchUpInside)
        let addrLongPress = UILongPressGestureRecognizer(target: self, action: #selector(self.editAddressLongPressed(_:)))
        addrLongPress.minimumPressDuration = 0.45
        self.addressPillButton.addGestureRecognizer(addrLongPress)
        self.heroContainer.addSubview(self.addressPillButton)

        let addrStack = UIStackView()
        addrStack.axis = .horizontal
        addrStack.alignment = .center
        addrStack.spacing = 6.0
        addrStack.isUserInteractionEnabled = false
        addrStack.translatesAutoresizingMaskIntoConstraints = false
        self.addressPillButton.addSubview(addrStack)

        self.addressLabel.font = UIFont.monospacedSystemFont(ofSize: 13.0, weight: .medium)
        self.addressCopyIcon.contentMode = .scaleAspectFit
        self.addressCopyIcon.image = UIImage(systemName: "doc.on.doc", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12.0, weight: .medium))

        addrStack.addArrangedSubview(self.addressLabel)
        addrStack.addArrangedSubview(self.addressCopyIcon)

        // 4. Four Circular Action Buttons (Отправить / Получить / Обмен / Чек / История)
        self.actionsRow.axis = .horizontal
        self.actionsRow.distribution = .fillEqually
        self.actionsRow.alignment = .top
        self.actionsRow.spacing = 8.0
        self.actionsRow.translatesAutoresizingMaskIntoConstraints = false
        self.contentStack.addArrangedSubview(self.actionsRow)

        let actionSpecs: [(title: String, symbol: String, tag: Int)] = [
            ("Отправить", "arrow.up", 0),
            ("Получить", "arrow.down", 1),
            ("Обмен", "arrow.triangle.2.circlepath", 2),
            ("Чек / История", "clock.arrow.circlepath", 3)
        ]
        for spec in actionSpecs {
            let itemStack = UIStackView()
            itemStack.axis = .vertical
            itemStack.alignment = .center
            itemStack.spacing = 8.0

            let circleBtn = UIButton(type: .system)
            circleBtn.translatesAutoresizingMaskIntoConstraints = false
            circleBtn.tag = spec.tag
            circleBtn.layer.cornerRadius = 27.0
            let symCfg = UIImage.SymbolConfiguration(pointSize: 21.0, weight: .semibold)
            circleBtn.setImage(UIImage(systemName: spec.symbol, withConfiguration: symCfg), for: .normal)
            circleBtn.addTarget(self, action: #selector(self.actionButtonTapped(_:)), for: .touchUpInside)

            NSLayoutConstraint.activate([
                circleBtn.widthAnchor.constraint(equalToConstant: 54.0),
                circleBtn.heightAnchor.constraint(equalToConstant: 54.0)
            ])

            let caption = UILabel()
            caption.text = spec.title
            caption.font = UIFont.systemFont(ofSize: 12.0, weight: .medium)
            caption.textAlignment = .center
            caption.numberOfLines = 1
            caption.adjustsFontSizeToFitWidth = true
            caption.minimumScaleFactor = 0.8

            itemStack.addArrangedSubview(circleBtn)
            itemStack.addArrangedSubview(caption)
            self.actionsRow.addArrangedSubview(itemStack)

            self.actionButtonControls.append(circleBtn)
            self.actionCaptionLabels.append(caption)
        }

        // 5. Assets Card (Toncoin, USD₮ (TON), Gram, Notcoin + TonAPI v2 Jettons)
        self.assetsHeaderLabel.font = UIFont.systemFont(ofSize: 13.0, weight: .semibold)
        self.assetsHeaderLabel.text = "АКТИВЫ"
        self.contentStack.addArrangedSubview(self.assetsHeaderLabel)
        self.contentStack.setCustomSpacing(8.0, after: self.assetsHeaderLabel)

        self.assetsCardView.layer.cornerRadius = 16.0
        self.assetsCardView.clipsToBounds = true
        self.assetsCardView.translatesAutoresizingMaskIntoConstraints = false
        self.contentStack.addArrangedSubview(self.assetsCardView)

        self.assetsStack.axis = .vertical
        self.assetsStack.alignment = .fill
        self.assetsStack.spacing = 0.0
        self.assetsStack.translatesAutoresizingMaskIntoConstraints = false
        self.assetsCardView.addSubview(self.assetsStack)

        // 6. Money Tab Provider Switcher Card
        self.moneyTabHeaderLabel.font = UIFont.systemFont(ofSize: 13.0, weight: .semibold)
        self.moneyTabHeaderLabel.text = "ВКЛАДКА «ДЕНЬГИ» В НАСТРОЙКАХ"
        self.contentStack.addArrangedSubview(self.moneyTabHeaderLabel)
        self.contentStack.setCustomSpacing(8.0, after: self.moneyTabHeaderLabel)

        self.moneyTabCardView.layer.cornerRadius = 16.0
        self.moneyTabCardView.translatesAutoresizingMaskIntoConstraints = false
        self.moneyTabCardView.addTarget(self, action: #selector(self.moneyTabSwitcherTapped), for: .touchUpInside)
        self.contentStack.addArrangedSubview(self.moneyTabCardView)

        self.moneyTabIconView.translatesAutoresizingMaskIntoConstraints = false
        self.moneyTabIconView.contentMode = .scaleAspectFit
        self.moneyTabIconView.isUserInteractionEnabled = false

        self.moneyTabTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        self.moneyTabTitleLabel.font = UIFont.systemFont(ofSize: 15.5, weight: .semibold)
        self.moneyTabTitleLabel.text = "Провайдер вкладки"
        self.moneyTabTitleLabel.isUserInteractionEnabled = false

        self.moneyTabValueLabel.translatesAutoresizingMaskIntoConstraints = false
        self.moneyTabValueLabel.font = UIFont.systemFont(ofSize: 14.0, weight: .medium)
        self.moneyTabValueLabel.textAlignment = .right
        self.moneyTabValueLabel.isUserInteractionEnabled = false

        self.moneyTabChevronView.translatesAutoresizingMaskIntoConstraints = false
        self.moneyTabChevronView.contentMode = .scaleAspectFit
        self.moneyTabChevronView.image = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13.0, weight: .semibold))
        self.moneyTabChevronView.isUserInteractionEnabled = false

        self.moneyTabCardView.addSubview(self.moneyTabIconView)
        self.moneyTabCardView.addSubview(self.moneyTabTitleLabel)
        self.moneyTabCardView.addSubview(self.moneyTabValueLabel)
        self.moneyTabCardView.addSubview(self.moneyTabChevronView)

        // 7. History Card (with colored vector brand icons, no text emojis)
        self.historyHeaderLabel.font = UIFont.systemFont(ofSize: 13.0, weight: .semibold)
        self.historyHeaderLabel.text = "ИСТОРИЯ ОПЕРАЦИЙ"
        self.contentStack.addArrangedSubview(self.historyHeaderLabel)
        self.contentStack.setCustomSpacing(8.0, after: self.historyHeaderLabel)

        self.historyCardView.layer.cornerRadius = 16.0
        self.historyCardView.clipsToBounds = true
        self.historyCardView.translatesAutoresizingMaskIntoConstraints = false
        self.contentStack.addArrangedSubview(self.historyCardView)

        self.historyStack.axis = .vertical
        self.historyStack.alignment = .fill
        self.historyStack.spacing = 0.0
        self.historyStack.translatesAutoresizingMaskIntoConstraints = false
        self.historyCardView.addSubview(self.historyStack)

        NSLayoutConstraint.activate([
            topConstraint,
            self.headerBar.leadingAnchor.constraint(equalTo: self.view.leadingAnchor, constant: 16.0),
            self.headerBar.trailingAnchor.constraint(equalTo: self.view.trailingAnchor, constant: -16.0),
            self.headerBar.heightAnchor.constraint(equalToConstant: 44.0),

            self.backButton.leadingAnchor.constraint(equalTo: self.headerBar.leadingAnchor),
            self.backButton.centerYAnchor.constraint(equalTo: self.headerBar.centerYAnchor),
            self.backButton.widthAnchor.constraint(equalToConstant: 36.0),
            self.backButton.heightAnchor.constraint(equalToConstant: 36.0),

            self.settingsButton.trailingAnchor.constraint(equalTo: self.headerBar.trailingAnchor),
            self.settingsButton.centerYAnchor.constraint(equalTo: self.headerBar.centerYAnchor),
            self.settingsButton.widthAnchor.constraint(equalToConstant: 36.0),
            self.settingsButton.heightAnchor.constraint(equalToConstant: 36.0),

            self.walletPillButton.centerXAnchor.constraint(equalTo: self.headerBar.centerXAnchor),
            self.walletPillButton.centerYAnchor.constraint(equalTo: self.headerBar.centerYAnchor),
            self.walletPillButton.heightAnchor.constraint(equalToConstant: 36.0),
            self.walletPillButton.leadingAnchor.constraint(greaterThanOrEqualTo: self.backButton.trailingAnchor, constant: 8.0),
            self.walletPillButton.trailingAnchor.constraint(lessThanOrEqualTo: self.settingsButton.leadingAnchor, constant: -8.0),

            pillStack.leadingAnchor.constraint(equalTo: self.walletPillButton.leadingAnchor, constant: 12.0),
            pillStack.trailingAnchor.constraint(equalTo: self.walletPillButton.trailingAnchor, constant: -12.0),
            pillStack.centerYAnchor.constraint(equalTo: self.walletPillButton.centerYAnchor),
            self.walletPillIconView.widthAnchor.constraint(equalToConstant: 20.0),
            self.walletPillIconView.heightAnchor.constraint(equalToConstant: 20.0),

            self.scrollView.topAnchor.constraint(equalTo: self.headerBar.bottomAnchor, constant: 4.0),
            self.scrollView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.scrollView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.scrollView.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),

            self.contentStack.topAnchor.constraint(equalTo: self.scrollView.contentLayoutGuide.topAnchor, constant: 12.0),
            self.contentStack.leadingAnchor.constraint(equalTo: self.scrollView.frameLayoutGuide.leadingAnchor, constant: 16.0),
            self.contentStack.trailingAnchor.constraint(equalTo: self.scrollView.frameLayoutGuide.trailingAnchor, constant: -16.0),
            self.contentStack.bottomAnchor.constraint(equalTo: self.scrollView.contentLayoutGuide.bottomAnchor, constant: -16.0),

            self.heroBalanceButton.topAnchor.constraint(equalTo: self.heroContainer.topAnchor, constant: 6.0),
            self.heroBalanceButton.centerXAnchor.constraint(equalTo: self.heroContainer.centerXAnchor),
            self.heroBalanceButton.leadingAnchor.constraint(greaterThanOrEqualTo: self.heroContainer.leadingAnchor, constant: 8.0),
            self.heroBalanceButton.trailingAnchor.constraint(lessThanOrEqualTo: self.heroContainer.trailingAnchor, constant: -8.0),

            subRow.topAnchor.constraint(equalTo: self.heroBalanceButton.bottomAnchor, constant: 2.0),
            subRow.centerXAnchor.constraint(equalTo: self.heroContainer.centerXAnchor),
            self.liveDotView.widthAnchor.constraint(equalToConstant: 7.0),
            self.liveDotView.heightAnchor.constraint(equalToConstant: 7.0),

            self.addressPillButton.topAnchor.constraint(equalTo: subRow.bottomAnchor, constant: 12.0),
            self.addressPillButton.centerXAnchor.constraint(equalTo: self.heroContainer.centerXAnchor),
            self.addressPillButton.heightAnchor.constraint(equalToConstant: 28.0),
            self.addressPillButton.bottomAnchor.constraint(equalTo: self.heroContainer.bottomAnchor, constant: -6.0),

            addrStack.leadingAnchor.constraint(equalTo: self.addressPillButton.leadingAnchor, constant: 12.0),
            addrStack.trailingAnchor.constraint(equalTo: self.addressPillButton.trailingAnchor, constant: -12.0),
            addrStack.centerYAnchor.constraint(equalTo: self.addressPillButton.centerYAnchor),

            self.assetsStack.topAnchor.constraint(equalTo: self.assetsCardView.topAnchor),
            self.assetsStack.leadingAnchor.constraint(equalTo: self.assetsCardView.leadingAnchor),
            self.assetsStack.trailingAnchor.constraint(equalTo: self.assetsCardView.trailingAnchor),
            self.assetsStack.bottomAnchor.constraint(equalTo: self.assetsCardView.bottomAnchor),

            self.moneyTabCardView.heightAnchor.constraint(equalToConstant: 56.0),
            self.moneyTabIconView.leadingAnchor.constraint(equalTo: self.moneyTabCardView.leadingAnchor, constant: 14.0),
            self.moneyTabIconView.centerYAnchor.constraint(equalTo: self.moneyTabCardView.centerYAnchor),
            self.moneyTabIconView.widthAnchor.constraint(equalToConstant: 30.0),
            self.moneyTabIconView.heightAnchor.constraint(equalToConstant: 30.0),

            self.moneyTabTitleLabel.leadingAnchor.constraint(equalTo: self.moneyTabIconView.trailingAnchor, constant: 12.0),
            self.moneyTabTitleLabel.centerYAnchor.constraint(equalTo: self.moneyTabCardView.centerYAnchor),

            self.moneyTabChevronView.trailingAnchor.constraint(equalTo: self.moneyTabCardView.trailingAnchor, constant: -14.0),
            self.moneyTabChevronView.centerYAnchor.constraint(equalTo: self.moneyTabCardView.centerYAnchor),
            self.moneyTabChevronView.widthAnchor.constraint(equalToConstant: 12.0),

            self.moneyTabValueLabel.trailingAnchor.constraint(equalTo: self.moneyTabChevronView.leadingAnchor, constant: -8.0),
            self.moneyTabValueLabel.leadingAnchor.constraint(greaterThanOrEqualTo: self.moneyTabTitleLabel.trailingAnchor, constant: 8.0),
            self.moneyTabValueLabel.centerYAnchor.constraint(equalTo: self.moneyTabCardView.centerYAnchor),

            self.historyStack.topAnchor.constraint(equalTo: self.historyCardView.topAnchor),
            self.historyStack.leadingAnchor.constraint(equalTo: self.historyCardView.leadingAnchor),
            self.historyStack.trailingAnchor.constraint(equalTo: self.historyCardView.trailingAnchor),
            self.historyStack.bottomAnchor.constraint(equalTo: self.historyCardView.bottomAnchor)
        ])
    }

    // MARK: - Data & Theme Binding

    public func reloadUI() {
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        let rates = MTMediaTokWave28Wallets.currentRates()
        let pal = self.palette
        let eff = MTMediaTokWave28Wallets.tonkeeperEffectiveBalances(config: cfg)
        let totals = rates.sumPortfolio(eff.balances)
        let tonQty = eff.balances["TON"] ?? 0.0

        // Theme colors
        self.view.backgroundColor = pal.background
        self.backButton.backgroundColor = pal.card
        self.backButton.tintColor = pal.primaryText
        self.settingsButton.backgroundColor = pal.card
        self.settingsButton.tintColor = pal.primaryText

        self.walletPillButton.backgroundColor = pal.card
        self.walletPillTitleLabel.textColor = pal.primaryText
        self.walletPillChevron.tintColor = pal.secondaryText
        self.walletPillTitleLabel.text = cfg.tonkeeperWalletName.isEmpty ? "Tonkeeper" : cfg.tonkeeperWalletName

        // Hero Balance
        let heroText = self.showRubHero
            ? MTMediaTokWave28Wallets.formatRubCompact(totals.rub)
            : MTMediaTokWave28Wallets.formatUsdCompact(totals.usd)
        self.heroBalanceButton.setTitle(heroText, for: .normal)
        self.heroBalanceButton.setTitleColor(pal.primaryText, for: .normal)

        let tonStr = MTMediaTokWave28Wallets.formatCryptoAmount(tonQty, asset: "TON")
        self.heroSubLabel.text = "\(tonStr) TON  ·  W5"
        self.heroSubLabel.textColor = pal.secondaryText
        self.liveDotView.backgroundColor = pal.accent

        // Address pill
        let addr = eff.address.isEmpty ? cfg.tonkeeperVisualAddress : eff.address
        let shortAddr = addr.count > 14 ? "\(addr.prefix(6))…\(addr.suffix(6))" : addr
        self.addressPillButton.backgroundColor = pal.card
        self.addressLabel.text = shortAddr
        self.addressLabel.textColor = pal.secondaryText
        self.addressCopyIcon.tintColor = pal.secondaryText

        // 4 Action buttons — original Tonkeeper iOS 1:1 uniform dark circles + crisp white SF glyphs
        for btn in self.actionButtonControls {
            btn.backgroundColor = pal.card
            btn.tintColor = pal.primaryText
        }
        for lbl in self.actionCaptionLabels {
            lbl.textColor = pal.secondaryText
        }

        // Assets card
        self.assetsHeaderLabel.textColor = pal.secondaryText
        self.assetsCardView.backgroundColor = pal.card
        self.rebuildAssetRows(balances: eff.balances, isReal: eff.isReal, rates: rates, palette: pal)

        // Hide foreign Telegram settings switcher card from main Tonkeeper canvas (accessible in gear menu)
        self.moneyTabHeaderLabel.isHidden = true
        self.moneyTabCardView.isHidden = true

        // History card
        self.historyHeaderLabel.textColor = pal.secondaryText
        self.historyCardView.backgroundColor = pal.card
        self.rebuildHistoryRows(history: cfg.history, palette: pal)
    }

    private func rebuildAssetRows(balances: [String: Double], isReal: Bool, rates: MTWalletSpotRates, palette: MTTonkeeperPalette) {
        for sub in self.assetsStack.arrangedSubviews {
            self.assetsStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }

        let coreAssets: [(symbol: String, displayName: String)] = [
            ("TON", "Toncoin"),
            ("USDT", "USD₮ (TON)"),
            ("GRAM", "Gram"),
            ("NOT", "Notcoin")
        ]
        var rows = coreAssets
        let coreSet = Set(coreAssets.map(\.symbol))
        let extraKeys = balances.keys.filter { !coreSet.contains($0) && (balances[$0] ?? 0.0) > 0.0 }.sorted()
        for extra in extraKeys {
            rows.append((extra, extra))
        }

        for (index, assetInfo) in rows.enumerated() {
            let qty = balances[assetInfo.symbol] ?? 0.0
            let unit = rates.unitPrice(for: assetInfo.symbol)
            let fiat = rates.convert(amount: qty, asset: assetInfo.symbol)

            let rowButton = MTTonkeeperAssetRowButton(
                symbol: assetInfo.symbol,
                name: assetInfo.displayName,
                unitPriceText: unit.usd >= 0.1
                    ? String(format: "$%.2f", unit.usd)
                    : (unit.usd > 0 ? String(format: "$%.4f", unit.usd) : (isReal ? "Jetton" : "$0.00")),
                amountText: "\(MTMediaTokWave28Wallets.formatCryptoAmount(qty, asset: assetInfo.symbol)) \(assetInfo.symbol)",
                fiatText: self.showRubHero
                    ? MTMediaTokWave28Wallets.formatRubCompact(fiat.rub)
                    : MTMediaTokWave28Wallets.formatUsdCompact(fiat.usd),
                icon: MTWalletProviderKind.assetBadgeIcon(for: assetInfo.symbol, size: 40.0),
                showSeparator: index < rows.count - 1,
                palette: palette
            )
            rowButton.onTap = { [weak self] in
                self?.assetRowTapped(symbol: assetInfo.symbol, currentAmount: qty, isReal: isReal)
            }
            self.assetsStack.addArrangedSubview(rowButton)
        }
    }

    private func rebuildHistoryRows(history: [MTWalletHistoryEntry], palette: MTTonkeeperPalette) {
        for sub in self.historyStack.arrangedSubviews {
            self.historyStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }

        if history.isEmpty {
            let emptyWrap = UIView()
            let lbl = UILabel()
            lbl.translatesAutoresizingMaskIntoConstraints = false
            lbl.text = "Операций пока нет.\nНажмите «Отправить» или «Обмен», чтобы провести первую операцию."
            lbl.font = UIFont.systemFont(ofSize: 13.5, weight: .regular)
            lbl.textColor = palette.secondaryText
            lbl.numberOfLines = 0
            lbl.textAlignment = .center
            emptyWrap.addSubview(lbl)
            NSLayoutConstraint.activate([
                lbl.topAnchor.constraint(equalTo: emptyWrap.topAnchor, constant: 18.0),
                lbl.bottomAnchor.constraint(equalTo: emptyWrap.bottomAnchor, constant: -18.0),
                lbl.leadingAnchor.constraint(equalTo: emptyWrap.leadingAnchor, constant: 16.0),
                lbl.trailingAnchor.constraint(equalTo: emptyWrap.trailingAnchor, constant: -16.0)
            ])
            self.historyStack.addArrangedSubview(emptyWrap)
            return
        }

        let df = DateFormatter()
        df.dateFormat = "dd.MM HH:mm"
        let visible = Array(history.prefix(12))
        for (idx, entry) in visible.enumerated() {
            let sign = entry.direction == .incomingFromPeer ? "+" : "-"
            let amountStr = "\(sign)\(MTMediaTokWave28Wallets.formatCryptoAmount(entry.amount, asset: entry.asset)) \(entry.asset)"
            let modeTag = entry.isRealMode ? "Рил" : "Визуал"
            let dateStr = df.string(from: Date(timeIntervalSince1970: TimeInterval(entry.timestamp)))
            let subStr = "\(entry.provider.shortBrand) • \(modeTag) • \(dateStr)"
            let fiatStr = MTMediaTokWave28Wallets.formatUsdCompact(entry.usdValue)

            let row = MTTonkeeperHistoryRowButton(
                title: entry.peerTitle,
                subtitle: subStr,
                amountText: amountStr,
                fiatText: fiatStr,
                isIncoming: entry.direction == .incomingFromPeer,
                icon: entry.provider.brandBadgeIcon(size: 34.0, squircle: entry.provider == .tonkeeper),
                showSeparator: idx < visible.count - 1,
                palette: palette
            )
            row.onTap = { [weak self] in
                UIPasteboard.general.string = entry.chequeCode
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                if let context = self?.context {
                    mtPresentNativeToast(context: context, from: self?.hostController, text: "Скопировано: \(entry.chequeCode)")
                }
            }
            self.historyStack.addArrangedSubview(row)
        }
    }

    // MARK: - Actions

    @objc private func backTapped() {
        if let onClose = self.onClose {
            onClose()
        } else if let nav = self.navigationController {
            let _ = nav.popViewController(animated: true)
        } else {
            self.dismiss(animated: true)
        }
    }

    @objc private func handlePullToRefresh() {
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        let group = DispatchGroup()
        group.enter()
        MTMediaTokWave28Wallets.refreshSpotRatesIfNeeded(force: true) { _ in
            group.leave()
        }
        if cfg.tonkeeperUseRealApi && !cfg.realBoundTonAddress.isEmpty {
            group.enter()
            MTMediaTokWave28Wallets.fetchRealOnChainBalances(address: cfg.realBoundTonAddress) { _ in
                group.leave()
            }
        }
        group.notify(queue: .main) { [weak self] in
            self?.refreshControl.endRefreshing()
            self?.reloadUI()
        }
    }

    @objc private func heroBalanceTapped() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        self.showRubHero.toggle()
        self.reloadUI()
    }

    @objc private func copyAddressTapped() {
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        let eff = MTMediaTokWave28Wallets.tonkeeperEffectiveBalances(config: cfg)
        let addr = eff.address.isEmpty ? cfg.tonkeeperVisualAddress : eff.address
        UIPasteboard.general.string = addr
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if let context = self.context {
            mtPresentNativeToast(context: context, from: self.hostController, text: "TON-адрес скопирован в буфер!")
        }
    }

    @objc private func editAddressLongPressed(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        self.presentEditTonAddressPrompt()
    }

    @objc private func walletPillTapped() {
        self.presentQuickSwitcherSheet()
    }

    @objc private func walletPillLongPressed(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        guard let context = self.context else { return }
        MTMediaTokWave28Wallets.presentMoneyTabProviderPicker(context: context, from: self.hostController) { [weak self] in
            self?.reloadUI()
        }
    }

    @objc private func settingsTapped() {
        self.presentTonkeeperSettingsSheet()
    }

    @objc private func moneyTabSwitcherTapped() {
        guard let context = self.context else { return }
        MTMediaTokWave28Wallets.presentMoneyTabProviderPicker(context: context, from: self.hostController) { [weak self] in
            self?.reloadUI()
        }
    }

    @objc private func actionButtonTapped(_ sender: UIButton) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        switch sender.tag {
        case 0:
            self.presentSendFlow(preselectedAsset: "TON")
        case 1:
            self.presentReceiveQROverlay()
        case 2:
            self.presentSwapFlow()
        case 3:
            self.presentChequeAndHistoryMenu()
        default:
            break
        }
    }

    private func assetRowTapped(symbol: String, currentAmount: Double, isReal: Bool) {
        guard let context = self.context else { return }
        if isReal {
            mtPresentNativeActionSheet(
                context: context,
                from: self.hostController,
                title: "\(symbol) (TonAPI v2 On-Chain)",
                buttons: [
                    ("Отправить \(symbol) (ton://transfer)", false, { [weak self] in
                        self?.presentSendFlow(preselectedAsset: symbol)
                    }),
                    ("Обновить баланс через TonAPI v2", false, { [weak self] in
                        let addr = MTMediaTokWave28Wallets.loadConfig().realBoundTonAddress
                        MTMediaTokWave28Wallets.fetchRealOnChainBalances(address: addr) { res in
                            self?.reloadUI()
                            if case let .failure(err) = res {
                                mtPresentNativeAlert(context: context, from: self?.hostController, title: "Ошибка TonAPI v2", text: err.localizedDescription)
                            } else {
                                mtPresentNativeToast(context: context, from: self?.hostController, text: "On-Chain баланс TonAPI v2 обновлён")
                            }
                        }
                    }),
                    ("Переключить на Визуальный режим", false, { [weak self] in
                        MTMediaTokWave28Wallets.updateConfig { $0.tonkeeperUseRealApi = false }
                        self?.reloadUI()
                    })
                ]
            )
            return
        }

        mtPresentNativePrompt(
            context: context,
            from: self.hostController,
            title: "Визуальный баланс \(symbol)",
            subtitle: "Введите сумму \(symbol) (поддерживаются дробные числа, 10k, 1m):",
            value: MTMediaTokWave28Wallets.formatCryptoAmount(currentAmount, asset: symbol).replacingOccurrences(of: " ", with: ""),
            placeholder: "1240.5",
            apply: { [weak self] raw in
                guard let parsed = MTMediaTokWave28Wallets.parseFlexibleAmount(raw) else {
                    mtPresentNativeToast(context: context, from: self?.hostController, text: "Введите корректное число")
                    return
                }
                MTMediaTokWave28Wallets.updateConfig { $0.setVisualBalance(parsed, asset: symbol, provider: .tonkeeper) }
                self?.reloadUI()
            }
        )
    }

    // MARK: - Tonkeeper Settings & Switchers (100% Native Telegram ActionSheet + Prompt)

    private func presentQuickSwitcherSheet() {
        guard let context = self.context else { return }
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        let modeToggleTitle = cfg.tonkeeperUseRealApi
            ? "Переключить на Визуальный баланс"
            : "Переключить на Реальный TonAPI v2"
        let themeToggleTitle = cfg.tonkeeperAmoledTheme
            ? "Тема: Классическая Tonkeeper (#10161F)"
            : "Тема: AMOLED Чёрная (#000000)"

        mtPresentNativeActionSheet(
            context: context,
            from: self.hostController,
            title: "Tonkeeper — Быстрое меню",
            buttons: [
                ("Вкладка «Деньги»: \(MTMediaTokWave28Wallets.moneyTabProvider.settingsRowTitle)", false, { [weak self] in
                    MTMediaTokWave28Wallets.presentMoneyTabProviderPicker(context: context, from: self?.hostController) {
                        self?.reloadUI()
                    }
                }),
                (modeToggleTitle, false, { [weak self] in
                    self?.toggleRealVsVisualMode()
                }),
                (themeToggleTitle, false, { [weak self] in
                    MTMediaTokWave28Wallets.updateConfig { $0.tonkeeperAmoledTheme.toggle() }
                    self?.reloadUI()
                }),
                ("Открыть CryptoBot (@send)", false, { [weak self] in
                    MTMediaTokWave28Wallets.presentProviderWallet(context: context, provider: .cryptoBot, peerId: self?.targetPeerId, from: self?.hostController)
                }),
                ("Открыть xRocket (@xrocket)", false, { [weak self] in
                    MTMediaTokWave28Wallets.presentProviderWallet(context: context, provider: .xRocket, peerId: self?.targetPeerId, from: self?.hostController)
                }),
                ("Открыть Gram Wallet (@gram)", false, { [weak self] in
                    MTMediaTokWave28Wallets.presentProviderWallet(context: context, provider: .gram, peerId: self?.targetPeerId, from: self?.hostController)
                }),
                ("Мульти-хаб всех кошельков", false, { [weak self] in
                    MTMediaTokWave28Wallets.presentMultiWalletsHub(context: context, peerId: self?.targetPeerId, from: self?.hostController)
                })
            ]
        )
    }

    private func presentTonkeeperSettingsSheet() {
        guard let context = self.context else { return }
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        let modeLabel = cfg.tonkeeperUseRealApi ? "Реальный TonAPI v2 ✓" : "Визуальный баланс ✓"
        let themeLabel = cfg.tonkeeperAmoledTheme ? "AMOLED (#000000)" : "Классическая (#10161F)"

        mtPresentNativeActionSheet(
            context: context,
            from: self.hostController,
            title: "Настройки Tonkeeper",
            buttons: [
                ("Ввести / изменить TON-адрес (UQ.../EQ...)", false, { [weak self] in
                    self?.presentEditTonAddressPrompt()
                }),
                ("Режим баланса: \(modeLabel)", false, { [weak self] in
                    self?.toggleRealVsVisualMode()
                }),
                ("Подмена вкладки «Деньги»: \(MTMediaTokWave28Wallets.moneyTabProvider.settingsRowTitle)", false, { [weak self] in
                    MTMediaTokWave28Wallets.presentMoneyTabProviderPicker(context: context, from: self?.hostController) {
                        self?.reloadUI()
                    }
                }),
                ("Тема экрана: \(themeLabel)", false, { [weak self] in
                    MTMediaTokWave28Wallets.updateConfig { $0.tonkeeperAmoledTheme.toggle() }
                    self?.reloadUI()
                }),
                ("Название кошелька (\(cfg.tonkeeperWalletName))", false, { [weak self] in
                    mtPresentNativePrompt(
                        context: context,
                        from: self?.hostController,
                        title: "Название кошелька",
                        subtitle: "Отображается в шапке Tonkeeper:",
                        value: cfg.tonkeeperWalletName,
                        placeholder: "Tonkeeper",
                        characterLimit: 32,
                        apply: { entered in
                            let clean = entered.trimmingCharacters(in: .whitespacesAndNewlines)
                            MTMediaTokWave28Wallets.updateConfig { $0.tonkeeperWalletName = clean.isEmpty ? "Tonkeeper" : clean }
                            self?.reloadUI()
                        }
                    )
                }),
                ("Пресеты визуального баланса (1 240.5 TON / Whale)", false, { [weak self] in
                    self?.presentTonkeeperPresetsSheet()
                })
            ]
        )
    }

    private func presentTonkeeperPresetsSheet() {
        guard let context = self.context else { return }
        mtPresentNativeActionSheet(
            context: context,
            from: self.hostController,
            title: "Быстрые пресеты Tonkeeper",
            buttons: [
                ("1 240.5 TON + 1 850 USD₮ + 250k GRAM", false, { [weak self] in
                    MTMediaTokWave28Wallets.updateConfig { st in
                        st.tonkeeperUseRealApi = false
                        st.tonkeeperBalances["TON"] = 1240.5
                        st.tonkeeperBalances["USDT"] = 1850.0
                        st.tonkeeperBalances["GRAM"] = 250_000.0
                        st.tonkeeperBalances["NOT"] = 45_000.0
                    }
                    self?.reloadUI()
                }),
                ("Whale: 15 000 TON + 50 000 USD₮ + 2M GRAM", false, { [weak self] in
                    MTMediaTokWave28Wallets.updateConfig { st in
                        st.tonkeeperUseRealApi = false
                        st.tonkeeperBalances["TON"] = 15_000.0
                        st.tonkeeperBalances["USDT"] = 50_000.0
                        st.tonkeeperBalances["GRAM"] = 2_000_000.0
                        st.tonkeeperBalances["NOT"] = 500_000.0
                    }
                    self?.reloadUI()
                }),
                ("Стартовый: 48.2 TON + 120 USD₮", false, { [weak self] in
                    MTMediaTokWave28Wallets.updateConfig { st in
                        st.tonkeeperUseRealApi = false
                        st.tonkeeperBalances["TON"] = 48.2
                        st.tonkeeperBalances["USDT"] = 120.0
                        st.tonkeeperBalances["GRAM"] = 10_000.0
                        st.tonkeeperBalances["NOT"] = 5_000.0
                    }
                    self?.reloadUI()
                })
            ]
        )
    }

    private func toggleRealVsVisualMode() {
        guard let context = self.context else { return }
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        if cfg.tonkeeperUseRealApi {
            MTMediaTokWave28Wallets.updateConfig { $0.tonkeeperUseRealApi = false }
            self.reloadUI()
            mtPresentNativeToast(context: context, from: self.hostController, text: "Включён Визуальный режим баланса")
            return
        }
        if cfg.realBoundTonAddress.isEmpty {
            self.presentEditTonAddressPrompt(enableRealAfterSave: true)
            return
        }
        MTMediaTokWave28Wallets.updateConfig { $0.tonkeeperUseRealApi = true }
        self.reloadUI()
        MTMediaTokWave28Wallets.fetchRealOnChainBalances(address: cfg.realBoundTonAddress) { [weak self] res in
            self?.reloadUI()
            switch res {
            case let .success(snap):
                mtPresentNativeToast(
                    context: context,
                    from: self?.hostController,
                    text: "TonAPI v2: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.tonBalance, asset: "TON")) TON"
                )
            case let .failure(err):
                mtPresentNativeAlert(context: context, from: self?.hostController, title: "Ошибка TonAPI v2", text: err.localizedDescription)
            }
        }
    }

    private func presentEditTonAddressPrompt(enableRealAfterSave: Bool = false) {
        guard let context = self.context else { return }
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        let currentAddr = cfg.tonkeeperUseRealApi || enableRealAfterSave ? cfg.realBoundTonAddress : cfg.tonkeeperVisualAddress
        mtPresentNativePrompt(
            context: context,
            from: self.hostController,
            title: "TON-адрес кошелька",
            subtitle: "Введите адрес UQ... или EQ... (для реального баланса через TonAPI v2 и QR-кода):",
            value: currentAddr,
            placeholder: "UQ...",
            characterLimit: 96,
            apply: { [weak self] raw in
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                let shouldFetchReal = enableRealAfterSave || MTMediaTokWave28Wallets.loadConfig().tonkeeperUseRealApi
                MTMediaTokWave28Wallets.updateConfig { st in
                    if shouldFetchReal {
                        st.realBoundTonAddress = trimmed
                        st.tonkeeperUseRealApi = true
                    } else {
                        st.tonkeeperVisualAddress = trimmed
                        st.realBoundTonAddress = trimmed
                    }
                }
                self?.reloadUI()
                if shouldFetchReal {
                    MTMediaTokWave28Wallets.fetchRealOnChainBalances(address: trimmed) { res in
                        self?.reloadUI()
                        switch res {
                        case let .success(snap):
                            mtPresentNativeToast(
                                context: context,
                                from: self?.hostController,
                                text: "TonAPI v2 загружен: \(MTMediaTokWave28Wallets.formatCryptoAmount(snap.tonBalance, asset: "TON")) TON"
                            )
                        case let .failure(err):
                            mtPresentNativeAlert(context: context, from: self?.hostController, title: "Ошибка TonAPI v2", text: err.localizedDescription)
                        }
                    }
                } else {
                    mtPresentNativeToast(context: context, from: self?.hostController, text: "Адрес Tonkeeper обновлён")
                }
            }
        )
    }

    // MARK: - 1. Send Flow (ton://transfer/... + Visual Send Form)

    private func presentSendFlow(preselectedAsset: String) {
        guard let context = self.context else { return }
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        let defaultRecipient = self.detectedPeerBioAddress
            ?? (cfg.manualRecipientTonAddress.isEmpty ? nil : cfg.manualRecipientTonAddress)
            ?? UIPasteboard.general.string.flatMap { MTMediaTokWave28Wallets.extractTonWalletAddress(from: $0) }
            ?? ""

        mtPresentNativeActionSheet(
            context: context,
            from: self.hostController,
            title: "Отправить \(preselectedAsset) из Tonkeeper",
            buttons: [
                ("Реальный перевод (ton://transfer/...)", false, { [weak self] in
                    self?.promptSendDetails(asset: preselectedAsset, defaultRecipient: defaultRecipient, isReal: true)
                }),
                ("Визуальный перевод (списать баланс + история)", false, { [weak self] in
                    self?.promptSendDetails(asset: preselectedAsset, defaultRecipient: defaultRecipient, isReal: false)
                }),
                ("Выбрать другую монету (TON / USD₮ / GRAM / NOT)", false, { [weak self] in
                    mtPresentNativeActionSheet(
                        context: context,
                        from: self?.hostController,
                        title: "Выберите монету для отправки",
                        buttons: ["TON", "USDT", "GRAM", "NOT"].map { sym in
                            (sym, false, {
                                self?.presentSendFlow(preselectedAsset: sym)
                            })
                        }
                    )
                })
            ]
        )
    }

    private func promptSendDetails(asset: String, defaultRecipient: String, isReal: Bool) {
        guard let context = self.context else { return }
        mtPresentNativePrompt(
            context: context,
            from: self.hostController,
            title: "Получатель (\(asset))",
            subtitle: "Введите TON-адрес UQ... / EQ... или имя получателя:",
            value: defaultRecipient,
            placeholder: "UQ...",
            characterLimit: 96,
            apply: { [weak self] addrRaw in
                let recipient = addrRaw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !recipient.isEmpty else { return }
                if recipient.hasPrefix("UQ") || recipient.hasPrefix("EQ") {
                    MTMediaTokWave28Wallets.updateConfig { $0.manualRecipientTonAddress = recipient }
                }
                mtPresentNativePrompt(
                    context: context,
                    from: self?.hostController,
                    title: "Сумма и комментарий (\(asset))",
                    subtitle: "Формат: сумма | комментарий (например: 25 | Спасибо!):",
                    value: "",
                    placeholder: "10 | За кофе",
                    characterLimit: 120,
                    apply: { amtRaw in
                        let parts = amtRaw.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map {
                            $0.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                        guard let amount = MTMediaTokWave28Wallets.parseFlexibleAmount(parts.first ?? ""), amount > 0 else {
                            mtPresentNativeToast(context: context, from: self?.hostController, text: "Введите сумму больше 0")
                            return
                        }
                        let comment = parts.count >= 2 ? parts[1] : ""
                        let rates = MTMediaTokWave28Wallets.currentRates()
                        let fiat = rates.convert(amount: amount, asset: asset)
                        let shortPeer = recipient.count > 16 ? "\(recipient.prefix(6))…\(recipient.suffix(5))" : recipient

                        if isReal {
                            let opened = MTMediaTokWave28Wallets.openRealTonOrGramTransfer(
                                recipientAddress: recipient,
                                asset: asset,
                                amount: amount,
                                comment: comment
                            )
                            if !opened {
                                mtPresentNativeToast(context: context, from: self?.hostController, text: "Некорректный адрес или сумма для ton://transfer")
                                return
                            }
                        } else {
                            MTMediaTokWave28Wallets.updateConfig { st in
                                let cur = st.tonkeeperBalances[asset] ?? 0.0
                                st.tonkeeperBalances[asset] = max(0.0, cur - amount)
                            }
                        }

                        MTMediaTokWave28Wallets.updateConfig { st in
                            st.history.insert(MTWalletHistoryEntry(
                                provider: .tonkeeper,
                                isRealMode: isReal,
                                direction: .outgoingFromMe,
                                asset: asset,
                                amount: amount,
                                activations: 1,
                                usdValue: fiat.usd,
                                rubValue: fiat.rub,
                                peerIdRaw: self?.targetPeerId?.toInt64() ?? 0,
                                peerTitle: shortPeer,
                                chequeCode: "ton://transfer/\(recipient)",
                                comment: comment
                            ), at: 0)
                        }
                        self?.reloadUI()
                        let fmt = MTMediaTokWave28Wallets.formatCryptoAmount(amount, asset: asset)
                        mtPresentNativeToast(
                            context: context,
                            from: self?.hostController,
                            text: isReal
                                ? "Открыт перевод \(fmt) \(asset) → \(shortPeer)"
                                : "Отправлено \(fmt) \(asset) → \(shortPeer)"
                        )
                    }
                )
            }
        )
    }

    // MARK: - 2. Receive Native QR Code Overlay (CIQRCodeGenerator)

    private func presentReceiveQROverlay() {
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        let eff = MTMediaTokWave28Wallets.tonkeeperEffectiveBalances(config: cfg)
        let addr = eff.address.isEmpty ? cfg.tonkeeperVisualAddress : eff.address

        self.qrOverlay?.removeFromSuperview()
        let overlay = MTTonkeeperQROverlayView(
            address: addr,
            palette: self.palette,
            onCopy: { [weak self] in
                UIPasteboard.general.string = addr
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                if let context = self?.context {
                    mtPresentNativeToast(context: context, from: self?.hostController, text: "Адрес скопирован в буфер!")
                }
            },
            onDismiss: { [weak self] in
                self?.dismissQROverlay()
            }
        )
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.alpha = 0.0
        self.view.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: self.view.topAnchor),
            overlay.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: self.view.bottomAnchor)
        ])
        self.qrOverlay = overlay
        UIView.animate(withDuration: 0.22) {
            overlay.alpha = 1.0
        }
    }

    private func dismissQROverlay() {
        guard let overlay = self.qrOverlay else { return }
        self.qrOverlay = nil
        UIView.animate(withDuration: 0.18, animations: {
            overlay.alpha = 0.0
        }, completion: { _ in
            overlay.removeFromSuperview()
        })
    }

    // MARK: - 3. Swap Flow (TON <-> USDT / GRAM / NOT with Live CoinGecko Rate)

    private func presentSwapFlow() {
        guard let context = self.context else { return }
        let rates = MTMediaTokWave28Wallets.currentRates()
        let pairs: [(from: String, to: String)] = [
            ("TON", "USDT"),
            ("USDT", "TON"),
            ("TON", "GRAM"),
            ("GRAM", "TON"),
            ("TON", "NOT"),
            ("NOT", "TON")
        ]

        let buttons: [(String, Bool, () -> Void)] = pairs.map { pair in
            let fromPrice = rates.unitPrice(for: pair.from).usd
            let toPrice = max(0.0000001, rates.unitPrice(for: pair.to).usd)
            let rate = fromPrice / toPrice
            let rateText = MTMediaTokWave28Wallets.formatCryptoAmount(rate, asset: pair.to)
            let label = "\(pair.from) → \(pair.to)  (1 \(pair.from) ≈ \(rateText) \(pair.to))"
            return (label, false, { [weak self] in
                self?.promptSwapAmount(fromAsset: pair.from, toAsset: pair.to, rate: rate)
            })
        }

        mtPresentNativeActionSheet(
            context: context,
            from: self.hostController,
            title: "Обмен (Swap) по живому курсу CoinGecko",
            buttons: buttons
        )
    }

    private func promptSwapAmount(fromAsset: String, toAsset: String, rate: Double) {
        guard let context = self.context else { return }
        let cfg = MTMediaTokWave28Wallets.loadConfig()
        let avail = cfg.tonkeeperBalances[fromAsset] ?? 0.0
        let rateStr = MTMediaTokWave28Wallets.formatCryptoAmount(rate, asset: toAsset)
        let availStr = MTMediaTokWave28Wallets.formatCryptoAmount(avail, asset: fromAsset)

        mtPresentNativePrompt(
            context: context,
            from: self.hostController,
            title: "Обмен \(fromAsset) → \(toAsset)",
            subtitle: "Курс: 1 \(fromAsset) ≈ \(rateStr) \(toAsset)\nДоступно: \(availStr) \(fromAsset)",
            value: "",
            placeholder: "10",
            apply: { [weak self] raw in
                guard let amt = MTMediaTokWave28Wallets.parseFlexibleAmount(raw), amt > 0 else {
                    mtPresentNativeToast(context: context, from: self?.hostController, text: "Введите сумму больше 0")
                    return
                }
                let received = amt * rate
                let rates = MTMediaTokWave28Wallets.currentRates()
                let fiat = rates.convert(amount: amt, asset: fromAsset)
                let fmtIn = MTMediaTokWave28Wallets.formatCryptoAmount(amt, asset: fromAsset)
                let fmtOut = MTMediaTokWave28Wallets.formatCryptoAmount(received, asset: toAsset)

                MTMediaTokWave28Wallets.updateConfig { st in
                    let curFrom = st.tonkeeperBalances[fromAsset] ?? 0.0
                    let curTo = st.tonkeeperBalances[toAsset] ?? 0.0
                    st.tonkeeperBalances[fromAsset] = max(0.0, curFrom - amt)
                    st.tonkeeperBalances[toAsset] = curTo + received
                    st.history.insert(MTWalletHistoryEntry(
                        provider: .tonkeeper,
                        isRealMode: false,
                        direction: .incomingFromPeer,
                        asset: toAsset,
                        amount: received,
                        activations: 1,
                        usdValue: fiat.usd,
                        rubValue: fiat.rub,
                        peerIdRaw: 0,
                        peerTitle: "Обмен \(fmtIn) \(fromAsset) → \(toAsset)",
                        chequeCode: "SWAP-\(fromAsset)-\(toAsset)-\(fmtOut)",
                        comment: "1 \(fromAsset) = \(rateStr) \(toAsset)"
                    ), at: 0)
                }
                self?.reloadUI()
                mtPresentNativeToast(
                    context: context,
                    from: self?.hostController,
                    text: "Обменяно \(fmtIn) \(fromAsset) → \(fmtOut) \(toAsset)"
                )
            }
        )
    }

    // MARK: - 4. Cheque / History Quick Menu

    private func presentChequeAndHistoryMenu() {
        guard let context = self.context else { return }
        mtPresentNativeActionSheet(
            context: context,
            from: self.hostController,
            title: "Чеки и история",
            buttons: [
                ("Прокрутить к истории операций", false, { [weak self] in
                    guard let self else { return }
                    let targetRect = self.historyHeaderLabel.convert(self.historyHeaderLabel.bounds, to: self.scrollView)
                    self.scrollView.scrollRectToVisible(targetRect.insetBy(dx: 0, dy: -24.0), animated: true)
                }),
                ("Создать визуал-чек CryptoBot (@send)", false, { [weak self] in
                    MTMediaTokWave28Wallets.presentProviderWallet(context: context, provider: .cryptoBot, peerId: self?.targetPeerId, from: self?.hostController)
                }),
                ("Создать визуал-чек xRocket (@xrocket)", false, { [weak self] in
                    MTMediaTokWave28Wallets.presentProviderWallet(context: context, provider: .xRocket, peerId: self?.targetPeerId, from: self?.hostController)
                }),
                ("Создать визуал-чек Gram (@gram)", false, { [weak self] in
                    MTMediaTokWave28Wallets.presentProviderWallet(context: context, provider: .gram, peerId: self?.targetPeerId, from: self?.hostController)
                }),
                ("Мульти-хаб кошельков", false, { [weak self] in
                    MTMediaTokWave28Wallets.presentMultiWalletsHub(context: context, peerId: self?.targetPeerId, from: self?.hostController)
                }),
                ("Подмена вкладки «Деньги»", false, { [weak self] in
                    MTMediaTokWave28Wallets.presentMoneyTabProviderPicker(context: context, from: self?.hostController) {
                        self?.reloadUI()
                    }
                })
            ]
        )
    }
}

// MARK: - Tonkeeper Subcomponents (Asset Row, History Row, Native QR Overlay)

private final class MTTonkeeperAssetRowButton: UIButton {
    var onTap: (() -> Void)?

    init(
        symbol: String,
        name: String,
        unitPriceText: String,
        amountText: String,
        fiatText: String,
        icon: UIImage,
        showSeparator: Bool,
        palette: MTTonkeeperPalette
    ) {
        super.init(frame: .zero)
        self.translatesAutoresizingMaskIntoConstraints = false
        self.addTarget(self, action: #selector(self.handleTap), for: .touchUpInside)

        let iconView = UIImageView(image: icon)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconView.isUserInteractionEnabled = false

        let nameLabel = UILabel()
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.text = name
        nameLabel.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        nameLabel.textColor = palette.primaryText
        nameLabel.isUserInteractionEnabled = false

        let priceLabel = UILabel()
        priceLabel.translatesAutoresizingMaskIntoConstraints = false
        priceLabel.text = unitPriceText
        priceLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .regular)
        priceLabel.textColor = palette.secondaryText
        priceLabel.isUserInteractionEnabled = false

        let amountLabel = UILabel()
        amountLabel.translatesAutoresizingMaskIntoConstraints = false
        amountLabel.text = amountText
        amountLabel.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        amountLabel.textColor = palette.primaryText
        amountLabel.textAlignment = .right
        amountLabel.isUserInteractionEnabled = false

        let fiatLabel = UILabel()
        fiatLabel.translatesAutoresizingMaskIntoConstraints = false
        fiatLabel.text = fiatText
        fiatLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .regular)
        fiatLabel.textColor = palette.secondaryText
        fiatLabel.textAlignment = .right
        fiatLabel.isUserInteractionEnabled = false

        self.addSubview(iconView)
        self.addSubview(nameLabel)
        self.addSubview(priceLabel)
        self.addSubview(amountLabel)
        self.addSubview(fiatLabel)

        var constraints: [NSLayoutConstraint] = [
            self.heightAnchor.constraint(equalToConstant: 68.0),
            iconView.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 14.0),
            iconView.centerYAnchor.constraint(equalTo: self.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 40.0),
            iconView.heightAnchor.constraint(equalToConstant: 40.0),

            nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12.0),
            nameLabel.topAnchor.constraint(equalTo: self.topAnchor, constant: 14.0),

            priceLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            priceLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2.0),

            amountLabel.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -14.0),
            amountLabel.topAnchor.constraint(equalTo: self.topAnchor, constant: 14.0),
            amountLabel.leadingAnchor.constraint(greaterThanOrEqualTo: nameLabel.trailingAnchor, constant: 8.0),

            fiatLabel.trailingAnchor.constraint(equalTo: amountLabel.trailingAnchor),
            fiatLabel.topAnchor.constraint(equalTo: amountLabel.bottomAnchor, constant: 2.0),
            fiatLabel.leadingAnchor.constraint(greaterThanOrEqualTo: priceLabel.trailingAnchor, constant: 8.0)
        ]

        if showSeparator {
            let sep = UIView()
            sep.translatesAutoresizingMaskIntoConstraints = false
            sep.backgroundColor = palette.separator
            sep.isUserInteractionEnabled = false
            self.addSubview(sep)
            constraints.append(contentsOf: [
                sep.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
                sep.trailingAnchor.constraint(equalTo: self.trailingAnchor),
                sep.bottomAnchor.constraint(equalTo: self.bottomAnchor),
                sep.heightAnchor.constraint(equalToConstant: 1.0 / UIScreen.main.scale)
            ])
        }

        NSLayoutConstraint.activate(constraints)
        self.accessibilityLabel = "\(name) \(amountText) \(fiatText) \(symbol)"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            self.backgroundColor = self.isHighlighted ? UIColor(white: 1.0, alpha: 0.06) : .clear
        }
    }

    @objc private func handleTap() {
        self.onTap?()
    }
}

private final class MTTonkeeperHistoryRowButton: UIButton {
    var onTap: (() -> Void)?

    init(
        title: String,
        subtitle: String,
        amountText: String,
        fiatText: String,
        isIncoming: Bool,
        icon: UIImage,
        showSeparator: Bool,
        palette: MTTonkeeperPalette
    ) {
        super.init(frame: .zero)
        self.translatesAutoresizingMaskIntoConstraints = false
        self.addTarget(self, action: #selector(self.handleTap), for: .touchUpInside)

        let iconView = UIImageView(image: icon)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconView.isUserInteractionEnabled = false

        let titleLabel = UILabel()
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = title
        titleLabel.font = UIFont.systemFont(ofSize: 15.0, weight: .semibold)
        titleLabel.textColor = palette.primaryText
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.isUserInteractionEnabled = false

        let subLabel = UILabel()
        subLabel.translatesAutoresizingMaskIntoConstraints = false
        subLabel.text = subtitle
        subLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .regular)
        subLabel.textColor = palette.secondaryText
        subLabel.lineBreakMode = .byTruncatingTail
        subLabel.isUserInteractionEnabled = false

        let amtLabel = UILabel()
        amtLabel.translatesAutoresizingMaskIntoConstraints = false
        amtLabel.text = amountText
        amtLabel.font = UIFont.systemFont(ofSize: 15.0, weight: .semibold)
        amtLabel.textColor = isIncoming ? palette.positive : palette.primaryText
        amtLabel.textAlignment = .right
        amtLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        amtLabel.isUserInteractionEnabled = false

        let fiatLabel = UILabel()
        fiatLabel.translatesAutoresizingMaskIntoConstraints = false
        fiatLabel.text = fiatText
        fiatLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .regular)
        fiatLabel.textColor = palette.secondaryText
        fiatLabel.textAlignment = .right
        fiatLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        fiatLabel.isUserInteractionEnabled = false

        self.addSubview(iconView)
        self.addSubview(titleLabel)
        self.addSubview(subLabel)
        self.addSubview(amtLabel)
        self.addSubview(fiatLabel)

        var constraints: [NSLayoutConstraint] = [
            self.heightAnchor.constraint(equalToConstant: 62.0),
            iconView.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 14.0),
            iconView.centerYAnchor.constraint(equalTo: self.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 34.0),
            iconView.heightAnchor.constraint(equalToConstant: 34.0),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12.0),
            titleLabel.topAnchor.constraint(equalTo: self.topAnchor, constant: 12.0),

            subLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2.0),

            amtLabel.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -14.0),
            amtLabel.topAnchor.constraint(equalTo: self.topAnchor, constant: 12.0),
            amtLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8.0),

            fiatLabel.trailingAnchor.constraint(equalTo: amtLabel.trailingAnchor),
            fiatLabel.topAnchor.constraint(equalTo: amtLabel.bottomAnchor, constant: 2.0),
            fiatLabel.leadingAnchor.constraint(greaterThanOrEqualTo: subLabel.trailingAnchor, constant: 8.0)
        ]

        if showSeparator {
            let sep = UIView()
            sep.translatesAutoresizingMaskIntoConstraints = false
            sep.backgroundColor = palette.separator
            sep.isUserInteractionEnabled = false
            self.addSubview(sep)
            constraints.append(contentsOf: [
                sep.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
                sep.trailingAnchor.constraint(equalTo: self.trailingAnchor),
                sep.bottomAnchor.constraint(equalTo: self.bottomAnchor),
                sep.heightAnchor.constraint(equalToConstant: 1.0 / UIScreen.main.scale)
            ])
        }

        NSLayoutConstraint.activate(constraints)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            self.backgroundColor = self.isHighlighted ? UIColor(white: 1.0, alpha: 0.06) : .clear
        }
    }

    @objc private func handleTap() {
        self.onTap?()
    }
}

private final class MTTonkeeperQROverlayView: UIView {
    private let onCopy: () -> Void
    private let onDismiss: () -> Void

    init(address: String, palette: MTTonkeeperPalette, onCopy: @escaping () -> Void, onDismiss: @escaping () -> Void) {
        self.onCopy = onCopy
        self.onDismiss = onDismiss
        super.init(frame: .zero)

        let dimButton = UIButton(type: .custom)
        dimButton.translatesAutoresizingMaskIntoConstraints = false
        dimButton.backgroundColor = UIColor.black.withAlphaComponent(0.72)
        dimButton.addTarget(self, action: #selector(self.dismissTapped), for: .touchUpInside)
        self.addSubview(dimButton)

        let card = UIView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = palette.card
        card.layer.cornerRadius = 24.0
        self.addSubview(card)

        let titleLabel = UILabel()
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = "Получить TON"
        titleLabel.font = UIFont.systemFont(ofSize: 20.0, weight: .bold)
        titleLabel.textColor = palette.primaryText
        titleLabel.textAlignment = .center

        let subtitleLabel = UILabel()
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.text = "Отправляйте только Toncoin и жетоны сети TON на этот адрес"
        subtitleLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .regular)
        subtitleLabel.textColor = palette.secondaryText
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0

        let qrFrame = UIView()
        qrFrame.translatesAutoresizingMaskIntoConstraints = false
        qrFrame.backgroundColor = .white
        qrFrame.layer.cornerRadius = 18.0

        let qrImageView = UIImageView(image: Self.generateQRCode(for: "ton://transfer/\(address)", side: 210.0))
        qrImageView.translatesAutoresizingMaskIntoConstraints = false
        qrImageView.contentMode = .scaleAspectFit
        qrImageView.layer.magnificationFilter = .nearest
        qrFrame.addSubview(qrImageView)

        let centerBadge = UIImageView(image: MTWalletProviderKind.tonkeeper.brandBadgeIcon(size: 40.0, squircle: true))
        centerBadge.translatesAutoresizingMaskIntoConstraints = false
        centerBadge.layer.cornerRadius = 10.0
        centerBadge.layer.borderWidth = 3.0
        centerBadge.layer.borderColor = UIColor.white.cgColor
        centerBadge.clipsToBounds = true
        qrFrame.addSubview(centerBadge)

        let addrBox = UIView()
        addrBox.translatesAutoresizingMaskIntoConstraints = false
        addrBox.backgroundColor = palette.background
        addrBox.layer.cornerRadius = 12.0

        let addrLabel = UILabel()
        addrLabel.translatesAutoresizingMaskIntoConstraints = false
        addrLabel.text = address
        addrLabel.font = UIFont.monospacedSystemFont(ofSize: 12.5, weight: .medium)
        addrLabel.textColor = palette.primaryText
        addrLabel.numberOfLines = 0
        addrLabel.textAlignment = .center
        addrBox.addSubview(addrLabel)

        let copyButton = UIButton(type: .system)
        copyButton.translatesAutoresizingMaskIntoConstraints = false
        copyButton.setTitle("Скопировать адрес", for: .normal)
        copyButton.setTitleColor(.white, for: .normal)
        copyButton.titleLabel?.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        copyButton.backgroundColor = palette.accent
        copyButton.layer.cornerRadius = 14.0
        copyButton.addTarget(self, action: #selector(self.copyTapped), for: .touchUpInside)

        let closeButton = UIButton(type: .system)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.setTitle("Закрыть", for: .normal)
        closeButton.setTitleColor(palette.secondaryText, for: .normal)
        closeButton.titleLabel?.font = UIFont.systemFont(ofSize: 15.0, weight: .medium)
        closeButton.addTarget(self, action: #selector(self.dismissTapped), for: .touchUpInside)

        card.addSubview(titleLabel)
        card.addSubview(subtitleLabel)
        card.addSubview(qrFrame)
        card.addSubview(addrBox)
        card.addSubview(copyButton)
        card.addSubview(closeButton)

        NSLayoutConstraint.activate([
            dimButton.topAnchor.constraint(equalTo: self.topAnchor),
            dimButton.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            dimButton.trailingAnchor.constraint(equalTo: self.trailingAnchor),
            dimButton.bottomAnchor.constraint(equalTo: self.bottomAnchor),

            card.centerYAnchor.constraint(equalTo: self.centerYAnchor),
            card.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 24.0),
            card.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -24.0),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 22.0),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20.0),
            titleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20.0),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6.0),
            subtitleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20.0),
            subtitleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20.0),

            qrFrame.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 18.0),
            qrFrame.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            qrFrame.widthAnchor.constraint(equalToConstant: 230.0),
            qrFrame.heightAnchor.constraint(equalToConstant: 230.0),

            qrImageView.topAnchor.constraint(equalTo: qrFrame.topAnchor, constant: 12.0),
            qrImageView.leadingAnchor.constraint(equalTo: qrFrame.leadingAnchor, constant: 12.0),
            qrImageView.trailingAnchor.constraint(equalTo: qrFrame.trailingAnchor, constant: -12.0),
            qrImageView.bottomAnchor.constraint(equalTo: qrFrame.bottomAnchor, constant: -12.0),

            centerBadge.centerXAnchor.constraint(equalTo: qrFrame.centerXAnchor),
            centerBadge.centerYAnchor.constraint(equalTo: qrFrame.centerYAnchor),
            centerBadge.widthAnchor.constraint(equalToConstant: 42.0),
            centerBadge.heightAnchor.constraint(equalToConstant: 42.0),

            addrBox.topAnchor.constraint(equalTo: qrFrame.bottomAnchor, constant: 16.0),
            addrBox.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18.0),
            addrBox.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18.0),

            addrLabel.topAnchor.constraint(equalTo: addrBox.topAnchor, constant: 10.0),
            addrLabel.bottomAnchor.constraint(equalTo: addrBox.bottomAnchor, constant: -10.0),
            addrLabel.leadingAnchor.constraint(equalTo: addrBox.leadingAnchor, constant: 12.0),
            addrLabel.trailingAnchor.constraint(equalTo: addrBox.trailingAnchor, constant: -12.0),

            copyButton.topAnchor.constraint(equalTo: addrBox.bottomAnchor, constant: 16.0),
            copyButton.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18.0),
            copyButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18.0),
            copyButton.heightAnchor.constraint(equalToConstant: 48.0),

            closeButton.topAnchor.constraint(equalTo: copyButton.bottomAnchor, constant: 8.0),
            closeButton.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            closeButton.heightAnchor.constraint(equalToConstant: 36.0),
            closeButton.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14.0)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func copyTapped() {
        self.onCopy()
    }

    @objc private func dismissTapped() {
        self.onDismiss()
    }

    private static func generateQRCode(for string: String, side: CGFloat) -> UIImage? {
        guard let data = string.data(using: .utf8),
              let filter = CIFilter(name: "CIQRCodeGenerator") else {
            return nil
        }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("H", forKey: "inputCorrectionLevel")
        guard let ciImage = filter.outputImage else {
            return nil
        }
        let scaleX = (side * 3.0) / max(1.0, ciImage.extent.width)
        let scaleY = (side * 3.0) / max(1.0, ciImage.extent.height)
        let transformed = ciImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        let ciCtx = CIContext(options: nil)
        guard let cgImage = ciCtx.createCGImage(transformed, from: transformed.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: 3.0, orientation: .up)
    }
}
