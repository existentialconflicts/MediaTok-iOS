import Foundation
import UIKit
import CoreImage
import CryptoKit
import ObjectiveC
import AVFoundation
import PhotosUI
import ImageIO
import UniformTypeIdentifiers
import AsyncDisplayKit
import Display
import ItemListUI
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import UndoUI
import MTCore
import MTHooks
import MTSettingsUI

// MARK: - Data Model

public struct MTProfileTrack: Codable, Equatable {
    public var id: String
    public var title: String
    public var fileName: String
    public var url: String

    public init(id: String = UUID().uuidString, title: String, fileName: String = "", url: String = "") {
        self.id = id
        self.title = title
        self.fileName = fileName
        self.url = url
    }
}

public struct MTDiscordProfileData: Codable, Equatable {
    public var bannerFileName: String
    public var bannerUrl: String
    public var effectId: String
    public var avatarFrameId: String
    public var customStatus: String
    public var steamInput: String
    public var spotifyInput: String
    public var robloxInput: String
    public var musicFileName: String
    public var musicUrl: String
    public var musicTitle: String
    public var musicPlaylist: [MTProfileTrack]
    public var voiceBioFileName: String
    public var voiceBioUrl: String
    public var musicServiceKind: String
    public var musicServiceUser: String
    public var twitchInput: String
    public var githubInput: String
    public var youtubeInput: String
    public var tiktokInput: String
    public var kickInput: String
    public var discordTag: String
    public var aniListInput: String
    public var shikimoriInput: String
    public var nitroThemeId: String
    public var fontSlug: String
    public var duoUsername: String
    public var duoLabel: String
    public var updatedAt: Int64

    private enum CodingKeys: String, CodingKey {
        case bannerFileName
        case bannerUrl
        case effectId
        case avatarFrameId
        case customStatus
        case steamInput
        case spotifyInput
        case robloxInput
        case musicFileName
        case musicUrl
        case musicTitle
        case musicPlaylist
        case voiceBioFileName
        case voiceBioUrl
        case musicServiceKind
        case musicServiceUser
        case twitchInput
        case githubInput
        case youtubeInput
        case tiktokInput
        case kickInput
        case discordTag
        case aniListInput
        case shikimoriInput
        case nitroThemeId
        case fontSlug
        case duoUsername
        case duoLabel
        case updatedAt
    }

    public init(
        bannerFileName: String = "",
        bannerUrl: String = "",
        effectId: String = "none",
        avatarFrameId: String = "none",
        customStatus: String = "",
        steamInput: String = "",
        spotifyInput: String = "",
        robloxInput: String = "",
        musicFileName: String = "",
        musicUrl: String = "",
        musicTitle: String = "",
        musicPlaylist: [MTProfileTrack] = [],
        voiceBioFileName: String = "",
        voiceBioUrl: String = "",
        musicServiceKind: String = "none",
        musicServiceUser: String = "",
        twitchInput: String = "",
        githubInput: String = "",
        youtubeInput: String = "",
        tiktokInput: String = "",
        kickInput: String = "",
        discordTag: String = "",
        aniListInput: String = "",
        shikimoriInput: String = "",
        nitroThemeId: String = "none",
        fontSlug: String = "",
        duoUsername: String = "",
        duoLabel: String = "",
        updatedAt: Int64 = 0
    ) {
        self.bannerFileName = bannerFileName
        self.bannerUrl = bannerUrl
        self.effectId = effectId
        self.avatarFrameId = avatarFrameId
        self.customStatus = customStatus
        self.steamInput = steamInput
        self.spotifyInput = spotifyInput
        self.robloxInput = robloxInput
        self.musicFileName = musicFileName
        self.musicUrl = musicUrl
        self.musicTitle = musicTitle
        self.musicPlaylist = musicPlaylist
        self.voiceBioFileName = voiceBioFileName
        self.voiceBioUrl = voiceBioUrl
        self.musicServiceKind = musicServiceKind
        self.musicServiceUser = musicServiceUser
        self.twitchInput = twitchInput
        self.githubInput = githubInput
        self.youtubeInput = youtubeInput
        self.tiktokInput = tiktokInput
        self.kickInput = kickInput
        self.discordTag = discordTag
        self.aniListInput = aniListInput
        self.shikimoriInput = shikimoriInput
        self.nitroThemeId = nitroThemeId
        self.fontSlug = fontSlug
        self.duoUsername = duoUsername
        self.duoLabel = duoLabel
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.bannerFileName = try c.decodeIfPresent(String.self, forKey: .bannerFileName) ?? ""
        self.bannerUrl = try c.decodeIfPresent(String.self, forKey: .bannerUrl) ?? ""
        self.effectId = try c.decodeIfPresent(String.self, forKey: .effectId) ?? "none"
        self.avatarFrameId = try c.decodeIfPresent(String.self, forKey: .avatarFrameId) ?? "none"
        self.customStatus = try c.decodeIfPresent(String.self, forKey: .customStatus) ?? ""
        self.steamInput = try c.decodeIfPresent(String.self, forKey: .steamInput) ?? ""
        self.spotifyInput = try c.decodeIfPresent(String.self, forKey: .spotifyInput) ?? ""
        self.robloxInput = try c.decodeIfPresent(String.self, forKey: .robloxInput) ?? ""
        self.musicFileName = try c.decodeIfPresent(String.self, forKey: .musicFileName) ?? ""
        self.musicUrl = try c.decodeIfPresent(String.self, forKey: .musicUrl) ?? ""
        self.musicTitle = try c.decodeIfPresent(String.self, forKey: .musicTitle) ?? ""
        self.musicPlaylist = try c.decodeIfPresent([MTProfileTrack].self, forKey: .musicPlaylist) ?? []
        self.voiceBioFileName = try c.decodeIfPresent(String.self, forKey: .voiceBioFileName) ?? ""
        self.voiceBioUrl = try c.decodeIfPresent(String.self, forKey: .voiceBioUrl) ?? ""
        self.musicServiceKind = try c.decodeIfPresent(String.self, forKey: .musicServiceKind) ?? "none"
        self.musicServiceUser = try c.decodeIfPresent(String.self, forKey: .musicServiceUser) ?? ""
        self.twitchInput = try c.decodeIfPresent(String.self, forKey: .twitchInput) ?? ""
        self.githubInput = try c.decodeIfPresent(String.self, forKey: .githubInput) ?? ""
        self.youtubeInput = try c.decodeIfPresent(String.self, forKey: .youtubeInput) ?? ""
        self.tiktokInput = try c.decodeIfPresent(String.self, forKey: .tiktokInput) ?? ""
        self.kickInput = try c.decodeIfPresent(String.self, forKey: .kickInput) ?? ""
        self.discordTag = try c.decodeIfPresent(String.self, forKey: .discordTag) ?? ""
        self.aniListInput = try c.decodeIfPresent(String.self, forKey: .aniListInput) ?? ""
        self.shikimoriInput = try c.decodeIfPresent(String.self, forKey: .shikimoriInput) ?? ""
        self.nitroThemeId = try c.decodeIfPresent(String.self, forKey: .nitroThemeId) ?? "none"
        self.fontSlug = try c.decodeIfPresent(String.self, forKey: .fontSlug) ?? ""
        self.duoUsername = try c.decodeIfPresent(String.self, forKey: .duoUsername) ?? ""
        self.duoLabel = try c.decodeIfPresent(String.self, forKey: .duoLabel) ?? ""
        self.updatedAt = try c.decodeIfPresent(Int64.self, forKey: .updatedAt) ?? 0
    }

    public var effectivePlaylist: [MTProfileTrack] {
        if !self.musicPlaylist.isEmpty {
            return self.musicPlaylist
        }
        if !self.musicFileName.isEmpty || !self.musicUrl.isEmpty {
            return [MTProfileTrack(
                id: "legacy_single",
                title: self.musicTitle.isEmpty ? "Трек профиля" : self.musicTitle,
                fileName: self.musicFileName,
                url: self.musicUrl
            )]
        }
        return []
    }

    public var isEmpty: Bool {
        return self.bannerFileName.isEmpty
            && self.bannerUrl.isEmpty
            && (self.effectId.isEmpty || self.effectId == "none")
            && (self.avatarFrameId.isEmpty || self.avatarFrameId == "none")
            && (self.nitroThemeId.isEmpty || self.nitroThemeId == "none")
            && (self.fontSlug.isEmpty || self.fontSlug == "none")
            && self.customStatus.isEmpty
            && self.steamInput.isEmpty
            && self.spotifyInput.isEmpty
            && self.robloxInput.isEmpty
            && self.musicFileName.isEmpty
            && self.musicUrl.isEmpty
            && self.musicTitle.isEmpty
            && self.musicPlaylist.isEmpty
            && self.voiceBioFileName.isEmpty
            && self.voiceBioUrl.isEmpty
            && (self.musicServiceKind.isEmpty || self.musicServiceKind == "none" || self.musicServiceUser.isEmpty)
            && self.twitchInput.isEmpty
            && self.githubInput.isEmpty
            && self.youtubeInput.isEmpty
            && self.tiktokInput.isEmpty
            && self.kickInput.isEmpty
            && self.discordTag.isEmpty
            && self.aniListInput.isEmpty
            && self.shikimoriInput.isEmpty
            && self.duoUsername.isEmpty
    }
}

// MARK: - Store & Global MediaTok Sync

final class MTDiscordProfileStore {
    static let shared = MTDiscordProfileStore()

    static let effects: [(id: String, title: String)] = [
        ("none", "Выкл."),
        ("aurora", "Северное сияние"),
        ("fireflies", "Золотые светлячки"),
        ("lightning", "Неоновые молнии"),
        ("sakura", "Лепестки сакуры"),
        ("fire", "Пламя и искры"),
        ("matrix", "Матрица"),
        ("neon", "Неоновая волна"),
        ("snow", "Кристальный снег"),
        ("rain", "Ливень"),
        ("stars", "Звёздный космос")
    ]

    static let avatarFrames: [(id: String, title: String, colors: [UIColor])] = [
        ("none", "Выкл.", []),
        ("neon_cyan", "Кибер-Неон", [UIColor(rgb: 0x00F5FF), UIColor(rgb: 0xFF00D4), UIColor(rgb: 0x00F5FF)]),
        ("rainbow", "Радуга RGB", [UIColor(rgb: 0xFF3B5C), UIColor(rgb: 0xFFB800), UIColor(rgb: 0x00E676), UIColor(rgb: 0x00C8FF), UIColor(rgb: 0xC471FF), UIColor(rgb: 0xFF3B5C)]),
        ("fire", "Огонь", [UIColor(rgb: 0xFFF04D), UIColor(rgb: 0xFF6B00), UIColor(rgb: 0xFF1744), UIColor(rgb: 0xFFF04D)]),
        ("gold", "Золото", [UIColor(rgb: 0xFFF4B8), UIColor(rgb: 0xF5B301), UIColor(rgb: 0xB87300), UIColor(rgb: 0xFFF4B8)]),
        ("toxic", "Токсик", [UIColor(rgb: 0xCCFF00), UIColor(rgb: 0x00FF66), UIColor(rgb: 0x008F39), UIColor(rgb: 0xCCFF00)]),
        ("sakura", "Сакура", [UIColor(rgb: 0xFFD1DC), UIColor(rgb: 0xFF7EB3), UIColor(rgb: 0xC471ED), UIColor(rgb: 0xFFD1DC)]),
        ("glitch", "Глитч", [UIColor(rgb: 0x00FFFF), UIColor(rgb: 0xFF0055), UIColor(rgb: 0xFFFFFF), UIColor(rgb: 0x00FFFF)]),
        ("obsidian", "Обсидиан", [UIColor(rgb: 0x6A00F4), UIColor(rgb: 0xE10098), UIColor(rgb: 0x1A1A2E), UIColor(rgb: 0x6A00F4)])
    ]

    static let nitroThemes: [(id: String, title: String, colors: [UIColor])] = [
        ("none", "Выкл. (стандарт)", []),
        ("cyber_cyan", "Кибер-Циан", [UIColor(rgb: 0x00F5FF), UIColor(rgb: 0x3A0CA3)]),
        ("neon_sakura", "Неон Сакура", [UIColor(rgb: 0xFF4D8D), UIColor(rgb: 0x7209B7)]),
        ("crimson_gold", "Багрянец и Золото", [UIColor(rgb: 0xFF9F1C), UIColor(rgb: 0x9B002C)]),
        ("emerald_matrix", "Изумруд Матрицы", [UIColor(rgb: 0x00F5A0), UIColor(rgb: 0x004E64)]),
        ("royal_violet", "Королевский Неон", [UIColor(rgb: 0xB5179E), UIColor(rgb: 0x240046)]),
        ("sunset_fire", "Огненный Закат", [UIColor(rgb: 0xFF512F), UIColor(rgb: 0x810034)])
    ]

    static func fontDisplayName(for slug: String) -> String {
        if slug.isEmpty || slug == "none" {
            return "Системный"
        }
        return MTMediaTokFonts.all.first(where: { $0.slug == slug })?.displayName ?? "Системный"
    }

    static func resolvedFont(slug: String, size: CGFloat, fallbackWeight: UIFont.Weight) -> UIFont {
        if !slug.isEmpty && slug != "none",
           let bundled = MTMediaTokFonts.all.first(where: { $0.slug == slug }),
           let custom = MTMediaTokFonts.menuFont(bundled, size: size) {
            return custom
        }
        return UIFont.systemFont(ofSize: size, weight: fallbackWeight)
    }

    static let musicServices: [(id: String, title: String)] = [
        ("none", "Выкл."),
        ("lastfm", "Last.fm (Spotify / Яндекс / VK / Apple Music)"),
        ("listenbrainz", "ListenBrainz (Open Scrobbler)")
    ]

    private let lock = NSLock()
    private let ownPeersDefaultsKey = "mediatok.discord.own_peers.v1"
    private let localOverridesDefaultsKey = "mediatok.discord.local_overrides.v1"
    private let heartbeatDefaultsKey = "mediatok.discord.last_heartbeat.v1"
    private let tombstonesDefaultsKey = "mediatok.discord.tombstones.v1"
    private var loaded = false
    private var entries: [String: MTDiscordProfileData] = [:]
    private var lastSyncCheck: [String: TimeInterval] = [:]
    private let revisionPromise = ValuePromise<Int32>(0, ignoreRepeated: false)
    private var revisionCounter: Int32 = 0
    private let activePeerLock = NSLock()
    private var _activeAccountPeerId: PeerId?
    var activeAccountPeerId: PeerId? {
        get {
            self.activePeerLock.lock()
            let v = self._activeAccountPeerId
            self.activePeerLock.unlock()
            return v
        }
        set {
            self.activePeerLock.lock()
            self._activeAccountPeerId = newValue
            self.activePeerLock.unlock()
        }
    }

    private init() {}

    private func ownPeersSet() -> Set<String> {
        return Set(UserDefaults.standard.stringArray(forKey: self.ownPeersDefaultsKey) ?? [])
    }

    private func markOwnPeer(_ key: String, isOwn: Bool) {
        var set = self.ownPeersSet()
        if isOwn {
            set.insert(key)
        } else {
            set.remove(key)
        }
        UserDefaults.standard.set(Array(set), forKey: self.ownPeersDefaultsKey)
    }

    private func localOverridesSet() -> Set<String> {
        return Set(UserDefaults.standard.stringArray(forKey: self.localOverridesDefaultsKey) ?? [])
    }

    private func markLocalOverride(_ key: String, hasLocalOverride: Bool) {
        var set = self.localOverridesSet()
        if hasLocalOverride {
            set.insert(key)
        } else {
            set.remove(key)
        }
        UserDefaults.standard.set(Array(set), forKey: self.localOverridesDefaultsKey)
    }

    private func lastHeartbeat(for key: String) -> TimeInterval {
        let dict = (UserDefaults.standard.dictionary(forKey: self.heartbeatDefaultsKey) as? [String: Double]) ?? [:]
        return dict[key] ?? 0.0
    }

    private func updateHeartbeat(for key: String, ts: TimeInterval) {
        var dict = (UserDefaults.standard.dictionary(forKey: self.heartbeatDefaultsKey) as? [String: Double]) ?? [:]
        dict[key] = ts
        UserDefaults.standard.set(dict, forKey: self.heartbeatDefaultsKey)
    }

    private func tombstoneTimestampLocked(for key: String) -> Int64 {
        let dict = UserDefaults.standard.dictionary(forKey: self.tombstonesDefaultsKey) ?? [:]
        if let n = dict[key] as? NSNumber {
            return n.int64Value
        }
        return 0
    }

    private func recordTombstoneLocked(for key: String, ts: Int64) {
        var dict = UserDefaults.standard.dictionary(forKey: self.tombstonesDefaultsKey) ?? [:]
        let prev = (dict[key] as? NSNumber)?.int64Value ?? 0
        if ts >= prev {
            dict[key] = NSNumber(value: ts)
            UserDefaults.standard.set(dict, forKey: self.tombstonesDefaultsKey)
        }
    }

    private func clearTombstoneLocked(for key: String) {
        var dict = UserDefaults.standard.dictionary(forKey: self.tombstonesDefaultsKey) ?? [:]
        if dict.removeValue(forKey: key) != nil {
            UserDefaults.standard.set(dict, forKey: self.tombstonesDefaultsKey)
        }
    }

    var revisionSignal: Signal<Int32, NoError> {
        return self.revisionPromise.get()
    }

    private func emitRevisionAsync(_ revision: Int32) {
        DispatchQueue.main.async { [weak self] in
            self?.revisionPromise.set(revision)
        }
    }

