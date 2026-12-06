import Foundation
import UIKit
import SwiftSignalKit
import AccountContext
import Display
import ItemListUI
import MTHooks
import MTSettingsUI
import MTAppearance

/// Native iOS 27 glass Feature Showcase ("Витрина топ-фич MediaTok") giving 1-tap access
/// to flagship visual, wallet, security, userbot, and utility capabilities without memorizing dot-commands.
public enum MTFeatureShowcase {
    public static func register() {
        MTChatScreenHooks.willSendText.register({ request, _ in
            let trimmed = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if trimmed == ".showcase" || trimmed == ".top" {
                request.replace(ChatTextInputState())
                let ctx = request.context
                DispatchQueue.main.async {
                    MTFeatureShowcase.present(context: ctx, menuContext: nil)
                }
                return true
            }
            return false
        }, order: 42)
    }

    public static func present(context: AccountContext, menuContext: MTMenuContext? = nil) {
        let revision = ValuePromise<Int>(0, ignoreRepeated: false)
        let revBox = Atomic<Int>(value: 0)
        weak var controllerRef: ItemListController?

        let bump: () -> Void = {
            let next = revBox.modify { $0 + 1 }
            revision.set(next)
        }

        let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
        |> map { _ -> MTNativeScreenModel in
            var screen = MTNativeScreenModel(title: "Витрина MediaTok")

            // Section 0: iOS 27 Visual & Liquid Glass
            var visualRows: [MTNativeRow] = [
                MTNativeRow(id: "sc.h.visual", kind: .header("Визуал iOS 27 и Liquid Glass")),
                MTNativeRow(
                    id: "sc.liquidHeader",
                    kind: .toggle(
                        title: "Перелив шапки Liquid Glass (iOS 27)",
                        value: MTMediaTokWave24Tools.isLiquidHeaderEnabled,
                        enabled: true
                    )
                ),
                MTNativeRow(
                    id: "sc.shaders",
                    kind: .disclosure(
                        title: "GPU-шейдеры Metal и 3D-параллакс",
                        label: MTMediaTokWave21Tools.activeShaderSummaryLabel(),
                        icon: .system("sparkles.tv"),
                        enabled: true
                    )
                )
            ]
            screen.toggle["sc.liquidHeader"] = { enabled in
                MTMediaTokWave24Tools.setLiquidHeaderEnabled(enabled)
                mtPresentNativeToast(
                    context: context,
                    from: controllerRef,
                    text: enabled ? "Перелив шапки Liquid Glass включён" : "Перелив шапки выключен"
                )
                bump()
            }
            screen.tap["sc.shaders"] = {
                MTMediaTokWave21Tools.presentShaderStudio(context: context, peerId: nil)
            }

            if let mCtx = menuContext {
                visualRows.append(MTNativeRow(
                    id: "sc.liquidUi",
                    kind: .disclosure(
                        title: "Интерфейс, Галочки и Видео 4K 60fps",
                        label: "Студия",
                        icon: .system("slider.horizontal.3"),
                        enabled: true
                    )
                ))
                visualRows.append(MTNativeRow(
                    id: "sc.discordProfile",
                    kind: .disclosure(
                        title: "Discord-профиль 4K, Музыка и Steam",
                        label: "Редактор",
                        icon: .system("person.crop.circle.badge.checkmark"),
                        enabled: true
                    )
                ))
                screen.tap["sc.liquidUi"] = {
                    MTMediaTokLiquidUI.presentStudio(context: mCtx)
                }
                screen.tap["sc.discordProfile"] = {
                    MTMediaTokDiscordProfile.presentOwnEditor(context: mCtx)
                }
            }
            visualRows.append(MTNativeRow(
                id: "sc.f.visual",
                kind: .footer("Liquid Glass и Metal-шейдеры также всегда доступны в Оформление → Тема и фон.")
            ))

            // Section 1: Crypto Wallets & Finance
            let portfolio = MTMediaTokWave28Wallets.totalCombinedVisualPortfolio()
            let portfolioLabel = String(format: "$%.0f", portfolio.usd)
            let financeRows: [MTNativeRow] = [
                MTNativeRow(id: "sc.h.finance", kind: .header("Кошельки, NFT и Финансы")),
                MTNativeRow(
                    id: "sc.wallets",
                    kind: .disclosure(
                        title: "Кошельки Gram • CryptoBot • xRocket",
                        label: portfolioLabel,
                        icon: .system("diamond.fill"),
                        enabled: true
                    )
                ),
                MTNativeRow(
                    id: "sc.p2p",
                    kind: .disclosure(
                        title: "Финансовый хаб и P2P-курсы (.finance)",
                        label: "Курсы",
                        icon: .system("banknote"),
                        enabled: true
                    )
                )
            ]
            screen.tap["sc.wallets"] = {
                MTMediaTokWave28Wallets.presentMultiWalletsHub(context: context, peerId: nil, from: controllerRef)
            }
            screen.tap["sc.p2p"] = {
                MTMediaTokWave27Tools.presentFinanceAndP2PHub(context: context, peerId: nil, from: controllerRef)
            }

            // Section 2: Security, Proxies & Userbot
            let secRows: [MTNativeRow] = [
                MTNativeRow(id: "sc.h.sec", kind: .header("Безопасность, Прокси и Юзербот")),
                MTNativeRow(
                    id: "sc.proxies",
                    kind: .disclosure(
                        title: "Встроенные рабочие прокси (1 тап)",
                        label: "MTProto",
                        icon: .system("antenna.radiowaves.left.and.right"),
                        enabled: true
                    )
                ),
                MTNativeRow(
                    id: "sc.lockdown",
                    kind: .disclosure(
                        title: "Защита сессий 777000 и Lockdown",
                        label: "Щит",
                        icon: .system("lock.shield"),
                        enabled: true
                    )
                ),
                MTNativeRow(
                    id: "sc.wave26",
                    kind: .disclosure(
                        title: "Юзербот, Розыгрыши и Админ-лог (.wave26)",
                        label: "Хаб",
                        icon: .system("bolt.shield"),
                        enabled: true
                    )
                ),
                MTNativeRow(
                    id: "sc.wave27",
                    kind: .disclosure(
                        title: "MediaTok Pro, Локальный ИИ и Webtoon (.wave27)",
                        label: "Pro",
                        icon: .system("crown"),
                        enabled: true
                    )
                )
            ]
            screen.tap["sc.proxies"] = {
                MTMediaTokWave26Tools.presentBuiltInProxiesScreen(context: context)
            }
            screen.tap["sc.lockdown"] = {
                MTMediaTokWave26Tools.presentSessionLockdownScreen(context: context)
            }
            screen.tap["sc.wave26"] = {
                MTMediaTokWave26Tools.presentWave26Hub(context: context, peerId: nil)
            }
            screen.tap["sc.wave27"] = {
                MTMediaTokWave27Tools.presentWave27Hub(context: context, peerId: nil, from: controllerRef)
            }

            // Section 3: Tools, Vault & Updates
            var toolsRows: [MTNativeRow] = [
                MTNativeRow(id: "sc.h.tools", kind: .header("Инструменты и Обновления"))
            ]
            if let mCtx = menuContext {
                let vaultCount = MTStickerVaultStore.shared.count
                toolsRows.append(MTNativeRow(
                    id: "sc.vault",
                    kind: .disclosure(
                        title: "Сейф стикеров и ИИ-поиск (/s, Wi-Fi)",
                        label: vaultCount > 0 ? "\(vaultCount)" : "Открыть",
                        icon: .system("face.smiling"),
                        enabled: true
                    )
                ))
                screen.tap["sc.vault"] = {
                    MTMediaTokStickerVault.presentManagerFromMenu(context: mCtx)
                }
            }
            toolsRows.append(MTNativeRow(
                id: "sc.spotlight",
                kind: .disclosure(
                    title: "Палитра всех команд MediaTok (.cmd)",
                    label: "Поиск",
                    icon: .system("magnifyingglass"),
                    enabled: true
                )
            ))
            toolsRows.append(MTNativeRow(
                id: "sc.update",
                kind: .disclosure(
                    title: "Центр обновлений MediaTok",
                    label: "b\(MTMediaTokWave7Tools.currentBuildNumber)",
                    icon: .system("arrow.down.circle"),
                    enabled: true
                )
            ))
            toolsRows.append(MTNativeRow(
                id: "sc.f.tools",
                kind: .footer("Открыть эту витрину из любого чата можно командой .showcase или .top.")
            ))
            screen.tap["sc.spotlight"] = {
                MTMediaTokWave7Tools.presentSpotlightPalette(accountContext: context, menuContext: menuContext)
            }
            screen.tap["sc.update"] = {
                MTMediaTokWave9Tools.presentUpdateCenter(context: context)
            }

            screen.sections = [visualRows, financeRows, secRows, toolsRows]
            return screen
        }

        let controller = mtMakeNativeListController(context: context, model: modelSignal)
        controllerRef = controller
        if let mCtx = menuContext, mCtx.navigationController != nil {
            mCtx.push(controller)
        } else {
            mtPushNativeController(controller, context: context)
        }
    }
}
