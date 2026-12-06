import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import AccountContext
import ItemListUI
import MTCore
import MTSettingsUI

// MARK: - Full Discord Connections Store (All Discord Integrations + TikTok)

public struct MTDiscordConnectionItem: Codable, Equatable {
    public let id: String
    public var handle: String
    public var showOnProfile: Bool
    public var verified: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case handle
        case showOnProfile
        case verified
    }

    public init(id: String, handle: String, showOnProfile: Bool = true, verified: Bool = true) {
        self.id = id
        self.handle = handle
        self.showOnProfile = showOnProfile
        self.verified = verified
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.handle = (try? c.decode(String.self, forKey: .handle)) ?? ""
        self.showOnProfile = (try? c.decode(Bool.self, forKey: .showOnProfile)) ?? true
        self.verified = (try? c.decode(Bool.self, forKey: .verified)) ?? true
    }
}

public struct MTDiscordConnectionSpec {
    public let id: String
    public let title: String
    public let placeholder: String
    public let accentHex: String
    public let symbolName: String
}

public enum MTDiscordConnectionsStore {
    private static let key = "mediatok.discord.connections.v1"

    private static func storageKey(for peerId: PeerId?) -> String {
        guard let peerId else {
            return Self.key
        }
        return "\(Self.key).\(peerId.namespace._internalGetInt32Value()).\(peerId.id._internalGetInt64Value())"
    }

    public static let catalog: [MTDiscordConnectionSpec] = [
        MTDiscordConnectionSpec(id: "tiktok", title: "TikTok", placeholder: "@username", accentHex: "#FE2C55", symbolName: "music.note"),
        MTDiscordConnectionSpec(id: "twitch", title: "Twitch", placeholder: "twitch_nick", accentHex: "#9146FF", symbolName: "video.fill"),
        MTDiscordConnectionSpec(id: "youtube", title: "YouTube", placeholder: "@channel", accentHex: "#FF0000", symbolName: "play.rectangle.fill"),
        MTDiscordConnectionSpec(id: "spotify", title: "Spotify", placeholder: "username", accentHex: "#1DB954", symbolName: "waveform"),
        MTDiscordConnectionSpec(id: "steam", title: "Steam", placeholder: "steamcommunity.com/id/...", accentHex: "#1B2838", symbolName: "gamecontroller.fill"),
        MTDiscordConnectionSpec(id: "github", title: "GitHub", placeholder: "username", accentHex: "#24292E", symbolName: "chevron.left.forwardslash.chevron.right"),
        MTDiscordConnectionSpec(id: "epic", title: "Epic Games", placeholder: "Display Name", accentHex: "#313131", symbolName: "bolt.shield.fill"),
        MTDiscordConnectionSpec(id: "riot", title: "Riot Games", placeholder: "Name#TAG", accentHex: "#D32936", symbolName: "flame.fill"),
        MTDiscordConnectionSpec(id: "playstation", title: "PlayStation Network", placeholder: "PSN Online ID", accentHex: "#0070D1", symbolName: "gamecontroller"),
        MTDiscordConnectionSpec(id: "xbox", title: "Xbox", placeholder: "Gamertag", accentHex: "#107C10", symbolName: "xmark.circle.fill"),
        MTDiscordConnectionSpec(id: "battlenet", title: "Battle.net", placeholder: "Tag#1234", accentHex: "#00AEFF", symbolName: "shield.fill"),
        MTDiscordConnectionSpec(id: "roblox", title: "Roblox", placeholder: "username", accentHex: "#393B3D", symbolName: "cube.fill"),
        MTDiscordConnectionSpec(id: "reddit", title: "Reddit", placeholder: "u/username", accentHex: "#FF4500", symbolName: "bubble.left.and.bubble.right.fill"),
        MTDiscordConnectionSpec(id: "x", title: "X (Twitter)", placeholder: "@handle", accentHex: "#0F1419", symbolName: "at"),
        MTDiscordConnectionSpec(id: "instagram", title: "Instagram", placeholder: "@username", accentHex: "#E1306C", symbolName: "camera.fill"),
        MTDiscordConnectionSpec(id: "soundcloud", title: "SoundCloud", placeholder: "username", accentHex: "#FF5500", symbolName: "cloud.fill"),
        MTDiscordConnectionSpec(id: "crunchyroll", title: "Crunchyroll", placeholder: "username", accentHex: "#F47521", symbolName: "sparkles.tv.fill"),
        MTDiscordConnectionSpec(id: "bluesky", title: "Bluesky", placeholder: "name.bsky.social", accentHex: "#1185FE", symbolName: "cloud.sun.fill"),
        MTDiscordConnectionSpec(id: "domain", title: "Domain / Сайт", placeholder: "example.com", accentHex: "#5865F2", symbolName: "globe")
    ]

