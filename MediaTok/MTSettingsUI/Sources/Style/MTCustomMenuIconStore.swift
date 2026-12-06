import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ComponentFlow
import EmojiStatusComponent
import MTCore

/// User-selected custom icon for any MediaTok Settings category or row.
public enum MTCustomMenuIconChoice: Equatable {
    case systemDefault
    case premiumEmoji(fileId: Int64)
    case sfSymbol(String)
    case imageFile(String)

    var serialized: String? {
        switch self {
        case .systemDefault:
            return nil
        case let .premiumEmoji(fileId):
            return "emoji:\(fileId)"
        case let .sfSymbol(name):
            return "sf:\(name)"
        case let .imageFile(name):
            return "img:\(name)"
        }
    }

    init(serialized: String?) {
        guard let raw = serialized, !raw.isEmpty else {
            self = .systemDefault
            return
        }
        if raw.hasPrefix("emoji:"), let id = Int64(raw.dropFirst(6)), id != 0 {
            self = .premiumEmoji(fileId: id)
        } else if raw.hasPrefix("sf:") {
            let name = String(raw.dropFirst(3))
            self = name.isEmpty ? .systemDefault : .sfSymbol(name)
        } else if raw.hasPrefix("img:") {
            let file = String(raw.dropFirst(4))
            self = file.isEmpty ? .systemDefault : .imageFile(file)
        } else {
            self = .systemDefault
        }
    }
}

/// Persistent store for user-customized section & row icons (Telegram Premium Emoji, SF Symbols, or gallery images).
public final class MTCustomMenuIconStore: @unchecked Sendable {
    public static let shared = MTCustomMenuIconStore()

    private static let defaultsKey = "mediatok.menu.custom_icons.v1"
    private static let cleanedAutopickMigrationKey = "mediatok.menu.custom_icons.cleaned_autopick_v1"
    private static let cleanedAutopickV2Key = "mediatok.menu.custom_icons.cleaned_autopick_v2"
    private let lock = NSLock()
    private var entries: [String: String] = [:]
    private var imageCache: [String: UIImage] = [:]
    private var missingImageFiles: Set<String> = []
    private let revisionPromise = ValuePromise<Int>(0, ignoreRepeated: false)
    private var revisionCounter: Int = 0

    public var revision: Signal<Int, NoError> {
        return self.revisionPromise.get()
    }

