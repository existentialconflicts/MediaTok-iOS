import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings
import MTFeaturesShared

enum MTProfileTemplatesScreen {
    struct CatalogEntry {
        let key: String
        let title: String
        let group: String
        let get: () -> Bool
        let set: (Bool) -> Void
    }

    static func catalog() -> [CatalogEntry] {
        var list: [CatalogEntry] = []

        func addShown(_ setting: MTSetting<Bool>, _ title: String, _ group: String) {
            list.append(CatalogEntry(
                key: setting.key,
                title: title,
                group: group,
                get: { setting.value },
                set: { setting.set($0) }
            ))
        }

        func addInvertedHide(_ setting: MTSetting<Bool>, _ title: String, _ group: String) {
            list.append(CatalogEntry(
                key: setting.key,
                title: title,
                group: group,
                get: { !setting.value },
                set: { setting.set(!$0) }
            ))
        }

        // 1. Мой профиль
        let gMy = "Мой профиль и шапка Настроек"
        addShown(MTProfileElementVisibility.myShowBackButton, "Кнопка «Назад / Выход»", gMy)
        addShown(MTProfileElementVisibility.myShowQrButton, "QR-код слева вверху", gMy)
        addShown(MTProfileElementVisibility.myShowEditButton, "Кнопка «Изм.» справа вверху", gMy)
        addShown(MTProfileElementVisibility.myShowPostStoryButton, "Кнопка «+» для истории", gMy)
        addShown(MTProfileElementVisibility.myShowAvatarLoupe, "Лупа поиска на шапке", gMy)
        addShown(MTProfileElementVisibility.myShowChangePhoto, "Строка «Изменить фото»", gMy)
        addShown(MTProfileElementVisibility.myShowSetUsername, "Строка «Выбрать имя»", gMy)
        addShown(MTProfileElementVisibility.myShowUsername, "Ник (@username)", gMy)
        addShown(MTProfileElementVisibility.myShowPhone, "Номер телефона", gMy)
        addShown(MTProfileElementVisibility.myShowBio, "О себе (Описание / БИО)", gMy)
        addShown(MTProfileElementVisibility.myShowBirthday, "День рождения", gMy)
        addShown(MTProfileElementVisibility.myShowPersonalChannel, "Личный канал", gMy)
        addShown(MTProfileElementVisibility.myShowBusinessInfo, "Часы работы и адрес (Бизнес)", gMy)
        addShown(MTProfileElementVisibility.myShowId, "ID аккаунта", gMy)
        addShown(MTProfileElementVisibility.myShowRegDate, "Дата регистрации", gMy)
        addShown(MTProfileElementVisibility.myShowStarRating, "Рейтинг (уровень)", gMy)
        addShown(MTProfileElementVisibility.myShowWalletBalance, "Баланс и Кошелёк", gMy)
        addShown(MTProfileElementVisibility.myShowAccountType, "Тип аккаунта (Premium / Business)", gMy)
        addShown(MTProfileElementVisibility.myShowGifts, "Подарки (вкладка, орбиты и фон)", gMy)
        addShown(MTProfileElementVisibility.myShowStoryArchive, "Архив историй", gMy)
        addShown(MTProfileElementVisibility.myShowStories, "Все истории", gMy)
        addShown(MTProfileElementVisibility.myShowAddAlbum, "Кнопка «Добавить альбом»", gMy)

        // 2. Чужой профиль и кнопки действий
        let gOther = "Чужой профиль и кнопки действий"
        addShown(MTProfileElementVisibility.otherShowBackButton, "Кнопка «Назад / Выход»", gOther)
        addShown(MTProfileElementVisibility.otherShowEditButton, "Кнопка «Изм.» справа вверху", gOther)
        addShown(MTProfileElementVisibility.otherShowPostStoryButton, "Кнопка «+» для истории", gOther)
        addInvertedHide(MTAppearanceSettings.profileHideCallButton, "Кнопки «Позвонить» и «Видео»", gOther)
        addInvertedHide(MTAppearanceSettings.profileHideMuteButton, "Кнопка «Звук» (колокольчик)", gOther)
        addInvertedHide(MTAppearanceSettings.profileHideSearchButton, "Кнопка «Поиск»", gOther)
        addInvertedHide(MTAppearanceSettings.profileHideMoreButton, "Кнопка «Ещё (...)»", gOther)
        addInvertedHide(MTAppearanceSettings.profileHideShareButton, "Кнопка «Поделиться контактом»", gOther)
        addInvertedHide(MTAppearanceSettings.profileHideAddContactButton, "Строка «Добавить в контакты»", gOther)
        addInvertedHide(MTAppearanceSettings.profileHideBlockButton, "Строка «Заблокировать»", gOther)
        addShown(MTProfileElementVisibility.otherShowUsername, "Ник (@username)", gOther)
        addShown(MTProfileElementVisibility.otherShowPhone, "Номер телефона", gOther)
        addShown(MTProfileElementVisibility.otherShowBio, "О себе (Описание / БИО)", gOther)
        addShown(MTProfileElementVisibility.otherShowBirthday, "День рождения", gOther)
        addShown(MTProfileElementVisibility.otherShowNote, "Заметка о пользователе", gOther)
        addShown(MTProfileElementVisibility.otherShowPersonalChannel, "Личный канал", gOther)
        addShown(MTProfileElementVisibility.otherShowBusinessInfo, "Часы работы и адрес (Бизнес)", gOther)
        addShown(MTProfileElementVisibility.otherShowId, "ID пользователя / чата", gOther)
        addShown(MTAppearanceSettings.profileShowDataCenter, "Дата-центр (DC)", gOther)
        addShown(MTProfileElementVisibility.otherShowRegDate, "Дата регистрации / создания", gOther)
        addShown(MTProfileElementVisibility.otherShowStarRating, "Рейтинг (уровень)", gOther)
        addShown(MTProfileElementVisibility.otherShowWalletBalance, "Баланс / Кошелёк", gOther)
        addShown(MTProfileElementVisibility.otherShowAccountType, "Тип аккаунта", gOther)
        addShown(MTProfileElementVisibility.otherShowGifts, "Подарки (вкладка, орбиты и фон)", gOther)
        addShown(MTProfileElementVisibility.otherShowStories, "Все истории", gOther)

        // 3. Пункты MediaTok и блоки
        let gMediaTok = "Блоки и меню MediaTok"
        addShown(MTProfileVisibilitySettings.showDiscordHeader, "Баннер 4K, эффекты и рамка аватара", gMediaTok)
        addShown(MTProfileVisibilitySettings.showIntegrations, "Карточки интеграций", gMediaTok)
        addShown(MTProfileVisibilitySettings.showStreaks, "Серии общения", gMediaTok)
        addShown(MTProfileVisibilitySettings.showWishlist, "Список желаний (Wishlist)", gMediaTok)
        addShown(MTProfileVisibilitySettings.showChannelBoostRow, "Уровень канала и голоса (Визуал)", gMediaTok)
        addShown(MTProfileVisibilitySettings.showDiscordAppearance, "Меню: Баннер 4K / Шрифт / Интеграции", gMediaTok)
        addShown(MTProfileVisibilitySettings.showVisual, "Меню: Визуал и 4K-обои", gMediaTok)
        addShown(MTProfileVisibilitySettings.showNftGifts, "Меню: NFT и Подарки", gMediaTok)
        addShown(MTProfileVisibilitySettings.showChatExport, "Меню: Экспорт чата", gMediaTok)
        addShown(MTProfileVisibilitySettings.showGhostMode, "Меню: Режим призрака", gMediaTok)
        addShown(MTProfileVisibilitySettings.showAntiDelete, "Меню: Анти-удаление", gMediaTok)
        addShown(MTProfileVisibilitySettings.showChatLock, "Меню: Блокировка чата", gMediaTok)
        addShown(MTProfileVisibilitySettings.showTonkeeper, "Крипта: Tonkeeper", gMediaTok)
        addShown(MTProfileVisibilitySettings.showGramWallet, "Крипта: Gram", gMediaTok)
        addShown(MTProfileVisibilitySettings.showCryptoBot, "Крипта: CryptoBot", gMediaTok)
        addShown(MTProfileVisibilitySettings.showXRocket, "Крипта: xRocket", gMediaTok)

        return list
    }