    public static func all(for peerId: PeerId? = nil) -> [MTDiscordConnectionItem] {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey(for: peerId)),
              let arr = try? JSONDecoder().decode([MTDiscordConnectionItem].self, from: data) else {
            return []
        }
        return arr
    }

    public static func item(for id: String, peerId: PeerId? = nil) -> MTDiscordConnectionItem? {
        return all(for: peerId).first(where: { $0.id == id })
    }

    public static func upsert(_ item: MTDiscordConnectionItem, for peerId: PeerId? = nil) {
        var list = all(for: peerId)
        list.removeAll { $0.id == item.id }
        if !item.handle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            list.append(item)
        }
        if let enc = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(enc, forKey: Self.storageKey(for: peerId))
        }
    }
}

func mtMakeAllDiscordConnectionsController(context: AccountContext, peerId: PeerId? = nil, onChanged: @escaping () -> Void) -> ItemListController {
    let targetPeerId = peerId ?? context.account.peerId
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    var revCount = 0
    let bump: () -> Void = {
        revCount += 1
        revision.set(revCount)
        onChanged()
    }
    weak var weakController: ItemListController?

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let saved = Dictionary(uniqueKeysWithValues: MTDiscordConnectionsStore.all(for: targetPeerId).map { ($0.id, $0) })
        var screen = MTNativeScreenModel(title: "Интеграции Discord + TikTok")
        var rows: [MTNativeRow] = [
            MTNativeRow(id: "dc.conn.h", kind: .header("Все подключения профиля (\(saved.count) / \(MTDiscordConnectionsStore.catalog.count))"))
        ]
        for spec in MTDiscordConnectionsStore.catalog {
            let cur = saved[spec.id]
            let label = (cur?.handle.isEmpty == false) ? (cur?.handle ?? "") : "Подключить"
            let rowId = "dc.conn.\(spec.id)"
            rows.append(MTNativeRow(
                id: rowId,
                kind: .disclosure(title: spec.title, label: label, icon: .system(spec.symbolName), enabled: true)
            ))
            screen.tap[rowId] = {
                mtPresentNativePrompt(
                    context: context,
                    from: weakController,
                    title: spec.title,
                    subtitle: "Укажите никнейм, тег или ссылку (пусто — отключить):",
                    value: cur?.handle ?? "",
                    placeholder: spec.placeholder,
                    characterLimit: 120,
                    apply: { entered in
                        let trimmed = entered.trimmingCharacters(in: .whitespacesAndNewlines)
                        MTDiscordConnectionsStore.upsert(MTDiscordConnectionItem(id: spec.id, handle: trimmed, showOnProfile: true, verified: true), for: targetPeerId)
                        bump()
                        mtPresentNativeToast(context: context, from: weakController, text: trimmed.isEmpty ? "\(spec.title) отключён" : "\(spec.title) привязан: \(trimmed)")
                    }
                )
            }
        }
        rows.append(MTNativeRow(id: "dc.conn.f", kind: .footer("Поддерживаются все официальные интеграции Discord (Twitch, YouTube, Spotify, Steam, GitHub, Epic, Riot, PlayStation, Xbox, Battle.net, Roblox, Reddit, X, SoundCloud, Crunchyroll, Bluesky, Domain) и TikTok.")))
        screen.sections.append(rows)
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}