    private init() {
        let _ = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.lock.lock()
            self.imageCache.removeAll()
            self.lock.unlock()
        }
        if let saved = UserDefaults.standard.dictionary(forKey: Self.defaultsKey) as? [String: String] {
            self.entries = saved
        }
        if !UserDefaults.standard.bool(forKey: Self.cleanedAutopickMigrationKey) {
            UserDefaults.standard.set(true, forKey: Self.cleanedAutopickMigrationKey)
            var changed = false
            // One-time cleanup on upgrade to b3831: clear legacy auto-picked emoji on Privacy (e.g. orange icon / status checkmarks).
            if let privacyRaw = self.entries["category.privacy"], privacyRaw.hasPrefix("emoji:") {
                self.entries.removeValue(forKey: "category.privacy")
                changed = true
            }
            // If multiple main sections carry legacy auto-picked emoji:... entries, clear them while preserving user SF/image icons.
            let autoPickedEmojiCategories = self.entries.filter { key, value in
                key.hasPrefix("category.") && value.hasPrefix("emoji:")
            }
            if autoPickedEmojiCategories.count >= 3 {
                for (key, value) in self.entries where value.hasPrefix("emoji:") {
                    if key.hasPrefix("category.") || key.hasPrefix("root.") {
                        self.entries.removeValue(forKey: key)
                        changed = true
                    }
                }
            }
            if changed {
                UserDefaults.standard.set(self.entries, forKey: Self.defaultsKey)
            }
        }
        if !UserDefaults.standard.bool(forKey: Self.cleanedAutopickV2Key) {
            UserDefaults.standard.set(true, forKey: Self.cleanedAutopickV2Key)
            var changed = false
            if let privacyRaw = self.entries["category.privacy"], privacyRaw.hasPrefix("emoji:") {
                self.entries.removeValue(forKey: "category.privacy")
                changed = true
            }
            let emojiCategories = self.entries.filter { $0.key.hasPrefix("category.") && $0.value.hasPrefix("emoji:") }
            if emojiCategories.count >= 2 {
                for (key, value) in self.entries where value.hasPrefix("emoji:") && (key.hasPrefix("category.") || key.hasPrefix("root.")) {
                    self.entries.removeValue(forKey: key)
                    changed = true
                }
            }
            if changed {
                UserDefaults.standard.set(self.entries, forKey: Self.defaultsKey)
            }
        }
    }

    public func choice(for key: String) -> MTCustomMenuIconChoice {
        self.lock.lock()
        let raw = self.entries[key]
        self.lock.unlock()
        return MTCustomMenuIconChoice(serialized: raw)
    }

    public func setChoice(_ choice: MTCustomMenuIconChoice, for key: String) {
        self.setChoice(choice, forKeys: [key])
    }

    public func setChoice(_ choice: MTCustomMenuIconChoice, forKeys keys: [String]) {
        guard !keys.isEmpty else { return }
        self.lock.lock()
        let serialized = choice.serialized
        for key in keys {
            if let serialized {
                self.entries[key] = serialized
            } else {
                self.entries.removeValue(forKey: key)
            }
        }
        let snapshot = self.entries
        self.imageCache.removeAll()
        self.missingImageFiles.removeAll()
        self.revisionCounter += 1
        let nextRev = self.revisionCounter
        self.lock.unlock()

        UserDefaults.standard.set(snapshot, forKey: Self.defaultsKey)
        self.revisionPromise.set(nextRev)
    }

    @discardableResult
    public func clearAllEmojiIcons() -> Int {
        self.lock.lock()
        let emojiKeys = self.entries.compactMap { key, value -> String? in
            value.hasPrefix("emoji:") ? key : nil
        }
        guard !emojiKeys.isEmpty else {
            self.lock.unlock()
            return 0
        }
        for key in emojiKeys {
            self.entries.removeValue(forKey: key)
        }
        let snapshot = self.entries
        self.revisionCounter += 1
        let nextRev = self.revisionCounter
        self.lock.unlock()

        UserDefaults.standard.set(snapshot, forKey: Self.defaultsKey)
        self.revisionPromise.set(nextRev)
        return emojiKeys.count
    }

    public var emojiIconCount: Int {
        self.lock.lock()
        let count = self.entries.values.filter { $0.hasPrefix("emoji:") }.count
        self.lock.unlock()
        return count
    }

    public func resetAll() {
        self.lock.lock()
        self.entries.removeAll()
        self.imageCache.removeAll()
        self.missingImageFiles.removeAll()
        self.revisionCounter += 1
        let nextRev = self.revisionCounter
        self.lock.unlock()

        UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
        if let dir = Self.iconsDirectory() {
            try? FileManager.default.removeItem(at: dir)
        }
        self.revisionPromise.set(nextRev)
    }

    public var customCount: Int {
        self.lock.lock()
        let count = self.entries.count
        self.lock.unlock()
        return count
    }

    public func saveCustomImage(_ image: UIImage, for key: String) -> String? {
        return self.saveCustomImage(image, forKeys: [key])
    }

    @discardableResult
    public func saveCustomImage(_ image: UIImage, forKeys keys: [String]) -> String? {
        guard !keys.isEmpty, let dir = Self.iconsDirectory() else {
            return nil
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let prefix: String
        if keys.count == 1 {
            prefix = keys[0].replacingOccurrences(of: "[^a-zA-Z0-9._-]", with: "_", options: .regularExpression)
        } else {
            prefix = "batch_\(keys.count)"
        }
        let fileName = "\(prefix)_\(Int(Date().timeIntervalSince1970))_\(Int.random(in: 1000 ... 9999)).png"
        let targetURL = dir.appendingPathComponent(fileName)

        let side: CGFloat = 72.0
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        let rendered = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            let bounds = CGRect(x: 0.0, y: 0.0, width: side, height: side)
            UIBezierPath(roundedRect: bounds, cornerRadius: 16.0).addClip()
            let srcSize = image.size
            let scale = max(side / max(1.0, srcSize.width), side / max(1.0, srcSize.height))
            let drawW = srcSize.width * scale
            let drawH = srcSize.height * scale
            image.draw(in: CGRect(x: (side - drawW) / 2.0, y: (side - drawH) / 2.0, width: drawW, height: drawH))
        }
        guard let pngData = rendered.pngData() else {
            return nil
        }
        do {
            try pngData.write(to: targetURL, options: .atomic)
            self.setChoice(.imageFile(fileName), forKeys: keys)
            return fileName
        } catch {
            return nil
        }
    }

    public func resolvedImage(for choice: MTCustomMenuIconChoice, theme: PresentationTheme) -> UIImage? {
        switch choice {
        case .systemDefault, .premiumEmoji:
            return nil
        case let .sfSymbol(name):
            return mtMenuIcon(.system(name), theme: theme)
        case let .imageFile(fileName):
            let safeName = URL(fileURLWithPath: fileName).lastPathComponent
            guard !safeName.isEmpty, safeName != ".", safeName != ".." else {
                return nil
            }
            self.lock.lock()
            if let cached = self.imageCache[safeName] {
                self.lock.unlock()
                return cached
            }
            if self.missingImageFiles.contains(safeName) {
                self.lock.unlock()
                return nil
            }
            self.lock.unlock()
            guard let dir = Self.iconsDirectory() else {
                return nil
            }
            let url = dir.appendingPathComponent(safeName)
            guard let raw = UIImage(contentsOfFile: url.path) else {
                self.lock.lock()
                self.missingImageFiles.insert(safeName)
                self.lock.unlock()
                return nil
            }
            let targetSize = CGSize(width: 24.0, height: 24.0)
            let resized = UIGraphicsImageRenderer(size: targetSize).image { _ in
                let rect = CGRect(origin: .zero, size: targetSize)
                UIBezierPath(roundedRect: rect, cornerRadius: 6.0).addClip()
                raw.draw(in: rect)
            }.withRenderingMode(.alwaysOriginal)
            self.lock.lock()
            self.imageCache[safeName] = resized
            self.lock.unlock()
            return resized
        }
    }

    public func emojiComponent(for fileId: Int64, context: AccountContext, theme: PresentationTheme) -> AnyComponent<Empty> {
        return AnyComponent(EmojiStatusComponent(
            context: context,
            animationCache: context.animationCache,
            animationRenderer: context.animationRenderer,
            content: .animation(
                content: .customEmoji(fileId: fileId),
                size: CGSize(width: 24.0, height: 24.0),
                placeholderColor: theme.list.mediaPlaceholderColor,
                themeColor: theme.list.itemAccentColor,
                loopMode: .forever
            ),
            isVisibleForAnimations: context.sharedContext.energyUsageSettings.loopEmoji,
            action: nil
        ))
    }

    private static func iconsDirectory() -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base.appendingPathComponent("mediatok/menu_icons", isDirectory: true)
    }
}