    private func rootDir() -> URL {
        if let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            return base.appendingPathComponent("mediatok/mediatok", isDirectory: true)
        }
        return FileManager.default.temporaryDirectory.appendingPathComponent("mediatok/mediatok", isDirectory: true)
    }

    private func configURL() -> URL {
        return self.rootDir().appendingPathComponent("discord_profiles.json")
    }

    private func bannersDir() -> URL {
        return self.rootDir().appendingPathComponent("discord_banners", isDirectory: true)
    }

    private func musicDir() -> URL {
        return self.rootDir().appendingPathComponent("discord_music", isDirectory: true)
    }

    private func voiceBioDir() -> URL {
        return self.rootDir().appendingPathComponent("discord_voice_bio", isDirectory: true)
    }

    private func ensureLoadedLocked() {
        if self.loaded { return }
        self.loaded = true
        let primaryURL = self.configURL()
        let backupURL = primaryURL.appendingPathExtension("bak")
        if let data = try? Data(contentsOf: primaryURL),
           let decoded = try? JSONDecoder().decode([String: MTDiscordProfileData].self, from: data) {
            self.entries = decoded
            return
        }
        if let bakData = try? Data(contentsOf: backupURL),
           let decoded = try? JSONDecoder().decode([String: MTDiscordProfileData].self, from: bakData) {
            self.entries = decoded
            try? bakData.write(to: primaryURL, options: [.atomic])
        }
    }

    private func persistLocked() {
        let dir = self.rootDir()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let primaryURL = self.configURL()
        if let previous = try? Data(contentsOf: primaryURL), !previous.isEmpty {
            let backupURL = primaryURL.appendingPathExtension("bak")
            try? previous.write(to: backupURL, options: [.atomic])
        }
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        if let data = try? enc.encode(self.entries) {
            try? data.write(to: primaryURL, options: [.atomic])
        }
    }

    private func recordRevisionLocked() -> Int32 {
        self.revisionCounter = self.revisionCounter &+ 1
        return self.revisionCounter
    }

    static func keyString(for peerId: PeerId) -> String {
        return "\(peerId.namespace._internalGetInt32Value())_\(peerId.id._internalGetInt64Value())"
    }

    static func globalDialogId(for peerId: PeerId) -> Int64? {
        let ns = peerId.namespace._internalGetInt32Value()
        let raw = peerId.id._internalGetInt64Value()
        guard raw > 0 else { return nil }
        if ns == 0 { return raw }
        if ns == 1 || ns == 2 { return -raw }
        return nil
    }

    func profile(for peerId: PeerId) -> MTDiscordProfileData? {
        self.lock.lock()
        defer { self.lock.unlock() }
        self.ensureLoadedLocked()
        return self.entries[MTDiscordProfileStore.keyString(for: peerId)]
    }

    func bannerFileURL(for profile: MTDiscordProfileData) -> URL? {
        guard !profile.bannerFileName.isEmpty else { return nil }
        let url = self.bannersDir().appendingPathComponent(profile.bannerFileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func musicFileURL(for profile: MTDiscordProfileData) -> URL? {
        guard !profile.musicFileName.isEmpty else { return nil }
        let url = self.musicDir().appendingPathComponent(profile.musicFileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func trackFileURL(_ track: MTProfileTrack) -> URL? {
        guard !track.fileName.isEmpty else { return nil }
        let url = self.musicDir().appendingPathComponent(track.fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func voiceBioFileURL(for profile: MTDiscordProfileData) -> URL? {
        guard !profile.voiceBioFileName.isEmpty else { return nil }
        let url = self.voiceBioDir().appendingPathComponent(profile.voiceBioFileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func saveBannerData(_ data: Data, for peerId: PeerId) -> String? {
        let dir = self.bannersDir()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileName = "banner_\(MTDiscordProfileStore.keyString(for: peerId))_\(Int64(Date().timeIntervalSince1970 * 1000.0)).jpg"
        let url = dir.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: [.atomic])
        } catch {
            return nil
        }
        return fileName
    }

    func saveMusicData(_ data: Data, ext: String, for peerId: PeerId) -> String? {
        let dir = self.musicDir()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let cleanExt = MTMediaTokCoreLogic.sanitizeAudioExtension(ext)
        let uid = String(UUID().uuidString.prefix(8))
        let fileName = "track_\(MTDiscordProfileStore.keyString(for: peerId))_\(Int64(Date().timeIntervalSince1970 * 1000.0))_\(uid).\(cleanExt)"
        let url = dir.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: [.atomic])
        } catch {
            return nil
        }
        return fileName
    }

    func saveVoiceBioData(_ data: Data, ext: String, for peerId: PeerId) -> String? {
        let dir = self.voiceBioDir()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let cleanExt = MTMediaTokCoreLogic.sanitizeAudioExtension(ext)
        let fileName = "vbio_\(MTDiscordProfileStore.keyString(for: peerId))_\(Int64(Date().timeIntervalSince1970 * 1000.0)).\(cleanExt)"
        let url = dir.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: [.atomic])
        } catch {
            return nil
        }
        return fileName
    }

    func savePlaylistTrack(data: Data, ext: String, title: String, for peerId: PeerId) -> MTProfileTrack? {
        guard !data.isEmpty, data.count <= 25 * 1024 * 1024,
              let fileName = self.saveMusicData(data, ext: ext, for: peerId) else {
            return nil
        }
        let cleanTitle = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        return MTProfileTrack(
            id: UUID().uuidString,
            title: cleanTitle.isEmpty ? "Трек профиля" : cleanTitle,
            fileName: fileName,
            url: ""
        )
    }

    @discardableResult
    func addUploadedTrackToOwnProfile(data: Data, ext: String, title: String) -> Bool {
        guard let peerId = self.activeAccountPeerId,
              let track = self.savePlaylistTrack(data: data, ext: ext, title: title, for: peerId) else {
            return false
        }
        var current = self.profile(for: peerId) ?? MTDiscordProfileData()
        var tracks = current.effectivePlaylist
        tracks.append(track)
        current.musicPlaylist = tracks
        if current.musicFileName.isEmpty {
            current.musicFileName = track.fileName
            current.musicTitle = track.title
            current.musicUrl = track.url
        }
        self.setProfile(current, for: peerId, publishGlobally: true)
        return true
    }

    func setProfile(_ profile: MTDiscordProfileData, for peerId: PeerId, publishGlobally: Bool) {
        let key = MTDiscordProfileStore.keyString(for: peerId)
        var updated = profile
        updated.updatedAt = Int64(Date().timeIntervalSince1970)
        if let firstTrack = updated.musicPlaylist.first {
            updated.musicFileName = firstTrack.fileName
            updated.musicUrl = firstTrack.url
            updated.musicTitle = firstTrack.title
        }

        self.lock.lock()
        self.ensureLoadedLocked()
        let prev = self.entries[key]
        let oldBanner = prev?.bannerFileName ?? ""
        let oldVoice = prev?.voiceBioFileName ?? ""
        var oldMusicFiles = Set((prev?.musicPlaylist ?? []).map { $0.fileName }.filter { !$0.isEmpty })
        if let prevLegacy = prev?.musicFileName, !prevLegacy.isEmpty {
            oldMusicFiles.insert(prevLegacy)
        }
        var keptMusicFiles = Set(updated.musicPlaylist.map { $0.fileName }.filter { !$0.isEmpty })
        if !updated.musicFileName.isEmpty {
            keptMusicFiles.insert(updated.musicFileName)
        }

        if updated.isEmpty {
            self.entries.removeValue(forKey: key)
            self.recordTombstoneLocked(for: key, ts: updated.updatedAt)
        } else {
            self.entries[key] = updated
            self.clearTombstoneLocked(for: key)
        }
        if !oldBanner.isEmpty && oldBanner != updated.bannerFileName {
            try? FileManager.default.removeItem(at: self.bannersDir().appendingPathComponent(oldBanner))
        }
        if !oldVoice.isEmpty && oldVoice != updated.voiceBioFileName {
            try? FileManager.default.removeItem(at: self.voiceBioDir().appendingPathComponent(oldVoice))
        }
        for obsolete in oldMusicFiles where !keptMusicFiles.contains(obsolete) {
            try? FileManager.default.removeItem(at: self.musicDir().appendingPathComponent(obsolete))
        }
        self.persistLocked()
        let nextRevision = self.recordRevisionLocked()
        self.lock.unlock()
        self.emitRevisionAsync(nextRevision)

        if publishGlobally {
            self.markOwnPeer(key, isOwn: !updated.isEmpty)
            self.markLocalOverride(key, hasLocalOverride: false)
            self.updateHeartbeat(for: key, ts: Date().timeIntervalSince1970)
            self.publishGlobalProfile(updated, for: peerId)
        } else {
            self.markLocalOverride(key, hasLocalOverride: !updated.isEmpty)
        }
        MTProfileBanner4kHooks.bumpRevision()
        MTPeerInfoHooks.invalidateLayout()
    }

    // MARK: - Catbox + ntfy Global Sync (4K Banner + Infinite Playlist + Voice Bio, Hardened)

    private static func downloadLimitedData(from url: URL, maxBytes: Int64, attempt: Int = 1, completion: @escaping (Data?) -> Void) {
        let req = URLRequest(url: url, timeoutInterval: 45.0)
        MTMediaTokWave9Tools.urlSession(for: url).downloadTask(with: req) { tempUrl, response, _ in
            if let http = response as? HTTPURLResponse,
               (200 ... 299).contains(http.statusCode),
               let tempUrl {
                let attrs = try? FileManager.default.attributesOfItem(atPath: tempUrl.path)
                let fileSize = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
                if fileSize > 0, fileSize <= maxBytes,
                   let data = try? Data(contentsOf: tempUrl),
                   !data.isEmpty,
                   Int64(data.count) <= maxBytes {
                    completion(data)
                    return
                }
            }
            // #418 Auto-retry 4K banners & profile media with exponential backoff (up to 3 attempts).
            if attempt < 3 {
                let delay = attempt == 1 ? 0.6 : 1.8
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay) {
                    MTDiscordProfileStore.downloadLimitedData(from: url, maxBytes: maxBytes, attempt: attempt + 1, completion: completion)
                }
            } else {
                completion(nil)
            }
        }.resume()
    }

    private static func unwrapNtfyJsonLine(_ line: String) -> [String: Any]? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"), trimmed.hasSuffix("}"),
              let lineData = trimmed.data(using: .utf8),
              let outer = (try? JSONSerialization.jsonObject(with: lineData)) as? [String: Any] else {
            return nil
        }
        if let msgStr = outer["message"] as? String,
           msgStr.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{"),
           let innerData = msgStr.data(using: .utf8),
           let inner = (try? JSONSerialization.jsonObject(with: innerData)) as? [String: Any],
           inner["ts"] != nil {
            return inner
        }
        if outer["ts"] != nil {
            return outer
        }
        return nil
    }

    private static func canonicalSyncMaterial(dialogId: Int64, payload: [String: Any], withoutEscapingSlashes: Bool = false) -> Data? {
        var canonical = payload
        canonical.removeValue(forKey: "sig_v2")
        var opts: JSONSerialization.WritingOptions = [.sortedKeys]
        if withoutEscapingSlashes {
            opts.insert(.withoutEscapingSlashes)
        }
        guard JSONSerialization.isValidJSONObject(canonical),
              let body = try? JSONSerialization.data(withJSONObject: canonical, options: opts) else {
            return nil
        }
        var material = Data("mediatok-sync-v2:\(dialogId):".utf8)
        material.append(body)
        return material
    }

    private static func postProfileJson(
        _ profile: MTDiscordProfileData,
        bannerUrl: String,
        musicUrl: String,
        syncedPlaylist: [[String: String]],
        voiceBioUrl: String,
        ts: Int64,
        dialogId: Int64,
        completion: (() -> Void)? = nil
    ) {
        guard let ntfyUrl = URL(string: "https://ntfy.sh/mtprof_v1_\(dialogId)") else { return }
        var visualName = ""
        var visualBio = ""
        var visualPhone = ""
        var visualAlsoPhones = ""
        var visualUsername = ""
        var visualAlsoUsernames = ""
        var visualBadgeMode = MTVisualBadgeMode.default.rawValue
        var wornGiftDict: [String: Any]? = nil
        var premiumEmojiStatusFileId: Int64 = 0
        if dialogId > 0, let peerKey = MTPeerKey(namespace: 0, id: dialogId) {
            if let ov = MTVisualProfileStore.shared.override(for: peerKey) {
                visualName = String(ov.name.prefix(128))
                visualBio = String(ov.bio.prefix(4000))
                visualPhone = String(ov.phone.prefix(64))
                visualAlsoPhones = String(ov.alsoPhones.prefix(256))
                visualUsername = String(ov.username.prefix(64))
                visualAlsoUsernames = String(ov.alsoUsernames.prefix(256))
                visualBadgeMode = ov.badgeMode.rawValue
                if let worn = ov.wornStarGift {
                    wornGiftDict = [
                        "id": worn.id,
                        "fileId": worn.fileId,
                        "title": String(worn.title.prefix(128)),
                        "slug": String(worn.slug.prefix(128)),
                        "patternFileId": worn.patternFileId,
                        "innerColor": worn.innerColor,
                        "outerColor": worn.outerColor,
                        "patternColor": worn.patternColor,
                        "textColor": worn.textColor
                    ]
                }
            }
            let ownPeerId = PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(dialogId))
            if let storedStatus = (UserDefaults.standard.object(forKey: "mediatok.premium_emoji.status_file.\(ownPeerId.toInt64())") as? NSNumber)?.int64Value, storedStatus != 0 {
                premiumEmojiStatusFileId = storedStatus
            }
        }
        var payload: [String: Any] = [
            "bannerUrl": bannerUrl,
            "effectId": profile.effectId,
            "avatarFrameId": profile.avatarFrameId,
            "nitroThemeId": profile.nitroThemeId,
            "fontSlug": String(profile.fontSlug.prefix(64)),
            "customStatus": String(profile.customStatus.prefix(140)),
            "visualName": visualName,
            "visualBio": visualBio,
            "visualPhone": visualPhone,
            "visualAlsoPhones": visualAlsoPhones,
            "visualUsername": visualUsername,
            "visualAlsoUsernames": visualAlsoUsernames,
            "visualBadgeMode": visualBadgeMode,
            "premiumEmojiStatusFileId": premiumEmojiStatusFileId,
            "steamInput": String(profile.steamInput.prefix(120)),
            "spotifyInput": String(profile.spotifyInput.prefix(140)),
            "robloxInput": String(profile.robloxInput.prefix(120)),
            "twitchInput": String(profile.twitchInput.prefix(80)),
            "githubInput": String(profile.githubInput.prefix(80)),
            "youtubeInput": String(profile.youtubeInput.prefix(80)),
            "tiktokInput": String(profile.tiktokInput.prefix(80)),
            "kickInput": String(profile.kickInput.prefix(80)),
            "discordTag": String(profile.discordTag.prefix(64)),
            "aniListInput": String(profile.aniListInput.prefix(80)),
            "shikimoriInput": String(profile.shikimoriInput.prefix(80)),
            "musicServiceKind": profile.musicServiceKind,
            "musicServiceUser": String(profile.musicServiceUser.prefix(80)),
            "duoUsername": String(profile.duoUsername.prefix(64)),
            "duoLabel": String(profile.duoLabel.prefix(64)),
            "voiceBioUrl": voiceBioUrl,
            "musicUrl": musicUrl,
            "musicTitle": String(profile.musicTitle.prefix(120)),
            "musicPlaylist": syncedPlaylist,
            "ts": ts
        ]
        if let wornGiftDict {
            payload["wornStarGift"] = wornGiftDict
        }
        let hasVisualOverrideInPayload = !visualName.isEmpty || !visualBio.isEmpty || !visualPhone.isEmpty || !visualAlsoPhones.isEmpty || !visualUsername.isEmpty || !visualAlsoUsernames.isEmpty || visualBadgeMode != MTVisualBadgeMode.default.rawValue || wornGiftDict != nil || premiumEmojiStatusFileId != 0
        if profile.isEmpty && !hasVisualOverrideInPayload {
            payload["tombstone"] = true
        }
        // #495 MediaTok Sync v2: attach asymmetric Ed25519 owner signature + public key (TOFU) over canonical JSON
        payload["pub_v2"] = MTMediaTokWave9Tools.syncOwnerPublicKeyBase64(dialogId: dialogId)
        if let canonicalMaterial = MTDiscordProfileStore.canonicalSyncMaterial(dialogId: dialogId, payload: payload) {
            payload["sig_v2"] = MTMediaTokWave9Tools.signSyncPayloadData(canonicalMaterial, dialogId: dialogId)
        }
        guard JSONSerialization.isValidJSONObject(payload),
              let jsonData = try? JSONSerialization.data(withJSONObject: payload, options: []) else { return }

        let group = DispatchGroup()

        // 1. Primary MediaTok Sync v2 (Cloudflare R2 CDN + Ed25519 TOFU envelope): PUT /api/sync/v2/profile/<dialogId>
        let syncBase = mtEffectiveSyncBaseURL()
        if let v2Url = URL(string: "\(syncBase)/api/sync/v2/profile/\(dialogId)") {
            var v2InnerPayload = payload
            if dialogId > 0 {
                let ownPeerId = PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(dialogId))
                let conns = MTMediaTokDiscordProfile.collectSyncedConnections(for: ownPeerId, profile: profile)
                v2InnerPayload["connections"] = conns.map { c -> [String: Any] in
                    return [
                        "id": c.id,
                        "handle": c.handle,
                        "profileUrl": c.profileUrl,
                        "verified": c.verified,
                        "showOnProfile": c.showOnProfile,
                        "showActivity": c.showActivity
                    ]
                }
                if let cachedAct = MTWorkerIntegrationsSync.shared.cachedPayload(for: dialogId)?.liveActivity,
                   let actData = try? JSONEncoder().encode(cachedAct),
                   let actObj = (try? JSONSerialization.jsonObject(with: actData)) as? [String: Any] {
                    v2InnerPayload["liveActivity"] = actObj
                }
            }
            if JSONSerialization.isValidJSONObject(v2InnerPayload),
               let innerData = try? JSONSerialization.data(withJSONObject: v2InnerPayload, options: [.sortedKeys]),
               let payloadJsonStr = String(data: innerData, encoding: .utf8) {
                let updatedAtSec = ts > 0 ? ts : Int64(Date().timeIntervalSince1970)
                let payloadSha256 = Self.sha256Hex(Data(payloadJsonStr.utf8))
                let signMsg = "mt-sync-v2-profile:\(dialogId):\(updatedAtSec):\(payloadSha256)"
                if let signed = MTMediaTokWave9Tools.signSyncV2Message(signMsg, dialogId: dialogId) {
                    let envelope: [String: Any] = [
                        "dialogId": "\(dialogId)",
                        "updatedAt": updatedAtSec,
                        "pub_v2": signed.pubBase64,
                        "sig_v2": signed.sigBase64,
                        "payloadJson": payloadJsonStr
                    ]
                    if let envBody = try? JSONSerialization.data(withJSONObject: envelope, options: []) {
                        group.enter()
                        var req = URLRequest(url: v2Url, timeoutInterval: 18.0)
                        req.httpMethod = "PUT"
                        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
                        req.setValue("MediaTok/SyncV2-iOS", forHTTPHeaderField: "User-Agent")
                        req.httpBody = envBody
                        MTMediaTokWave9Tools.urlSession(for: v2Url).dataTask(with: req) { _, _, _ in
                            group.leave()
                        }.resume()
                    }
                }
            }
        }

        // 2. Parallel legacy channel (ntfy.sh) for backward compatibility with older clients
        var targetUrls: [URL] = [ntfyUrl]
        let syncTopic = "mtprof_v1_\(dialogId)"
        let customBase = MTMediaTokWave9Tools.customSyncMirrorUrl
        if customBase.lowercased().contains("ntfy"),
           let customMirror = MTMediaTokWave9Tools.customSyncMirrorURL(forTopic: syncTopic) {
            targetUrls.append(customMirror)
        }
        for url in targetUrls {
            group.enter()
            func sendAttempt(_ attempt: Int) {
                var req = URLRequest(url: url, timeoutInterval: 20.0)
                req.httpMethod = "POST"
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.setValue("MediaTok/DiscordProfile-v2", forHTTPHeaderField: "User-Agent")
                req.httpBody = jsonData
                MTMediaTokWave9Tools.urlSession(for: url).dataTask(with: req) { _, response, _ in
                    if let http = response as? HTTPURLResponse,
                       let retryDelay = MTMediaTokCoreLogic.shouldRetryNtfyStatus(http.statusCode, attempt: attempt) {
                        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + retryDelay) {
                            sendAttempt(attempt + 1)
                        }
                        return
                    }
                    group.leave()
                }.resume()
            }
            sendAttempt(1)
        }
        group.notify(queue: .global(qos: .utility)) {
            completion?()
        }
    }

    private static func sha256Hex(_ data: Data) -> String {
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func activeSyncHost() -> String? {
        return URLComponents(string: mtEffectiveSyncBaseURL())?.host?.lowercased()
    }

    private static func validatedProfileMediaURL(_ raw: String) -> URL? {
        return MTMediaTokCoreLogic.isAllowedMediaURL(raw, extraAllowedHost: Self.activeSyncHost())
    }

    private static func uploadProfileMediaV2First(
        data: Data,
        fileName: String,
        kind: String,
        dialogId: Int64,
        completion: @escaping (String?) -> Void
    ) {
        let syncBase = mtEffectiveSyncBaseURL()
        guard let v2UploadUrl = URL(string: "\(syncBase)/api/sync/v2/upload") else {
            Self.uploadToCatbox(data: data, fileName: fileName, completion: completion)
            return
        }
        let ts = Int64(Date().timeIntervalSince1970)
        let shaHex = Self.sha256Hex(data)
        let signMsg = "mt-sync-v2-upload:\(dialogId):\(shaHex):\(ts)"
        guard let signed = MTMediaTokWave9Tools.signSyncV2Message(signMsg, dialogId: dialogId) else {
            Self.uploadToCatbox(data: data, fileName: fileName, completion: completion)
            return
        }

        var req = URLRequest(url: v2UploadUrl, timeoutInterval: 35.0)
        req.httpMethod = "POST"
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        req.setValue("MediaTok/SyncV2-iOS", forHTTPHeaderField: "User-Agent")
        req.setValue("\(dialogId)", forHTTPHeaderField: "X-MT-Dialog-Id")
        req.setValue(signed.pubBase64, forHTTPHeaderField: "X-MT-Pub-V2")
        req.setValue("\(ts)", forHTTPHeaderField: "X-MT-Timestamp")
        req.setValue(signed.sigBase64, forHTTPHeaderField: "X-MT-Sig-V2")
        req.setValue(kind, forHTTPHeaderField: "X-MT-Kind")
        req.setValue(MTMediaTokCoreLogic.sanitizeUploadFileName(fileName), forHTTPHeaderField: "X-MT-Filename")
        req.httpBody = data

        MTMediaTokWave9Tools.urlSession(for: v2UploadUrl).dataTask(with: req) { respData, response, _ in
            if let http = response as? HTTPURLResponse,
               (200 ... 299).contains(http.statusCode),
               let respData,
               let json = (try? JSONSerialization.jsonObject(with: respData)) as? [String: Any],
               (json["ok"] as? Bool) == true,
               let mediaUrlStr = json["url"] as? String,
               let validUrl = Self.validatedProfileMediaURL(mediaUrlStr) {
                completion(validUrl.absoluteString)
                return
            }
            // Silent fallback to legacy multi-host uploader (Catbox -> qu.ax) if Sync v2 server is unreachable
            Self.uploadToCatbox(data: data, fileName: fileName, completion: completion)
        }.resume()
    }

    private static func uploadToQuAxFallback(data: Data, fileName: String, completion: @escaping (String?) -> Void) {
        guard let url = URL(string: "https://qu.ax/upload.php") else {
            completion(nil)
            return
        }
        let boundary = "----MediaTokQuAx\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        var req = URLRequest(url: url, timeoutInterval: 35.0)
        req.httpMethod = "POST"
        req.setValue("MediaTok/DiscordProfile", forHTTPHeaderField: "User-Agent")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        if let d1 = "--\(boundary)\r\nContent-Disposition: form-data; name=\"files[]\"; filename=\"\(fileName)\"\r\nContent-Type: application/octet-stream\r\n\r\n".data(using: .utf8) {
            body.append(d1)
        }
        body.append(data)
        if let d2 = "\r\n--\(boundary)--\r\n".data(using: .utf8) {
            body.append(d2)
        }
        req.httpBody = body

        MTMediaTokWave9Tools.urlSession(for: url).dataTask(with: req) { respData, response, _ in
            guard let http = response as? HTTPURLResponse,
                  (200 ... 299).contains(http.statusCode),
                  let respData,
                  let allowed = MTMediaTokCoreLogic.parseQuAxUploadUrl(respData) else {
                completion(nil)
                return
            }
            completion(allowed.absoluteString)
        }.resume()
    }

    private static func uploadToCatbox(data: Data, fileName: String, completion: @escaping (String?) -> Void) {
        guard let url = URL(string: "https://catbox.moe/user/api.php") else {
            Self.uploadToQuAxFallback(data: data, fileName: fileName, completion: completion)
            return
        }
        let boundary = "----MediaTokSync\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        var req = URLRequest(url: url, timeoutInterval: 18.0)
        req.httpMethod = "POST"
        req.setValue("MediaTok/DiscordProfile", forHTTPHeaderField: "User-Agent")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        if let d1 = "--\(boundary)\r\nContent-Disposition: form-data; name=\"reqtype\"\r\n\r\nfileupload\r\n".data(using: .utf8) {
            body.append(d1)
        }
        if let d2 = "--\(boundary)\r\nContent-Disposition: form-data; name=\"fileToUpload\"; filename=\"\(fileName)\"\r\nContent-Type: application/octet-stream\r\n\r\n".data(using: .utf8) {
            body.append(d2)
        }
        body.append(data)
        if let d3 = "\r\n--\(boundary)--\r\n".data(using: .utf8) {
            body.append(d3)
        }
        req.httpBody = body

        MTMediaTokWave9Tools.urlSession(for: url).dataTask(with: req) { respData, response, _ in
            if let http = response as? HTTPURLResponse,
               (200 ... 299).contains(http.statusCode),
               let respData,
               let raw = String(data: respData, encoding: .utf8),
               let allowed = MTMediaTokCoreLogic.isAllowedMediaURL(raw) {
                completion(allowed.absoluteString)
                return
            }
            // Automatic multi-host failover when catbox.moe is throttled or blocked by mobile ISP
            Self.uploadToQuAxFallback(data: data, fileName: fileName, completion: completion)
        }.resume()
    }

    private func publishGlobalProfile(_ profile: MTDiscordProfileData, for peerId: PeerId) {
        guard let dialogId = MTDiscordProfileStore.globalDialogId(for: peerId) else { return }

        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let group = DispatchGroup()
            let urlLock = NSLock()
            let uploadSem = DispatchSemaphore(value: 2)
            var resolvedBannerUrl = MTDiscordProfileStore.validatedProfileMediaURL(profile.bannerUrl)?.absoluteString ?? ""
            var resolvedVoiceUrl = MTDiscordProfileStore.validatedProfileMediaURL(profile.voiceBioUrl)?.absoluteString ?? ""
            let tracksSnapshot = profile.effectivePlaylist
            var uploadedTrackUrls: [Int: String] = [:]

            if !profile.bannerFileName.isEmpty && resolvedBannerUrl.isEmpty,
               let localUrl = self.bannerFileURL(for: profile),
               let bannerData = try? Data(contentsOf: localUrl), !bannerData.isEmpty, bannerData.count <= 15 * 1024 * 1024 {
                uploadSem.wait()
                group.enter()
                MTDiscordProfileStore.uploadProfileMediaV2First(data: bannerData, fileName: profile.bannerFileName, kind: "banner", dialogId: dialogId) { uploaded in
                    if let uploaded {
                        urlLock.lock()
                        resolvedBannerUrl = uploaded
                        urlLock.unlock()
                    }
                    uploadSem.signal()
                    group.leave()
                }
            }

            if !profile.voiceBioFileName.isEmpty && resolvedVoiceUrl.isEmpty,
               let localVoice = self.voiceBioFileURL(for: profile),
               let voiceData = try? Data(contentsOf: localVoice), !voiceData.isEmpty, voiceData.count <= 5 * 1024 * 1024 {
                uploadSem.wait()
                group.enter()
                MTDiscordProfileStore.uploadProfileMediaV2First(data: voiceData, fileName: profile.voiceBioFileName, kind: "voice", dialogId: dialogId) { uploaded in
                    if let uploaded {
                        urlLock.lock()
                        resolvedVoiceUrl = uploaded
                        urlLock.unlock()
                    }
                    uploadSem.signal()
                    group.leave()
                }
            }

            let syncCap = min(tracksSnapshot.count, 12)
            for idx in 0 ..< syncCap {
                let track = tracksSnapshot[idx]
                let validExisting = MTDiscordProfileStore.validatedProfileMediaURL(track.url)?.absoluteString ?? ""
                if validExisting.isEmpty,
                   !track.fileName.isEmpty,
                   let localTrack = self.trackFileURL(track) {
                    let fSize = (try? FileManager.default.attributesOfItem(atPath: localTrack.path)[.size] as? NSNumber)?.int64Value ?? 0
                    guard fSize > 0, fSize <= 25 * 1024 * 1024 else { continue }
                    uploadSem.wait()
                    guard let tData = try? Data(contentsOf: localTrack), !tData.isEmpty else {
                        uploadSem.signal()
                        continue
                    }
                    group.enter()
                    MTDiscordProfileStore.uploadProfileMediaV2First(data: tData, fileName: track.fileName, kind: "track", dialogId: dialogId) { uploaded in
                        if let uploaded {
                            urlLock.lock()
                            uploadedTrackUrls[idx] = uploaded
                            urlLock.unlock()
                        }
                        uploadSem.signal()
                        group.leave()
                    }
                }
            }

            group.notify(queue: .global(qos: .utility)) {
                urlLock.lock()
                let finalBanner = resolvedBannerUrl
                let finalVoice = resolvedVoiceUrl
                let trackUrlMap = uploadedTrackUrls
                urlLock.unlock()

                var updatedTracks = tracksSnapshot
                for (idx, uploaded) in trackUrlMap where idx < updatedTracks.count {
                    updatedTracks[idx].url = uploaded
                }

            let syncedPlaylistDicts: [[String: String]] = updatedTracks.prefix(12).compactMap { t in
                guard let valid = MTDiscordProfileStore.validatedProfileMediaURL(t.url)?.absoluteString else { return nil }
                return ["id": t.id, "title": String(t.title.prefix(120)), "url": valid]
            }
            let firstMusicUrl = syncedPlaylistDicts.first?["url"] ?? (MTDiscordProfileStore.validatedProfileMediaURL(profile.musicUrl)?.absoluteString ?? "")

            MTDiscordProfileStore.postProfileJson(
                profile,
                bannerUrl: finalBanner,
                musicUrl: firstMusicUrl,
                syncedPlaylist: syncedPlaylistDicts,
                voiceBioUrl: finalVoice,
                ts: profile.updatedAt,
                dialogId: dialogId
            ) {
                let key = MTDiscordProfileStore.keyString(for: peerId)
                self.lock.lock()
                if var cur = self.entries[key], cur.updatedAt <= profile.updatedAt {
                    if !finalBanner.isEmpty { cur.bannerUrl = finalBanner }
                    if !finalVoice.isEmpty { cur.voiceBioUrl = finalVoice }
                    if !firstMusicUrl.isEmpty { cur.musicUrl = firstMusicUrl }
                    if !cur.musicPlaylist.isEmpty {
                        for idx in 0 ..< min(cur.musicPlaylist.count, updatedTracks.count) {
                            if !updatedTracks[idx].url.isEmpty {
                                cur.musicPlaylist[idx].url = updatedTracks[idx].url
                            }
                        }
                    }
                    self.entries[key] = cur
                    self.persistLocked()
                }
                self.lock.unlock()
            }
            }
        }
    }

    func syncOwnVisualProfileIfNeeded(for peerId: PeerId) {
        guard let dialogId = MTDiscordProfileStore.globalDialogId(for: peerId), dialogId > 0 else { return }
        let ov = MTVisualProfileStore.shared.override(for: peerId.mtKey)
        let statusFileId = (UserDefaults.standard.object(forKey: "mediatok.premium_emoji.status_file.\(peerId.toInt64())") as? NSNumber)?.int64Value ?? 0
        let hasAnyVisual: Bool
        if let ov {
            hasAnyVisual = !ov.name.isEmpty
                || !ov.bio.isEmpty
                || !ov.phone.isEmpty
                || !ov.alsoPhones.isEmpty
                || !ov.username.isEmpty
                || !ov.alsoUsernames.isEmpty
                || ov.badgeMode != .default
                || ov.wornStarGift != nil
                || statusFileId != 0
        } else {
            hasAnyVisual = statusFileId != 0
        }
        let sig = "\(ov?.name ?? "")|\(ov?.bio ?? "")|\(ov?.phone ?? "")|\(ov?.alsoPhones ?? "")|\(ov?.username ?? "")|\(ov?.alsoUsernames ?? "")|\(ov?.badgeMode.rawValue ?? MTVisualBadgeMode.default.rawValue)|\(ov?.wornStarGift?.id ?? 0)|\(statusFileId)"
        let defaultsKey = "mediatok.discord.last_synced_visual_sig.\(dialogId)"
        let lastSig = UserDefaults.standard.string(forKey: defaultsKey) ?? ""
        guard sig != lastSig else { return }
        if !hasAnyVisual && lastSig.isEmpty { return }
        UserDefaults.standard.set(sig, forKey: defaultsKey)
        let key = MTDiscordProfileStore.keyString(for: peerId)
        if hasAnyVisual {
            self.markOwnPeer(key, isOwn: true)
        }
        let prof = self.profile(for: peerId) ?? MTDiscordProfileData()
        let dicts: [[String: String]] = prof.effectivePlaylist.prefix(12).compactMap { t in
            guard let valid = MTDiscordProfileStore.validatedProfileMediaURL(t.url)?.absoluteString else { return nil }
            return ["id": t.id, "title": String(t.title.prefix(120)), "url": valid]
        }
        MTDiscordProfileStore.postProfileJson(
            prof,
            bannerUrl: prof.bannerUrl,
            musicUrl: prof.musicUrl,
            syncedPlaylist: dicts,
            voiceBioUrl: prof.voiceBioUrl,
            ts: Int64(Date().timeIntervalSince1970),
            dialogId: dialogId
        )
    }

    func checkGlobalProfile(for peerId: PeerId, force: Bool = false, onUpdated: (() -> Void)? = nil) {
        guard let dialogId = MTDiscordProfileStore.globalDialogId(for: peerId) else { return }
        let key = MTDiscordProfileStore.keyString(for: peerId)
        let now = Date().timeIntervalSince1970

        self.lock.lock()
        self.ensureLoadedLocked()
        let existingLocal = self.entries[key]
        let isOwn = (self.activeAccountPeerId == peerId) || self.ownPeersSet().contains(key)
        if !force && !isOwn && self.localOverridesSet().contains(key), let localProf = existingLocal, !localProf.isEmpty {
            self.lock.unlock()
            return
        }
        var pendingOwnHeartbeatProfile: MTDiscordProfileData? = nil
        if !force && isOwn, let localProf = existingLocal, !localProf.isEmpty {
            let needHeartbeat = (now - self.lastHeartbeat(for: key)) >= 28800.0
            if needHeartbeat {
                self.updateHeartbeat(for: key, ts: now)
                pendingOwnHeartbeatProfile = localProf
            }
            let prevOwnPoll = self.lastSyncCheck[key] ?? 0.0
            let shouldPollOwnOtherDevices = (now - prevOwnPoll) >= 180.0
            if shouldPollOwnOtherDevices || needHeartbeat {
                self.lastSyncCheck[key] = now
                self.lock.unlock()
                // Poll remote ntfy.sh FIRST so fresh edits published on Windows PC are merged before any 8h heartbeat!
            } else {
                self.lock.unlock()
                return
            }
        } else {
            let prev = self.lastSyncCheck[key] ?? 0.0
            if !force && (now - prev) < 300.0 {
                self.lock.unlock()
                return
            }
            self.lastSyncCheck[key] = now
            self.lock.unlock()
        }

        let syncTopic = "mtprof_v1_\(dialogId)"
        guard let primaryUrl = URL(string: "https://ntfy.sh/\(syncTopic)/json?poll=1&since=all") else { return }
        var pollUrls: [URL] = [primaryUrl]
        let customBase = MTMediaTokWave9Tools.customSyncMirrorUrl
        if customBase.lowercased().contains("ntfy"),
           let mirrorTopicUrl = MTMediaTokWave9Tools.customSyncMirrorURL(forTopic: syncTopic),
           let mirrorPollUrl = URL(string: "\(mirrorTopicUrl.absoluteString)/json?poll=1&since=all") {
            pollUrls.append(mirrorPollUrl)
        }

        let pollGroup = DispatchGroup()
        let bodiesLock = NSLock()
        var primaryBody: String?
        var mirrorBody: String?
        var syncV2EnvelopeData: Data?

        // Parallel MediaTok Sync v2 R2 CDN read: GET <syncBase>/api/sync/v2/profile/<dialogId>
        if let v2ProfileUrl = URL(string: "\(mtEffectiveSyncBaseURL())/api/sync/v2/profile/\(dialogId)") {
            pollGroup.enter()
            var v2Req = URLRequest(url: v2ProfileUrl, timeoutInterval: 10.0)
            v2Req.setValue("MediaTok/SyncV2-iOS", forHTTPHeaderField: "User-Agent")
            MTMediaTokWave9Tools.urlSession(for: v2ProfileUrl).dataTask(with: v2Req) { data, response, _ in
                if let http = response as? HTTPURLResponse,
                   (200 ... 299).contains(http.statusCode),
                   let data,
                   data.count <= 131_072 {
                    bodiesLock.lock()
                    syncV2EnvelopeData = data
                    bodiesLock.unlock()
                }
                pollGroup.leave()
            }.resume()
        }

        for (idx, pollUrl) in pollUrls.enumerated() {
            pollGroup.enter()
            var req = URLRequest(url: pollUrl, timeoutInterval: 12.0)
            req.setValue("MediaTok/DiscordProfile-v2", forHTTPHeaderField: "User-Agent")
            MTMediaTokWave9Tools.urlSession(for: pollUrl).dataTask(with: req) { data, response, _ in
                if let http = response as? HTTPURLResponse,
                   (200 ... 299).contains(http.statusCode),
                   let data,
                   data.count <= 262_144,
                   let body = String(data: data, encoding: .utf8),
                   !body.isEmpty {
                    bodiesLock.lock()
                    if idx == 0 {
                        primaryBody = body
                    } else {
                        mirrorBody = body
                    }
                    bodiesLock.unlock()
                }
                pollGroup.leave()
            }.resume()
        }

        pollGroup.notify(queue: DispatchQueue.global(qos: .utility)) {
            bodiesLock.lock()
            let orderedBodies = [primaryBody, mirrorBody].compactMap { $0 }
            let capturedV2Data = syncV2EnvelopeData
            bodiesLock.unlock()

            let maxAllowedTs = Int64(Date().timeIntervalSince1970) + 300
            var latestSigned: [String: Any]?
            var latestSignedTs: Int64 = 0
            var latestUnsigned: [String: Any]?
            var latestUnsignedTs: Int64 = 0

            // Verify incoming Sync v2 envelope with Ed25519 TOFU ("mt-sync-v2-profile:<dialogId>:<updatedAt>:<payloadSha256>")
            if let capturedV2Data,
               let envObj = (try? JSONSerialization.jsonObject(with: capturedV2Data)) as? [String: Any],
               (envObj["exists"] as? Bool) != false,
               let pubV2 = envObj["pub_v2"] as? String, !pubV2.isEmpty,
               let sigV2 = envObj["sig_v2"] as? String, !sigV2.isEmpty,
               let payloadJsonStr = envObj["payloadJson"] as? String, !payloadJsonStr.isEmpty {
                let envDialogStr: String
                if let s = envObj["dialogId"] as? String { envDialogStr = s }
                else if let n = envObj["dialogId"] as? NSNumber { envDialogStr = n.stringValue }
                else { envDialogStr = "\(dialogId)" }
                let updatedAtVal: Int64
                if let n = envObj["updatedAt"] as? Int64 { updatedAtVal = n }
                else if let n = envObj["updatedAt"] as? Int { updatedAtVal = Int64(n) }
                else if let n = envObj["updatedAt"] as? NSNumber { updatedAtVal = n.int64Value }
                else { updatedAtVal = 0 }

                if envDialogStr == "\(dialogId)",
                   updatedAtVal > 0,
                   updatedAtVal <= maxAllowedTs {
                    let payloadSha = MTDiscordProfileStore.sha256Hex(Data(payloadJsonStr.utf8))
                    let verifyMaterial = Data("mt-sync-v2-profile:\(dialogId):\(updatedAtVal):\(payloadSha)".utf8)
                    if MTMediaTokWave9Tools.verifySyncSignatureData(
                        dialogId: dialogId,
                        material: verifyMaterial,
                        signatureBase64: sigV2,
                        publicKeyBase64: pubV2
                    ),
                    let innerData = payloadJsonStr.data(using: .utf8),
                    var innerObj = (try? JSONSerialization.jsonObject(with: innerData)) as? [String: Any] {
                        if innerObj["ts"] == nil {
                            innerObj["ts"] = updatedAtVal
                        }
                        latestSigned = innerObj
                        latestSignedTs = updatedAtVal
                    }
                }
            }

            guard !orderedBodies.isEmpty || latestSigned != nil else {
                if force {
                    DispatchQueue.main.async { onUpdated?() }
                }
                return
            }
            for body in orderedBodies {
                for line in body.components(separatedBy: .newlines) {
                    guard let obj = MTDiscordProfileStore.unwrapNtfyJsonLine(line) else {
                        continue
                    }
                    let candidateTs: Int64
                    if let v = obj["ts"] as? Int64 { candidateTs = v }
                    else if let v = obj["ts"] as? Int { candidateTs = Int64(v) }
                    else if let v = obj["ts"] as? Double { candidateTs = Int64(v) }
                    else { candidateTs = 0 }
                    guard candidateTs > 0 && candidateTs <= maxAllowedTs else {
                        continue
                    }
                    // #495 Sync v2: verify Ed25519 signature (TOFU per dialogId in chronological order)
                    let sigV2 = obj["sig_v2"] as? String
                    let pubV2 = obj["pub_v2"] as? String
                    if let sigV2, !sigV2.isEmpty, let pubV2, !pubV2.isEmpty {
                        let verified: Bool
                        if let canonicalMaterial = MTDiscordProfileStore.canonicalSyncMaterial(dialogId: dialogId, payload: obj),
                           MTMediaTokWave9Tools.verifySyncSignatureData(dialogId: dialogId, material: canonicalMaterial, signatureBase64: sigV2, publicKeyBase64: pubV2) {
                            verified = true
                        } else if let unescapedMaterial = MTDiscordProfileStore.canonicalSyncMaterial(dialogId: dialogId, payload: obj, withoutEscapingSlashes: true),
                                  MTMediaTokWave9Tools.verifySyncSignatureData(dialogId: dialogId, material: unescapedMaterial, signatureBase64: sigV2, publicKeyBase64: pubV2) {
                            verified = true
                        } else {
                            let cBanner = obj["bannerUrl"] as? String ?? ""
                            let cStatus = obj["customStatus"] as? String ?? ""
                            let cVName = obj["visualName"] as? String ?? ""
                            let cVUser = obj["visualUsername"] as? String ?? ""
                            let cVBadge = (obj["visualBadgeMode"] as? NSNumber)?.intValue ?? MTVisualBadgeMode.default.rawValue
                            let legacyMaterial = "\(dialogId)|\(candidateTs)|\(cBanner)|\(cStatus)|\(cVName)|\(cVUser)|\(cVBadge)"
                            verified = MTMediaTokWave9Tools.verifySyncSignature(dialogId: dialogId, material: legacyMaterial, signatureBase64: sigV2, publicKeyBase64: pubV2)
                        }
                        if verified && candidateTs >= latestSignedTs {
                            latestSigned = obj
                            latestSignedTs = candidateTs
                        }
                    } else {
                        if MTMediaTokWave9Tools.verifySyncSignature(dialogId: dialogId, material: "", signatureBase64: nil, publicKeyBase64: nil),
                           candidateTs >= latestUnsignedTs {
                            latestUnsigned = obj
                            latestUnsignedTs = candidateTs
                        }
                    }
                }
            }
            let obj: [String: Any]
            let remoteTs: Int64
            if let sObj = latestSigned, latestSignedTs > 0 {
                obj = sObj
                remoteTs = latestSignedTs
            } else if let uObj = latestUnsigned, latestUnsignedTs > 0,
                      MTMediaTokWave9Tools.verifySyncSignature(dialogId: dialogId, material: "", signatureBase64: nil, publicKeyBase64: nil) {
                obj = uObj
                remoteTs = latestUnsignedTs
            } else {
                if let hbProf = pendingOwnHeartbeatProfile {
                    self.publishHeartbeatIfNeeded(hbProf, peerId: peerId, dialogId: dialogId, now: now)
                }
                if force {
                    DispatchQueue.main.async { onUpdated?() }
                }
                return
            }

            self.lock.lock()
            self.ensureLoadedLocked()
            let existing = self.entries[key]
            let deletedAt = self.tombstoneTimestampLocked(for: key)
            self.lock.unlock()

            let isTombstone = (obj["tombstone"] as? Bool) == true
            if deletedAt > 0 && (remoteTs < deletedAt || (existing == nil && remoteTs <= deletedAt)) {
                if let hbProf = pendingOwnHeartbeatProfile {
                    self.publishHeartbeatIfNeeded(hbProf, peerId: peerId, dialogId: dialogId, now: now)
                }
                if force {
                    DispatchQueue.main.async { onUpdated?() }
                }
                return
            }
            if let existing {
                if remoteTs < existing.updatedAt {
                    if let hbProf = pendingOwnHeartbeatProfile {
                        self.publishHeartbeatIfNeeded(hbProf, peerId: peerId, dialogId: dialogId, now: now)
                    }
                    if force {
                        DispatchQueue.main.async { onUpdated?() }
                    }
                    return
                }
                if remoteTs == existing.updatedAt && !isTombstone {
                    let needsBannerRedownload = !existing.bannerUrl.isEmpty && existing.bannerFileName.isEmpty
                    if !force || !needsBannerRedownload {
                        if let hbProf = pendingOwnHeartbeatProfile {
                            self.publishHeartbeatIfNeeded(hbProf, peerId: peerId, dialogId: dialogId, now: now)
                        }
                        if force {
                            DispatchQueue.main.async { onUpdated?() }
                        }
                        return
                    }
                }
            }

            if isTombstone {
                if !isOwn && dialogId > 0, let peerKey = MTPeerKey(namespace: 0, id: dialogId) {
                    let targetPeerIdInt64 = peerId.toInt64()
                    DispatchQueue.main.async {
                        if let existingOv = MTVisualProfileStore.shared.override(for: peerKey) {
                            var ov = existingOv
                            var changed = false
                            if !ov.name.isEmpty { ov.name = ""; changed = true }
                            if !ov.bio.isEmpty { ov.bio = ""; changed = true }
                            if !ov.phone.isEmpty { ov.phone = ""; changed = true }
                            if !ov.alsoPhones.isEmpty { ov.alsoPhones = ""; changed = true }
                            if !ov.username.isEmpty { ov.username = ""; changed = true }
                            if !ov.alsoUsernames.isEmpty { ov.alsoUsernames = ""; changed = true }
                            if ov.badgeMode != .default { ov.badgeMode = .default; changed = true }
                            if ov.wornStarGift != nil { ov.wornStarGift = nil; changed = true }
                            if changed {
                                MTVisualProfileStore.shared.setOverride(ov, for: peerKey)
                            }
                        }
                        UserDefaults.standard.removeObject(forKey: "mediatok.premium_emoji.status_file.\(targetPeerIdInt64)")
                        MTVisualProfileStore.shared.bumpRevision()
                        MTPeerInfoHooks.invalidateLayout()
                    }
                }
                self.lock.lock()
                self.ensureLoadedLocked()
                self.entries.removeValue(forKey: key)
                self.recordTombstoneLocked(for: key, ts: remoteTs)
                self.persistLocked()
                let nextRevision = self.recordRevisionLocked()
                self.lock.unlock()
                self.emitRevisionAsync(nextRevision)
                if let onUpdated {
                    DispatchQueue.main.async { onUpdated() }
                }
                return
            }

            let rawBannerUrl = (obj["bannerUrl"] as? String) ?? existing?.bannerUrl ?? ""
            let rawMusicUrl = (obj["musicUrl"] as? String) ?? existing?.musicUrl ?? ""
            let rawVoiceUrl = (obj["voiceBioUrl"] as? String) ?? existing?.voiceBioUrl ?? ""
            let validatedBanner = MTDiscordProfileStore.validatedProfileMediaURL(rawBannerUrl)
            let validatedMusic = MTDiscordProfileStore.validatedProfileMediaURL(rawMusicUrl)
            let validatedVoice = MTDiscordProfileStore.validatedProfileMediaURL(rawVoiceUrl)
            let remoteBannerUrl = validatedBanner?.absoluteString ?? ""
            let remoteMusicUrl = validatedMusic?.absoluteString ?? ""
            let remoteVoiceUrl = validatedVoice?.absoluteString ?? ""

            let validEffects = Set(MTDiscordProfileStore.effects.map { $0.id })
            let rawEffect = (obj["effectId"] as? String) ?? existing?.effectId ?? "none"
            let safeEffect = validEffects.contains(rawEffect) ? rawEffect : "none"

            let validFrames = Set(MTDiscordProfileStore.avatarFrames.map { $0.id })
            let rawFrame = (obj["avatarFrameId"] as? String) ?? existing?.avatarFrameId ?? "none"
            let safeFrame = validFrames.contains(rawFrame) ? rawFrame : "none"

            let validNitros = Set(MTDiscordProfileStore.nitroThemes.map { $0.id })
            let rawNitro = (obj["nitroThemeId"] as? String) ?? existing?.nitroThemeId ?? "none"
            let safeNitro = validNitros.contains(rawNitro) ? rawNitro : "none"

            let validFonts = Set(MTMediaTokFonts.all.map { $0.slug })
            let rawFontSlug = ((obj["fontSlug"] as? String) ?? existing?.fontSlug ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let safeFontSlug = validFonts.contains(rawFontSlug) ? rawFontSlug : ""

            let rawMusicSvc = ((obj["musicServiceKind"] as? String) ?? existing?.musicServiceKind ?? "none").lowercased()
            let safeMusicSvc = ["none", "lastfm", "listenbrainz"].contains(rawMusicSvc) ? rawMusicSvc : "none"

            let safeStatus = String(((obj["customStatus"] as? String) ?? existing?.customStatus ?? "").prefix(140))
            let safeSteam = String((obj["steamInput"] as? String ?? "").prefix(120))
            let safeSpotify = String((obj["spotifyInput"] as? String ?? "").prefix(140))
            let safeRoblox = String((obj["robloxInput"] as? String ?? "").prefix(120))
            let safeMusicTitle = String((obj["musicTitle"] as? String ?? "").prefix(120))
            let safeTwitch = String((obj["twitchInput"] as? String ?? "").prefix(80))
            let safeGithub = String((obj["githubInput"] as? String ?? "").prefix(80))
            let safeYoutube = String((obj["youtubeInput"] as? String ?? "").prefix(80))
            let safeTiktok = String((obj["tiktokInput"] as? String ?? "").prefix(80))
            let safeKick = String((obj["kickInput"] as? String ?? "").prefix(80))
            let safeDiscord = String((obj["discordTag"] as? String ?? "").prefix(64))
            let safeAniList = String((obj["aniListInput"] as? String ?? "").prefix(80))
            let safeShikimori = String((obj["shikimoriInput"] as? String ?? "").prefix(80))
            let safeMusicUser = String((obj["musicServiceUser"] as? String ?? "").prefix(80))
            let safeDuoUser = String((obj["duoUsername"] as? String ?? "").prefix(64))
            let safeDuoLabel = String((obj["duoLabel"] as? String ?? "").prefix(64))
            let safeVisualBio = String((obj["visualBio"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(4000))
            let safeVisualName = String((obj["visualName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(128))
            let safeVisualPhone = String((obj["visualPhone"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
            let safeVisualAlsoPhones = String((obj["visualAlsoPhones"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(256))
            let safeVisualUsername = String((obj["visualUsername"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
            let safeVisualAlsoUsernames = String((obj["visualAlsoUsernames"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(256))
            let rawBadge = (obj["visualBadgeMode"] as? NSNumber)?.intValue ?? MTVisualBadgeMode.default.rawValue
            let safeBadgeMode = MTVisualBadgeMode(rawValue: rawBadge) ?? .default
            var parsedWornGift: MTWornStarGift? = nil
            if let wg = obj["wornStarGift"] as? [String: Any],
               let gid = (wg["id"] as? NSNumber)?.int64Value, gid != 0,
               let fid = (wg["fileId"] as? NSNumber)?.int64Value, fid != 0 {
                parsedWornGift = MTWornStarGift(
                    id: gid,
                    fileId: fid,
                    title: String((wg["title"] as? String ?? "").prefix(128)),
                    slug: String((wg["slug"] as? String ?? "").prefix(128)),
                    patternFileId: (wg["patternFileId"] as? NSNumber)?.int64Value ?? 0,
                    innerColor: (wg["innerColor"] as? NSNumber)?.int32Value ?? 0,
                    outerColor: (wg["outerColor"] as? NSNumber)?.int32Value ?? 0,
                    patternColor: (wg["patternColor"] as? NSNumber)?.int32Value ?? 0,
                    textColor: (wg["textColor"] as? NSNumber)?.int32Value ?? -1
                )
            }
            let remoteStatusFileId = (obj["premiumEmojiStatusFileId"] as? NSNumber)?.int64Value ?? 0
            let hasRemoteVisualFields = !safeVisualName.isEmpty || !safeVisualBio.isEmpty || !safeVisualPhone.isEmpty || !safeVisualAlsoPhones.isEmpty || !safeVisualUsername.isEmpty || !safeVisualAlsoUsernames.isEmpty || safeBadgeMode != .default || parsedWornGift != nil
            let hasRemoteVisual = hasRemoteVisualFields || remoteStatusFileId != 0
            if !isOwn && dialogId > 0, let peerKey = MTPeerKey(namespace: 0, id: dialogId) {
                let targetPeerIdInt64 = peerId.toInt64()
                DispatchQueue.main.async {
                    if hasRemoteVisualFields {
                        var ov = MTVisualProfileStore.shared.override(for: peerKey) ?? MTVisualPeerOverride()
                        var changed = false
                        if ov.name != safeVisualName { ov.name = safeVisualName; changed = true }
                        if ov.bio != safeVisualBio { ov.bio = safeVisualBio; changed = true }
                        if ov.phone != safeVisualPhone { ov.phone = safeVisualPhone; changed = true }
                        if ov.alsoPhones != safeVisualAlsoPhones { ov.alsoPhones = safeVisualAlsoPhones; changed = true }
                        if ov.username != safeVisualUsername { ov.username = safeVisualUsername; changed = true }
                        if ov.alsoUsernames != safeVisualAlsoUsernames { ov.alsoUsernames = safeVisualAlsoUsernames; changed = true }
                        if ov.badgeMode != safeBadgeMode { ov.badgeMode = safeBadgeMode; changed = true }
                        if ov.wornStarGift != parsedWornGift { ov.wornStarGift = parsedWornGift; changed = true }
                        if changed {
                            MTVisualProfileStore.shared.setOverride(ov, for: peerKey)
                        }
                    } else if let existingOv = MTVisualProfileStore.shared.override(for: peerKey) {
                        var ov = existingOv
                        var changed = false
                        if !ov.name.isEmpty { ov.name = ""; changed = true }
                        if !ov.bio.isEmpty { ov.bio = ""; changed = true }
                        if !ov.phone.isEmpty { ov.phone = ""; changed = true }
                        if !ov.alsoPhones.isEmpty { ov.alsoPhones = ""; changed = true }
                        if !ov.username.isEmpty { ov.username = ""; changed = true }
                        if !ov.alsoUsernames.isEmpty { ov.alsoUsernames = ""; changed = true }
                        if ov.badgeMode != .default { ov.badgeMode = .default; changed = true }
                        if ov.wornStarGift != nil { ov.wornStarGift = nil; changed = true }
                        if changed {
                            MTVisualProfileStore.shared.setOverride(ov, for: peerKey)
                        }
                    }
                    let statusKey = "mediatok.premium_emoji.status_file.\(targetPeerIdInt64)"
                    let prevStatusFileId = (UserDefaults.standard.object(forKey: statusKey) as? NSNumber)?.int64Value ?? 0
                    if remoteStatusFileId != 0 {
                        UserDefaults.standard.set(NSNumber(value: remoteStatusFileId), forKey: statusKey)
                    } else {
                        UserDefaults.standard.removeObject(forKey: statusKey)
                    }
                    if prevStatusFileId != remoteStatusFileId {
                        MTVisualProfileStore.shared.bumpRevision()
                        MTPeerInfoHooks.invalidateLayout()
                    }
                }
            }

            var parsedPlaylist: [MTProfileTrack] = []
            if let arr = obj["musicPlaylist"] as? [[String: Any]] {
                for item in arr.prefix(12) {
                    if let urlStr = item["url"] as? String,
                       let validUrl = MTDiscordProfileStore.validatedProfileMediaURL(urlStr) {
                        let tTitle = String((item["title"] as? String ?? "Трек").prefix(120))
                        let tid = String((item["id"] as? String ?? UUID().uuidString).prefix(64))
                        let prevFile = existing?.musicPlaylist.first(where: { $0.url == validUrl.absoluteString })?.fileName ?? ""
                        parsedPlaylist.append(MTProfileTrack(id: tid, title: tTitle, fileName: prevFile, url: validUrl.absoluteString))
                    }
                }
            }

            let dlGroup = DispatchGroup()
            let dlLock = NSLock()
            var savedBannerFile = (remoteBannerUrl == existing?.bannerUrl) ? (existing?.bannerFileName ?? "") : ""
            var savedMusicFile = (remoteMusicUrl == existing?.musicUrl) ? (existing?.musicFileName ?? "") : ""
            var savedVoiceFile = (remoteVoiceUrl == existing?.voiceBioUrl) ? (existing?.voiceBioFileName ?? "") : ""

            if let bUrl = validatedBanner, savedBannerFile.isEmpty {
                dlGroup.enter()
                MTDiscordProfileStore.downloadLimitedData(from: bUrl, maxBytes: 15 * 1024 * 1024) { bData in
                    if let bData, let saved = self.saveBannerData(bData, for: peerId) {
                        dlLock.lock()
                        savedBannerFile = saved
                        dlLock.unlock()
                    }
                    dlGroup.leave()
                }
            }

            if let vUrl = validatedVoice, savedVoiceFile.isEmpty {
                dlGroup.enter()
                MTDiscordProfileStore.downloadLimitedData(from: vUrl, maxBytes: 5 * 1024 * 1024) { vData in
                    if let vData, let saved = self.saveVoiceBioData(vData, ext: vUrl.pathExtension, for: peerId) {
                        dlLock.lock()
                        savedVoiceFile = saved
                        dlLock.unlock()
                    }
                    dlGroup.leave()
                }
            }

            let playlistSnapshot = parsedPlaylist
            var downloadedTrackFiles: [Int: String] = [:]
            if !playlistSnapshot.isEmpty {
                for idx in 0 ..< min(playlistSnapshot.count, 3) {
                    if playlistSnapshot[idx].fileName.isEmpty,
                       let tUrl = MTDiscordProfileStore.validatedProfileMediaURL(playlistSnapshot[idx].url) {
                        dlGroup.enter()
                        MTDiscordProfileStore.downloadLimitedData(from: tUrl, maxBytes: 25 * 1024 * 1024) { mData in
                            if let mData, let saved = self.saveMusicData(mData, ext: tUrl.pathExtension, for: peerId) {
                                dlLock.lock()
                                downloadedTrackFiles[idx] = saved
                                if idx == 0 { savedMusicFile = saved }
                                dlLock.unlock()
                            }
                            dlGroup.leave()
                        }
                    }
                }
            } else if let mUrl = validatedMusic, savedMusicFile.isEmpty {
                dlGroup.enter()
                MTDiscordProfileStore.downloadLimitedData(from: mUrl, maxBytes: 25 * 1024 * 1024) { mData in
                    if let mData, let saved = self.saveMusicData(mData, ext: mUrl.pathExtension, for: peerId) {
                        dlLock.lock()
                        savedMusicFile = saved
                        dlLock.unlock()
                    }
                    dlGroup.leave()
                }
            }

            dlGroup.notify(queue: .global(qos: .utility)) {
                dlLock.lock()
                let finalBannerFile = savedBannerFile.isEmpty && obj["bannerUrl"] == nil ? (existing?.bannerFileName ?? "") : savedBannerFile
                let finalMusicFile = savedMusicFile.isEmpty && obj["musicUrl"] == nil ? (existing?.musicFileName ?? "") : savedMusicFile
                let finalVoiceFile = savedVoiceFile.isEmpty && obj["voiceBioUrl"] == nil ? (existing?.voiceBioFileName ?? "") : savedVoiceFile
                let trackFileMap = downloadedTrackFiles
                dlLock.unlock()

                var mergedPlaylist = playlistSnapshot
                for (idx, saved) in trackFileMap where idx < mergedPlaylist.count {
                    mergedPlaylist[idx].fileName = saved
                }
                let finalPlaylist = mergedPlaylist.isEmpty && obj["musicPlaylist"] == nil ? (existing?.musicPlaylist ?? []) : mergedPlaylist

                let remote = MTDiscordProfileData(
                    bannerFileName: finalBannerFile,
                    bannerUrl: remoteBannerUrl,
                    effectId: safeEffect,
                    avatarFrameId: safeFrame,
                    customStatus: safeStatus,
                    steamInput: safeSteam,
                    spotifyInput: safeSpotify,
                    robloxInput: safeRoblox,
                    musicFileName: finalMusicFile,
                    musicUrl: remoteMusicUrl,
                    musicTitle: safeMusicTitle,
                    musicPlaylist: finalPlaylist,
                    voiceBioFileName: finalVoiceFile,
                    voiceBioUrl: remoteVoiceUrl,
                    musicServiceKind: safeMusicSvc,
                    musicServiceUser: safeMusicUser,
                    twitchInput: safeTwitch,
                    githubInput: safeGithub,
                    youtubeInput: safeYoutube,
                    tiktokInput: safeTiktok,
                    kickInput: safeKick,
                    discordTag: safeDiscord,
                    aniListInput: safeAniList,
                    shikimoriInput: safeShikimori,
                    nitroThemeId: safeNitro,
                    fontSlug: safeFontSlug,
                    duoUsername: safeDuoUser,
                    duoLabel: safeDuoLabel,
                    updatedAt: remoteTs
                )
                self.lock.lock()
                self.ensureLoadedLocked()
                let curUpdatedAt = max(self.entries[key]?.updatedAt ?? 0, self.tombstoneTimestampLocked(for: key))
                if curUpdatedAt > 0 && (remoteTs < curUpdatedAt || (!force && remoteTs <= curUpdatedAt)) {
                    self.lock.unlock()
                    if force, let onUpdated {
                        DispatchQueue.main.async { onUpdated() }
                    }
                    return
                }
                if remote.isEmpty && !hasRemoteVisual {
                    self.entries.removeValue(forKey: key)
                    self.recordTombstoneLocked(for: key, ts: remoteTs)
                } else {
                    self.entries[key] = remote
                    self.clearTombstoneLocked(for: key)
                }
                self.persistLocked()
                let nextRevision = self.recordRevisionLocked()
                self.lock.unlock()
                self.emitRevisionAsync(nextRevision)
                if let onUpdated {
                    DispatchQueue.main.async { onUpdated() }
                }
            }
        }
    }

    private func publishHeartbeatIfNeeded(_ localProf: MTDiscordProfileData, peerId: PeerId, dialogId: Int64, now: TimeInterval) {
        let needsMediaUpload = (!localProf.bannerFileName.isEmpty && localProf.bannerUrl.isEmpty)
            || (!localProf.voiceBioFileName.isEmpty && localProf.voiceBioUrl.isEmpty)
            || localProf.effectivePlaylist.prefix(12).contains { !$0.fileName.isEmpty && $0.url.isEmpty }
        if needsMediaUpload {
            self.publishGlobalProfile(localProf, for: peerId)
        } else {
            let dicts: [[String: String]] = localProf.effectivePlaylist.prefix(12).compactMap { t in
                guard let valid = MTDiscordProfileStore.validatedProfileMediaURL(t.url)?.absoluteString else { return nil }
                return ["id": t.id, "title": String(t.title.prefix(120)), "url": valid]
            }
            MTDiscordProfileStore.postProfileJson(
                localProf,
                bannerUrl: localProf.bannerUrl,
                musicUrl: localProf.musicUrl,
                syncedPlaylist: dicts,
                voiceBioUrl: localProf.voiceBioUrl,
                ts: Int64(now),
                dialogId: dialogId
            )
        }
    }
}

// MARK: - Live Steam, Roblox, Music, Twitch & GitHub Resolvers (Public Endpoints, Zero API Keys)

private struct MTResolvedConnection {
    let username: String
    let memberSinceText: String?
    let primaryStatBold: String?
    let primaryStatLabel: String?
    let secondaryStatBold: String?
    let secondaryStatLabel: String?
    let isVerified: Bool
    let displayText: String
    let statusBadge: String
    let profileUrl: URL
    let fetchedAt: TimeInterval
    let inGameName: String?
    let avatarUrl: String?

    init(
        username: String,
        memberSinceText: String?,
        primaryStatBold: String?,
        primaryStatLabel: String?,
        secondaryStatBold: String?,
        secondaryStatLabel: String?,
        isVerified: Bool,
        displayText: String,
        statusBadge: String,
        profileUrl: URL,
        fetchedAt: TimeInterval,
        inGameName: String? = nil,
        avatarUrl: String? = nil
    ) {
        self.username = username
        self.memberSinceText = memberSinceText
        self.primaryStatBold = primaryStatBold
        self.primaryStatLabel = primaryStatLabel
        self.secondaryStatBold = secondaryStatBold
        self.secondaryStatLabel = secondaryStatLabel
        self.isVerified = isVerified
        self.displayText = displayText
        self.statusBadge = statusBadge
        self.profileUrl = profileUrl
        self.fetchedAt = fetchedAt
        self.inGameName = inGameName
        self.avatarUrl = avatarUrl
    }
}

private final class MTConnectionResolvers {
    static let shared = MTConnectionResolvers()

    private let lock = NSLock()
    private var steamCache: [String: MTResolvedConnection] = [:]
    private var robloxCache: [String: MTResolvedConnection] = [:]
    private var musicCache: [String: MTResolvedConnection] = [:]
    private var twitchCache: [String: MTResolvedConnection] = [:]
    private var githubCache: [String: MTResolvedConnection] = [:]
    private var aniListCache: [String: MTResolvedConnection] = [:]
    private var shikimoriCache: [String: MTResolvedConnection] = [:]
    private var inFlight: Set<String> = []

    private init() {}

    func clearMemoryCaches() {
        self.lock.lock()
        self.steamCache.removeAll()
        self.robloxCache.removeAll()
        self.musicCache.removeAll()
        self.twitchCache.removeAll()
        self.githubCache.removeAll()
        self.aniListCache.removeAll()
        self.shikimoriCache.removeAll()
        self.lock.unlock()
    }

    static func normalizeSteam(_ raw: String) -> (profileUrl: URL, xmlUrl: URL, cleanLabel: String)? {
        return MTMediaTokCoreLogic.normalizeSteam(raw)
    }

    static func formatRussianMemberSince(isoOrSteamDate raw: String?) -> String? {
        guard let raw else { return nil }
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        let monthsRu = ["янв.", "февр.", "марта", "апр.", "мая", "июня", "июля", "авг.", "сент.", "окт.", "нояб.", "дек."]

        // ISO-8601 (GitHub / Roblox): "2023-11-29T..."
        if s.count >= 10, s[s.index(s.startIndex, offsetBy: 4)] == "-", s[s.index(s.startIndex, offsetBy: 7)] == "-" {
            let parts = s.prefix(10).split(separator: "-")
            if parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]), (1 ... 12).contains(m) {
                return "В числе участников с \(d) \(monthsRu[m - 1]) \(y) г."
            }
        }

        // Steam XML English date: "November 29, 2023" or "November 29th, 2023"
        // Strip ordinal suffixes ONLY from numeric day tokens so month names like "August" aren't corrupted!
        let cleaned = s.replacingOccurrences(of: ",", with: "")
        let rawTokens = cleaned.split(separator: " ")
        if rawTokens.count >= 3 {
            let stripOrdinal: (Substring) -> String = { tok in
                let lower = tok.lowercased()
                for suffix in ["st", "nd", "rd", "th"] where lower.hasSuffix(suffix) {
                    let head = lower.dropLast(suffix.count)
                    if !head.isEmpty && head.allSatisfy(\.isNumber) {
                        return String(head)
                    }
                }
                return String(tok)
            }
            let tokens = rawTokens.map(stripOrdinal)
            let monthMap: [String: Int] = [
                "january": 1, "jan": 1, "february": 2, "feb": 2, "march": 3, "mar": 3,
                "april": 4, "apr": 4, "may": 5, "june": 6, "jun": 6, "july": 7, "jul": 7,
                "august": 8, "aug": 8, "september": 9, "sep": 9, "sept": 9,
                "october": 10, "oct": 10, "november": 11, "nov": 11, "december": 12, "dec": 12
            ]
            if let m = monthMap[tokens[0].lowercased()], let d = Int(tokens[1]), let y = Int(tokens[2]) {
                return "В числе участников с \(d) \(monthsRu[m - 1]) \(y) г."
            }
            if let d = Int(tokens[0]), let m = monthMap[tokens[1].lowercased()], let y = Int(tokens[2]) {
                return "В числе участников с \(d) \(monthsRu[m - 1]) \(y) г."
            }
        }
        return nil
    }

    func steamResolved(for input: String, onUpdate: @escaping () -> Void) -> MTResolvedConnection? {
        guard let norm = MTConnectionResolvers.normalizeSteam(input) else { return nil }
        let key = "steam:\(norm.profileUrl.absoluteString.lowercased())"
        let now = Date().timeIntervalSince1970

        self.lock.lock()
        let cached = self.steamCache[key]
        let needFetch = (cached == nil || (now - (cached?.fetchedAt ?? 0)) > 600.0) && !self.inFlight.contains(key)
        if needFetch { self.inFlight.insert(key) }
        self.lock.unlock()

        if needFetch {
            var req = URLRequest(url: norm.xmlUrl, timeoutInterval: 10.0)
            req.setValue("MediaTok/Steam", forHTTPHeaderField: "User-Agent")
            URLSession.shared.dataTask(with: req) { data, _, _ in
                defer {
                    self.lock.lock()
                    self.inFlight.remove(key)
                    self.lock.unlock()
                }
                guard let data, let xml = String(data: data, encoding: .utf8) else { return }
                let nick = MTConnectionResolvers.extractXmlTag("steamID", in: xml) ?? norm.cleanLabel
                let memberSince = MTConnectionResolvers.formatRussianMemberSince(
                    isoOrSteamDate: MTConnectionResolvers.extractXmlTag("memberSince", in: xml)
                )
                let onlineState = (MTConnectionResolvers.extractXmlTag("onlineState", in: xml) ?? "").lowercased()
                let rawStateMsg = MTConnectionResolvers.extractXmlTag("stateMessage", in: xml) ?? ""
                let cleanStateMsg = rawStateMsg
                    .replacingOccurrences(of: "<br/>", with: " · ")
                    .replacingOccurrences(of: "<br>", with: " · ")
                    .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let topGame = MTConnectionResolvers.extractXmlTag("gameName", in: xml)
                let avatarFull = MTConnectionResolvers.extractXmlTag("avatarFull", in: xml)
                let activeGameTitle: String? = (onlineState == "in-game")
                    ? (MTConnectionResolvers.extractXmlTag("inGameInfo", in: xml).flatMap { MTConnectionResolvers.extractXmlTag("gameName", in: $0) } ?? (cleanStateMsg.isEmpty ? topGame : cleanStateMsg))
                    : nil
                let hours = MTConnectionResolvers.extractXmlTag("hoursPlayed", in: xml)
                let hours2Wk = MTConnectionResolvers.extractXmlTag("hoursPlayed2Wk", in: xml)
                let recentGamesCount = xml.components(separatedBy: "<mostPlayedGame>").count - 1

                let badge: String
                if onlineState == "in-game" {
                    badge = "В игре"
                } else if onlineState == "online" {
                    badge = "В сети"
                } else {
                    badge = "Офлайн"
                }

                var primaryBold: String?
                var primaryLabel: String?
                var secondaryBold: String?
                var secondaryLabel: String?

                if let hours, !hours.isEmpty, let topGame, !topGame.isEmpty {
                    primaryBold = "\(hours) ч"
                    primaryLabel = topGame
                    if let hours2Wk, !hours2Wk.isEmpty {
                        secondaryBold = "\(hours2Wk) ч"
                        secondaryLabel = "за 2 нед."
                    } else if recentGamesCount > 1 {
                        secondaryBold = "\(recentGamesCount)"
                        secondaryLabel = "игр"
                    }
                } else if recentGamesCount > 0 {
                    primaryBold = "\(recentGamesCount)"
                    primaryLabel = "Games"
                    if let hours2Wk, !hours2Wk.isEmpty {
                        secondaryBold = "\(hours2Wk) ч"
                        secondaryLabel = "за 2 нед."
                    }
                } else if onlineState == "in-game", !cleanStateMsg.isEmpty {
                    primaryBold = "В игре"
                    primaryLabel = cleanStateMsg
                } else if !cleanStateMsg.isEmpty {
                    primaryBold = badge
                    primaryLabel = cleanStateMsg
                }

                let resolved = MTResolvedConnection(
                    username: nick,
                    memberSinceText: memberSince,
                    primaryStatBold: primaryBold,
                    primaryStatLabel: primaryLabel,
                    secondaryStatBold: secondaryBold,
                    secondaryStatLabel: secondaryLabel,
                    isVerified: true,
                    displayText: nick,
                    statusBadge: badge,
                    profileUrl: norm.profileUrl,
                    fetchedAt: Date().timeIntervalSince1970,
                    inGameName: activeGameTitle,
                    avatarUrl: avatarFull
                )
                self.lock.lock()
                self.steamCache[key] = resolved
                self.lock.unlock()
                DispatchQueue.main.async { onUpdate() }
            }.resume()
        }

        if let cached {
            return cached
        }
        return MTResolvedConnection(
            username: norm.cleanLabel,
            memberSinceText: "Steam",
            primaryStatBold: nil,
            primaryStatLabel: nil,
            secondaryStatBold: nil,
            secondaryStatLabel: nil,
            isVerified: true,
            displayText: norm.cleanLabel,
            statusBadge: "Steam",
            profileUrl: norm.profileUrl,
            fetchedAt: 0
        )
    }

    private static func extractXmlTag(_ tag: String, in xml: String) -> String? {
        guard let startRange = xml.range(of: "<\(tag)>"),
              let endRange = xml.range(of: "</\(tag)>", range: startRange.upperBound ..< xml.endIndex) else {
            return nil
        }
        var raw = String(xml[startRange.upperBound ..< endRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("<![CDATA[") && raw.hasSuffix("]]>") {
            raw = String(raw.dropFirst(9).dropLast(3))
        }
        return raw.isEmpty ? nil : raw
    }

    static func parseRobloxInput(_ raw: String) -> (userId: Int64?, username: String?, fallbackUrl: URL)? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("@") { s.removeFirst() }
        if let range = s.range(of: "roblox.com/users/", options: .caseInsensitive) {
            let tail = s[range.upperBound...]
            let digits = tail.prefix(while: { $0.isNumber })
            if let uid = Int64(digits), let u = URL(string: "https://www.roblox.com/users/\(uid)/profile") {
                return (uid, nil, u)
            }
        }
        if let uid = Int64(s), uid > 0, let u = URL(string: "https://www.roblox.com/users/\(uid)/profile") {
            return (uid, nil, u)
        }
        var queryValAllowed = CharacterSet.urlQueryAllowed
        queryValAllowed.remove(charactersIn: "&=+#?")
        let encoded = s.addingPercentEncoding(withAllowedCharacters: queryValAllowed) ?? s
        guard let u = URL(string: "https://www.roblox.com/search/users?keyword=\(encoded)") else { return nil }
        return (nil, s, u)
    }

    func robloxResolved(for input: String, onUpdate: @escaping () -> Void) -> MTResolvedConnection? {
        guard let parsed = MTConnectionResolvers.parseRobloxInput(input) else { return nil }
        let key = "roblox:\(input.lowercased())"
        let now = Date().timeIntervalSince1970

        self.lock.lock()
        let cached = self.robloxCache[key]
        let needFetch = (cached == nil || (now - (cached?.fetchedAt ?? 0)) > 600.0) && !self.inFlight.contains(key)
        if needFetch { self.inFlight.insert(key) }
        self.lock.unlock()

        if needFetch {
            let fetchById: (Int64) -> Void = { uid in
                let group = DispatchGroup()
                var displayName = ""
                var userName = ""
                var createdRaw: String?
                var verified = false
                var presenceType = 0
                var lastLocation = ""

                if let infoUrl = URL(string: "https://users.roblox.com/v1/users/\(uid)") {
                    group.enter()
                    let infoReq = URLRequest(url: infoUrl, timeoutInterval: 8.0)
                    URLSession.shared.dataTask(with: infoReq) { data, _, _ in
                        if let data, let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                            displayName = obj["displayName"] as? String ?? ""
                            userName = obj["name"] as? String ?? ""
                            createdRaw = obj["created"] as? String
                            verified = obj["hasVerifiedBadge"] as? Bool ?? false
                        }
                        group.leave()
                    }.resume()
                }
                if let presUrl = URL(string: "https://presence.roblox.com/v1/presence/users") {
                    group.enter()
                    var req = URLRequest(url: presUrl, timeoutInterval: 8.0)
                    req.httpMethod = "POST"
                    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    req.httpBody = try? JSONSerialization.data(withJSONObject: ["userIds": [uid]])
                    URLSession.shared.dataTask(with: req) { data, _, _ in
                        if let data,
                           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                           let arr = obj["userPresences"] as? [[String: Any]],
                           let first = arr.first {
                            presenceType = first["userPresenceType"] as? Int ?? 0
                            lastLocation = first["lastLocation"] as? String ?? ""
                        }
                        group.leave()
                    }.resume()
                }
                group.notify(queue: .global(qos: .utility)) {
                    defer {
                        self.lock.lock()
                        self.inFlight.remove(key)
                        self.lock.unlock()
                    }
                    let badge: String
                    switch presenceType {
                    case 2: badge = "В игре"
                    case 1: badge = "В сети"
                    case 3: badge = "Studio"
                    default: badge = "Офлайн"
                    }
                    let title = !displayName.isEmpty ? displayName : (!userName.isEmpty ? userName : "ID \(uid)")
                    let memberSince = MTConnectionResolvers.formatRussianMemberSince(isoOrSteamDate: createdRaw)
                    let primaryBold = badge
                    let primaryLabel = (!lastLocation.isEmpty && presenceType == 2) ? lastLocation : (!userName.isEmpty ? "@\(userName)" : nil)
                    let profileUrl = URL(string: "https://www.roblox.com/users/\(uid)/profile") ?? parsed.fallbackUrl
                    let resolved = MTResolvedConnection(
                        username: title,
                        memberSinceText: memberSince,
                        primaryStatBold: primaryBold,
                        primaryStatLabel: primaryLabel,
                        secondaryStatBold: nil,
                        secondaryStatLabel: nil,
                        isVerified: verified || true,
                        displayText: title,
                        statusBadge: badge,
                        profileUrl: profileUrl,
                        fetchedAt: Date().timeIntervalSince1970
                    )
                    self.lock.lock()
                    self.robloxCache[key] = resolved
                    self.lock.unlock()
                    DispatchQueue.main.async { onUpdate() }
                }
            }

            if let uid = parsed.userId {
                fetchById(uid)
            } else if let uname = parsed.username, let lookupUrl = URL(string: "https://users.roblox.com/v1/usernames/users") {
                var req = URLRequest(url: lookupUrl, timeoutInterval: 8.0)
                req.httpMethod = "POST"
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = try? JSONSerialization.data(withJSONObject: ["usernames": [uname], "excludeBannedUsers": false])
                URLSession.shared.dataTask(with: req) { data, _, _ in
                    if let data,
                       let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                       let arr = obj["data"] as? [[String: Any]],
                       let first = arr.first,
                       let uidNum = first["id"] as? NSNumber {
                        fetchById(uidNum.int64Value)
                    } else {
                        self.lock.lock()
                        self.inFlight.remove(key)
                        self.lock.unlock()
                    }
                }.resume()
            } else {
                self.lock.lock()
                self.inFlight.remove(key)
                self.lock.unlock()
            }
        }

        if let cached {
            return cached
        }
        let fallbackName = parsed.username ?? "ID \(parsed.userId ?? 0)"
        return MTResolvedConnection(
            username: fallbackName,
            memberSinceText: "Roblox",
            primaryStatBold: nil,
            primaryStatLabel: nil,
            secondaryStatBold: nil,
            secondaryStatLabel: nil,
            isVerified: true,
            displayText: fallbackName,
            statusBadge: "Roblox",
            profileUrl: parsed.fallbackUrl,
            fetchedAt: 0
        )
    }

    func liveMusicInfo(kind: String, user: String, onUpdate: @escaping () -> Void) -> (text: String, badge: String, url: URL)? {
        let cleanKind = kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanUser = user.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanKind == "lastfm" || cleanKind == "listenbrainz",
              !cleanUser.isEmpty,
              !cleanUser.contains(".."),
              !cleanUser.contains("/"),
              !cleanUser.contains("@"),
              let encoded = cleanUser.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return nil
        }

        let profileUrl: URL? = (cleanKind == "lastfm")
            ? URL(string: "https://www.last.fm/user/\(encoded)")
            : URL(string: "https://listenbrainz.org/user/\(encoded)/")
        guard let targetProfileUrl = profileUrl else { return nil }

        let key = "music:\(cleanKind):\(cleanUser.lowercased())"
        let now = Date().timeIntervalSince1970

        self.lock.lock()
        let cached = self.musicCache[key]
        let needFetch = (cached == nil || (now - (cached?.fetchedAt ?? 0)) > 60.0) && !self.inFlight.contains(key)
        if needFetch { self.inFlight.insert(key) }
        self.lock.unlock()

        if needFetch {
            let storeResult: (MTMediaTokCoreLogic.LiveMusicTrack?) -> Void = { track in
                self.lock.lock()
                self.inFlight.remove(key)
                if let track {
                    let display = track.artist.isEmpty ? track.track : "\(track.artist) — \(track.track)"
                    let badge = track.isLive ? "Сейчас" : (cleanKind == "lastfm" ? "Last.fm" : "ListenBrainz")
                    self.musicCache[key] = MTResolvedConnection(
                        username: cleanUser,
                        memberSinceText: cleanKind == "lastfm" ? "Last.fm" : "ListenBrainz",
                        primaryStatBold: track.isLive ? "Сейчас" : "Недавно",
                        primaryStatLabel: display,
                        secondaryStatBold: nil,
                        secondaryStatLabel: nil,
                        isVerified: true,
                        displayText: display,
                        statusBadge: badge,
                        profileUrl: targetProfileUrl,
                        fetchedAt: Date().timeIntervalSince1970
                    )
                }
                self.lock.unlock()
                if track != nil {
                    DispatchQueue.main.async { onUpdate() }
                }
            }

            if cleanKind == "listenbrainz",
               let liveUrl = URL(string: "https://api.listenbrainz.org/1/user/\(encoded)/playing-now") {
                var req = URLRequest(url: liveUrl, timeoutInterval: 8.0)
                req.setValue("MediaTok/Music", forHTTPHeaderField: "User-Agent")
                URLSession.shared.dataTask(with: req) { data, _, _ in
                    if let data, let live = MTMediaTokCoreLogic.parseListenBrainzJson(data) {
                        storeResult(live)
                        return
                    }
                    guard let recUrl = URL(string: "https://api.listenbrainz.org/1/user/\(encoded)/listens?count=1") else {
                        storeResult(nil)
                        return
                    }
                    var req2 = URLRequest(url: recUrl, timeoutInterval: 8.0)
                    req2.setValue("MediaTok/Music", forHTTPHeaderField: "User-Agent")
                    URLSession.shared.dataTask(with: req2) { data2, _, _ in
                        let recent = data2.flatMap { MTMediaTokCoreLogic.parseListenBrainzJson($0) }
                        storeResult(recent)
                    }.resume()
                }.resume()
            } else {
                var req = URLRequest(url: targetProfileUrl, timeoutInterval: 10.0)
                req.setValue("MediaTok/Music", forHTTPHeaderField: "User-Agent")
                URLSession.shared.dataTask(with: req) { data, _, _ in
                    let parsedTrack = data.flatMap { String(data: $0, encoding: .utf8) }.flatMap { MTMediaTokCoreLogic.parseLastFmHtml($0) }
                    storeResult(parsedTrack)
                }.resume()
            }
        }

        if let cached {
            return (cached.displayText, cached.statusBadge, cached.profileUrl)
        }
        let serviceLabel = (cleanKind == "lastfm") ? "Last.fm" : "ListenBrainz"
        return ("\(cleanUser) (\(serviceLabel))", "Sync", targetProfileUrl)
    }

    func twitchResolved(for input: String, onUpdate: @escaping () -> Void) -> MTResolvedConnection? {
        guard let norm = MTMediaTokCoreLogic.normalizeConnection(platform: "twitch", raw: input) else { return nil }
        let key = "twitch:\(norm.handle.lowercased())"
        let now = Date().timeIntervalSince1970

        self.lock.lock()
        let cached = self.twitchCache[key]
        let needFetch = (cached == nil || (now - (cached?.fetchedAt ?? 0)) > 120.0) && !self.inFlight.contains(key)
        if needFetch { self.inFlight.insert(key) }
        self.lock.unlock()

        if needFetch,
           let encoded = norm.handle.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let apiUrl = URL(string: "https://decapi.me/twitch/uptime/\(encoded)") {
            var req = URLRequest(url: apiUrl, timeoutInterval: 8.0)
            req.setValue("MediaTok/Twitch", forHTTPHeaderField: "User-Agent")
            URLSession.shared.dataTask(with: req) { data, response, _ in
                defer {
                    self.lock.lock()
                    self.inFlight.remove(key)
                    self.lock.unlock()
                }
                guard let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode),
                      let data, let body = String(data: data, encoding: .utf8) else {
                    return
                }
                let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
                let lower = trimmed.lowercased()
                let isOffline = lower.contains("offline") || lower.contains("not found") || lower.contains("error") || trimmed.isEmpty
                let badge = isOffline ? "Офлайн" : "В эфире"
                let resolved = MTResolvedConnection(
                    username: norm.handle,
                    memberSinceText: "Twitch",
                    primaryStatBold: badge,
                    primaryStatLabel: isOffline ? nil : String(trimmed.prefix(40)),
                    secondaryStatBold: nil,
                    secondaryStatLabel: nil,
                    isVerified: true,
                    displayText: norm.handle,
                    statusBadge: badge,
                    profileUrl: norm.url,
                    fetchedAt: Date().timeIntervalSince1970
                )
                self.lock.lock()
                self.twitchCache[key] = resolved
                self.lock.unlock()
                DispatchQueue.main.async { onUpdate() }
            }.resume()
        }

        if let cached {
            return cached
        }
        return MTResolvedConnection(
            username: norm.handle,
            memberSinceText: "Twitch",
            primaryStatBold: nil,
            primaryStatLabel: nil,
            secondaryStatBold: nil,
            secondaryStatLabel: nil,
            isVerified: true,
            displayText: norm.handle,
            statusBadge: "Twitch",
            profileUrl: norm.url,
            fetchedAt: 0
        )
    }

    func githubResolved(for input: String, onUpdate: @escaping () -> Void) -> MTResolvedConnection? {
        guard let norm = MTMediaTokCoreLogic.normalizeConnection(platform: "github", raw: input) else { return nil }
        let key = "github:\(norm.handle.lowercased())"
        let now = Date().timeIntervalSince1970

        self.lock.lock()
        let cached = self.githubCache[key]
        let needFetch = (cached == nil || (now - (cached?.fetchedAt ?? 0)) > 600.0) && !self.inFlight.contains(key)
        if needFetch { self.inFlight.insert(key) }
        self.lock.unlock()

        if needFetch,
           let encoded = norm.handle.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let apiUrl = URL(string: "https://api.github.com/users/\(encoded)") {
            var req = URLRequest(url: apiUrl, timeoutInterval: 8.0)
            req.setValue("MediaTok/GitHub", forHTTPHeaderField: "User-Agent")
            URLSession.shared.dataTask(with: req) { data, _, _ in
                defer {
                    self.lock.lock()
                    self.inFlight.remove(key)
                    self.lock.unlock()
                }
                guard let data,
                      let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                      let login = obj["login"] as? String else {
                    return
                }
                let repos = obj["public_repos"] as? Int ?? 0
                let followers = obj["followers"] as? Int ?? 0
                let memberSince = MTConnectionResolvers.formatRussianMemberSince(isoOrSteamDate: obj["created_at"] as? String)
                let resolved = MTResolvedConnection(
                    username: login,
                    memberSinceText: memberSince ?? "GitHub",
                    primaryStatBold: "\(repos)",
                    primaryStatLabel: "Repos",
                    secondaryStatBold: followers > 0 ? "\(followers)" : nil,
                    secondaryStatLabel: followers > 0 ? "Followers" : nil,
                    isVerified: true,
                    displayText: "@\(login)",
                    statusBadge: "\(repos) репо",
                    profileUrl: norm.url,
                    fetchedAt: Date().timeIntervalSince1970
                )
                self.lock.lock()
                self.githubCache[key] = resolved
                self.lock.unlock()
                DispatchQueue.main.async { onUpdate() }
            }.resume()
        }

        if let cached {
            return cached
        }
        return MTResolvedConnection(
            username: norm.handle,
            memberSinceText: "GitHub",
            primaryStatBold: nil,
            primaryStatLabel: nil,
            secondaryStatBold: nil,
            secondaryStatLabel: nil,
            isVerified: true,
            displayText: "@\(norm.handle)",
            statusBadge: "GitHub",
            profileUrl: norm.url,
            fetchedAt: 0
        )
    }

    func aniListResolved(for input: String, onUpdate: @escaping () -> Void) -> MTResolvedConnection? {
        guard let norm = MTMediaTokCoreLogic.normalizeConnection(platform: "anilist", raw: input) else { return nil }
        let key = "anilist:\(norm.handle.lowercased())"
        let now = Date().timeIntervalSince1970

        self.lock.lock()
        let cached = self.aniListCache[key]
        let needFetch = (cached == nil || (now - (cached?.fetchedAt ?? 0)) > 600.0) && !self.inFlight.contains(key)
        if needFetch { self.inFlight.insert(key) }
        self.lock.unlock()

        if needFetch, let apiUrl = URL(string: "https://graphql.anilist.co") {
            var req = URLRequest(url: apiUrl, timeoutInterval: 10.0)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.setValue("MediaTok/AniList", forHTTPHeaderField: "User-Agent")
            let body: [String: Any] = [
                "query": "query ($name: String) { User(name: $name) { name siteUrl statistics { anime { count episodesWatched meanScore } manga { count chaptersRead } } } }",
                "variables": ["name": norm.handle]
            ]
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
            URLSession.shared.dataTask(with: req) { data, _, _ in
                defer {
                    self.lock.lock()
                    self.inFlight.remove(key)
                    self.lock.unlock()
                }
                guard let data,
                      let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                      let user = (root["data"] as? [String: Any])?["User"] as? [String: Any],
                      let name = user["name"] as? String else {
                    return
                }
                let stats = user["statistics"] as? [String: Any]
                let anime = stats?["anime"] as? [String: Any]
                let manga = stats?["manga"] as? [String: Any]
                let animeCount = anime?["count"] as? Int ?? 0
                let meanScore = anime?["meanScore"] as? Double ?? 0.0
                let mangaCount = manga?["count"] as? Int ?? 0

                let pBold: String? = animeCount > 0 ? "\(animeCount)" : nil
                let pLabel: String? = animeCount > 0 ? "Аниме" : nil
                let sBold: String?
                let sLabel: String?
                if mangaCount > 0 {
                    sBold = "\(mangaCount)"
                    sLabel = "Манга"
                } else if meanScore > 0 {
                    sBold = String(format: "%.1f", meanScore)
                    sLabel = "Оценка"
                } else {
                    sBold = nil
                    sLabel = nil
                }

                let resolved = MTResolvedConnection(
                    username: name,
                    memberSinceText: "AniList",
                    primaryStatBold: pBold,
                    primaryStatLabel: pLabel,
                    secondaryStatBold: sBold,
                    secondaryStatLabel: sLabel,
                    isVerified: true,
                    displayText: name,
                    statusBadge: "AniList",
                    profileUrl: URL(string: (user["siteUrl"] as? String) ?? "") ?? norm.url,
                    fetchedAt: Date().timeIntervalSince1970
                )
                self.lock.lock()
                self.aniListCache[key] = resolved
                self.lock.unlock()
                DispatchQueue.main.async { onUpdate() }
            }.resume()
        }

        if let cached { return cached }
        return MTResolvedConnection(
            username: norm.handle,
            memberSinceText: "AniList",
            primaryStatBold: nil,
            primaryStatLabel: nil,
            secondaryStatBold: nil,
            secondaryStatLabel: nil,
            isVerified: true,
            displayText: norm.handle,
            statusBadge: "AniList",
            profileUrl: norm.url,
            fetchedAt: 0
        )
    }

    func shikimoriResolved(for input: String, onUpdate: @escaping () -> Void) -> MTResolvedConnection? {
        guard let norm = MTMediaTokCoreLogic.normalizeConnection(platform: "shikimori", raw: input) else { return nil }
        let key = "shikimori:\(norm.handle.lowercased())"
        let now = Date().timeIntervalSince1970

        self.lock.lock()
        let cached = self.shikimoriCache[key]
        let needFetch = (cached == nil || (now - (cached?.fetchedAt ?? 0)) > 600.0) && !self.inFlight.contains(key)
        if needFetch { self.inFlight.insert(key) }
        self.lock.unlock()

        if needFetch,
           let encoded = norm.handle.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let apiUrl = URL(string: "https://shikimori.one/api/users/\(encoded)?is_nickname=1") {
            var req = URLRequest(url: apiUrl, timeoutInterval: 10.0)
            req.setValue("MediaTok/Shikimori", forHTTPHeaderField: "User-Agent")
            URLSession.shared.dataTask(with: req) { data, _, _ in
                defer {
                    self.lock.lock()
                    self.inFlight.remove(key)
                    self.lock.unlock()
                }
                guard let data,
                      let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                      let nick = obj["nickname"] as? String else {
                    return
                }
                let stats = (obj["stats"] as? [String: Any])?["statuses"] as? [String: Any]
                let animeList = stats?["anime"] as? [[String: Any]] ?? []
                let mangaList = stats?["manga"] as? [[String: Any]] ?? []
                let animeCompleted = animeList.first(where: { ($0["name"] as? String) == "completed" })?["size"] as? Int ?? 0
                let mangaCompleted = mangaList.first(where: { ($0["name"] as? String) == "completed" })?["size"] as? Int ?? 0
                let resolved = MTResolvedConnection(
                    username: nick,
                    memberSinceText: "Shikimori",
                    primaryStatBold: animeCompleted > 0 ? "\(animeCompleted)" : nil,
                    primaryStatLabel: animeCompleted > 0 ? "Аниме" : nil,
                    secondaryStatBold: mangaCompleted > 0 ? "\(mangaCompleted)" : nil,
                    secondaryStatLabel: mangaCompleted > 0 ? "Манга" : nil,
                    isVerified: true,
                    displayText: nick,
                    statusBadge: "Shikimori",
                    profileUrl: URL(string: (obj["url"] as? String) ?? "") ?? norm.url,
                    fetchedAt: Date().timeIntervalSince1970
                )
                self.lock.lock()
                self.shikimoriCache[key] = resolved
                self.lock.unlock()
                DispatchQueue.main.async { onUpdate() }
            }.resume()
        }

        if let cached { return cached }
        return MTResolvedConnection(
            username: norm.handle,
            memberSinceText: "Shikimori",
            primaryStatBold: nil,
            primaryStatLabel: nil,
            secondaryStatBold: nil,
            secondaryStatLabel: nil,
            isVerified: true,
            displayText: norm.handle,
            statusBadge: "Shikimori",
            profileUrl: norm.url,
            fetchedAt: 0
        )
    }
}

// MARK: - Animated Profile Effects & Avatar Frame Views

internal final class MTDiscordProfileEffectView: UIView {
    private var activeEffectId: String = "none"
    private var foregroundEmitter: CAEmitterLayer?
    private var backgroundEmitter: CAEmitterLayer?
    private var auroraPrimaryLayer: CAGradientLayer?
    private var auroraSecondaryLayer: CAGradientLayer?
    private var neonGradient: CAGradientLayer?
    private var boltFlashBackdrop: CALayer?
    private var boltLayer: CAShapeLayer?
    private var boltCoreLayer: CAShapeLayer?
    private var boltTimer: Foundation.Timer?
    private var matrixLabels: [UILabel] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.boltTimer?.invalidate()
        self.boltTimer = nil
    }

    func configure(effectId: String) {
        let reduced = UIAccessibility.isReduceMotionEnabled || ProcessInfo.processInfo.isLowPowerModeEnabled
        let resolved = reduced ? "none" : effectId
        if resolved == self.activeEffectId {
            return
        }
        self.clearEffect()
        self.activeEffectId = resolved
        if resolved == "none" || resolved.isEmpty {
            return
        }
        switch resolved {
        case "aurora":
            self.setupAurora()
        case "fireflies":
            self.setupFireflies()
        case "sakura":
            self.setupDualParticles(
                kind: "sakura",
                fgColor: UIColor(rgb: 0xFFB7D5),
                bgColor: UIColor(rgb: 0xFF85B3),
                fgBirthRate: 5.5,
                bgBirthRate: 4.5,
                velocity: 32.0,
                yAccel: 12.0,
                xDrift: 14.0,
                size: 12.5,
                fromBottom: false,
                spin: 1.8
            )
        case "fire":
            self.setupDualParticles(
                kind: "fire",
                fgColor: UIColor(rgb: 0xFF8C00),
                bgColor: UIColor(rgb: 0xFF3D00),
                fgBirthRate: 11.0,
                bgBirthRate: 9.0,
                velocity: -62.0,
                yAccel: -24.0,
                xDrift: 6.0,
                size: 9.5,
                fromBottom: true,
                spin: 0.45
            )
        case "snow":
            self.setupDualParticles(
                kind: "snow",
                fgColor: UIColor(white: 1.0, alpha: 0.72),
                bgColor: UIColor(rgb: 0xCBE8FF).withAlphaComponent(0.5),
                fgBirthRate: 4.0,
                bgBirthRate: 4.5,
                velocity: 24.0,
                yAccel: 7.0,
                xDrift: 8.0,
                size: 5.5,
                fromBottom: false,
                spin: 0.4
            )
        case "rain":
            self.setupDualParticles(
                kind: "rain",
                fgColor: UIColor(rgb: 0x8CD4FF).withAlphaComponent(0.55),
                bgColor: UIColor(rgb: 0x4EA8DE).withAlphaComponent(0.4),
                fgBirthRate: 9.0,
                bgBirthRate: 7.0,
                velocity: 165.0,
                yAccel: 110.0,
                xDrift: 14.0,
                size: 6.5,
                fromBottom: false,
                spin: 0.0
            )
        case "stars":
            self.setupDualParticles(
                kind: "stars",
                fgColor: UIColor(rgb: 0xFFF099),
                bgColor: UIColor(rgb: 0x9BB8FF),
                fgBirthRate: 6.5,
                bgBirthRate: 6.0,
                velocity: 12.0,
                yAccel: 0.0,
                xDrift: 4.0,
                size: 11.0,
                fromBottom: false,
                spin: 1.2
            )
        case "neon":
            self.setupNeonWave()
        case "lightning":
            self.setupLightning()
        case "matrix":
            self.setupMatrix()
        default:
            break
        }
        self.setNeedsLayout()
    }

    private func clearEffect() {
        self.boltTimer?.invalidate()
        self.boltTimer = nil
        self.foregroundEmitter?.removeFromSuperlayer()
        self.foregroundEmitter = nil
        self.backgroundEmitter?.removeFromSuperlayer()
        self.backgroundEmitter = nil
        self.auroraPrimaryLayer?.removeFromSuperlayer()
        self.auroraPrimaryLayer = nil
        self.auroraSecondaryLayer?.removeFromSuperlayer()
        self.auroraSecondaryLayer = nil
        self.neonGradient?.removeFromSuperlayer()
        self.neonGradient = nil
        self.boltFlashBackdrop?.removeFromSuperlayer()
        self.boltFlashBackdrop = nil
        self.boltLayer?.removeFromSuperlayer()
        self.boltLayer = nil
        self.boltCoreLayer?.removeFromSuperlayer()
        self.boltCoreLayer = nil
        for lbl in self.matrixLabels { lbl.removeFromSuperview() }
        self.matrixLabels.removeAll()
    }

    private func makeParticleImage(kind: String, color: UIColor, size: CGFloat, softBlur: Bool) -> CGImage? {
        let side = max(26.0, size * 2.8)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = false
        let img = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let cg = ctx.cgContext
            let cx = side / 2.0
            let cy = side / 2.0
            let r = side * (softBlur ? 0.28 : 0.35)
            cg.setShadow(
                offset: .zero,
                blur: size * (softBlur ? 0.55 : 0.34),
                color: color.withAlphaComponent(softBlur ? 0.65 : 0.82).cgColor
            )
            switch kind {
            case "sakura":
                let path = UIBezierPath()
                path.move(to: CGPoint(x: cx, y: cy + r))
                path.addCurve(
                    to: CGPoint(x: cx - r * 0.24, y: cy - r * 0.90),
                    controlPoint1: CGPoint(x: cx - r * 0.98, y: cy + r * 0.28),
                    controlPoint2: CGPoint(x: cx - r * 0.86, y: cy - r * 0.76)
                )
                path.addLine(to: CGPoint(x: cx, y: cy - r * 0.56))
                path.addLine(to: CGPoint(x: cx + r * 0.24, y: cy - r * 0.90))
                path.addCurve(
                    to: CGPoint(x: cx, y: cy + r),
                    controlPoint1: CGPoint(x: cx + r * 0.86, y: cy - r * 0.76),
                    controlPoint2: CGPoint(x: cx + r * 0.98, y: cy + r * 0.28)
                )
                path.close()
                cg.saveGState()
                path.addClip()
                let colors = [
                    UIColor.white.withAlphaComponent(softBlur ? 0.70 : 0.96).cgColor,
                    color.withAlphaComponent(softBlur ? 0.62 : 0.94).cgColor,
                    UIColor(rgb: 0xFF6FA5).withAlphaComponent(softBlur ? 0.55 : 0.88).cgColor
                ] as CFArray
                if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.55, 1.0]) {
                    cg.drawLinearGradient(
                        grad,
                        start: CGPoint(x: cx, y: cy - r),
                        end: CGPoint(x: cx, y: cy + r),
                        options: []
                    )
                } else {
                    color.withAlphaComponent(softBlur ? 0.60 : 0.95).setFill()
                    path.fill()
                }
                cg.restoreGState()
            case "firefly":
                let colors = [
                    UIColor.white.withAlphaComponent(softBlur ? 0.65 : 0.98).cgColor,
                    color.withAlphaComponent(softBlur ? 0.52 : 0.86).cgColor,
                    color.withAlphaComponent(0.0).cgColor
                ] as CFArray
                if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.42, 1.0]) {
                    cg.drawRadialGradient(
                        grad,
                        startCenter: CGPoint(x: cx, y: cy),
                        startRadius: 0.0,
                        endCenter: CGPoint(x: cx, y: cy),
                        endRadius: r * 1.3,
                        options: []
                    )
                }
            case "stars":
                let path = UIBezierPath()
                let inner = r * 0.26
                let pts: [CGPoint] = [
                    CGPoint(x: cx, y: cy - r),
                    CGPoint(x: cx + inner, y: cy - inner),
                    CGPoint(x: cx + r, y: cy),
                    CGPoint(x: cx + inner, y: cy + inner),
                    CGPoint(x: cx, y: cy + r),
                    CGPoint(x: cx - inner, y: cy + inner),
                    CGPoint(x: cx - r, y: cy),
                    CGPoint(x: cx - inner, y: cy - inner)
                ]
                path.move(to: pts[0])
                for p in pts.dropFirst() { path.addLine(to: p) }
                path.close()
                color.withAlphaComponent(softBlur ? 0.58 : 0.96).setFill()
                path.fill()
                UIColor.white.withAlphaComponent(softBlur ? 0.45 : 0.85).setFill()
                UIBezierPath(ovalIn: CGRect(x: cx - inner * 0.65, y: cy - inner * 0.65, width: inner * 1.3, height: inner * 1.3)).fill()
            case "snow":
                if softBlur {
                    let bokehColors = [
                        color.withAlphaComponent(0.70).cgColor,
                        color.withAlphaComponent(0.25).cgColor,
                        color.withAlphaComponent(0.0).cgColor
                    ] as CFArray
                    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bokehColors, locations: [0.0, 0.55, 1.0]) {
                        cg.drawRadialGradient(
                            grad,
                            startCenter: CGPoint(x: cx, y: cy),
                            startRadius: 0.0,
                            endCenter: CGPoint(x: cx, y: cy),
                            endRadius: r * 1.15,
                            options: []
                        )
                    }
                } else {
                    cg.setStrokeColor(color.withAlphaComponent(0.95).cgColor)
                    cg.setLineWidth(max(1.4, size * 0.14))
                    cg.setLineCap(.round)
                    for i in 0 ..< 6 {
                        let a = CGFloat(i) * (.pi / 3.0)
                        let ex = cx + cos(a) * r
                        let ey = cy + sin(a) * r
                        cg.move(to: CGPoint(x: cx, y: cy))
                        cg.addLine(to: CGPoint(x: ex, y: ey))
                        let branchLen = r * 0.34
                        let bx = cx + cos(a) * (r * 0.58)
                        let by = cy + sin(a) * (r * 0.58)
                        cg.move(to: CGPoint(x: bx, y: by))
                        cg.addLine(to: CGPoint(x: bx + cos(a + 0.65) * branchLen, y: by + sin(a + 0.65) * branchLen))
                        cg.move(to: CGPoint(x: bx, y: by))
                        cg.addLine(to: CGPoint(x: bx + cos(a - 0.65) * branchLen, y: by + sin(a - 0.65) * branchLen))
                    }
                    cg.strokePath()
                }
            case "fire":
                let path = UIBezierPath()
                path.move(to: CGPoint(x: cx, y: cy - r))
                path.addQuadCurve(to: CGPoint(x: cx, y: cy + r * 0.85), controlPoint: CGPoint(x: cx + r * 0.85, y: cy + r * 0.25))
                path.addQuadCurve(to: CGPoint(x: cx, y: cy - r), controlPoint: CGPoint(x: cx - r * 0.85, y: cy + r * 0.25))
                path.close()
                color.withAlphaComponent(softBlur ? 0.55 : 0.95).setFill()
                path.fill()
                UIColor(rgb: 0xFFF3B0).withAlphaComponent(softBlur ? 0.45 : 0.85).setFill()
                UIBezierPath(ovalIn: CGRect(x: cx - r * 0.26, y: cy - r * 0.05, width: r * 0.52, height: r * 0.52)).fill()
            case "rain":
                let w = max(1.6, size * (softBlur ? 0.14 : 0.20))
                let h = r * (softBlur ? 1.8 : 2.35)
                let streak = UIBezierPath(roundedRect: CGRect(x: cx - w / 2.0, y: cy - h / 2.0, width: w, height: h), cornerRadius: w / 2.0)
                color.withAlphaComponent(softBlur ? 0.42 : 0.88).setFill()
                streak.fill()
            default:
                cg.setFillColor(color.withAlphaComponent(softBlur ? 0.50 : 0.92).cgColor)
                cg.fillEllipse(in: CGRect(x: cx - r * 0.65, y: cy - r * 0.65, width: r * 1.3, height: r * 1.3))
            }
        }
        return img.cgImage
    }

    private func setupDualParticles(
        kind: String,
        fgColor: UIColor,
        bgColor: UIColor,
        fgBirthRate: Float,
        bgBirthRate: Float,
        velocity: CGFloat,
        yAccel: CGFloat,
        xDrift: CGFloat,
        size: CGFloat,
        fromBottom: Bool,
        spin: CGFloat
    ) {
        let bgLayer = CAEmitterLayer()
        bgLayer.emitterShape = (kind == "stars") ? .rectangle : .line
        let bgCell = CAEmitterCell()
        bgCell.contents = self.makeParticleImage(kind: kind, color: bgColor, size: size * 0.78, softBlur: true)
        bgCell.birthRate = bgBirthRate
        bgCell.lifetime = (kind == "rain") ? 2.4 : 6.2
        bgCell.lifetimeRange = 1.8
        bgCell.velocity = velocity * 0.62
        bgCell.velocityRange = abs(velocity) * 0.35
        bgCell.yAcceleration = yAccel * 0.65
        bgCell.xAcceleration = xDrift * 0.6
        bgCell.emissionLongitude = fromBottom ? -.pi / 2.0 : (kind == "rain" ? .pi / 2.0 + 0.16 : .pi / 2.0)
        bgCell.emissionRange = (kind == "rain") ? 0.06 : .pi / 3.5
        bgCell.scale = 0.56
        bgCell.scaleRange = 0.28
        bgCell.alphaRange = 0.25
        bgCell.alphaSpeed = -0.13
        bgCell.spin = spin * 0.65
        bgCell.spinRange = 0.9
        bgLayer.emitterCells = [bgCell]
        self.layer.addSublayer(bgLayer)
        self.backgroundEmitter = bgLayer

        let fgLayer = CAEmitterLayer()
        fgLayer.emitterShape = (kind == "stars") ? .rectangle : .line
        let fgCell = CAEmitterCell()
        fgCell.contents = self.makeParticleImage(kind: kind, color: fgColor, size: size, softBlur: false)
        fgCell.birthRate = fgBirthRate
        fgCell.lifetime = (kind == "rain") ? 1.9 : 5.2
        fgCell.lifetimeRange = 1.6
        fgCell.velocity = velocity
        fgCell.velocityRange = abs(velocity) * 0.42
        fgCell.yAcceleration = yAccel
        fgCell.xAcceleration = xDrift
        fgCell.emissionLongitude = fromBottom ? -.pi / 2.0 : (kind == "rain" ? .pi / 2.0 + 0.16 : .pi / 2.0)
        fgCell.emissionRange = (kind == "rain") ? 0.05 : .pi / 4.0
        fgCell.scale = 0.82
        fgCell.scaleRange = 0.38
        fgCell.alphaRange = 0.18
        fgCell.alphaSpeed = -0.17
        fgCell.spin = spin
        fgCell.spinRange = 1.35
        fgLayer.emitterCells = [fgCell]
        self.layer.addSublayer(fgLayer)
        self.foregroundEmitter = fgLayer
    }

    private func setupAurora() {
        let primary = CAGradientLayer()
        primary.colors = [
            UIColor(rgb: 0x00FFA3).withAlphaComponent(0.0).cgColor,
            UIColor(rgb: 0x00F5D4).withAlphaComponent(0.42).cgColor,
            UIColor(rgb: 0x00BBF9).withAlphaComponent(0.36).cgColor,
            UIColor(rgb: 0x9B5DE5).withAlphaComponent(0.38).cgColor,
            UIColor(rgb: 0x7209B7).withAlphaComponent(0.0).cgColor
        ]
        primary.locations = [0.0, 0.25, 0.5, 0.78, 1.0]
        primary.startPoint = CGPoint(x: 0.0, y: 0.15)
        primary.endPoint = CGPoint(x: 1.0, y: 0.85)

        let shiftColors = CABasicAnimation(keyPath: "colors")
        shiftColors.toValue = [
            UIColor(rgb: 0x7209B7).withAlphaComponent(0.0).cgColor,
            UIColor(rgb: 0x4CC9F0).withAlphaComponent(0.40).cgColor,
            UIColor(rgb: 0x00F5A0).withAlphaComponent(0.46).cgColor,
            UIColor(rgb: 0xF15BB5).withAlphaComponent(0.32).cgColor,
            UIColor(rgb: 0x00BBF9).withAlphaComponent(0.0).cgColor
        ]
        shiftColors.duration = 4.6
        shiftColors.autoreverses = true
        shiftColors.repeatCount = .infinity
        primary.add(shiftColors, forKey: "auroraPrimaryColors")

        let waveStart = CABasicAnimation(keyPath: "startPoint")
        waveStart.fromValue = CGPoint(x: 0.0, y: 0.10)
        waveStart.toValue = CGPoint(x: 0.28, y: 0.42)
        waveStart.duration = 5.4
        waveStart.autoreverses = true
        waveStart.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        waveStart.repeatCount = .infinity
        primary.add(waveStart, forKey: "auroraWaveStart")

        self.layer.addSublayer(primary)
        self.auroraPrimaryLayer = primary

        let secondary = CAGradientLayer()
        secondary.colors = [
            UIColor.clear.cgColor,
            UIColor(rgb: 0x80FFDB).withAlphaComponent(0.30).cgColor,
            UIColor(rgb: 0x7400B8).withAlphaComponent(0.28).cgColor,
            UIColor.clear.cgColor
        ]
        secondary.locations = [0.0, 0.38, 0.72, 1.0]
        secondary.startPoint = CGPoint(x: 1.0, y: 0.0)
        secondary.endPoint = CGPoint(x: 0.0, y: 1.0)

        let waveEnd = CABasicAnimation(keyPath: "endPoint")
        waveEnd.fromValue = CGPoint(x: 0.0, y: 1.0)
        waveEnd.toValue = CGPoint(x: 0.35, y: 0.55)
        waveEnd.duration = 3.9
        waveEnd.autoreverses = true
        waveEnd.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        waveEnd.repeatCount = .infinity
        secondary.add(waveEnd, forKey: "auroraSecondaryWave")

        self.layer.addSublayer(secondary)
        self.auroraSecondaryLayer = secondary

        // Subtle shimmering stardust inside the aurora curtain
        let dustLayer = CAEmitterLayer()
        dustLayer.emitterShape = .rectangle
        let dust = CAEmitterCell()
        dust.contents = self.makeParticleImage(kind: "firefly", color: UIColor(rgb: 0xA8FFEB), size: 7.5, softBlur: true)
        dust.birthRate = 5.0
        dust.lifetime = 4.5
        dust.velocity = 8.0
        dust.velocityRange = 6.0
        dust.emissionRange = .pi * 2.0
        dust.scale = 0.55
        dust.scaleRange = 0.30
        dust.alphaSpeed = -0.20
        dustLayer.emitterCells = [dust]
        self.layer.addSublayer(dustLayer)
        self.foregroundEmitter = dustLayer
    }

    private func setupFireflies() {
        let bgLayer = CAEmitterLayer()
        bgLayer.emitterShape = .rectangle
        let bgBokeh = CAEmitterCell()
        bgBokeh.contents = self.makeParticleImage(kind: "firefly", color: UIColor(rgb: 0xFFB703), size: 16.0, softBlur: true)
        bgBokeh.birthRate = 5.0
        bgBokeh.lifetime = 6.0
        bgBokeh.lifetimeRange = 2.0
        bgBokeh.velocity = 10.0
        bgBokeh.velocityRange = 8.0
        bgBokeh.yAcceleration = -3.5
        bgBokeh.emissionRange = .pi * 2.0
        bgBokeh.scale = 0.85
        bgBokeh.scaleRange = 0.45
        bgBokeh.alphaRange = 0.35
        bgBokeh.alphaSpeed = -0.14
        bgLayer.emitterCells = [bgBokeh]
        self.layer.addSublayer(bgLayer)
        self.backgroundEmitter = bgLayer

        let fgLayer = CAEmitterLayer()
        fgLayer.emitterShape = .rectangle
        let fgGlow = CAEmitterCell()
        fgGlow.contents = self.makeParticleImage(kind: "firefly", color: UIColor(rgb: 0xFFE169), size: 11.5, softBlur: false)
        fgGlow.birthRate = 7.5
        fgGlow.lifetime = 4.6
        fgGlow.lifetimeRange = 1.6
        fgGlow.velocity = 16.0
        fgGlow.velocityRange = 10.0
        fgGlow.yAcceleration = -5.0
        fgGlow.xAcceleration = 3.0
        fgGlow.emissionRange = .pi * 2.0
        fgGlow.scale = 0.65
        fgGlow.scaleRange = 0.35
        fgGlow.alphaRange = 0.30
        fgGlow.alphaSpeed = -0.20
        fgLayer.emitterCells = [fgGlow]
        self.layer.addSublayer(fgLayer)
        self.foregroundEmitter = fgLayer
    }

    private func setupNeonWave() {
        let g = CAGradientLayer()
        g.colors = [
            UIColor(rgb: 0x00F5FF).withAlphaComponent(0.36).cgColor,
            UIColor(rgb: 0xFF00D4).withAlphaComponent(0.30).cgColor,
            UIColor(rgb: 0x7A1FFF).withAlphaComponent(0.36).cgColor
        ]
        g.startPoint = CGPoint(x: 0.0, y: 0.0)
        g.endPoint = CGPoint(x: 1.0, y: 1.0)
        let anim = CABasicAnimation(keyPath: "colors")
        anim.toValue = [
            UIColor(rgb: 0xFF007F).withAlphaComponent(0.36).cgColor,
            UIColor(rgb: 0x00F5FF).withAlphaComponent(0.32).cgColor,
            UIColor(rgb: 0xFFE600).withAlphaComponent(0.28).cgColor
        ]
        anim.duration = 2.8
        anim.autoreverses = true
        anim.repeatCount = .infinity
        g.add(anim, forKey: "neonShift")
        self.layer.addSublayer(g)
        self.neonGradient = g

        let sparkLayer = CAEmitterLayer()
        sparkLayer.emitterShape = .rectangle
        let spark = CAEmitterCell()
        spark.contents = self.makeParticleImage(kind: "firefly", color: UIColor(rgb: 0x00F5FF), size: 9.0, softBlur: false)
        spark.birthRate = 5.5
        spark.lifetime = 3.6
        spark.velocity = 18.0
        spark.velocityRange = 10.0
        spark.emissionRange = .pi * 2.0
        spark.scale = 0.55
        spark.scaleRange = 0.25
        spark.alphaSpeed = -0.24
        sparkLayer.emitterCells = [spark]
        self.layer.addSublayer(sparkLayer)
        self.foregroundEmitter = sparkLayer
    }

    private func setupLightning() {
        let backdrop = CALayer()
        backdrop.backgroundColor = UIColor(rgb: 0x64DFDF).withAlphaComponent(0.22).cgColor
        backdrop.opacity = 0.0
        self.layer.addSublayer(backdrop)
        self.boltFlashBackdrop = backdrop

        let glowShape = CAShapeLayer()
        glowShape.strokeColor = UIColor(rgb: 0x48CAE4).cgColor
        glowShape.fillColor = UIColor.clear.cgColor
        glowShape.lineWidth = 4.2
        glowShape.lineCap = .round
        glowShape.lineJoin = .round
        glowShape.shadowColor = UIColor(rgb: 0x00F5FF).cgColor
        glowShape.shadowRadius = 12.0
        glowShape.shadowOpacity = 1.0
        glowShape.shadowOffset = .zero
        glowShape.opacity = 0.0
        self.layer.addSublayer(glowShape)
        self.boltLayer = glowShape

        let coreShape = CAShapeLayer()
        coreShape.strokeColor = UIColor.white.cgColor
        coreShape.fillColor = UIColor.clear.cgColor
        coreShape.lineWidth = 1.6
        coreShape.lineCap = .round
        coreShape.lineJoin = .round
        coreShape.opacity = 0.0
        self.layer.addSublayer(coreShape)
        self.boltCoreLayer = coreShape

        self.boltTimer = Foundation.Timer.scheduledTimer(withTimeInterval: 1.55, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            self.flashBolt()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.flashBolt()
        }
    }

    private func flashBolt() {
        guard let glowShape = self.boltLayer,
              let coreShape = self.boltCoreLayer,
              self.bounds.width > 40.0,
              self.bounds.height > 40.0 else {
            return
        }
        let path = UIBezierPath()
        var x = CGFloat.random(in: self.bounds.width * 0.16 ... self.bounds.width * 0.84)
        var y: CGFloat = 0.0
        path.move(to: CGPoint(x: x, y: y))
        let steps = 8
        let dy = self.bounds.height / CGFloat(steps)
        for step in 0 ..< steps {
            let nextX = max(10.0, min(self.bounds.width - 10.0, x + CGFloat.random(in: -30.0 ... 30.0)))
            let nextY = y + dy
            path.addLine(to: CGPoint(x: nextX, y: nextY))
            if step == 2 || step == 4 || (step == 3 && Bool.random()) {
                let branchDir: CGFloat = Bool.random() ? 1.0 : -1.0
                var bx = nextX
                var by = nextY
                for _ in 0 ..< 3 {
                    path.move(to: CGPoint(x: bx, y: by))
                    bx = max(6.0, min(self.bounds.width - 6.0, bx + branchDir * CGFloat.random(in: 12.0 ... 26.0)))
                    by += dy * CGFloat.random(in: 0.55 ... 0.85)
                    path.addLine(to: CGPoint(x: bx, y: by))
                }
                path.move(to: CGPoint(x: nextX, y: nextY))
            }
            x = nextX
            y = nextY
        }
        glowShape.path = path.cgPath
        coreShape.path = path.cgPath

        let flash = CAKeyframeAnimation(keyPath: "opacity")
        flash.values = [0.0, 1.0, 0.22, 0.96, 0.0]
        flash.keyTimes = [0.0, 0.10, 0.26, 0.42, 1.0]
        flash.duration = 0.46
        glowShape.add(flash, forKey: "boltGlowFlash")
        coreShape.add(flash, forKey: "boltCoreFlash")

        if let backdrop = self.boltFlashBackdrop {
            let skyFlash = CAKeyframeAnimation(keyPath: "opacity")
            skyFlash.values = [0.0, 0.85, 0.15, 0.65, 0.0]
            skyFlash.keyTimes = [0.0, 0.10, 0.26, 0.42, 1.0]
            skyFlash.duration = 0.48
            backdrop.add(skyFlash, forKey: "skyFlash")
        }
    }

    private func setupMatrix() {
        let glyphs = ["0", "1", "ｱ", "ｲ", "ｳ", "ｴ", "ｵ", "ｶ", "ｷ", "ｸ", "ｹ", "ｺ", "7", "9"]
        for i in 0 ..< 18 {
            let isForeground = (i % 2 == 0)
            let lbl = UILabel()
            lbl.font = UIFont.monospacedSystemFont(ofSize: isForeground ? 11.5 : 9.0, weight: isForeground ? .bold : .medium)
            lbl.textColor = isForeground
                ? UIColor(rgb: 0x38FF88).withAlphaComponent(0.78)
                : UIColor(rgb: 0x00B84C).withAlphaComponent(0.42)
            lbl.numberOfLines = 0
            let len = isForeground ? 7 : 5
            lbl.text = (0 ..< len).map { _ in glyphs.randomElement() ?? "1" }.joined(separator: "\n")
            lbl.sizeToFit()
            lbl.tag = i
            self.addSubview(lbl)
            self.matrixLabels.append(lbl)
        }
    }

    private func layoutEmitter(_ emitter: CAEmitterLayer) {
        emitter.frame = self.bounds
        let id = self.activeEffectId
        if id == "fireflies" || id == "aurora" || id == "neon" || id == "stars" {
            emitter.emitterPosition = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
            emitter.emitterSize = CGSize(width: max(1.0, self.bounds.width), height: max(1.0, self.bounds.height))
        } else if id == "fire" {
            emitter.emitterPosition = CGPoint(x: self.bounds.midX, y: self.bounds.height + 4.0)
            emitter.emitterSize = CGSize(width: max(1.0, self.bounds.width), height: 2.0)
        } else {
            emitter.emitterPosition = CGPoint(x: self.bounds.midX, y: -8.0)
            emitter.emitterSize = CGSize(width: max(1.0, self.bounds.width * 1.1), height: 2.0)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let bg = self.backgroundEmitter {
            self.layoutEmitter(bg)
        }
        if let fg = self.foregroundEmitter {
            self.layoutEmitter(fg)
        }
        self.auroraPrimaryLayer?.frame = self.bounds.insetBy(dx: -20.0, dy: -20.0)
        self.auroraSecondaryLayer?.frame = self.bounds.insetBy(dx: -12.0, dy: -12.0)
        self.neonGradient?.frame = self.bounds
        self.boltFlashBackdrop?.frame = self.bounds
        self.boltLayer?.frame = self.bounds
        self.boltCoreLayer?.frame = self.bounds
        if !self.matrixLabels.isEmpty && self.bounds.width > 20.0 {
            let step = self.bounds.width / CGFloat(self.matrixLabels.count)
            for (idx, lbl) in self.matrixLabels.enumerated() {
                let x = CGFloat(idx) * step + 2.0
                lbl.frame = CGRect(x: x, y: -lbl.bounds.height, width: 16.0, height: lbl.bounds.height)
                if lbl.layer.animation(forKey: "fall") == nil {
                    let isFg = (idx % 2 == 0)
                    let anim = CABasicAnimation(keyPath: "position.y")
                    anim.fromValue = -lbl.bounds.height
                    anim.toValue = self.bounds.height + lbl.bounds.height
                    anim.duration = isFg ? Double.random(in: 2.0 ... 3.5) : Double.random(in: 3.4 ... 5.2)
                    anim.beginTime = CACurrentMediaTime() + Double.random(in: 0.0 ... 2.2)
                    anim.repeatCount = .infinity
                    lbl.layer.add(anim, forKey: "fall")
                }
            }
        }
    }
}

internal final class MTAvatarFrameRingView: UIView {
    private let gradientLayer = CAGradientLayer()
    private let maskLayer = CAShapeLayer()
    private var activeFrameId: String = "none"

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.backgroundColor = .clear
        self.gradientLayer.type = .conic
        self.gradientLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        self.gradientLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        self.maskLayer.fillColor = UIColor.clear.cgColor
        self.maskLayer.strokeColor = UIColor.white.cgColor
        self.maskLayer.lineWidth = 4.5
        self.gradientLayer.mask = self.maskLayer
        self.layer.addSublayer(self.gradientLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(frameId: String) {
        if frameId == self.activeFrameId { return }
        self.activeFrameId = frameId
        guard let spec = MTDiscordProfileStore.avatarFrames.first(where: { $0.id == frameId }),
              !spec.colors.isEmpty else {
            self.isHidden = true
            self.gradientLayer.removeAllAnimations()
            return
        }
        self.isHidden = false
        self.gradientLayer.colors = spec.colors.map { $0.cgColor }
        self.layer.shadowColor = (spec.colors.first ?? UIColor.cyan).cgColor
        self.layer.shadowRadius = 7.0
        self.layer.shadowOpacity = 0.85
        self.layer.shadowOffset = .zero

        self.gradientLayer.removeAnimation(forKey: "spin")
        if !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled {
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0.0
            spin.toValue = Double.pi * 2.0
            spin.duration = (frameId == "glitch") ? 1.6 : 4.2
            spin.repeatCount = .infinity
            self.gradientLayer.add(spin, forKey: "spin")
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.gradientLayer.frame = self.bounds
        let inset = self.maskLayer.lineWidth / 2.0 + 1.0
        self.maskLayer.frame = self.bounds
        self.maskLayer.path = UIBezierPath(ovalIn: self.bounds.insetBy(dx: inset, dy: inset)).cgPath
    }
}

// MARK: - Profile Header & Info Hook Integration

private enum MTBannerVerticalMode {
    case smartBlur
    case topCrop
    case centerCrop
}

private enum MTDiscordBannerProcessor {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false, .cacheIntermediates: false])
    private static let headerDisplayCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 3
        cache.totalCostLimit = 10 * 1024 * 1024
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil) { _ in
            cache.removeAllObjects()
        }
        return cache
    }()

    static func clearDisplayCache() {
        self.headerDisplayCache.removeAllObjects()
    }

    static func normalizedOrientationImage(_ image: UIImage) -> UIImage {
        guard image.size.width > 0.0, image.size.height > 0.0 else {
            return image
        }
        let maxSide: CGFloat = 2048.0
        let pxW = image.size.width * image.scale
        let pxH = image.size.height * image.scale
        let longest = max(pxW, pxH)
        if image.imageOrientation == .up && longest <= maxSide {
            return image
        }
        let ratio = longest > maxSide ? (maxSide / longest) : 1.0
        let targetSize = CGSize(
            width: max(1.0, (pxW * ratio).rounded()),
            height: max(1.0, (pxH * ratio).rounded())
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    static func isPortrait(_ image: UIImage) -> Bool {
        let norm = self.normalizedOrientationImage(image)
        guard norm.size.width > 0.0, norm.size.height > 0.0 else { return false }
        return norm.size.height > norm.size.width * 1.05
    }

    static func displayBannerImage(from image: UIImage) -> UIImage {
        let norm = self.normalizedOrientationImage(image)
        if self.isPortrait(norm) {
            return self.makeSmartVerticalComposite(from: norm)
        }
        return norm
    }

    static func makeSmartVerticalComposite(from image: UIImage, targetAspect: CGFloat = 1.65) -> UIImage {
        let source = self.normalizedOrientationImage(image)
        let srcW = max(1.0, source.size.width)
        let srcH = max(1.0, source.size.height)
        let canvasW: CGFloat = 1120.0
        let canvasH: CGFloat = (canvasW / max(1.2, targetAspect)).rounded()
        let canvasSize = CGSize(width: canvasW, height: canvasH)
        let canvasRect = CGRect(origin: .zero, size: canvasSize)

        let bgScale = max(canvasW / srcW, canvasH / srcH)
        let bgDrawSize = CGSize(width: srcW * bgScale, height: srcH * bgScale)
        let bgDrawRect = CGRect(
            x: (canvasW - bgDrawSize.width) / 2.0,
            y: (canvasH - bgDrawSize.height) / 2.0,
            width: bgDrawSize.width,
            height: bgDrawSize.height
        )
        let bgFormat = UIGraphicsImageRendererFormat()
        bgFormat.scale = 1.0
        bgFormat.opaque = true
        let bgBase = UIGraphicsImageRenderer(size: canvasSize, format: bgFormat).image { _ in
            UIColor(rgb: 0x10131C).setFill()
            UIRectFill(canvasRect)
            source.draw(in: bgDrawRect)
        }

        var blurredBg: UIImage = bgBase
        if let ciInput = CIImage(image: bgBase),
           let filter = CIFilter(name: "CIGaussianBlur") {
            let clamped = ciInput.clampedToExtent()
            filter.setValue(clamped, forKey: kCIInputImageKey)
            filter.setValue(28.0, forKey: kCIInputRadiusKey)
            if let output = filter.outputImage {
                let cropped = output.cropped(to: ciInput.extent)
                if let cg = self.ciContext.createCGImage(cropped, from: ciInput.extent) {
                    blurredBg = UIImage(cgImage: cg)
                }
            }
        }

        let fgAspect = srcW / srcH
        var cardH = canvasH * 0.90
        var cardW = cardH * fgAspect
        let maxCardW = canvasW * 0.72
        if cardW > maxCardW {
            cardW = maxCardW
            cardH = cardW / max(0.01, fgAspect)
        }
        let cardRect = CGRect(
            x: ((canvasW - cardW) / 2.0).rounded(),
            y: ((canvasH - cardH) / 2.0).rounded(),
            width: cardW.rounded(),
            height: cardH.rounded()
        )

        let outFormat = UIGraphicsImageRendererFormat()
        outFormat.scale = 1.0
        outFormat.opaque = true
        return UIGraphicsImageRenderer(size: canvasSize, format: outFormat).image { ctx in
            blurredBg.draw(in: canvasRect)
            UIColor.black.withAlphaComponent(0.32).setFill()
            ctx.fill(canvasRect)

            let cardPath = UIBezierPath(roundedRect: cardRect, cornerRadius: 24.0)
            ctx.cgContext.saveGState()
            cardPath.addClip()
            source.draw(in: cardRect)
            ctx.cgContext.restoreGState()

            UIColor.white.withAlphaComponent(0.24).setStroke()
            cardPath.lineWidth = 2.0
            cardPath.stroke()
        }
    }

    static func downscaleToMaxDimension(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let norm = self.normalizedOrientationImage(image)
        let pxW = norm.size.width * norm.scale
        let pxH = norm.size.height * norm.scale
        let maxSide = max(pxW, pxH)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let targetSize: CGSize
        if maxSide > maxDimension && maxSide > 0.0 {
            let factor = maxDimension / maxSide
            targetSize = CGSize(width: max(1.0, (pxW * factor).rounded()), height: max(1.0, (pxH * factor).rounded()))
        } else {
            targetSize = CGSize(width: max(1.0, pxW.rounded()), height: max(1.0, pxH.rounded()))
        }
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            UIColor.black.setFill()
            UIRectFill(CGRect(origin: .zero, size: targetSize))
            norm.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    static func renderNormalizedBannerData(from image: UIImage, verticalMode: MTBannerVerticalMode) -> Data? {
        return autoreleasepool {
            let norm = self.normalizedOrientationImage(image)
            guard norm.size.width > 1.0, norm.size.height > 1.0 else { return nil }
            if self.isPortrait(norm) {
                switch verticalMode {
                case .smartBlur:
                    return self.makeSmartVerticalComposite(from: norm, targetAspect: 1.65).jpegData(compressionQuality: 0.91)
                case .topCrop, .centerCrop:
                    let full = self.downscaleToMaxDimension(norm, maxDimension: 3840.0)
                    guard let cg = full.cgImage else {
                        return full.jpegData(compressionQuality: 0.91)
                    }
                    let srcW = CGFloat(cg.width)
                    let srcH = CGFloat(cg.height)
                    let cropH = min(srcH, max(1.0, (srcW / 1.65).rounded()))
                    let cropY: CGFloat = (verticalMode == .topCrop) ? 0.0 : max(0.0, ((srcH - cropH) / 2.0).rounded())
                    let cropRect = CGRect(x: 0.0, y: cropY, width: srcW, height: cropH)
                    if let cropped = cg.cropping(to: cropRect) {
                        return UIImage(cgImage: cropped).jpegData(compressionQuality: 0.92)
                    }
                    return full.jpegData(compressionQuality: 0.91)
                }
            }
            return self.downscaleToMaxDimension(norm, maxDimension: 3840.0).jpegData(compressionQuality: 0.92)
        }
    }

    static func cachedHeaderDisplayImage(from url: URL) -> UIImage? {
        return self.headerDisplayCache.object(forKey: url.path as NSString)
    }

    static func loadHeaderDisplayImage(from url: URL) -> UIImage? {
        let key = url.path as NSString
        if let cached = self.headerDisplayCache.object(forKey: key) {
            return cached
        }
        return autoreleasepool {
            let decoded: UIImage?
            if let src = CGImageSourceCreateWithURL(url as CFURL, nil) {
                let opts: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: 1440
                ]
                if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
                    decoded = UIImage(cgImage: cg)
                } else {
                    decoded = self.loadImage(from: url)
                }
            } else {
                decoded = self.loadImage(from: url)
            }
            guard let raw = decoded else { return nil }
            let finalImg = self.displayBannerImage(from: raw)
            let cost = Int(finalImg.size.width * finalImg.size.height * finalImg.scale * finalImg.scale * 4.0)
            self.headerDisplayCache.setObject(finalImg, forKey: key, cost: max(1, cost))
            return finalImg
        }
    }

    static func loadImage(from url: URL) -> UIImage? {
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil) {
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048
            ]
            if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
                return UIImage(cgImage: cg)
            }
        }
        if let img = UIImage(contentsOfFile: url.path) {
            return self.normalizedOrientationImage(img)
        }
        if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
            return self.normalizedOrientationImage(img)
        }
        return nil
    }
}

