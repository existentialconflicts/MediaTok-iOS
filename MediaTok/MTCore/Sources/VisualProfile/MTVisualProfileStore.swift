import Foundation
import CryptoKit
import Security
import SwiftSignalKit

public enum MTVisualBadgeMode: Int, Codable, Equatable, CaseIterable {
    case `default` = 0
    case verified = 1
    case premium = 2
    case scam = 3
    case fake = 4
    case hide = 5
}

public struct MTWornStarGift: Codable, Equatable {
    public var id: Int64
    public var fileId: Int64
    public var title: String
    public var slug: String
    public var patternFileId: Int64
    public var innerColor: Int32
    public var outerColor: Int32
    public var patternColor: Int32
    public var textColor: Int32

    public init(
        id: Int64,
        fileId: Int64,
        title: String,
        slug: String,
        patternFileId: Int64,
        innerColor: Int32,
        outerColor: Int32,
        patternColor: Int32,
        textColor: Int32
    ) {
        self.id = id
        self.fileId = fileId
        self.title = title
        self.slug = slug
        self.patternFileId = patternFileId
        self.innerColor = innerColor
        self.outerColor = outerColor
        self.patternColor = patternColor
        self.textColor = textColor
    }
}

public struct MTVisualPeerOverride: Codable, Equatable, MTSettingValue {
    public var name: String
    public var username: String
    public var alsoUsernames: String
    public var bio: String
    public var phone: String
    public var alsoPhones: String
    public var badgeMode: MTVisualBadgeMode
    public var wornStarGift: MTWornStarGift?
    public var avatarFileName: String
    public var avatarWidth: Int
    public var avatarHeight: Int
    public var avatarFileId: Int64
    public var avatarVideoFileName: String
    public var avatarVideoFileId: Int64
    public var remotePhotoUrl: String
    public var remoteVideoUrl: String
    public var remoteUpdatedAt: Int64
    public var visualStarLevel: Int32
    public var visualStarsCount: Int64
    public var customRegDate: String
    public var customAccountId: String
    public var customDataCenter: Int
    public var customOnlineStatus: String
    public var simultaneousBadgeMask: Int
    public var ownerRoleTag: String
    public var ownerRoleSignature: String
    public var profileColorIndex: Int32
    public var profileBgEmojiId: Int64
    public var customBadgeText: String
    public var customBadgeColorHex: String
    public var customBadgeImageName: String

    private enum CodingKeys: String, CodingKey {
        case name
        case username
        case alsoUsernames
        case bio
        case phone
        case alsoPhones
        case badgeMode
        case wornStarGift
        case avatarFileName
        case avatarWidth
        case avatarHeight
        case avatarFileId
        case avatarVideoFileName
        case avatarVideoFileId
        case remotePhotoUrl
        case remoteVideoUrl
        case remoteUpdatedAt
        case visualStarLevel
        case visualStarsCount
        case customRegDate
        case customAccountId
        case customDataCenter
        case customOnlineStatus
        case simultaneousBadgeMask
        case ownerRoleTag
        case ownerRoleSignature
        case profileColorIndex
        case profileBgEmojiId
        case customBadgeText
        case customBadgeColorHex
        case customBadgeImageName
    }

    public init(
        name: String = "",
        username: String = "",
        alsoUsernames: String = "",
        bio: String = "",
        phone: String = "",
        alsoPhones: String = "",
        badgeMode: MTVisualBadgeMode = .default,
        wornStarGift: MTWornStarGift? = nil,
        avatarFileName: String = "",
        avatarWidth: Int = 0,
        avatarHeight: Int = 0,
        avatarFileId: Int64 = 0,
        avatarVideoFileName: String = "",
        avatarVideoFileId: Int64 = 0,
        remotePhotoUrl: String = "",
        remoteVideoUrl: String = "",
        remoteUpdatedAt: Int64 = 0,
        visualStarLevel: Int32 = 0,
        visualStarsCount: Int64 = 0,
        customRegDate: String = "",
        customAccountId: String = "",
        customDataCenter: Int = 0,
        customOnlineStatus: String = "",
        simultaneousBadgeMask: Int = 0,
        ownerRoleTag: String = "",
        ownerRoleSignature: String = "",
        profileColorIndex: Int32 = -1,
        profileBgEmojiId: Int64 = 0,
        customBadgeText: String = "",
        customBadgeColorHex: String = "#3390EC",
        customBadgeImageName: String = ""
    ) {
        self.name = name
        self.username = username
        self.alsoUsernames = alsoUsernames
        self.bio = bio
        self.phone = phone
        self.alsoPhones = alsoPhones
        self.badgeMode = badgeMode
        self.wornStarGift = wornStarGift
        self.avatarFileName = avatarFileName
        self.avatarWidth = avatarWidth
        self.avatarHeight = avatarHeight
        self.avatarFileId = avatarFileId
        self.avatarVideoFileName = avatarVideoFileName
        self.avatarVideoFileId = avatarVideoFileId
        self.remotePhotoUrl = remotePhotoUrl
        self.remoteVideoUrl = remoteVideoUrl
        self.remoteUpdatedAt = remoteUpdatedAt
        self.visualStarLevel = visualStarLevel
        self.visualStarsCount = visualStarsCount
        self.customRegDate = customRegDate
        self.customAccountId = customAccountId
        self.customDataCenter = customDataCenter
        self.customOnlineStatus = customOnlineStatus
        self.simultaneousBadgeMask = simultaneousBadgeMask
        self.ownerRoleTag = ownerRoleTag
        self.ownerRoleSignature = ownerRoleSignature
        self.profileColorIndex = profileColorIndex
        self.profileBgEmojiId = profileBgEmojiId
        self.customBadgeText = customBadgeText
        self.customBadgeColorHex = customBadgeColorHex
        self.customBadgeImageName = customBadgeImageName
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.username = try c.decodeIfPresent(String.self, forKey: .username) ?? ""
        self.alsoUsernames = try c.decodeIfPresent(String.self, forKey: .alsoUsernames) ?? ""
        self.bio = try c.decodeIfPresent(String.self, forKey: .bio) ?? ""
        self.phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        self.alsoPhones = try c.decodeIfPresent(String.self, forKey: .alsoPhones) ?? ""
        self.badgeMode = try c.decodeIfPresent(MTVisualBadgeMode.self, forKey: .badgeMode) ?? .default
        self.wornStarGift = try c.decodeIfPresent(MTWornStarGift.self, forKey: .wornStarGift)
        self.avatarFileName = try c.decodeIfPresent(String.self, forKey: .avatarFileName) ?? ""
        self.avatarWidth = try c.decodeIfPresent(Int.self, forKey: .avatarWidth) ?? 0
        self.avatarHeight = try c.decodeIfPresent(Int.self, forKey: .avatarHeight) ?? 0
        self.avatarFileId = try c.decodeIfPresent(Int64.self, forKey: .avatarFileId) ?? 0
        self.avatarVideoFileName = try c.decodeIfPresent(String.self, forKey: .avatarVideoFileName) ?? ""
        self.avatarVideoFileId = try c.decodeIfPresent(Int64.self, forKey: .avatarVideoFileId) ?? 0
        self.remotePhotoUrl = try c.decodeIfPresent(String.self, forKey: .remotePhotoUrl) ?? ""
        self.remoteVideoUrl = try c.decodeIfPresent(String.self, forKey: .remoteVideoUrl) ?? ""
        self.remoteUpdatedAt = try c.decodeIfPresent(Int64.self, forKey: .remoteUpdatedAt) ?? 0
        self.visualStarLevel = try c.decodeIfPresent(Int32.self, forKey: .visualStarLevel) ?? 0
        self.visualStarsCount = try c.decodeIfPresent(Int64.self, forKey: .visualStarsCount) ?? 0
        self.customRegDate = try c.decodeIfPresent(String.self, forKey: .customRegDate) ?? ""
        self.customAccountId = try c.decodeIfPresent(String.self, forKey: .customAccountId) ?? ""
        self.customDataCenter = try c.decodeIfPresent(Int.self, forKey: .customDataCenter) ?? 0
        self.customOnlineStatus = try c.decodeIfPresent(String.self, forKey: .customOnlineStatus) ?? ""
        self.simultaneousBadgeMask = try c.decodeIfPresent(Int.self, forKey: .simultaneousBadgeMask) ?? 0
        self.ownerRoleTag = try c.decodeIfPresent(String.self, forKey: .ownerRoleTag) ?? ""
        self.ownerRoleSignature = try c.decodeIfPresent(String.self, forKey: .ownerRoleSignature) ?? ""
        self.profileColorIndex = try c.decodeIfPresent(Int32.self, forKey: .profileColorIndex) ?? -1
        self.profileBgEmojiId = try c.decodeIfPresent(Int64.self, forKey: .profileBgEmojiId) ?? 0
        self.customBadgeText = try c.decodeIfPresent(String.self, forKey: .customBadgeText) ?? ""
        self.customBadgeColorHex = try c.decodeIfPresent(String.self, forKey: .customBadgeColorHex) ?? "#3390EC"
        self.customBadgeImageName = try c.decodeIfPresent(String.self, forKey: .customBadgeImageName) ?? ""
    }