/// Opens the native MediaTok Section & Premium Emoji Icon Customizer.
public func mtPresentMenuIconStudio(context: MTMenuContext) {
    let vc = MTMenuIconStudioViewController(accountContext: context.context, presentationData: context.presentationData)
    let nav = UINavigationController(rootViewController: vc)
    nav.modalPresentationStyle = .pageSheet
    context.presentNative(nav)
}

// MARK: - Studio Targets

private struct MTIconTarget {
    let key: String
    let title: String
    let subtitle: String
    let defaultIcon: MTMenuIcon
}

private func mtBuildIconTargets() -> [MTIconTarget] {
    var list: [MTIconTarget] = []
    for cat in MTMenuCategory.allCases {
        list.append(MTIconTarget(
            key: "category.\(cat.rawValue)",
            title: cat.title,
            subtitle: MTStrings.Interface.IconStudio.mainSectionSubtitle,
            defaultIcon: cat.icon
        ))
    }
    let rootRows = MTMenuStorage.shared.rows(in: MTMenuSectionID("root.mediatokStudio"))
    for row in rootRows {
        let rowIcon = row.icon ?? .system("square.grid.2x2")
        list.append(MTIconTarget(
            key: row.id,
            title: row.title(),
            subtitle: MTStrings.Interface.IconStudio.exclusivesSubtitle,
            defaultIcon: rowIcon
        ))
    }
    for cat in MTMenuCategory.allCases {
        for section in MTMenuStorage.shared.sections(for: .category(cat)) {
            for row in MTMenuStorage.shared.rows(in: section.id) {
                guard case .tab = row.kind else { continue }
                list.append(MTIconTarget(
                    key: row.id,
                    title: row.title(),
                    subtitle: cat.title,
                    defaultIcon: row.icon ?? cat.icon
                ))
            }
        }
    }
    return list
}

private let mtCuratedSfSymbols: [(symbol: String, title: String)] = [
    // Звёзды, бейджи, акценты
    ("sparkles", "Искры"),
    ("crown.fill", "Корона"),
    ("star.fill", "Звезда"),
    ("star.circle.fill", "Звезда в круге"),
    ("flame.fill", "Огонь"),
    ("bolt.fill", "Молния"),
    ("bolt.circle.fill", "Молния в круге"),
    ("heart.fill", "Сердце"),
    ("checkmark.seal.fill", "Галочка-печать"),
    ("rosette", "Розетка"),
    ("trophy.fill", "Трофей"),
    ("gift.fill", "Подарок"),
    ("wand.and.stars", "Магия"),
    ("moon.stars.fill", "Ночь и звёзды"),
    ("sun.max.fill", "Солнце"),
    // Безопасность и приватность
    ("eye.slash.fill", "Скрытый / Призрак"),
    ("eye.fill", "Глаз"),
    ("shield.fill", "Щит"),
    ("shield.lefthalf.filled", "Щит-половина"),
    ("checkmark.shield.fill", "Щит с галочкой"),
    ("bolt.shield.fill", "Щит с молнией"),
    ("lock.shield.fill", "Щит с замком"),
    ("exclamationmark.shield.fill", "Щит-тревога"),
    ("lock.fill", "Замок"),
    ("lock.open.fill", "Открытый замок"),
    ("lock.circle.fill", "Замок в круге"),
    ("key.fill", "Ключ"),
    ("key.horizontal.fill", "Горизонтальный ключ"),
    ("faceid", "Face ID"),
    ("touchid", "Touch ID"),
    ("hand.raised.fill", "Стоп / Защита"),
    ("nosign", "Блокировка"),
    // Чаты, сообщения и папки
    ("message.fill", "Чат"),
    ("message.badge.filled.fill", "Чат с точкой"),
    ("bubble.left.fill", "Облако чата"),
    ("bubble.left.and.bubble.right.fill", "Диалоги"),
    ("text.bubble.fill", "Текст-чат"),
    ("ellipsis.bubble.fill", "Набор текста"),
    ("quote.bubble.fill", "Цитата"),
    ("paperplane.fill", "Отправка"),
    ("paperplane.circle.fill", "Самолётик в круге"),
    ("tray.full.fill", "Входящие"),
    ("archivebox.fill", "Архив"),
    ("pin.fill", "Закреп"),
    ("bookmark.fill", "Закладка"),
    ("tag.fill", "Тег"),
    ("flag.fill", "Флаг"),
    ("bell.fill", "Уведомления"),
    ("bell.slash.fill", "Без звука"),
    ("megaphone.fill", "Канал / Рупор"),
    ("folder.fill", "Папка"),
    ("doc.text.fill", "Документ"),
    // Медиа, аудио, камера, звонки
    ("waveform", "Аудиоволна"),
    ("waveform.circle.fill", "Голос в круге"),
    ("mic.fill", "Микрофон"),
    ("music.note", "Музыка"),
    ("music.note.list", "Плейлист"),
    ("headphones", "Наушники"),
    ("speaker.wave.3.fill", "Звук"),
    ("play.rectangle.fill", "Видеоплеер"),
    ("play.circle.fill", "Воспроизвести"),
    ("film.fill", "Фильм"),
    ("tv.fill", "Экран / ТВ"),
    ("camera.fill", "Камера"),
    ("video.fill", "Видеозвонок"),
    ("photo.fill", "Фото"),
    ("photo.stack.fill", "Галерея"),
    ("phone.fill", "Звонок"),
    ("phone.arrow.up.right.fill", "Исходящий звонок"),
    // Крипто и финансы
    ("diamond.fill", "Кристалл / TON"),
    ("bitcoinsign.circle.fill", "Биткоин"),
    ("dollarsign.circle.fill", "Доллар"),
    ("rublesign.circle.fill", "Рубль"),
    ("creditcard.fill", "Карта"),
    ("banknote.fill", "Купюра"),
    ("wallet.pass.fill", "Кошелёк"),
    ("chart.line.uptrend.xyaxis", "График роста"),
    ("chart.bar.fill", "Аналитика"),
    ("bag.fill", "Маркет"),
    ("cart.fill", "Корзина"),
    // Интерфейс и оформление
    ("paintbrush.fill", "Кисть"),
    ("paintpalette.fill", "Палитра"),
    ("eyedropper.halffull", "Пипетка"),
    ("cube.transparent", "Стекло"),
    ("cube.fill", "Куб"),
    ("square.grid.2x2.fill", "Сетка"),
    ("rectangle.3.group.fill", "Блоки"),
    ("sidebar.left", "Панель"),
    ("slider.horizontal.3", "Ползунки"),
    ("switch.2", "Переключатели"),
    ("magnifyingglass", "Поиск"),
    ("textformat", "Шрифт"),
    // Облака, сеть и прокси
    ("cloud.fill", "Облако"),
    ("icloud.fill", "iCloud"),
    ("cloud.bolt.fill", "Облако-молния"),
    ("globe", "Сеть / Глобус"),
    ("network", "Сеть-узлы"),
    ("wifi", "Wi-Fi"),
    ("antenna.radiowaves.left.and.right", "Сигнал / Прокси"),
    // Инструменты, железо, люди
    ("cpu", "Процессор"),
    ("memorychip.fill", "Чип"),
    ("terminal.fill", "Терминал"),
    ("chevron.left.forwardslash.chevron.right", "Код"),
    ("wrench.and.screwdriver.fill", "Инструменты"),
    ("hammer.fill", "Сборка"),
    ("gearshape.fill", "Настройки"),
    ("gearshape.2.fill", "Механизм"),
    ("person.crop.circle.fill", "Профиль"),
    ("person.2.fill", "Друзья"),
    ("person.3.fill", "Группа"),
    ("gamecontroller.fill", "Игры"),
    ("clock.fill", "Часы"),
    ("timer", "Таймер")
]

