import Foundation
import UIKit
import Security
import WebKit
import SafariServices
import AuthenticationServices
import CryptoKit
import MTHooks
import MTSettingsUI

internal func mtEffectiveSyncBaseURL() -> String {
    let custom = MTMediaTokWave9Tools.customSyncMirrorUrl.trimmingCharacters(in: .whitespacesAndNewlines)
    if custom.lowercased().hasPrefix("https://"),
       let comps = URLComponents(string: custom),
       let host = comps.host, !host.isEmpty,
       comps.user == nil, comps.password == nil {
        var clean = custom
        while clean.hasSuffix("/") {
            clean.removeLast()
        }
        return clean
    }
    return "https://mediatok-ota.existentialconflicts.workers.dev"
}

internal var mtWorkerOAuthBaseURL: String {
    return mtEffectiveSyncBaseURL()
}

// MARK: - Spotify OAuth Token Keychain Storage & Live Activity Fetcher

internal struct MTSpotifyTokenBundle: Codable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: TimeInterval

    private enum CodingKeys: String, CodingKey {
        case accessToken
        case refreshToken
        case expiresAt
    }
}

internal enum MTSpotifyTokenKeychain {
    private static let service = "com.mediatok.oauth.spotify.v1"
    private static let account = "spotify_tokens"

    static func save(accessToken: String, refreshToken: String, expiresIn: Int) {
        let existing = load()
        let finalRefresh = refreshToken.isEmpty ? (existing?.refreshToken ?? "") : refreshToken
        let bundle = MTSpotifyTokenBundle(
            accessToken: accessToken,
            refreshToken: finalRefresh,
            expiresAt: Date().timeIntervalSince1970 + TimeInterval(max(60, expiresIn - 60))
        )
        guard let data = try? JSONEncoder().encode(bundle) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load() -> MTSpotifyTokenBundle? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data,
              let bundle = try? JSONDecoder().decode(MTSpotifyTokenBundle.self, from: data) else {
            return nil
        }
        return bundle
    }

    static func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

internal struct MTLiveActivityPayload: Codable, Equatable {
    let platform: String
    let header: String
    let title: String
    let subtitle: String
    let artworkUrl: String
    let progress: Double?
    let elapsedText: String
    let durationText: String
    let externalUrl: String
    let accentHex: UInt32
    let updatedAt: Int64

    private enum CodingKeys: String, CodingKey {
        case platform
        case header
        case title
        case subtitle
        case artworkUrl
        case progress
        case elapsedText
        case durationText
        case externalUrl
        case accentHex
        case updatedAt
    }

    init(
        platform: String,
        header: String,
        title: String,
        subtitle: String = "",
        artworkUrl: String = "",
        progress: Double? = nil,
        elapsedText: String = "",
        durationText: String = "",
        externalUrl: String = "",
        accentHex: UInt32 = 0x1DB954,
        updatedAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.platform = platform
        self.header = header
        self.title = title
        self.subtitle = subtitle
        self.artworkUrl = artworkUrl
        self.progress = progress
        self.elapsedText = elapsedText
        self.durationText = durationText
        self.externalUrl = externalUrl
        self.accentHex = accentHex
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.platform = (try? c.decode(String.self, forKey: .platform)) ?? ""
        self.header = (try? c.decode(String.self, forKey: .header)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.subtitle = (try? c.decode(String.self, forKey: .subtitle)) ?? ""
        self.artworkUrl = (try? c.decode(String.self, forKey: .artworkUrl)) ?? ""
        self.progress = try? c.decodeIfPresent(Double.self, forKey: .progress)
        self.elapsedText = (try? c.decode(String.self, forKey: .elapsedText)) ?? ""
        self.durationText = (try? c.decode(String.self, forKey: .durationText)) ?? ""
        self.externalUrl = (try? c.decode(String.self, forKey: .externalUrl)) ?? ""
        self.accentHex = (try? c.decode(UInt32.self, forKey: .accentHex)) ?? 0x1DB954
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? 0
    }
}

internal struct MTWorkerSyncedConnection: Codable, Equatable {
    let id: String
    let handle: String
    let profileUrl: String
    let verified: Bool
    let showOnProfile: Bool
    let showActivity: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case handle
        case profileUrl
        case verified
        case showOnProfile
        case showActivity
    }

    init(id: String, handle: String, profileUrl: String = "", verified: Bool = true, showOnProfile: Bool = true, showActivity: Bool = true) {
        self.id = id
        self.handle = handle
        self.profileUrl = profileUrl
        self.verified = verified
        self.showOnProfile = showOnProfile
        self.showActivity = showActivity
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(String.self, forKey: .id)) ?? ""
        self.handle = (try? c.decode(String.self, forKey: .handle)) ?? ""
        self.profileUrl = (try? c.decode(String.self, forKey: .profileUrl)) ?? ""
        self.verified = (try? c.decode(Bool.self, forKey: .verified)) ?? true
        self.showOnProfile = (try? c.decode(Bool.self, forKey: .showOnProfile)) ?? true
        self.showActivity = (try? c.decode(Bool.self, forKey: .showActivity)) ?? true
    }
}

internal struct MTWorkerProfileIntegrationsPayload: Codable {
    let userId: String
    let updatedAt: Int64
    let pub_v2: String
    let connections: [MTWorkerSyncedConnection]
    let liveActivity: MTLiveActivityPayload?

    private enum CodingKeys: String, CodingKey {
        case userId
        case updatedAt
        case pub_v2
        case connections
        case liveActivity
    }

    init(userId: String, updatedAt: Int64, pub_v2: String, connections: [MTWorkerSyncedConnection], liveActivity: MTLiveActivityPayload?) {
        self.userId = userId
        self.updatedAt = updatedAt
        self.pub_v2 = pub_v2
        self.connections = connections
        self.liveActivity = liveActivity
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.userId = (try? c.decode(String.self, forKey: .userId)) ?? ""
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? 0
        self.pub_v2 = (try? c.decode(String.self, forKey: .pub_v2)) ?? ""
        self.connections = (try? c.decode([MTWorkerSyncedConnection].self, forKey: .connections)) ?? []
        self.liveActivity = try? c.decodeIfPresent(MTLiveActivityPayload.self, forKey: .liveActivity)
    }
}

internal final class MTSpotifyLiveActivityFetcher {
    static let shared = MTSpotifyLiveActivityFetcher()

    private let lock = NSLock()
    private var cached: MTLiveActivityPayload?
    private var lastFetchedAt: TimeInterval = 0
    private var inFlight = false

    private init() {}

    func currentActivity(onUpdate: @escaping (MTLiveActivityPayload?) -> Void) -> MTLiveActivityPayload? {
        guard let bundle = MTSpotifyTokenKeychain.load(), !bundle.accessToken.isEmpty else {
            return nil
        }
        let now = Date().timeIntervalSince1970
        self.lock.lock()
        let cur = self.cached
        let stale = (now - self.lastFetchedAt) > 20.0
        let shouldFetch = stale && !self.inFlight
        if shouldFetch { self.inFlight = true }
        self.lock.unlock()

        if shouldFetch {
            if now >= bundle.expiresAt && !bundle.refreshToken.isEmpty {
                self.refreshAndFetch(refreshToken: bundle.refreshToken, onUpdate: onUpdate)
            } else {
                self.fetchCurrentlyPlaying(accessToken: bundle.accessToken, refreshToken: bundle.refreshToken, allowRetry: true, onUpdate: onUpdate)
            }
        }
        if let cur, Int64(now) - cur.updatedAt < 180 {
            return cur
        }
        return nil
    }