private final class MTDiscordHeaderOverlay {
    private static var assocKey: UInt8 = 0
    private static let syncThrottleLock = NSLock()
    private static var lastOwnSyncAt: [Int64: TimeInterval] = [:]

    private weak var hostView: UIView?
    private var isProfileV2Host: Bool = false
    private weak var avatarView: UIView?
    private weak var bannerContainer: UIView?
    private var peerId: PeerId?
    private var lastWidth: CGFloat = 0.0
    private var lastSyncedPeerId: PeerId?
    private var lastAppliedBannerRect: CGRect = .zero
    private var lastAppliedBannerHidden: Bool = true
    private var lastAppliedEffectId: String = "none"
    private var lastAppliedFrameId: String = "none"

    private var bannerImageView: UIImageView?
    private var bannerScrimLayer: CAGradientLayer?
    private var loadedBannerFile: String = ""
    private var effectView: MTDiscordProfileEffectView?
    private var avatarFrameView: MTAvatarFrameRingView?
    private var disposable: Disposable?

    private init(hostView: UIView) {
        self.hostView = hostView
        self.disposable = (MTDiscordProfileStore.shared.revisionSignal
        |> deliverOnMainQueue).start(next: { [weak self] _ in
            self?.refresh()
        })
    }

    deinit {
        self.disposable?.dispose()
    }