// MARK: - Main Icon Customizer Screen

private final class MTMenuIconStudioViewController: UITableViewController, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private let accountContext: AccountContext
    private let presentationData: PresentationData
    private var targets: [MTIconTarget] = []
    private var pendingImageTargetKeys: [String] = []

    init(accountContext: AccountContext, presentationData: PresentationData) {
        self.accountContext = accountContext
        self.presentationData = presentationData
        super.init(style: .insetGrouped)
        self.targets = mtBuildIconTargets()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = MTStrings.Interface.IconStudio.title
        self.tableView.register(MTIconStudioCell.self, forCellReuseIdentifier: "MTIconStudioCell")
        self.tableView.rowHeight = 56.0
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(title: MTStrings.Interface.IconStudio.close, style: .done, target: self, action: #selector(self.closeTapped))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: MTStrings.Interface.IconStudio.reset, style: .plain, target: self, action: #selector(self.resetAllTapped))
    }

    @objc private func closeTapped() {
        self.dismiss(animated: true)
    }

    @objc private func resetAllTapped() {
        let emojiCount = MTCustomMenuIconStore.shared.emojiIconCount
        if emojiCount > 0 {
            mtPresentMenuActionSheet(
                context: self.accountContext,
                title: MTStrings.Interface.IconStudio.resetSheetTitle,
                buttons: [
                    (MTStrings.Interface.IconStudio.clearEmojiOnly(count: emojiCount), false, { [weak self] in
                        let _ = MTCustomMenuIconStore.shared.clearAllEmojiIcons()
                        self?.tableView.reloadData()
                    }),
                    (MTStrings.Interface.IconStudio.resetAll, true, { [weak self] in
                        MTCustomMenuIconStore.shared.resetAll()
                        self?.tableView.reloadData()
                    })
                ]
            )
            return
        }
        mtPresentMenuAlert(
            context: self.accountContext,
            title: MTStrings.Interface.IconStudio.resetAllTitle,
            text: MTStrings.Interface.IconStudio.resetAllText,
            confirmTitle: MTStrings.Interface.IconStudio.reset,
            destructive: true,
            confirmAction: { [weak self] in
                MTCustomMenuIconStore.shared.resetAll()
                self?.tableView.reloadData()
            }
        )
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        return 2
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return section == 0 ? MTStrings.Interface.IconStudio.batchHeader : MTStrings.Interface.IconStudio.individualHeader
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 0 {
            return MTStrings.Interface.IconStudio.batchFooter
        }
        return nil
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section == 0 {
            return MTCustomMenuIconStore.shared.emojiIconCount > 0 ? 3 : 2
        }
        return self.targets.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let cell = tableView.dequeueReusableCell(withIdentifier: "MTIconStudioBulkCell")
                ?? UITableViewCell(style: .subtitle, reuseIdentifier: "MTIconStudioBulkCell")
            cell.textLabel?.textColor = .label
            cell.detailTextLabel?.textColor = .secondaryLabel
            cell.imageView?.tintColor = nil
            cell.accessoryType = .disclosureIndicator
            if indexPath.row == 0 {
                cell.textLabel?.text = MTStrings.Interface.IconStudio.batchAllTitle
                cell.detailTextLabel?.text = MTStrings.Interface.IconStudio.batchAllSubtitle(count: self.targets.count)
                cell.imageView?.image = UIImage(systemName: "photo.stack.fill")
            } else if indexPath.row == 1 {
                cell.textLabel?.text = MTStrings.Interface.IconStudio.batchPickTitle
                cell.detailTextLabel?.text = MTStrings.Interface.IconStudio.batchPickSubtitle
                cell.imageView?.image = UIImage(systemName: "checklist")
            } else {
                let count = MTCustomMenuIconStore.shared.emojiIconCount
                cell.textLabel?.text = MTStrings.Interface.IconStudio.clearEmojiTitle(count: count)
                cell.detailTextLabel?.text = MTStrings.Interface.IconStudio.clearEmojiSubtitle
                cell.textLabel?.textColor = .systemRed
                cell.imageView?.image = UIImage(systemName: "trash.circle")
                cell.imageView?.tintColor = .systemRed
                cell.accessoryType = .none
            }
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: "MTIconStudioCell", for: indexPath) as! MTIconStudioCell
        guard self.targets.indices.contains(indexPath.row) else { return cell }
        let target = self.targets[indexPath.row]
        let choice = MTCustomMenuIconStore.shared.choice(for: target.key)
        cell.configure(
            target: target,
            choice: choice,
            context: self.accountContext,
            theme: self.presentationData.theme
        )
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            if indexPath.row == 0 {
                self.presentPhotoPicker(forKeys: self.targets.map(\.key))
            } else if indexPath.row == 1 {
                let selector = MTIconBatchTargetPickerViewController(targets: self.targets) { [weak self] selectedKeys in
                    guard let self, !selectedKeys.isEmpty else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                        self?.presentPhotoPicker(forKeys: selectedKeys)
                    }
                }
                self.navigationController?.pushViewController(selector, animated: true)
            } else {
                let _ = MTCustomMenuIconStore.shared.clearAllEmojiIcons()
                self.tableView.reloadData()
            }
            return
        }
        guard self.targets.indices.contains(indexPath.row) else { return }
        let target = self.targets[indexPath.row]
        self.presentPickerSheet(for: target)
    }

    private func presentPhotoPicker(forKeys keys: [String]) {
        guard !keys.isEmpty else { return }
        self.pendingImageTargetKeys = keys
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.allowsEditing = true
        picker.delegate = self
        MTModalPresenter.presentWhenReady(picker, from: self)
    }

    private func presentPickerSheet(for target: MTIconTarget) {
        mtPresentMenuActionSheet(
            context: self.accountContext,
            title: target.title,
            buttons: [
                (MTStrings.Interface.IconStudio.optionPremiumEmoji, false, { [weak self] in
                    guard let self else { return }
                    let picker = MTPremiumEmojiGridViewController(
                        accountContext: self.accountContext,
                        theme: self.presentationData.theme,
                        sectionTitle: target.title,
                        onSelect: { [weak self] fileId in
                            MTCustomMenuIconStore.shared.setChoice(.premiumEmoji(fileId: fileId), for: target.key)
                            self?.tableView.reloadData()
                        }
                    )
                    self.navigationController?.pushViewController(picker, animated: true)
                }),
                (MTStrings.Interface.IconStudio.optionManualEmoji, false, { [weak self] in
                    self?.presentManualEmojiIdAlert(for: target)
                }),
                (MTStrings.Interface.IconStudio.optionSfSymbol, false, { [weak self] in
                    guard let self else { return }
                    let picker = MTSfSymbolPickerViewController(accountContext: self.accountContext, sectionTitle: target.title) { [weak self] symbolName in
                        MTCustomMenuIconStore.shared.setChoice(.sfSymbol(symbolName), for: target.key)
                        self?.tableView.reloadData()
                    }
                    self.navigationController?.pushViewController(picker, animated: true)
                }),
                (MTStrings.Interface.IconStudio.optionGallery, false, { [weak self] in
                    self?.presentPhotoPicker(forKeys: [target.key])
                }),
                (MTStrings.Interface.IconStudio.optionReset, true, { [weak self] in
                    MTCustomMenuIconStore.shared.setChoice(.systemDefault, for: target.key)
                    self?.tableView.reloadData()
                })
            ]
        )
    }

    private func presentManualEmojiIdAlert(for target: MTIconTarget) {
        mtPresentMenuPrompt(
            context: self.accountContext,
            title: MTStrings.Interface.IconStudio.manualEmojiTitle,
            subtitle: MTStrings.Interface.IconStudio.manualEmojiSubtitle,
            placeholder: "5368324170671202286",
            characterLimit: 32,
            apply: { [weak self] rawVal in
                let raw = rawVal.trimmingCharacters(in: .whitespacesAndNewlines)
                if let fileId = Int64(raw), fileId != 0 {
                    MTCustomMenuIconStore.shared.setChoice(.premiumEmoji(fileId: fileId), for: target.key)
                    self?.tableView.reloadData()
                }
            }
        )
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        let keys = self.pendingImageTargetKeys
        self.pendingImageTargetKeys = []
        guard !keys.isEmpty else { return }
        let picked = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)
        if let image = picked {
            let _ = MTCustomMenuIconStore.shared.saveCustomImage(image, forKeys: keys)
            self.tableView.reloadData()
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        self.pendingImageTargetKeys = []
        picker.dismiss(animated: true)
    }
}