    private func refreshAndFetch(refreshToken: String, onUpdate: @escaping (MTLiveActivityPayload?) -> Void) {
        guard let url = URL(string: "\(mtWorkerOAuthBaseURL)/oauth/spotify/refresh") else {
            self.finishFetch(nil, onUpdate: onUpdate)
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 10.0)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["refresh_token": refreshToken])
        MTMediaTokWave9Tools.urlSession(for: url).dataTask(with: req) { [weak self] data, _, _ in
            guard let self else { return }
            guard let data,
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let newAccess = json["access_token"] as? String, !newAccess.isEmpty else {
                self.finishFetch(nil, onUpdate: onUpdate)
                return
            }
            let newRefresh = (json["refresh_token"] as? String) ?? refreshToken
            let expiresIn = (json["expires_in"] as? Int) ?? 3600
            MTSpotifyTokenKeychain.save(accessToken: newAccess, refreshToken: newRefresh, expiresIn: expiresIn)
            self.fetchCurrentlyPlaying(accessToken: newAccess, refreshToken: newRefresh, allowRetry: false, onUpdate: onUpdate)
        }.resume()
    }

    private func fetchCurrentlyPlaying(accessToken: String, refreshToken: String, allowRetry: Bool, onUpdate: @escaping (MTLiveActivityPayload?) -> Void) {
        guard let url = URL(string: "https://api.spotify.com/v1/me/player/currently-playing") else {
            self.finishFetch(nil, onUpdate: onUpdate)
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 10.0)
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        req.setValue("MediaTok/Spotify", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { [weak self] data, response, _ in
            guard let self else { return }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 && allowRetry && !refreshToken.isEmpty {
                self.refreshAndFetch(refreshToken: refreshToken, onUpdate: onUpdate)
                return
            }
            if code == 204 || data == nil {
                self.finishFetch(nil, onUpdate: onUpdate)
                return
            }
            guard code == 200,
                  let data,
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  (json["is_playing"] as? Bool) == true,
                  let item = json["item"] as? [String: Any],
                  let trackName = item["name"] as? String, !trackName.isEmpty else {
                self.finishFetch(nil, onUpdate: onUpdate)
                return
            }
            let artists = (item["artists"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.joined(separator: ", ") ?? ""
            let album = item["album"] as? [String: Any]
            let images = album?["images"] as? [[String: Any]]
            let artwork = (images?.first?["url"] as? String) ?? ""
            let extUrl = ((item["external_urls"] as? [String: Any])?["spotify"] as? String) ?? "https://open.spotify.com/"
            let progressMs = (json["progress_ms"] as? Double) ?? 0.0
            let durationMs = (item["duration_ms"] as? Double) ?? 0.0
            let progress: Double? = durationMs > 0 ? max(0.0, min(1.0, progressMs / durationMs)) : nil

            let fmtTime: (Double) -> String = { ms in
                let totalSec = max(0, Int(ms / 1000.0))
                return String(format: "%d:%02d", totalSec / 60, totalSec % 60)
            }

            let payload = MTLiveActivityPayload(
                platform: "spotify",
                header: "СЛУШАЕТ SPOTIFY",
                title: trackName,
                subtitle: artists,
                artworkUrl: artwork,
                progress: progress,
                elapsedText: durationMs > 0 ? fmtTime(progressMs) : "",
                durationText: durationMs > 0 ? fmtTime(durationMs) : "",
                externalUrl: extUrl,
                accentHex: 0x1DB954,
                updatedAt: Int64(Date().timeIntervalSince1970)
            )
            self.finishFetch(payload, onUpdate: onUpdate)
        }.resume()
    }

    private func finishFetch(_ payload: MTLiveActivityPayload?, onUpdate: @escaping (MTLiveActivityPayload?) -> Void) {
        self.lock.lock()
        let changed = (self.cached != payload)
        self.cached = payload
        self.lastFetchedAt = Date().timeIntervalSince1970
        self.inFlight = false
        self.lock.unlock()
        if changed {
            DispatchQueue.main.async {
                onUpdate(payload)
            }
        }
    }
}

internal final class MTWorkerIntegrationsSync {
    static let shared = MTWorkerIntegrationsSync()

    private let lock = NSLock()
    private var cache: [Int64: (payload: MTWorkerProfileIntegrationsPayload, fetchedAt: TimeInterval)] = [:]
    private var inFlight = Set<Int64>()
    private var lastPublishedSig: [Int64: String] = [:]

    private init() {}

    func cachedPayload(for dialogId: Int64) -> MTWorkerProfileIntegrationsPayload? {
        self.lock.lock()
        let value = self.cache[dialogId]?.payload
        self.lock.unlock()
        return value
    }

    func fetchIfNeeded(dialogId: Int64, force: Bool = false, onUpdate: @escaping () -> Void) {
        guard dialogId > 0 else { return }
        let now = Date().timeIntervalSince1970
        self.lock.lock()
        let entry = self.cache[dialogId]
        let isStale = force || entry == nil || (now - (entry?.fetchedAt ?? 0)) > 25.0
        let shouldFetch = isStale && !self.inFlight.contains(dialogId)
        if shouldFetch { self.inFlight.insert(dialogId) }
        self.lock.unlock()

        guard shouldFetch, let url = URL(string: "\(mtWorkerOAuthBaseURL)/api/profile-integrations/\(dialogId)") else {
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 10.0)
        req.setValue("MediaTok/IntegrationsSync", forHTTPHeaderField: "User-Agent")
        MTMediaTokWave9Tools.urlSession(for: url).dataTask(with: req) { [weak self] data, response, _ in
            guard let self else { return }
            defer {
                self.lock.lock()
                self.inFlight.remove(dialogId)
                self.lock.unlock()
            }
            guard let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode),
                  let data,
                  let decoded = try? JSONDecoder().decode(MTWorkerProfileIntegrationsPayload.self, from: data) else {
                return
            }
            self.lock.lock()
            let prev = self.cache[dialogId]?.payload
            self.cache[dialogId] = (decoded, Date().timeIntervalSince1970)
            let changed = (prev?.connections != decoded.connections) || (prev?.liveActivity != decoded.liveActivity)
            self.lock.unlock()
            if changed {
                DispatchQueue.main.async { onUpdate() }
            }
        }.resume()
    }

    func publish(dialogId: Int64, connections: [MTWorkerSyncedConnection], liveActivity: MTLiveActivityPayload?) {
        guard dialogId > 0, let url = URL(string: "\(mtWorkerOAuthBaseURL)/api/profile-integrations/\(dialogId)") else {
            return
        }
        let pubKey = MTMediaTokWave9Tools.syncOwnerPublicKeyBase64(dialogId: dialogId)
        let payload = MTWorkerProfileIntegrationsPayload(
            userId: "\(dialogId)",
            updatedAt: Int64(Date().timeIntervalSince1970),
            pub_v2: pubKey,
            connections: connections,
            liveActivity: liveActivity
        )
        guard let body = try? JSONEncoder().encode(payload) else { return }
        let sig = "\(connections.map { "\($0.id):\($0.handle):\($0.showOnProfile):\($0.showActivity):\($0.verified)" }.joined(separator: ";"))|\(liveActivity?.platform ?? "")|\(liveActivity?.title ?? "")|\(liveActivity?.subtitle ?? "")"
        self.lock.lock()
        if self.lastPublishedSig[dialogId] == sig {
            self.lock.unlock()
            return
        }
        self.lastPublishedSig[dialogId] = sig
        self.cache[dialogId] = (payload, Date().timeIntervalSince1970)
        self.lock.unlock()

        var req = URLRequest(url: url, timeoutInterval: 12.0)
        req.httpMethod = "PUT"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("MediaTok/IntegrationsSync", forHTTPHeaderField: "User-Agent")
        req.httpBody = body
        MTMediaTokWave9Tools.urlSession(for: url).dataTask(with: req) { _, _, _ in }.resume()
    }
}

// MARK: - External Services Live Activity Fetcher (Letterboxd, RanobeLib, MangaLib, Last.fm, SoundCloud via Worker API)

internal final class MTExternalLiveActivityFetcher {
    static let shared = MTExternalLiveActivityFetcher()

    static let supportedProviders: [String] = ["letterboxd", "ranobelib", "mangalib", "lastfm"]

    private let lock = NSLock()
    private var cache: [String: (payload: MTLiveActivityPayload?, fetchedAt: TimeInterval)] = [:]
    private var inFlight = Set<String>()

    private init() {}

    func clearCache() {
        self.lock.lock()
        self.cache.removeAll()
        self.lock.unlock()
    }

    private static func cleanHandleForEndpoint(provider: String, rawHandle: String) -> String? {
        let firstPart = rawHandle.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? rawHandle
        let trimmed = firstPart.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let norm = MTMediaTokCoreLogic.normalizeConnection(platform: provider, raw: trimmed) {
            let slug = norm.handle.hasPrefix("@") ? String(norm.handle.dropFirst()) : norm.handle
            return slug.isEmpty ? nil : slug
        }
        let noAt = trimmed.hasPrefix("@") ? String(trimmed.dropFirst()) : trimmed
        guard !noAt.isEmpty, noAt.count <= 64, !noAt.contains("/"), !noAt.contains(".."), !noAt.contains("\\") else {
            return nil
        }
        return noAt
    }

    func currentActivity(provider: String, handle: String, onUpdate: @escaping (MTLiveActivityPayload?) -> Void) -> MTLiveActivityPayload? {
        let prov = provider.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.supportedProviders.contains(prov),
              let cleanHandle = Self.cleanHandleForEndpoint(provider: prov, rawHandle: handle),
              let encodedHandle = cleanHandle.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return nil
        }
        let cacheKey = "\(prov):\(cleanHandle.lowercased())"
        let now = Date().timeIntervalSince1970

        self.lock.lock()
        let entry = self.cache[cacheKey]
        let isStale = entry == nil || (now - (entry?.fetchedAt ?? 0.0)) > 45.0
        let shouldFetch = isStale && !self.inFlight.contains(cacheKey)
        if shouldFetch {
            self.inFlight.insert(cacheKey)
        }
        self.lock.unlock()

        if shouldFetch {
            let base = mtEffectiveSyncBaseURL()
            guard let url = URL(string: "\(base)/api/integrations/activity/\(prov)/\(encodedHandle)") else {
                self.finishFetch(cacheKey: cacheKey, payload: nil, onUpdate: onUpdate)
                return entry?.payload
            }
            var req = URLRequest(url: url, timeoutInterval: 10.0)
            req.setValue("MediaTok/ExternalActivity", forHTTPHeaderField: "User-Agent")
            MTMediaTokWave9Tools.urlSession(for: url).dataTask(with: req) { [weak self] data, response, _ in
                guard let self else { return }
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard (200 ... 299).contains(status),
                      let data,
                      let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                    self.finishFetch(cacheKey: cacheKey, payload: nil, onUpdate: onUpdate)
                    return
                }
                var parsedPayload: MTLiveActivityPayload?
                if let liveDict = root["liveActivity"] as? [String: Any],
                   let liveData = try? JSONSerialization.data(withJSONObject: liveDict),
                   var decoded = try? JSONDecoder().decode(MTLiveActivityPayload.self, from: liveData),
                   !decoded.title.isEmpty {
                    if decoded.updatedAt <= 0 {
                        decoded = MTLiveActivityPayload(
                            platform: decoded.platform.isEmpty ? prov : decoded.platform,
                            header: decoded.header,
                            title: decoded.title,
                            subtitle: decoded.subtitle,
                            artworkUrl: decoded.artworkUrl,
                            progress: decoded.progress,
                            elapsedText: decoded.elapsedText,
                            durationText: decoded.durationText,
                            externalUrl: decoded.externalUrl,
                            accentHex: decoded.accentHex == 0 ? MTPeerInfoBrandIcons.brandAccentHex(for: prov) : decoded.accentHex,
                            updatedAt: Int64(Date().timeIntervalSince1970)
                        )
                    }
                    parsedPayload = decoded
                }
                self.finishFetch(cacheKey: cacheKey, payload: parsedPayload, onUpdate: onUpdate)
            }.resume()
        }

        return entry?.payload
    }

    private func finishFetch(cacheKey: String, payload: MTLiveActivityPayload?, onUpdate: @escaping (MTLiveActivityPayload?) -> Void) {
        self.lock.lock()
        let prev = self.cache[cacheKey]?.payload
        self.cache[cacheKey] = (payload: payload, fetchedAt: Date().timeIntervalSince1970)
        self.inFlight.remove(cacheKey)
        let changed = (prev != payload)
        self.lock.unlock()
        if changed {
            DispatchQueue.main.async {
                onUpdate(payload)
            }
        }
    }
}

// MARK: - Authentic Brand Vector Icons (Delegates to Official SVG Paths in MTPeerInfoBrandIcons)

internal enum MTIntegrationBrandIcon {
    static func image(for platform: String, size: CGFloat = 28.0, isDark: Bool = true) -> UIImage {
        return MTPeerInfoBrandIcons.image(for: platform, size: size, isDark: isDark)
    }
}

// MARK: - Real 1-Tap Sign-In Engine (Cloudflare Worker OAuth 2.0 PKCE + Steam OpenID 2.0 + Direct Account Web Fallback)

internal enum MTIntegrationPlatform: String, CaseIterable {
    case steam
    case spotify
    case discord
    case youtube
    case roblox
    case twitch
    case github
    case anilist
    case shikimori
    case soundcloud
    case vk
    case letterboxd
    case ranobelib
    case mangalib
    case lastfm
    case mal
    case osu
    case kick
    case tiktok

