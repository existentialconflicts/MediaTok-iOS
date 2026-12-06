import Foundation
import UIKit
import Display
import ItemListUI
import TelegramPresentationData
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings
import MTFeaturesShared

/// The appearance rows of the MediaTok menu: tabs «Сообщения», «Тема и фон» and the
/// «Профиль» part of «Профиль и Настройки». Every setting has exactly one row; titles are computed
/// at display time; sliders write once, on release (the preview follows the finger).
enum MTAppearanceMenu {
    // Sections of «Сообщения».
    static let messagesBubbles = MTMenuSectionID("appearance.messages.bubbles")
    static let messagesChecks = MTMenuSectionID("appearance.messages.checkmarks")
    static let messagesStickers = MTMenuSectionID("appearance.messages.stickers")
    static let messagesInterface = MTMenuSectionID("appearance.messages.interface")
    static let messagesTopBar = MTMenuSectionID("appearance.messages.topBar")
    // Sections of «Тема и фон».
    static let themeEdges = MTMenuSectionID("appearance.themeBackground.edges")
    static let themeBackground = MTMenuSectionID("appearance.themeBackground.chatBackground")
    static let themeSnow = MTMenuSectionID("appearance.themeBackground.snow")
    // Sections of «Профиль и Настройки» (the «Настройки» part belongs to the interface feature).
    static let profileInfo = MTMenuSectionID("appearance.profileSettings.profile")
    static let profileActionButtons = MTMenuSectionID("appearance.profileSettings.actionButtons")
    static let profileBackground = MTMenuSectionID("appearance.profileSettings.profileBackground")
    // Sub-tab: Per-item profile menu & block visibility + templates + RAM quick controls.
    static let profileItemsTab = MTMenuTabID("appearance.profileItems")
    static let profileItemsTemplates = MTMenuSectionID("appearance.profileItems.templates")
    static let profileItemsMyProfile = MTMenuSectionID("appearance.profileItems.myProfile")
    static let profileItemsOtherProfile = MTMenuSectionID("appearance.profileItems.otherProfile")
    static let profileItemsQuick = MTMenuSectionID("appearance.profileItems.quick")
    static let profileItemsCrypto = MTMenuSectionID("appearance.profileItems.crypto")
    static let profileItemsMenu = MTMenuSectionID("appearance.profileItems.menu")
    static let profileItemsBlocks = MTMenuSectionID("appearance.profileItems.blocks")
    // The font tab.
    static let fontTab = MTMenuTabID("appearance.font")
    static let fontCustom = MTMenuSectionID("appearance.font.custom")
    static let fontBundled = MTMenuSectionID("appearance.font.bundled")
    static let fontSystem = MTMenuSectionID("appearance.font.systemDesigns")
    static let fontFamilies = MTMenuSectionID("appearance.font.families")
    // The stylish outgoing chat text font tab.
    static let chatFontTab = MTMenuTabID("appearance.chatFont")
    static let chatFontDisable = MTMenuSectionID("appearance.chatFont.disable")
    static let chatFontCyrillic = MTMenuSectionID("appearance.chatFont.cyrillic")
    static let chatFontMath = MTMenuSectionID("appearance.chatFont.math")
    // Apple / Google Perceptual Gradients & Bubble Studio sections.
    static let studioCustomSection = MTMenuSectionID("appearance.appleGoogleStudio.custom")
    static let studioModeSection = MTMenuSectionID("appearance.appleGoogleStudio.mode")
    static let studioAppleSection = MTMenuSectionID("appearance.appleGoogleStudio.apple")
    static let studioGoogleSection = MTMenuSectionID("appearance.appleGoogleStudio.google")
    static let studioStandardSection = MTMenuSectionID("appearance.appleGoogleStudio.standard")
    static let studioFontsSection = MTMenuSectionID("appearance.appleGoogleStudio.fonts")

    static func register() {
        MTAppearanceMenu.registerDesign()
        MTAppearanceMenu.registerMessages()
        MTAppearanceMenu.registerFont()
        MTAppearanceMenu.registerChatFont()
        MTAppearanceMenu.registerTheme()
        MTAppearanceMenu.registerAppleGoogleStudio()
        MTAppearanceMenu.registerProfile()
    }

    // MARK: «Дизайн» (Top-level category)