private final class MTIconBatchTargetPickerViewController: UITableViewController {
    private let targets: [MTIconTarget]
    private var selectedKeys: Set<String> = []
    private let onConfirm: ([String]) -> Void

    init(targets: [MTIconTarget], onConfirm: @escaping ([String]) -> Void) {
        self.targets = targets
        self.onConfirm = onConfirm
        super.init(style: .insetGrouped)
        // Pre-select main categories for faster workflow
        for target in targets where target.key.hasPrefix("category.") {
            self.selectedKeys.insert(target.key)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = MTStrings.Interface.IconStudio.batchTitle
        self.updateNavigationButtons()
    }

    private func updateNavigationButtons() {
        let count = self.selectedKeys.count
        let applyItem = UIBarButtonItem(
            title: count > 0 ? MTStrings.Interface.IconStudio.photoCount(count: count) : MTStrings.Interface.IconStudio.photo,
            style: .done,
            target: self,
            action: #selector(self.applyTapped)
        )
        applyItem.isEnabled = count > 0
        let toggleTitle = count == self.targets.count ? MTStrings.Interface.IconStudio.deselectAll : MTStrings.Interface.IconStudio.allTargets
        let toggleItem = UIBarButtonItem(
            title: toggleTitle,
            style: .plain,
            target: self,
            action: #selector(self.toggleAllTapped)
        )
        self.navigationItem.rightBarButtonItems = [applyItem, toggleItem]
    }

    @objc private func toggleAllTapped() {
        if self.selectedKeys.count == self.targets.count {
            self.selectedKeys.removeAll()
        } else {
            self.selectedKeys = Set(self.targets.map(\.key))
        }
        self.updateNavigationButtons()
        self.tableView.reloadData()
    }

    @objc private func applyTapped() {
        let ordered = self.targets.map(\.key).filter { self.selectedKeys.contains($0) }
        guard !ordered.isEmpty else { return }
        let _ = self.navigationController?.popViewController(animated: true)
        self.onConfirm(ordered)
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return MTStrings.Interface.IconStudio.batchHeaderPick
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.targets.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "batchTargetCell")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "batchTargetCell")
        let target = self.targets[indexPath.row]
        cell.textLabel?.text = target.title
        cell.detailTextLabel?.text = target.subtitle
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.accessoryType = self.selectedKeys.contains(target.key) ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let key = self.targets[indexPath.row].key
        if self.selectedKeys.contains(key) {
            self.selectedKeys.remove(key)
        } else {
            self.selectedKeys.insert(key)
        }
        self.updateNavigationButtons()
        tableView.reloadRows(at: [indexPath], with: .none)
    }
}