    static func captureCurrentSnapshot() -> [String: Bool] {
        var dict: [String: Bool] = [:]
        for item in catalog() {
            dict[item.key] = item.get()
        }
        return dict
    }

    static func restoreFullStandardEverywhere() {
        MTProfileElementVisibility.applyStandardTemplate()
        MTProfileVisibilitySettings.setAll(true)
        MTAppearanceSettings.profileShowId.set(true)
        MTAppearanceSettings.profileShowDates.set(true)
        MTAppearanceSettings.profileHideDescription.set(false)
        MTAppearanceSettings.profileHideShareButton.set(false)
        MTAppearanceSettings.profileHideStarRating.set(false)
        MTAppearanceSettings.profileHideCallButton.set(false)
        MTAppearanceSettings.profileHideMuteButton.set(false)
        MTAppearanceSettings.profileHideSearchButton.set(false)
        MTAppearanceSettings.profileHideMoreButton.set(false)
        MTAppearanceSettings.profileHideAddContactButton.set(false)
        MTAppearanceSettings.profileHideBlockButton.set(false)

        // Unhide "Мой профиль" in Settings tab if it was previously hidden
        let hiddenSetting = MTSetting<[String]>("interface.settingsTab.hidden", default: [])
        var hidden = hiddenSetting.value
        if hidden.contains("myProfile") {
            hidden.removeAll(where: { $0 == "myProfile" })
            hiddenSetting.set(hidden)
            MTSettingsTabHooks.invalidate()
        }
        MTPeerInfoHooks.invalidateLayout()
    }

