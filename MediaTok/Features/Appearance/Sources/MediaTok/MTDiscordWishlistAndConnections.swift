import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import AccountContext
import ItemListUI
import MTCore
import MTHooks
import MTSettingsUI

// MARK: - Full Discord Connections Store (OAuth/OpenID Verified + Per-Connection Visibility & Activity Toggles)

public struct MTDiscordConnectionItem: Codable, Equatable {
    public let id: String
    public var handle: String
    public var showOnProfile: Bool
    public var showActivity: Bool
    public var verified: Bool
    public var profileUrl: String
    public var accountId: String
    public var avatarUrl: String

    private enum CodingKeys: String, CodingKey {
        case id
        case handle
        case showOnProfile
        case showActivity
        case verified
        case profileUrl
        case accountId
        case avatarUrl
    }

    public init(
        id: String,
        handle: String,
        showOnProfile: Bool = true,
        showActivity: Bool = true,
        verified: Bool = true,
        profileUrl: String = "",
        accountId: String = "",
        avatarUrl: String = ""
    ) {
        self.id = id
        self.handle = handle
        self.showOnProfile = showOnProfile
        self.showActivity = showActivity
        self.verified = verified
        self.profileUrl = profileUrl
        self.accountId = accountId
        self.avatarUrl = avatarUrl
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.handle = (try? c.decode(String.self, forKey: .handle)) ?? ""
        self.showOnProfile = (try? c.decode(Bool.self, forKey: .showOnProfile)) ?? true
        self.showActivity = (try? c.decode(Bool.self, forKey: .showActivity)) ?? true
        self.verified = (try? c.decode(Bool.self, forKey: .verified)) ?? true
        self.profileUrl = (try? c.decode(String.self, forKey: .profileUrl)) ?? ""
        self.accountId = (try? c.decode(String.self, forKey: .accountId)) ?? ""
        self.avatarUrl = (try? c.decode(String.self, forKey: .avatarUrl)) ?? ""
    }
}

public struct MTDiscordConnectionSpec {
    public let id: String
    public let title: String
    public let placeholder: String
    public let accentHex: String
    public let symbolName: String
    public let supportsActivity: Bool
    public let isCoreOAuth: Bool