private final class MTIconStudioCell: UITableViewCell {
    private let iconImageView = UIImageView()
    private let emojiHostView = ComponentHostView<Empty>()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let badgeLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.accessoryType = .disclosureIndicator

        self.iconImageView.contentMode = .scaleAspectFit
        self.emojiHostView.isUserInteractionEnabled = false

        self.titleLabel.font = .systemFont(ofSize: 16.0, weight: .regular)
        self.titleLabel.textColor = .label
        self.subtitleLabel.font = .systemFont(ofSize: 12.0, weight: .regular)
        self.subtitleLabel.textColor = .secondaryLabel
        self.badgeLabel.font = .systemFont(ofSize: 12.0, weight: .medium)
        self.badgeLabel.textColor = .secondaryLabel
        self.badgeLabel.textAlignment = .right

        self.contentView.addSubview(self.iconImageView)
        self.contentView.addSubview(self.emojiHostView)
        self.contentView.addSubview(self.titleLabel)
        self.contentView.addSubview(self.subtitleLabel)
        self.contentView.addSubview(self.badgeLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(target: MTIconTarget, choice: MTCustomMenuIconChoice, context: AccountContext, theme: PresentationTheme) {
        self.titleLabel.text = target.title
        self.subtitleLabel.text = target.subtitle
        switch choice {
        case .systemDefault:
            self.emojiHostView.isHidden = true
            self.iconImageView.isHidden = false
            self.iconImageView.image = mtMenuIcon(target.defaultIcon, theme: theme)
            self.badgeLabel.text = MTStrings.Interface.IconStudio.badgeDefault
        case let .premiumEmoji(fileId):
            self.iconImageView.isHidden = true
            self.emojiHostView.isHidden = false
            let component = MTCustomMenuIconStore.shared.emojiComponent(for: fileId, context: context, theme: theme)
            let _ = self.emojiHostView.update(
                transition: .immediate,
                component: component,
                environment: {},
                containerSize: CGSize(width: 26.0, height: 26.0)
            )
            self.badgeLabel.text = "Premium"
        case let .sfSymbol(name):
            self.emojiHostView.isHidden = true
            self.iconImageView.isHidden = false
            self.iconImageView.image = MTCustomMenuIconStore.shared.resolvedImage(for: choice, theme: theme)
            self.badgeLabel.text = name
        case .imageFile:
            self.emojiHostView.isHidden = true
            self.iconImageView.isHidden = false
            self.iconImageView.image = MTCustomMenuIconStore.shared.resolvedImage(for: choice, theme: theme)
            self.badgeLabel.text = MTStrings.Interface.IconStudio.badgePhoto
        }
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bounds = self.contentView.bounds
        let iconFrame = CGRect(x: 16.0, y: floor((bounds.height - 26.0) / 2.0), width: 26.0, height: 26.0)
        self.iconImageView.frame = iconFrame
        self.emojiHostView.frame = iconFrame

        let badgeW: CGFloat = 78.0
        self.badgeLabel.frame = CGRect(x: bounds.width - badgeW - 6.0, y: floor((bounds.height - 18.0) / 2.0), width: badgeW, height: 18.0)

        let textX: CGFloat = 56.0
        let textW = max(60.0, self.badgeLabel.frame.minX - textX - 8.0)
        self.titleLabel.frame = CGRect(x: textX, y: 10.0, width: textW, height: 20.0)
        self.subtitleLabel.frame = CGRect(x: textX, y: 31.0, width: textW, height: 15.0)
    }
}

// MARK: - Live Telegram Premium Emoji Grid Picker

private final class MTPremiumEmojiGridViewController: UICollectionViewController {
    private let accountContext: AccountContext
    private let theme: PresentationTheme
    private let isModalRoot: Bool
    private let onSelect: (Int64) -> Void
    private var fileIds: [Int64] = []

