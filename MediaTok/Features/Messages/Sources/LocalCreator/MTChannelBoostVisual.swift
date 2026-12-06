import Foundation
import UIKit
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import UndoUI
import AppBundle
import MTCore
import MTHooks
import MTFeaturesShared

// MARK: - Visual Channel Boosts, Level & Level Perks (ТГК)

public struct MTVisualChannelBoostState: Codable, Equatable {
    public var level: Int
    public var boosts: Int
    public var unlockedPerks: [String]

    private enum CodingKeys: String, CodingKey {
        case level
        case boosts
        case unlockedPerks
    }

    public init(level: Int = 0, boosts: Int = 0, unlockedPerks: [String] = []) {
        self.level = level
        self.boosts = boosts
        self.unlockedPerks = unlockedPerks
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.level = (try? c.decode(Int.self, forKey: .level)) ?? 0
        self.boosts = (try? c.decode(Int.self, forKey: .boosts)) ?? 0
        self.unlockedPerks = (try? c.decode([String].self, forKey: .unlockedPerks)) ?? []
    }
}

public enum MTChannelBoostVisual {
    private static let defaultsKey = "mediatok.channel_boost_visual.v1"

    public static let allPerks: [(minLevel: Int, title: String)] = [
        (1, "Публикация историй от канала (1+/день)"),
        (2, "Кастомные реакции под постами"),
        (3, "Свой цвет имени и ссылок канала"),
        (4, "Обложка профиля канала с эмодзи"),
        (5, "Свой фон и обои для всех подписчиков"),
        (7, "Эмодзи-статус рядом с названием канала"),
        (9, "Автоперевод постов канала для всех"),
        (10, "Свои эмодзи-паки канала"),
        (50, "Отключение рекламы в канале (No Ads)")
    ]

    public static func loadAll() -> [String: MTVisualChannelBoostState] {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let map = try? JSONDecoder().decode([String: MTVisualChannelBoostState].self, from: data) else {
            return [:]
        }
        return map
    }

    public static func state(for peerId: PeerId) -> MTVisualChannelBoostState {
        return loadAll()[peerId.mtKey.stringValue] ?? MTVisualChannelBoostState()
    }

    public static func save(_ state: MTVisualChannelBoostState, for peerId: PeerId) {
        var map = loadAll()
        if state.level <= 0 && state.boosts <= 0 {
            map.removeValue(forKey: peerId.mtKey.stringValue)
        } else {
            map[peerId.mtKey.stringValue] = state
        }
        if let enc = try? JSONEncoder().encode(map) {
            UserDefaults.standard.set(enc, forKey: defaultsKey)
        }
    }

    public static func register() {
        MTPeerInfoHooks.menuItems.register({ info in
            guard !info.isSettings, MTProfileVisibilitySettings.showChannelBoost.value else { return [] }
            let targetPeer = info.chatPeer ?? info.peer
            guard case let .channel(channel) = targetPeer, case .broadcast = channel.info else {
                return []
            }
            let context = info.context
            weak let weakController = info.controller
            return [
                .action(ContextMenuActionItem(
                    text: "Бусты и Уровень ТГК (Визуал)",
                    icon: { theme in
                        return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Boost"), color: theme.contextMenu.primaryColor)
                            ?? generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Edit"), color: theme.contextMenu.primaryColor)
                    },
                    action: { _, f in
                        f(.dismissWithoutContent)
                        let vc = MTChannelBoostVisualViewController(context: context, peerId: targetPeer.id, channelTitle: channel.title)
                        if let nav = weakController?.navigationController as? NavigationController {
                            nav.pushViewController(vc)
                        } else if let nav = context.sharedContext.mainWindow?.viewController as? NavigationController {
                            nav.pushViewController(vc)
                        }
                    }
                ))
            ]
        }, order: 110)

        MTPeerInfoHooks.infoRows.register({ info in
            guard !info.isSettings, MTProfileVisibilitySettings.showChannelBoostRow.value else { return [] }
            let targetPeer = info.chatPeer ?? info.peer
            guard case .channel = targetPeer else { return [] }
            let st = MTChannelBoostVisual.state(for: targetPeer.id)
            guard st.level > 0 || st.boosts > 0 else { return [] }
            let unlockedCount = MTChannelBoostVisual.allPerks.filter { st.level >= $0.minLevel }.count
            return [
                MTPeerInfoRow(
                    id: "mediatok.channel.boostLevel",
                    label: "Уровень канала и голоса",
                    text: "Уровень \(st.level) · \(st.boosts) голосов · Бонусов: \(unlockedCount)/\(MTChannelBoostVisual.allPerks.count)"
                )
            ]
        }, order: 115)
    }
}

