import Foundation
import Postbox
import SwiftSignalKit
import TelegramCore
import AccountContext
import MTCore
import MTHooks
import MTSettingsUI
import MTFeaturesShared

/// Wire-compatible mirror for Telegram's `PresentationPasscodeSettings` stored at
/// `applicationSpecificSharedDataKey(1)`, allowing `MTExtras` to apply granular auto-lock
/// timeouts directly without adding cross-module dependencies.
private struct MTAutolockPasscodeMirror: Codable, Equatable {
    var enableBiometricsInt: Int32
    var autolockTimeout: Int32?
    var biometricsDomainState: Data?
    var shareBiometricsDomainState: Data?

    private enum CodingKeys: String, CodingKey {
        case enableBiometricsInt = "s"
        case autolockTimeout = "al"
        case biometricsDomainState = "ds"
        case shareBiometricsDomainState = "sds"
    }
}

/// Expanded auto-lock intervals in Telegram's passcode menu + granular presets and custom input
/// (1s / 5s / 15s / 30s / 1m / 5m / 15m / 1h / 4h + custom seconds/minutes/hours).
public enum MTExtrasAutolock {
    public static let fiveSeconds: Int32 = 5
    public static let customAutolockDefaultsKey = "mediatok.extras.autolock.custom_seconds.v1"

    /// Granular auto-lock presets (in seconds): 1s, 5s, 15s, 30s, 1m, 5m, 15m, 1h, 4h.
    public static let presetTimeouts: [Int32] = [
        1,
        5,
        15,
        30,
        60,
        5 * 60,
        15 * 60,
        60 * 60,
        4 * 60 * 60
    ]

    public static var customTimeoutSeconds: Int32? {
        let raw = Int32(UserDefaults.standard.integer(forKey: MTExtrasAutolock.customAutolockDefaultsKey))
        return raw > 0 ? raw : nil
    }

    public static func formatTimeoutTitle(_ timeout: Int32) -> String {
        let isRu = MTLocalization.shared.languageCode == "ru" || MTLocalization.shared.languageCode == "uk"
        if timeout <= 0 {
            return isRu ? "Отключена" : "Disabled"
        }
        if timeout < 60 {
            return MTStrings.Extras.Autolock.seconds(count: Int(timeout))
        }
        if timeout % 3600 == 0 {
            let hours = timeout / 3600
            return isRu ? "Через \(hours) ч." : "If away for \(hours)h"
        }
        if timeout % 60 == 0 && timeout < 3600 {
            let mins = timeout / 60
            return isRu ? "Через \(mins) мин." : "If away for \(mins) min"
        }
        if timeout >= 3600 {
            let hours = timeout / 3600
            let mins = (timeout % 3600) / 60
            let secs = timeout % 60
            if secs > 0 {
                return isRu ? "Через \(hours) ч. \(mins) мин. \(secs) сек." : "If away for \(hours)h \(mins)m \(secs)s"
            }
            return isRu ? "Через \(hours) ч. \(mins) мин." : "If away for \(hours)h \(mins)m"
        }
        let mins = timeout / 60
        let secs = timeout % 60
        return isRu ? "Через \(mins) мин. \(secs) сек." : "If away for \(mins)m \(secs)s"
    }

    public static func formatShortLabel(_ timeout: Int32) -> String {
        if timeout <= 0 {
            return "Откл."
        }
        if timeout < 60 {
            return "\(timeout) сек"
        }
        if timeout % 3600 == 0 {
            return "\(timeout / 3600) ч"
        }
        if timeout % 60 == 0 && timeout < 3600 {
            return "\(timeout / 60) мин"
        }
        if timeout >= 3600 {
            let h = timeout / 3600
            let m = (timeout % 3600) / 60
            return m > 0 ? "\(h) ч \(m) мин" : "\(h) ч"
        }
        return "\(timeout / 60) мин \(timeout % 60) сек"
    }