// MARK: - Full Discord Wishlist 1:1 (Dark Discord Cards UI)

public struct MTDiscordWishlistItem: Codable, Equatable {
    public let id: String
    public var title: String
    public var category: String
    public var note: String
    public var url: String
    public var isPriority: Bool
    public var createdAt: Int64

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case category
        case note
        case url
        case isPriority
        case createdAt
    }

    public init(id: String = UUID().uuidString, title: String, category: String = "Подарок", note: String = "", url: String = "", isPriority: Bool = false, createdAt: Int64 = Int64(Date().timeIntervalSince1970)) {
        self.id = id
        self.title = title
        self.category = category
        self.note = note
        self.url = url
        self.isPriority = isPriority
        self.createdAt = createdAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.category = (try? c.decode(String.self, forKey: .category)) ?? "Подарок"
        self.note = (try? c.decode(String.self, forKey: .note)) ?? ""
        self.url = (try? c.decode(String.self, forKey: .url)) ?? ""
        self.isPriority = (try? c.decode(Bool.self, forKey: .isPriority)) ?? false
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? 0
    }
}

public enum MTDiscordWishlistStore {
    private static let key = "mediatok.discord.wishlist.v2"

    private static func storageKey(for peerId: PeerId?) -> String {
        guard let peerId else {
            return Self.key
        }
        return "\(Self.key).\(peerId.namespace._internalGetInt32Value()).\(peerId.id._internalGetInt64Value())"
    }

    public static func all(for peerId: PeerId? = nil) -> [MTDiscordWishlistItem] {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey(for: peerId)),
              let arr = try? JSONDecoder().decode([MTDiscordWishlistItem].self, from: data) else {
            return []
        }
        return arr
    }

    public static func save(_ list: [MTDiscordWishlistItem], for peerId: PeerId? = nil) {
        if let enc = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(enc, forKey: Self.storageKey(for: peerId))
        }
    }

    public static func add(_ item: MTDiscordWishlistItem, for peerId: PeerId? = nil) {
        var list = all(for: peerId)
        list.insert(item, at: 0)
        save(list, for: peerId)
    }

    public static func remove(id: String, for peerId: PeerId? = nil) {
        var list = all(for: peerId)
        list.removeAll { $0.id == id }
        save(list, for: peerId)
    }

    public static func togglePriority(id: String, for peerId: PeerId? = nil) {
        var list = all(for: peerId)
        if let idx = list.firstIndex(where: { $0.id == id }) {
            list[idx].isPriority.toggle()
            save(list, for: peerId)
        }
    }
}

final class MTDiscordWishlistViewController: ViewController {
    private let accountContext: AccountContext
    private let targetPeerId: PeerId
    private let onChanged: () -> Void
    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    private let addButton = UIButton(type: .system)