    public init(
        id: String,
        title: String,
        placeholder: String,
        accentHex: String,
        symbolName: String,
        supportsActivity: Bool = false,
        isCoreOAuth: Bool = false
    ) {
        self.id = id
        self.title = title
        self.placeholder = placeholder
        self.accentHex = accentHex
        self.symbolName = symbolName
        self.supportsActivity = supportsActivity
        self.isCoreOAuth = isCoreOAuth
    }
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
        MTDiscordConnectionSpec(id: "steam", title: "Steam", placeholder: "steamcommunity.com/id/...", accentHex: "#1B2838", symbolName: "gamecontroller.fill", supportsActivity: true, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "spotify", title: "Spotify", placeholder: "username", accentHex: "#1DB954", symbolName: "waveform", supportsActivity: true, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "soundcloud", title: "SoundCloud", placeholder: "soundcloud.com/username", accentHex: "#FF5500", symbolName: "cloud.fill", supportsActivity: true, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "vk", title: "VK", placeholder: "vk.com/username", accentHex: "#0077FF", symbolName: "person.crop.square.fill", supportsActivity: false, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "letterboxd", title: "Letterboxd", placeholder: "letterboxd.com/username", accentHex: "#00E054", symbolName: "film.fill", supportsActivity: true, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "ranobelib", title: "RanobeLib", placeholder: "ranobelib.me/ru/user/...", accentHex: "#FF8C00", symbolName: "book.fill", supportsActivity: true, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "mangalib", title: "MangaLib", placeholder: "mangalib.me/ru/user/...", accentHex: "#E65100", symbolName: "books.vertical.fill", supportsActivity: true, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "lastfm", title: "Last.fm", placeholder: "last.fm/user/username", accentHex: "#D51007", symbolName: "music.quarternote.3", supportsActivity: true, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "mal", title: "MyAnimeList", placeholder: "myanimelist.net/profile/...", accentHex: "#2E51A2", symbolName: "list.star", supportsActivity: false, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "osu", title: "osu!", placeholder: "osu.ppy.sh/users/...", accentHex: "#FF66AA", symbolName: "circle.circle.fill", supportsActivity: false, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "kick", title: "Kick", placeholder: "kick.com/username", accentHex: "#53FC18", symbolName: "bolt.horizontal.fill", supportsActivity: true, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "tiktok", title: "TikTok", placeholder: "@username", accentHex: "#FE2C55", symbolName: "music.note", supportsActivity: false, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "discord", title: "Discord", placeholder: "username", accentHex: "#5865F2", symbolName: "bubble.left.and.bubble.right.fill", supportsActivity: false, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "github", title: "GitHub", placeholder: "username", accentHex: "#24292E", symbolName: "chevron.left.forwardslash.chevron.right", supportsActivity: false, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "anilist", title: "AniList", placeholder: "username", accentHex: "#02A9FF", symbolName: "tv.fill", supportsActivity: false, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "shikimori", title: "Shikimori", placeholder: "nickname", accentHex: "#2A2D34", symbolName: "sparkles.tv.fill", supportsActivity: false, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "twitch", title: "Twitch", placeholder: "twitch_nick", accentHex: "#9146FF", symbolName: "video.fill", supportsActivity: true, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "youtube", title: "YouTube", placeholder: "@channel", accentHex: "#FF0000", symbolName: "play.rectangle.fill", supportsActivity: false, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "roblox", title: "Roblox", placeholder: "username", accentHex: "#393B3D", symbolName: "cube.fill", supportsActivity: true, isCoreOAuth: true),
        MTDiscordConnectionSpec(id: "epic", title: "Epic Games", placeholder: "Display Name", accentHex: "#313131", symbolName: "bolt.shield.fill"),
        MTDiscordConnectionSpec(id: "riot", title: "Riot Games", placeholder: "Name#TAG", accentHex: "#D32936", symbolName: "flame.fill"),
        MTDiscordConnectionSpec(id: "playstation", title: "PlayStation Network", placeholder: "PSN Online ID", accentHex: "#0070D1", symbolName: "gamecontroller"),
        MTDiscordConnectionSpec(id: "xbox", title: "Xbox", placeholder: "Gamertag", accentHex: "#107C10", symbolName: "xmark.circle.fill"),
        MTDiscordConnectionSpec(id: "battlenet", title: "Battle.net", placeholder: "Tag#1234", accentHex: "#00AEFF", symbolName: "shield.fill"),
        MTDiscordConnectionSpec(id: "reddit", title: "Reddit", placeholder: "u/username", accentHex: "#FF4500", symbolName: "bubble.left.and.bubble.right.fill"),
        MTDiscordConnectionSpec(id: "x", title: "X (Twitter)", placeholder: "@handle", accentHex: "#0F1419", symbolName: "at"),
        MTDiscordConnectionSpec(id: "instagram", title: "Instagram", placeholder: "@username", accentHex: "#E1306C", symbolName: "camera.fill"),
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

    public static func shouldShowInProfile(_ id: String, peerId: PeerId) -> Bool {
        if let stored = item(for: id, peerId: peerId) {
            return stored.showOnProfile
        }
        return true
    }

    public static func shouldShowActivity(_ id: String, peerId: PeerId) -> Bool {
        if let stored = item(for: id, peerId: peerId) {
            return stored.showOnProfile && stored.showActivity
        }
        return true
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

    public static func remove(id: String, for peerId: PeerId? = nil) {
        var list = all(for: peerId)
        list.removeAll { $0.id == id }
        if let enc = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(enc, forKey: Self.storageKey(for: peerId))
        }
    }
}