    private static func scheduleOwnSyncThrottled(peerId: PeerId) {
        let now = Date().timeIntervalSince1970
        let key = peerId.toInt64()
        Self.syncThrottleLock.lock()
        if let prev = Self.lastOwnSyncAt[key], now - prev < 30.0 {
            Self.syncThrottleLock.unlock()
            return
        }
        Self.lastOwnSyncAt[key] = now
        Self.syncThrottleLock.unlock()
        DispatchQueue.main.async {
            MTDiscordProfileStore.shared.syncOwnVisualProfileIfNeeded(for: peerId)
        }
    }

    static func update(_ header: MTPeerInfoHeader) {
        if header.isSettings {
            MTDiscordProfileStore.shared.activeAccountPeerId = header.context.account.peerId
        }
        let resolvedPeerId: PeerId? = header.peer?.id ?? (header.isSettings ? header.context.account.peerId : nil)
        guard let peerId = resolvedPeerId else { return }

        let targetHost = header.resolvedHostView
        let assocHost = header.associationObject
        let existingOverlay = objc_getAssociatedObject(assocHost, &MTDiscordHeaderOverlay.assocKey) as? MTDiscordHeaderOverlay

        if !MTProfileVisibilitySettings.showDiscordHeader.value {
            if let existingOverlay {
                existingOverlay.tearDown()
                objc_setAssociatedObject(assocHost, &MTDiscordHeaderOverlay.assocKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            }
            return
        }

        // Fast zero-allocation path for standard profiles with no custom banner, effect, or avatar frame.
        if existingOverlay == nil {
            let stored = MTDiscordProfileStore.shared.profile(for: peerId)
            let hasBanner = stored.flatMap { MTDiscordProfileStore.shared.bannerFileURL(for: $0) } != nil
            let hasEffect = stored.map { !$0.effectId.isEmpty && $0.effectId != "none" } ?? false
            let hasFrame = stored.map { !$0.avatarFrameId.isEmpty && $0.avatarFrameId != "none" } ?? false
            if !hasBanner && !hasEffect && !hasFrame {
                if header.isSettings || peerId == header.context.account.peerId {
                    MTDiscordProfileStore.shared.activeAccountPeerId = header.context.account.peerId
                    Self.scheduleOwnSyncThrottled(peerId: peerId)
                }
                return
            }
        }

        let overlay: MTDiscordHeaderOverlay
        if let existingOverlay {
            overlay = existingOverlay
        } else {
            overlay = MTDiscordHeaderOverlay(hostView: targetHost)
            objc_setAssociatedObject(assocHost, &MTDiscordHeaderOverlay.assocKey, overlay, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        overlay.hostView = targetHost
        overlay.isProfileV2Host = header.hostView != nil
        overlay.avatarView = header.avatarView
        overlay.peerId = peerId
        overlay.lastWidth = header.width
        if let bg = header.backgroundContainerView {
            overlay.bannerContainer = bg
        }
        if overlay.lastSyncedPeerId != peerId {
            overlay.lastSyncedPeerId = peerId
            if header.isSettings || peerId == header.context.account.peerId {
                MTDiscordProfileStore.shared.activeAccountPeerId = header.context.account.peerId
                Self.scheduleOwnSyncThrottled(peerId: peerId)
            } else {
                DispatchQueue.main.async {
                    MTDiscordProfileStore.shared.checkGlobalProfile(for: peerId)
                }
            }
        }
        overlay.refresh()
    }

    private func tearDown() {
        self.disposable?.dispose()
        self.disposable = nil
        self.bannerImageView?.removeFromSuperview()
        self.bannerImageView = nil
        self.bannerScrimLayer = nil
        self.loadedBannerFile = ""
        self.effectView?.configure(effectId: "none")
        self.effectView?.removeFromSuperview()
        self.effectView = nil
        self.avatarFrameView?.removeFromSuperview()
        self.avatarFrameView = nil
        self.lastAppliedBannerRect = .zero
        self.lastAppliedBannerHidden = true
        self.lastAppliedEffectId = "none"
        self.lastAppliedFrameId = "none"
    }

    private func refresh() {
        guard let hostView = self.hostView, let peerId = self.peerId else { return }
        let profile = MTDiscordProfileStore.shared.profile(for: peerId)

        guard let anchor = self.bannerContainer,
              anchor.bounds.width.isFinite,
              anchor.bounds.height.isFinite,
              anchor.frame.maxY.isFinite else {
            if self.bannerImageView != nil {
                self.bannerImageView?.removeFromSuperview()
                self.bannerImageView = nil
                self.bannerScrimLayer = nil
                self.loadedBannerFile = ""
            }
            if self.effectView != nil {
                self.effectView?.configure(effectId: "none")
                self.effectView?.removeFromSuperview()
                self.effectView = nil
            }
            return
        }

        // 1. 4K Banner Image — full-bleed inside `backgroundBannerView` (`anchor`) behind avatar,
        //    title, status, Telegram music and header buttons (scroll-safe: zero re-entrant layout churn).
        let visibleHeight: CGFloat
        let shouldHideBanner: Bool
        let bannerRect: CGRect
        if self.isProfileV2Host {
            visibleHeight = max(0.0, anchor.bounds.height)
            shouldHideBanner = anchor.bounds.width < 40.0 || visibleHeight < 20.0
            bannerRect = anchor.bounds
        } else {
            visibleHeight = max(0.0, anchor.frame.maxY)
            shouldHideBanner = anchor.bounds.width < 40.0 || visibleHeight < 20.0
            bannerRect = CGRect(
                x: 0.0,
                y: anchor.bounds.height - visibleHeight,
                width: anchor.bounds.width,
                height: visibleHeight
            )
        }
        let rectChanged = !bannerRect.equalTo(self.lastAppliedBannerRect)
        let hiddenChanged = (shouldHideBanner != self.lastAppliedBannerHidden)

        if let profile,
           let bannerUrl = MTDiscordProfileStore.shared.bannerFileURL(for: profile) {
            let iv: UIImageView
            var isNewView = false
            if let existing = self.bannerImageView {
                iv = existing
            } else {
                iv = UIImageView()
                iv.contentMode = .scaleAspectFill
                iv.clipsToBounds = true
                iv.isUserInteractionEnabled = false
                let scrim = CAGradientLayer()
                scrim.colors = [
                    UIColor.black.withAlphaComponent(0.28).cgColor,
                    UIColor.black.withAlphaComponent(0.10).cgColor,
                    UIColor.black.withAlphaComponent(0.58).cgColor
                ]
                scrim.locations = [0.0, 0.45, 1.0]
                iv.layer.addSublayer(scrim)
                self.bannerScrimLayer = scrim
                self.bannerImageView = iv
                isNewView = true
            }
            if self.loadedBannerFile != profile.bannerFileName {
                let targetFile = profile.bannerFileName
                let targetPeerId = peerId
                self.loadedBannerFile = targetFile
                if let cached = MTDiscordBannerProcessor.cachedHeaderDisplayImage(from: bannerUrl) {
                    iv.image = cached
                } else {
                    iv.image = nil
                    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                        let decoded = MTDiscordBannerProcessor.loadHeaderDisplayImage(from: bannerUrl)
                        DispatchQueue.main.async {
                            guard let self, self.peerId == targetPeerId, self.loadedBannerFile == targetFile else { return }
                            self.bannerImageView?.image = decoded
                        }
                    }
                }
            }
            if iv.superview !== anchor {
                anchor.addSubview(iv)
            } else if anchor.subviews.last !== iv && self.effectView?.superview !== anchor {
                anchor.bringSubviewToFront(iv)
            }
            if isNewView || hiddenChanged || iv.isHidden != shouldHideBanner {
                iv.isHidden = shouldHideBanner
            }
            if !shouldHideBanner && (isNewView || rectChanged || !iv.frame.equalTo(bannerRect)) {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                iv.frame = bannerRect
                self.bannerScrimLayer?.frame = iv.bounds
                CATransaction.commit()
            }
        } else if self.bannerImageView != nil {
            self.bannerImageView?.removeFromSuperview()
            self.bannerImageView = nil
            self.bannerScrimLayer = nil
            self.loadedBannerFile = ""
        }

        // 2. Animated Profile Effect
        let effectId = profile?.effectId ?? "none"
        if effectId != "none" && !effectId.isEmpty {
            let ev: MTDiscordProfileEffectView
            var isNewEffect = false
            if let existing = self.effectView {
                ev = existing
            } else {
                ev = MTDiscordProfileEffectView(frame: .zero)
                ev.clipsToBounds = true
                ev.alpha = 0.65
                self.effectView = ev
                isNewEffect = true
            }
            if ev.superview !== anchor {
                if let bv = self.bannerImageView, bv.superview === anchor {
                    anchor.insertSubview(ev, aboveSubview: bv)
                } else {
                    anchor.insertSubview(ev, at: 0)
                }
            }
            if isNewEffect || hiddenChanged || ev.isHidden != shouldHideBanner {
                ev.isHidden = shouldHideBanner
            }
            if !shouldHideBanner && (isNewEffect || rectChanged || !ev.frame.equalTo(bannerRect)) {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                ev.frame = bannerRect
                CATransaction.commit()
            }
            if isNewEffect || self.lastAppliedEffectId != effectId {
                self.lastAppliedEffectId = effectId
                ev.configure(effectId: effectId)
            }
        } else if self.effectView != nil {
            self.lastAppliedEffectId = "none"
            self.effectView?.configure(effectId: "none")
            self.effectView?.removeFromSuperview()
            self.effectView = nil
        }

        self.lastAppliedBannerRect = bannerRect
        self.lastAppliedBannerHidden = shouldHideBanner

        // 3. Avatar Frame Ring (if configured via Profile FX)
        let frameId = profile?.avatarFrameId ?? "none"
        let hasFrame = frameId != "none" && !frameId.isEmpty
        if hasFrame, let avatarContainer = self.avatarView,
           avatarContainer.bounds.width.isFinite, avatarContainer.bounds.height.isFinite,
           avatarContainer.bounds.width > 1.0, avatarContainer.bounds.height > 1.0 {
            let ring: MTAvatarFrameRingView
            var isNewRing = false
            if let existing = self.avatarFrameView {
                ring = existing
            } else {
                ring = MTAvatarFrameRingView(frame: .zero)
                ring.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                self.avatarFrameView = ring
                isNewRing = true
            }
            if ring.superview !== avatarContainer {
                avatarContainer.addSubview(ring)
            }
            let targetRingFrame = avatarContainer.bounds.insetBy(dx: -5.5, dy: -5.5)
            if isNewRing || !ring.frame.equalTo(targetRingFrame) {
                ring.frame = targetRingFrame
            }
            if isNewRing || self.lastAppliedFrameId != frameId {
                self.lastAppliedFrameId = frameId
                ring.configure(frameId: frameId)
            }
            if ring.isHidden {
                ring.isHidden = false
            }
        } else {
            let avatarRect: CGRect? = hasFrame ? self.locateRoundAvatarFrame(in: hostView, headerWidth: self.lastWidth) : nil
            if hasFrame, let avatarRect, avatarRect.width.isFinite, avatarRect.height.isFinite {
                let ring: MTAvatarFrameRingView
                var isNewRing = false
                if let existing = self.avatarFrameView {
                    ring = existing
                } else {
                    ring = MTAvatarFrameRingView(frame: .zero)
                    self.avatarFrameView = ring
                    isNewRing = true
                }
                if ring.superview !== hostView {
                    hostView.addSubview(ring)
                }
                let targetRingFrame = avatarRect.insetBy(dx: -5.5, dy: -5.5)
                if isNewRing || !ring.frame.equalTo(targetRingFrame) {
                    ring.frame = targetRingFrame
                }
                if isNewRing || self.lastAppliedFrameId != frameId {
                    self.lastAppliedFrameId = frameId
                    ring.configure(frameId: frameId)
                }
                if ring.isHidden {
                    ring.isHidden = false
                }
            } else {
                self.lastAppliedFrameId = "none"
                self.avatarFrameView?.isHidden = true
            }
        }
    }

    private func locateRoundAvatarFrame(in root: UIView, headerWidth: CGFloat) -> CGRect? {
        guard headerWidth > 100.0 else { return nil }
        let centerX = headerWidth / 2.0
        var best: CGRect?
        func scan(_ view: UIView, depth: Int) {
            if depth > 4 || view.isHidden || view.alpha < 0.25 { return }
            if view is MTDiscordProfileEffectView || view is MTAvatarFrameRingView || view === self.bannerImageView { return }
            let rect = view.convert(view.bounds, to: root)
            let w = rect.width
            let h = rect.height
            if w >= 72.0 && w <= 128.0 && abs(w - h) <= 4.0 && abs(rect.midX - centerX) <= 12.0 && rect.minY >= 10.0 && rect.minY <= 180.0 {
                if view.layer.cornerRadius >= w * 0.35 || view.clipsToBounds {
                    best = rect
                    return
                }
            }
            for sub in view.subviews {
                scan(sub, depth: depth + 1)
                if best != nil { return }
            }
        }
        scan(root, depth: 0)
        return best
    }
}

// MARK: - Public Feature Entry Point

public enum MTMediaTokDiscordProfile {
    static func register() {
        MTPeerInfoHooks.hasHeaderBackground.register({ peerId in
            guard MTProfileVisibilitySettings.showDiscordHeader.value else {
                return false
            }
            guard let profile = MTDiscordProfileStore.shared.profile(for: peerId) else {
                return false
            }
            if MTDiscordProfileStore.shared.bannerFileURL(for: profile) != nil {
                return true
            }
            return !profile.effectId.isEmpty && profile.effectId != "none"
        })

        MTPeerInfoHooks.headerDidLayout.register({ header in
            MTDiscordHeaderOverlay.update(header)
        }, order: 120)

        MTPeerInfoHooks.integrationCards.register({ info in
            return MTMediaTokDiscordProfile.integrationCards(info)
        }, order: 120)

        MTPeerInfoHooks.menuItems.register({ info in
            return MTMediaTokDiscordProfile.profileMenuItems(info)
        }, order: 70)

        MTProfileBanner4kHooks.hasPeerBanner.register({ peerId in
            guard let profile = MTDiscordProfileStore.shared.profile(for: peerId) else {
                return false
            }
            return MTDiscordProfileStore.shared.bannerFileURL(for: profile) != nil
        })

        MTProfileBanner4kHooks.presentPeerBannerPicker.register({ context, peerId, controller in
            MTMediaTokDiscordProfile.pickAndSaveBannerDirectly(context: context, peerId: peerId, from: controller)
        })

        MTProfileBanner4kHooks.removePeerBanner.register({ context, peerId, controller in
            MTMediaTokDiscordProfile.removeBannerDirectly(context: context, peerId: peerId, from: controller)
        })

        MTProfileBanner4kHooks.presentPeerAppearanceEditor.register({ context, peerId, controller in
            let isOwn = (peerId == context.account.peerId)
            MTMediaTokDiscordProfile.presentEditor(context: context, peerId: peerId, isOwn: isOwn, onDone: {
                MTPeerInfoHooks.requestSafeLayout(controller)
                MTPeerInfoHooks.invalidateLayout()
            })
        })

        MTMemoryHooks.registerPurger({ aggressive in
            MTDiscordBannerProcessor.clearDisplayCache()
            if aggressive {
                MTConnectionResolvers.shared.clearMemoryCaches()
                MTExternalLiveActivityFetcher.shared.clearCache()
            }
        })
    }

    static func collectSyncedConnections(for peerId: PeerId, profile: MTDiscordProfileData? = nil) -> [MTWorkerSyncedConnection] {
        let prof = profile ?? MTDiscordProfileStore.shared.profile(for: peerId) ?? MTDiscordProfileData()
        let savedList = MTDiscordConnectionsStore.all(for: peerId)
        let savedById = Dictionary(uniqueKeysWithValues: savedList.map { ($0.id, $0) })

        let basePairs: [(String, String)] = [
            ("steam", prof.steamInput),
            ("spotify", prof.spotifyInput),
            ("discord", prof.discordTag),
            ("github", prof.githubInput),
            ("anilist", prof.aniListInput),
            ("shikimori", prof.shikimoriInput),
            ("twitch", prof.twitchInput),
            ("youtube", prof.youtubeInput),
            ("tiktok", prof.tiktokInput),
            ("roblox", prof.robloxInput),
            ("kick", prof.kickInput),
            ("lastfm", prof.musicServiceKind == "lastfm" ? prof.musicServiceUser : "")
        ]

        var synced: [MTWorkerSyncedConnection] = []
        var seen = Set<String>()
        for (id, rawVal) in basePairs {
            let stored = savedById[id]
            let handle = (stored?.handle.isEmpty == false ? stored?.handle : nil) ?? rawVal
            let trimmed = handle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(id).inserted else { continue }
            var pUrl = stored?.profileUrl ?? ""
            if pUrl.isEmpty, let norm = MTMediaTokCoreLogic.normalizeConnection(platform: id, raw: trimmed) {
                pUrl = norm.url.absoluteString
            }
            synced.append(MTWorkerSyncedConnection(
                id: id,
                handle: trimmed,
                profileUrl: pUrl,
                verified: stored?.verified ?? true,
                showOnProfile: stored?.showOnProfile ?? true,
                showActivity: stored?.showActivity ?? true
            ))
        }
        for stored in savedList {
            let trimmed = stored.handle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(stored.id).inserted else { continue }
            var pUrl = stored.profileUrl
            if pUrl.isEmpty, let norm = MTMediaTokCoreLogic.normalizeConnection(platform: stored.id, raw: trimmed) {
                pUrl = norm.url.absoluteString
            }
            synced.append(MTWorkerSyncedConnection(
                id: stored.id,
                handle: trimmed,
                profileUrl: pUrl,
                verified: stored.verified,
                showOnProfile: stored.showOnProfile,
                showActivity: stored.showActivity
            ))
        }
        return synced
    }

    static func syncOwnConnectionsToWorker(peerId: PeerId, liveActivity: MTLiveActivityPayload? = nil) {
        guard let dialogId = MTDiscordProfileStore.globalDialogId(for: peerId), dialogId > 0 else {
            return
        }
        let synced = MTMediaTokDiscordProfile.collectSyncedConnections(for: peerId)
        MTWorkerIntegrationsSync.shared.publish(dialogId: dialogId, connections: synced, liveActivity: liveActivity)
    }

    private static var lastCheckedGlobalAt: [Int64: TimeInterval] = [:]

    private static func integrationCards(_ info: MTPeerInfoContext) -> [MTPeerInfoIntegrationCard] {
        guard MTProfileVisibilitySettings.showIntegrations.value else {
            return []
        }
        let peerId = info.peer.id
        let isOwn = (peerId == info.context.account.peerId)
        MTDiscordProfileStore.shared.activeAccountPeerId = info.context.account.peerId
        weak let controller = info.controller
        let nowTs = Date().timeIntervalSince1970
        let peerRawKey = peerId.toInt64()
        let dialogId = MTDiscordProfileStore.globalDialogId(for: peerId)
        if nowTs - (MTMediaTokDiscordProfile.lastCheckedGlobalAt[peerRawKey] ?? 0) >= 8.0 {
            MTMediaTokDiscordProfile.lastCheckedGlobalAt[peerRawKey] = nowTs
            DispatchQueue.main.async {
                MTDiscordProfileStore.shared.checkGlobalProfile(for: peerId) {
                    MTPeerInfoHooks.requestSafeLayout(controller)
                    MTPeerInfoHooks.invalidateLayout()
                }
                if let dialogId, dialogId > 0 {
                    MTWorkerIntegrationsSync.shared.fetchIfNeeded(dialogId: dialogId) {
                        MTPeerInfoHooks.requestSafeLayout(controller)
                        MTPeerInfoHooks.invalidateLayout()
                    }
                }
            }
        }
        let workerPayload = dialogId.flatMap { MTWorkerIntegrationsSync.shared.cachedPayload(for: $0) }
        let workerConnMap = Dictionary(uniqueKeysWithValues: (workerPayload?.connections ?? []).map { ($0.id, $0) })

        let profile = MTDiscordProfileStore.shared.profile(for: peerId) ?? MTDiscordProfileData()

        let shouldShowConnection: (String) -> Bool = { id in
            if isOwn {
                return MTDiscordConnectionsStore.shouldShowInProfile(id, peerId: peerId)
            }
            if let remote = workerConnMap[id] {
                return remote.showOnProfile
            }
            return MTDiscordConnectionsStore.shouldShowInProfile(id, peerId: peerId)
        }
        let shouldShowActivity: (String) -> Bool = { id in
            if isOwn {
                return MTDiscordConnectionsStore.shouldShowActivity(id, peerId: peerId)
            }
            if let remote = workerConnMap[id] {
                return remote.showOnProfile && remote.showActivity
            }
            return MTDiscordConnectionsStore.shouldShowActivity(id, peerId: peerId)
        }
        let isConnVerified: (String) -> Bool = { id in
            if let local = MTDiscordConnectionsStore.item(for: id, peerId: peerId) {
                return local.verified
            }
            if let remote = workerConnMap[id] {
                return remote.verified
            }
            return true
        }

        var activityCards: [MTPeerInfoIntegrationCard] = []
        var cards: [MTPeerInfoIntegrationCard] = []
        var seenCardIds = Set<String>()
        let context = info.context

        // 1. Live Activity: Spotify (own Keychain token OR remote Worker-synced live activity)
        var ownLiveActivityForSync: MTLiveActivityPayload?
        if isOwn && shouldShowActivity("spotify") {
            if let spotifyLive = MTSpotifyLiveActivityFetcher.shared.currentActivity(onUpdate: { updatedTrack in
                MTMediaTokDiscordProfile.syncOwnConnectionsToWorker(peerId: peerId, liveActivity: updatedTrack)
                MTPeerInfoHooks.requestSafeLayout(controller)
                MTPeerInfoHooks.invalidateLayout()
            }) {
                ownLiveActivityForSync = spotifyLive
                let extUrl = URL(string: spotifyLive.externalUrl) ?? URL(string: "https://open.spotify.com/")!
                activityCards.append(MTPeerInfoIntegrationCard(
                    id: "live.spotify",
                    platform: "spotify",
                    username: spotifyLive.title,
                    isVerified: true,
                    memberSinceText: spotifyLive.subtitle.isEmpty ? "Spotify" : spotifyLive.subtitle,
                    isLiveActivity: true,
                    activityHeader: spotifyLive.header,
                    activityArtworkURL: spotifyLive.artworkUrl.isEmpty ? nil : spotifyLive.artworkUrl,
                    activityProgress: spotifyLive.progress,
                    activityElapsedText: spotifyLive.elapsedText.isEmpty ? nil : spotifyLive.elapsedText,
                    activityDurationText: spotifyLive.durationText.isEmpty ? nil : spotifyLive.durationText,
                    activityAccentHex: spotifyLive.accentHex,
                    action: { UIApplication.shared.open(extUrl, options: [:], completionHandler: nil) },
                    longTapAction: { MTMediaTokDiscordProfile.copyAndToast("\(spotifyLive.title) — \(spotifyLive.subtitle)", context: context, controller: controller) }
                ))
            }
        } else if !isOwn, let remoteAct = workerPayload?.liveActivity,
                  !remoteAct.title.isEmpty,
                  Int64(Date().timeIntervalSince1970) - remoteAct.updatedAt < 600,
                  shouldShowActivity(remoteAct.platform) {
            let extUrl = URL(string: remoteAct.externalUrl)
            activityCards.append(MTPeerInfoIntegrationCard(
                id: "live.remote.\(remoteAct.platform)",
                platform: remoteAct.platform,
                username: remoteAct.title,
                isVerified: true,
                memberSinceText: remoteAct.subtitle.isEmpty ? remoteAct.platform.capitalized : remoteAct.subtitle,
                isLiveActivity: true,
                activityHeader: remoteAct.header.isEmpty ? remoteAct.platform.uppercased() : remoteAct.header,
                activityArtworkURL: remoteAct.artworkUrl.isEmpty ? nil : remoteAct.artworkUrl,
                activityProgress: remoteAct.progress,
                activityElapsedText: remoteAct.elapsedText.isEmpty ? nil : remoteAct.elapsedText,
                activityDurationText: remoteAct.durationText.isEmpty ? nil : remoteAct.durationText,
                activityAccentHex: remoteAct.accentHex,
                action: extUrl.map { u in { UIApplication.shared.open(u, options: [:], completionHandler: nil) } },
                longTapAction: { MTMediaTokDiscordProfile.copyAndToast(remoteAct.title, context: context, controller: controller) }
            ))
        }

        let effectiveSteam = !profile.steamInput.isEmpty ? profile.steamInput : (workerConnMap["steam"]?.handle ?? "")
        if !effectiveSteam.isEmpty && shouldShowConnection("steam"),
           let steam = MTConnectionResolvers.shared.steamResolved(for: effectiveSteam, onUpdate: {
               MTPeerInfoHooks.requestSafeLayout(controller)
               MTPeerInfoHooks.invalidateLayout()
           }) {
            seenCardIds.insert("steam")
            if let inGame = steam.inGameName, !inGame.isEmpty, shouldShowActivity("steam") {
                activityCards.append(MTPeerInfoIntegrationCard(
                    id: "live.steam",
                    platform: "steam",
                    username: inGame,
                    isVerified: true,
                    memberSinceText: "Steam · \(steam.username)",
                    primaryStatBold: steam.primaryStatBold,
                    primaryStatLabel: steam.primaryStatLabel,
                    isLiveActivity: true,
                    activityHeader: "ИГРАЕТ В STEAM",
                    activityArtworkURL: steam.avatarUrl,
                    activityAccentHex: 0x5865F2,
                    action: { UIApplication.shared.open(steam.profileUrl, options: [:], completionHandler: nil) },
                    longTapAction: { MTMediaTokDiscordProfile.copyAndToast(inGame, context: context, controller: controller) }
                ))
            }
            cards.append(MTPeerInfoIntegrationCard(
                id: "steam",
                platform: "steam",
                username: steam.username,
                isVerified: isConnVerified("steam"),
                memberSinceText: steam.memberSinceText,
                primaryStatBold: steam.primaryStatBold,
                primaryStatLabel: steam.primaryStatLabel,
                secondaryStatBold: steam.secondaryStatBold,
                secondaryStatLabel: steam.secondaryStatLabel,
                action: {
                    UIApplication.shared.open(steam.profileUrl, options: [:], completionHandler: nil)
                },
                longTapAction: {
                    MTMediaTokDiscordProfile.copyAndToast(steam.profileUrl.absoluteString, context: context, controller: controller)
                }
            ))
        }

        let effectiveSpotify = !profile.spotifyInput.isEmpty ? profile.spotifyInput : (workerConnMap["spotify"]?.handle ?? "")
        if !effectiveSpotify.isEmpty && shouldShowConnection("spotify") {
            let parts = effectiveSpotify.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            let displayName = (parts.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let fallbackUrl = URL(string: "https://open.spotify.com/")!
            let rawUrlStr = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            var targetUrl = fallbackUrl
            if let parsed = URL(string: rawUrlStr),
               parsed.scheme?.lowercased() == "https",
               let host = parsed.host?.lowercased(),
               host == "open.spotify.com" || host == "spotify.com" || host.hasSuffix(".spotify.com"),
               parsed.user == nil,
               parsed.port == nil {
                targetUrl = parsed
            }
            seenCardIds.insert("spotify")
            cards.append(MTPeerInfoIntegrationCard(
                id: "spotify",
                platform: "spotify",
                username: displayName.isEmpty ? "Spotify" : displayName,
                isVerified: isConnVerified("spotify"),
                memberSinceText: "Spotify",
                action: {
                    UIApplication.shared.open(targetUrl, options: [:], completionHandler: nil)
                },
                longTapAction: {
                    MTMediaTokDiscordProfile.copyAndToast(targetUrl.absoluteString, context: context, controller: controller)
                }
            ))
        }

        let effectiveRoblox = !profile.robloxInput.isEmpty ? profile.robloxInput : (workerConnMap["roblox"]?.handle ?? "")
        if !effectiveRoblox.isEmpty && shouldShowConnection("roblox"),
           let roblox = MTConnectionResolvers.shared.robloxResolved(for: effectiveRoblox, onUpdate: {
               MTPeerInfoHooks.requestSafeLayout(controller)
               MTPeerInfoHooks.invalidateLayout()
           }) {
            seenCardIds.insert("roblox")
            cards.append(MTPeerInfoIntegrationCard(
                id: "roblox",
                platform: "roblox",
                username: roblox.username,
                isVerified: roblox.isVerified,
                memberSinceText: roblox.memberSinceText,
                primaryStatBold: roblox.primaryStatBold,
                primaryStatLabel: roblox.primaryStatLabel,
                secondaryStatBold: roblox.secondaryStatBold,
                secondaryStatLabel: roblox.secondaryStatLabel,
                action: {
                    UIApplication.shared.open(roblox.profileUrl, options: [:], completionHandler: nil)
                },
                longTapAction: {
                    MTMediaTokDiscordProfile.copyAndToast(roblox.profileUrl.absoluteString, context: context, controller: controller)
                }
            ))
        }

        let effectiveTwitch = !profile.twitchInput.isEmpty ? profile.twitchInput : (workerConnMap["twitch"]?.handle ?? "")
        if !effectiveTwitch.isEmpty && shouldShowConnection("twitch"),
           let twitch = MTConnectionResolvers.shared.twitchResolved(for: effectiveTwitch, onUpdate: {
               MTPeerInfoHooks.requestSafeLayout(controller)
               MTPeerInfoHooks.invalidateLayout()
           }) {
            seenCardIds.insert("twitch")
            if twitch.statusBadge == "В эфире" && shouldShowActivity("twitch") {
                activityCards.append(MTPeerInfoIntegrationCard(
                    id: "live.twitch",
                    platform: "twitch",
                    username: twitch.username,
                    isVerified: true,
                    memberSinceText: twitch.primaryStatLabel ?? "Прямой эфир на Twitch",
                    isLiveActivity: true,
                    activityHeader: "В ЭФИРЕ TWITCH",
                    activityAccentHex: 0x9146FF,
                    action: { UIApplication.shared.open(twitch.profileUrl, options: [:], completionHandler: nil) },
                    longTapAction: { MTMediaTokDiscordProfile.copyAndToast(twitch.profileUrl.absoluteString, context: context, controller: controller) }
                ))
            }
            cards.append(MTPeerInfoIntegrationCard(
                id: "twitch",
                platform: "twitch",
                username: twitch.username,
                isVerified: isConnVerified("twitch"),
                memberSinceText: twitch.memberSinceText,
                primaryStatBold: twitch.primaryStatBold,
                primaryStatLabel: twitch.primaryStatLabel,
                secondaryStatBold: twitch.secondaryStatBold,
                secondaryStatLabel: twitch.secondaryStatLabel,
                action: {
                    UIApplication.shared.open(twitch.profileUrl, options: [:], completionHandler: nil)
                },
                longTapAction: {
                    MTMediaTokDiscordProfile.copyAndToast(twitch.profileUrl.absoluteString, context: context, controller: controller)
                }
            ))
        }

        let effectiveGithub = !profile.githubInput.isEmpty ? profile.githubInput : (workerConnMap["github"]?.handle ?? "")
        if !effectiveGithub.isEmpty && shouldShowConnection("github"),
           let github = MTConnectionResolvers.shared.githubResolved(for: effectiveGithub, onUpdate: {
               MTPeerInfoHooks.requestSafeLayout(controller)
               MTPeerInfoHooks.invalidateLayout()
           }) {
            seenCardIds.insert("github")
            cards.append(MTPeerInfoIntegrationCard(
                id: "github",
                platform: "github",
                username: github.username,
                isVerified: isConnVerified("github"),
                memberSinceText: github.memberSinceText,
                primaryStatBold: github.primaryStatBold,
                primaryStatLabel: github.primaryStatLabel,
                secondaryStatBold: github.secondaryStatBold,
                secondaryStatLabel: github.secondaryStatLabel,
                action: {
                    UIApplication.shared.open(github.profileUrl, options: [:], completionHandler: nil)
                },
                longTapAction: {
                    MTMediaTokDiscordProfile.copyAndToast(github.profileUrl.absoluteString, context: context, controller: controller)
                }
            ))
        }

        let effectiveAniList = !profile.aniListInput.isEmpty ? profile.aniListInput : (workerConnMap["anilist"]?.handle ?? "")
        if !effectiveAniList.isEmpty && shouldShowConnection("anilist"),
           let anilist = MTConnectionResolvers.shared.aniListResolved(for: effectiveAniList, onUpdate: {
               MTPeerInfoHooks.requestSafeLayout(controller)
               MTPeerInfoHooks.invalidateLayout()
           }) {
            seenCardIds.insert("anilist")
            cards.append(MTPeerInfoIntegrationCard(
                id: "anilist",
                platform: "anilist",
                username: anilist.username,
                isVerified: isConnVerified("anilist"),
                memberSinceText: anilist.memberSinceText,
                primaryStatBold: anilist.primaryStatBold,
                primaryStatLabel: anilist.primaryStatLabel,
                secondaryStatBold: anilist.secondaryStatBold,
                secondaryStatLabel: anilist.secondaryStatLabel,
                action: { UIApplication.shared.open(anilist.profileUrl, options: [:], completionHandler: nil) },
                longTapAction: { MTMediaTokDiscordProfile.copyAndToast(anilist.profileUrl.absoluteString, context: context, controller: controller) }
            ))
        }

        let effectiveShikimori = !profile.shikimoriInput.isEmpty ? profile.shikimoriInput : (workerConnMap["shikimori"]?.handle ?? "")
        if !effectiveShikimori.isEmpty && shouldShowConnection("shikimori"),
           let shiki = MTConnectionResolvers.shared.shikimoriResolved(for: effectiveShikimori, onUpdate: {
               MTPeerInfoHooks.requestSafeLayout(controller)
               MTPeerInfoHooks.invalidateLayout()
           }) {
            seenCardIds.insert("shikimori")
            cards.append(MTPeerInfoIntegrationCard(
                id: "shikimori",
                platform: "shikimori",
                username: shiki.username,
                isVerified: isConnVerified("shikimori"),
                memberSinceText: shiki.memberSinceText,
                primaryStatBold: shiki.primaryStatBold,
                primaryStatLabel: shiki.primaryStatLabel,
                secondaryStatBold: shiki.secondaryStatBold,
                secondaryStatLabel: shiki.secondaryStatLabel,
                action: { UIApplication.shared.open(shiki.profileUrl, options: [:], completionHandler: nil) },
                longTapAction: { MTMediaTokDiscordProfile.copyAndToast(shiki.profileUrl.absoluteString, context: context, controller: controller) }
            ))
        }

        let staticConnections: [(id: String, platform: String, raw: String, subtitle: String)] = [
            ("discord", "discord", !profile.discordTag.isEmpty ? profile.discordTag : (workerConnMap["discord"]?.handle ?? ""), "Discord"),
            ("youtube", "youtube", !profile.youtubeInput.isEmpty ? profile.youtubeInput : (workerConnMap["youtube"]?.handle ?? ""), "YouTube"),
            ("tiktok", "tiktok", !profile.tiktokInput.isEmpty ? profile.tiktokInput : (workerConnMap["tiktok"]?.handle ?? ""), "TikTok"),
            ("twitch", "twitch", effectiveTwitch, "Twitch"),
            ("github", "github", effectiveGithub, "GitHub"),
            ("anilist", "anilist", effectiveAniList, "AniList"),
            ("shikimori", "shikimori", effectiveShikimori, "Shikimori"),
            ("kick", "kick", !profile.kickInput.isEmpty ? profile.kickInput : (workerConnMap["kick"]?.handle ?? ""), "Kick")
        ]
        for item in staticConnections where !item.raw.isEmpty && !seenCardIds.contains(item.id) && shouldShowConnection(item.id) {
            if let norm = MTMediaTokCoreLogic.normalizeConnection(platform: item.platform, raw: item.raw) {
                seenCardIds.insert(item.id)
                cards.append(MTPeerInfoIntegrationCard(
                    id: item.id,
                    platform: item.platform,
                    username: norm.handle,
                    isVerified: isConnVerified(item.id),
                    memberSinceText: item.subtitle,
                    action: {
                        if item.platform == "discord" {
                            MTMediaTokDiscordProfile.copyAndToast(norm.handle, context: context, controller: controller)
                        } else {
                            UIApplication.shared.open(norm.url, options: [:], completionHandler: nil)
                        }
                    },
                    longTapAction: {
                        MTMediaTokDiscordProfile.copyAndToast(norm.handle, context: context, controller: controller)
                    }
                ))
            }
        }

        let storeConnections = MTDiscordConnectionsStore.all(for: peerId)
        let extraRemoteConnections = (workerPayload?.connections ?? []).map {
            MTDiscordConnectionItem(id: $0.id, handle: $0.handle, showOnProfile: $0.showOnProfile, showActivity: $0.showActivity, verified: $0.verified, profileUrl: $0.profileUrl)
        }
        let combinedConnections = storeConnections + extraRemoteConnections

        // External Live Activity cards (Letterboxd, RanobeLib, MangaLib, Last.fm) via Worker /api/integrations/activity/<provider>/<handle>
        for extProv in MTExternalLiveActivityFetcher.supportedProviders {
            guard shouldShowActivity(extProv) else { continue }
            if activityCards.contains(where: { $0.platform == extProv }) { continue }
            var candidateHandle = combinedConnections.first(where: { $0.id == extProv && !$0.handle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })?.handle ?? ""
            if candidateHandle.isEmpty && extProv == "lastfm" && profile.musicServiceKind == "lastfm" {
                candidateHandle = profile.musicServiceUser
            }
            let trimmedHandle = candidateHandle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedHandle.isEmpty else { continue }
            if let extLive = MTExternalLiveActivityFetcher.shared.currentActivity(
                provider: extProv,
                handle: trimmedHandle,
                onUpdate: { updatedAct in
                    if isOwn {
                        let syncPayload = ownLiveActivityForSync ?? updatedAct
                        MTMediaTokDiscordProfile.syncOwnConnectionsToWorker(peerId: peerId, liveActivity: syncPayload)
                    }
                    MTPeerInfoHooks.requestSafeLayout(controller)
                    MTPeerInfoHooks.invalidateLayout()
                }
            ) {
                if isOwn && ownLiveActivityForSync == nil {
                    ownLiveActivityForSync = extLive
                }
                let fallbackUrl = MTMediaTokCoreLogic.normalizeConnection(platform: extProv, raw: trimmedHandle)?.url
                let resolvedActUrl = URL(string: extLive.externalUrl).flatMap { u -> URL? in
                    let sc = u.scheme?.lowercased()
                    return (sc == "https" || sc == "http") ? u : nil
                } ?? fallbackUrl
                let specTitle = MTDiscordConnectionsStore.catalog.first(where: { $0.id == extProv })?.title ?? extProv.capitalized
                activityCards.append(MTPeerInfoIntegrationCard(
                    id: "live.ext.\(extProv)",
                    platform: extProv,
                    username: extLive.title,
                    isVerified: true,
                    memberSinceText: extLive.subtitle.isEmpty ? specTitle : extLive.subtitle,
                    isLiveActivity: true,
                    activityHeader: extLive.header.isEmpty ? specTitle.uppercased() : extLive.header,
                    activityArtworkURL: extLive.artworkUrl.isEmpty ? nil : extLive.artworkUrl,
                    activityProgress: extLive.progress,
                    activityElapsedText: extLive.elapsedText.isEmpty ? nil : extLive.elapsedText,
                    activityDurationText: extLive.durationText.isEmpty ? nil : extLive.durationText,
                    activityAccentHex: extLive.accentHex == 0 ? MTPeerInfoBrandIcons.brandAccentHex(for: extProv) : extLive.accentHex,
                    action: resolvedActUrl.map { u in { UIApplication.shared.open(u, options: [:], completionHandler: nil) } },
                    longTapAction: { MTMediaTokDiscordProfile.copyAndToast(extLive.title, context: context, controller: controller) }
                ))
            }
        }

        for conn in combinedConnections where conn.showOnProfile && shouldShowConnection(conn.id) {
            let trimmed = conn.handle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seenCardIds.contains(conn.id) else {
                continue
            }
            seenCardIds.insert(conn.id)
            let specTitle = MTDiscordConnectionsStore.catalog.first(where: { $0.id == conn.id })?.title ?? conn.id.capitalized
            if conn.id == "steam",
               let steam = MTConnectionResolvers.shared.steamResolved(for: trimmed, onUpdate: {
                   MTPeerInfoHooks.requestSafeLayout(controller)
                   MTPeerInfoHooks.invalidateLayout()
               }) {
                cards.append(MTPeerInfoIntegrationCard(
                    id: "steam",
                    platform: "steam",
                    username: steam.username,
                    isVerified: conn.verified,
                    memberSinceText: steam.memberSinceText,
                    primaryStatBold: steam.primaryStatBold,
                    primaryStatLabel: steam.primaryStatLabel,
                    secondaryStatBold: steam.secondaryStatBold,
                    secondaryStatLabel: steam.secondaryStatLabel,
                    action: { UIApplication.shared.open(steam.profileUrl, options: [:], completionHandler: nil) },
                    longTapAction: { MTMediaTokDiscordProfile.copyAndToast(steam.profileUrl.absoluteString, context: context, controller: controller) }
                ))
            } else if conn.id == "roblox",
                      let roblox = MTConnectionResolvers.shared.robloxResolved(for: trimmed, onUpdate: {
                          MTPeerInfoHooks.requestSafeLayout(controller)
                          MTPeerInfoHooks.invalidateLayout()
                      }) {
                cards.append(MTPeerInfoIntegrationCard(
                    id: "roblox",
                    platform: "roblox",
                    username: roblox.username,
                    isVerified: roblox.isVerified,
                    memberSinceText: roblox.memberSinceText,
                    primaryStatBold: roblox.primaryStatBold,
                    primaryStatLabel: roblox.primaryStatLabel,
                    secondaryStatBold: roblox.secondaryStatBold,
                    secondaryStatLabel: roblox.secondaryStatLabel,
                    action: { UIApplication.shared.open(roblox.profileUrl, options: [:], completionHandler: nil) },
                    longTapAction: { MTMediaTokDiscordProfile.copyAndToast(roblox.profileUrl.absoluteString, context: context, controller: controller) }
                ))
            } else if let norm = MTMediaTokCoreLogic.normalizeConnection(platform: conn.id, raw: trimmed) {
                cards.append(MTPeerInfoIntegrationCard(
                    id: conn.id,
                    platform: conn.id,
                    username: norm.handle,
                    isVerified: conn.verified,
                    memberSinceText: specTitle,
                    action: {
                        if conn.id == "discord" {
                            MTMediaTokDiscordProfile.copyAndToast(norm.handle, context: context, controller: controller)
                        } else {
                            UIApplication.shared.open(norm.url, options: [:], completionHandler: nil)
                        }
                    },
                    longTapAction: {
                        MTMediaTokDiscordProfile.copyAndToast(norm.handle, context: context, controller: controller)
                    }
                ))
            } else {
                let openUrl = MTMediaTokDiscordProfile.safeExternalConnectionURL(platform: conn.id, raw: trimmed)
                cards.append(MTPeerInfoIntegrationCard(
                    id: conn.id,
                    platform: conn.id,
                    username: trimmed,
                    isVerified: conn.verified,
                    memberSinceText: specTitle,
                    action: {
                        if let openUrl {
                            UIApplication.shared.open(openUrl, options: [:], completionHandler: nil)
                        } else {
                            MTMediaTokDiscordProfile.copyAndToast(trimmed, context: context, controller: controller)
                        }
                    },
                    longTapAction: {
                        MTMediaTokDiscordProfile.copyAndToast(openUrl?.absoluteString ?? trimmed, context: context, controller: controller)
                    }
                ))
            }
        }

        if isOwn && (!cards.isEmpty || ownLiveActivityForSync != nil) {
            MTMediaTokDiscordProfile.syncOwnConnectionsToWorker(peerId: peerId, liveActivity: ownLiveActivityForSync)
        }

        return activityCards + cards
    }

    private static func safeExternalConnectionURL(platform: String, raw: String) -> URL? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains(".."), !s.contains("\\"), !s.contains(where: { $0.isWhitespace }) else {
            return nil
        }
        if let parsed = URL(string: s), let scheme = parsed.scheme?.lowercased(), scheme == "https",
           let host = parsed.host, !host.isEmpty, parsed.user == nil, parsed.password == nil {
            return parsed
        }
        let cleanHandle = s.hasPrefix("@") ? String(s.dropFirst()) : s
        guard !cleanHandle.isEmpty, cleanHandle.count <= 80,
              let encoded = cleanHandle.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return nil
        }
        switch platform.lowercased() {
        case "x":
            return URL(string: "https://x.com/\(encoded)")
        case "instagram":
            return URL(string: "https://www.instagram.com/\(encoded)/")
        case "reddit":
            let user = cleanHandle.lowercased().hasPrefix("u/") ? String(cleanHandle.dropFirst(2)) : cleanHandle
            guard let encUser = user.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
            return URL(string: "https://www.reddit.com/user/\(encUser)")
        case "soundcloud":
            return URL(string: "https://soundcloud.com/\(encoded)")
        case "vk", "vkontakte":
            return URL(string: "https://vk.com/\(encoded)")
        case "letterboxd":
            return URL(string: "https://letterboxd.com/\(encoded)/")
        case "ranobelib":
            return URL(string: "https://ranobelib.me/ru/user/\(encoded)")
        case "mangalib":
            return URL(string: "https://mangalib.me/ru/user/\(encoded)")
        case "lastfm":
            return URL(string: "https://www.last.fm/user/\(encoded)")
        case "mal", "myanimelist":
            return URL(string: "https://myanimelist.net/profile/\(encoded)")
        case "osu", "osu!":
            return URL(string: "https://osu.ppy.sh/users/\(encoded)")
        case "kick":
            return URL(string: "https://kick.com/\(encoded)")
        case "tiktok":
            return URL(string: "https://www.tiktok.com/@\(encoded)")
        case "crunchyroll":
            return URL(string: "https://www.crunchyroll.com/")
        case "bluesky":
            return URL(string: "https://bsky.app/profile/\(encoded)")
        case "domain":
            if !s.contains("://"), let url = URL(string: "https://\(s)"), let host = url.host, host.contains("."), url.user == nil {
                return url
            }
            return nil
        default:
            return nil
        }
    }

    private static func profileMenuItems(_ info: MTPeerInfoContext) -> [ContextMenuItem] {
        if info.isSettings || !MTProfileVisibilitySettings.showDiscordAppearance.value { return [] }
        let peerId = info.peer.id
        let isOwn = peerId == info.context.account.peerId
        weak let controller = info.controller
        let title = isOwn ? "Баннер 4K / Шрифт / Интеграции" : "Баннер 4K и оформление профиля"
        return [.action(ContextMenuActionItem(text: title, icon: { theme in
            return UIImage(systemName: "sparkles")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
        }, action: { contextController, _ in
            contextController?.dismiss(completion: nil)
            MTMediaTokDiscordProfile.presentEditor(context: info.context, peerId: peerId, isOwn: isOwn, onDone: {
                MTPeerInfoHooks.requestSafeLayout(controller)
                MTPeerInfoHooks.invalidateLayout()
            })
        }))]
    }

    static func pickAndSaveBannerDirectly(context: AccountContext, peerId: PeerId, from controller: ViewController?) {
        let isOwn = (peerId == context.account.peerId)
        MTDiscordNativePickerBridge.shared.pickBanner(from: controller) { rawImg in
            let normalized = MTDiscordBannerProcessor.normalizedOrientationImage(rawImg)
            let saveWithMode: (MTBannerVerticalMode) -> Void = { mode in
                DispatchQueue.global(qos: .userInitiated).async {
                    guard let jpegData = MTDiscordBannerProcessor.renderNormalizedBannerData(from: normalized, verticalMode: mode),
                          let saved = MTDiscordProfileStore.shared.saveBannerData(jpegData, for: peerId) else {
                        return
                    }
                    DispatchQueue.main.async {
                        var current = MTDiscordProfileStore.shared.profile(for: peerId) ?? MTDiscordProfileData()
                        current.bannerFileName = saved
                        current.bannerUrl = ""
                        current.updatedAt = Int64(Date().timeIntervalSince1970)
                        if !MTProfileVisibilitySettings.showDiscordHeader.value {
                            MTProfileVisibilitySettings.showDiscordHeader.set(true)
                        }
                        MTDiscordProfileStore.shared.setProfile(current, for: peerId, publishGlobally: isOwn)
                        MTPeerInfoHooks.requestSafeLayout(controller)
                        mtPresentNativeToast(context: context, from: controller, text: "Баннер 4K установлен")
                    }
                }
            }
            if MTDiscordBannerProcessor.isPortrait(normalized) {
                DispatchQueue.main.async {
                    mtPresentNativeActionSheet(context: context, from: controller, title: "Вертикальный баннер — выберите кадрирование", buttons: [
                        (title: "Обрезать по центру", isDestructive: false, action: { saveWithMode(.centerCrop) }),
                        (title: "Обрезать верх (портрет)", isDestructive: false, action: { saveWithMode(.topCrop) }),
                        (title: "Размытый фон + по центру", isDestructive: false, action: { saveWithMode(.smartBlur) })
                    ])
                }
            } else {
                saveWithMode(.centerCrop)
            }
        }
    }

    static func removeBannerDirectly(context: AccountContext, peerId: PeerId, from controller: ViewController?) {
        let isOwn = (peerId == context.account.peerId)
        var current = MTDiscordProfileStore.shared.profile(for: peerId) ?? MTDiscordProfileData()
        current.bannerFileName = ""
        current.bannerUrl = ""
        current.updatedAt = Int64(Date().timeIntervalSince1970)
        MTDiscordProfileStore.shared.setProfile(current, for: peerId, publishGlobally: isOwn)
        MTPeerInfoHooks.requestSafeLayout(controller)
        mtPresentNativeToast(context: context, from: controller, text: "Баннер профиля удалён")
    }

    public static func presentOwnEditor(context: MTMenuContext) {
        MTDiscordProfileStore.shared.activeAccountPeerId = context.context.account.peerId
        let editor = mtMakeNativeDiscordProfileEditorController(
            context: context.context,
            peerId: context.context.account.peerId,
            isOwn: true,
            onDone: nil
        )
        context.push(editor)
    }

    static func presentEditor(context: AccountContext, peerId: PeerId, isOwn: Bool, onDone: (() -> Void)?) {
        DispatchQueue.main.async {
            let editor = mtMakeNativeDiscordProfileEditorController(
                context: context,
                peerId: peerId,
                isOwn: isOwn,
                onDone: onDone
            )
            mtPushNativeController(editor, context: context)
        }
    }

    private static func copyAndToast(_ text: String, context: AccountContext, controller: ViewController?) {
        UIPasteboard.general.string = text
        guard let controller else { return }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        controller.present(UndoOverlayController(
            presentationData: presentationData,
            content: .copy(text: MTStrings.Appearance.Profile.copied),
            elevatedLayout: false,
            animateInAsReplacement: false,
            action: { _ in return false }
        ), in: .current)
    }
}

// MARK: - 100% Native Telegram ItemListController Discord Profile Studio & Font Picker

internal func mtMakeNativeFontPickerController(
    context: AccountContext,
    selectedSlug: String,
    onSelect: @escaping (String) -> Void
) -> ItemListController {
    let queryAtomic = Atomic<String>(value: "")
    let selectedAtomic = Atomic<String>(value: selectedSlug)
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    weak var controllerRef: ItemListController?

    let model = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let query = queryAtomic.with { $0 }.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let curSel = selectedAtomic.with { $0 }
        let filtered = query.isEmpty
            ? MTMediaTokFonts.all
            : MTMediaTokFonts.all.filter {
                $0.displayName.lowercased().contains(query)
                    || $0.category.lowercased().contains(query)
                    || $0.slug.lowercased().contains(query)
            }

        var screen = MTNativeScreenModel(title: "Шрифт карточки")
        screen.sections.append([
            MTNativeRow(id: "search", kind: .input(text: queryAtomic.with { $0 }, placeholder: "Поиск шрифта (Unbounded, Montserrat...)"))
        ])
        screen.text["search"] = { text in
            let _ = queryAtomic.swap(text)
            revision.set(Int.random(in: 1 ... Int.max))
        }

        let isSystem = curSel.isEmpty || curSel == "none"
        screen.sections.append([
            MTNativeRow(id: "h_sys", kind: .header("Стандартный")),
            MTNativeRow(id: "sys", kind: .check(title: "Системный (SF Pro)", subtitle: "Стандартный шрифт iOS", checked: isSystem))
        ])
        screen.tap["sys"] = {
            let _ = selectedAtomic.swap("")
            onSelect("")
            if let nav = controllerRef?.navigationController as? NavigationController {
                _ = nav.popViewController(animated: true)
            } else {
                controllerRef?.dismiss()
            }
        }

        var fontRows: [MTNativeRow] = [MTNativeRow(id: "h_fonts", kind: .header("Шрифты MediaTok (\(filtered.count))"))]
        for item in filtered {
            let rowId = "font_\(item.slug)"
            fontRows.append(MTNativeRow(
                id: rowId,
                kind: .check(title: item.displayName, subtitle: item.category, checked: curSel == item.slug)
            ))
            screen.tap[rowId] = {
                let _ = selectedAtomic.swap(item.slug)
                onSelect(item.slug)
                if let nav = controllerRef?.navigationController as? NavigationController {
                    _ = nav.popViewController(animated: true)
                } else {
                    controllerRef?.dismiss()
                }
            }
        }
        screen.sections.append(fontRows)
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: model)
    controllerRef = controller
    return controller
}