    init(context: AccountContext, peerId: PeerId? = nil, onChanged: @escaping () -> Void) {
        self.accountContext = context
        self.targetPeerId = peerId ?? context.account.peerId
        self.onChanged = onChanged
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: presentationData))
        self.title = "Wishlist"
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func displayNodeDidLoad() {
        super.displayNodeDidLoad()
        // Authentic Discord dark canvas (#1E1F22)
        self.displayNode.view.backgroundColor = UIColor(red: 0.118, green: 0.122, blue: 0.133, alpha: 1.0)

        self.scrollView.alwaysBounceVertical = true
        self.displayNode.view.addSubview(self.scrollView)

        self.stackView.axis = .vertical
        self.stackView.spacing = 12.0
        self.scrollView.addSubview(self.stackView)

        self.addButton.setTitle("+ Добавить в Wishlist", for: .normal)
        self.addButton.setTitleColor(.white, for: .normal)
        self.addButton.titleLabel?.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        self.addButton.backgroundColor = UIColor(red: 0.345, green: 0.396, blue: 0.949, alpha: 1.0) // Discord Blurple #5865F2
        self.addButton.layer.cornerRadius = 14.0
        self.addButton.layer.cornerCurve = .continuous
        self.addButton.addTarget(self, action: #selector(self.onAddTapped), for: .touchUpInside)
        self.displayNode.view.addSubview(self.addButton)

        self.reloadCards()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let top = self.navigationLayout(layout: layout).navigationFrame.maxY
        let bottomSafe = layout.intrinsicInsets.bottom
        let btnH: CGFloat = 50.0
        let btnY = layout.size.height - bottomSafe - btnH - 12.0
        self.addButton.frame = CGRect(x: 16.0, y: btnY, width: layout.size.width - 32.0, height: btnH)
        self.scrollView.frame = CGRect(x: 0, y: top, width: layout.size.width, height: max(0, btnY - top - 8.0))
        self.layoutStack(width: layout.size.width)
    }

    private func layoutStack(width: CGFloat) {
        let targetW = max(100, width - 32.0)
        let fitted = self.stackView.systemLayoutSizeFitting(
            CGSize(width: targetW, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        self.stackView.frame = CGRect(x: 16.0, y: 16.0, width: targetW, height: fitted.height)
        self.scrollView.contentSize = CGSize(width: width, height: fitted.height + 32.0)
    }

    private func reloadCards() {
        for v in self.stackView.arrangedSubviews {
            self.stackView.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
        let items = MTDiscordWishlistStore.all(for: self.targetPeerId)
        if items.isEmpty {
            let emptyCard = UIView()
            emptyCard.backgroundColor = UIColor(red: 0.169, green: 0.176, blue: 0.192, alpha: 1.0) // #2B2D31
            emptyCard.layer.cornerRadius = 16.0
            emptyCard.layer.cornerCurve = .continuous
            let lbl = UILabel()
            lbl.text = "Wishlist пуст\nДобавь игры, подарки, девайсы или подписки — карточки оформлены в стиле Discord Profile Wishlist."
            lbl.textColor = UIColor(white: 0.72, alpha: 1.0)
            lbl.font = UIFont.systemFont(ofSize: 14.0, weight: .regular)
            lbl.numberOfLines = 0
            lbl.textAlignment = .center
            lbl.translatesAutoresizingMaskIntoConstraints = false
            emptyCard.addSubview(lbl)
            NSLayoutConstraint.activate([
                lbl.topAnchor.constraint(equalTo: emptyCard.topAnchor, constant: 24.0),
                lbl.bottomAnchor.constraint(equalTo: emptyCard.bottomAnchor, constant: -24.0),
                lbl.leadingAnchor.constraint(equalTo: emptyCard.leadingAnchor, constant: 18.0),
                lbl.trailingAnchor.constraint(equalTo: emptyCard.trailingAnchor, constant: -18.0)
            ])
            self.stackView.addArrangedSubview(emptyCard)
        } else {
            for item in items {
                self.stackView.addArrangedSubview(self.makeCard(for: item))
            }
        }
        self.layoutStack(width: self.displayNode.bounds.width > 0 ? self.displayNode.bounds.width : 390.0)
    }

    private func makeCard(for item: MTDiscordWishlistItem) -> UIView {
        let card = UIView()
        card.backgroundColor = UIColor(red: 0.169, green: 0.176, blue: 0.192, alpha: 1.0) // #2B2D31
        card.layer.cornerRadius = 16.0
        card.layer.cornerCurve = .continuous
        card.layer.borderWidth = item.isPriority ? 1.5 : 1.0
        card.layer.borderColor = (item.isPriority
            ? UIColor(red: 0.345, green: 0.396, blue: 0.949, alpha: 0.85)
            : UIColor(white: 1.0, alpha: 0.08)).cgColor

        let badge = UILabel()
        badge.text = item.isPriority ? "  TOP · \(item.category)  " : "  \(item.category)  "
        badge.font = UIFont.systemFont(ofSize: 11.0, weight: .bold)
        badge.textColor = .white
        badge.backgroundColor = item.isPriority
            ? UIColor(red: 0.345, green: 0.396, blue: 0.949, alpha: 1.0)
            : UIColor(white: 1.0, alpha: 0.12)
        badge.layer.cornerRadius = 7.0
        badge.clipsToBounds = true
        badge.translatesAutoresizingMaskIntoConstraints = false

        let titleLbl = UILabel()
        titleLbl.text = item.title
        titleLbl.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        titleLbl.textColor = .white
        titleLbl.numberOfLines = 2
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        let noteLbl = UILabel()
        noteLbl.text = item.note.isEmpty ? (item.url.isEmpty ? "Нажмите для действий" : item.url) : item.note
        noteLbl.font = UIFont.systemFont(ofSize: 13.0, weight: .regular)
        noteLbl.textColor = UIColor(white: 0.72, alpha: 1.0)
        noteLbl.numberOfLines = 2
        noteLbl.translatesAutoresizingMaskIntoConstraints = false

        let btn = UIButton(type: .system)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.accessibilityIdentifier = item.id
        btn.addTarget(self, action: #selector(self.onCardTapped(_:)), for: .touchUpInside)

        card.addSubview(badge)
        card.addSubview(titleLbl)
        card.addSubview(noteLbl)
        card.addSubview(btn)

        NSLayoutConstraint.activate([
            badge.topAnchor.constraint(equalTo: card.topAnchor, constant: 14.0),
            badge.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            badge.heightAnchor.constraint(equalToConstant: 22.0),

            titleLbl.topAnchor.constraint(equalTo: badge.bottomAnchor, constant: 8.0),
            titleLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            titleLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),

            noteLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 4.0),
            noteLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14.0),
            noteLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14.0),
            noteLbl.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14.0),

            btn.topAnchor.constraint(equalTo: card.topAnchor),
            btn.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            btn.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            btn.trailingAnchor.constraint(equalTo: card.trailingAnchor)
        ])
        return card
    }

    @objc private func onAddTapped() {
        mtPresentNativePrompt(
            context: self.accountContext,
            from: self,
            title: "Новый пункт Wishlist",
            subtitle: "Название желания (можно через «|» добавить категорию и заметку):",
            value: "",
            placeholder: "AirPods Pro 3 | Девайс | Белые",
            characterLimit: 180,
            apply: { [weak self] raw in
                guard let self else { return }
                let parts = raw.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                guard let title = parts.first, !title.isEmpty else { return }
                let cat = parts.count > 1 && !parts[1].isEmpty ? parts[1] : "Подарок"
                let note = parts.count > 2 ? parts[2] : ""
                MTDiscordWishlistStore.add(MTDiscordWishlistItem(title: title, category: cat, note: note), for: self.targetPeerId)
                self.reloadCards()
                self.onChanged()
            }
        )
    }

    @objc private func onCardTapped(_ sender: UIButton) {
        guard let itemId = sender.accessibilityIdentifier,
              let item = MTDiscordWishlistStore.all(for: self.targetPeerId).first(where: { $0.id == itemId }) else {
            return
        }
        mtPresentNativeActionSheet(
            context: self.accountContext,
            from: self,
            title: item.title,
            buttons: [
                (title: item.isPriority ? "Убрать из приоритетных (TOP)" : "Отметить как приоритетное (TOP)", isDestructive: false, action: { [weak self] in
                    guard let self else { return }
                    MTDiscordWishlistStore.togglePriority(id: itemId, for: self.targetPeerId)
                    self.reloadCards()
                    self.onChanged()
                }),
                (title: "Скопировать в буфер обмена", isDestructive: false, action: { [weak self] in
                    UIPasteboard.general.string = "\(item.title) (\(item.category))\(item.note.isEmpty ? "" : " — \(item.note)")"
                    if let self {
                        mtPresentNativeToast(context: self.accountContext, from: self, text: "Скопировано")
                    }
                }),
                (title: "Удалить из Wishlist", isDestructive: true, action: { [weak self] in
                    guard let self else { return }
                    MTDiscordWishlistStore.remove(id: itemId, for: self.targetPeerId)
                    self.reloadCards()
                    self.onChanged()
                })
            ]
        )
    }
}