    var title: String {
        switch self {
        case .steam: return "Steam"
        case .spotify: return "Spotify"
        case .discord: return "Discord"
        case .youtube: return "YouTube"
        case .roblox: return "Roblox"
        case .twitch: return "Twitch"
        case .github: return "GitHub"
        case .anilist: return "AniList"
        case .shikimori: return "Shikimori"
        case .soundcloud: return "SoundCloud"
        case .vk: return "VK"
        case .letterboxd: return "Letterboxd"
        case .ranobelib: return "RanobeLib"
        case .mangalib: return "MangaLib"
        case .lastfm: return "Last.fm"
        case .mal: return "MyAnimeList"
        case .osu: return "osu!"
        case .kick: return "Kick"
        case .tiktok: return "TikTok"
        }
    }

    var redirectUri: String {
        return "mediatok://oauth/\(self.rawValue)"
    }

    var supportsWorkerOAuth: Bool {
        switch self {
        case .steam, .spotify, .discord, .github, .anilist, .shikimori, .twitch, .youtube,
             .soundcloud, .vk, .mal, .osu, .kick, .tiktok, .lastfm:
            return true
        case .roblox, .letterboxd, .ranobelib, .mangalib:
            return false
        }
    }

    var authorizeEndpoint: String {
        switch self {
        case .steam: return "https://steamcommunity.com/openid/login"
        case .spotify: return "https://accounts.spotify.com/authorize"
        case .discord: return "https://discord.com/oauth2/authorize"
        case .youtube: return "https://accounts.google.com/o/oauth2/v2/auth"
        case .roblox: return "https://apis.roblox.com/oauth/v1/authorize"
        case .twitch: return "https://id.twitch.tv/oauth2/authorize"
        case .github: return "https://github.com/login/oauth/authorize"
        case .anilist: return "https://anilist.co/api/v2/oauth/authorize"
        case .shikimori: return "https://shikimori.one/oauth/authorize"
        case .soundcloud: return "https://secure.soundcloud.com/authorize"
        case .vk: return "https://id.vk.com/authorize"
        case .mal: return "https://myanimelist.net/v1/oauth2/authorize"
        case .osu: return "https://osu.ppy.sh/oauth/authorize"
        case .kick: return "https://id.kick.com/oauth/authorize"
        case .tiktok: return "https://www.tiktok.com/v2/auth/authorize/"
        case .lastfm: return "https://www.last.fm/api/auth/"
        case .letterboxd, .ranobelib, .mangalib: return ""
        }
    }

    var tokenEndpoint: String {
        switch self {
        case .steam, .lastfm, .letterboxd, .ranobelib, .mangalib: return ""
        case .spotify: return "https://accounts.spotify.com/api/token"
        case .discord: return "https://discord.com/api/oauth2/token"
        case .youtube: return "https://oauth2.googleapis.com/token"
        case .roblox: return "https://apis.roblox.com/oauth/v1/token"
        case .twitch: return "https://id.twitch.tv/oauth2/token"
        case .github: return "https://github.com/login/oauth/access_token"
        case .anilist: return "https://anilist.co/api/v2/oauth/token"
        case .shikimori: return "https://shikimori.one/oauth/token"
        case .soundcloud: return "https://secure.soundcloud.com/oauth/token"
        case .vk: return "https://id.vk.com/oauth2/auth"
        case .mal: return "https://myanimelist.net/v1/oauth2/token"
        case .osu: return "https://osu.ppy.sh/oauth/token"
        case .kick: return "https://id.kick.com/oauth/token"
        case .tiktok: return "https://open.tiktokapis.com/v2/oauth/token/"
        }
    }

    var scope: String {
        switch self {
        case .steam, .anilist, .shikimori, .mal, .lastfm, .letterboxd, .ranobelib, .mangalib: return ""
        case .spotify: return "user-read-private user-read-currently-playing user-read-playback-state"
        case .discord: return "identify"
        case .youtube: return "https://www.googleapis.com/auth/youtube.readonly"
        case .roblox: return "openid profile"
        case .twitch: return "user:read:email"
        case .github: return "read:user"
        case .soundcloud: return "non-expiring"
        case .vk: return "vkid.personal_info"
        case .osu: return "identify public"
        case .kick: return "user:read"
        case .tiktok: return "user.info.basic"
        }
    }

    var directLoginURL: URL? {
        switch self {
        case .steam:
            return URL(string: "https://steamcommunity.com/openid/login")
        case .spotify:
            return URL(string: "https://accounts.spotify.com/login?continue=https%3A%2F%2Fwww.spotify.com%2Faccount%2Foverview%2F")
        case .discord:
            return URL(string: "https://discord.com/login?redirect_to=%2Fchannels%2F%40me")
        case .youtube:
            return URL(string: "https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fwww.youtube.com%2Faccount")
        case .roblox:
            return URL(string: "https://www.roblox.com/login")
        case .twitch:
            return URL(string: "https://www.twitch.tv/login")
        case .github:
            return URL(string: "https://github.com/login?return_to=https%3A%2F%2Fgithub.com%2Fsettings%2Fprofile")
        case .anilist:
            return URL(string: "https://anilist.co/login")
        case .shikimori:
            return URL(string: "https://shikimori.one/users/sign_in")
        case .soundcloud:
            return URL(string: "https://soundcloud.com/signin")
        case .vk:
            return URL(string: "https://m.vk.com/login")
        case .letterboxd:
            return URL(string: "https://letterboxd.com/sign-in/")
        case .ranobelib:
            return URL(string: "https://ranobelib.me/ru")
        case .mangalib:
            return URL(string: "https://mangalib.me/ru")
        case .lastfm:
            return URL(string: "https://www.last.fm/login")
        case .mal:
            return URL(string: "https://myanimelist.net/login.php")
        case .osu:
            return URL(string: "https://osu.ppy.sh/home")
        case .kick:
            return URL(string: "https://kick.com/")
        case .tiktok:
            return URL(string: "https://www.tiktok.com/login")
        }
    }

    var safariProfileURL: URL? {
        switch self {
        case .steam:
            return URL(string: "https://steamcommunity.com/my")
        case .spotify:
            return URL(string: "https://open.spotify.com/")
        case .discord:
            return URL(string: "https://discord.com/channels/@me")
        case .youtube:
            return URL(string: "https://m.youtube.com/feed/you")
        case .roblox:
            return URL(string: "https://www.roblox.com/home")
        case .twitch:
            return URL(string: "https://m.twitch.tv/")
        case .github:
            return URL(string: "https://github.com/settings/profile")
        case .anilist:
            return URL(string: "https://anilist.co/home")
        case .shikimori:
            return URL(string: "https://shikimori.one/")
        case .soundcloud:
            return URL(string: "https://soundcloud.com/you")
        case .vk:
            return URL(string: "https://m.vk.com/feed")
        case .letterboxd:
            return URL(string: "https://letterboxd.com/")
        case .ranobelib:
            return URL(string: "https://ranobelib.me/ru")
        case .mangalib:
            return URL(string: "https://mangalib.me/ru")
        case .lastfm:
            return URL(string: "https://www.last.fm/home")
        case .mal:
            return URL(string: "https://myanimelist.net/")
        case .osu:
            return URL(string: "https://osu.ppy.sh/home")
        case .kick:
            return URL(string: "https://kick.com/")
        case .tiktok:
            return URL(string: "https://www.tiktok.com/")
        }
    }

    var placeholderHint: String {
        switch self {
        case .youtube: return "@handle или https://youtube.com/@channel"
        case .spotify: return "https://open.spotify.com/user/..."
        case .discord: return "username (например, mediatok)"
        case .github: return "https://github.com/username"
        case .twitch: return "https://twitch.tv/username"
        case .roblox: return "https://www.roblox.com/users/12345/profile"
        case .steam: return "https://steamcommunity.com/id/..."
        case .anilist: return "https://anilist.co/user/..."
        case .shikimori: return "https://shikimori.one/..."
        case .soundcloud: return "https://soundcloud.com/username"
        case .vk: return "https://vk.com/username"
        case .letterboxd: return "https://letterboxd.com/username/"
        case .ranobelib: return "https://ranobelib.me/ru/user/12345"
        case .mangalib: return "https://mangalib.me/ru/user/12345"
        case .lastfm: return "https://www.last.fm/user/username"
        case .mal: return "https://myanimelist.net/profile/username"
        case .osu: return "https://osu.ppy.sh/users/username"
        case .kick: return "https://kick.com/username"
        case .tiktok: return "@username или https://tiktok.com/@username"
        }
    }
}

internal final class MTIntegrationAuthCoordinator: NSObject, ASWebAuthenticationPresentationContextProviding, SFSafariViewControllerDelegate {
    static let shared = MTIntegrationAuthCoordinator()