private final class MTDiscordNativePickerBridge: NSObject, PHPickerViewControllerDelegate {
    static let shared = MTDiscordNativePickerBridge()

    private var onBannerImage: ((UIImage) -> Void)?

    func pickBanner(from presenter: UIViewController?, onImage: @escaping (UIImage) -> Void) {
        self.onBannerImage = onImage
        var config = PHPickerConfiguration()
        config.selectionLimit = 1
        config.filter = .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        MTModalPresenter.presentOnTopmost(picker, preferredRoot: presenter?.viewIfLoaded?.window?.rootViewController)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        let callback = self.onBannerImage
        self.onBannerImage = nil
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else { return }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                if let url, let img = MTDiscordBannerProcessor.loadImage(from: url) {
                    callback?(img)
                    return
                }
                if provider.canLoadObject(ofClass: UIImage.self) {
                    provider.loadObject(ofClass: UIImage.self) { obj, _ in
                        if let img = obj as? UIImage { callback?(img) }
                    }
                }
            }
        } else if provider.canLoadObject(ofClass: UIImage.self) {
            provider.loadObject(ofClass: UIImage.self) { obj, _ in
                if let img = obj as? UIImage { callback?(img) }
            }
        }
    }
}

private struct MTDiscordEditorState {
    var draft: MTDiscordProfileData
    var pendingBannerData: Data?
}