    /// Parses user input like `"15"`, `"30с"`, `"2м"`, `"1.5ч"`, `"45s"`, `"10min"`, `"4h"` into seconds (`1...86400`).
    public static func parseCustomSeconds(_ raw: String) -> Int32? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty else {
            return nil
        }
        let pattern = "^([0-9]+(?:\\.[0-9]+)?)\\s*(ч|час|часа|часов|h|hr|hrs|hour|hours|м|мин|минут|минуты|минута|m|min|mins|minute|minutes|с|сек|секунд|секунды|секунда|s|sec|secs|second|seconds)?$"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []),
              let match = regex.firstMatch(in: cleaned, options: [], range: NSRange(location: 0, length: (cleaned as NSString).length)),
              match.range(at: 1).location != NSNotFound else {
            return nil
        }
        let ns = cleaned as NSString
        let numStr = ns.substring(with: match.range(at: 1))
        guard let value = Double(numStr), value.isFinite, value > 0 else {
            return nil
        }
        let unit: String
        if match.numberOfRanges >= 3 && match.range(at: 2).location != NSNotFound {
            unit = ns.substring(with: match.range(at: 2))
        } else {
            unit = "s"
        }
        let multiplier: Double
        if unit.hasPrefix("ч") || unit.hasPrefix("h") {
            multiplier = 3600.0
        } else if unit.hasPrefix("м") || unit.hasPrefix("m") {
            multiplier = 60.0
        } else {
            multiplier = 1.0
        }
        let seconds = Int32((value * multiplier).rounded())
        return max(1, min(86_400, seconds))
    }

    private static func applyTelegramAutolockTimeout(_ timeout: Int32?, context: MTMenuContext) {
        if let timeout, timeout > 0 {
            UserDefaults.standard.set(Int(timeout), forKey: MTExtrasAutolock.customAutolockDefaultsKey)
        } else {
            UserDefaults.standard.removeObject(forKey: MTExtrasAutolock.customAutolockDefaultsKey)
        }
        let key = applicationSpecificSharedDataKey(1)
        let _ = context.context.sharedContext.accountManager.transaction { tx -> Void in
            tx.updateSharedData(key, { currentEntry in
                var mirror = currentEntry?.get(MTAutolockPasscodeMirror.self)
                    ?? MTAutolockPasscodeMirror(
                        enableBiometricsInt: 0,
                        autolockTimeout: nil,
                        biometricsDomainState: nil,
                        shareBiometricsDomainState: nil
                    )
                mirror.autolockTimeout = timeout
                return SharedPreferencesEntry(mirror)
            })
        }.startStandalone()
        if let timeout {
            context.presentToast("Автоблокировка: \(MTExtrasAutolock.formatTimeoutTitle(timeout))")
        } else {
            context.presentToast("Автоблокировка отключена")
        }
    }

    private static func presentAutolockPicker(context: MTMenuContext) {
        let presets: [(title: String, seconds: Int32?)] = [
            ("Отключена", nil),
            ("1 сек", 1),
            ("5 сек", 5),
            ("15 сек", 15),
            ("30 сек", 30),
            ("1 мин", 60),
            ("5 мин", 5 * 60),
            ("15 мин", 15 * 60),
            ("1 час", 60 * 60),
            ("4 часа", 4 * 60 * 60)
        ]
        var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = presets.map { item in
            return (item.title, false, {
                MTExtrasAutolock.applyTelegramAutolockTimeout(item.seconds, context: context)
            })
        }
        buttons.append(("Свой ввод (сек / мин / ч)…", false, {
            let currentStr = MTExtrasAutolock.customTimeoutSeconds.map { "\($0)с" } ?? ""
            context.presentPrompt(
                title: "Свой интервал автоблокировки",
                subtitle: "Введите число с единицей: например 10с, 45с, 2м, 20м, 1.5ч (или просто секунды):",
                value: currentStr,
                placeholder: "30с / 5м / 2ч",
                characterLimit: 24,
                apply: { raw in
                    guard let parsed = MTExtrasAutolock.parseCustomSeconds(raw) else {
                        context.presentToast("Неверный формат. Пример: 15с, 3м или 2ч")
                        return
                    }
                    MTExtrasAutolock.applyTelegramAutolockTimeout(parsed, context: context)
                }
            )
        }))
        context.presentActionSheet(
            title: "Автоблокировка приложения",
            buttons: buttons
        )
    }

    static func register() {
        MTPasscodeUIHooks.autolockValues.register({ values in
            var result = values.filter { $0 != 0 }
            result.append(contentsOf: MTExtrasAutolock.presetTimeouts)
            if let custom = MTExtrasAutolock.customTimeoutSeconds {
                result.append(custom)
            }
            return [0] + Set(result).sorted()
        }, order: -100)

        // Before MTPasscodeExtras: formats seconds, minutes, hours, and custom mixed intervals accurately.
        MTPasscodeUIHooks.autolockTitle.register({ timeout in
            if timeout <= 0 {
                return nil
            }
            return MTExtrasAutolock.formatTimeoutTitle(timeout)
        }, order: -100)

        // Granular auto-lock picker + custom input right inside Security › Passcode options.
        MTMenuRegistry.register(MTMenuRow(
            id: "extras.autolockGranular",
            section: MTExtrasMenu.passcodeOptionsSection,
            order: 9100,
            title: { "Интервал автоблокировки (1с – 4ч / свой)" },
            subtitle: { "Пресеты 1с / 5с / 15с / 30с / 1м / 5м / 15м / 1ч / 4ч или свой ввод" },
            kind: .action({ context in
                MTExtrasAutolock.presentAutolockPicker(context: context)
            }),
            searchKeywords: { ["автоблокировка", "таймер", "секунд", "минут", "часов", "autolock", "пароль"] },
            label: { _ in
                if let custom = MTExtrasAutolock.customTimeoutSeconds {
                    return MTExtrasAutolock.formatShortLabel(custom)
                }
                return "Выбрать"
            }
        ))
    }
}