private final class MTChannelBoostVisualViewController: ViewController {
    private let accountContext: AccountContext
    private let peerId: PeerId
    private let channelTitle: String
    private var tableView: UITableView?
    private var state: MTVisualChannelBoostState

    init(context: AccountContext, peerId: PeerId, channelTitle: String) {
        self.accountContext = context
        self.peerId = peerId
        self.channelTitle = channelTitle
        self.state = MTChannelBoostVisual.state(for: peerId)
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: presentationData))
        self.title = "Бусты и Уровень ТГК"
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func displayNodeDidLoad() {
        super.displayNodeDidLoad()
        let table = UITableView(frame: self.displayNode.bounds, style: .insetGrouped)
        table.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        table.dataSource = self
        table.delegate = self
        self.displayNode.view.addSubview(table)
        self.tableView = table
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let top = self.navigationLayout(layout: layout).navigationFrame.maxY
        self.tableView?.frame = CGRect(x: 0, y: top, width: layout.size.width, height: max(0, layout.size.height - top))
    }

    private func commitAndNotify(_ message: String) {
        MTChannelBoostVisual.save(self.state, for: self.peerId)
        self.tableView?.reloadData()
        let presentationData = self.accountContext.sharedContext.currentPresentationData.with { $0 }
        self.present(UndoOverlayController(
            presentationData: presentationData,
            content: .info(title: nil, text: message, timeout: nil, customUndoText: nil),
            elevatedLayout: false,
            action: { _ in false }
        ), in: .current)
    }
}

extension MTChannelBoostVisualViewController: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int {
        return 4
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return "\(self.channelTitle) — Статус"
        case 1: return "Визуальная отправка голосов (Бусты)"
        case 2: return "Визуальный уровень ТГК"
        default: return "Бонусы за уровень ТГК"
        }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return 1
        case 1: return 4
        case 2: return 5
        default: return MTChannelBoostVisual.allPerks.count
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cbCell") ?? UITableViewCell(style: .value1, reuseIdentifier: "cbCell")
        cell.accessoryType = .none
        cell.textLabel?.textColor = .label
        cell.detailTextLabel?.text = nil

        if indexPath.section == 0 {
            cell.textLabel?.text = "Уровень \(self.state.level)"
            cell.detailTextLabel?.text = "\(self.state.boosts) голосов"
        } else if indexPath.section == 1 {
            let amounts = [1, 5, 10, 50]
            let n = amounts[indexPath.row]
            cell.textLabel?.text = "Отправить +\(n) голосов каналу"
            cell.textLabel?.textColor = .systemBlue
        } else if indexPath.section == 2 {
            let levels = [5, 10, 25, 50, 0]
            let lvl = levels[indexPath.row]
            if lvl == 0 {
                cell.textLabel?.text = "Сбросить визуальные бусты и уровень"
                cell.textLabel?.textColor = .systemRed
            } else {
                cell.textLabel?.text = "Установить уровень \(lvl)"
                cell.accessoryType = self.state.level == lvl ? .checkmark : .none
            }
        } else {
            let perk = MTChannelBoostVisual.allPerks[indexPath.row]
            let unlocked = self.state.level >= perk.minLevel
            cell.textLabel?.text = perk.title
            cell.detailTextLabel?.text = unlocked ? "Открыт" : "Ур. \(perk.minLevel)"
            cell.accessoryType = unlocked ? .checkmark : .none
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1 {
            let amounts = [1, 5, 10, 50]
            let n = amounts[indexPath.row]
            self.state.boosts += n
            self.state.level = max(self.state.level, min(100, max(1, self.state.boosts / 2)))
            self.commitAndNotify("Отправлено +\(n) голосов каналу «\(self.channelTitle)» (Уровень \(self.state.level))")
        } else if indexPath.section == 2 {
            let levels = [5, 10, 25, 50, 0]
            let lvl = levels[indexPath.row]
            if lvl == 0 {
                self.state = MTVisualChannelBoostState()
                self.commitAndNotify("Визуальные бусты канала сброшены")
            } else {
                self.state.level = lvl
                self.state.boosts = max(self.state.boosts, lvl * 2)
                self.commitAndNotify("Установлен визуальный уровень \(lvl) для «\(self.channelTitle)»")
            }
        }
    }
}