func mtMakeSingleConnectionConfigController(
    context: AccountContext,
    peerId: PeerId,
    spec: MTDiscordConnectionSpec,
    initialHandle: String,
    onApplyHandle: @escaping (String) -> Void,
    onChanged: @escaping () -> Void
) -> ItemListController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    var revCount = 0
    weak var weakController: ItemListController?
    let bump: () -> Void = {
        revCount += 1
        revision.set(revCount)
        onChanged()
    }

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let saved = MTDiscordConnectionsStore.item(for: spec.id, peerId: peerId)
        let activeHandle = (saved?.handle.isEmpty == false ? saved?.handle : nil) ?? initialHandle
        let isConnected = !activeHandle.isEmpty
        let showInProfile = saved?.showOnProfile ?? true
        let showActivity = saved?.showActivity ?? true
        let isVerified = saved?.verified ?? true

        var screen = MTNativeScreenModel(title: spec.title)
        if isConnected {
            let statusLine = isVerified ? "Подтверждён (OAuth / OpenID)" : "Подключён"
            var infoRows: [MTNativeRow] = [
                MTNativeRow(id: "sc.h.info", kind: .header("Аккаунт \(spec.title)")),
                MTNativeRow(id: "sc.info", kind: .info("\(activeHandle)\n\(statusLine)")),
                MTNativeRow(id: "sc.showProfile", kind: .toggle(title: "Показывать в профиле", value: showInProfile, enabled: true))
            ]
            if spec.supportsActivity {
                infoRows.append(MTNativeRow(id: "sc.showActivity", kind: .toggle(title: "Показывать активность (Live Activity)", value: showActivity, enabled: true)))
            }
            screen.sections.append(infoRows)

            screen.toggle["sc.showProfile"] = { val in
                let updated = MTDiscordConnectionItem(
                    id: spec.id,
                    handle: activeHandle,
                    showOnProfile: val,
                    showActivity: showActivity,
                    verified: isVerified,
                    profileUrl: saved?.profileUrl ?? "",
                    accountId: saved?.accountId ?? "",
                    avatarUrl: saved?.avatarUrl ?? ""
                )
                MTDiscordConnectionsStore.upsert(updated, for: peerId)
                bump()
            }
            screen.toggle["sc.showActivity"] = { val in
                let updated = MTDiscordConnectionItem(
                    id: spec.id,
                    handle: activeHandle,
                    showOnProfile: showInProfile,
                    showActivity: val,
                    verified: isVerified,
                    profileUrl: saved?.profileUrl ?? "",
                    accountId: saved?.accountId ?? "",
                    avatarUrl: saved?.avatarUrl ?? ""
                )
                MTDiscordConnectionsStore.upsert(updated, for: peerId)
                bump()
            }
        }

        var actionRows: [MTNativeRow] = [
            MTNativeRow(id: "sc.h.act", kind: .header("Авторизация"))
        ]
        if let oauthPlatform = MTIntegrationPlatform(rawValue: spec.id) {
            let btnTitle = isConnected ? "Переавторизовать через \(spec.title)" : "Войти через \(spec.title)"
            actionRows.append(MTNativeRow(id: "sc.oauth", kind: .action(title: btnTitle, destructive: false, enabled: true)))
            screen.tap["sc.oauth"] = {
                guard let host = weakController else { return }
                MTIntegrationAuthCoordinator.shared.signIn(platform: oauthPlatform, from: host) { res in
                    switch res {
                    case let .success(val):
                        let parts = val.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
                        let cleanUrl = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
                        let updated = MTDiscordConnectionItem(
                            id: spec.id,
                            handle: val,
                            showOnProfile: true,
                            showActivity: true,
                            verified: true,
                            profileUrl: cleanUrl
                        )
                        MTDiscordConnectionsStore.upsert(updated, for: peerId)
                        onApplyHandle(val)
                        bump()
                        mtPresentNativeToast(context: context, from: weakController, text: "\(spec.title) подключён и подтверждён")
                    case let .failure(err):
                        let ns = err as NSError
                        if ns.code != -10 {
                            mtPresentNativeToast(context: context, from: weakController, text: err.localizedDescription)
                        }
                    }
                }
            }
        } else {
            actionRows.append(MTNativeRow(id: "sc.manual", kind: .action(title: isConnected ? "Изменить аккаунт" : "Указать аккаунт", destructive: false, enabled: true)))
            screen.tap["sc.manual"] = {
                mtPresentNativePrompt(
                    context: context,
                    from: weakController,
                    title: spec.title,
                    subtitle: "Укажите никнейм или ссылку на профиль:",
                    value: activeHandle,
                    placeholder: spec.placeholder,
                    characterLimit: 120,
                    apply: { entered in
                        let trimmed = entered.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty {
                            MTDiscordConnectionsStore.remove(id: spec.id, for: peerId)
                        } else {
                            MTDiscordConnectionsStore.upsert(MTDiscordConnectionItem(id: spec.id, handle: trimmed, showOnProfile: showInProfile, showActivity: showActivity, verified: false), for: peerId)
                        }
                        onApplyHandle(trimmed)
                        bump()
                    }
                )
            }
        }
        if isConnected {
            actionRows.append(MTNativeRow(id: "sc.disconnect", kind: .action(title: "Отключить \(spec.title)", destructive: true, enabled: true)))
            screen.tap["sc.disconnect"] = {
                MTDiscordConnectionsStore.remove(id: spec.id, for: peerId)
                if spec.id == "spotify" {
                    MTSpotifyTokenKeychain.clear()
                }
                onApplyHandle("")
                bump()
                mtPresentNativeToast(context: context, from: weakController, text: "\(spec.title) отключён")
            }
        }
        screen.sections.append(actionRows)
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: modelSignal)
    weakController = controller
    return controller
}