    public var isEmpty: Bool {
        return self.name.isEmpty
            && self.username.isEmpty
            && self.alsoUsernames.isEmpty
            && self.bio.isEmpty
            && self.phone.isEmpty
            && self.alsoPhones.isEmpty
            && self.badgeMode == .default
            && self.wornStarGift == nil
            && self.avatarFileName.isEmpty
            && self.avatarVideoFileName.isEmpty
            && self.remotePhotoUrl.isEmpty
            && self.remoteVideoUrl.isEmpty
            && self.remoteUpdatedAt == 0
            && self.visualStarLevel == 0
            && self.visualStarsCount == 0
            && self.customRegDate.isEmpty
            && self.customAccountId.isEmpty
            && self.customDataCenter == 0
            && self.customOnlineStatus.isEmpty
            && self.simultaneousBadgeMask == 0
            && self.ownerRoleTag.isEmpty
            && self.ownerRoleSignature.isEmpty
            && self.profileColorIndex < 0
            && self.profileBgEmojiId == 0
            && self.customBadgeText.isEmpty
            && self.customBadgeImageName.isEmpty
    }
}

public struct MTVisualAvatarInfo: Equatable {
    public let url: URL
    public let width: Int
    public let height: Int
    public let fileId: Int64
    public let videoUrl: URL?
    public let videoFileId: Int64

    public init(url: URL, width: Int, height: Int, fileId: Int64, videoUrl: URL? = nil, videoFileId: Int64 = 0) {
        self.url = url
        self.width = width
        self.height = height
        self.fileId = fileId
        self.videoUrl = videoUrl
        self.videoFileId = videoFileId
    }
}

public final class MTVisualProfileStore {
    public static let shared = MTVisualProfileStore()

    private let lock = MTUnfairLock()
    private var loaded = false
    private var entries: [String: MTVisualPeerOverride] = [:]
    private var touchedKeys: Set<MTPeerKey> = []
    private var revisionValue: Int32 = 0
    private var revisionFlushScheduled = false
    private let revisionPromise = ValuePromise<Int32>(0, ignoreRepeated: false)
    private var fileIdToPath: [Int64: String] = [:]
    private var fileIdToVideoPath: [Int64: String] = [:]
    private var lastGlobalCheckAt: [MTPeerKey: TimeInterval] = [:]

    private init() {}