    static func applyMergedActiveTemplates() {
        let templates = MTProfileElementVisibility.savedTemplates()
        let activeIds = MTProfileElementVisibility.activeTemplateIds()
        let selected = templates.filter { activeIds.contains($0.id) }
        guard !selected.isEmpty else {
            return
        }
        let entries = catalog()
        for entry in entries {
            var visible = true
            for tpl in selected {
                if let val = tpl.values[entry.key], !val {
                    visible = false
                    break
                }
            }
            entry.set(visible)
        }
        MTAppearanceSettings.profileHideDescription.set(false)
        MTAppearanceSettings.profileHideStarRating.set(false)
        MTAppearanceSettings.profileShowId.set(true)
        MTAppearanceSettings.profileShowDates.set(true)
        MTPeerInfoHooks.invalidateLayout()
    }

    static func makeManagerController(context: AccountContext) -> ViewController {
        let revision = ValuePromise<Int>(0, ignoreRepeated: false)
        var rev = 0
        weak var weakVC: ItemListController?
        let bump: () -> Void = {
            rev &+= 1
            revision.set(rev)
        }

        let signal = combineLatest(queue: .mainQueue(), revision.get(), MTSettingsStore.shared.revision)
        |> map { _, _ -> MTNativeScreenModel in
            var model = MTNativeScreenModel(title: "Шаблоны профиля")
            let templates = MTProfileElementVisibility.savedTemplates()
            let activeIds = MTProfileElementVisibility.activeTemplateIds()

            model.sections.append([
                MTNativeRow(id: "create_new", kind: .action(title: "Создать новый шаблон в конструкторе", destructive: false, enabled: true)),
                MTNativeRow(id: "save_current", kind: .action(title: "Сохранить текущие тумблеры как шаблон", destructive: false, enabled: true)),
                MTNativeRow(id: "import_code", kind: .action(title: "Импортировать шаблон из буфера обмена", destructive: false, enabled: true)),
                MTNativeRow(id: "f_create", kind: .footer("Можно включать сразу несколько шаблонов одновременно (их скрытые элементы объединяются) и делиться шаблонами с друзьями по коду mt-profile-tpl://."))
            ])

            model.tap["create_new"] = {
                let editor = makeBuilderController(context: context, existing: nil, onSaved: {
                    bump()
                })
                mtPushNativeController(editor, context: context, from: weakVC)
            }

            model.tap["save_current"] = {
                let nextIdx = MTProfileElementVisibility.savedTemplates().count + 1
                mtPresentNativePrompt(
                    context: context,
                    from: weakVC,
                    title: "Название шаблона",
                    subtitle: "Текущие настройки всех кнопок профиля будут сохранены в этот шаблон.",
                    value: "Мой шаблон \(nextIdx)",
                    placeholder: "Например: Чистый чат",
                    apply: { rawName in
                        let clean = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let finalName = clean.isEmpty ? "Мой шаблон \(nextIdx)" : clean
                        let snap = captureCurrentSnapshot()
                        var list = MTProfileElementVisibility.savedTemplates()
                        let tpl = MTProfileSavedTemplate(name: finalName, values: snap)
                        list.append(tpl)
                        MTProfileElementVisibility.saveTemplates(list)
                        var active = MTProfileElementVisibility.activeTemplateIds()
                        active.insert(tpl.id)
                        MTProfileElementVisibility.setActiveTemplateIds(active)
                        bump()
                        mtPresentNativeToast(context: context, from: weakVC, text: "Шаблон «\(finalName)» сохранён")
                    }
                )
            }

            model.tap["import_code"] = {
                let clip = UIPasteboard.general.string ?? ""
                if let imported = MTProfileSavedTemplate.importCode(clip) {
                    var list = MTProfileElementVisibility.savedTemplates()
                    list.append(imported)
                    MTProfileElementVisibility.saveTemplates(list)
                    bump()
                    mtPresentNativeToast(context: context, from: weakVC, text: "Импортирован шаблон «\(imported.name)»")
                } else {
                    mtPresentNativePrompt(
                        context: context,
                        from: weakVC,
                        title: "Импорт шаблона",
                        subtitle: "Вставьте код шаблона (mt-profile-tpl://...):",
                        value: "",
                        placeholder: "mt-profile-tpl://...",
                        characterLimit: 16384,
                        apply: { pasted in
                            if let imported = MTProfileSavedTemplate.importCode(pasted) {
                                var list = MTProfileElementVisibility.savedTemplates()
                                list.append(imported)
                                MTProfileElementVisibility.saveTemplates(list)
                                bump()
                                mtPresentNativeToast(context: context, from: weakVC, text: "Импортирован шаблон «\(imported.name)»")
                            } else {
                                mtPresentNativeToast(context: context, from: weakVC, text: "Неверный формат кода шаблона")
                            }
                        }
                    )
                }
            }

            if !templates.isEmpty {
                var multiRows: [MTNativeRow] = [
                    MTNativeRow(id: "h_multi", kind: .header("Мультивыбор шаблонов (несколько сразу)"))
                ]
                for tpl in templates {
                    let isChecked = activeIds.contains(tpl.id)
                    let totalKeys = catalog().count
                    let shownCount = catalog().filter { tpl.values[$0.key] ?? true }.count
                    let sub = "Видимо элементов: \(shownCount) из \(totalKeys)"
                    let rowId = "multi_\(tpl.id)"
                    multiRows.append(MTNativeRow(id: rowId, kind: .check(title: tpl.name, subtitle: sub, checked: isChecked)))
                    model.tap[rowId] = {
                        var current = MTProfileElementVisibility.activeTemplateIds()
                        if current.contains(tpl.id) {
                            current.remove(tpl.id)
                        } else {
                            current.insert(tpl.id)
                        }
                        MTProfileElementVisibility.setActiveTemplateIds(current)
                        if current.isEmpty {
                            restoreFullStandardEverywhere()
                        } else {
                            applyMergedActiveTemplates()
                        }
                        bump()
                    }
                }
                multiRows.append(MTNativeRow(id: "f_multi", kind: .footer("Отметьте галочками один или сразу несколько шаблонов — они мгновенно объединятся и применятся.")))
                model.sections.append(multiRows)

                var editRows: [MTNativeRow] = [
                    MTNativeRow(id: "h_manage", kind: .header("Редактирование и отправка шаблонов"))
                ]
                for tpl in templates {
                    let rowId = "manage_\(tpl.id)"
                    editRows.append(MTNativeRow(id: rowId, kind: .disclosure(title: tpl.name, label: "Изменить / Поделиться", icon: nil, enabled: true)))
                    model.tap[rowId] = {
                        mtPresentNativeActionSheet(
                            context: context,
                            from: weakVC,
                            title: tpl.name,
                            buttons: [
                                (title: "Редактировать тумблеры шаблона", isDestructive: false, action: {
                                    let editor = makeBuilderController(context: context, existing: tpl, onSaved: {
                                        if MTProfileElementVisibility.activeTemplateIds().contains(tpl.id) {
                                            applyMergedActiveTemplates()
                                        }
                                        bump()
                                    })
                                    mtPushNativeController(editor, context: context, from: weakVC)
                                }),
                                (title: "Поделиться шаблоном", isDestructive: false, action: {
                                    guard let code = tpl.exportCode() else { return }
                                    UIPasteboard.general.string = code
                                    let activity = UIActivityViewController(activityItems: [code], applicationActivities: nil)
                                    let root = weakVC?.view.window?.rootViewController
                                    MTModalPresenter.presentOnTopmost(activity, preferredRoot: root)
                                }),
                                (title: "Скопировать код шаблона", isDestructive: false, action: {
                                    if let code = tpl.exportCode() {
                                        UIPasteboard.general.string = code
                                        mtPresentNativeToast(context: context, from: weakVC, text: "Код шаблона скопирован в буфер обмена")
                                    }
                                }),
                                (title: "Переименовать", isDestructive: false, action: {
                                    mtPresentNativePrompt(
                                        context: context,
                                        from: weakVC,
                                        title: "Переименовать шаблон",
                                        value: tpl.name,
                                        placeholder: "Название шаблона",
                                        apply: { newName in
                                            let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                                            guard !clean.isEmpty else { return }
                                            var list = MTProfileElementVisibility.savedTemplates()
                                            if let idx = list.firstIndex(where: { $0.id == tpl.id }) {
                                                list[idx].name = clean
                                                MTProfileElementVisibility.saveTemplates(list)
                                                bump()
                                            }
                                        }
                                    )
                                }),
                                (title: "Удалить шаблон", isDestructive: true, action: {
                                    var list = MTProfileElementVisibility.savedTemplates()
                                    list.removeAll(where: { $0.id == tpl.id })
                                    MTProfileElementVisibility.saveTemplates(list)
                                    var active = MTProfileElementVisibility.activeTemplateIds()
                                    active.remove(tpl.id)
                                    MTProfileElementVisibility.setActiveTemplateIds(active)
                                    bump()
                                })
                            ]
                        )
                    }
                }
                model.sections.append(editRows)
            }

            model.sections.append([
                MTNativeRow(id: "restore_all", kind: .action(title: "Показать все кнопки и пункты (Стандарт)", destructive: false, enabled: true))
            ])
            model.tap["restore_all"] = {
                restoreFullStandardEverywhere()
                bump()
                mtPresentNativeToast(context: context, from: weakVC, text: "Все кнопки профиля и строка «Мой профиль» включены")
            }

            return model
        }

        let vc = mtMakeNativeListController(context: context, model: signal)
        weakVC = vc
        return vc
    }