    private static let clientIdsKey = "mediatok.oauth.client_ids.v1"
    private var activeSession: ASWebAuthenticationSession?
    private weak var anchorWindow: UIWindow?
    private weak var safariPresenter: UIViewController?
    private var safariPlatform: MTIntegrationPlatform?
    private var safariCompletion: ((Result<String, Error>) -> Void)?
    private var safariInitialChangeCount: Int = 0

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        if let w = self.anchorWindow { return w }
        if let w = MTModalPresenter.mainAppWindow() {
            return w
        }
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
           let w = scene.windows.first {
            return w
        }
        return ASPresentationAnchor()
    }

    static func clientId(for platform: MTIntegrationPlatform) -> String {
        let dict = (UserDefaults.standard.dictionary(forKey: clientIdsKey) as? [String: String]) ?? [:]
        return (dict[platform.rawValue] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func setClientId(_ id: String, for platform: MTIntegrationPlatform) {
        var dict = (UserDefaults.standard.dictionary(forKey: clientIdsKey) as? [String: String]) ?? [:]
        dict[platform.rawValue] = id.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(dict, forKey: clientIdsKey)
    }

    func signIn(
        platform: MTIntegrationPlatform,
        from presenter: UIViewController,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        self.anchorWindow = presenter.view.window

        // Primary path: Real Cloudflare Worker OAuth 2.0 PKCE / Steam OpenID 2.0 via ASWebAuthenticationSession
        if platform.supportsWorkerOAuth {
            self.launchWorkerOAuthSession(platform: platform, from: presenter, completion: completion)
            return
        }

        let cid = Self.clientId(for: platform)
        if !cid.isEmpty {
            self.launchPkceOAuth(platform: platform, clientId: cid, completion: completion)
            return
        }

        self.launchWebAccountFallback(platform: platform, from: presenter, completion: completion)
    }

    private func launchWorkerOAuthSession(
        platform: MTIntegrationPlatform,
        from presenter: UIViewController,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        guard let verifier = Self.generateCodeVerifier() else {
            self.launchWebAccountFallback(platform: platform, from: presenter, completion: completion)
            return
        }
        let challenge = Self.codeChallenge(for: verifier)
        let state = UUID().uuidString

        var comps = URLComponents(string: "\(mtWorkerOAuthBaseURL)/oauth/\(platform.rawValue)/start")
        var qItems: [URLQueryItem] = [URLQueryItem(name: "state", value: state)]
        if platform != .steam && platform != .lastfm {
            let sentChallenge = (platform == .mal) ? verifier : challenge
            let sentMethod = (platform == .mal) ? "plain" : "S256"
            qItems.append(URLQueryItem(name: "code_challenge", value: sentChallenge))
            qItems.append(URLQueryItem(name: "code_challenge_method", value: sentMethod))
        }
        comps?.queryItems = qItems
        guard let startUrl = comps?.url else {
            self.launchWebAccountFallback(platform: platform, from: presenter, completion: completion)
            return
        }

        // Pre-probe /oauth/<provider>/start with redirect-disabled HEAD/GET so that when the Worker returns
        // mediatok://oauth/<provider>?error=not_configured (no server Client ID set yet), we open the built-in
        // 1-tap web sign-in sheet instantaneously without flashing an iOS system ASWebAuthenticationSession dialog!
        var probeReq = URLRequest(url: startUrl, timeoutInterval: 4.0)
        probeReq.httpMethod = "GET"
        probeReq.setValue("MediaTok/OAuthProbe", forHTTPHeaderField: "User-Agent")
        MTNoRedirectUrlProber.probeLocation(for: probeReq) { [weak self, weak presenter] redirectLocation in
            DispatchQueue.main.async {
                guard let self else { return }
                if let loc = redirectLocation, loc.lowercased().hasPrefix("mediatok://") {
                    if loc.contains("error=not_configured") {
                        let localCid = Self.clientId(for: platform)
                        if !localCid.isEmpty {
                            self.launchPkceOAuth(platform: platform, clientId: localCid, completion: completion)
                        } else if let presenter {
                            self.launchWebAccountFallback(platform: platform, from: presenter, completion: completion)
                        } else {
                            completion(.failure(NSError(domain: "MediaTok.OAuth", code: -7, userInfo: [NSLocalizedDescriptionKey: "Требуется вход в \(platform.title)"])))
                        }
                        return
                    }
                }
                guard let strongPresenter = presenter else {
                    completion(.failure(NSError(domain: "MediaTok.OAuth", code: -10, userInfo: [NSLocalizedDescriptionKey: "Вход отменён"])))
                    return
                }
                self.startASWebAuthSession(
                    platform: platform,
                    startUrl: startUrl,
                    state: state,
                    verifier: verifier,
                    from: strongPresenter,
                    completion: completion
                )
            }
        }
    }

    private func startASWebAuthSession(
        platform: MTIntegrationPlatform,
        startUrl: URL,
        state: String,
        verifier: String,
        from presenter: UIViewController,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        let session = ASWebAuthenticationSession(url: startUrl, callbackURLScheme: "mediatok") { [weak self, weak presenter] callbackUrl, error in
            self?.activeSession = nil
            if let error {
                let ns = error as NSError
                // User cancelled ASWebAuthenticationSession explicitly
                if ns.domain == ASWebAuthenticationSessionErrorDomain && ns.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                    DispatchQueue.main.async {
                        completion(.failure(NSError(domain: "MediaTok.OAuth", code: -10, userInfo: [NSLocalizedDescriptionKey: "Вход отменён"])))
                    }
                    return
                }
                DispatchQueue.main.async {
                    if let presenter {
                        self?.launchWebAccountFallback(platform: platform, from: presenter, completion: completion)
                    } else {
                        completion(.failure(error))
                    }
                }
                return
            }
            guard let callbackUrl,
                  let cbComps = URLComponents(url: callbackUrl, resolvingAgainstBaseURL: false),
                  let items = cbComps.queryItems else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "MediaTok.OAuth", code: -2, userInfo: [NSLocalizedDescriptionKey: "Авторизация не подтверждена"])))
                }
                return
            }
            let valFor: (String) -> String = { name in
                return items.first(where: { $0.name == name })?.value ?? ""
            }
            let returnedState = valFor("state")
            if !returnedState.isEmpty && returnedState != state {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "MediaTok.OAuth", code: -2, userInfo: [NSLocalizedDescriptionKey: "Ошибка проверки состояния OAuth"])))
                }
                return
            }
            let errCode = valFor("error")
            if errCode == "not_configured" {
                // Worker doesn't have this provider's Client ID configured yet: fall back to direct PKCE (if user set local Client ID) or real web account sign-in
                DispatchQueue.main.async {
                    let localCid = Self.clientId(for: platform)
                    if !localCid.isEmpty {
                        self?.launchPkceOAuth(platform: platform, clientId: localCid, completion: completion)
                    } else if let presenter {
                        self?.launchWebAccountFallback(platform: platform, from: presenter, completion: completion)
                    } else {
                        completion(.failure(NSError(domain: "MediaTok.OAuth", code: -7, userInfo: [NSLocalizedDescriptionKey: "Требуется настройка OAuth для \(platform.title)"])))
                    }
                }
                return
            }
            if !errCode.isEmpty {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "MediaTok.OAuth", code: -8, userInfo: [NSLocalizedDescriptionKey: "Ошибка входа \(platform.title): \(errCode)"])))
                }
                return
            }

            // PKCE-only callback from Worker (exchange code directly from iOS using verifier)
            let code = valFor("code")
            let workerClientId = valFor("clientId")
            let workerRedirect = valFor("redirectUri")
            if !code.isEmpty && !workerClientId.isEmpty {
                self?.exchangeCodeForProfile(
                    platform: platform,
                    clientId: workerClientId,
                    code: code,
                    verifier: verifier,
                    redirectUriOverride: workerRedirect.isEmpty ? nil : workerRedirect,
                    completion: completion
                )
                return
            }

            // Full verified callback from Worker
            let ok = valFor("ok") == "1"
            let username = valFor("username")
            let profileUrl = valFor("profileUrl")
            let accessToken = valFor("accessToken")
            let refreshToken = valFor("refreshToken")
            let expiresIn = Int(valFor("expiresIn")) ?? 3600
            if platform == .spotify && !accessToken.isEmpty {
                MTSpotifyTokenKeychain.save(accessToken: accessToken, refreshToken: refreshToken, expiresIn: expiresIn)
            }
            if ok {
                let resolved: String
                switch platform {
                case .steam:
                    resolved = !profileUrl.isEmpty ? profileUrl : "https://steamcommunity.com/profiles/\(valFor("id"))"
                case .spotify, .soundcloud, .vk, .osu:
                    if !username.isEmpty && !profileUrl.isEmpty {
                        resolved = "\(username)|\(profileUrl)"
                    } else {
                        resolved = !username.isEmpty ? username : profileUrl
                    }
                case .youtube:
                    resolved = !username.isEmpty ? username : profileUrl
                default:
                    resolved = !username.isEmpty ? username : profileUrl
                }
                DispatchQueue.main.async {
                    if !resolved.isEmpty {
                        completion(.success(resolved))
                    } else {
                        completion(.failure(NSError(domain: "MediaTok.OAuth", code: -5, userInfo: [NSLocalizedDescriptionKey: "Пустой ответ от \(platform.title)"])))
                    }
                }
                return
            }

            DispatchQueue.main.async {
                if let presenter {
                    self?.launchWebAccountFallback(platform: platform, from: presenter, completion: completion)
                } else {
                    completion(.failure(NSError(domain: "MediaTok.OAuth", code: -2, userInfo: [NSLocalizedDescriptionKey: "Авторизация не подтверждена"])))
                }
            }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        self.activeSession = session
        if !session.start() {
            self.activeSession = nil
            self.launchWebAccountFallback(platform: platform, from: presenter, completion: completion)
        }
    }

    private func launchWebAccountFallback(
        platform: MTIntegrationPlatform,
        from presenter: UIViewController,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        if platform == .steam {
            let vc = MTSteamOpenIdWebViewController { result in
                DispatchQueue.main.async {
                    completion(result)
                }
            }
            let nav = UINavigationController(rootViewController: vc)
            nav.modalPresentationStyle = .pageSheet
            MTModalPresenter.presentOnTopmost(nav, preferredRoot: presenter.viewIfLoaded?.window?.rootViewController)
            return
        }

        // Google blocks embedded WKWebView OAuth/sign-in with 403 disallowed_useragent;
        // open real out-of-process SFSafariViewController directly for YouTube!
        if platform == .youtube {
            self.signInViaSafari(platform: platform, from: presenter, completion: completion)
            return
        }

        let vc = MTWebAccountSignInController(
            platform: platform,
            onRequestSafari: { [weak self, weak presenter] in
                guard let self, let presenter else { return }
                self.signInViaSafari(platform: platform, from: presenter, completion: completion)
            },
            completion: { result in
                DispatchQueue.main.async {
                    completion(result)
                }
            }
        )
        let nav = UINavigationController(rootViewController: vc)
        nav.modalPresentationStyle = .pageSheet
        MTModalPresenter.presentOnTopmost(nav, preferredRoot: presenter.viewIfLoaded?.window?.rootViewController)
    }

    func signInViaSafari(
        platform: MTIntegrationPlatform,
        from presenter: UIViewController,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        guard let url = platform.safariProfileURL ?? platform.directLoginURL,
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = url.host, !host.isEmpty else {
            completion(.failure(NSError(domain: "MediaTok.SafariAuth", code: -1, userInfo: [NSLocalizedDescriptionKey: "Некорректный URL \(platform.title)"])))
            return
        }
        self.safariPresenter = presenter
        self.safariPlatform = platform
        self.safariCompletion = completion
        self.safariInitialChangeCount = UIPasteboard.general.changeCount
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        let safariVC = SFSafariViewController(url: url, configuration: config)
        safariVC.delegate = self
        safariVC.dismissButtonStyle = .done
        MTModalPresenter.presentOnTopmost(safariVC, preferredRoot: presenter.viewIfLoaded?.window?.rootViewController)
    }

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        guard let platform = self.safariPlatform,
              let completion = self.safariCompletion else {
            return
        }
        let presenter = self.safariPresenter
        let initialChangeCount = self.safariInitialChangeCount
        self.safariPlatform = nil
        self.safariCompletion = nil
        self.safariPresenter = nil

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak presenter] in
            if UIPasteboard.general.changeCount != initialChangeCount,
               UIPasteboard.general.hasStrings,
               let clip = UIPasteboard.general.string,
               let autoExtracted = MTMediaTokCoreLogic.extractSocialIdentityFromText(platformRaw: platform.rawValue, text: clip) {
                completion(.success(autoExtracted))
                return
            }
            guard let strongPresenter = presenter else {
                completion(.failure(NSError(domain: "MediaTok.SafariAuth", code: -10, userInfo: [NSLocalizedDescriptionKey: "Вход отменён"])))
                return
            }
            let confirmVC = MTSafariIdentityConfirmController(
                platform: platform,
                onReopenSafari: { [weak targetPresenter = strongPresenter] in
                    guard let targetPresenter else { return }
                    MTIntegrationAuthCoordinator.shared.signInViaSafari(platform: platform, from: targetPresenter, completion: completion)
                },
                completion: completion
            )
            let nav = UINavigationController(rootViewController: confirmVC)
            nav.modalPresentationStyle = .pageSheet
            if #available(iOS 15.0, *), let sheet = nav.sheetPresentationController {
                sheet.detents = [.medium()]
                sheet.prefersGrabberVisible = true
            }
            MTModalPresenter.presentOnTopmost(nav, preferredRoot: strongPresenter.viewIfLoaded?.window?.rootViewController)
        }
    }

    private func launchPkceOAuth(
        platform: MTIntegrationPlatform,
        clientId: String,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        guard let verifier = Self.generateCodeVerifier() else {
            completion(.failure(NSError(domain: "MediaTok.OAuth", code: -6, userInfo: [NSLocalizedDescriptionKey: "Ошибка генерации криптографического ключа PKCE"])))
            return
        }
        let challenge = Self.codeChallenge(for: verifier)
        let state = UUID().uuidString

        var comps = URLComponents(string: platform.authorizeEndpoint)
        comps?.queryItems = [
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "redirect_uri", value: platform.redirectUri),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: platform.scope),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        guard let authUrl = comps?.url else {
            completion(.failure(NSError(domain: "MediaTok.OAuth", code: -1, userInfo: [NSLocalizedDescriptionKey: "Некорректный URL авторизации"])))
            return
        }

        let session = ASWebAuthenticationSession(url: authUrl, callbackURLScheme: "mediatok") { [weak self] callbackUrl, error in
            self?.activeSession = nil
            if let error {
                DispatchQueue.main.async { completion(.failure(error)) }
                return
            }
            guard let callbackUrl,
                  let cbComps = URLComponents(url: callbackUrl, resolvingAgainstBaseURL: false),
                  let returnedState = cbComps.queryItems?.first(where: { $0.name == "state" })?.value,
                  returnedState == state,
                  let code = cbComps.queryItems?.first(where: { $0.name == "code" })?.value,
                  !code.isEmpty else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "MediaTok.OAuth", code: -2, userInfo: [NSLocalizedDescriptionKey: "Авторизация не подтверждена"])))
                }
                return
            }
            self?.exchangeCodeForProfile(platform: platform, clientId: clientId, code: code, verifier: verifier, completion: completion)
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        self.activeSession = session
        session.start()
    }

    private func exchangeCodeForProfile(
        platform: MTIntegrationPlatform,
        clientId: String,
        code: String,
        verifier: String,
        redirectUriOverride: String? = nil,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        guard let tokenUrl = URL(string: platform.tokenEndpoint) else { return }
        var req = URLRequest(url: tokenUrl, timeoutInterval: 15.0)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        var bodyComps = URLComponents()
        bodyComps.queryItems = [
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "redirect_uri", value: redirectUriOverride ?? platform.redirectUri),
            URLQueryItem(name: "code_verifier", value: verifier)
        ]
        req.httpBody = bodyComps.percentEncodedQuery?.data(using: .utf8)

        URLSession.shared.dataTask(with: req) { data, _, err in
            if let err {
                DispatchQueue.main.async { completion(.failure(err)) }
                return
            }
            guard let data,
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let accessToken = json["access_token"] as? String,
                  !accessToken.isEmpty else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "MediaTok.OAuth", code: -3, userInfo: [NSLocalizedDescriptionKey: "Не удалось получить токен от \(platform.title)"])))
                }
                return
            }
            if platform == .spotify {
                let refreshToken = (json["refresh_token"] as? String) ?? ""
                let expiresIn = (json["expires_in"] as? Int) ?? 3600
                MTSpotifyTokenKeychain.save(accessToken: accessToken, refreshToken: refreshToken, expiresIn: expiresIn)
            }
            Self.fetchVerifiedIdentity(platform: platform, clientId: clientId, accessToken: accessToken, completion: completion)
        }.resume()
    }

    private static func fetchVerifiedIdentity(
        platform: MTIntegrationPlatform,
        clientId: String,
        accessToken: String,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        if platform == .anilist {
            guard let url = URL(string: "https://graphql.anilist.co") else { return }
            var req = URLRequest(url: url, timeoutInterval: 12.0)
            req.httpMethod = "POST"
            req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: ["query": "query { Viewer { name } }"])
            URLSession.shared.dataTask(with: req) { data, _, err in
                if let err {
                    DispatchQueue.main.async { completion(.failure(err)) }
                    return
                }
                let name = data
                    .flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
                    .flatMap { ($0["data"] as? [String: Any])?["Viewer"] as? [String: Any] }
                    .flatMap { $0["name"] as? String }
                DispatchQueue.main.async {
                    if let name, !name.isEmpty {
                        completion(.success(name))
                    } else {
                        completion(.failure(NSError(domain: "MediaTok.OAuth", code: -5, userInfo: [NSLocalizedDescriptionKey: "Не удалось прочитать профиль AniList"])))
                    }
                }
            }.resume()
            return
        }

        let endpoint: String
        switch platform {
        case .spotify: endpoint = "https://api.spotify.com/v1/me"
        case .discord: endpoint = "https://discord.com/api/users/@me"
        case .youtube: endpoint = "https://www.googleapis.com/youtube/v3/channels?part=snippet&mine=true"
        case .roblox: endpoint = "https://apis.roblox.com/oauth/v1/userinfo"
        case .twitch: endpoint = "https://api.twitch.tv/helix/users"
        case .github: endpoint = "https://api.github.com/user"
        case .shikimori: endpoint = "https://shikimori.one/api/users/whoami"
        case .soundcloud: endpoint = "https://api.soundcloud.com/me"
        case .vk: endpoint = "https://id.vk.com/oauth2/user_info"
        case .mal: endpoint = "https://api.myanimelist.net/v2/users/@me"
        case .osu: endpoint = "https://osu.ppy.sh/api/v2/me"
        case .kick: endpoint = "https://api.kick.com/public/v1/users"
        case .tiktok: endpoint = "https://open.tiktokapis.com/v2/user/info/?fields=open_id,username,display_name"
        case .steam, .anilist, .lastfm, .letterboxd, .ranobelib, .mangalib: return
        }
        guard let url = URL(string: endpoint) else { return }
        var req = URLRequest(url: url, timeoutInterval: 12.0)
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        req.setValue("MediaTok/OAuth", forHTTPHeaderField: "User-Agent")
        if platform == .twitch {
            req.setValue(clientId, forHTTPHeaderField: "Client-Id")
        }
        if platform == .vk {
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            var vkForm = URLComponents()
            vkForm.queryItems = [
                URLQueryItem(name: "client_id", value: clientId),
                URLQueryItem(name: "access_token", value: accessToken)
            ]
            req.httpBody = vkForm.percentEncodedQuery?.data(using: .utf8)
        }

        URLSession.shared.dataTask(with: req) { data, _, err in
            if let err {
                DispatchQueue.main.async { completion(.failure(err)) }
                return
            }
            guard let data, let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "MediaTok.OAuth", code: -4, userInfo: [NSLocalizedDescriptionKey: "Пустой ответ профиля \(platform.title)"])))
                }
                return
            }

            var resolvedValue: String?
            switch platform {
            case .spotify:
                let display = (obj["display_name"] as? String) ?? (obj["id"] as? String) ?? ""
                let ext = (obj["external_urls"] as? [String: Any])?["spotify"] as? String ?? ""
                if !ext.isEmpty && !display.isEmpty {
                    resolvedValue = "\(display)|\(ext)"
                } else if !display.isEmpty {
                    resolvedValue = display
                }
            case .discord:
                resolvedValue = (obj["username"] as? String) ?? (obj["global_name"] as? String)
            case .youtube:
                if let items = obj["items"] as? [[String: Any]], let first = items.first {
                    let snippet = first["snippet"] as? [String: Any]
                    if let custom = snippet?["customUrl"] as? String, !custom.isEmpty {
                        resolvedValue = custom
                    } else if let cid = first["id"] as? String, !cid.isEmpty {
                        resolvedValue = "https://www.youtube.com/channel/\(cid)"
                    }
                }
            case .roblox:
                if let sub = obj["sub"] as? String, !sub.isEmpty {
                    resolvedValue = "https://www.roblox.com/users/\(sub)/profile"
                } else if let pref = obj["preferred_username"] as? String, !pref.isEmpty {
                    resolvedValue = pref
                }
            case .twitch:
                if let arr = obj["data"] as? [[String: Any]], let first = arr.first {
                    resolvedValue = first["login"] as? String
                }
            case .github:
                resolvedValue = obj["login"] as? String
            case .shikimori:
                resolvedValue = obj["nickname"] as? String
            case .soundcloud:
                let permalink = (obj["permalink"] as? String) ?? ""
                let uname = (obj["username"] as? String) ?? permalink
                if !permalink.isEmpty && !uname.isEmpty {
                    resolvedValue = "\(uname)|https://soundcloud.com/\(permalink)"
                } else if !uname.isEmpty {
                    resolvedValue = uname
                }
            case .vk:
                let userObj = (obj["user"] as? [String: Any]) ?? obj
                let uid: String
                if let s = userObj["user_id"] as? String { uid = s }
                else if let n = userObj["user_id"] as? NSNumber { uid = n.stringValue }
                else { uid = "" }
                let first = (userObj["first_name"] as? String) ?? ""
                let last = (userObj["last_name"] as? String) ?? ""
                let fullName = "\(first) \(last)".trimmingCharacters(in: .whitespacesAndNewlines)
                if !uid.isEmpty {
                    let slug = "id\(uid)"
                    resolvedValue = fullName.isEmpty ? slug : "\(fullName)|https://vk.com/\(slug)"
                }
            case .mal:
                resolvedValue = obj["name"] as? String
            case .osu:
                if let uname = obj["username"] as? String, !uname.isEmpty {
                    if let uid = (obj["id"] as? NSNumber)?.stringValue, !uid.isEmpty {
                        resolvedValue = "\(uname)|https://osu.ppy.sh/users/\(uid)"
                    } else {
                        resolvedValue = uname
                    }
                }
            case .kick:
                if let arr = obj["data"] as? [[String: Any]], let first = arr.first {
                    resolvedValue = (first["name"] as? String) ?? (first["slug"] as? String)
                } else {
                    resolvedValue = (obj["name"] as? String) ?? (obj["username"] as? String)
                }
            case .tiktok:
                let userObj = ((obj["data"] as? [String: Any])?["user"] as? [String: Any]) ?? obj
                resolvedValue = (userObj["username"] as? String) ?? (userObj["display_name"] as? String)
            case .steam, .anilist, .lastfm, .letterboxd, .ranobelib, .mangalib:
                break
            }

            DispatchQueue.main.async {
                if let val = resolvedValue, !val.isEmpty {
                    completion(.success(val))
                } else {
                    completion(.failure(NSError(domain: "MediaTok.OAuth", code: -5, userInfo: [NSLocalizedDescriptionKey: "Не удалось прочитать профиль \(platform.title)"])))
                }
            }
        }.resume()
    }

    private static func generateCodeVerifier() -> String? {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            return nil
        }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