    private static func registerDesign() {
        let screen = MTMenuScreenID.category(.design)

        // 1. 4K Wallpapers (user photos only, zero presets)
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: .designWallpapers,
            screen: screen,
            order: 100,
            header: { "4K-обои чатов (без сжатия)" },
            footer: { _ in "Локальные 4K-обои из галереи iPhone без сжатия Telegram. Для отдельного чата открой «...» -> «Обои 4K»." }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.wallpaper4k.enabled",
            section: .designWallpapers,
            order: 100,
            title: { "Включить 4K-обои во всех чатах" },
            kind: .toggle(.global(MTAppearanceSettings.wallpaper4kEnabled)),
            isVisible: { _ in MTChatAestheticsCore.hasGlobalWallpaperFile }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.wallpaper4k.pick",
            section: .designWallpapers,
            order: 200,
            title: { "Выбрать и обрезать 4K-обои" },
            icon: .system("photo.on.rectangle.angled"),
            kind: .action({ context in
                let host = context.navigationController?.topViewController as? ViewController
                MTChatAestheticsStudio.presentGlobalWallpaperSheet(context: context.context, from: host)
            }),
            searchKeywords: { ["4к", "4k", "обои", "фон", "галерея", "wallpaper"] },
            label: { _ in
                if MTChatAestheticsCore.hasGlobalWallpaperFile {
                    if MTAppearanceSettings.wallpaper4kEnabled.value {
                        return MTChatAestheticsCore.peerWallpaperDimensionsText(peerIdInt64: nil) ?? "4K"
                    }
                    return "Выкл"
                }
                return "Выбрать"
            }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.wallpaper4k.softDim",
            section: .designWallpapers,
            order: 400,
            title: { "Мягкое затемнение фона под текст" },
            kind: .toggle(.global(MTAppearanceSettings.wallpaper4kSoftDim)),
            isVisible: { _ in MTChatAestheticsCore.hasGlobalWallpaperFile }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.wallpaper4k.remove",
            section: .designWallpapers,
            order: 500,
            title: { "Удалить глобальные 4K-обои" },
            kind: .action({ context in
                MTChatAestheticsCore.removeGlobalWallpaper4k()
                MTThemeHooks.invalidate()
                context.presentToast("Глобальные 4K-обои удалены")
            }),
            isVisible: { _ in MTChatAestheticsCore.hasGlobalWallpaperFile },
            isDestructive: true
        ))

        // 2. Liquid Glass, AMOLED Keyboard, Fonts (including Google Fonts) & Bubble Styles
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: .designMain,
            screen: screen,
            order: 200,
            header: { "Стекло, клавиатура и шрифты" }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.liquidGlass",
            section: .designMain,
            order: 100,
            title: { "Liquid Glass" },
            subtitle: { "Нативное стекло UIGlassEffect: прозрачный режим, оттенок и аудиоплеер" },
            icon: .system("drop.fill"),
            kind: .action({ context in
                MTMediaTokWave24Tools.presentLiquidGlassStudio(context: context.context)
            }),
            searchKeywords: { ["liquid", "glass", "ликвид", "гласс", "стекло", "прозрачный"] },
            label: { _ in
                UserDefaults.standard.bool(forKey: "mediatok.liquid_glass.clear.v1") ? "Прозрачный" : "Авто"
            }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.amoledKeyboard",
            section: .designMain,
            order: 200,
            title: { MTStrings.Appearance.Theme.amoledKeyboard },
            subtitle: { MTStrings.Appearance.Theme.amoledKeyboardInfo },
            icon: .system("keyboard"),
            kind: .toggle(.global(MTAppearanceSettings.amoledKeyboard))
        ))
        MTMenuRegistry.register(tab: MTMenuTabDescriptor(
            id: MTAppearanceMenu.fontTab,
            parent: screen,
            title: { MTStrings.Appearance.Font.title },
            searchKeywords: { [MTStrings.Appearance.Font.keywords, "google", "шрифт", "шрифты", "шрифт карты", "карта профиля"] }
        ), linkIn: .designMain, order: 300, subtitle: { MTStrings.Appearance.Font.subtitle }, icon: .bundle("Chat/Context Menu/FormatText"), label: { _ in
            return MTFonts.selectedDisplayName
        })
        MTMenuRegistry.register(tab: MTMenuTabDescriptor(
            id: MTAppearanceMenu.chatFontTab,
            parent: screen,
            title: { MTStrings.Appearance.ChatFont.title },
            searchKeywords: { [MTStrings.Appearance.ChatFont.keywords] }
        ), linkIn: .designMain, order: 350, subtitle: { MTStrings.Appearance.ChatFont.subtitle }, icon: .bundle("Chat/Context Menu/FormatText"), label: { _ in
            return MTChatTextFonts.selectedDisplayName
        })
        MTMenuRegistry.register(MTMenuRow(
            id: "design.bubbleStyles",
            section: .designMain,
            order: 400,
            title: { "Градиенты и стили бабблов" },
            subtitle: { "Конструктор OKLCH-тем и стили сообщений Apple / Google" },
            icon: .system("circle.lefthalf.filled"),
            kind: .action({ context in
                MTChatAestheticsStudio.presentStudio(context: context.context)
            }),
            searchKeywords: { ["градиент", "apple", "google", "стекло", "imessage", "gemini", "тема", "бабблы"] },
            label: { _ in MTChatAestheticsStudio.activeSummaryLabel }
        ))

        // 3. Checkmarks Style (3 clean styles: Telegram classic, Minimal dot with separate colors, Telegram Premium Emoji)
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: .designCheckmarks,
            screen: screen,
            order: 300,
            header: { "Стиль галочек" },
            footer: { _ in
                switch MTAppearanceSettings.checkmarkStyle.value {
                case "minimal":
                    return "Минимал-точка: выберите отдельные цвета для «Доставлено» и «Прочитано»."
                case "premium_emoji":
                    return "Выберите Telegram Premium-эмодзи раздельно для «Доставлено» и «Прочитано». Анимация работает на каждом видимом сообщении."
                default:
                    return "Классические галочки Telegram с возможностью выбрать собственные цвета."
                }
            }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.checkmarks.style",
            section: .designCheckmarks,
            order: 100,
            title: { "Стиль галочек" },
            icon: .system("checkmark.circle"),
            kind: .choice(.global(MTAppearanceSettings.checkmarkStyle), options: [
                MTMenuChoiceOption(value: "default", title: { "Классика Telegram" }),
                MTMenuChoiceOption(value: "minimal", title: { "Минимал-точка" }),
                MTMenuChoiceOption(value: "premium_emoji", title: { "Telegram Premium-эмодзи" })
            ]),
            searchKeywords: { [MTStrings.Appearance.Checkmarks.keywords, "галочки", "точка", "эмодзи", "premium"] }
        ))
        let isColorStyle: (MTMenuContext) -> Bool = { _ in
            MTAppearanceSettings.checkmarkStyle.value != "premium_emoji"
        }
        let isPremiumEmojiStyle: (MTMenuContext) -> Bool = { _ in
            MTAppearanceSettings.checkmarkStyle.value == "premium_emoji"
        }
        MTMenuRegistry.register(MTMenuRow(
            id: "design.checkmarks.unreadColor",
            section: .designCheckmarks,
            order: 200,
            title: { MTStrings.Appearance.Checkmarks.unreadColor },
            kind: .action({ context in
                MTColorPicker.present(context: context, setting: MTAppearanceSettings.unreadCheckColor, fallback: UIColor(rgb: 0x8E8E93))
            }),
            isVisible: isColorStyle,
            label: { _ in MTAppearanceMenu.colorLabel(MTAppearanceSettings.unreadCheckColor) }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.checkmarks.readColor",
            section: .designCheckmarks,
            order: 250,
            title: { MTStrings.Appearance.Checkmarks.readColor },
            kind: .action({ context in
                MTColorPicker.present(context: context, setting: MTAppearanceSettings.readCheckColor, fallback: UIColor(rgb: 0x34C759))
            }),
            isVisible: isColorStyle,
            label: { _ in MTAppearanceMenu.colorLabel(MTAppearanceSettings.readCheckColor) }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.checkmarks.unreadEmoji",
            section: .designCheckmarks,
            order: 300,
            title: { "Эмодзи «Доставлено»" },
            icon: .system("face.smiling"),
            kind: .action({ context in
                let onPick: (Int64) -> Void = { fileId in
                    MTAppearanceSettings.unreadCheckEmojiFileId.set(fileId)
                    MTThemeHooks.invalidate()
                    context.presentToast("Эмодзи «Доставлено» выбран")
                }
                let host = context.navigationController?.topViewController as? ViewController
                if !MTPremiumEmojiPickerHooks.open(context: context.context, from: host, onSelect: onPick) {
                    mtPresentPremiumEmojiPicker(context: context.context, title: "Эмодзи «Доставлено»", onSelect: onPick)
                }
            }),
            isVisible: isPremiumEmojiStyle,
            label: { _ in MTAppearanceSettings.unreadCheckEmojiFileId.value != 0 ? "Задан" : "Выбрать" }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.checkmarks.readEmoji",
            section: .designCheckmarks,
            order: 350,
            title: { "Эмодзи «Прочитано»" },
            icon: .system("face.smiling.inverse"),
            kind: .action({ context in
                let onPick: (Int64) -> Void = { fileId in
                    MTAppearanceSettings.readCheckEmojiFileId.set(fileId)
                    MTThemeHooks.invalidate()
                    context.presentToast("Эмодзи «Прочитано» выбран")
                }
                let host = context.navigationController?.topViewController as? ViewController
                if !MTPremiumEmojiPickerHooks.open(context: context.context, from: host, onSelect: onPick) {
                    mtPresentPremiumEmojiPicker(context: context.context, title: "Эмодзи «Прочитано»", onSelect: onPick)
                }
            }),
            isVisible: isPremiumEmojiStyle,
            label: { _ in MTAppearanceSettings.readCheckEmojiFileId.value != 0 ? "Задан" : "Выбрать" }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.checkmarks.inChatList",
            section: .designCheckmarks,
            order: 400,
            title: { MTStrings.Appearance.Checkmarks.inChatList },
            kind: .toggle(.global(MTAppearanceSettings.checkColorsInChatList))
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "design.checkmarks.reset",
            section: .designCheckmarks,
            order: 500,
            title: { MTStrings.Appearance.Checkmarks.reset },
            kind: .action({ _ in
                MTAppearanceSettings.readCheckColor.reset()
                MTAppearanceSettings.unreadCheckColor.reset()
                MTAppearanceSettings.readCheckEmojiFileId.reset()
                MTAppearanceSettings.unreadCheckEmojiFileId.reset()
                MTThemeHooks.invalidate()
            }),
            isVisible: { _ in
                !MTAppearanceSettings.readCheckColor.value.isEmpty
                    || !MTAppearanceSettings.unreadCheckColor.value.isEmpty
                    || MTAppearanceSettings.readCheckEmojiFileId.value != 0
                    || MTAppearanceSettings.unreadCheckEmojiFileId.value != 0
            },
            isDestructive: true
        ))
    }

    // MARK: Formats

    static func percent(_ value: Double) -> String {
        return MTStrings.Appearance.Common.percent(value: "\(Int(value.rounded()))")
    }

    static func points(_ value: Double) -> String {
        return MTStrings.Appearance.Common.points(value: "\(Int(value.rounded()))")
    }

    static func colorLabel(_ setting: MTSetting<String>) -> String {
        if let rgb = mtAppearanceParseColor(setting.value) {
            return "#" + mtAppearanceColorString(rgb)
        }
        return MTStrings.Appearance.Common.automatic
    }

    // MARK: «Сообщения»

    private static func registerMessages() {
        let tab = MTMenuTabID.appearanceMessages

        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.messages.preview",
            section: .preview(of: tab),
            order: 100,
            title: { "" },
            // Live: bubbles follow the sliders of the bubble editor while dragged (U6); the top bar
            // follows «Скрыть в шапке чата» (U7).
            kind: .preview(.miniChat(MTAppearancePreview.configuration(scope: "appearance.messages", overlays: false, content: { _ in
                var content = MTAppearancePreview.sampleContent()
                if content.messages.count > 1 {
                    // Shows the «edited» label, the time and the checkmarks the options change.
                    content.messages[1].isEdited = true
                }
                return content
            })))
        ))

        // Dedicated top quick-access MediaTok section on Root Settings screen (clean, zero duplicates).
        let rootMediaTokSection = MTMenuSectionID("root.mediatokStudio")
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: rootMediaTokSection,
            screen: .root,
            order: 100,
            header: { "MediaTok" }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.update",
            section: rootMediaTokSection,
            order: 50,
            title: { "Обновление" },
            subtitle: { "Проверить и установить новую версию MediaTok" },
            icon: .system("arrow.down.circle"),
            kind: .action({ context in
                MTMediaTokWave9Tools.presentUpdateCenter(context: context.context)
            }),
            searchKeywords: { ["обновление", "обновить", "версия", "update"] },
            label: { _ in "b\(MTMediaTokWave7Tools.currentBuildNumber)" }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.spotlight",
            section: rootMediaTokSection,
            order: 100,
            title: { "Палитра команд и инструментов" },
            subtitle: { "Быстрый поиск всех функций MediaTok (.cmd в чате)" },
            icon: .system("magnifyingglass"),
            kind: .action({ context in
                MTMediaTokWave7Tools.presentSpotlightPalette(accountContext: context.context, menuContext: context)
            }),
            searchKeywords: { ["spotlight", "cmd", "поиск", "палитра", "команды"] }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.appleGoogleStudio",
            section: rootMediaTokSection,
            order: 150,
            title: { "Градиенты и Стили Apple / Google" },
            subtitle: { "OKLCH-градиенты фона чата, конструктор тем и матовое стекло" },
            icon: .system("circle.lefthalf.filled"),
            kind: .action({ context in
                MTChatAestheticsStudio.presentStudio(context: context.context)
            }),
            searchKeywords: { ["градиент", "apple", "google", "стекло", "imessage", "gemini", "тема", "mesh"] },
            label: { _ in MTChatAestheticsStudio.activeSummaryLabel }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.personalColors",
            section: rootMediaTokSection,
            order: 175,
            title: { "Персональные цвета (фон за авой)" },
            subtitle: { "Свободная палитра цветов градиента шапки профиля вместо стандартных пресетов" },
            icon: .system("paintpalette"),
            kind: .action({ context in
                MTChatAestheticsStudio.presentPersonalProfileColors(context: context.context)
            }),
            searchKeywords: { ["персональные", "цвета", "ава", "профиль", "градиент", "палитра"] },
            label: { _ in MTAppearanceSettings.profilePersonalColorEnabled.value ? "Вкл" : nil }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.discordProfile",
            section: rootMediaTokSection,
            order: 200,
            title: { MTStrings.Appearance.DiscordProfile.title },
            subtitle: { MTStrings.Appearance.DiscordProfile.subtitle },
            icon: .system("person.crop.circle.badge.checkmark"),
            kind: .action({ context in
                MTMediaTokDiscordProfile.presentOwnEditor(context: context)
            }),
            searchKeywords: { [MTStrings.Appearance.DiscordProfile.keywords, "шрифт карты", "шрифт карточки", "карта профиля", "баннер", "мой профиль"] }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.liquidUi",
            section: rootMediaTokSection,
            order: 300,
            title: { "Интерфейс" },
            subtitle: { "Zero-Bloat и компактный режим чатов" },
            icon: .system("slider.horizontal.3"),
            kind: .action({ context in
                MTMediaTokLiquidUI.presentStudio(context: context)
            }),
            searchKeywords: { ["bloat", "интерфейс", "компакт"] }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "root.mediatok.stickerVault",
            section: rootMediaTokSection,
            order: 400,
            title: { "Сейф стикеров и ИИ-поиск" },
            subtitle: { "Команды /s и /s!, OCR и загрузка паков с ПК по Wi-Fi" },
            icon: .system("face.smiling"),
            kind: .action({ context in
                MTMediaTokStickerVault.presentManagerFromMenu(context: context)
            }),
            label: { _ in
                let c = MTStickerVaultStore.shared.count
                return c > 0 ? "\(c)" : nil
            }
        ))

        // Section Icon & Premium Emoji customizer in Appearance -> Icons (single canonical place).
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.icons.sectionIcons",
            section: .main(of: .appearanceIcons),
            order: 50,
            title: { "Иконки разделов и Премиум-эмодзи" },
            subtitle: { "Выбери Telegram Premium эмодзи, SF Symbol или картинку для каждого раздела" },
            icon: .system("paintpalette"),
            kind: .action({ context in
                mtPresentMenuIconStudio(context: context)
            }),
            searchKeywords: { ["иконки", "эмодзи", "премиум", "разделы", "кастом", "icons", "emoji"] },
            label: { _ in
                let n = MTCustomMenuIconStore.shared.customCount
                return n > 0 ? "\(n)" : "Custom"
            }
        ))

        // Bottom Bar / Tab Bar Editor (#110) -> Appearance -> Panels.
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.mediatok.bottomBar",
            section: .main(of: .appearancePanels),
            order: 100,
            title: { "Редактор нижнего бара" },
            subtitle: { "Пресеты таббара, скрыть звонки или контакты, парящий бар" },
            icon: .system("dock.rectangle"),
            kind: .action({ context in
                context.push(MTMediaTokWave6Tools.makeBottomBarStudioController(context: context.context))
            }),
            searchKeywords: { ["бар", "таббар", "низ", "панель", "минимал"] }
        ))

        // Anti-Screamer, Loud Bad Sounds & Moan Filter -> Media & Calls -> Voice.
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.mediatok.audioGuard",
            section: .main(of: .mediaVoice),
            order: 100,
            title: { MTStrings.Appearance.AudioGuard.title },
            subtitle: { MTStrings.Appearance.AudioGuard.subtitle },
            icon: .system("ear.badge.checkmark"),
            kind: .action({ context in
                MTMediaTokAudioGuard.presentSettings(context: context)
            }),
            searchKeywords: { [MTStrings.Appearance.AudioGuard.keywords] },
            label: { _ in
                return MTMediaTokAudioGuard.modeLabel
            }
        ))

        // Network, Proxies & Account Sync Hub -> More (right next to VPN & Built-in Proxies).
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.mediatok.wave3Hub",
            section: .moreTabs,
            order: 175,
            title: { "Сеть, Прокси и Синхронизация" },
            subtitle: { "Настройки прокси, клонирование на аккаунты, DoH" },
            icon: .system("network"),
            kind: .action({ context in
                MTMediaTokWave9Tools.presentWave3NetworkHub(context: context.context)
            }),
            searchKeywords: { ["vpn", "proxy", "аккаунты", "клон", "sync", "doh"] }
        ))

        // Dedicated Studios & Utilities section in More (keeps Appearance -> Messages 100% pure).
        let moreStudiosSection = MTMenuSectionID("more.mediatokStudios")
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: moreStudiosSection,
            screen: .category(.more),
            order: 250,
            header: { "Студии и Инструменты MediaTok" }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.langs.studio",
            section: moreStudiosSection,
            order: 100,
            title: { MTStrings.Appearance.LangStudio.title },
            subtitle: { MTStrings.Appearance.LangStudio.subtitle },
            icon: .system("globe"),
            kind: .action({ context in
                MTMediaTokLangs.presentStudio(context: context)
            }),
            searchKeywords: { [MTStrings.Appearance.LangStudio.keywords] },
            label: { _ in
                let n = MTMediaTokLangs.overrideCount
                return n > 0 ? "\(n)" : nil
            }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.mediatok.commands",
            section: moreStudiosSection,
            order: 200,
            title: { MTStrings.Appearance.Commands.title },
            subtitle: { MTStrings.Appearance.Commands.subtitle },
            icon: .system("terminal"),
            kind: .action({ context in
                MTMediaTokWave4Tools.presentHub(context: context)
            }),
            searchKeywords: { [MTStrings.Appearance.Commands.keywords] }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.mediatok.tiktokFeed",
            section: moreStudiosSection,
            order: 300,
            title: { "Вертикальная видео-лента каналов" },
            subtitle: { "Полноэкранный просмотр видео и кружков из подписок" },
            icon: .system("play.rectangle"),
            kind: .action({ context in
                let feed = MTTikTokFeedViewController(context: context.context, navigationController: context.navigationController)
                context.presentNative(feed)
            }),
            searchKeywords: { ["tiktok", "тикток", "лента", "видео", "reels", "shorts"] }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.mediatok.pdfScanSign",
            section: moreStudiosSection,
            order: 400,
            title: { "Примерочная, PDF, Лица и Погода" },
            subtitle: { "Sandbox профиля, сканер PDF, размытие лиц, погода города" },
            icon: .system("doc.text.viewfinder"),
            kind: .action({ context in
                MTMediaTokWave8Tools.presentWave2Studio(context: context.context)
            }),
            searchKeywords: { ["sandbox", "pdf", "скан", "подпись", "погода", "лица"] }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.mediatok.wave4Hub",
            section: moreStudiosSection,
            order: 500,
            title: { "Аналитика чата, ГС +15 dB и Mini Apps" },
            subtitle: { "График чата, топ постов, конструктор стикеров, Mini Apps" },
            icon: .system("chart.bar"),
            kind: .action({ context in
                MTMediaTokWave10Tools.presentWave4Hub(context: context.context, peerId: nil)
            }),
            searchKeywords: { ["аналитика", "график", "топ", "стикеры", "miniapps", "гс"] }
        ))

        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.mediatok.wave5EcosystemHub",
            section: moreStudiosSection,
            order: 600,
            title: { "Перевод по фото, 4K Апскейл и Утилиты" },
            subtitle: { "OCR-перевод картинок, 4K Real-ESRGAN, Magic Eraser, RSS" },
            icon: .system("wand.and.stars.inverse"),
            kind: .action({ context in
                MTMediaTokWave11Tools.presentWave5Hub(context: context.context, peerId: nil)
            }),
            searchKeywords: { ["ocr", "манга", "перевод", "ластик", "eraser", "upscale", "4k", "rss"] }
        ))

        // Bubbles.
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.messagesBubbles, screen: .tab(tab), order: 300, header: { MTStrings.Appearance.Bubbles.header }, footer: { _ in MTStrings.Appearance.Bubbles.footer }))
        let editorOn: (MTMenuContext) -> Bool = { _ in MTAppearanceSettings.bubbleEditor.value }
        MTMenuRegistry.register(MTMenuRow(id: "appearance.bubbles.editor", section: MTAppearanceMenu.messagesBubbles, order: 100, title: { MTStrings.Appearance.Bubbles.editor }, subtitle: { MTStrings.Appearance.Bubbles.editorInfo }, kind: .toggle(.global(MTAppearanceSettings.bubbleEditor)), searchKeywords: { [MTStrings.Appearance.Bubbles.keywords] }))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.bubbles.incomingRadius", section: MTAppearanceMenu.messagesBubbles, order: 200, title: { MTStrings.Appearance.Bubbles.incomingRadius }, kind: .slider(.global(MTAppearanceSettings.bubbleIncomingRadius), range: 0.0 ... 26.0, step: 1.0, format: MTAppearanceMenu.points), isVisible: editorOn))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.bubbles.outgoingRadius", section: MTAppearanceMenu.messagesBubbles, order: 300, title: { MTStrings.Appearance.Bubbles.outgoingRadius }, kind: .slider(.global(MTAppearanceSettings.bubbleOutgoingRadius), range: 0.0 ... 26.0, step: 1.0, format: MTAppearanceMenu.points), isVisible: editorOn))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.bubbles.padding", section: MTAppearanceMenu.messagesBubbles, order: 400, title: { MTStrings.Appearance.Bubbles.padding }, kind: .slider(.global(MTAppearanceSettings.bubblePadding), range: 0.0 ... 24.0, step: 1.0, format: MTAppearanceMenu.points), isVisible: editorOn))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.bubbles.width", section: MTAppearanceMenu.messagesBubbles, order: 500, title: { MTStrings.Appearance.Bubbles.width }, kind: .slider(.global(MTAppearanceSettings.bubbleWidth), range: 40.0 ... 100.0, step: 5.0, format: MTAppearanceMenu.percent), isVisible: editorOn))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.bubbles.backgroundOpacity", section: MTAppearanceMenu.messagesBubbles, order: 600, title: { MTStrings.Appearance.Bubbles.backgroundOpacity }, kind: .slider(.global(MTAppearanceSettings.bubbleBackgroundOpacity), range: 0.0 ... 100.0, step: 5.0, format: MTAppearanceMenu.percent), isVisible: editorOn))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.bubbles.outlineOpacity", section: MTAppearanceMenu.messagesBubbles, order: 700, title: { MTStrings.Appearance.Bubbles.outlineOpacity }, kind: .slider(.global(MTAppearanceSettings.bubbleOutlineOpacity), range: 0.0 ... 100.0, step: 5.0, format: MTAppearanceMenu.percent), isVisible: editorOn))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.bubbles.reset", section: MTAppearanceMenu.messagesBubbles, order: 800, title: { MTStrings.Appearance.Bubbles.reset }, kind: .action({ _ in
            MTAppearanceSettings.bubbleIncomingRadius.reset()
            MTAppearanceSettings.bubbleOutgoingRadius.reset()
            MTAppearanceSettings.bubblePadding.reset()
            MTAppearanceSettings.bubbleWidth.reset()
            MTAppearanceSettings.bubbleBackgroundOpacity.reset()
            MTAppearanceSettings.bubbleOutlineOpacity.reset()
        }), isVisible: editorOn, isDestructive: true))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.bubbles.hideTails", section: MTAppearanceMenu.messagesBubbles, order: 900, title: { MTStrings.Appearance.Bubbles.hideTails }, subtitle: { MTStrings.Appearance.Bubbles.hideTailsInfo }, kind: .toggle(.global(MTAppearanceSettings.bubbleHideTails))))

        // Stickers.
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.messagesStickers, screen: .tab(tab), order: 500, header: { MTStrings.Appearance.Stickers.header }))
        // Live: the emoji and the sticker follow the size slider while it is dragged (2026-11-02).
        MTMenuRegistry.register(MTMenuRow(id: "appearance.stickers.preview", section: MTAppearanceMenu.messagesStickers, order: 50, title: { "" }, kind: .preview(.custom(height: MTStickerSizePreviewView.height, make: { _ in
            return MTStickerSizePreviewView(frame: .zero)
        }))))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.stickers.size", section: MTAppearanceMenu.messagesStickers, order: 100, title: { MTStrings.Appearance.Stickers.size }, kind: .slider(.global(MTAppearanceSettings.stickerSize), range: 50.0 ... 200.0, step: 5.0, format: MTAppearanceMenu.percent)))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.stickers.hideTime", section: MTAppearanceMenu.messagesStickers, order: 200, title: { MTStrings.Appearance.Stickers.hideTime }, kind: .toggle(.global(MTAppearanceSettings.stickerHideTime))))

        // Message interface.
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.messagesInterface, screen: .tab(tab), order: 600, header: { MTStrings.Appearance.Messages.header }))
        // «Скрыть в сообщениях» (2026-10-27): four switches in one row that opens in place.
        let hiddenInMessages: [(String, () -> String, MTSetting<Bool>)] = [
            ("appearance.messages.hideEdited", { MTStrings.Appearance.Messages.hiddenEdited }, MTAppearanceSettings.hideEdited),
            ("appearance.messages.hideTime", { MTStrings.Appearance.Messages.hiddenTime }, MTAppearanceSettings.hideTime),
            ("appearance.messages.hideViewCounts", { MTStrings.Appearance.Messages.hiddenViewCounts }, MTAppearanceSettings.hideViewCounts),
            ("appearance.messages.hideChannelComments", { MTStrings.Appearance.Messages.hiddenChannelComments }, MTAppearanceSettings.hideChannelComments)
        ]
        MTMenuRegistry.register(MTMenuRow(id: "appearance.messages.hidden", section: MTAppearanceMenu.messagesInterface, order: 100, title: { MTStrings.Appearance.Messages.hidden }, kind: .expandableList(children: MTAppearanceMenu.hiddenChildren(hiddenInMessages, section: MTAppearanceMenu.messagesInterface), summary: MTAppearanceMenu.hiddenSummary)))
        let toggles: [(String, Int, () -> String, (() -> String)?, MTSetting<Bool>)] = [
            ("appearance.messages.secondsInTime", 300, { MTStrings.Appearance.Messages.secondsInTime }, { MTStrings.Appearance.Messages.secondsInTimeInfo }, MTAppearanceSettings.secondsInTime),
            ("appearance.messages.exactLastSeen", 400, { MTStrings.Appearance.Messages.exactLastSeen }, { MTStrings.Appearance.Messages.exactLastSeenInfo }, MTAppearanceSettings.exactLastSeen),
            ("appearance.messages.wideChannelPosts", 900, { MTStrings.Appearance.Messages.wideChannelPosts }, nil, MTAppearanceSettings.wideChannelPosts),
            ("appearance.messages.authorOnline", 1000, { MTStrings.Appearance.Messages.authorOnline }, { MTStrings.Appearance.Messages.authorOnlineInfo }, MTAppearanceSettings.authorOnlineIndicator),
            ("appearance.messages.colorSwatches", 1100, { MTStrings.Appearance.Messages.colorSwatches }, { MTStrings.Appearance.Messages.colorSwatchesInfo }, MTAppearanceSettings.colorSwatches),
            ("appearance.messages.noSelectionBlur", 1200, { MTStrings.Appearance.Messages.noSelectionBlur }, nil, MTAppearanceSettings.noSelectionBlur)
        ]
        for (id, order, title, subtitle, setting) in toggles {
            MTMenuRegistry.register(MTMenuRow(id: id, section: MTAppearanceMenu.messagesInterface, order: order, title: title, subtitle: subtitle, kind: .toggle(.global(setting))))
        }
        // Two choices instead of four switches (2026-10-27): where reactions and formatting are hidden.
        MTMenuRegistry.register(MTMenuRow(id: "appearance.messages.hideReactions", section: MTAppearanceMenu.messagesInterface, order: 500, title: { MTStrings.Appearance.Messages.hideReactions }, kind: .choice(.global(MTAppearanceSettings.hideReactions), options: [
            MTMenuChoiceOption(value: MTHiddenReactions.off.rawValue, title: { MTStrings.Appearance.Messages.hiddenNowhere }),
            MTMenuChoiceOption(value: MTHiddenReactions.chats.rawValue, title: { MTStrings.Appearance.Messages.hideReactionsChats }),
            MTMenuChoiceOption(value: MTHiddenReactions.channels.rawValue, title: { MTStrings.Appearance.Messages.hideReactionsChannels }),
            MTMenuChoiceOption(value: MTHiddenReactions.all.rawValue, title: { MTStrings.Appearance.Messages.hiddenEverywhere })
        ])))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.messages.hideFormatting", section: MTAppearanceMenu.messagesInterface, order: 800, title: { MTStrings.Appearance.Messages.hideFormatting }, subtitle: { MTStrings.Appearance.Messages.hideFormattingInfo }, kind: .choice(.global(MTAppearanceSettings.hideFormatting), options: [
            MTMenuChoiceOption(value: MTHiddenFormatting.off.rawValue, title: { MTStrings.Appearance.Messages.hiddenNowhere }),
            MTMenuChoiceOption(value: MTHiddenFormatting.incoming.rawValue, title: { MTStrings.Appearance.Messages.hideFormattingIncoming }),
            MTMenuChoiceOption(value: MTHiddenFormatting.outgoing.rawValue, title: { MTStrings.Appearance.Messages.hideFormattingOutgoing }),
            MTMenuChoiceOption(value: MTHiddenFormatting.all.rawValue, title: { MTStrings.Appearance.Messages.hiddenEverywhere })
        ])))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.messages.tripleTapDelete", section: MTAppearanceMenu.messagesInterface, order: 1300, title: { MTStrings.Appearance.Messages.tripleTapDelete }, kind: .choice(.global(MTAppearanceSettings.tripleTapDelete), options: [
            MTMenuChoiceOption(value: MTTripleTapDelete.off.rawValue, title: { MTStrings.Appearance.Messages.tripleTapOff }),
            MTMenuChoiceOption(value: MTTripleTapDelete.local.rawValue, title: { MTStrings.Appearance.Messages.tripleTapLocal }),
            MTMenuChoiceOption(value: MTTripleTapDelete.everyone.rawValue, title: { MTStrings.Appearance.Messages.tripleTapEveryone })
        ])))

        // «Скрыть в шапке чата» (2026-10-27): the chat's top bar, four switches in one row. The
        // section keeps only its footer: the row's title says what it is.
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.messagesTopBar, screen: .tab(tab), order: 700, footer: { _ in MTStrings.Appearance.TopBar.footer }))
        let hiddenInTopBar: [(String, () -> String, MTSetting<Bool>)] = [
            ("appearance.chatTopBar.hideBackButton", { MTStrings.Appearance.TopBar.backButton }, MTAppearanceSettings.hideBackButton),
            ("appearance.chatTopBar.hideTitle", { MTStrings.Appearance.TopBar.title }, MTAppearanceSettings.hideTitlePanel),
            ("appearance.chatTopBar.hideAvatar", { MTStrings.Appearance.TopBar.avatar }, MTAppearanceSettings.hideAvatar),
            ("appearance.chatTopBar.hidePinned", { MTStrings.Appearance.TopBar.pinned }, MTAppearanceSettings.hidePinnedMessages)
        ]
        MTMenuRegistry.register(MTMenuRow(id: "appearance.chatTopBar.hidden", section: MTAppearanceMenu.messagesTopBar, order: 100, title: { MTStrings.Appearance.TopBar.hidden }, kind: .expandableList(children: MTAppearanceMenu.hiddenChildren(hiddenInTopBar, section: MTAppearanceMenu.messagesTopBar), summary: MTAppearanceMenu.hiddenSummary), searchKeywords: { [MTStrings.Appearance.TopBar.keywords] }))
    }

    /// The switches of a «Скрыть в …» row, in the given order.
    private static func hiddenChildren(_ items: [(String, () -> String, MTSetting<Bool>)], section: MTMenuSectionID) -> [MTMenuRow] {
        var result: [MTMenuRow] = []
        var order = 100
        for (id, title, setting) in items {
            result.append(MTMenuRow(id: id, section: section, order: order, title: title, kind: .toggle(.global(setting))))
            order += 100
        }
        return result
    }

    /// «скрыто: 2 из 4» on the right of a «Скрыть в …» row (nothing while none is hidden).
    static func hiddenSummary(_ count: MTMenuGroupCount) -> String {
        return MTStrings.Appearance.Messages.hiddenCount(selected: "\(count.selected)", total: "\(count.total)")
    }

    // MARK: Font tab

    /// The user's own fonts, then the system font and its designs, then the
    /// families preinstalled in iOS. Nothing bundled, no font licenses to list.
    private static func registerFont() {
        MTAppearanceMenu.registerCustomFonts()
        MTAppearanceMenu.registerBundledFonts()

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.fontSystem, screen: .tab(MTAppearanceMenu.fontTab), order: 100, header: { MTStrings.Appearance.Font.systemHeader }, footer: { _ in
            if MTFonts.needsRestart {
                return MTStrings.Core.requiresRestartFooter
            }
            return MTStrings.Appearance.Font.systemFooter
        }))
        var order = 100
        for family in [MTFontFamily.system] + MTFonts.designFamilies {
            MTAppearanceMenu.registerFontRow(family: family, section: MTAppearanceMenu.fontSystem, order: order)
            order += 100
        }

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.fontFamilies, screen: .tab(MTAppearanceMenu.fontTab), order: 400, header: { MTStrings.Appearance.Font.familiesHeader }, footer: { _ in MTStrings.Appearance.Font.familiesFooter }))
        order = 100
        for family in MTFonts.installedFamilies {
            MTAppearanceMenu.registerFontRow(family: family, section: MTAppearanceMenu.fontFamilies, order: order)
            order += 100
        }
    }

    private static func registerBundledFonts() {
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.fontBundled, screen: .tab(MTAppearanceMenu.fontTab), order: 250, header: { MTStrings.Appearance.Font.bundledHeader }, footer: { _ in
            if MTFonts.needsRestart && MTFonts.selectedBundledFont != nil {
                return MTStrings.Core.requiresRestartFooter
            }
            return MTStrings.Appearance.Font.bundledFooter
        }))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.font.bundled.resetSystem",
            section: MTAppearanceMenu.fontBundled,
            order: 50,
            title: { "Вернуть стандартный шрифт (SF Pro)" },
            kind: .action({ context in
                MTAppearanceSettings.fontFamily.set(MTFontFamily.system.rawValue)
                context.presentToast("Системный шрифт SF Pro восстановлен")
            }),
            isVisible: { _ in MTAppearanceSettings.fontFamily.value != MTFontFamily.system.rawValue }
        ))
        var order = 100
        for bundledFont in MTMediaTokFonts.all {
            MTMenuRegistry.register(MTMenuRow(id: "appearance.font.bundled.\(bundledFont.slug)", section: MTAppearanceMenu.fontBundled, order: order, title: { bundledFont.displayName }, kind: .custom({ context in
                return MTAppearanceMenu.bundledFontItem(bundledFont, context: context)
            }), searchKeywords: { [bundledFont.displayName, bundledFont.category] }))
            order += 10
        }
    }

    private static func bundledFontItem(_ bundledFont: MTBundledFont, context: MTMenuContext) -> ListViewItem {
        let presentationData = context.itemListPresentationData
        let isSelected = MTFonts.selectedBundledFont == bundledFont
        let sample = MTFonts.sampleImage(bundledFont: bundledFont, color: presentationData.theme.list.itemPrimaryTextColor)
        return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, icon: sample, iconSize: sample?.size, title: bundledFont.displayName, subtitle: bundledFont.category, style: .right, checked: isSelected, zeroSeparatorInsets: false, sectionId: context.sectionId, action: {
            let target = isSelected ? MTFontFamily.system.rawValue : MTMediaTokFonts.settingValue(bundledFont)
            MTMenuBinding.global(MTAppearanceSettings.fontFamily).set(target, in: context)
        })
    }

    private static func registerChatFont() {
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.chatFontDisable, screen: .tab(MTAppearanceMenu.chatFontTab), order: 100, footer: { _ in MTStrings.Appearance.ChatFont.footer }))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.chatFont.off", section: MTAppearanceMenu.chatFontDisable, order: 100, title: { MTStrings.Appearance.ChatFont.disableTitle }, kind: .custom({ context in
            let presentationData = context.itemListPresentationData
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: MTStrings.Appearance.ChatFont.disableTitle, style: .right, checked: MTChatTextFonts.selectedStyle == nil, zeroSeparatorInsets: false, sectionId: context.sectionId, action: {
                MTMenuBinding.global(MTAppearanceSettings.chatTextFont).set("", in: context)
            })
        })))

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.chatFontCyrillic, screen: .tab(MTAppearanceMenu.chatFontTab), order: 200, header: { MTStrings.Appearance.ChatFont.cyrillicHeader }))
        var order = 100
        for style in MTChatTextFonts.cyrillicStyles {
            MTAppearanceMenu.registerChatFontRow(style: style, section: MTAppearanceMenu.chatFontCyrillic, order: order)
            order += 10
        }

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.chatFontMath, screen: .tab(MTAppearanceMenu.chatFontTab), order: 300, header: { MTStrings.Appearance.ChatFont.mathHeader }))
        order = 100
        for style in MTChatTextFonts.mathStyles {
            MTAppearanceMenu.registerChatFontRow(style: style, section: MTAppearanceMenu.chatFontMath, order: order)
            order += 10
        }
    }

    private static func registerChatFontRow(style: MTChatTextStyle, section: MTMenuSectionID, order: Int) {
        MTMenuRegistry.register(MTMenuRow(id: "appearance.chatFont.\(style.id)", section: section, order: order, title: { style.name }, kind: .custom({ context in
            let presentationData = context.itemListPresentationData
            let isSelected = MTChatTextFonts.selectedStyle == style
            let preview = MTChatTextFonts.preview(for: style)
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: "\(style.name)  (.f \(style.id))", subtitle: preview, style: .right, checked: isSelected, zeroSeparatorInsets: false, sectionId: context.sectionId, action: {
                let nextValue = isSelected ? "" : style.id
                MTMenuBinding.global(MTAppearanceSettings.chatTextFont).set(nextValue, in: context)
            })
        }), searchKeywords: { [style.name, style.id] }))
    }

    private static func registerFontRow(family: MTFontFamily, section: MTMenuSectionID, order: Int) {
        // «SF Mono», «New York» find the rows of the system designs too.
        let properName = MTFonts.properName(family)
        MTMenuRegistry.register(MTMenuRow(id: "appearance.font.\(family.rawValue)", section: section, order: order, title: { MTFonts.displayName(family) }, kind: .custom({ context in
            return MTAppearanceMenu.fontItem(family: family, context: context)
        }), isVisible: { _ in MTFonts.isAvailable(family) }, searchKeywords: { properName.map { [$0] } ?? [] }))
    }

    /// «Свои шрифты»: a row per added font (fixed slots: the registry is static, the list is a
    /// setting), «Добавить шрифт…» and «Удалить шрифт…».
    private static func registerCustomFonts() {
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.fontCustom, screen: .tab(MTAppearanceMenu.fontTab), order: 200, header: { MTStrings.Appearance.Font.customHeader }, footer: { _ in
            if MTFonts.needsRestart && MTFonts.selectedCustomFont != nil {
                return MTStrings.Core.requiresRestartFooter
            }
            return MTStrings.Appearance.Font.customFooter
        }))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.font.custom.resetSystem",
            section: MTAppearanceMenu.fontCustom,
            order: 50,
            title: { "Вернуть стандартный шрифт (SF Pro)" },
            kind: .action({ context in
                MTAppearanceSettings.fontFamily.set(MTFontFamily.system.rawValue)
                context.presentToast("Системный шрифт SF Pro восстановлен")
            }),
            isVisible: { _ in MTAppearanceSettings.fontFamily.value != MTFontFamily.system.rawValue }
        ))
        for index in 0 ..< MTCustomFonts.maximumCount {
            let font: () -> MTCustomFont? = {
                let fonts = MTCustomFonts.fonts
                return index < fonts.count ? fonts[index] : nil
            }
            MTMenuRegistry.register(MTMenuRow(id: "appearance.font.custom.\(index)", section: MTAppearanceMenu.fontCustom, order: 100 + index * 10, title: { font()?.familyName ?? "" }, kind: .custom({ context in
                guard let customFont = font() else {
                    return MTAppearanceMenu.fontItem(family: .system, context: context)
                }
                return MTAppearanceMenu.customFontItem(customFont, context: context)
            }), isVisible: { _ in font() != nil }))
        }
        MTMenuRegistry.register(MTMenuRow(id: "appearance.font.add", section: MTAppearanceMenu.fontCustom, order: 2000, title: { MTStrings.Appearance.Font.add }, kind: .action({ context in
            MTPickers.pickFont(context: context)
        }), searchKeywords: { [MTStrings.Appearance.Font.keywords] }))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.font.createTtf", section: MTAppearanceMenu.fontCustom, order: 2050, title: { MTStrings.Appearance.Font.createTtf }, subtitle: { MTStrings.Appearance.Font.createTtfInfo }, kind: .action({ context in
            MTMediaTokTtfCreator.present(context: context)
        }), searchKeywords: { [MTStrings.Appearance.Font.keywords] }))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.font.remove", section: MTAppearanceMenu.fontCustom, order: 2100, title: { MTStrings.Appearance.Font.remove }, kind: .action({ context in
            MTAppearanceMenu.presentRemoveFont(context: context)
        }), isVisible: { _ in !MTCustomFonts.fonts.isEmpty }, isDestructive: true))
    }

    private static func customFontItem(_ customFont: MTCustomFont, context: MTMenuContext) -> ListViewItem {
        let presentationData = context.itemListPresentationData
        let isSelected = MTFonts.selectedCustomFont == customFont
        let sample = MTFonts.sampleImage(customFont: customFont, color: presentationData.theme.list.itemPrimaryTextColor)
        let detail: String? = MTFonts.hasCyrillic(customFont) ? nil : MTStrings.Appearance.Font.noCyrillic
        return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, icon: sample, iconSize: sample?.size, title: customFont.familyName, subtitle: detail, style: .right, checked: isSelected, zeroSeparatorInsets: false, sectionId: context.sectionId, action: {
            let target = isSelected ? MTFontFamily.system.rawValue : MTCustomFonts.settingValue(customFont)
            MTMenuBinding.global(MTAppearanceSettings.fontFamily).set(target, in: context)
        })
    }

    private static func presentRemoveFont(context: MTMenuContext) {
        context.presentActionSheet(
            title: MTStrings.Appearance.Font.removeTitle,
            buttons: MTCustomFonts.fonts.map { customFont in
                (customFont.familyName, true, {
                    MTCustomFonts.remove(customFont)
                })
            }
        )
    }

    private static func fontItem(family: MTFontFamily, context: MTMenuContext) -> ListViewItem {
        let presentationData = context.itemListPresentationData
        let isSelected = MTFonts.selectedCustomFont == nil && MTFonts.selectedBundledFont == nil && MTFonts.selectedFamily == family
        let sample = MTFonts.sampleImage(family: family, color: presentationData.theme.list.itemPrimaryTextColor)
        return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, icon: sample, iconSize: sample?.size, title: MTFonts.displayName(family), subtitle: MTFonts.detail(family), style: .right, checked: isSelected, zeroSeparatorInsets: false, sectionId: context.sectionId, action: {
            let target = (isSelected && family != .system) ? MTFontFamily.system.rawValue : family.rawValue
            MTMenuBinding.global(MTAppearanceSettings.fontFamily).set(target, in: context)
        })
    }

    // MARK: «Тема и фон»

    private static func registerTheme() {
        let tab = MTMenuTabID.appearanceThemeBackground

        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.theme.preview",
            section: .preview(of: tab),
            order: 100,
            title: { "" },
            // Live: the theme follows its sliders while dragged; the animated background, the snow
            // and the edge bands are shown as in a chat (U6, U7).
            kind: .preview(.miniChat(MTAppearancePreview.configuration(scope: "appearance.theme", overlays: true, content: { _ in
                return MTAppearancePreview.sampleContent()
            })))
        ))

        let main = MTMenuSectionID.main(of: tab)
        MTMenuRegistry.register(
            tab: MTMenuTabDescriptor(
                id: MTChatAestheticsStudio.studioTab,
                parent: .tab(tab),
                title: { "Градиенты и Стили" },
                searchKeywords: { ["градиент", "apple", "google", "стекло", "imessage", "gemini", "mesh", "тема"] }
            ),
            linkIn: main,
            order: 25,
            subtitle: { "OKLCH-градиенты фона чата, конструктор тем и стили бабблов Apple / Google" },
            icon: .system("circle.lefthalf.filled"),
            label: { _ in MTChatAestheticsStudio.activeSummaryLabel }
        )
        MTMenuRegistry.register(MTMenuRow(id: "appearance.theme.amoled", section: main, order: 100, title: { MTStrings.Appearance.Theme.amoled }, subtitle: { MTStrings.Appearance.Theme.amoledInfo }, kind: .toggle(.global(MTAppearanceSettings.amoled)), searchKeywords: { [MTStrings.Appearance.Theme.amoledKeywords] }))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.theme.hideSeparators", section: main, order: 300, title: { MTStrings.Appearance.Theme.hideSeparators }, kind: .toggle(.global(MTAppearanceSettings.hideSeparators))))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.theme.nameSaturation", section: main, order: 400, title: { MTStrings.Appearance.Theme.nameSaturation }, subtitle: { MTStrings.Appearance.Theme.nameSaturationInfo }, kind: .slider(.global(MTAppearanceSettings.nameColorSaturation), range: 0.0 ... 100.0, step: 5.0, format: MTAppearanceMenu.percent)))

        // «Затемнение краёв» (one group since 2026-10-27): the kind of band, then only what it uses.
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.themeEdges, screen: .tab(tab), order: 400, header: { MTStrings.Appearance.Edges.header }, footer: { _ in MTStrings.Appearance.Edges.footer }))
        let edgeStyle: () -> MTEdgeStyle = { MTEdgeStyle(rawValue: MTAppearanceSettings.edgeStyle.value) ?? .off }
        let edgesOn: (MTMenuContext) -> Bool = { _ in edgeStyle() != .off }
        MTMenuRegistry.register(MTMenuRow(id: "appearance.edges.style", section: MTAppearanceMenu.themeEdges, order: 100, title: { MTStrings.Appearance.Edges.header }, kind: .discreteChoice(.global(MTAppearanceSettings.edgeStyle), options: [
            MTMenuChoiceOption(value: MTEdgeStyle.off.rawValue, title: { MTStrings.Appearance.Edges.styleOff }),
            MTMenuChoiceOption(value: MTEdgeStyle.blur.rawValue, title: { MTStrings.Appearance.Edges.styleBlur }),
            MTMenuChoiceOption(value: MTEdgeStyle.gradient.rawValue, title: { MTStrings.Appearance.Edges.styleGradient })
        ]), searchKeywords: { [MTStrings.Appearance.Edges.keywords] }))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.edges.intensity", section: MTAppearanceMenu.themeEdges, order: 200, title: { MTStrings.Appearance.Edges.intensity }, kind: .slider(.global(MTAppearanceSettings.edgeIntensity), range: 0.0 ... 100.0, step: 5.0, format: MTAppearanceMenu.percent), isVisible: edgesOn))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.edges.size", section: MTAppearanceMenu.themeEdges, order: 300, title: { MTStrings.Appearance.Edges.size }, kind: .slider(.global(MTAppearanceSettings.edgeSize), range: MTEdgeStyle.sizeRange, step: 4.0, format: MTAppearanceMenu.points), isVisible: edgesOn))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.edges.color", section: MTAppearanceMenu.themeEdges, order: 400, title: { MTStrings.Appearance.Edges.color }, kind: .action({ context in
            // The picker starts where the old rows did: the bar's color for the blur, the accent for the gradient.
            let fallback = edgeStyle() == .gradient ? context.presentationData.theme.list.itemAccentColor : context.presentationData.theme.rootController.navigationBar.opaqueBackgroundColor
            MTColorPicker.present(context: context, setting: MTAppearanceSettings.edgeColor, fallback: fallback)
        }), isVisible: edgesOn, label: { _ in MTAppearanceMenu.colorLabel(MTAppearanceSettings.edgeColor) }))
        // Back to «Automatic» (the bar's color, following the theme) once a color was chosen.
        MTMenuRegistry.register(MTMenuRow(id: "appearance.edges.resetColor", section: MTAppearanceMenu.themeEdges, order: 450, title: { MTStrings.Appearance.Edges.resetColor }, kind: .action({ _ in
            MTAppearanceSettings.edgeColor.reset()
        }), isVisible: { context in edgesOn(context) && !MTAppearanceSettings.edgeColor.value.isEmpty }, isDestructive: true))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.edges.hideInChatList", section: MTAppearanceMenu.themeEdges, order: 500, title: { MTStrings.Appearance.Edges.hideInChatList }, kind: .toggle(.global(MTAppearanceSettings.edgeHideInChatList)), isVisible: { _ in edgeStyle() == .gradient }))

        // Animated chat background.
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.themeBackground, screen: .tab(tab), order: 500, header: { MTStrings.Appearance.Background.chatHeader }, footer: { _ in MTStrings.Appearance.Background.footer }))
        MTAppearanceMenu.registerBackgroundRows(kind: .chat, section: MTAppearanceMenu.themeBackground, idPrefix: "appearance.chatBackground")

        // Snowfall.
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.themeSnow, screen: .tab(tab), order: 600, header: { MTStrings.Appearance.Snow.header }, footer: { _ in
            // Says so when the system is what stops the snow right now (the switch alone looked broken).
            if MTAppearanceSettings.snow.value && MTSystemState.current {
                return MTStrings.Appearance.Snow.footer + "\n\n" + MTStrings.Appearance.Snow.pausedNow
            }
            return MTStrings.Appearance.Snow.footer
        }))
        let snowOn: (MTMenuContext) -> Bool = { _ in MTAppearanceSettings.snow.value }
        MTMenuRegistry.register(MTMenuRow(id: "appearance.snow.enabled", section: MTAppearanceMenu.themeSnow, order: 100, title: { MTStrings.Appearance.Snow.enabled }, kind: .toggle(.global(MTAppearanceSettings.snow)), searchKeywords: { [MTStrings.Appearance.Snow.keywords] }))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.snow.style", section: MTAppearanceMenu.themeSnow, order: 200, title: { MTStrings.Appearance.Snow.style }, kind: .choice(.global(MTAppearanceSettings.snowStyle), options: [
            MTMenuChoiceOption(value: MTSnowStyle.snow.rawValue, title: { MTStrings.Appearance.Snow.styleSnow }),
            MTMenuChoiceOption(value: MTSnowStyle.lightning.rawValue, title: { MTStrings.Appearance.Snow.styleLightning })
        ]), isVisible: snowOn))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.snow.intensity", section: MTAppearanceMenu.themeSnow, order: 300, title: { MTStrings.Appearance.Snow.intensity }, kind: .slider(.global(MTAppearanceSettings.snowIntensity), range: 10.0 ... 100.0, step: 5.0, format: MTAppearanceMenu.percent), isVisible: snowOn))
        MTMenuRegistry.register(MTMenuRow(id: "appearance.snow.hideInChats", section: MTAppearanceMenu.themeSnow, order: 400, title: { MTStrings.Appearance.Snow.hideInChats }, kind: .toggle(.global(MTAppearanceSettings.snowHideInChats)), isVisible: snowOn))
    }

    /// Rows of an animated background: on/off (once a file exists), pick, opacity, delete.
    private static func registerBackgroundRows(kind: MTAnimatedBackgroundKind, section: MTMenuSectionID, idPrefix: String) {
        let hasFile: (MTMenuContext) -> Bool = { _ in kind.versionSetting.value != 0 }
        MTMenuRegistry.register(MTMenuRow(id: "\(idPrefix).enabled", section: section, order: 100, title: { MTStrings.Appearance.Background.enabled }, kind: .toggle(.global(kind.enabledSetting)), isVisible: hasFile))
        MTMenuRegistry.register(MTMenuRow(id: "\(idPrefix).pick", section: section, order: 200, title: { MTStrings.Appearance.Background.pick }, subtitle: { MTStrings.Appearance.Background.pickInfo }, kind: .action({ context in
            MTPickers.pickBackground(context: context, kind: kind)
        }), searchKeywords: { [MTStrings.Appearance.Background.keywords] }, label: { _ in
            return kind.versionSetting.value != 0 ? MTStrings.Appearance.Background.isSet : MTStrings.Appearance.Background.notSet
        }))
        MTMenuRegistry.register(MTMenuRow(id: "\(idPrefix).opacity", section: section, order: 300, title: { MTStrings.Appearance.Background.opacity }, kind: .slider(.global(kind.opacitySetting), range: 5.0 ... 100.0, step: 5.0, format: MTAppearanceMenu.percent), isVisible: hasFile))
        MTMenuRegistry.register(MTMenuRow(id: "\(idPrefix).remove", section: section, order: 400, title: { MTStrings.Appearance.Background.remove }, kind: .action({ _ in
            MTAnimatedBackgrounds.remove(kind)
        }), isVisible: hasFile, isDestructive: true))
    }

    // MARK: «Профиль»

    private static func registerProfile() {
        let tab = MTMenuTabID.appearanceProfileSettings
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.profileInfo, screen: .tab(tab), order: 300, header: { MTStrings.Appearance.Profile.header }, footer: { _ in MTStrings.Appearance.Profile.footer }))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.profile.showAllButtonsMaster",
            section: MTAppearanceMenu.profileInfo,
            order: 5,
            title: { "Показать все кнопки и строки профиля" },
            subtitle: { "Включает все кнопки своего и чужих профилей и возвращает «Мой профиль» в Настройках" },
            icon: .system("checkmark.circle"),
            kind: .action({ context in
                MTProfileTemplatesScreen.restoreFullStandardEverywhere()
                MTMediaTokWave5Tools.showToast(context: context.context, text: "Все кнопки профиля и строка «Мой профиль» показаны")
            }),
            searchKeywords: { ["мой профиль", "показать все кнопки", "конструктор профиля", "вернуть кнопки", "стандарт"] }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.profile.v2",
            section: MTAppearanceMenu.profileInfo,
            order: 10,
            title: { "Профиль v2 (Экспериментальный)" },
            subtitle: { "Экспериментальный движок профилей Telegram 13.5 (по умолчанию включён стабильный Профиль v1)" },
            kind: .toggle(.global(MTAppearanceSettings.profileV2Enabled)),
            searchKeywords: { ["профиль", "v2", "liquid", "glass", "дизайн"] }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.settings.v2",
            section: MTAppearanceMenu.profileInfo,
            order: 20,
            title: { "Настройки v2 (Liquid Glass)" },
            subtitle: { "Обновлённая вкладка Настроек на движке Profile v2 (после перезапуска)" },
            kind: .toggle(.global(MTAppearanceSettings.settingsV2Enabled)),
            searchKeywords: { ["настройки", "v2", "liquid", "glass", "settings"] }
        ))
        MTMenuRegistry.register(
            tab: MTMenuTabDescriptor(
                id: MTAppearanceMenu.profileItemsTab,
                parent: .tab(tab),
                title: { "Пункты и меню профиля" },
                searchKeywords: { ["профиль", "мой профиль", "конструктор профиля", "шаблон", "шаблоны", "крипта", "tonkeeper", "cryptobot", "gram", "xrocket", "меню", "три точки", "озу", "память", "скрыть"] }
            ),
            linkIn: MTAppearanceMenu.profileInfo,
            order: 25,
            subtitle: { "Конструктор всех кнопок, строк и шаблонов своего и чужого профиля" },
            icon: .system("slider.horizontal.3"),
            label: { _ in
                let total = MTProfileTemplatesScreen.catalog().count
                let enabled = MTProfileTemplatesScreen.catalog().filter { $0.get() }.count
                return "\(enabled)/\(total)"
            }
        )

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.profileItemsTemplates,
            screen: .tab(MTAppearanceMenu.profileItemsTab),
            order: 50,
            header: { "Готовые шаблоны (1 тап)" },
            footer: { _ in "При скрытии верхней панели (Назад, QR, Изм., +) удерживайте шапку профиля для её возврата. Свайп назад работает всегда." }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.profileItems.tpl.standard",
            section: MTAppearanceMenu.profileItemsTemplates,
            order: 100,
            title: { "Стандарт (все кнопки)" },
            subtitle: { "Показать 100% кнопок, вкладок и строк профиля (включая «Мой профиль» в Настройках)" },
            icon: .system("checkmark.circle"),
            kind: .action({ context in
                MTProfileTemplatesScreen.restoreFullStandardEverywhere()
                MTMediaTokWave5Tools.showToast(context: context.context, text: "Шаблон «Стандарт» применён — показаны все кнопки")
            })
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.profileItems.tpl.minimal",
            section: MTAppearanceMenu.profileItemsTemplates,
            order: 200,
            title: { "Минимализм" },
            subtitle: { "Скрывает рейтинг, подарки, истории, альбомы, баланс и лишние кнопки" },
            icon: .system("sparkles"),
            kind: .action({ context in
                MTProfileElementVisibility.applyMinimalismTemplate()
                MTProfileVisibilitySettings.setAllCrypto(false)
                MTPeerInfoHooks.invalidateLayout()
                MTMediaTokWave5Tools.showToast(context: context.context, text: "Шаблон «Минимализм» применён")
            })
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.profileItems.tpl.anonymous",
            section: MTAppearanceMenu.profileItemsTemplates,
            order: 300,
            title: { "Аноним (скриншот)" },
            subtitle: { "Скрывает номер, ID, дату регистрации, баланс, QR, верхнюю панель и вкладки" },
            icon: .system("eye.slash"),
            kind: .action({ context in
                MTProfileElementVisibility.applyAnonymousScreenshotTemplate()
                MTProfileVisibilitySettings.setAll(false)
                MTPeerInfoHooks.invalidateLayout()
                MTMediaTokWave5Tools.showToast(context: context.context, text: "Шаблон «Аноним (скриншот)» применён")
            })
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.profileItems.tpl.custom",
            section: MTAppearanceMenu.profileItemsTemplates,
            order: 400,
            title: { "Свои шаблоны (конструктор и мультивыбор)" },
            subtitle: { "Создание удобных шаблонов, включение нескольких сразу и отправка по коду" },
            icon: .system("slider.horizontal.3"),
            kind: .action({ context in
                context.push(MTProfileTemplatesScreen.makeManagerController(context: context.context))
            }),
            searchKeywords: { ["свой шаблон", "конструктор шаблонов", "шаблоны профиля", "поделиться шаблоном"] },
            label: { _ in
                let activeCount = MTProfileElementVisibility.activeTemplateIds().count
                if activeCount > 0 {
                    return "Активно: \(activeCount)"
                }
                let savedCount = MTProfileElementVisibility.savedTemplates().count
                return savedCount > 0 ? "\(savedCount)" : "Открыть"
            }
        ))

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.profileItemsMyProfile,
            screen: .tab(MTAppearanceMenu.profileItemsTab),
            order: 120,
            header: { "Мой профиль (все кнопки и строки)" },
            footer: { _ in "Скрывает или показывает выбранные кнопки, строки и вкладки в вашем профиле (v1 и v2) и на вкладке Настроек." }
        ))
        let myProfileRows: [(String, String, MTSetting<Bool>)] = [
            ("appearance.profileItems.my.back", "Кнопка «Назад / Выход»", MTProfileElementVisibility.myShowBackButton),
            ("appearance.profileItems.my.qr", "QR-код слева вверху", MTProfileElementVisibility.myShowQrButton),
            ("appearance.profileItems.my.edit", "Кнопка «Изм.» справа вверху", MTProfileElementVisibility.myShowEditButton),
            ("appearance.profileItems.my.postStory", "Кнопка «+» для истории", MTProfileElementVisibility.myShowPostStoryButton),
            ("appearance.profileItems.my.loupe", "Лупа поиска на шапке / аве", MTProfileElementVisibility.myShowAvatarLoupe),
            ("appearance.profileItems.my.changePhoto", "Строка «Изменить фото»", MTProfileElementVisibility.myShowChangePhoto),
            ("appearance.profileItems.my.setUsername", "Строка «Выбрать имя»", MTProfileElementVisibility.myShowSetUsername),
            ("appearance.profileItems.my.username", "Ник (@username)", MTProfileElementVisibility.myShowUsername),
            ("appearance.profileItems.my.phone", "Номер телефона", MTProfileElementVisibility.myShowPhone),
            ("appearance.profileItems.my.bio", "О себе (Описание / БИО)", MTProfileElementVisibility.myShowBio),
            ("appearance.profileItems.my.birthday", "День рождения", MTProfileElementVisibility.myShowBirthday),
            ("appearance.profileItems.my.personalChannel", "Личный канал", MTProfileElementVisibility.myShowPersonalChannel),
            ("appearance.profileItems.my.businessInfo", "Часы работы и адрес (Бизнес)", MTProfileElementVisibility.myShowBusinessInfo),
            ("appearance.profileItems.my.id", "ID аккаунта", MTProfileElementVisibility.myShowId),
            ("appearance.profileItems.my.regDate", "Дата регистрации", MTProfileElementVisibility.myShowRegDate),
            ("appearance.profileItems.my.starRating", "Рейтинг (уровень)", MTProfileElementVisibility.myShowStarRating),
            ("appearance.profileItems.my.walletBalance", "Баланс и Кошелёк", MTProfileElementVisibility.myShowWalletBalance),
            ("appearance.profileItems.my.accountType", "Тип аккаунта (Premium / Business)", MTProfileElementVisibility.myShowAccountType),
            ("appearance.profileItems.my.gifts", "Подарки (вкладка, орбиты и фон)", MTProfileElementVisibility.myShowGifts),
            ("appearance.profileItems.my.storyArchive", "Архив историй", MTProfileElementVisibility.myShowStoryArchive),
            ("appearance.profileItems.my.stories", "Все истории", MTProfileElementVisibility.myShowStories),
            ("appearance.profileItems.my.addAlbum", "Кнопка «Добавить альбом»", MTProfileElementVisibility.myShowAddAlbum)
        ]
        var myOrder = 100
        for (id, title, setting) in myProfileRows {
            MTMenuRegistry.register(MTMenuRow(id: id, section: MTAppearanceMenu.profileItemsMyProfile, order: myOrder, title: { title }, kind: .toggle(.global(setting))))
            myOrder += 50
        }

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.profileItemsOtherProfile,
            screen: .tab(MTAppearanceMenu.profileItemsTab),
            order: 150,
            header: { "Чужой профиль (все кнопки и строки)" },
            footer: { _ in "Скрывает или показывает любые кнопки, строки и вкладки при открытии чужих профилей (v1 и v2)." }
        ))
        let otherProfileRows: [(String, String, MTSetting<Bool>)] = [
            ("appearance.profileItems.other.back", "Кнопка «Назад / Выход»", MTProfileElementVisibility.otherShowBackButton),
            ("appearance.profileItems.other.edit", "Кнопка «Изм.» справа вверху", MTProfileElementVisibility.otherShowEditButton),
            ("appearance.profileItems.other.postStory", "Кнопка «+» для истории", MTProfileElementVisibility.otherShowPostStoryButton),
            ("appearance.profileItems.other.username", "Ник (@username)", MTProfileElementVisibility.otherShowUsername),
            ("appearance.profileItems.other.phone", "Номер телефона", MTProfileElementVisibility.otherShowPhone),
            ("appearance.profileItems.other.bio", "О себе (Описание / БИО)", MTProfileElementVisibility.otherShowBio),
            ("appearance.profileItems.other.birthday", "День рождения", MTProfileElementVisibility.otherShowBirthday),
            ("appearance.profileItems.other.note", "Заметка о пользователе", MTProfileElementVisibility.otherShowNote),
            ("appearance.profileItems.other.personalChannel", "Личный канал", MTProfileElementVisibility.otherShowPersonalChannel),
            ("appearance.profileItems.other.businessInfo", "Часы работы и адрес (Бизнес)", MTProfileElementVisibility.otherShowBusinessInfo),
            ("appearance.profileItems.other.id", "ID пользователя / чата", MTProfileElementVisibility.otherShowId),
            ("appearance.profileItems.other.dc", "Дата-центр (DC)", MTAppearanceSettings.profileShowDataCenter),
            ("appearance.profileItems.other.regDate", "Дата регистрации / создания", MTProfileElementVisibility.otherShowRegDate),
            ("appearance.profileItems.other.starRating", "Рейтинг (уровень)", MTProfileElementVisibility.otherShowStarRating),
            ("appearance.profileItems.other.walletBalance", "Баланс / Кошелёк", MTProfileElementVisibility.otherShowWalletBalance),
            ("appearance.profileItems.other.accountType", "Тип аккаунта", MTProfileElementVisibility.otherShowAccountType),
            ("appearance.profileItems.other.gifts", "Подарки (вкладка, орбиты и фон)", MTProfileElementVisibility.otherShowGifts),
            ("appearance.profileItems.other.stories", "Все истории", MTProfileElementVisibility.otherShowStories)
        ]
        var otherOrder = 100
        for (id, title, setting) in otherProfileRows {
            MTMenuRegistry.register(MTMenuRow(id: id, section: MTAppearanceMenu.profileItemsOtherProfile, order: otherOrder, title: { title }, kind: .toggle(.global(setting))))
            otherOrder += 50
        }
        let otherInvertedActionRows: [(String, String, MTSetting<Bool>)] = [
            ("appearance.profileItems.other.act.call", "Кнопки «Позвонить» и «Видео»", MTAppearanceSettings.profileHideCallButton),
            ("appearance.profileItems.other.act.mute", "Кнопка «Звук» (колокольчик)", MTAppearanceSettings.profileHideMuteButton),
            ("appearance.profileItems.other.act.search", "Кнопка «Поиск»", MTAppearanceSettings.profileHideSearchButton),
            ("appearance.profileItems.other.act.more", "Кнопка «Ещё (...)»", MTAppearanceSettings.profileHideMoreButton),
            ("appearance.profileItems.other.act.share", "Пункт «Поделиться контактом»", MTAppearanceSettings.profileHideShareButton),
            ("appearance.profileItems.other.act.addContact", "Строка «Добавить в контакты»", MTAppearanceSettings.profileHideAddContactButton),
            ("appearance.profileItems.other.act.block", "Строка «Заблокировать»", MTAppearanceSettings.profileHideBlockButton)
        ]
        for (id, title, hideSetting) in otherInvertedActionRows {
            let invertedBinding = MTMenuBinding<Bool>(
                get: { _ in !hideSetting.value },
                set: { newVal, _ in
                    hideSetting.set(!newVal)
                    MTPeerInfoHooks.invalidateLayout()
                }
            )
            MTMenuRegistry.register(MTMenuRow(id: id, section: MTAppearanceMenu.profileItemsOtherProfile, order: otherOrder, title: { title }, kind: .toggle(invertedBinding)))
            otherOrder += 50
        }

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.profileItemsQuick,
            screen: .tab(MTAppearanceMenu.profileItemsTab),
            order: 180,
            header: { "Быстрая настройка и экономия ОЗУ" },
            footer: { _ in "Отключённые пункты полностью пропускают загрузку данных, сетевые запросы и рендер иконок при открытии профилей." }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.profileItems.hideAllCrypto",
            section: MTAppearanceMenu.profileItemsQuick,
            order: 100,
            title: { "Убрать всю крипту из меню профиля" },
            subtitle: { "Отключает Tonkeeper, Gram, CryptoBot и xRocket сразу" },
            icon: .system("xmark.circle"),
            kind: .action({ context in
                MTProfileVisibilitySettings.setAllCrypto(false)
                MTMediaTokWave5Tools.showToast(context: context.context, text: "Все 4 крипто-пункта скрыты из меню профилей.")
            })
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.profileItems.minimalAll",
            section: MTAppearanceMenu.profileItemsQuick,
            order: 200,
            title: { "Минимальный профиль (убрать всё лишнее)" },
            subtitle: { "Скрывает все пункты MediaTok в профилях — минимум нагрузки на ОЗУ" },
            icon: .system("bolt.circle"),
            kind: .action({ context in
                MTProfileVisibilitySettings.setAll(false)
                MTMemoryHooks.purgeAll(aggressive: true)
                MTMediaTokWave5Tools.showToast(context: context.context, text: "Минимальный режим профилей включён, кэш ОЗУ очищен.")
            })
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.profileItems.enableAll",
            section: MTAppearanceMenu.profileItemsQuick,
            order: 300,
            title: { "Вернуть все пункты профиля" },
            icon: .system("checkmark.circle"),
            kind: .action({ context in
                MTProfileTemplatesScreen.restoreFullStandardEverywhere()
                MTMediaTokWave5Tools.showToast(context: context.context, text: "Все пункты профиля снова включены.")
            })
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.profileItems.purgeRam",
            section: MTAppearanceMenu.profileItemsQuick,
            order: 400,
            title: { "Очистить кэш ОЗУ MediaTok сейчас" },
            subtitle: { "Сбрасывает кэш 4K-обоев, баннеров, превью шрифтов, стикеров и иконок" },
            icon: .system("memorychip"),
            kind: .action({ context in
                MTMemoryHooks.purgeAll(aggressive: true)
                MTMediaTokWave5Tools.showToast(context: context.context, text: "Кэш ОЗУ MediaTok полностью очищен.")
            })
        ))

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.profileItemsCrypto,
            screen: .tab(MTAppearanceMenu.profileItemsTab),
            order: 200,
            header: { "Крипта и кошельки в меню «...»" },
            footer: { _ in "Каждый пункт отправки крипты можно убрать или вернуть отдельно." }
        ))
        let cryptoItemRows: [(String, String, MTSetting<Bool>)] = [
            ("appearance.profileItems.crypto.tonkeeper", "Отправить через Tonkeeper", MTProfileVisibilitySettings.showTonkeeper),
            ("appearance.profileItems.crypto.gram", "Отправить Gram (@gram)", MTProfileVisibilitySettings.showGramWallet),
            ("appearance.profileItems.crypto.cryptobot", "Отправить CryptoBot (@send)", MTProfileVisibilitySettings.showCryptoBot),
            ("appearance.profileItems.crypto.xrocket", "Отправить xRocket (@xrocket)", MTProfileVisibilitySettings.showXRocket)
        ]
        var cryptoOrder = 100
        for (id, title, setting) in cryptoItemRows {
            MTMenuRegistry.register(MTMenuRow(id: id, section: MTAppearanceMenu.profileItemsCrypto, order: cryptoOrder, title: { title }, kind: .toggle(.global(setting))))
            cryptoOrder += 100
        }

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.profileItemsMenu,
            screen: .tab(MTAppearanceMenu.profileItemsTab),
            order: 300,
            header: { "Пункты MediaTok в меню «...» профиля" },
            footer: { _ in "Управляет дополнительными строками MediaTok в выпадающем меню профиля." }
        ))
        let menuItemRows: [(String, String, MTSetting<Bool>)] = [
            ("appearance.profileItems.menu.discordAppearance", "Оформление профиля MediaTok / Баннер 4K", MTProfileVisibilitySettings.showDiscordAppearance),
            ("appearance.profileItems.menu.visual", "Визуал (подмена и 4K-обои чата)", MTProfileVisibilitySettings.showVisual),
            ("appearance.profileItems.menu.nftGifts", "NFT и Подарки...", MTProfileVisibilitySettings.showNftGifts),
            ("appearance.profileItems.menu.chatExport", "Экспорт чата", MTProfileVisibilitySettings.showChatExport),
            ("appearance.profileItems.menu.ghostMode", "Режим призрака (исключения)", MTProfileVisibilitySettings.showGhostMode),
            ("appearance.profileItems.menu.antiDelete", "Анти-удаление (история и исключения)", MTProfileVisibilitySettings.showAntiDelete),
            ("appearance.profileItems.menu.chatLock", "Блокировка чата", MTProfileVisibilitySettings.showChatLock),
            ("appearance.profileItems.menu.channelBoost", "Бусты и уровень ТГК (Визуал)", MTProfileVisibilitySettings.showChannelBoost),
            ("appearance.profileItems.menu.localCreator", "Локальный режим создателя канала", MTProfileVisibilitySettings.showLocalCreator),
            ("appearance.profileItems.menu.groupAdmins", "Администраторы группы", MTProfileVisibilitySettings.showGroupAdmins)
        ]
        var menuItemOrder = 100
        for (id, title, setting) in menuItemRows {
            MTMenuRegistry.register(MTMenuRow(id: id, section: MTAppearanceMenu.profileItemsMenu, order: menuItemOrder, title: { title }, kind: .toggle(.global(setting))))
            menuItemOrder += 100
        }

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.profileItemsBlocks,
            screen: .tab(MTAppearanceMenu.profileItemsTab),
            order: 400,
            header: { "Блоки и строки внутри профиля" },
            footer: { _ in "Отключение баннера 4K и карточек интеграций убирает сетевые проверки и тяжёлую графику при открытии профилей." }
        ))
        let blockItemRows: [(String, String, MTSetting<Bool>)] = [
            ("appearance.profileItems.block.discordHeader", "Баннер 4K, эффекты и рамка аватара", MTProfileVisibilitySettings.showDiscordHeader),
            ("appearance.profileItems.block.integrations", "Карточки интеграций (Steam, Spotify, Twitch...)", MTProfileVisibilitySettings.showIntegrations),
            ("appearance.profileItems.block.streaks", "Серии общения (огонёк)", MTProfileVisibilitySettings.showStreaks),
            ("appearance.profileItems.block.wishlist", "Gift Wishlist", MTProfileVisibilitySettings.showWishlist),
            ("appearance.profileItems.block.channelBoostRow", "Уровень канала и голоса (Визуал)", MTProfileVisibilitySettings.showChannelBoostRow)
        ]
        var blockOrder = 100
        for (id, title, setting) in blockItemRows {
            MTMenuRegistry.register(MTMenuRow(id: id, section: MTAppearanceMenu.profileItemsBlocks, order: blockOrder, title: { title }, kind: .toggle(.global(setting))))
            blockOrder += 100
        }

        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.mediatok.personalColors",
            section: MTAppearanceMenu.profileInfo,
            order: 35,
            title: { "Персональные цвета (фон за авой)" },
            subtitle: { "Свободная палитра цветов для градиента шапки профиля без ограничений Telegram" },
            icon: .system("paintpalette"),
            kind: .action({ context in
                MTChatAestheticsStudio.presentPersonalProfileColors(context: context.context)
            }),
            searchKeywords: { ["персональные", "цвета", "фон", "ава", "профиль", "палитра"] },
            label: { _ in MTAppearanceSettings.profilePersonalColorEnabled.value ? "Вкл" : "Стандарт" }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.mediatok.profileQr",
            section: MTAppearanceMenu.profileInfo,
            order: 50,
            title: { "QR-код профиля" },
            subtitle: { "Нативный QR-код Telegram с темами оформления" },
            icon: .system("qrcode"),
            kind: .action({ context in
                MTMediaTokWave8Tools.presentProfileQR(context: context.context)
            }),
            searchKeywords: { ["qr", "код", "профиль"] }
        ))
        let rows: [(String, () -> String, (() -> String)?, MTSetting<Bool>)] = [
            ("appearance.profile.showId", { MTStrings.Appearance.Profile.showId }, nil, MTAppearanceSettings.profileShowId),
            ("appearance.profile.showDataCenter", { MTStrings.Appearance.Profile.showDataCenter }, { MTStrings.Appearance.Profile.showDataCenterInfo }, MTAppearanceSettings.profileShowDataCenter),
            ("appearance.profile.showDates", { MTStrings.Appearance.Profile.showDates }, { MTStrings.Appearance.Profile.showDatesInfo }, MTAppearanceSettings.profileShowDates),
            ("appearance.profile.hideDescription", { MTStrings.Appearance.Profile.hideDescription }, nil, MTAppearanceSettings.profileHideDescription),
            ("appearance.profile.hideShareButton", { MTStrings.Appearance.Profile.hideShareButton }, nil, MTAppearanceSettings.profileHideShareButton),
            ("appearance.profile.hideStarRating", { MTStrings.Appearance.Profile.hideStarRating }, nil, MTAppearanceSettings.profileHideStarRating)
        ]
        var order = 100
        for (id, title, subtitle, setting) in rows {
            MTMenuRegistry.register(MTMenuRow(id: id, section: MTAppearanceMenu.profileInfo, order: order, title: title, subtitle: subtitle, kind: .toggle(.global(setting))))
            order += 100
        }

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.profileActionButtons,
            screen: .tab(tab),
            order: 350,
            header: { "Кнопки на чужих профилях" },
            footer: { _ in "Скрывает выбранные кнопки и действия при просмотре профилей других пользователей." }
        ))
        let buttonRows: [(String, String, MTSetting<Bool>)] = [
            ("appearance.profile.hideCallButton", "Скрыть кнопку «Позвонить»", MTAppearanceSettings.profileHideCallButton),
            ("appearance.profile.hideMuteButton", "Скрыть кнопку «Звук» (колокольчик)", MTAppearanceSettings.profileHideMuteButton),
            ("appearance.profile.hideSearchButton", "Скрыть кнопку «Поиск»", MTAppearanceSettings.profileHideSearchButton),
            ("appearance.profile.hideMoreButton", "Скрыть кнопку «Ещё» (три точки)", MTAppearanceSettings.profileHideMoreButton),
            ("appearance.profile.hideAddContactButton", "Скрыть «Добавить в контакты»", MTAppearanceSettings.profileHideAddContactButton),
            ("appearance.profile.hideBlockButton", "Скрыть «Заблокировать» (ЧС)", MTAppearanceSettings.profileHideBlockButton)
        ]
        var btnOrder = 100
        for (id, title, setting) in buttonRows {
            MTMenuRegistry.register(MTMenuRow(
                id: id,
                section: MTAppearanceMenu.profileActionButtons,
                order: btnOrder,
                title: { title },
                kind: .toggle(.global(setting))
            ))
            btnOrder += 100
        }

        MTMenuRegistry.register(section: MTMenuSectionDescriptor(id: MTAppearanceMenu.profileBackground, screen: .tab(tab), order: 400, header: { MTStrings.Appearance.Background.profileHeader }, footer: { _ in MTStrings.Appearance.Background.profileFooter }))
        MTAppearanceMenu.registerBackgroundRows(kind: .profile, section: MTAppearanceMenu.profileBackground, idPrefix: "appearance.profileBackground")
    }

    // MARK: «Градиенты и Стили Apple / Google»

    private static func registerAppleGoogleStudio() {
        let tab = MTChatAestheticsStudio.studioTab
        let screen = MTMenuScreenID.tab(tab)

        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.appleGoogleStudio.preview",
            section: .preview(of: tab),
            order: 100,
            title: { "" },
            kind: .preview(.miniChat(MTAppearancePreview.configuration(scope: "appearance.appleGoogleStudio", overlays: true, content: { _ in
                var content = MTAppearancePreview.sampleContent()
                if content.messages.count > 1 {
                    content.messages[1].isEdited = true
                }
                return content
            })))
        ))

        // Custom Gradient Theme Creator
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.studioCustomSection,
            screen: screen,
            order: 150,
            header: { "Конструктор тем и градиентов (OKLCH)" },
            footer: { _ in "Создавай собственные темы с 2-4 цветами, углом 0-360, прозрачностью стекла и живым превью. Градиенты строятся в перцептивном OKLCH без грязно-серой середины Telegram." }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.appleGoogleStudio.createTheme",
            section: MTAppearanceMenu.studioCustomSection,
            order: 50,
            title: { "Создать свою тему с градиентом" },
            subtitle: { "Выбор 2-4 цветов, угол, матовое стекло, акцент и превью в реальном времени" },
            icon: .system("slider.horizontal.3"),
            kind: .action({ context in
                MTChatAestheticsStudio.presentThemeCreator(context: context.context, editingTheme: nil)
            }),
            searchKeywords: { ["создать", "тему", "градиент", "конструктор", "oklch", "цвета"] }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.appleGoogleStudio.editActiveTheme",
            section: MTAppearanceMenu.studioCustomSection,
            order: 60,
            title: {
                if MTChatAestheticsCore.activeStyle.isCustom {
                    return "Редактировать активную тему"
                }
                return "Настроить копию текущего стиля"
            },
            subtitle: { "Открыть текущий стиль в конструкторе градиентов и доработать под себя" },
            icon: .system("paintbrush"),
            kind: .action({ context in
                MTChatAestheticsStudio.presentThemeCreatorForActiveStyle(context: context.context)
            }),
            isVisible: { _ in MTChatAestheticsCore.activeStyle.id != "off" }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.appleGoogleStudio.importTheme",
            section: MTAppearanceMenu.studioCustomSection,
            order: 70,
            title: { "Импорт темы из буфера (mt-theme://)" },
            icon: .system("doc.on.clipboard"),
            kind: .action({ context in
                MTChatAestheticsStudio.importThemeFromClipboard(context: context.context)
            })
        ))
        for index in 0 ..< MTChatAestheticsCore.maxCustomThemesCount {
            let customThemeAt: () -> MTCustomAestheticTheme? = {
                let themes = MTChatAestheticsCore.customThemes
                return index < themes.count ? themes[index] : nil
            }
            MTMenuRegistry.register(MTMenuRow(
                id: "appearance.appleGoogleStudio.customTheme.\(index)",
                section: MTAppearanceMenu.studioCustomSection,
                order: 100 + index * 10,
                title: { customThemeAt()?.title ?? "" },
                kind: .custom({ context in
                    let presentationData = context.itemListPresentationData
                    guard let theme = customThemeAt() else {
                        return ItemListCheckboxItem(
                            presentationData: presentationData,
                            systemStyle: .glass,
                            title: "",
                            style: .right,
                            checked: false,
                            zeroSeparatorInsets: false,
                            sectionId: context.sectionId,
                            action: {}
                        )
                    }
                    let isSelected = MTChatAestheticsCore.activeStyle.id == theme.id
                    let swatch = MTChatAestheticsStudio.styleSwatchImage(
                        styleId: theme.id,
                        borderColor: presentationData.theme.list.itemPrimaryTextColor
                    )
                    let angleInt = Int(theme.angleDegrees.rounded())
                    let subtitle = "\(theme.outgoingStopsRGB.count) цв. · \(angleInt)° · нажми чтобы включить"
                    return ItemListCheckboxItem(
                        presentationData: presentationData,
                        systemStyle: .glass,
                        icon: swatch,
                        iconSize: CGSize(width: 28.0, height: 28.0),
                        title: theme.title,
                        subtitle: subtitle,
                        style: .right,
                        checked: isSelected,
                        zeroSeparatorInsets: false,
                        sectionId: context.sectionId,
                        action: {
                            if isSelected {
                                MTChatAestheticsStudio.presentThemeCreator(context: context.context, editingTheme: theme)
                            } else {
                                MTMenuBinding.global(MTAppearanceSettings.aestheticsStyle).set(theme.id, in: context)
                            }
                        }
                    )
                }),
                isVisible: { _ in customThemeAt() != nil }
            ))
        }

        // Bubble Render Mode
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.studioModeSection,
            screen: screen,
            order: 200,
            header: { "Режим отрисовки бабблов" },
            footer: { _ in "Градиент даёт чистый переход цвета в каждом сообщении без грязно-серой середины. Стекло пропускает живое размытие твоих 4K-обоев сквозь сообщения." }
        ))
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.appleGoogleStudio.bubbleMode",
            section: MTAppearanceMenu.studioModeSection,
            order: 100,
            title: { "Режим бабблов" },
            kind: .discreteChoice(.global(MTAppearanceSettings.aestheticsBubbleMode), options: [
                MTMenuChoiceOption(value: MTChatBubbleRenderMode.gradient.rawValue, title: { "Градиент" }),
                MTMenuChoiceOption(value: MTChatBubbleRenderMode.glass.rawValue, title: { "Матовое стекло" })
            ])
        ))

        // Apple Signature Styles
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.studioAppleSection,
            screen: screen,
            order: 300,
            header: { "Фирменные стили Apple" }
        ))
        var appleOrder = 100
        for spec in MTChatAestheticsCore.allStyles where spec.brand == .apple {
            MTAppearanceMenu.registerAestheticStyleRow(spec: spec, section: MTAppearanceMenu.studioAppleSection, order: appleOrder)
            appleOrder += 100
        }

        // Google Signature Styles
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.studioGoogleSection,
            screen: screen,
            order: 400,
            header: { "Фирменные стили Google" }
        ))
        var googleOrder = 100
        for spec in MTChatAestheticsCore.allStyles where spec.brand == .google {
            MTAppearanceMenu.registerAestheticStyleRow(spec: spec, section: MTAppearanceMenu.studioGoogleSection, order: googleOrder)
            googleOrder += 100
        }

        // Standard Reset Row
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.studioStandardSection,
            screen: screen,
            order: 450
        ))
        if let standardSpec = MTChatAestheticsCore.allStyles.first(where: { $0.brand == .standard }) {
            MTAppearanceMenu.registerAestheticStyleRow(spec: standardSpec, section: MTAppearanceMenu.studioStandardSection, order: 100)
        }

        // Apple System Typography Quick Switcher
        MTMenuRegistry.register(section: MTMenuSectionDescriptor(
            id: MTAppearanceMenu.studioFontsSection,
            screen: screen,
            order: 500,
            header: { "Фирменные шрифты Apple" },
            footer: { _ in "Переключаются мгновенно без перезапуска приложения, с полной поддержкой кириллицы и латиницы." }
        ))
        var fontOrder = 100
        for family in [MTFontFamily.system] + MTFonts.designFamilies {
            MTMenuRegistry.register(MTMenuRow(
                id: "appearance.appleGoogleStudio.font.\(family.rawValue)",
                section: MTAppearanceMenu.studioFontsSection,
                order: fontOrder,
                title: { MTFonts.displayName(family) },
                kind: .custom({ context in
                    return MTAppearanceMenu.fontItem(family: family, context: context)
                }),
                isVisible: { _ in MTFonts.isAvailable(family) }
            ))
            fontOrder += 100
        }
    }

    private static func registerAestheticStyleRow(spec: MTChatAestheticStyleSpec, section: MTMenuSectionID, order: Int) {
        MTMenuRegistry.register(MTMenuRow(
            id: "appearance.appleGoogleStudio.style.\(spec.id)",
            section: section,
            order: order,
            title: { spec.title },
            kind: .custom({ context in
                let presentationData = context.itemListPresentationData
                let isSelected = MTChatAestheticsCore.activeStyle.id == spec.id
                let swatch = MTChatAestheticsStudio.styleSwatchImage(
                    styleId: spec.id,
                    borderColor: presentationData.theme.list.itemPrimaryTextColor
                )
                return ItemListCheckboxItem(
                    presentationData: presentationData,
                    systemStyle: .glass,
                    icon: swatch,
                    iconSize: CGSize(width: 28.0, height: 28.0),
                    title: spec.title,
                    subtitle: spec.subtitle,
                    style: .right,
                    checked: isSelected,
                    zeroSeparatorInsets: false,
                    sectionId: context.sectionId,
                    action: {
                        let nextId = (isSelected && spec.id != "off") ? "off" : spec.id
                        MTMenuBinding.global(MTAppearanceSettings.aestheticsStyle).set(nextId, in: context)
                    }
                )
            }),
            searchKeywords: { [spec.title, spec.subtitle] }
        ))
    }
}