func mtMakeAllDiscordConnectionsController(context: AccountContext, peerId: PeerId? = nil, onChanged: @escaping () -> Void) -> ItemListController {
    let targetPeerId = peerId ?? context.account.peerId
    let isOwn = (targetPeerId == context.account.peerId)
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    var revCount = 0
    let bump: () -> Void = {
        revCount += 1
        revision.set(revCount)
        if isOwn {
            MTMediaTokDiscordProfile.syncOwnConnectionsToWorker(peerId: targetPeerId)
        }
        onChanged()
    }
    weak var weakController: ItemListController?

    let modelSignal: Signal<MTNativeScreenModel, NoError> = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let isDark = context.sharedContext.currentPresentationData.with { $0.theme.overallDarkAppearance }
        let saved = Dictionary(uniqueKeysWithValues: MTDiscordConnectionsStore.all(for: targetPeerId).map { ($0.id, $0) })
        let prof = MTDiscordProfileStore.shared.profile(for: targetPeerId) ?? MTDiscordProfileData()
        var screen = MTNativeScreenModel(title: "Интеграции профиля")

        let rowIconFor: (MTDiscordConnectionSpec) -> MTNativeIcon? = { spec in
            if MTPeerInfoBrandIcons.hasBrandIcon(for: spec.id) {
                return MTNativeIcon(MTPeerInfoBrandIcons.image(for: spec.id, size: 28.0, isDark: isDark))
            }
            return .system(spec.symbolName)
        }

        let currentHandleFor: (String) -> String = { id in
            if let s = saved[id], !s.handle.isEmpty { return s.handle }
            switch id {
            case "steam": return prof.steamInput
            case "spotify": return prof.spotifyInput
            case "discord": return prof.discordTag
            case "github": return prof.githubInput
            case "anilist": return prof.aniListInput
            case "shikimori": return prof.shikimoriInput
            case "twitch": return prof.twitchInput
            case "youtube": return prof.youtubeInput
            case "tiktok": return prof.tiktokInput
            case "roblox": return prof.robloxInput
            case "kick": return prof.kickInput
            case "lastfm": return prof.musicServiceKind == "lastfm" ? prof.musicServiceUser : ""
            default: return ""
            }
        }

        let applyProfileField: (String, String) -> Void = { id, val in
            var updated = MTDiscordProfileStore.shared.profile(for: targetPeerId) ?? MTDiscordProfileData()
            var didMutateProfile = true
            switch id {
            case "steam": updated.steamInput = val
            case "spotify": updated.spotifyInput = val
            case "discord": updated.discordTag = val
            case "github": updated.githubInput = val
            case "anilist": updated.aniListInput = val
            case "shikimori": updated.shikimoriInput = val
            case "twitch": updated.twitchInput = val
            case "youtube": updated.youtubeInput = val
            case "tiktok": updated.tiktokInput = val
            case "roblox": updated.robloxInput = val
            case "kick": updated.kickInput = val
            case "lastfm":
                let displayOnly = val.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? val
                if displayOnly.isEmpty {
                    if updated.musicServiceKind == "lastfm" {
                        updated.musicServiceKind = "none"
                        updated.musicServiceUser = ""
                    }
                } else {
                    updated.musicServiceKind = "lastfm"
                    updated.musicServiceUser = displayOnly
                }
            default:
                didMutateProfile = !updated.isEmpty
            }
            if didMutateProfile {
                MTDiscordProfileStore.shared.setProfile(updated, for: targetPeerId, publishGlobally: isOwn)
            } else if isOwn {
                MTMediaTokDiscordProfile.syncOwnConnectionsToWorker(peerId: targetPeerId)
                MTPeerInfoHooks.invalidateLayout()
            }
        }

        let coreSpecs = MTDiscordConnectionsStore.catalog.filter { $0.isCoreOAuth }
        let extraSpecs = MTDiscordConnectionsStore.catalog.filter { !$0.isCoreOAuth }

        var coreRows: [MTNativeRow] = [
            MTNativeRow(id: "dc.core.h", kind: .header("Интеграции с реальным входом в аккаунт"))
        ]
        for spec in coreSpecs {
            let curHandle = currentHandleFor(spec.id)
            let item = saved[spec.id]
            let label: String
            if !curHandle.isEmpty {
                let hiddenMark = (item?.showOnProfile == false) ? "Скрыт · " : ""
                let displayShort = curHandle.split(separator: "|").first.map(String.init) ?? curHandle
                label = "\(hiddenMark)\(String(displayShort.prefix(22)))"
            } else {
                label = "Войти"
            }
            let rowId = "dc.conn.\(spec.id)"
            coreRows.append(MTNativeRow(
                id: rowId,
                kind: .disclosure(title: spec.title, label: label, icon: rowIconFor(spec), enabled: true)
            ))
            screen.tap[rowId] = {
                let detail = mtMakeSingleConnectionConfigController(
                    context: context,
                    peerId: targetPeerId,
                    spec: spec,
                    initialHandle: curHandle,
                    onApplyHandle: { newVal in
                        applyProfileField(spec.id, newVal)
                    },
                    onChanged: bump
                )
                mtPushNativeController(detail, context: context, from: weakController)
            }
        }
        coreRows.append(MTNativeRow(
            id: "dc.core.f",
            kind: .footer("Вход выполняется в 1 тап через аккаунт сервиса (OAuth 2.0 PKCE / Steam OpenID 2.0 / встроенный вход). В карточке каждого сервиса настраиваются «Показывать в профиле» и «Показывать активность» (Spotify, SoundCloud, Last.fm, Letterboxd, RanobeLib, MangaLib, Steam, Twitch, Kick).")
        ))
        screen.sections.append(coreRows)

        var extraRows: [MTNativeRow] = [
            MTNativeRow(id: "dc.extra.h", kind: .header("Дополнительные подключения"))
        ]
        for spec in extraSpecs {
            let curHandle = currentHandleFor(spec.id)
            let label = !curHandle.isEmpty ? String(curHandle.prefix(22)) : "Добавить"
            let rowId = "dc.conn.\(spec.id)"
            extraRows.append(MTNativeRow(
                id: rowId,
                kind: .disclosure(title: spec.title, label: label, icon: rowIconFor(spec), enabled: true)
            ))
            screen.tap[rowId] = {
                let detail = mtMakeSingleConnectionConfigController(
                    context: context,
                    peerId: targetPeerId,
                    spec: spec,
                    initialHandle: curHandle,
                    onApplyHandle: { newVal in
                        applyProfileField(spec.id, newVal)
                    },
                    onChanged: bump
                )
                mtPushNativeController(detail, context: context, from: weakController)
            }
        }
        screen.sections.append(extraRows)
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