    init(accountContext: AccountContext, theme: PresentationTheme, sectionTitle: String, isModalRoot: Bool = false, onSelect: @escaping (Int64) -> Void) {
        self.accountContext = accountContext
        self.theme = theme
        self.isModalRoot = isModalRoot
        self.onSelect = onSelect
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 52.0, height: 52.0)
        layout.minimumInteritemSpacing = 10.0
        layout.minimumLineSpacing = 12.0
        layout.sectionInset = UIEdgeInsets(top: 16.0, left: 16.0, bottom: 24.0, right: 16.0)
        super.init(collectionViewLayout: layout)
        self.title = sectionTitle
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func closeModalTapped() {
        self.dismiss(animated: true)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.overrideUserInterfaceStyle = self.theme.overallDarkAppearance ? .dark : .light
        self.navigationController?.overrideUserInterfaceStyle = self.theme.overallDarkAppearance ? .dark : .light
        if self.isModalRoot {
            self.navigationItem.leftBarButtonItem = UIBarButtonItem(title: MTStrings.Interface.IconStudio.close, style: .plain, target: self, action: #selector(self.closeModalTapped))
        }
        self.collectionView.backgroundColor = self.theme.list.blocksBackgroundColor
        self.collectionView.register(MTPremiumEmojiGridCell.self, forCellWithReuseIdentifier: "MTPremiumEmojiGridCell")

        let _ = (self.accountContext.account.postbox.transaction { transaction -> [Int64] in
            var result: [Int64] = []
            var seen = Set<Int64>()
            let isStatusCheckmarkPack: (StickerPackCollectionInfo) -> Bool = { info in
                if info.flags.contains(.isCustomTemplateEmoji) || info.flags.contains(.isAvailableAsChannelStatus) {
                    return true
                }
                let short = info.shortName.lowercased()
                let title = info.title.lowercased()
                return short.contains("emojistatus")
                    || short.contains("defaultemoji")
                    || title.contains("emoji status")
                    || title.contains("status icon")
            }
            for (collectionId, rawInfo) in transaction.getItemCollectionsInfos(namespace: Namespaces.ItemCollection.CloudEmojiPacks) {
                if let info = rawInfo as? StickerPackCollectionInfo, isStatusCheckmarkPack(info) {
                    continue
                }
                for item in transaction.getItemCollectionItems(collectionId: collectionId) {
                    if let sticker = item as? StickerPackItem {
                        let fid = sticker.file._parse().fileId.id
                        if fid != 0 && !seen.contains(fid) {
                            seen.insert(fid)
                            result.append(fid)
                            if result.count >= 500 {
                                return result
                            }
                        }
                    }
                }
            }
            for entry in transaction.getOrderedListItems(collectionId: Namespaces.OrderedItemList.CloudFeaturedEmojiPacks) {
                if let featured = entry.contents.get(FeaturedStickerPackItem.self) {
                    let info = featured.info._parse()
                    if isStatusCheckmarkPack(info) {
                        continue
                    }
                    for sticker in featured.topItems {
                        let fid = sticker.file._parse().fileId.id
                        if fid != 0 && !seen.contains(fid) {
                            seen.insert(fid)
                            result.append(fid)
                            if result.count >= 500 {
                                return result
                            }
                        }
                    }
                }
            }
            return result
        } |> deliverOnMainQueue).startStandalone(next: { [weak self] ids in
            guard let self else { return }
            self.fileIds = ids
            self.collectionView.reloadData()
            if ids.isEmpty {
                let empty = UILabel()
                empty.text = MTStrings.Interface.IconStudio.emojiEmpty
                empty.numberOfLines = 0
                empty.textAlignment = .center
                empty.textColor = .secondaryLabel
                empty.font = .systemFont(ofSize: 14.0)
                self.collectionView.backgroundView = empty
            } else {
                self.collectionView.backgroundView = nil
            }
        })
    }

    override func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return self.fileIds.count
    }

