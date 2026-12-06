import Foundation
import UIKit
import AccountContext
import MTCore
import MTSettingsUI
import MTAppearance

/// Entry point of the independent MTPowerSuite feature module (Waves 26–28 + Feature Showcase UI).
/// Called once on the main thread from `MTFeatures.registerAll()`, right after `MTAppearanceModule.register()`.
public enum MTPowerSuiteModule {
    public static func register() {
        assert(Thread.isMainThread)

        MTMediaTokWave26Tools.register()
        MTMediaTokWave27Tools.register()
        MTMediaTokWave28Wallets.register()
        MTAIPipelineSuite.register()
        MTFeatureShowcase.register()

        MTPowerSuiteModule.registerMenuRows()
        MTPowerSuiteModule.registerSpotlightAndHelp()
    }

    private static func registerMenuRows() {
        let rootMediaTokSection = MTMenuSectionID("root.mediatokStudio")

        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.showcase",
            section: rootMediaTokSection,
            order: 25,
            title: { "Витрина топ-фич MediaTok" },
            subtitle: { "Liquid Glass, Metal-шейдеры, Кошельки, Юзербот, Защита 777000 и Профиль 4K в 1 тап" },
            icon: .system("sparkles"),
            kind: .action({ context in
                MTFeatureShowcase.present(context: context.context, menuContext: context)
            }),
            searchKeywords: { ["витрина", "топ", "фичи", "showcase", "старт", "гид", "liquid", "glass", "shaders", "wallets"] },
            label: { _ in "Топ" }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.wave26Bot",
            section: rootMediaTokSection,
            order: 500,
            title: { "Юзербот, Админ-лог и Защита 777000" },
            subtitle: { "Розыгрыши, .typewriter, .livemirror, .hidetag, .purge, .adminlog, Lockdown" },
            icon: .system("bolt.shield"),
            kind: .action({ context in
                MTMediaTokWave26Tools.presentWave26Hub(context: context.context, peerId: nil)
            }),
            searchKeywords: { ["юзербот", "adminlog", "777000", "lockdown", "локдаун", "защита", "сессии", "сессия", "кикает", "автосброс", "giveaways", "purge", "vip", "phantom", "wave26"] }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.sessionLockdownDirect",
            section: rootMediaTokSection,
            order: 510,
            title: { "Защита сессий 777000 и Session Lockdown" },
            subtitle: { "Сторож кодов входа, авто-сброс чужих сессий, пауза и белый список" },
            icon: .system("lock.shield"),
            kind: .action({ context in
                MTMediaTokWave26Tools.presentSessionLockdownScreen(context: context.context)
            }),
            searchKeywords: { ["защита", "сессии", "сессия", "lockdown", "локдаун", "777000", "сторож", "кикает", "сброс", "вайтлист", "белый список"] }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.aiPipeline",
            section: rootMediaTokSection,
            order: 550,
            title: { "ИИ-Шлюз, Квоты, Стиль и Лид-Агент" },
            subtitle: { "Склейка серий, песочница инъекций, лимиты NanoUSD, двойник стиля и карантин лидов" },
            icon: .system("cpu"),
            kind: .action({ context in
                MTAIPipelineSuite.presentHub(context: context.context, peerId: nil)
            }),
            searchKeywords: { ["ai", "ии", "квоты", "лимиты", "бюджет", "openai", "anthropic", "gemini", "deepseek", "openrouter", "ollama", "стиль", "lora", "черновик", "лиды", "карантин", "инъекции", "склейка", "4505", "4518", "4527", "4532", "4536"] },
            label: { _ in
                let snap = MTAIFirewall.shared.todaySpendSnapshot()
                let cfg = MTAIFirewall.shared.currentConfig()
                return MTNanoUsdMath.formatNanoUsd(snap.spentNano, currency: cfg.displayCurrency, rubRate: cfg.usdToRubRate, eurRate: cfg.usdToEurRate)
            }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.wave27Pro",
            section: rootMediaTokSection,
            order: 600,
            title: { "MediaTok Pro, Финансы, ИИ и Webtoon" },
            subtitle: { "Ed25519 God-Mode, P2P, вишлист, Vision-защита скринов, OLED и лента" },
            icon: .system("crown"),
            kind: .action({ context in
                MTMediaTokWave27Tools.presentWave27Hub(context: context.context, peerId: nil)
            }),
            searchKeywords: { ["pro", "godmode", "финансы", "p2p", "wishlist", "mindmap", "webtoon", "localai", "wave27"] }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.wave28Wallets",
            section: rootMediaTokSection,
            order: 700,
            title: { "Кошельки Gram, CryptoBot и xRocket" },
            subtitle: { "Визуал + Рил балансы, чеки via @gram / @send / @xrocket, TonAPI и Pay API" },
            icon: .system("diamond.fill"),
            kind: .action({ context in
                MTMediaTokWave28Wallets.presentMultiWalletsHub(context: context.context, peerId: nil)
            }),
            searchKeywords: { ["gram", "cryptobot", "send", "xrocket", "wallets", "кошелек", "кошельки", "чек", "ton", "usdt", "wave28"] },
            label: { _ in
                let tot = MTMediaTokWave28Wallets.totalCombinedVisualPortfolio()
                return String(format: "$%.0f", tot.usd)
            }
        ))
    }

    private static func registerSpotlightAndHelp() {
        MTMediaTokWave7Tools.registerExtraSpotlightItemsProvider { ctx, runAfterDismiss in
            return [
                MTSpotlightCommandItem(
                    symbol: "sparkles",
                    tint: UIColor(red: 0.45, green: 0.72, blue: 1.0, alpha: 1.0),
                    title: "Витрина топ-фич MediaTok (.showcase)",
                    subtitle: "Быстрый доступ к Liquid Glass, Metal-шейдерам, кошелькам, защите 777000 и прокси",
                    keywords: "showcase top витрина топ фичи старт liquid glass shaders",
                    action: {
                        runAfterDismiss {
                            MTFeatureShowcase.present(context: ctx, menuContext: nil)
                        }
                    }
                ),
                MTSpotlightCommandItem(
                    symbol: "bolt.shield.fill",
                    tint: UIColor(red: 0.30, green: 0.78, blue: 1.0, alpha: 1.0),
                    title: "Юзербот, Админ-лог и Защита 777000 (.wave26)",
                    subtitle: "Розыгрыши, .typewriter, .livemirror, .hidetag, .purge, .adminlog, Lockdown",
                    keywords: "wave26 юзербот розыгрыши giveaways livemirror hidetag purge adminlog 777000 lockdown killbio собачки vip phantom",
                    action: {
                        runAfterDismiss {
                            MTMediaTokWave26Tools.presentWave26Hub(context: ctx, peerId: nil)
                        }
                    }
                ),
                MTSpotlightCommandItem(
                    symbol: "cpu",
                    tint: UIColor(red: 0.38, green: 0.78, blue: 0.96, alpha: 1.0),
                    title: "ИИ-Шлюз, Квоты, Стиль и Лид-Агент (.aifirewall / .leads)",
                    subtitle: "Контроль центов API, защита от Prompt Injection, черновики стиля и карантин лидов",
                    keywords: "aifirewall aipipeline quota styletwin leads quarantine квоты бюджет лиды карантин стиль инъекции склейка",
                    action: {
                        runAfterDismiss {
                            MTAIPipelineSuite.presentHub(context: ctx, peerId: nil)
                        }
                    }
                ),
                MTSpotlightCommandItem(
                    symbol: "crown.fill",
                    tint: UIColor(red: 0.98, green: 0.76, blue: 0.22, alpha: 1.0),
                    title: "MediaTok Pro, Финансы, ИИ и Webtoon (.wave27)",
                    subtitle: "Ed25519 God-Mode, P2P, вишлист, Vision-защита, Mind-Map, лента",
                    keywords: "wave27 pro godmode ed25519 финансы finance p2p wishlist mindmap localai webtoon oled",
                    action: {
                        runAfterDismiss {
                            MTMediaTokWave27Tools.presentWave27Hub(context: ctx, peerId: nil)
                        }
                    }
                ),
                MTSpotlightCommandItem(
                    symbol: "wallet.pass.fill",
                    tint: UIColor(red: 0.24, green: 0.84, blue: 0.98, alpha: 1.0),
                    title: "Мульти-кошельки Gram • CryptoBot • xRocket (.wallets)",
                    subtitle: "Единый хаб Визуал + Рил кошельков, курсы $ / ₽, TonAPI v2 и история чеков",
                    keywords: "wallets wallet кошельки портфель gram cryptobot send xrocket ton usdt чек wave28",
                    action: {
                        runAfterDismiss {
                            MTMediaTokWave28Wallets.presentMultiWalletsHub(context: ctx, peerId: nil)
                        }
                    }
                ),
                MTSpotlightCommandItem(
                    symbol: "diamond.fill",
                    tint: UIColor(red: 0.36, green: 0.76, blue: 1.0, alpha: 1.0),
                    title: "💎 Кошелёк Gram (@gram — Визуал + Рил) (.gram)",
                    subtitle: "Балансы GRAM/TON/USDT, чек via @gram в чат, On-Chain TonAPI v2 и перевод по БИО",
                    keywords: "gram кошелек грам ton usdt чек via @gram tonapi wave28",
                    action: {
                        runAfterDismiss {
                            MTMediaTokWave28Wallets.presentProviderWallet(context: ctx, provider: .gram, peerId: nil)
                        }
                    }
                ),
                MTSpotlightCommandItem(
                    symbol: "paperplane.circle.fill",
                    tint: UIColor(red: 0.22, green: 0.68, blue: 1.0, alpha: 1.0),
                    title: "🦋 CryptoBot @send (Визуал + Рил) (.send)",
                    subtitle: "USDT/TON/BTC/ETH/GRAM/NOT, P2P 99.8%, чек via @send и Crypto Pay API createCheck",
                    keywords: "send cryptobot криптобот чек via @send cryptopay p2p usdt btc ton wave28",
                    action: {
                        runAfterDismiss {
                            MTMediaTokWave28Wallets.presentProviderWallet(context: ctx, provider: .cryptoBot, peerId: nil)
                        }
                    }
                ),
                MTSpotlightCommandItem(
                    symbol: "flame.circle.fill",
                    tint: UIColor(red: 1.0, green: 0.46, blue: 0.24, alpha: 1.0),
                    title: "🚀 xRocket @xrocket (Визуал + Рил) (.xrocket)",
                    subtitle: "TON/USDT/XROCK/GRAM/TRX, мульти-чеки via @xrocket и Rocket Pay API multi-cheque",
                    keywords: "xrocket рокет мультичек чек via @xrocket rocketpay xrock ton trx wave28",
                    action: {
                        runAfterDismiss {
                            MTMediaTokWave28Wallets.presentProviderWallet(context: ctx, provider: .xRocket, peerId: nil)
                        }
                    }
                )
            ]
        }

        MTMediaTokWave25Tools.registerExtraHelpCommandsProvider {
            var cmds: [(String, String)] = [
                (".showcase", "Витрина топ-фич MediaTok iOS (Liquid Glass, шейдеры, кошельки, защита)")
            ]
            cmds.append(contentsOf: MTMediaTokWave26Tools.helpCommands())
            cmds.append(contentsOf: MTMediaTokWave27Tools.helpCommands())
            cmds.append(contentsOf: MTMediaTokWave28Wallets.helpCommands())
            return cmds
        }
    }
}