private func mtMakeNativeDiscordProfileEditorController(
    context: AccountContext,
    peerId: PeerId,
    isOwn: Bool,
    onDone: (() -> Void)?
) -> ItemListController {
    let existing = MTDiscordProfileStore.shared.profile(for: peerId) ?? MTDiscordProfileData()
    let stateAtomic = Atomic<MTDiscordEditorState>(value: MTDiscordEditorState(
        draft: existing,
        pendingBannerData: nil
    ))
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    weak var controllerRef: ItemListController?

    let bump: () -> Void = {
        revision.set(Int.random(in: 1 ... Int.max))
    }

    let model = revision.get()
    |> map { _ -> MTNativeScreenModel in
        let st = stateAtomic.with { $0 }
        let draft = st.draft
        var screen = MTNativeScreenModel(title: isOwn ? "Баннер и Профиль" : "Оформление профиля")
        screen.rightButton = (title: "Сохранить", enabled: true, action: {
            let cur = stateAtomic.with { $0 }
            var toSave = cur.draft
            if let bData = cur.pendingBannerData,
               let saved = MTDiscordProfileStore.shared.saveBannerData(bData, for: peerId) {
                toSave.bannerFileName = saved
                toSave.bannerUrl = ""
                if !MTProfileVisibilitySettings.showDiscordHeader.value {
                    MTProfileVisibilitySettings.showDiscordHeader.set(true)
                }
            }
            toSave.updatedAt = Int64(Date().timeIntervalSince1970)
            MTDiscordProfileStore.shared.setProfile(toSave, for: peerId, publishGlobally: isOwn)
            if isOwn {
                MTMediaTokDiscordProfile.syncOwnConnectionsToWorker(peerId: peerId)
            }
            onDone?()
            mtPresentNativeToast(context: context, from: controllerRef, text: "Профиль сохранён")
            if let nav = controllerRef?.navigationController as? NavigationController {
                _ = nav.popViewController(animated: true)
            } else {
                controllerRef?.dismiss()
            }
        })

        let hasBanner = st.pendingBannerData != nil || !draft.bannerFileName.isEmpty || !draft.bannerUrl.isEmpty

        // Section 1: 4K Banner
        var styleRows: [MTNativeRow] = [
            MTNativeRow(id: "h_visual", kind: .header("Баннер 4K")),
            MTNativeRow(id: "pickBanner", kind: .disclosure(title: "Баннер профиля (4K)", label: hasBanner ? "Установлен" : "Выбрать", icon: nil, enabled: true))
        ]
        if hasBanner {
            styleRows.append(MTNativeRow(id: "clearBanner", kind: .action(title: "Удалить баннер", destructive: true, enabled: true)))
        }
        screen.sections.append(styleRows)

        // Section 2: Real OAuth / OpenID Discord Integrations & Wishlist
        let isDark = context.sharedContext.currentPresentationData.with { $0.theme.overallDarkAppearance }
        let brandIcon: (String) -> MTNativeIcon? = { id in
            guard MTPeerInfoBrandIcons.hasBrandIcon(for: id) else { return nil }
            return MTNativeIcon(MTPeerInfoBrandIcons.image(for: id, size: 28.0, isDark: isDark))
        }
        let storeById = Dictionary(uniqueKeysWithValues: MTDiscordConnectionsStore.all(for: peerId).map { ($0.id, $0) })
        let extraConnCount = storeById.values.filter { !$0.handle.isEmpty }.count
        let wishlistCount = MTDiscordWishlistStore.all(for: peerId).count
        let statusLabel: (String, String) -> String = { id, fallbackVal in
            let active = (storeById[id]?.handle.isEmpty == false ? storeById[id]?.handle : nil) ?? fallbackVal
            if active.isEmpty { return "Войти" }
            let show = MTDiscordConnectionsStore.shouldShowInProfile(id, peerId: peerId)
            if !show { return "Скрыт" }
            let shortName = active.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? active
            return String(shortName.prefix(20))
        }
        let storeHandle: (String) -> String = { id in
            return storeById[id]?.handle ?? ""
        }
        screen.sections.append([
            MTNativeRow(id: "h_int", kind: .header("Интеграции профиля (OAuth / OpenID)")),
            MTNativeRow(id: "int_steam", kind: .disclosure(title: "Steam", label: statusLabel("steam", draft.steamInput), icon: brandIcon("steam"), enabled: true)),
            MTNativeRow(id: "int_spotify", kind: .disclosure(title: "Spotify (Live Activity)", label: statusLabel("spotify", draft.spotifyInput), icon: brandIcon("spotify"), enabled: true)),
            MTNativeRow(id: "int_soundcloud", kind: .disclosure(title: "SoundCloud", label: statusLabel("soundcloud", storeHandle("soundcloud")), icon: brandIcon("soundcloud"), enabled: true)),
            MTNativeRow(id: "int_vk", kind: .disclosure(title: "VK", label: statusLabel("vk", storeHandle("vk")), icon: brandIcon("vk"), enabled: true)),
            MTNativeRow(id: "int_letterboxd", kind: .disclosure(title: "Letterboxd (Live Activity)", label: statusLabel("letterboxd", storeHandle("letterboxd")), icon: brandIcon("letterboxd"), enabled: true)),
            MTNativeRow(id: "int_ranobelib", kind: .disclosure(title: "RanobeLib (Live Activity)", label: statusLabel("ranobelib", storeHandle("ranobelib")), icon: brandIcon("ranobelib"), enabled: true)),
            MTNativeRow(id: "int_mangalib", kind: .disclosure(title: "MangaLib (Live Activity)", label: statusLabel("mangalib", storeHandle("mangalib")), icon: brandIcon("mangalib"), enabled: true)),
            MTNativeRow(id: "int_lastfm", kind: .disclosure(title: "Last.fm (Live Activity)", label: statusLabel("lastfm", draft.musicServiceKind == "lastfm" ? draft.musicServiceUser : storeHandle("lastfm")), icon: brandIcon("lastfm"), enabled: true)),
            MTNativeRow(id: "int_mal", kind: .disclosure(title: "MyAnimeList", label: statusLabel("mal", storeHandle("mal")), icon: brandIcon("mal"), enabled: true)),
            MTNativeRow(id: "int_osu", kind: .disclosure(title: "osu!", label: statusLabel("osu", storeHandle("osu")), icon: brandIcon("osu"), enabled: true)),
            MTNativeRow(id: "int_kick", kind: .disclosure(title: "Kick (Live)", label: statusLabel("kick", draft.kickInput), icon: brandIcon("kick"), enabled: true)),
            MTNativeRow(id: "int_tiktok", kind: .disclosure(title: "TikTok", label: statusLabel("tiktok", draft.tiktokInput), icon: brandIcon("tiktok"), enabled: true)),
            MTNativeRow(id: "int_discord", kind: .disclosure(title: "Discord", label: statusLabel("discord", draft.discordTag), icon: brandIcon("discord"), enabled: true)),
            MTNativeRow(id: "int_github", kind: .disclosure(title: "GitHub", label: statusLabel("github", draft.githubInput), icon: brandIcon("github"), enabled: true)),
            MTNativeRow(id: "int_anilist", kind: .disclosure(title: "AniList", label: statusLabel("anilist", draft.aniListInput), icon: brandIcon("anilist"), enabled: true)),
            MTNativeRow(id: "int_shikimori", kind: .disclosure(title: "Shikimori", label: statusLabel("shikimori", draft.shikimoriInput), icon: brandIcon("shikimori"), enabled: true)),
            MTNativeRow(id: "int_twitch", kind: .disclosure(title: "Twitch (Live)", label: statusLabel("twitch", draft.twitchInput), icon: brandIcon("twitch"), enabled: true)),
            MTNativeRow(id: "int_youtube", kind: .disclosure(title: "YouTube", label: statusLabel("youtube", draft.youtubeInput), icon: brandIcon("youtube"), enabled: true)),
            MTNativeRow(id: "int_all_discord", kind: .disclosure(title: "Все интеграции, показ и активность", label: extraConnCount > 0 ? "\(extraConnCount)" : "Открыть", icon: nil, enabled: true)),
            MTNativeRow(id: "dc_wishlist", kind: .disclosure(title: "Вишлист (Discord Wishlist 1:1)", label: wishlistCount > 0 ? "\(wishlistCount)" : "Открыть", icon: nil, enabled: true))
        ])

        // Section 3: Sync & Reset
        screen.sections.append([
            MTNativeRow(id: "sync", kind: .action(title: "Синхронизировать профиль из облака", destructive: false, enabled: true)),
            MTNativeRow(id: "resetAll", kind: .action(title: "Сбросить оформление профиля", destructive: true, enabled: true))
        ])

        // Actions
        screen.tap["pickBanner"] = {
            MTDiscordNativePickerBridge.shared.pickBanner(from: controllerRef) { rawImg in
                let normalized = MTDiscordBannerProcessor.normalizedOrientationImage(rawImg)
                guard let jpegData = MTDiscordBannerProcessor.renderNormalizedBannerData(from: normalized, verticalMode: .smartBlur) else { return }
                let isPortrait = MTDiscordBannerProcessor.isPortrait(normalized)
                DispatchQueue.main.async {
                    let _ = stateAtomic.modify { var n = $0; n.pendingBannerData = jpegData; n.draft.bannerUrl = ""; return n }
                    bump()
                    if isPortrait {
                        let applyMode: (MTBannerVerticalMode) -> Void = { mode in
                            DispatchQueue.global(qos: .userInitiated).async {
                                guard let updated = MTDiscordBannerProcessor.renderNormalizedBannerData(from: normalized, verticalMode: mode) else { return }
                                DispatchQueue.main.async {
                                    let _ = stateAtomic.modify { var n = $0; n.pendingBannerData = updated; n.draft.bannerUrl = ""; return n }
                                    bump()
                                }
                            }
                        }
                        mtPresentNativeActionSheet(context: context, from: controllerRef, title: "Вертикальный баннер — выберите кадрирование", buttons: [
                            (title: "Размытый фон + по центру", isDestructive: false, action: { applyMode(.smartBlur) }),
                            (title: "Обрезать верх (портрет)", isDestructive: false, action: { applyMode(.topCrop) }),
                            (title: "Обрезать по центру", isDestructive: false, action: { applyMode(.centerCrop) })
                        ])
                    }
                }
            }
        }
        screen.tap["clearBanner"] = {
            let _ = stateAtomic.modify { var n = $0; n.pendingBannerData = nil; n.draft.bannerFileName = ""; n.draft.bannerUrl = ""; return n }
            bump()
        }

        let openCoreIntegration: (String, String, @escaping (inout MTDiscordProfileData, String) -> Void) -> Void = { specId, currentVal, applyVal in
            guard let spec = MTDiscordConnectionsStore.catalog.first(where: { $0.id == specId }) else { return }
            let detail = mtMakeSingleConnectionConfigController(
                context: context,
                peerId: peerId,
                spec: spec,
                initialHandle: currentVal,
                onApplyHandle: { newVal in
                    let _ = stateAtomic.modify { var n = $0; applyVal(&n.draft, newVal); return n }
                },
                onChanged: {
                    if isOwn {
                        MTMediaTokDiscordProfile.syncOwnConnectionsToWorker(peerId: peerId)
                    }
                    MTPeerInfoHooks.invalidateLayout()
                    bump()
                }
            )
            mtPushNativeController(detail, context: context, from: controllerRef)
        }

        screen.tap["int_steam"] = { openCoreIntegration("steam", draft.steamInput, { $0.steamInput = $1 }) }
        screen.tap["int_spotify"] = { openCoreIntegration("spotify", draft.spotifyInput, { $0.spotifyInput = $1 }) }
        screen.tap["int_soundcloud"] = { openCoreIntegration("soundcloud", storeHandle("soundcloud"), { _, _ in }) }
        screen.tap["int_vk"] = { openCoreIntegration("vk", storeHandle("vk"), { _, _ in }) }
        screen.tap["int_letterboxd"] = { openCoreIntegration("letterboxd", storeHandle("letterboxd"), { _, _ in }) }
        screen.tap["int_ranobelib"] = { openCoreIntegration("ranobelib", storeHandle("ranobelib"), { _, _ in }) }
        screen.tap["int_mangalib"] = { openCoreIntegration("mangalib", storeHandle("mangalib"), { _, _ in }) }
        screen.tap["int_lastfm"] = {
            openCoreIntegration("lastfm", draft.musicServiceKind == "lastfm" ? draft.musicServiceUser : storeHandle("lastfm"), { d, val in
                let displayOnly = val.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? val
                if displayOnly.isEmpty {
                    if d.musicServiceKind == "lastfm" {
                        d.musicServiceKind = "none"
                        d.musicServiceUser = ""
                    }
                } else {
                    d.musicServiceKind = "lastfm"
                    d.musicServiceUser = displayOnly
                }
            })
        }
        screen.tap["int_mal"] = { openCoreIntegration("mal", storeHandle("mal"), { _, _ in }) }
        screen.tap["int_osu"] = { openCoreIntegration("osu", storeHandle("osu"), { _, _ in }) }
        screen.tap["int_kick"] = { openCoreIntegration("kick", draft.kickInput, { $0.kickInput = $1 }) }
        screen.tap["int_tiktok"] = { openCoreIntegration("tiktok", draft.tiktokInput, { $0.tiktokInput = $1 }) }
        screen.tap["int_discord"] = { openCoreIntegration("discord", draft.discordTag, { $0.discordTag = $1 }) }
        screen.tap["int_github"] = { openCoreIntegration("github", draft.githubInput, { $0.githubInput = $1 }) }
        screen.tap["int_anilist"] = { openCoreIntegration("anilist", draft.aniListInput, { $0.aniListInput = $1 }) }
        screen.tap["int_shikimori"] = { openCoreIntegration("shikimori", draft.shikimoriInput, { $0.shikimoriInput = $1 }) }
        screen.tap["int_twitch"] = { openCoreIntegration("twitch", draft.twitchInput, { $0.twitchInput = $1 }) }
        screen.tap["int_youtube"] = { openCoreIntegration("youtube", draft.youtubeInput, { $0.youtubeInput = $1 }) }
        screen.tap["int_all_discord"] = {
            let vc = mtMakeAllDiscordConnectionsController(context: context, peerId: peerId) { bump() }
            mtPushNativeController(vc, context: context, from: controllerRef)
        }
        screen.tap["dc_wishlist"] = {
            let vc = MTDiscordWishlistViewController(context: context, peerId: peerId) { bump() }
            mtPushNativeController(vc, context: context, from: controllerRef)
        }

        screen.tap["sync"] = {
            MTDiscordProfileStore.shared.checkGlobalProfile(for: peerId, force: true) {
                let loaded = MTDiscordProfileStore.shared.profile(for: peerId) ?? MTDiscordProfileData()
                let _ = stateAtomic.modify { var n = $0; n.draft = loaded; return n }
                bump()
                mtPresentNativeToast(context: context, from: controllerRef, text: "Профиль синхронизирован")
            }
        }
        screen.tap["resetAll"] = {
            let _ = stateAtomic.modify { _ in MTDiscordEditorState(draft: MTDiscordProfileData(), pendingBannerData: nil) }
            bump()
        }
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: model)
    controllerRef = controller
    return controller
}