    override func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "MTPremiumEmojiGridCell", for: indexPath) as! MTPremiumEmojiGridCell
        let fileId = self.fileIds[indexPath.item]
        cell.configure(fileId: fileId, context: self.accountContext, theme: self.theme)
        return cell
    }

    override func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let fileId = self.fileIds[indexPath.item]
        self.onSelect(fileId)
        if self.isModalRoot {
            self.dismiss(animated: true)
        } else {
            let _ = self.navigationController?.popViewController(animated: true)
        }
    }
}

/// Reusable live Telegram Premium Emoji picker backed by the account's cached Postbox emoji packs.
public func mtPresentPremiumEmojiPicker(context: AccountContext, title: String, onSelect: @escaping (Int64) -> Void) {
    let theme = context.sharedContext.currentPresentationData.with { $0 }.theme
    let picker = MTPremiumEmojiGridViewController(accountContext: context, theme: theme, sectionTitle: title, isModalRoot: true) { fileId in
        onSelect(fileId)
    }
    let nav = UINavigationController(rootViewController: picker)
    nav.modalPresentationStyle = .pageSheet
    MTModalPresenter.presentOnTopmost(nav)
}

private final class MTPremiumEmojiGridCell: UICollectionViewCell {
    private let hostView = ComponentHostView<Empty>()

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.contentView.backgroundColor = .secondarySystemGroupedBackground
        self.contentView.layer.cornerRadius = 12.0
        self.contentView.layer.masksToBounds = true
        self.hostView.isUserInteractionEnabled = false
        self.contentView.addSubview(self.hostView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(fileId: Int64, context: AccountContext, theme: PresentationTheme) {
        self.contentView.backgroundColor = theme.list.itemBlocksBackgroundColor
        let component = AnyComponent(EmojiStatusComponent(
            context: context,
            animationCache: context.animationCache,
            animationRenderer: context.animationRenderer,
            content: .animation(
                content: .customEmoji(fileId: fileId),
                size: CGSize(width: 34.0, height: 34.0),
                placeholderColor: theme.list.mediaPlaceholderColor,
                themeColor: theme.list.itemAccentColor,
                loopMode: .forever
            ),
            isVisibleForAnimations: context.sharedContext.energyUsageSettings.loopEmoji,
            action: nil
        ))
        let _ = self.hostView.update(
            transition: .immediate,
            component: component,
            environment: {},
            containerSize: CGSize(width: 34.0, height: 34.0)
        )
        self.hostView.frame = CGRect(x: 9.0, y: 9.0, width: 34.0, height: 34.0)
    }
}

// MARK: - SF Symbol Picker

private final class MTSfSymbolPickerViewController: UITableViewController, UISearchResultsUpdating {
    private let accountContext: AccountContext
    private let onSelect: (String) -> Void
    private var filteredSymbols: [(symbol: String, title: String)] = mtCuratedSfSymbols
    private let searchController = UISearchController(searchResultsController: nil)

    init(accountContext: AccountContext, sectionTitle: String, onSelect: @escaping (String) -> Void) {
        self.accountContext = accountContext
        self.onSelect = onSelect
        super.init(style: .insetGrouped)
        self.title = sectionTitle
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: MTStrings.Interface.IconStudio.enterName, style: .plain, target: self, action: #selector(self.manualInputTapped))
        self.searchController.searchResultsUpdater = self
        self.searchController.obscuresBackgroundDuringPresentation = false
        self.searchController.searchBar.placeholder = MTStrings.Interface.IconStudio.sfSearchPlaceholder(count: mtCuratedSfSymbols.count)
        self.navigationItem.searchController = self.searchController
        self.navigationItem.hidesSearchBarWhenScrolling = false
        self.definesPresentationContext = true
    }

    func updateSearchResults(for searchController: UISearchController) {
        let query = (searchController.searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty {
            self.filteredSymbols = mtCuratedSfSymbols
        } else {
            self.filteredSymbols = mtCuratedSfSymbols.filter { entry in
                entry.title.lowercased().contains(query) || entry.symbol.lowercased().contains(query)
            }
        }
        self.tableView.reloadData()
    }

    @objc private func manualInputTapped() {
        mtPresentMenuPrompt(
            context: self.accountContext,
            title: MTStrings.Interface.IconStudio.sfPromptTitle,
            subtitle: MTStrings.Interface.IconStudio.sfPromptSubtitle,
            placeholder: "crown.fill",
            characterLimit: 64,
            apply: { [weak self] rawName in
                let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty, UIImage(systemName: name) != nil {
                    self?.onSelect(name)
                    let _ = self?.navigationController?.popViewController(animated: true)
                }
            }
        )
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.filteredSymbols.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "sfCell") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "sfCell")
        let entry = self.filteredSymbols[indexPath.row]
        cell.textLabel?.text = entry.title
        cell.detailTextLabel?.text = entry.symbol
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.imageView?.image = UIImage(systemName: entry.symbol)
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let selected = self.filteredSymbols[indexPath.row].symbol
        if self.searchController.isActive {
            self.searchController.isActive = false
        }
        self.onSelect(selected)
        let _ = self.navigationController?.popViewController(animated: true)
    }
}
