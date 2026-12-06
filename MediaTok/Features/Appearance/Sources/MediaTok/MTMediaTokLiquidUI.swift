import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramPresentationData
import AccountContext
import ItemListUI
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings
import MTFeaturesShared

/// Clean Chat Interface Studio: Zero-Bloat 1-Tap Preset (#110) and Compact Density (#107).
public enum MTMediaTokLiquidUI {
    static let liquidPresetKey = "mediatok.liquid_glass.preset.v1"
    static let zeroBloatKey = "mediatok.ui.zero_bloat.v1"
    static let compactModeKey = "mediatok.ui.compact_mode.v1"
    static let checkmarkStyleKey = "mediatok.checkmarks.style.v1"
    static let video4k60Key = "mediatok.video.4k60.v1"
    private static let smearMigrationKey = "mediatok.liquid_glass.cleaned.v2"
    private static let checkStyleMigrationKey = "mediatok.checkmarks.migrated.b3881"

    static func register() {
        // Auto-heal broken edge blur/cyan smear from legacy Liquid Glass presets
        if !UserDefaults.standard.bool(forKey: MTMediaTokLiquidUI.smearMigrationKey) {
            UserDefaults.standard.set(true, forKey: MTMediaTokLiquidUI.smearMigrationKey)
            if MTMediaTokLiquidUI.currentLiquidPreset != "off" {
                UserDefaults.standard.set("off", forKey: MTMediaTokLiquidUI.liquidPresetKey)
                DispatchQueue.main.async {
                    MTMediaTokLiquidUI.applyMediaTokGlobalSettings([
                        "appearance.edges.style": MTEdgeStyle.off.rawValue,
                        "appearance.edges.color": ""
                    ])
                    MTThemeHooks.invalidate()
                }
            }
        }
        // Migrate legacy UserDefaults checkmark style into MTAppearanceSettings.checkmarkStyle (and drop removed PNG style)
        if !UserDefaults.standard.bool(forKey: MTMediaTokLiquidUI.checkStyleMigrationKey) {
            UserDefaults.standard.set(true, forKey: MTMediaTokLiquidUI.checkStyleMigrationKey)
            if let legacy = UserDefaults.standard.string(forKey: MTMediaTokLiquidUI.checkmarkStyleKey) {
                if legacy == "minimal" {
                    MTAppearanceSettings.checkmarkStyle.set("minimal")
                } else {
                    MTAppearanceSettings.checkmarkStyle.set("default")
                }
                UserDefaults.standard.removeObject(forKey: MTMediaTokLiquidUI.checkmarkStyleKey)
                DispatchQueue.main.async {
                    MTThemeHooks.invalidate()
                }
            }
        }
    }

    static var currentLiquidPreset: String {
        return UserDefaults.standard.string(forKey: MTMediaTokLiquidUI.liquidPresetKey) ?? "off"
    }

    static var isZeroBloatEnabled: Bool {
        return UserDefaults.standard.bool(forKey: MTMediaTokLiquidUI.zeroBloatKey)
    }

    static var isCompactModeEnabled: Bool {
        return UserDefaults.standard.bool(forKey: MTMediaTokLiquidUI.compactModeKey)
    }

    static var isVideo4k60Enabled: Bool {
        if UserDefaults.standard.object(forKey: MTMediaTokLiquidUI.video4k60Key) == nil { return true }
        return UserDefaults.standard.bool(forKey: MTMediaTokLiquidUI.video4k60Key)
    }

    static func readMediaTokGlobalBool(_ key: String, fallback: Bool) -> Bool {
        let data = MTSettingsStore.shared.exportData(accounts: [])
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let global = obj["global"] as? [String: Any],
              let val = global[key] as? Bool else {
            return fallback
        }
        return val
    }

    static func readMediaTokGlobalDouble(_ key: String, fallback: Double) -> Double {
        let data = MTSettingsStore.shared.exportData(accounts: [])
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let global = obj["global"] as? [String: Any] else {
            return fallback
        }
        if let val = global[key] as? Double {
            return val
        }
        if let val = global[key] as? NSNumber {
            return val.doubleValue
        }
        return fallback
    }

    static func applyMediaTokGlobalSettings(_ values: [String: Any]) {
        let root: [String: Any] = [
            "format": "mediatok.settings",
            "version": 1,
            "global": values,
            "appGroup": [:] as [String: Any],
            "accounts": [:] as [String: Any]
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: root, options: []),
              let diff = try? MTSettingsStore.shared.importPreview(data) else {
            return
        }
        MTSettingsStore.shared.applyImport(diff)
    }

    static func setLiquidPreset(_ presetId: String) {
        UserDefaults.standard.set("off", forKey: MTMediaTokLiquidUI.liquidPresetKey)
        MTMediaTokLiquidUI.applyMediaTokGlobalSettings([
            "appearance.edges.style": MTEdgeStyle.off.rawValue,
            "appearance.edges.color": "",
            "appearance.bubbles.backgroundOpacity": 100.0,
            "appearance.bubbles.outlineOpacity": 0.0
        ])
        MTThemeHooks.invalidate()
    }