    static func makeBuilderController(context: AccountContext, existing: MTProfileSavedTemplate?, onSaved: @escaping () -> Void) -> ViewController {
        let entries = catalog()
        let nextNum = MTProfileElementVisibility.savedTemplates().count + 1
        let nameBox = Atomic<String>(value: existing?.name ?? "Мой шаблон \(nextNum)")
        var initialValues: [String: Bool] = [:]
        for item in entries {
            initialValues[item.key] = existing?.values[item.key] ?? item.get()
        }
        let valuesBox = Atomic<[String: Bool]>(value: initialValues)
        let revision = ValuePromise<Int>(0, ignoreRepeated: false)
        var rev = 0
        weak var weakVC: ItemListController?
        let bump: () -> Void = {
            rev &+= 1
            revision.set(rev)
        }

        let saveImpl: () -> Void = {
            let rawName = nameBox.with { $0 }.trimmingCharacters(in: .whitespacesAndNewlines)
            let finalName = rawName.isEmpty ? "Мой шаблон \(nextNum)" : rawName
            let vals = valuesBox.with { $0 }
            var list = MTProfileElementVisibility.savedTemplates()
            let savedId: String
            if let existing, let idx = list.firstIndex(where: { $0.id == existing.id }) {
                list[idx].name = finalName
                list[idx].values = vals
                savedId = existing.id
            } else {
                let tpl = MTProfileSavedTemplate(name: finalName, values: vals)
                list.append(tpl)
                savedId = tpl.id
            }
            MTProfileElementVisibility.saveTemplates(list)
            var active = MTProfileElementVisibility.activeTemplateIds()
            if active.isEmpty {
                active.insert(savedId)
                MTProfileElementVisibility.setActiveTemplateIds(active)
            }
            if MTProfileElementVisibility.activeTemplateIds().contains(savedId) {
                applyMergedActiveTemplates()
            }
            onSaved()
            if let nav = weakVC?.navigationController as? NavigationController {
                let _ = nav.popViewController(animated: true)
            } else {
                weakVC?.dismiss()
            }
        }

        let signal = revision.get()
        |> map { _ -> MTNativeScreenModel in
            var model = MTNativeScreenModel(title: existing == nil ? "Новый шаблон" : "Редактор шаблона")
            model.rightButton = (title: "Сохранить", enabled: true, action: saveImpl)

            model.sections.append([
                MTNativeRow(id: "h_name", kind: .header("Название шаблона")),
                MTNativeRow(id: "tpl_name", kind: .input(text: nameBox.with { $0 }, placeholder: "Введите название шаблона")),
                MTNativeRow(id: "all_on", kind: .action(title: "Включить все элементы в шаблоне", destructive: false, enabled: true)),
                MTNativeRow(id: "all_off", kind: .action(title: "Скрыть все элементы в шаблоне", destructive: false, enabled: true))
            ])
            model.text["tpl_name"] = { text in
                let _ = nameBox.swap(text)
            }
            model.tap["all_on"] = {
                let _ = valuesBox.modify { cur in
                    var next = cur
                    for item in entries { next[item.key] = true }
                    return next
                }
                bump()
            }
            model.tap["all_off"] = {
                let _ = valuesBox.modify { cur in
                    var next = cur
                    for item in entries { next[item.key] = false }
                    return next
                }
                bump()
            }

            let curVals = valuesBox.with { $0 }
            var groupsOrder: [String] = []
            var grouped: [String: [CatalogEntry]] = [:]
            for item in entries {
                if grouped[item.group] == nil {
                    groupsOrder.append(item.group)
                    grouped[item.group] = []
                }
                grouped[item.group]?.append(item)
            }

            for grp in groupsOrder {
                guard let items = grouped[grp] else { continue }
                var rows: [MTNativeRow] = [MTNativeRow(id: "h_\(grp)", kind: .header(grp))]
                for item in items {
                    let rowId = "k_\(item.key)"
                    let val = curVals[item.key] ?? true
                    rows.append(MTNativeRow(id: rowId, kind: .toggle(title: item.title, value: val, enabled: true)))
                    model.toggle[rowId] = { newValue in
                        let _ = valuesBox.modify { cur in
                            var next = cur
                            next[item.key] = newValue
                            return next
                        }
                        bump()
                    }
                }
                model.sections.append(rows)
            }

            return model
        }

        let vc = mtMakeNativeListController(context: context, model: signal)
        weakVC = vc
        return vc
    }
}