    private func emitRevision(_ revision: Int32) {
        let shouldSchedule = self.lock.withLock { () -> Bool in
            if self.revisionFlushScheduled {
                return false
            }
            self.revisionFlushScheduled = true
            return true
        }
        let _ = revision
        if shouldSchedule {
            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    return
                }
                let latest = self.lock.withLock { () -> Int32 in
                    self.revisionFlushScheduled = false
                    return self.revisionValue
                }
                self.revisionPromise.set(latest)
            }
        }
    }

    public var revisionSignal: Signal<Int32, NoError> {
        return self.revisionPromise.get()
    }

    public var currentRevision: Int32 {
        return self.lock.withLock {
            return self.revisionValue
        }
    }

    public var trackedPeerKeys: Set<MTPeerKey> {
        return self.lock.withLock {
            self.ensureLoadedLocked()
            return self.touchedKeys
        }
    }

    private func rootDirectoryPathLocked() -> String {
        if let env = MTCore.environment {
            return env.mediatokPath
        }
        return (NSTemporaryDirectory() as NSString).appendingPathComponent("mediatok")
    }

    private func configFileURL() -> URL {
        return URL(fileURLWithPath: (self.rootDirectoryPathLocked() as NSString).appendingPathComponent("visual_profiles.json"))
    }

    private func avatarsDirectoryURL() -> URL {
        return URL(fileURLWithPath: (self.rootDirectoryPathLocked() as NSString).appendingPathComponent("visual_avatars"), isDirectory: true)
    }

    private func ensureLoadedLocked() {
        if self.loaded {
            return
        }
        self.loaded = true
        let url = self.configFileURL()
        let bakUrl = URL(fileURLWithPath: url.path + ".bak")
        var decoded: [String: MTVisualPeerOverride]?
        if let data = try? Data(contentsOf: url),
           let primary = try? JSONDecoder().decode([String: MTVisualPeerOverride].self, from: data) {
            decoded = primary
        } else if let bakData = try? Data(contentsOf: bakUrl),
                  let backup = try? JSONDecoder().decode([String: MTVisualPeerOverride].self, from: bakData) {
            decoded = backup
            try? bakData.write(to: url, options: [.atomic])
        }
        guard let decoded else {
            return
        }
        self.entries = decoded
        for (rawKey, item) in decoded {
            if let key = MTPeerKey(string: rawKey) {
                self.touchedKeys.insert(key)
            }
            if !item.avatarFileName.isEmpty && item.avatarFileId != 0 {
                let avatarURL = self.avatarsDirectoryURL().appendingPathComponent(item.avatarFileName)
                if FileManager.default.fileExists(atPath: avatarURL.path) {
                    self.fileIdToPath[item.avatarFileId] = avatarURL.path
                }
            }
            if !item.avatarVideoFileName.isEmpty && item.avatarVideoFileId != 0 {
                let videoURL = self.avatarsDirectoryURL().appendingPathComponent(item.avatarVideoFileName)
                if FileManager.default.fileExists(atPath: videoURL.path) {
                    self.fileIdToVideoPath[item.avatarVideoFileId] = videoURL.path
                }
            }
        }
    }

    private func persistLocked() {
        let dir = URL(fileURLWithPath: self.rootDirectoryPathLocked(), isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let data = try? encoder.encode(self.entries) {
            let url = self.configFileURL()
            let bakUrl = URL(fileURLWithPath: url.path + ".bak")
            if FileManager.default.fileExists(atPath: url.path),
               let existing = try? Data(contentsOf: url), !existing.isEmpty {
                try? existing.write(to: bakUrl, options: [.atomic])
            }
            if (try? data.write(to: url, options: [.atomic])) != nil {
                try? data.write(to: bakUrl, options: [.atomic])
            }
        }
    }

    private func recordChangeLocked(touched key: MTPeerKey?) -> Int32 {
        if let key {
            self.touchedKeys.insert(key)
        }
        self.revisionValue = self.revisionValue &+ 1
        return self.revisionValue
    }

    private func removeAvatarFilesLocked(for peerKey: MTPeerKey, keepingFileName: String?, keepingVideoName: String? = nil) {
        let dir = self.avatarsDirectoryURL()
        let photoPrefix = "avatar_\(peerKey.namespace)_\(peerKey.id)_"
        let videoPrefix = "avatar_vid_\(peerKey.namespace)_\(peerKey.id)_"
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else {
            return
        }
        for name in items {
            if name.hasPrefix(photoPrefix) && name != keepingFileName {
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
            } else if name.hasPrefix(videoPrefix) && name != keepingVideoName {
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
            }
        }
    }

    public func allOverrides() -> [(key: MTPeerKey, value: MTVisualPeerOverride)] {
        return self.lock.withLock {
            self.ensureLoadedLocked()
            var byKey: [MTPeerKey: MTVisualPeerOverride] = [:]
            for (rawKey, value) in self.entries {
                guard let key = MTPeerKey(string: rawKey), !value.isEmpty else {
                    continue
                }
                if let prev = byKey[key] {
                    if value.remoteUpdatedAt >= prev.remoteUpdatedAt {
                        byKey[key] = value
                    }
                } else {
                    byKey[key] = value
                }
            }
            return byKey.map { ($0.key, $0.value) }.sorted { $0.0 < $1.0 }
        }
    }

    public func override(for peerKey: MTPeerKey) -> MTVisualPeerOverride? {
        return self.lock.withLock {
            self.ensureLoadedLocked()
            return self.entries[peerKey.stringValue]
        }
    }

    public func setOverride(_ override: MTVisualPeerOverride, for peerKey: MTPeerKey) {
        let nextRevision: Int32 = self.lock.withLock {
            self.ensureLoadedLocked()
            let keyStr = peerKey.stringValue
            let existing = self.entries[keyStr]
            if override.isEmpty {
                if let oldFileId = existing?.avatarFileId, oldFileId != 0 {
                    self.fileIdToPath.removeValue(forKey: oldFileId)
                }
                if let oldVideoId = existing?.avatarVideoFileId, oldVideoId != 0 {
                    self.fileIdToVideoPath.removeValue(forKey: oldVideoId)
                }
                self.removeAvatarFilesLocked(for: peerKey, keepingFileName: nil, keepingVideoName: nil)
                MTVisualProfileStore.clearOwn4kTracking(for: keyStr)
                self.entries.removeValue(forKey: keyStr)
            } else {
                var normalized = override
                let mainList = MTVisualProfileStore.splitUsernames(override.username)
                var alsoList = [String]()
                let mainToken = mainList.first ?? ""
                if mainList.count > 1 {
                    alsoList.append(contentsOf: mainList.dropFirst())
                }
                for item in MTVisualProfileStore.splitUsernames(override.alsoUsernames) {
                    if item.lowercased() != mainToken.lowercased() && !alsoList.contains(where: { $0.lowercased() == item.lowercased() }) {
                        alsoList.append(item)
                    }
                }
                let phoneList = MTVisualProfileStore.splitPhones(override.phone)
                let mainPhone = phoneList.first ?? ""
                var extraPhones = [String]()
                if phoneList.count > 1 {
                    extraPhones.append(contentsOf: phoneList.dropFirst())
                }
                for item in MTVisualProfileStore.splitPhones(override.alsoPhones) {
                    if item != mainPhone && !extraPhones.contains(item) {
                        extraPhones.append(item)
                    }
                }
                normalized.name = override.name.trimmingCharacters(in: .whitespacesAndNewlines)
                normalized.username = mainToken
                normalized.alsoUsernames = alsoList.joined(separator: ", ")
                normalized.bio = override.bio.trimmingCharacters(in: .whitespacesAndNewlines)
                normalized.phone = mainPhone
                normalized.alsoPhones = extraPhones.joined(separator: ", ")
                if normalized.avatarFileName.isEmpty, let oldFileId = existing?.avatarFileId, oldFileId != 0 {
                    self.fileIdToPath.removeValue(forKey: oldFileId)
                    if let oldVideoId = existing?.avatarVideoFileId, oldVideoId != 0 {
                        self.fileIdToVideoPath.removeValue(forKey: oldVideoId)
                    }
                    self.removeAvatarFilesLocked(for: peerKey, keepingFileName: nil, keepingVideoName: nil)
                }
                if normalized.avatarFileName.isEmpty {
                    MTVisualProfileStore.clearOwn4kTracking(for: keyStr)
                }
                if let existing, normalized.avatarFileId != 0, normalized.avatarFileId == existing.avatarFileId, normalized.remoteUpdatedAt < existing.remoteUpdatedAt {
                    normalized.remotePhotoUrl = existing.remotePhotoUrl
                    normalized.remoteVideoUrl = existing.remoteVideoUrl
                    normalized.remoteUpdatedAt = existing.remoteUpdatedAt
                }
                self.entries[keyStr] = normalized
            }
            self.persistLocked()
            return self.recordChangeLocked(touched: peerKey)
        }
        self.emitRevision(nextRevision)
    }

    @discardableResult
    public func saveAvatarData(_ data: Data, width: Int, height: Int, for peerKey: MTPeerKey, remoteMeta: (photoUrl: String, videoUrl: String, updatedAt: Int64)? = nil) -> MTVisualAvatarInfo? {
        let dir = self.avatarsDirectoryURL()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileId = -abs(Int64(Date().timeIntervalSince1970 * 1000.0) &* 1009 &+ Int64.random(in: 1 ... 999))
        let fileName = "avatar_\(peerKey.namespace)_\(peerKey.id)_\(abs(fileId)).jpg"
        let url = dir.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: [.atomic])
        } catch {
            MTLog.error("visualProfile", "save avatar failed: \(error.localizedDescription)")
            return nil
        }

        let outcome: (info: MTVisualAvatarInfo, revision: Int32, oldURLs: [URL]) = self.lock.withLock {
            self.ensureLoadedLocked()
            var cur = self.entries[peerKey.stringValue] ?? MTVisualPeerOverride()
            var oldURLs: [URL] = []
            if !cur.avatarFileName.isEmpty && cur.avatarFileName != fileName {
                oldURLs.append(dir.appendingPathComponent(cur.avatarFileName))
            }
            if !cur.avatarVideoFileName.isEmpty {
                oldURLs.append(dir.appendingPathComponent(cur.avatarVideoFileName))
            }
            if cur.avatarFileId != 0 {
                self.fileIdToPath.removeValue(forKey: cur.avatarFileId)
            }
            if cur.avatarVideoFileId != 0 {
                self.fileIdToVideoPath.removeValue(forKey: cur.avatarVideoFileId)
            }
            cur.avatarFileName = fileName
            cur.avatarWidth = max(1, width)
            cur.avatarHeight = max(1, height)
            cur.avatarFileId = fileId
            cur.avatarVideoFileName = ""
            cur.avatarVideoFileId = 0
            if let remoteMeta {
                cur.remotePhotoUrl = remoteMeta.photoUrl
                cur.remoteVideoUrl = remoteMeta.videoUrl
                cur.remoteUpdatedAt = remoteMeta.updatedAt
            } else {
                cur.remoteUpdatedAt = Int64(Date().timeIntervalSince1970)
            }
            self.entries[peerKey.stringValue] = cur
            self.fileIdToPath[fileId] = url.path
            self.persistLocked()
            let nextRevision = self.recordChangeLocked(touched: peerKey)
            return (MTVisualAvatarInfo(url: url, width: cur.avatarWidth, height: cur.avatarHeight, fileId: fileId), nextRevision, oldURLs)
        }
        if !outcome.oldURLs.isEmpty {
            DispatchQueue.global(qos: .utility).async {
                let fm = FileManager.default
                for oldUrl in outcome.oldURLs {
                    try? fm.removeItem(at: oldUrl)
                }
            }
        }
        self.emitRevision(outcome.revision)
        return outcome.info
    }

    @discardableResult
    public func saveAvatarVideoData(_ videoData: Data, coverData: Data, width: Int, height: Int, for peerKey: MTPeerKey, remoteMeta: (photoUrl: String, videoUrl: String, updatedAt: Int64)? = nil) -> MTVisualAvatarInfo? {
        let dir = self.avatarsDirectoryURL()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let baseTs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let fileId = -abs(baseTs &* 1009 &+ Int64.random(in: 1 ... 999))
        let videoFileId = -abs(baseTs &* 1013 &+ Int64.random(in: 1 ... 999))
        let fileName = "avatar_\(peerKey.namespace)_\(peerKey.id)_\(abs(fileId)).jpg"
        let videoFileName = "avatar_vid_\(peerKey.namespace)_\(peerKey.id)_\(abs(videoFileId)).mp4"
        let url = dir.appendingPathComponent(fileName)
        let videoUrl = dir.appendingPathComponent(videoFileName)
        do {
            try coverData.write(to: url, options: [.atomic])
            try videoData.write(to: videoUrl, options: [.atomic])
        } catch {
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: videoUrl)
            MTLog.error("visualProfile", "save video avatar failed: \(error.localizedDescription)")
            return nil
        }

        let outcome: (info: MTVisualAvatarInfo, revision: Int32, oldURLs: [URL]) = self.lock.withLock {
            self.ensureLoadedLocked()
            var cur = self.entries[peerKey.stringValue] ?? MTVisualPeerOverride()
            var oldURLs: [URL] = []
            if !cur.avatarFileName.isEmpty && cur.avatarFileName != fileName {
                oldURLs.append(dir.appendingPathComponent(cur.avatarFileName))
            }
            if !cur.avatarVideoFileName.isEmpty && cur.avatarVideoFileName != videoFileName {
                oldURLs.append(dir.appendingPathComponent(cur.avatarVideoFileName))
            }
            if cur.avatarFileId != 0 {
                self.fileIdToPath.removeValue(forKey: cur.avatarFileId)
            }
            if cur.avatarVideoFileId != 0 {
                self.fileIdToVideoPath.removeValue(forKey: cur.avatarVideoFileId)
            }
            cur.avatarFileName = fileName
            cur.avatarWidth = max(1, width)
            cur.avatarHeight = max(1, height)
            cur.avatarFileId = fileId
            cur.avatarVideoFileName = videoFileName
            cur.avatarVideoFileId = videoFileId
            if let remoteMeta {
                cur.remotePhotoUrl = remoteMeta.photoUrl
                cur.remoteVideoUrl = remoteMeta.videoUrl
                cur.remoteUpdatedAt = remoteMeta.updatedAt
            } else {
                cur.remoteUpdatedAt = Int64(Date().timeIntervalSince1970)
            }
            self.entries[peerKey.stringValue] = cur
            self.fileIdToPath[fileId] = url.path
            self.fileIdToVideoPath[videoFileId] = videoUrl.path
            self.persistLocked()
            let nextRevision = self.recordChangeLocked(touched: peerKey)
            return (MTVisualAvatarInfo(url: url, width: cur.avatarWidth, height: cur.avatarHeight, fileId: fileId, videoUrl: videoUrl, videoFileId: videoFileId), nextRevision, oldURLs)
        }
        if !outcome.oldURLs.isEmpty {
            DispatchQueue.global(qos: .utility).async {
                let fm = FileManager.default
                for oldUrl in outcome.oldURLs {
                    try? fm.removeItem(at: oldUrl)
                }
            }
        }
        self.emitRevision(outcome.revision)
        return outcome.info
    }

    public func removeAvatar(for peerKey: MTPeerKey) {
        let nextRevision: Int32? = self.lock.withLock {
            self.ensureLoadedLocked()
            let keyStr = peerKey.stringValue
            guard var cur = self.entries[keyStr] else {
                return nil
            }
            if cur.avatarFileId != 0 {
                self.fileIdToPath.removeValue(forKey: cur.avatarFileId)
            }
            if cur.avatarVideoFileId != 0 {
                self.fileIdToVideoPath.removeValue(forKey: cur.avatarVideoFileId)
            }
            self.removeAvatarFilesLocked(for: peerKey, keepingFileName: nil, keepingVideoName: nil)
            MTVisualProfileStore.clearOwn4kTracking(for: keyStr)
            cur.avatarFileName = ""
            cur.avatarWidth = 0
            cur.avatarHeight = 0
            cur.avatarFileId = 0
            cur.avatarVideoFileName = ""
            cur.avatarVideoFileId = 0
            if cur.isEmpty {
                self.entries.removeValue(forKey: keyStr)
            } else {
                self.entries[keyStr] = cur
            }
            self.persistLocked()
            return self.recordChangeLocked(touched: peerKey)
        }
        if let nextRevision {
            self.emitRevision(nextRevision)
        }
    }

    // MARK: - Query helpers

    public func name(for peerKey: MTPeerKey) -> String? {
        guard let v = self.override(for: peerKey)?.name, !v.isEmpty else {
            return nil
        }
        return v
    }

    public func bio(for peerKey: MTPeerKey) -> String? {
        guard let v = self.override(for: peerKey)?.bio, !v.isEmpty else {
            return nil
        }
        return v
    }

    public func phone(for peerKey: MTPeerKey) -> String? {
        guard let ov = self.override(for: peerKey) else {
            return nil
        }
        let mainTokens = MTVisualProfileStore.splitPhones(ov.phone)
        if let first = mainTokens.first {
            return first
        }
        return MTVisualProfileStore.splitPhones(ov.alsoPhones).first
    }

    public static func splitPhones(_ raw: String) -> [String] {
        let separators = CharacterSet(charactersIn: ",;\n\r")
        var seen = Set<String>()
        var result = [String]()
        for part in raw.components(separatedBy: separators) {
            let clean = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else {
                continue
            }
            if seen.insert(clean).inserted {
                result.append(clean)
            }
        }
        return result
    }

    public func additionalPhones(for peerKey: MTPeerKey) -> [String] {
        guard let ov = self.override(for: peerKey) else {
            return []
        }
        let primary = self.phone(for: peerKey)
        var seen = Set<String>()
        if let primary, !primary.isEmpty {
            seen.insert(primary)
        }
        var result = [String]()
        for item in MTVisualProfileStore.splitPhones(ov.phone).dropFirst() + MTVisualProfileStore.splitPhones(ov.alsoPhones) {
            if seen.insert(item).inserted {
                result.append(item)
            }
        }
        return result
    }

    public func wornStarGift(for peerKey: MTPeerKey) -> MTWornStarGift? {
        return self.override(for: peerKey)?.wornStarGift
    }

    public func setWornStarGift(_ gift: MTWornStarGift?, for peerKey: MTPeerKey) {
        let nextRevision: Int32 = self.lock.withLock {
            self.ensureLoadedLocked()
            let keyStr = peerKey.stringValue
            var cur = self.entries[keyStr] ?? MTVisualPeerOverride()
            cur.wornStarGift = gift
            if cur.isEmpty {
                self.entries.removeValue(forKey: keyStr)
            } else {
                self.entries[keyStr] = cur
            }
            self.persistLocked()
            return self.recordChangeLocked(touched: peerKey)
        }
        self.emitRevision(nextRevision)
    }

    public func badgeMode(for peerKey: MTPeerKey) -> MTVisualBadgeMode {
        return self.override(for: peerKey)?.badgeMode ?? .default
    }

    public func simultaneousBadgeMask(for peerKey: MTPeerKey) -> Int {
        return self.override(for: peerKey)?.simultaneousBadgeMask ?? 0
    }

    public static func starRatingThresholds(for level: Int32) -> (currentBase: Int64, defaultStars: Int64, nextRequired: Int64) {
        let lvl = max(1, level)
        // Official Telegram Star Rating progression thresholds (Level 2 starts at 5,000 stars, etc.)
        let table: [Int64] = [
            0,       // Level 1: 0 .. 4,999
            5_000,   // Level 2: 5,000 .. 11,999
            12_000,  // Level 3: 12,000 .. 18,999
            19_000,  // Level 4: 19,000 .. 26,999
            27_000,  // Level 5: 27,000 .. 39,999
            40_000,  // Level 6: 40,000 .. 59,999
            60_000,  // Level 7: 60,000 .. 84,999
            85_000,  // Level 8: 85,000 .. 119,999
            120_000, // Level 9: 120,000 .. 169,999
            170_000, // Level 10: 170,000 .. 249,999
            250_000  // Level 11+
        ]
        func baseFor(_ n: Int32) -> Int64 {
            let idx = Int(n - 1)
            if idx < table.count {
                return table[max(0, idx)]
            }
            return 250_000 + Int64(idx - (table.count - 1)) * 100_000
        }
        let curBase = baseFor(lvl)
        let nextReq = baseFor(lvl + 1)
        let span = max(1_000, nextReq - curBase)
        let defaultStars = curBase + (span / 4)
        return (curBase, defaultStars, nextReq)
    }

    public func visualStarRating(for peerKey: MTPeerKey) -> (level: Int32, stars: Int64)? {
        guard let ov = self.override(for: peerKey), ov.visualStarLevel > 0 else {
            return nil
        }
        let thresholds = MTVisualProfileStore.starRatingThresholds(for: ov.visualStarLevel)
        let stars = ov.visualStarsCount > 0 ? ov.visualStarsCount : thresholds.defaultStars
        return (ov.visualStarLevel, stars)
    }

    public func customRegDate(for peerKey: MTPeerKey) -> String? {
        guard let v = self.override(for: peerKey)?.customRegDate.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else {
            return nil
        }
        return v
    }

    public func customAccountId(for peerKey: MTPeerKey) -> String? {
        guard let v = self.override(for: peerKey)?.customAccountId.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else {
            return nil
        }
        return v
    }

    public func customDataCenter(for peerKey: MTPeerKey) -> Int? {
        guard let dc = self.override(for: peerKey)?.customDataCenter, (1...5).contains(dc) else {
            return nil
        }
        return dc
    }

    public func customOnlineStatus(for peerKey: MTPeerKey) -> String? {
        guard let v = self.override(for: peerKey)?.customOnlineStatus.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else {
            return nil
        }
        return v
    }

    public func ownerRoleTag(for peerKey: MTPeerKey) -> String? {
        guard let v = self.override(for: peerKey)?.ownerRoleTag.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else {
            return nil
        }
        return v
    }

    public func resolveBadges(
        for peerKey: MTPeerKey,
        isVerified: Bool,
        isPremium: Bool,
        isScam: Bool,
        isFake: Bool
    ) -> (verified: Bool, premium: Bool, scam: Bool, fake: Bool, allowEmojiStatus: Bool) {
        if let mask = self.override(for: peerKey)?.simultaneousBadgeMask, mask != 0 {
            return (
                verified: (mask & 1) != 0 || isVerified,
                premium: (mask & 2) != 0 || isPremium,
                scam: (mask & 4) != 0,
                fake: (mask & 8) != 0,
                allowEmojiStatus: true
            )
        }
        switch self.badgeMode(for: peerKey) {
        case .default:
            return (isVerified, isPremium, isScam, isFake, true)
        case .verified:
            return (true, isPremium, false, false, true)
        case .premium:
            return (isVerified, true, false, false, false)
        case .scam:
            return (false, false, true, false, false)
        case .fake:
            return (false, false, false, true, false)
        case .hide:
            return (false, false, false, false, false)
        }
    }

    public func avatarInfo(for peerKey: MTPeerKey) -> MTVisualAvatarInfo? {
        return self.lock.withLock {
            self.ensureLoadedLocked()
            guard let item = self.entries[peerKey.stringValue],
                  !item.avatarFileName.isEmpty,
                  item.avatarFileId != 0,
                  let cachedPath = self.fileIdToPath[item.avatarFileId] else {
                return nil
            }
            let url = URL(fileURLWithPath: cachedPath)
            var resolvedVideoUrl: URL? = nil
            var resolvedVideoId: Int64 = 0
            if !item.avatarVideoFileName.isEmpty,
               item.avatarVideoFileId != 0,
               let cachedVideoPath = self.fileIdToVideoPath[item.avatarVideoFileId] {
                resolvedVideoUrl = URL(fileURLWithPath: cachedVideoPath)
                resolvedVideoId = item.avatarVideoFileId
            }
            return MTVisualAvatarInfo(url: url, width: max(1, item.avatarWidth), height: max(1, item.avatarHeight), fileId: item.avatarFileId, videoUrl: resolvedVideoUrl, videoFileId: resolvedVideoId)
        }
    }

    public func hasAvatar(for peerKey: MTPeerKey) -> Bool {
        return self.avatarInfo(for: peerKey) != nil
    }

    public func avatarPath(matchingFileId fileId: Int64) -> String? {
        if fileId == 0 {
            return nil
        }
        return self.lock.withLock {
            self.ensureLoadedLocked()
            return self.fileIdToPath[fileId]
        }
    }

    public func videoPath(matchingFileId fileId: Int64) -> String? {
        if fileId == 0 {
            return nil
        }
        return self.lock.withLock {
            self.ensureLoadedLocked()
            return self.fileIdToVideoPath[fileId]
        }
    }

    // MARK: - Global 4K Sync (Hardened)

    private static let own4kPeersDefaultsKey = "mediatok.4k.own_peers.v1"
    private static let own4kHeartbeatDefaultsKey = "mediatok.4k.heartbeat.v1"

    private static func clearOwn4kTracking(for keyStr: String) {
        var ownSet = Set(UserDefaults.standard.stringArray(forKey: MTVisualProfileStore.own4kPeersDefaultsKey) ?? [])
        if ownSet.remove(keyStr) != nil {
            UserDefaults.standard.set(Array(ownSet), forKey: MTVisualProfileStore.own4kPeersDefaultsKey)
        }
        var hb = (UserDefaults.standard.dictionary(forKey: MTVisualProfileStore.own4kHeartbeatDefaultsKey) as? [String: Double]) ?? [:]
        if hb.removeValue(forKey: keyStr) != nil {
            UserDefaults.standard.set(hb, forKey: MTVisualProfileStore.own4kHeartbeatDefaultsKey)
        }
    }

    private static func globalDialogId(for peerKey: MTPeerKey) -> Int64? {
        switch peerKey.namespace {
        case 0:
            return peerKey.id > 0 ? peerKey.id : nil
        case 1, 2:
            return peerKey.id > 0 ? -peerKey.id : nil
        default:
            return nil
        }
    }

    private static func isAllowedCatboxURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains(where: { $0.isWhitespace || $0.isNewline }),
              let comps = URLComponents(string: trimmed),
              let scheme = comps.scheme?.lowercased(),
              scheme == "https",
              let host = comps.host?.lowercased(),
              (host == "files.catbox.moe" || host == "qu.ax"),
              comps.user == nil,
              comps.password == nil else {
            return nil
        }
        if let port = comps.port, port != 443 {
            return nil
        }
        let path = comps.percentEncodedPath
        guard path.count > 2, !path.contains(".."), !path.contains("\\"), let url = comps.url else {
            return nil
        }
        return url
    }

    private static func downloadLimitedData(from url: URL, maxBytes: Int64, completion: @escaping (Data?) -> Void) {
        let req = URLRequest(url: url, timeoutInterval: 45.0)
        URLSession.shared.downloadTask(with: req) { tempUrl, response, _ in
            guard let http = response as? HTTPURLResponse,
                  (200 ... 299).contains(http.statusCode),
                  let tempUrl else {
                completion(nil)
                return
            }
            let attrs = try? FileManager.default.attributesOfItem(atPath: tempUrl.path)
            let fileSize = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            guard fileSize > 0, fileSize <= maxBytes,
                  let data = try? Data(contentsOf: tempUrl),
                  !data.isEmpty,
                  Int64(data.count) <= maxBytes else {
                completion(nil)
                return
            }
            completion(data)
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

    private static let syncCryptoLock = NSLock()
    private static let syncKeychainService = "org.mediatok.sync.v2"
    private static let syncEd25519PrivKey = "mediatok.sync.v2.ed25519_priv.v1"
    private static let syncTofuKeysKey = "mediatok.sync.v2.tofu_pubkeys.v1"

    private static func readSyncKeychainData(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: MTVisualProfileStore.syncKeychainService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return data
    }

    private static func writeSyncKeychainData(_ data: Data, account: String) -> Bool {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: MTVisualProfileStore.syncKeychainService,
            kSecAttrAccount as String: account
        ]
        let updateAttrs: [String: Any] = [
            kSecValueData as String: data
        ]
        if SecItemUpdate(baseQuery as CFDictionary, updateAttrs as CFDictionary) == errSecSuccess {
            return true
        }
        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
    }

    private static func ensureSyncEd25519Key(dialogId: Int64) -> Curve25519.Signing.PrivateKey {
        MTVisualProfileStore.syncCryptoLock.lock()
        defer { MTVisualProfileStore.syncCryptoLock.unlock() }

        let account = dialogId != 0
            ? "mediatok.sync.v2.ed25519.\(dialogId)"
            : "mediatok.sync.v2.ed25519.default"
        let fallbackDefaultsKey = dialogId != 0
            ? "\(MTVisualProfileStore.syncEd25519PrivKey).\(dialogId)"
            : MTVisualProfileStore.syncEd25519PrivKey

        let resolvedKey: Curve25519.Signing.PrivateKey
        if let raw = MTVisualProfileStore.readSyncKeychainData(account: account),
           let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) {
            resolvedKey = key
        } else if let b64 = UserDefaults.standard.string(forKey: fallbackDefaultsKey),
                  let raw = Data(base64Encoded: b64),
                  let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) {
            if MTVisualProfileStore.writeSyncKeychainData(raw, account: account) {
                UserDefaults.standard.removeObject(forKey: fallbackDefaultsKey)
            }
            resolvedKey = key
        } else {
            let key = Curve25519.Signing.PrivateKey()
            let raw = key.rawRepresentation
            if !MTVisualProfileStore.writeSyncKeychainData(raw, account: account) {
                UserDefaults.standard.set(raw.base64EncodedString(), forKey: fallbackDefaultsKey)
            }
            resolvedKey = key
        }

        if dialogId != 0 {
            let keyId = "\(dialogId)"
            let ownPub = resolvedKey.publicKey.rawRepresentation.base64EncodedString()
            var pinnedMap = UserDefaults.standard.dictionary(forKey: MTVisualProfileStore.syncTofuKeysKey) as? [String: String] ?? [:]
            var trusted = (pinnedMap[keyId] ?? "").split(separator: ",").map(String.init).filter { !$0.isEmpty }
            if !trusted.contains(ownPub) {
                trusted.insert(ownPub, at: 0)
                if trusted.count > 1 {
                    trusted = [ownPub]
                }
                pinnedMap[keyId] = trusted.joined(separator: ",")
                UserDefaults.standard.set(pinnedMap, forKey: MTVisualProfileStore.syncTofuKeysKey)
            }
        }
        return resolvedKey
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

    private static func verify4kSyncSignature(dialogId: Int64, payload: [String: Any]) -> Bool {
        guard let sigB64 = payload["sig_v2"] as? String, !sigB64.isEmpty,
              let pubB64 = payload["pub_v2"] as? String, !pubB64.isEmpty,
              let pubData = Data(base64Encoded: pubB64), pubData.count == 32,
              let sigData = Data(base64Encoded: sigB64), sigData.count == 64,
              let pubKey = try? Curve25519.Signing.PublicKey(rawRepresentation: pubData) else {
            return false
        }
        let validSignature: Bool
        if let matDefault = MTVisualProfileStore.canonicalSyncMaterial(dialogId: dialogId, payload: payload, withoutEscapingSlashes: false),
           pubKey.isValidSignature(sigData, for: matDefault) {
            validSignature = true
        } else if let matUnescaped = MTVisualProfileStore.canonicalSyncMaterial(dialogId: dialogId, payload: payload, withoutEscapingSlashes: true),
                  pubKey.isValidSignature(sigData, for: matUnescaped) {
            validSignature = true
        } else {
            validSignature = false
        }
        guard validSignature else {
            return false
        }

        MTVisualProfileStore.syncCryptoLock.lock()
        defer { MTVisualProfileStore.syncCryptoLock.unlock() }
        let keyId = "\(dialogId)"
        var pinnedMap = UserDefaults.standard.dictionary(forKey: MTVisualProfileStore.syncTofuKeysKey) as? [String: String] ?? [:]
        let trustedKeys = (pinnedMap[keyId] ?? "").split(separator: ",").map(String.init).filter { !$0.isEmpty }
        if trustedKeys.contains(pubB64) {
            return true
        }
        if trustedKeys.isEmpty {
            pinnedMap[keyId] = pubB64
            UserDefaults.standard.set(pinnedMap, forKey: MTVisualProfileStore.syncTofuKeysKey)
            return true
        }
        return false
    }

    private static func post4kMetadata(photoUrl: String, videoUrl: String?, ts: Int64, dialogId: Int64, completion: (() -> Void)? = nil) {
        guard let safePhotoUrl = MTVisualProfileStore.isAllowedCatboxURL(photoUrl)?.absoluteString,
              let ntfyUrl = URL(string: "https://ntfy.sh/mt4k_v1_\(dialogId)") else {
            return
        }
        var payload: [String: Any] = [
            "photoUrl": safePhotoUrl,
            "ts": ts
        ]
        if let videoUrl, !videoUrl.isEmpty,
           let safeVideoUrl = MTVisualProfileStore.isAllowedCatboxURL(videoUrl)?.absoluteString {
            payload["videoUrl"] = safeVideoUrl
        }
        let signingKey = MTVisualProfileStore.ensureSyncEd25519Key(dialogId: dialogId)
        payload["pub_v2"] = signingKey.publicKey.rawRepresentation.base64EncodedString()
        guard let canonicalMaterial = MTVisualProfileStore.canonicalSyncMaterial(dialogId: dialogId, payload: payload),
              let sig = try? signingKey.signature(for: canonicalMaterial) else {
            return
        }
        payload["sig_v2"] = sig.base64EncodedString()
        guard JSONSerialization.isValidJSONObject(payload),
              let jsonData = try? JSONSerialization.data(withJSONObject: payload, options: []) else {
            return
        }
        func sendAttempt(_ attempt: Int) {
            var req = URLRequest(url: ntfyUrl, timeoutInterval: 20.0)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("MediaTok/4K", forHTTPHeaderField: "User-Agent")
            req.httpBody = jsonData
            URLSession.shared.dataTask(with: req) { _, response, _ in
                if attempt <= 1, let http = response as? HTTPURLResponse,
                   (http.statusCode == 429 || http.statusCode == 502 || http.statusCode == 503 || http.statusCode == 504) {
                    let delay: TimeInterval = (http.statusCode == 429) ? 20.0 : 5.0
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay) {
                        sendAttempt(attempt + 1)
                    }
                    return
                }
                if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    completion?()
                }
            }.resume()
        }
        sendAttempt(1)
    }

    private static func parseImageDimensions(data: Data) -> (Int, Int) {
        let bytes = [UInt8](data)
        if bytes.count >= 24 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47 {
            let w = (Int(bytes[16]) << 24) | (Int(bytes[17]) << 16) | (Int(bytes[18]) << 8) | Int(bytes[19])
            let h = (Int(bytes[20]) << 24) | (Int(bytes[21]) << 16) | (Int(bytes[22]) << 8) | Int(bytes[23])
            if w > 0 && h > 0 {
                return (w, h)
            }
        }
        if bytes.count >= 4 && bytes[0] == 0xFF && bytes[1] == 0xD8 {
            var i = 2
            while i + 8 < bytes.count {
                if bytes[i] != 0xFF {
                    i += 1
                    continue
                }
                let marker = bytes[i + 1]
                if marker == 0xC0 || marker == 0xC1 || marker == 0xC2 || marker == 0xC3 {
                    let h = (Int(bytes[i + 5]) << 8) | Int(bytes[i + 6])
                    let w = (Int(bytes[i + 7]) << 8) | Int(bytes[i + 8])
                    if w > 0 && h > 0 {
                        return (w, h)
                    }
                    break
                } else if marker == 0xD8 || marker == 0xD9 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7) {
                    i += 2
                } else {
                    let segLen = (Int(bytes[i + 2]) << 8) | Int(bytes[i + 3])
                    if segLen < 2 {
                        break
                    }
                    i += 2 + segLen
                }
            }
        }
        return (1920, 1920)
    }

    private static func uploadToQuAxFallback(data: Data, fileName: String, completion: @escaping (String?) -> Void) {
        guard let url = URL(string: "https://qu.ax/upload.php") else {
            completion(nil)
            return
        }
        let boundary = "----MediaTok4kQuAx\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        var req = URLRequest(url: url, timeoutInterval: 35.0)
        req.httpMethod = "POST"
        req.setValue("MediaTok/4K", forHTTPHeaderField: "User-Agent")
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

        URLSession.shared.dataTask(with: req) { respData, response, _ in
            guard let http = response as? HTTPURLResponse,
                  (200 ... 299).contains(http.statusCode),
                  let respData,
                  respData.count <= 65536,
                  let obj = (try? JSONSerialization.jsonObject(with: respData)) as? [String: Any] else {
                completion(nil)
                return
            }
            if let files = obj["files"] as? [[String: Any]] {
                for item in files {
                    if let urlStr = item["url"] as? String,
                       let allowed = MTVisualProfileStore.isAllowedCatboxURL(urlStr) {
                        completion(allowed.absoluteString)
                        return
                    }
                }
            }
            completion(nil)
        }.resume()
    }

    private static func uploadToCatbox(data: Data, fileName: String, completion: @escaping (String?) -> Void) {
        guard let url = URL(string: "https://catbox.moe/user/api.php") else {
            MTVisualProfileStore.uploadToQuAxFallback(data: data, fileName: fileName, completion: completion)
            return
        }
        let boundary = "----MediaTok4k\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        var req = URLRequest(url: url, timeoutInterval: 18.0)
        req.httpMethod = "POST"
        req.setValue("MediaTok/4K", forHTTPHeaderField: "User-Agent")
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

        URLSession.shared.dataTask(with: req) { respData, response, _ in
            if let http = response as? HTTPURLResponse,
               (200 ... 299).contains(http.statusCode),
               let respData,
               let text = String(data: respData, encoding: .utf8),
               let allowed = MTVisualProfileStore.isAllowedCatboxURL(text) {
                completion(allowed.absoluteString)
                return
            }
            MTVisualProfileStore.uploadToQuAxFallback(data: data, fileName: fileName, completion: completion)
        }.resume()
    }

    public func publishGlobal4kAvatar(for peerKey: MTPeerKey, photoData: Data, videoData: Data?) {
        guard let dialogId = MTVisualProfileStore.globalDialogId(for: peerKey),
              !photoData.isEmpty else {
            return
        }
        let ts = Int64(Date().timeIntervalSince1970)
        let photoFileName = "avatar_\(peerKey.namespace)_\(peerKey.id)_\(ts).jpg"
        MTVisualProfileStore.uploadToCatbox(data: photoData, fileName: photoFileName) { photoUrl in
            guard let photoUrl, !photoUrl.isEmpty else {
                return
            }
            let sendMetadata: (String?) -> Void = { videoUrl in
                MTVisualProfileStore.post4kMetadata(photoUrl: photoUrl, videoUrl: videoUrl, ts: ts, dialogId: dialogId) {
                    let keyStr = peerKey.stringValue
                    self.lock.withLock {
                        var ownSet = Set(UserDefaults.standard.stringArray(forKey: MTVisualProfileStore.own4kPeersDefaultsKey) ?? [])
                        ownSet.insert(keyStr)
                        UserDefaults.standard.set(Array(ownSet), forKey: MTVisualProfileStore.own4kPeersDefaultsKey)
                        var hb = (UserDefaults.standard.dictionary(forKey: MTVisualProfileStore.own4kHeartbeatDefaultsKey) as? [String: Double]) ?? [:]
                        hb[keyStr] = Date().timeIntervalSince1970
                        UserDefaults.standard.set(hb, forKey: MTVisualProfileStore.own4kHeartbeatDefaultsKey)

                        self.ensureLoadedLocked()
                        var cur = self.entries[keyStr] ?? MTVisualPeerOverride()
                        if cur.remoteUpdatedAt <= ts {
                            cur.remotePhotoUrl = photoUrl
                            cur.remoteVideoUrl = videoUrl ?? ""
                            cur.remoteUpdatedAt = ts
                            self.entries[keyStr] = cur
                            self.persistLocked()
                        }
                    }
                }
            }

            if let videoData, !videoData.isEmpty {
                let videoFileName = "avatar_vid_\(peerKey.namespace)_\(peerKey.id)_\(ts).mp4"
                MTVisualProfileStore.uploadToCatbox(data: videoData, fileName: videoFileName) { videoUrl in
                    sendMetadata(videoUrl)
                }
            } else {
                sendMetadata(nil)
            }
        }
    }

    public func checkGlobal4kAvatar(for peerKey: MTPeerKey) {
        guard let dialogId = MTVisualProfileStore.globalDialogId(for: peerKey) else {
            return
        }
        let keyStr = peerKey.stringValue
        let now = Date().timeIntervalSince1970

        let ownHeartbeatTarget: (photoUrl: String, videoUrl: String?)? = self.lock.withLock {
            self.ensureLoadedLocked()
            let ownSet = Set(UserDefaults.standard.stringArray(forKey: MTVisualProfileStore.own4kPeersDefaultsKey) ?? [])
            guard ownSet.contains(keyStr),
                  let existing = self.entries[keyStr],
                  MTVisualProfileStore.isAllowedCatboxURL(existing.remotePhotoUrl) != nil else {
                return nil
            }
            let hb = (UserDefaults.standard.dictionary(forKey: MTVisualProfileStore.own4kHeartbeatDefaultsKey) as? [String: Double]) ?? [:]
            let lastHb = hb[keyStr] ?? 0.0
            if (now - lastHb) >= 28800.0 {
                let vid = existing.remoteVideoUrl.isEmpty ? nil : existing.remoteVideoUrl
                return (existing.remotePhotoUrl, vid)
            }
            return ("", nil)
        }
        if let target = ownHeartbeatTarget {
            if !target.photoUrl.isEmpty {
                MTVisualProfileStore.post4kMetadata(photoUrl: target.photoUrl, videoUrl: target.videoUrl, ts: Int64(now), dialogId: dialogId) {
                    self.lock.withLock {
                        var nextHb = (UserDefaults.standard.dictionary(forKey: MTVisualProfileStore.own4kHeartbeatDefaultsKey) as? [String: Double]) ?? [:]
                        nextHb[keyStr] = now
                        UserDefaults.standard.set(nextHb, forKey: MTVisualProfileStore.own4kHeartbeatDefaultsKey)
                    }
                }
            }
            return
        }

        let shouldCheck: Bool = self.lock.withLock {
            let prev = self.lastGlobalCheckAt[peerKey] ?? 0.0
            if now - prev < 600.0 {
                return false
            }
            self.lastGlobalCheckAt[peerKey] = now
            return true
        }
        guard shouldCheck, let url = URL(string: "https://ntfy.sh/mt4k_v1_\(dialogId)/json?poll=1&since=all") else {
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 15.0)
        req.setValue("MediaTok/4K", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, response, _ in
            guard let http = response as? HTTPURLResponse,
                  (200 ... 299).contains(http.statusCode),
                  let data,
                  data.count <= 262_144,
                  let body = String(data: data, encoding: .utf8) else {
                return
            }
            let maxAllowedTs = Int64(Date().timeIntervalSince1970) + 300
            var latestObj: [String: Any]?
            var latestTs: Int64 = 0
            for line in body.components(separatedBy: .newlines) {
                guard let parsed = MTVisualProfileStore.unwrapNtfyJsonLine(line) else {
                    continue
                }
                let p = parsed["photoUrl"] as? String ?? ""
                guard MTVisualProfileStore.isAllowedCatboxURL(p) != nil else {
                    continue
                }
                let candidateTs: Int64
                if let v = parsed["ts"] as? Int64 { candidateTs = v }
                else if let v = parsed["ts"] as? Int { candidateTs = Int64(v) }
                else if let v = parsed["ts"] as? Double { candidateTs = Int64(v) }
                else { candidateTs = 0 }
                guard candidateTs > 0 && candidateTs <= maxAllowedTs else {
                    continue
                }
                guard MTVisualProfileStore.verify4kSyncSignature(dialogId: dialogId, payload: parsed) else {
                    continue
                }
                if candidateTs >= latestTs {
                    latestObj = parsed
                    latestTs = candidateTs
                }
            }
            guard let obj = latestObj, latestTs > 0 else {
                return
            }
            let remoteTs = latestTs
            let photoUrlStr = obj["photoUrl"] as? String ?? ""
            let rawVideoUrlStr = obj["videoUrl"] as? String ?? ""
            guard let photoUrl = MTVisualProfileStore.isAllowedCatboxURL(photoUrlStr) else {
                return
            }
            let validatedVideoUrl = MTVisualProfileStore.isAllowedCatboxURL(rawVideoUrlStr)
            let safeVideoUrlStr = validatedVideoUrl?.absoluteString ?? ""

            let alreadyNewer = self.lock.withLock {
                self.ensureLoadedLocked()
                return remoteTs <= (self.entries[peerKey.stringValue]?.remoteUpdatedAt ?? 0)
            }
            if alreadyNewer {
                return
            }
            MTVisualProfileStore.downloadLimitedData(from: photoUrl, maxBytes: 15 * 1024 * 1024) { photoData in
                guard let photoData, !photoData.isEmpty else {
                    return
                }
                let (w, h) = MTVisualProfileStore.parseImageDimensions(data: photoData)
                let applyRemote: (Data?) -> Void = { videoData in
                    let stillNeeded = self.lock.withLock {
                        self.ensureLoadedLocked()
                        return remoteTs > (self.entries[peerKey.stringValue]?.remoteUpdatedAt ?? 0)
                    }
                    guard stillNeeded else {
                        return
                    }
                    let meta = (photoUrl: photoUrl.absoluteString, videoUrl: videoData != nil ? safeVideoUrlStr : "", updatedAt: remoteTs)
                    if let videoData, !videoData.isEmpty {
                        self.saveAvatarVideoData(videoData, coverData: photoData, width: w, height: h, for: peerKey, remoteMeta: meta)
                    } else {
                        self.saveAvatarData(photoData, width: w, height: h, for: peerKey, remoteMeta: meta)
                    }
                }
                if let videoUrl = validatedVideoUrl {
                    MTVisualProfileStore.downloadLimitedData(from: videoUrl, maxBytes: 25 * 1024 * 1024) { videoData in
                        if let videoData, !videoData.isEmpty {
                            applyRemote(videoData)
                        } else {
                            applyRemote(nil)
                        }
                    }
                } else {
                    applyRemote(nil)
                }
            }
        }.resume()
    }

    // MARK: - Usernames

    public static func normalizeUsername(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["https://t.me/", "http://t.me/", "t.me/"] {
            if s.lowercased().hasPrefix(prefix) {
                s = String(s.dropFirst(prefix.count))
                break
            }
        }
        while s.hasPrefix("@") || s.hasPrefix("/") {
            s.removeFirst()
        }
        while s.hasSuffix("/") {
            s.removeLast()
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func splitUsernames(_ raw: String) -> [String] {
        let separators = CharacterSet(charactersIn: " ,;\n\r\t")
        var seen = Set<String>()
        var result = [String]()
        for part in raw.components(separatedBy: separators) {
            let clean = self.normalizeUsername(part)
            guard !clean.isEmpty else {
                continue
            }
            let lower = clean.lowercased()
            if seen.insert(lower).inserted {
                result.append(clean)
            }
        }
        return result
    }

    public func resolveMainUsername(for peerKey: MTPeerKey, realMain: String?) -> String? {
        guard let ov = self.override(for: peerKey) else {
            return realMain
        }
        let mainTokens = MTVisualProfileStore.splitUsernames(ov.username)
        if let first = mainTokens.first {
            return first
        }
        if let realMain, !realMain.isEmpty {
            return realMain
        }
        let alsoTokens = MTVisualProfileStore.splitUsernames(ov.alsoUsernames)
        return alsoTokens.first ?? realMain
    }

    public func resolveAdditionalUsernames(for peerKey: MTPeerKey, realActive: [String], resolvedMain: String?) -> [String] {
        var result = [String]()
        var seen = Set<String>()
        if let mainLower = resolvedMain?.lowercased(), !mainLower.isEmpty {
            seen.insert(mainLower)
        }
        for name in realActive {
            let lower = name.lowercased()
            if !lower.isEmpty && seen.insert(lower).inserted {
                result.append(name)
            }
        }
        if let ov = self.override(for: peerKey) {
            for token in MTVisualProfileStore.splitUsernames(ov.username).dropFirst() + MTVisualProfileStore.splitUsernames(ov.alsoUsernames) {
                let lower = token.lowercased()
                if seen.insert(lower).inserted {
                    result.append(token)
                }
            }
        }
        return result
    }

    public func isVisualOnlyUsername(_ rawUsername: String, for peerKey: MTPeerKey) -> Bool {
        let clean = MTVisualProfileStore.normalizeUsername(rawUsername).lowercased()
        guard !clean.isEmpty, let ov = self.override(for: peerKey) else {
            return false
        }
        let all = MTVisualProfileStore.splitUsernames(ov.username) + MTVisualProfileStore.splitUsernames(ov.alsoUsernames)
        return all.contains { $0.lowercased() == clean }
    }

    private static func normalizePhoneDigits(_ raw: String) -> String {
        var digits = ""
        digits.reserveCapacity(raw.count)
        for ch in raw where ch >= "0" && ch <= "9" {
            digits.append(ch)
        }
        return digits
    }

    public func isVisualOnlyPhone(_ rawPhone: String, for peerKey: MTPeerKey) -> Bool {
        let clean = MTVisualProfileStore.normalizePhoneDigits(rawPhone)
        guard !clean.isEmpty, let ov = self.override(for: peerKey) else {
            return false
        }
        let all = MTVisualProfileStore.splitPhones(ov.phone) + MTVisualProfileStore.splitPhones(ov.alsoPhones)
        return all.contains { MTVisualProfileStore.normalizePhoneDigits($0) == clean }
    }

    public func profileColorIndex(for peerKey: MTPeerKey) -> Int32? {
        guard let ov = self.override(for: peerKey), ov.profileColorIndex >= 0 else {
            return nil
        }
        return ov.profileColorIndex
    }

    public func profileBgEmojiId(for peerKey: MTPeerKey) -> Int64? {
        guard let ov = self.override(for: peerKey), ov.profileBgEmojiId != 0 else {
            return nil
        }
        return ov.profileBgEmojiId
    }

    public func bumpRevision() {
        let rev: Int32 = self.lock.withLock {
            self.revisionValue &+= 1
            return self.revisionValue
        }
        self.emitRevision(rev)
    }
}