    static func setZeroBloatEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: MTMediaTokLiquidUI.zeroBloatKey)
        MTMediaTokLiquidUI.applyMediaTokGlobalSettings([
            "interface.chatList.hideStories": enabled,
            "interface.chatList.hideStoryRings": enabled,
            "interface.chatList.hideProxySponsor": enabled,
            "appearance.profile.hideStarRating": enabled,
            "appearance.messages.hideViewCounts": enabled,
            "appearance.messages.hideChannelComments": enabled,
            "appearance.theme.hideSeparators": enabled
        ])
        MTThemeHooks.invalidate()
    }

    static func setCompactModeEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: MTMediaTokLiquidUI.compactModeKey)
        MTMediaTokLiquidUI.applyMediaTokGlobalSettings([
            "interface.chatList.compact": enabled,
            "interface.chatList.previewLines": enabled ? "1" : "2",
            "interface.chatList.rowScale": enabled ? "85" : "100",
            "interface.chatList.avatarScale": enabled ? "85" : "100",
            "appearance.bubbles.editor": enabled,
            "appearance.bubbles.padding": enabled ? 7.0 : 11.0,
            "appearance.bubbles.hideTails": enabled
        ])
        MTThemeHooks.invalidate()
    }

    static func setVideo4k60Enabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: MTMediaTokLiquidUI.video4k60Key)
    }

    public static func presentStudio(context: MTMenuContext) {
        let controller = MTMediaTokLiquidUI.makeStudioController(accountContext: context.context)
        if context.navigationController != nil {
            context.push(controller)
        } else {
            mtPushNativeController(controller, context: context.context)
        }
    }

    static func makeStudioController(accountContext: AccountContext) -> ItemListController {
        let revision = ValuePromise<Int>(0, ignoreRepeated: false)
        var revCount = 0
        let bump: () -> Void = {
            revCount += 1
            revision.set(revCount)
        }

        weak var weakController: ItemListController?
        let modelSignal: Signal<MTNativeScreenModel, NoError> = combineLatest(revision.get(), MTSettingsStore.shared.revision)
        |> map { _, _ -> MTNativeScreenModel in
            var screen = MTNativeScreenModel(title: "Интерфейс")

            let zeroBloat = MTMediaTokLiquidUI.isZeroBloatEnabled
            let compact = MTMediaTokLiquidUI.isCompactModeEnabled

            screen.sections.append([
                MTNativeRow(id: "ui.header", kind: .header("Чистый интерфейс и плотность")),
                MTNativeRow(id: "ui.zeroBloat", kind: .toggle(title: "Zero-Bloat", value: zeroBloat, enabled: true)),
                MTNativeRow(id: "ui.compact", kind: .toggle(title: "Компактный режим чатов", value: compact, enabled: true)),
                MTNativeRow(id: "ui.footer", kind: .footer("Zero-Bloat скрывает истории, кольца, звёздный рейтинг, спонсоров прокси, счётчики просмотров и разделители. Стиль галочек перенесён в раздел Дизайн, а счётчик символов — в Сообщения."))
            ])

            screen.toggle["ui.zeroBloat"] = { isOn in
                MTMediaTokLiquidUI.setZeroBloatEnabled(isOn)
                bump()
                mtPresentNativeToast(context: accountContext, from: weakController, text: isOn ? "Режим Zero-Bloat включён" : "Режим Zero-Bloat выключен")
            }
            screen.toggle["ui.compact"] = { isOn in
                MTMediaTokLiquidUI.setCompactModeEnabled(isOn)
                bump()
                mtPresentNativeToast(context: accountContext, from: weakController, text: isOn ? "Компактный режим включён" : "Компактный режим выключен")
            }

            screen.sections.append([
                MTNativeRow(id: "ui.reset", kind: .action(title: "Сбросить настройки раздела", destructive: true, enabled: true))
            ])
            screen.tap["ui.reset"] = {
                mtPresentNativeAlert(
                    context: accountContext,
                    from: weakController,
                    title: "Сбросить настройки?",
                    text: "Вернуть стандартную плотность и видимость элементов интерфейса?",
                    confirmTitle: "Сбросить",
                    destructive: true,
                    confirmAction: {
                        MTMediaTokLiquidUI.setLiquidPreset("off")
                        MTMediaTokLiquidUI.setZeroBloatEnabled(false)
                        MTMediaTokLiquidUI.setCompactModeEnabled(false)
                        bump()
                        mtPresentNativeToast(context: accountContext, from: weakController, text: "Настройки сброшены по умолчанию")
                    }
                )
            }

            return screen
        }

        let controller = mtMakeNativeListController(context: accountContext, model: modelSignal)
        weakController = controller
        return controller
    }
}