private final class MTNoRedirectUrlProber: NSObject, URLSessionTaskDelegate {
    private static let shared = MTNoRedirectUrlProber()
    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 4.0
        cfg.timeoutIntervalForResource = 4.0
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }

    static func probeLocation(for request: URLRequest, completion: @escaping (String?) -> Void) {
        Self.shared.session.dataTask(with: request) { _, response, _ in
            if let http = response as? HTTPURLResponse,
               let loc = http.value(forHTTPHeaderField: "Location") {
                completion(loc)
            } else {
                completion(nil)
            }
        }.resume()
    }
}

// MARK: - Direct Account Sign-In Sheet (Discord, Spotify, YouTube, GitHub, Roblox, Twitch — Zero Client ID Prompts)

private final class MTWebAccountSignInController: UIViewController, WKNavigationDelegate {
    private let platform: MTIntegrationPlatform
    private let onRequestSafari: () -> Void
    private let completion: (Result<String, Error>) -> Void
    private var didComplete = false
    private let webView: WKWebView
    private var pollTimer: Timer?

    init(
        platform: MTIntegrationPlatform,
        onRequestSafari: @escaping () -> Void,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        self.platform = platform
        self.onRequestSafari = onRequestSafari
        self.completion = completion
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    deinit {
        self.pollTimer?.invalidate()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = self.platform.title
        self.view.backgroundColor = .systemBackground
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "Отмена",
            style: .plain,
            target: self,
            action: #selector(self.cancelTapped)
        )
        let safariBtn = UIBarButtonItem(
            title: "Safari",
            style: .plain,
            target: self,
            action: #selector(self.openInSafariTapped)
        )
        let bindBtn = UIBarButtonItem(
            title: "Привязать",
            style: .done,
            target: self,
            action: #selector(self.bindTapped)
        )
        self.navigationItem.rightBarButtonItems = [bindBtn, safariBtn]

        // Standard Mobile Safari UA so Google/YouTube, Discord, and Spotify allow normal web sign-in
        self.webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        self.webView.navigationDelegate = self
        self.webView.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(self.webView)
        NSLayoutConstraint.activate([
            self.webView.topAnchor.constraint(equalTo: self.view.topAnchor),
            self.webView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.webView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.webView.bottomAnchor.constraint(equalTo: self.view.bottomAnchor)
        ])

        if let url = self.platform.directLoginURL {
            self.webView.load(URLRequest(url: url))
        }

        self.pollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            self.attemptExtractPublicIdentity(manualTrigger: false)
        }
    }

    @objc private func cancelTapped() {
        self.finish(.failure(NSError(domain: "MediaTok.AccountSignIn", code: -10, userInfo: [NSLocalizedDescriptionKey: "Вход отменён"])))
    }

    @objc private func bindTapped() {
        self.attemptExtractPublicIdentity(manualTrigger: true)
    }

    @objc private func openInSafariTapped() {
        guard !self.didComplete else { return }
        self.didComplete = true
        self.pollTimer?.invalidate()
        self.pollTimer = nil
        let handoff = self.onRequestSafari
        self.dismiss(animated: true) {
            handoff()
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let host = navigationAction.request.url?.host?.lowercased(), host == "accounts.google.com" {
            // Automatic handoff to out-of-process SFSafariViewController when a user clicks "Continue with Google"
            decisionHandler(.cancel)
            self.openInSafariTapped()
            return
        }
        decisionHandler(.allow)
    }

    private func finish(_ result: Result<String, Error>) {
        guard !self.didComplete else { return }
        self.didComplete = true
        self.pollTimer?.invalidate()
        self.pollTimer = nil
        self.dismiss(animated: true) {
            self.completion(result)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        self.attemptExtractPublicIdentity(manualTrigger: false)
    }

    private func attemptExtractPublicIdentity(manualTrigger: Bool) {
        guard !self.didComplete else { return }
        let currentURL = self.webView.url?.absoluteString ?? ""
        let lowerURL = currentURL.lowercased()

        // Skip while clearly on a login/auth form unless user manually tapped Bind on a profile URL
        if !manualTrigger {
            if lowerURL.contains("/login") || lowerURL.contains("/sign-in") || lowerURL.contains("/signin") || lowerURL.contains("servicelogin") || lowerURL.contains("accounts.google.com") || lowerURL.contains("accounts.spotify.com") || lowerURL.contains("passport.lib.social") || lowerURL.contains("auth.lib.social") {
                return
            }
        }

        let js: String
        switch self.platform {
        case .spotify:
            js = """
            (function() {
                try {
                    var uLink = document.querySelector('a[href*="/user/"]');
                    if (uLink && uLink.href) {
                        var m = uLink.href.match(/open\\.spotify\\.com\\/user\\/([^/?#]+)/i);
                        var name = (uLink.getAttribute('aria-label') || uLink.textContent || '').trim();
                        if (m && m[1]) {
                            var cleanUrl = 'https://open.spotify.com/user/' + m[1];
                            return (name ? name : m[1]) + '|' + cleanUrl;
                        }
                    }
                    var nextEl = document.getElementById('__NEXT_DATA__');
                    if (nextEl) {
                        var raw = nextEl.textContent || '';
                        var um = raw.match(/"username"\\s*:\\s*"([^"]+)"/);
                        if (um && um[1]) {
                            return um[1] + '|https://open.spotify.com/user/' + encodeURIComponent(um[1]);
                        }
                    }
                    var bodyTxt = document.body ? document.body.innerText : '';
                    var lines = bodyTxt.split('\\n').map(function(s){ return s.trim(); }).filter(Boolean);
                    for (var i = 0; i < lines.length - 1; i++) {
                        if ((lines[i] === 'Username' || lines[i] === 'Имя пользователя') && lines[i+1].length >= 2 && lines[i+1].length <= 64) {
                            var id = lines[i+1];
                            return id + '|https://open.spotify.com/user/' + encodeURIComponent(id);
                        }
                    }
                } catch (e) {}
                return '';
            })();
            """
        case .discord:
            js = """
            (function() {
                try {
                    if (location.pathname.indexOf('/login') !== -1 || location.pathname.indexOf('/register') !== -1) return '';
                    var panels = document.querySelectorAll('[class*="nameTag"], [class*="panelTitleContainer"], section[aria-label] [class*="lineClamp"]');
                    for (var i = 0; i < panels.length; i++) {
                        var t = (panels[i].innerText || '').split('\\n').map(function(s){ return s.trim(); }).filter(Boolean);
                        for (var j = 0; j < t.length; j++) {
                            if (/^[a-z0-9_.]{2,32}$/i.test(t[j]) && t[j].toLowerCase() !== 'online' && t[j].toLowerCase() !== 'idle' && t[j].toLowerCase() !== 'dnd') {
                                return t[j];
                            }
                        }
                    }
                    var avatarBtn = document.querySelector('[aria-label][class*="avatarWrapper"]');
                    if (avatarBtn) {
                        var lbl = (avatarBtn.getAttribute('aria-label') || '').split(',')[0].trim();
                        if (lbl.length >= 2 && lbl.length <= 32) return lbl;
                    }
                } catch (e) {}
                return '';
            })();
            """
        case .youtube:
            js = """
            (function() {
                try {
                    if (location.hostname.indexOf('youtube.com') === -1) return '';
                    var hMatch = location.pathname.match(/^\\/@([A-Za-z0-9_.-]{2,60})/);
                    if (hMatch && hMatch[1]) return '@' + hMatch[1];
                    var cMatch = location.pathname.match(/^\\/channel\\/(UC[A-Za-z0-9_-]{16,40})/);
                    if (cMatch && cMatch[1]) return 'https://www.youtube.com/channel/' + cMatch[1];
                    var links = document.querySelectorAll('a[href*="/@"], a[href*="/channel/UC"]');
                    for (var i = 0; i < links.length; i++) {
                        var href = links[i].getAttribute('href') || '';
                        var m1 = href.match(/\\/@([A-Za-z0-9_.-]{2,60})/);
                        if (m1 && m1[1]) return '@' + m1[1];
                        var m2 = href.match(/\\/channel\\/(UC[A-Za-z0-9_-]{16,40})/);
                        if (m2 && m2[1]) return 'https://www.youtube.com/channel/' + m2[1];
                    }
                    var html = document.documentElement ? document.documentElement.innerHTML : '';
                    var ch = html.match(/"canonicalBaseUrl"\\s*:\\s*"\\/@([A-Za-z0-9_.-]{2,60})"/);
                    if (ch && ch[1]) return '@' + ch[1];
                } catch (e) {}
                return '';
            })();
            """
        case .github:
            js = """
            (function() {
                var meta = document.querySelector('meta[name="user-login"]');
                if (meta && meta.content) return meta.content.trim();
                return '';
            })();
            """
        case .roblox:
            js = """
            (function() {
                var meta = document.querySelector('meta[name="user-data"]');
                if (meta) {
                    var uid = meta.getAttribute('data-userid') || '';
                    if (/^[0-9]+$/.test(uid)) return 'https://www.roblox.com/users/' + uid + '/profile';
                }
                var m = location.pathname.match(/\\/users\\/([0-9]+)/);
                if (m && m[1]) return 'https://www.roblox.com/users/' + m[1] + '/profile';
                return '';
            })();
            """
        case .twitch:
            js = """
            (function() {
                try {
                    var c = document.cookie.match(/twilight-user=([^;]+)/);
                    if (c && c[1]) {
                        var dec = JSON.parse(decodeURIComponent(c[1]));
                        if (dec && dec.login) return String(dec.login);
                    }
                    var m = location.pathname.match(/^\\/([a-zA-Z0-9_]{3,25})\\/?$/);
                    if (m && m[1] && ['login', 'signup', 'directory', 'settings', 'downloads', 'wallet', 'Following'].indexOf(m[1]) === -1) {
                        return m[1];
                    }
                } catch (e) {}
                return '';
            })();
            """
        case .anilist:
            js = """
            (function() {
                try {
                    var a = document.querySelector('a[href^="/user/"]');
                    if (a) {
                        var m = (a.getAttribute('href') || '').match(/^\\/user\\/([^/?#]+)/);
                        if (m && m[1]) return decodeURIComponent(m[1]);
                    }
                    var pm = location.pathname.match(/^\\/user\\/([^/?#]+)/);
                    if (pm && pm[1]) return decodeURIComponent(pm[1]);
                } catch (e) {}
                return '';
            })();
            """
        case .shikimori:
            js = """
            (function() {
                try {
                    var prof = document.querySelector('a.submenu-triangle[href], a[href*="shikimori.one/"][title], .profile-link');
                    if (prof) {
                        var href = prof.getAttribute('href') || '';
                        var m = href.match(/shikimori\\.one\\/([^/?#]+)/i) || href.match(/^\\/([^/?#]+)/);
                        if (m && m[1] && ['users', 'animes', 'mangas', 'ranobe', 'forum', 'clubs', 'oauth'].indexOf(m[1]) === -1) {
                            return decodeURIComponent(m[1]);
                        }
                    }
                    var body = document.body;
                    if (body && body.dataset && body.dataset.user) {
                        var u = JSON.parse(body.dataset.user);
                        if (u && u.nickname) return String(u.nickname);
                    }
                } catch (e) {}
                return '';
            })();
            """
        case .letterboxd:
            js = """
            (function() {
                try {
                    if (location.pathname.indexOf('/sign-in') !== -1 || location.pathname.indexOf('/create-account') !== -1) return '';
                    var reserved = ['sign-in', 'create-account', 'films', 'lists', 'members', 'journal', 'search', 'activity', 'settings', 'about', 'pro', 'patron', 'apps', 'welcome', 'contact', 'legal'];
                    var cMatch = document.cookie.match(/(?:^|;\\s*)letterboxd\\.signed\\.in\\.as=([^;]+)/i);
                    if (cMatch && cMatch[1]) {
                        var cu = decodeURIComponent(cMatch[1]).trim();
                        if (/^[A-Za-z0-9_]{2,40}$/.test(cu)) return cu;
                    }
                    var body = document.body;
                    if (body) {
                        var du = body.getAttribute('data-owner') || body.getAttribute('data-username') || '';
                        if (/^[A-Za-z0-9_]{2,40}$/.test(du) && reserved.indexOf(du.toLowerCase()) === -1) return du;
                    }
                    var navLinks = document.querySelectorAll('.nav-account a[href], .subnav a[href], header a[href], a.navlink[href]');
                    for (var i = 0; i < navLinks.length; i++) {
                        var href = navLinks[i].getAttribute('href') || '';
                        var m = href.match(/^\\/([A-Za-z0-9_]{2,40})\\/?$/);
                        if (m && m[1] && reserved.indexOf(m[1].toLowerCase()) === -1) {
                            return m[1];
                        }
                    }
                    var pm = location.pathname.match(/^\\/([A-Za-z0-9_]{2,40})\\/?$/);
                    if (pm && pm[1] && reserved.indexOf(pm[1].toLowerCase()) === -1 && document.querySelector('a[href*="/sign-out"], form[action*="/sign-out"], .nav-account')) {
                        return pm[1];
                    }
                } catch (e) {}
                return '';
            })();
            """
        case .ranobelib, .mangalib:
            let targetHost = (self.platform == .ranobelib) ? "ranobelib.me" : "mangalib.me"
            js = """
            (function() {
                try {
                    var host = '\(targetHost)';
                    var links = document.querySelectorAll('a[href*="/user/"]');
                    for (var i = 0; i < links.length; i++) {
                        var href = links[i].getAttribute('href') || '';
                        var m = href.match(/\\/user\\/([A-Za-z0-9_.-]{1,48})/);
                        if (m && m[1] && m[1] !== 'bookmarks' && m[1] !== 'settings') {
                            var txt = (links[i].textContent || links[i].getAttribute('title') || '').trim();
                            if (txt && txt.length >= 2 && txt.length <= 48 && txt.indexOf('\\n') === -1) {
                                return txt + '|https://' + host + '/ru/user/' + m[1];
                            }
                            return m[1];
                        }
                    }
                    for (var k = 0; k < localStorage.length; k++) {
                        var key = localStorage.key(k) || '';
                        if (key.indexOf('auth') !== -1 || key.indexOf('user') !== -1) {
                            var raw = localStorage.getItem(key) || '';
                            if (raw.indexOf('{') !== -1) {
                                var idM = raw.match(/"id"\\s*:\\s*([0-9]{1,15})/);
                                var nameM = raw.match(/"username"\\s*:\\s*"([^"]{2,48})"/);
                                if (idM && idM[1]) {
                                    var disp = (nameM && nameM[1]) ? nameM[1] : idM[1];
                                    return disp + '|https://' + host + '/ru/user/' + idM[1];
                                }
                            }
                        }
                    }
                    var pm = location.pathname.match(/\\/user\\/([A-Za-z0-9_.-]{1,48})/);
                    if (pm && pm[1]) return pm[1];
                } catch (e) {}
                return '';
            })();
            """
        case .soundcloud:
            js = """
            (function() {
                try {
                    if (location.pathname.indexOf('/signin') !== -1) return '';
                    var reserved = ['signin', 'discover', 'stream', 'library', 'you', 'upload', 'messages', 'notifications', 'settings', 'search', 'charts', 'pro'];
                    var prof = document.querySelector('a.header__userNavUsernameButton[href], a.userNav__usernameButton[href], header a[href^="/"]');
                    var candidates = document.querySelectorAll('a.header__userNavUsernameButton[href], a.userNav__usernameButton[href], [class*="userNav"] a[href^="/"]');
                    for (var i = 0; i < candidates.length; i++) {
                        var href = candidates[i].getAttribute('href') || '';
                        var m = href.match(/^\\/([A-Za-z0-9_-]{2,50})\\/?$/);
                        if (m && m[1] && reserved.indexOf(m[1].toLowerCase()) === -1) {
                            return m[1];
                        }
                    }
                    var pm = location.pathname.match(/^\\/([A-Za-z0-9_-]{2,50})\\/?$/);
                    if (pm && pm[1] && reserved.indexOf(pm[1].toLowerCase()) === -1) {
                        return pm[1];
                    }
                } catch (e) {}
                return '';
            })();
            """
        case .vk:
            js = """
            (function() {
                try {
                    if (location.pathname.indexOf('/login') !== -1 || location.hostname.indexOf('id.vk.com') !== -1) return '';
                    var reserved = ['feed', 'im', 'friends', 'groups', 'photos', 'audios', 'video', 'clips', 'settings', 'menu', 'login', 'join', 'bugs', 'support', 'search', 'bookmarks', 'notifications', 'services'];
                    var links = document.querySelectorAll('a.OwnerRow[href], a.ProfileMenuItem[href], #l_pr a[href], a[href^="/id"], .vkuiSimpleCell[href]');
                    for (var i = 0; i < links.length; i++) {
                        var href = links[i].getAttribute('href') || '';
                        var m = href.match(/^(?:https?:\\/\\/(?:m\\.)?vk\\.com)?\\/([A-Za-z0-9_.]{2,48})\\/?$/i);
                        if (m && m[1] && reserved.indexOf(m[1].toLowerCase()) === -1) {
                            return m[1];
                        }
                    }
                    var html = document.documentElement ? document.documentElement.innerHTML : '';
                    var vkId = html.match(/"viewer_id"\\s*:\\s*([0-9]{1,15})/) || html.match(/vk\\.id\\s*=\\s*([0-9]{1,15})/);
                    if (vkId && vkId[1] && vkId[1] !== '0') return 'id' + vkId[1];
                    var pm = location.pathname.match(/^\\/([A-Za-z0-9_.]{2,48})\\/?$/);
                    if (pm && pm[1] && reserved.indexOf(pm[1].toLowerCase()) === -1) return pm[1];
                } catch (e) {}
                return '';
            })();
            """
        case .lastfm:
            js = """
            (function() {
                try {
                    if (location.pathname.indexOf('/login') !== -1) return '';
                    var a = document.querySelector('a.auth-link[href*="/user/"], nav a[href^="/user/"], .masthead a[href^="/user/"]');
                    if (a) {
                        var m = (a.getAttribute('href') || '').match(/\\/user\\/([^/?#]+)/);
                        if (m && m[1]) return decodeURIComponent(m[1]);
                    }
                    var pm = location.pathname.match(/^\\/user\\/([^/?#]+)/);
                    if (pm && pm[1]) return decodeURIComponent(pm[1]);
                } catch (e) {}
                return '';
            })();
            """
        case .mal:
            js = """
            (function() {
                try {
                    if (location.pathname.indexOf('login.php') !== -1) return '';
                    var a = document.querySelector('a.header-profile-link[href*="/profile/"], header a[href*="/profile/"], #header-menu a[href*="/profile/"]');
                    if (a) {
                        var m = (a.getAttribute('href') || '').match(/\\/profile\\/([^/?#]+)/);
                        if (m && m[1]) return decodeURIComponent(m[1]);
                    }
                    var pm = location.pathname.match(/^\\/profile\\/([^/?#]+)/);
                    if (pm && pm[1]) return decodeURIComponent(pm[1]);
                } catch (e) {}
                return '';
            })();
            """
        case .osu:
            js = """
            (function() {
                try {
                    var a = document.querySelector('a.js-current-user-avatar[href*="/users/"], .nav2__col--avatar a[href*="/users/"], a[href*="/users/"]');
                    if (a) {
                        var href = a.getAttribute('href') || '';
                        var m = href.match(/\\/users\\/([A-Za-z0-9_\\[\\]-]{1,40})/);
                        if (m && m[1]) {
                            var title = (a.getAttribute('title') || a.textContent || '').trim();
                            if (title && title.length >= 2 && title.length <= 36) {
                                return title + '|https://osu.ppy.sh/users/' + m[1];
                            }
                            return m[1];
                        }
                    }
                } catch (e) {}
                return '';
            })();
            """
        case .kick:
            js = """
            (function() {
                try {
                    var reserved = ['categories', 'following', 'browse', 'dashboard', 'settings', 'transactions', 'search', 'auth', 'login'];
                    var links = document.querySelectorAll('header a[href^="/"], nav a[href^="/"]');
                    for (var i = 0; i < links.length; i++) {
                        var href = links[i].getAttribute('href') || '';
                        var m = href.match(/^\\/([A-Za-z0-9_]{3,32})\\/?$/);
                        if (m && m[1] && reserved.indexOf(m[1].toLowerCase()) === -1) {
                            return m[1];
                        }
                    }
                    var pm = location.pathname.match(/^\\/([A-Za-z0-9_]{3,32})\\/?$/);
                    if (pm && pm[1] && reserved.indexOf(pm[1].toLowerCase()) === -1) return pm[1];
                } catch (e) {}
                return '';
            })();
            """
        case .tiktok:
            js = """
            (function() {
                try {
                    if (location.pathname.indexOf('/login') !== -1) return '';
                    var links = document.querySelectorAll('a[href*="/@"], [data-e2e="nav-profile"]');
                    for (var i = 0; i < links.length; i++) {
                        var href = links[i].getAttribute('href') || '';
                        var m = href.match(/\\/@([A-Za-z0-9_.]{2,40})/);
                        if (m && m[1]) return '@' + m[1];
                    }
                    var pm = location.pathname.match(/^\\/@([A-Za-z0-9_.]{2,40})/);
                    if (pm && pm[1]) return '@' + pm[1];
                } catch (e) {}
                return '';
            })();
            """
        case .steam:
            js = "''"
        }

        self.webView.evaluateJavaScript(js) { [weak self] raw, _ in
            guard let self, !self.didComplete else { return }
            let found = (raw as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !found.isEmpty {
                self.finish(.success(found))
            } else if manualTrigger {
                // On manual tap, if user navigated to youtube/spotify/discord, guide them to finish login first
                if self.platform == .youtube && !lowerURL.contains("youtube.com/feed/you") && !lowerURL.contains("youtube.com/account") {
                    if let u = URL(string: "https://m.youtube.com/feed/you") {
                        self.webView.load(URLRequest(url: u))
                    }
                } else if self.platform == .spotify && !lowerURL.contains("spotify.com/account") {
                    if let u = URL(string: "https://www.spotify.com/account/overview/") {
                        self.webView.load(URLRequest(url: u))
                    }
                }
            }
        }
    }
}

// MARK: - Real Steam OpenID 2.0 Sign-In Sheet (Zero API Keys, Cryptographic check_authentication)

private final class MTSteamOpenIdWebViewController: UIViewController, WKNavigationDelegate {
    private let completion: (Result<String, Error>) -> Void
    private var didComplete = false
    private let webView = WKWebView(frame: .zero)
    private let spinner = UIActivityIndicatorView(style: .medium)

    init(completion: @escaping (Result<String, Error>) -> Void) {
        self.completion = completion
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Steam"
        self.view.backgroundColor = .systemBackground
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Отмена", style: .plain, target: self, action: #selector(self.cancelTapped))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(customView: self.spinner)

        self.webView.navigationDelegate = self
        self.webView.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(self.webView)
        NSLayoutConstraint.activate([
            self.webView.topAnchor.constraint(equalTo: self.view.topAnchor),
            self.webView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.webView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.webView.bottomAnchor.constraint(equalTo: self.view.bottomAnchor)
        ])

        var comps = URLComponents(string: "https://steamcommunity.com/openid/login")
        comps?.queryItems = [
            URLQueryItem(name: "openid.ns", value: "http://specs.openid.net/auth/2.0"),
            URLQueryItem(name: "openid.mode", value: "checkid_setup"),
            URLQueryItem(name: "openid.return_to", value: "https://mediatok.local/steam-openid"),
            URLQueryItem(name: "openid.realm", value: "https://mediatok.local/"),
            URLQueryItem(name: "openid.identity", value: "http://specs.openid.net/auth/2.0/identifier_select"),
            URLQueryItem(name: "openid.claimed_id", value: "http://specs.openid.net/auth/2.0/identifier_select")
        ]
        if let url = comps?.url {
            self.spinner.startAnimating()
            self.webView.load(URLRequest(url: url))
        }
    }

    @objc private func cancelTapped() {
        self.finish(.failure(NSError(domain: "MediaTok.SteamOpenID", code: -10, userInfo: [NSLocalizedDescriptionKey: "Вход отменён"])))
    }

    private func finish(_ result: Result<String, Error>) {
        guard !self.didComplete else { return }
        self.didComplete = true
        self.dismiss(animated: true) {
            self.completion(result)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        self.spinner.stopAnimating()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        if url.host == "mediatok.local" && url.path == "/steam-openid" {
            decisionHandler(.cancel)
            self.verifySteamOpenIdCallback(url)
            return
        }
        decisionHandler(.allow)
    }

    private func verifySteamOpenIdCallback(_ callbackUrl: URL) {
        self.spinner.startAnimating()
        guard let comps = URLComponents(url: callbackUrl, resolvingAgainstBaseURL: false),
              let items = comps.queryItems,
              items.first(where: { $0.name == "openid.op_endpoint" })?.value == "https://steamcommunity.com/openid/login",
              items.first(where: { $0.name == "openid.return_to" })?.value == "https://mediatok.local/steam-openid",
              let claimedId = items.first(where: { $0.name == "openid.claimed_id" })?.value,
              (claimedId.hasPrefix("https://steamcommunity.com/openid/id/") || claimedId.hasPrefix("http://steamcommunity.com/openid/id/")),
              let steamId64 = claimedId.split(separator: "/").last.map(String.init),
              (17 ... 20).contains(steamId64.count),
              steamId64.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            self.finish(.failure(NSError(domain: "MediaTok.SteamOpenID", code: -11, userInfo: [NSLocalizedDescriptionKey: "Steam не вернул корректный идентификатор аккаунта"])))
            return
        }

        // Verify cryptographic OpenID signature directly with Steam
        var verifyItems = items.filter { $0.name != "openid.mode" }
        verifyItems.append(URLQueryItem(name: "openid.mode", value: "check_authentication"))
        var bodyComps = URLComponents()
        bodyComps.queryItems = verifyItems

        guard let verifyUrl = URL(string: "https://steamcommunity.com/openid/login") else { return }
        var req = URLRequest(url: verifyUrl, timeoutInterval: 12.0)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = bodyComps.percentEncodedQuery?.data(using: .utf8)

        URLSession.shared.dataTask(with: req) { [weak self] data, response, err in
            DispatchQueue.main.async {
                guard let self else { return }
                self.spinner.stopAnimating()
                if let err {
                    self.finish(.failure(err))
                    return
                }
                let httpCode = (response as? HTTPURLResponse)?.statusCode ?? 0
                let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                let isValid = (httpCode == 200) && body
                    .split(whereSeparator: { $0.isNewline })
                    .contains { $0.trimmingCharacters(in: .whitespaces) == "is_valid:true" }
                if isValid {
                    self.finish(.success("https://steamcommunity.com/profiles/\(steamId64)"))
                } else {
                    self.finish(.failure(NSError(domain: "MediaTok.SteamOpenID", code: -12, userInfo: [NSLocalizedDescriptionKey: "Подпись Steam не прошла проверку"])))
                }
            }
        }.resume()
    }
}

// MARK: - Native Safari Identity Confirmation Sheet (Zero UIKit system alerts, 1-Tap Paste)

private final class MTSafariIdentityConfirmController: UIViewController {
    private let platform: MTIntegrationPlatform
    private let onReopenSafari: () -> Void
    private let completion: (Result<String, Error>) -> Void
    private var didFinish = false
    private let inputField = UITextField()

    init(
        platform: MTIntegrationPlatform,
        onReopenSafari: @escaping () -> Void,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        self.platform = platform
        self.onReopenSafari = onReopenSafari
        self.completion = completion
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = self.platform.title
        self.view.backgroundColor = .systemGroupedBackground
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Отмена", style: .plain, target: self, action: #selector(self.cancelTapped))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Привязать", style: .done, target: self, action: #selector(self.confirmTapped))

        let hintLabel = UILabel()
        hintLabel.numberOfLines = 0
        hintLabel.font = .systemFont(ofSize: 14.0)
        hintLabel.textColor = .secondaryLabel
        hintLabel.text = "Скопируйте ссылку на свой профиль или @ник в Safari (или вставьте ниже) и нажмите «Привязать»."

        self.inputField.borderStyle = .roundedRect
        self.inputField.backgroundColor = .secondarySystemGroupedBackground
        self.inputField.placeholder = self.platform.placeholderHint
        self.inputField.autocapitalizationType = .none
        self.inputField.autocorrectionType = .no
        self.inputField.clearButtonMode = .whileEditing
        self.inputField.heightAnchor.constraint(equalToConstant: 44.0).isActive = true
        if UIPasteboard.general.hasStrings, let clip = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !clip.isEmpty, clip.count <= 256 {
            self.inputField.text = clip
        }

        let pasteBtn = UIButton(type: .system)
        pasteBtn.setTitle("Вставить из буфера и привязать", for: .normal)
        pasteBtn.titleLabel?.font = .systemFont(ofSize: 15.0, weight: .semibold)
        pasteBtn.setTitleColor(.white, for: .normal)
        pasteBtn.backgroundColor = .systemBlue
        pasteBtn.layer.cornerRadius = 12.0
        pasteBtn.heightAnchor.constraint(equalToConstant: 46.0).isActive = true
        pasteBtn.addTarget(self, action: #selector(self.pasteAndConfirmTapped), for: .touchUpInside)

        let safariAgainBtn = UIButton(type: .system)
        safariAgainBtn.setTitle("Открыть \(self.platform.title) в Safari снова", for: .normal)
        safariAgainBtn.titleLabel?.font = .systemFont(ofSize: 14.0, weight: .medium)
        safariAgainBtn.backgroundColor = .secondarySystemGroupedBackground
        safariAgainBtn.layer.cornerRadius = 10.0
        safariAgainBtn.heightAnchor.constraint(equalToConstant: 42.0).isActive = true
        safariAgainBtn.addTarget(self, action: #selector(self.reopenSafariTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [hintLabel, self.inputField, pasteBtn, safariAgainBtn])
        stack.axis = .vertical
        stack.spacing = 12.0
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor, constant: 18.0),
            stack.leadingAnchor.constraint(equalTo: self.view.leadingAnchor, constant: 16.0),
            stack.trailingAnchor.constraint(equalTo: self.view.trailingAnchor, constant: -16.0)
        ])
    }

    @objc private func pasteAndConfirmTapped() {
        if let clip = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !clip.isEmpty {
            self.inputField.text = clip
        }
        self.confirmTapped()
    }

    @objc private func confirmTapped() {
        guard !self.didFinish else { return }
        let raw = (self.inputField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        let normalized = MTMediaTokCoreLogic.extractSocialIdentityFromText(platformRaw: self.platform.rawValue, text: raw) ?? raw
        self.didFinish = true
        self.dismiss(animated: true) {
            self.completion(.success(normalized))
        }
    }

    @objc private func reopenSafariTapped() {
        guard !self.didFinish else { return }
        self.didFinish = true
        let reopen = self.onReopenSafari
        self.dismiss(animated: true) {
            reopen()
        }
    }

    @objc private func cancelTapped() {
        guard !self.didFinish else { return }
        self.didFinish = true
        self.dismiss(animated: true) {
            self.completion(.failure(NSError(domain: "MediaTok.SafariAuth", code: -10, userInfo: [NSLocalizedDescriptionKey: "Вход отменён"])))
        }
    }
}
