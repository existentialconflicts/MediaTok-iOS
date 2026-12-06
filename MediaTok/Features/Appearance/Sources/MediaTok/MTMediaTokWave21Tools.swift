import Foundation
import UIKit
import ImageIO
import AVFoundation
import MediaPlayer
import AsyncDisplayKit
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import Display
import ContextUI
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings

// ============================================================================
// MediaTok Wave 21 — Local Per-Chat Wallpaper, Offline Music Hub, Clan Tags & Audio Reactions:
//   #984 / .chatbg     — Local Per-Chat Custom Photo Wallpaper (0 server notice to interlocutor)
//   #901/#923/#926 / .music — Offline Music Hub + Apple Music Full-Screen Cover Player + Listening History
//   #951 / .clantag    — Custom Clan Tag ([MT] / [VIP]) & Duo Frame config
//   #979 / .audioreact — Quick Voice/Synth Audio Reactions on any message
// ============================================================================

private final class MTWave21Box<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T
    init(_ value: T) { self.value = value }
    func withLock<R>(_ body: (inout T) -> R) -> R {
        self.lock.lock()
        defer { self.lock.unlock() }
        return body(&self.value)
    }
}

public struct MTWave21ShaderConfig: Codable, Equatable {
    public var activePresetId: String   // "off", "aurora", "cyber_matrix", "plasma_lava", "starfield", "custom"
    public var opacity: Double          // 0.15 ... 1.0
    public var gyroParallaxEnabled: Bool
    public var customMslFragmentBody: String
    public var clanTag: String

    private enum CodingKeys: String, CodingKey {
        case activePresetId, opacity, gyroParallaxEnabled, customMslFragmentBody, clanTag
    }

    public static let `default` = MTWave21ShaderConfig(
        activePresetId: "off",
        opacity: 0.72,
        gyroParallaxEnabled: false,
        customMslFragmentBody: "float3 col = 0.5 + 0.5 * cos(u.time + uv.xyx + float3(0.0, 2.0, 4.0)); return float4(col * 0.45, 1.0);",
        clanTag: ""
    )
}

public struct MTSavedMusicTrack: Codable, Equatable {
    public let id: String
    public let title: String
    public let artist: String
    public let durationSec: Int
    public let fileName: String
    public var playCount: Int
    public var lastPlayedUnix: Int

    private enum CodingKeys: String, CodingKey {
        case id, title, artist, durationSec, fileName, playCount, lastPlayedUnix
    }
}

public enum MTMediaTokWave21Tools {
    private static let shaderConfigKey = "mediatok.wave21.shader_config.v1"
    private static let tracksKey = "mediatok.wave21.music_tracks.v1"
    private static let localChatBgMapKey = "mediatok.wave21.local_chat_bg.v1"

    private static let stateBox = MTWave21Box<(
        cachedShader: MTWave21ShaderConfig,
        audioPlayer: AVAudioPlayer?,
        playingTrackId: String?
    )>((.default, nil, nil))

    // MARK: - Registration

    public static func register() {
        let initial = loadShaderConfigFromDisk()
        stateBox.withLock { $0.cachedShader = initial }

        MTChatScreenHooks.willSendText.register({ request, _ in
            return MTMediaTokWave21Tools.interceptCommands(request)
        }, order: 43)

        MTChatScreenHooks.overlays.register({ screen in
            if screen.isPreview {
                return []
            }
            return [MTChatMetalAndLocalBgOverlay(screen: screen)]
        }, order: 95)

        MTMessageMenuHooks.items.register({ menuContext in
            return MTMediaTokWave21Tools.messageMenuItems(menuContext)
        }, order: 100)
    }

    // MARK: - Persistence & Directories

    private static func loadShaderConfigFromDisk() -> MTWave21ShaderConfig {
        guard let data = UserDefaults.standard.data(forKey: shaderConfigKey),
              let decoded = try? JSONDecoder().decode(MTWave21ShaderConfig.self, from: data) else {
            return .default
        }
        return decoded
    }

    public static func loadShaderConfig() -> MTWave21ShaderConfig {
        return stateBox.withLock { $0.cachedShader }
    }

    public static func saveShaderConfig(_ cfg: MTWave21ShaderConfig) {
        if let data = try? JSONEncoder().encode(cfg) {
            UserDefaults.standard.set(data, forKey: shaderConfigKey)
        }
        stateBox.withLock { $0.cachedShader = cfg }
        NotificationCenter.default.post(name: Notification.Name("mediatok.wave21.shader_changed"), object: nil)
    }

    private static func mediaVaultDir(sub: String) -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = docs.appendingPathComponent("MediaTokWave21_\(sub)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static func musicVaultDir() -> URL { mediaVaultDir(sub: "Music") }
    public static func wallpaperVaultDir() -> URL { mediaVaultDir(sub: "Wallpapers") }

    public static func loadMusicTracks() -> [MTSavedMusicTrack] {
        guard let data = UserDefaults.standard.data(forKey: tracksKey),
              let arr = try? JSONDecoder().decode([MTSavedMusicTrack].self, from: data) else {
            return []
        }
        return arr
    }

    public static func saveMusicTracks(_ items: [MTSavedMusicTrack]) {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: tracksKey)
        }
    }

    public static func localWallpaperUrl(for peerId: PeerId) -> URL? {
        let map = (UserDefaults.standard.dictionary(forKey: localChatBgMapKey) as? [String: String]) ?? [:]
        guard let fileName = map["\(peerId.toInt64())"], !fileName.isEmpty else { return nil }
        let url = wallpaperVaultDir().appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    public static func setLocalWallpaper(image: UIImage?, for peerId: PeerId) {
        var map = (UserDefaults.standard.dictionary(forKey: localChatBgMapKey) as? [String: String]) ?? [:]
        let key = "\(peerId.toInt64())"
        if let old = map[key] {
            try? FileManager.default.removeItem(at: wallpaperVaultDir().appendingPathComponent(old))
        }
        if let img = image, let jpeg = img.jpegData(compressionQuality: 0.9) {
            let fn = "bg_\(peerId.toInt64())_\(Int(Date().timeIntervalSince1970)).jpg"
            let dst = wallpaperVaultDir().appendingPathComponent(fn)
            try? jpeg.write(to: dst, options: .atomic)
            map[key] = fn
        } else {
            map.removeValue(forKey: key)
        }
        UserDefaults.standard.set(map, forKey: localChatBgMapKey)
        NotificationCenter.default.post(name: Notification.Name("mediatok.wave21.shader_changed"), object: nil)
    }

    // MARK: - Slash Commands

    private static func interceptCommands(_ request: MTComposedTextRequest) -> Bool {
        let raw = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.hasPrefix(".") else { return false }
        let lower = raw.lowercased()
        let peerId = request.chatLocation.peerId

        if lower == ".chatbg" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async {
                if let pid = peerId {
                    presentLocalChatWallpaperPicker(context: request.context, peerId: pid)
                } else {
                    MTChatAestheticsStudio.presentGlobalWallpaperSheet(context: request.context)
                }
            }
            return true
        }
        if lower == ".music" || lower == ".musichub" || lower == ".player" {
            request.replace(ChatTextInputState())
            DispatchQueue.main.async { presentOfflineMusicHub(context: request.context) }
            return true
        }
        if lower == ".clantag" || lower.hasPrefix(".clantag ") {
            let arg = lower.hasPrefix(".clantag ") ? String(raw.dropFirst(9)).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            request.replace(ChatTextInputState())
            if !arg.isEmpty {
                var cfg = loadShaderConfig()
                cfg.clanTag = arg == "off" ? "" : arg
                saveShaderConfig(cfg)
                applyClanTagToVisualProfile(context: request.context, tag: cfg.clanTag)
                MTMediaTokWave5Tools.showToast(context: request.context, text: cfg.clanTag.isEmpty ? "Клан-тег снят" : "Клан-тег [\(cfg.clanTag)] установлен (#951)")
            } else {
                DispatchQueue.main.async { presentClanTagPrompt(context: request.context) }
            }
            return true
        }
        if lower == ".audioreact" {
            request.replace(ChatTextInputState())
            if let pid = peerId {
                DispatchQueue.main.async { presentAudioReactionSheet(context: request.context, peerId: pid, replyToMessageId: nil) }
            }
            return true
        }
        return false
    }

    // MARK: - Context Menu: #901 Save Music Offline & #979 Audio Reaction

    private static func messageMenuItems(_ menuContext: MTMessageMenuContext) -> [MTMessageMenuEntry] {
        guard let message = menuContext.messages.first else { return [] }
        let context = menuContext.context
        var entries: [MTMessageMenuEntry] = []

        // #901 Save audio track to Offline Music Hub
        for m in message.media {
            if let file = m as? TelegramMediaFile, file.isMusic {
                entries.append(MTMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(
                    text: "В Офлайн Музыку MediaTok (#901)",
                    icon: { theme in
                        return UIImage(systemName: "music.note.house.fill")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                    },
                    action: { _, f in
                        f(.default)
                        MTMediaTokWave21Tools.saveTelegramAudioToMusicHub(context: context, message: message, file: file)
                    }
                ))))
                break
            }
        }

        return entries
    }

    public static func saveTelegramAudioToMusicHub(context: AccountContext, message: Message, file: TelegramMediaFile) {
        var title = file.fileName ?? "Аудиозапись"
        var artist = "Telegram Music"
        var dur = 0
        for attr in file.attributes {
            if case let .Audio(_, duration, t, performer, _) = attr {
                dur = duration
                if let t, !t.isEmpty { title = t }
                if let performer, !performer.isEmpty { artist = performer }
            }
        }

        let _ = (context.account.postbox.mediaBox.resourceData(file.resource, option: .complete(waitUntilFetchStatus: false))
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { data in
            guard data.complete, data.size > 0 else {
                let ref = FileMediaReference.message(message: MessageReference(message), media: file).resourceReference(file.resource)
                let _ = fetchedMediaResource(mediaBox: context.account.postbox.mediaBox, userLocation: .peer(message.id.peerId), userContentType: .audio, reference: ref).startStandalone()
                MTMediaTokWave5Tools.showToast(context: context, text: "Трек скачивается — дождитесь загрузки и нажмите снова")
                return
            }
            let ext = (file.fileName as NSString?)?.pathExtension ?? "mp3"
            let cleanExt = ext.isEmpty ? "mp3" : ext
            let trackId = UUID().uuidString
            let fn = "\(trackId).\(cleanExt)"
            let dst = musicVaultDir().appendingPathComponent(fn)
            do {
                if FileManager.default.fileExists(atPath: dst.path) {
                    try FileManager.default.removeItem(at: dst)
                }
                try FileManager.default.copyItem(at: URL(fileURLWithPath: data.path), to: dst)
                var list = loadMusicTracks()
                list.insert(MTSavedMusicTrack(id: trackId, title: title, artist: artist, durationSec: dur, fileName: fn, playCount: 0, lastPlayedUnix: 0), at: 0)
                saveMusicTracks(list)
                MTMediaTokWave5Tools.showToast(context: context, text: "Сохранено в Музыкальный Хаб (.music): \(title)")
            } catch {
                MTMediaTokWave5Tools.showToast(context: context, text: "Ошибка сохранения трека")
            }
        })
    }

    // MARK: - #979 Quick Audio Reaction Sheet

    public static func presentAudioReactionSheet(context: AccountContext, peerId: PeerId, replyToMessageId: MessageId?) {
        let reactions: [(String, String)] = [
            ("vine_boom", "Бас-реакция (Vine Boom)"),
            ("airhorn", "Мощный сигнал (Airhorn)"),
            ("sad_trombone", "Фейл (Грустный тромбон)"),
            ("chime", "Одобрение (Чистый аккорд)"),
            ("icq_uhoh", "О-оу! (ICQ Классика)")
        ]
        mtPresentNativeActionSheet(
            context: context,
            title: "Отправить мгновенный звуковой отклик",
            buttons: reactions.map { (id, label) in
                (label, false, {
                    let pcm = MTMediaTokWave16Tools.synthesizeSoundEffect(id: id)
                    guard let ogg = MTMediaTokWave16Tools.encodePcm48kToOggOpus(pcm) else { return }
                    let wave = MTMediaTokWave16Tools.compute5BitWaveform(from: pcm)
                    let res = LocalFileMediaResource(fileId: Int64.random(in: 1 ... Int64.max))
                    context.account.postbox.mediaBox.storeResourceData(res.id, data: ogg, synchronous: true)
                    let media = TelegramMediaFile(
                        fileId: MediaId(namespace: Namespaces.Media.LocalFile, id: res.id.hashValue == 0 ? 1 : Int64(truncatingIfNeeded: res.id.hashValue)),
                        partialReference: nil,
                        resource: res,
                        previewRepresentations: [],
                        videoThumbnails: [],
                        immediateThumbnailData: nil,
                        mimeType: "audio/ogg",
                        size: Int64(ogg.count),
                        attributes: [.Audio(isVoice: true, duration: 1, title: nil, performer: nil, waveform: wave)],
                        alternativeRepresentations: []
                    )
                    let replySubj: EngineMessageReplySubject? = replyToMessageId.map { EngineMessageReplySubject(messageId: $0, quote: nil, innerSubject: nil) }
                    let _ = enqueueMessages(account: context.account, peerId: peerId, messages: [
                        .message(text: "", attributes: [], inlineStickers: [:], mediaReference: .standalone(media: media), threadId: nil, replyToMessageId: replySubj, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])
                    ]).startStandalone()
                })
            }
        )
    }

    // MARK: - #951 Clan Tag Prompt & Sync

    public static func presentClanTagPrompt(context: AccountContext) {
        let cur = loadShaderConfig().clanTag
        mtPresentNativePrompt(
            context: context,
            title: "Клан-тег профиля",
            subtitle: "Укажите короткий тег до 8 символов (например MT, VIP, DEV). Оставьте пустым, чтобы убрать тег:",
            value: cur,
            placeholder: "MT",
            characterLimit: 8,
            apply: { raw in
                let rawTag = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(8))
                var cfg = loadShaderConfig()
                cfg.clanTag = rawTag
                saveShaderConfig(cfg)
                applyClanTagToVisualProfile(context: context, tag: rawTag)
                mtPresentNativeToast(context: context, text: rawTag.isEmpty ? "Клан-тег удалён" : "Клан-тег [\(rawTag)] применён")
            }
        )
    }

    private static func applyClanTagToVisualProfile(context: AccountContext, tag: String) {
        let formatted = tag.isEmpty ? "" : "[\(tag)]"
        if let key = MTPeerKey(namespace: Int32(context.account.peerId.namespace._internalGetInt32Value()), id: context.account.peerId.id._internalGetInt64Value()) {
            var ov = MTVisualProfileStore.shared.override(for: key) ?? MTVisualPeerOverride()
            ov.customOnlineStatus = formatted
            MTVisualProfileStore.shared.setOverride(ov, for: key)
        }
        var profile = MTDiscordProfileStore.shared.profile(for: context.account.peerId) ?? MTDiscordProfileData()
        profile.customStatus = formatted
        MTDiscordProfileStore.shared.setProfile(profile, for: context.account.peerId, publishGlobally: true)
    }

    // MARK: - Screen Launchers

    public static func presentLocalChatWallpaperPicker(context: AccountContext, peerId: PeerId) {
        MTChatAestheticsStudio.presentPeerWallpaperSheet(context: context, peerId: peerId, includeStudioLink: true)
    }

    public static func presentOfflineMusicHub(context: AccountContext) {
        let controller = mtMakeNativeOfflineMusicHubController(context: context)
        mtPushNativeController(controller, context: context)
    }
}

// MARK: - #984 Local Per-Chat Wallpaper Overlay (Legacy fallback when 4K Wallpaper Engine is inactive)

private final class MTChatMetalAndLocalBgOverlay: MTChatOverlay {
    let node = ASDisplayNode()
    let placement: MTChatOverlayPlacement = .aboveWallpaper

    private static let wallpaperCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 3
        cache.totalCostLimit = 12 * 1024 * 1024
        MTMemoryHooks.registerPurger({ _ in
            cache.removeAllObjects()
        })
        return cache
    }()

    private let peerId: PeerId?
    private var localImageView: UIImageView?
    private var observer: NSObjectProtocol?
    private var currentBounds: CGRect = .zero
    private var wallpaperLoadGen: Int = 0

    init(screen: MTChatScreen) {
        self.peerId = screen.chatLocation.peerId
        self.node.isUserInteractionEnabled = false

        DispatchQueue.main.async { [weak self] in
            self?.setup()
        }
    }

    deinit {
        if let obs = self.observer {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    private func setup() {
        self.observer = NotificationCenter.default.addObserver(forName: Notification.Name("mediatok.wave21.shader_changed"), object: nil, queue: nil) { [weak self] _ in
            DispatchQueue.main.async {
                self?.applyConfig()
            }
        }
        self.applyConfig()
    }

    private func ensureLocalImageView() -> UIImageView {
        if let existing = self.localImageView {
            return existing
        }
        let iv = UIImageView(frame: self.currentBounds)
        iv.contentMode = .scaleAspectFill
        iv.clipsToBounds = true
        iv.isHidden = true
        self.node.view.insertSubview(iv, at: 0)
        self.localImageView = iv
        return iv
    }

    private func applyConfig() {
        // Yields to MediaTok 4K Wallpaper Engine whenever a global or per-chat 4K wallpaper is active.
        self.wallpaperLoadGen &+= 1
        let expectedGen = self.wallpaperLoadGen
        if let pid = self.peerId,
           MTChatAestheticsCore.resolvedWallpaperURL(peerIdInt64: pid.toInt64()) == nil,
           let url = MTMediaTokWave21Tools.localWallpaperUrl(for: pid) {
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            let mtime = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            let cacheKey = "\(url.path)#\(size)#\(Int64(mtime))" as NSString
            if let cached = Self.wallpaperCache.object(forKey: cacheKey) {
                let iv = self.ensureLocalImageView()
                iv.image = cached
                iv.isHidden = false
            } else {
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    let decoded: UIImage? = autoreleasepool {
                        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                        let opts: [CFString: Any] = [
                            kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceCreateThumbnailWithTransform: true,
                            kCGImageSourceThumbnailMaxPixelSize: 1920,
                            kCGImageSourceShouldCacheImmediately: true
                        ]
                        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
                        return UIImage(cgImage: cg)
                    }
                    guard let finalImg = decoded else {
                        DispatchQueue.main.async {
                            guard let self, self.wallpaperLoadGen == expectedGen else { return }
                            self.localImageView?.image = nil
                            self.localImageView?.isHidden = true
                        }
                        return
                    }
                    let cost = max(1, Int(finalImg.size.width * finalImg.scale * finalImg.size.height * finalImg.scale * 4.0))
                    Self.wallpaperCache.setObject(finalImg, forKey: cacheKey, cost: cost)
                    DispatchQueue.main.async {
                        guard let self, self.wallpaperLoadGen == expectedGen else { return }
                        let iv = self.ensureLocalImageView()
                        iv.image = finalImg
                        iv.isHidden = false
                    }
                }
            }
        } else {
            self.localImageView?.image = nil
            self.localImageView?.isHidden = true
        }
    }

    func updateLayout(bounds: CGRect, insets: UIEdgeInsets, transition: ContainedViewLayoutTransition) {
        self.currentBounds = bounds
        if let iv = self.localImageView {
            iv.frame = bounds
        }
    }
}

// MARK: - #901 / #923 / #926 Native Offline Music Hub

private final class MTOfflineMusicPlaybackRuntime {
    static let shared = MTOfflineMusicPlaybackRuntime()
    var player: AVAudioPlayer?
    var playingTrackId: String?

    func toggleOrPlay(track: MTSavedMusicTrack, allTracks: inout [MTSavedMusicTrack]) -> Bool {
        if self.playingTrackId == track.id, let p = self.player {
            if p.isPlaying {
                p.pause()
                try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
                return false
            } else {
                try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
                try? AVAudioSession.sharedInstance().setActive(true)
                p.play()
                return true
            }
        }
        let url = MTMediaTokWave21Tools.musicVaultDir().appendingPathComponent(track.fileName)
        do {
            self.player?.stop()
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            p.play()
            self.player = p
            self.playingTrackId = track.id

            if let idx = allTracks.firstIndex(where: { $0.id == track.id }) {
                allTracks[idx].playCount += 1
                allTracks[idx].lastPlayedUnix = Int(Date().timeIntervalSince1970)
                MTMediaTokWave21Tools.saveMusicTracks(allTracks)
            }
            MPNowPlayingInfoCenter.default().nowPlayingInfo = [
                MPMediaItemPropertyTitle: track.title,
                MPMediaItemPropertyArtist: track.artist,
                MPMediaItemPropertyPlaybackDuration: track.durationSec
            ]
            return true
        } catch {
            return false
        }
    }

    func stop() {
        self.player?.stop()
        self.player = nil
        self.playingTrackId = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}

private struct MTOfflineMusicHubState: Equatable {
    var tracks: [MTSavedMusicTrack]
    var playingTrackId: String?
    var isPlaying: Bool
}

private func mtMakeNativeOfflineMusicHubController(context: AccountContext) -> ViewController {
    let runtime = MTOfflineMusicPlaybackRuntime.shared
    let initial = MTOfflineMusicHubState(
        tracks: MTMediaTokWave21Tools.loadMusicTracks(),
        playingTrackId: runtime.playingTrackId,
        isPlaying: runtime.player?.isPlaying ?? false
    )
    let statePromise = ValuePromise(initial, ignoreRepeated: true)
    let stateValue = Atomic(value: initial)

    let modelSignal: Signal<MTNativeScreenModel, NoError> = statePromise.get()
    |> map { st in
        var model = MTNativeScreenModel(title: "Офлайн Музыка")

        let totalPlays = st.tracks.reduce(0) { $0 + $1.playCount }
        var playerSection: [MTNativeRow] = [
            .init(id: "m_hdr", kind: .header("Плеер и статистика")),
            .init(id: "m_stats", kind: .info("Треков офлайн: \(st.tracks.count) · Всего прослушиваний: \(totalPlays)"))
        ]
        if st.isPlaying {
            playerSection.append(.init(id: "m_stop", kind: .action(title: "Остановить воспроизведение", destructive: true, enabled: true)))
            model.tap["m_stop"] = {
                runtime.stop()
                let next = stateValue.modify { cur in
                    var c = cur
                    c.isPlaying = false
                    c.playingTrackId = nil
                    return c
                }
                statePromise.set(next)
            }
        }
        playerSection.append(.init(id: "m_ftr", kind: .footer("Чтобы добавить трек, зажмите любое аудиосообщение или MP3/M4A в чате и выберите «В Офлайн Музыку MediaTok».")))
        model.sections.append(playerSection)

        var trackRows: [MTNativeRow] = [.init(id: "t_hdr", kind: .header("Сохранённые треки"))]
        if st.tracks.isEmpty {
            trackRows.append(.init(id: "t_empty", kind: .info("Пока нет сохранённых треков.")))
        } else {
            for track in st.tracks {
                let rowId = "trk_\(track.id)"
                let activeMark = (st.playingTrackId == track.id && st.isPlaying) ? "Играет · " : ""
                let label = "\(activeMark)\(track.playCount)×"
                trackRows.append(.init(
                    id: rowId,
                    kind: .disclosure(title: "\(track.artist) — \(track.title)", label: label, icon: .system("music.note"), enabled: true)
                ))
                model.tap[rowId] = {
                    mtPresentNativeActionSheet(
                        context: context,
                        title: "\(track.artist) — \(track.title)",
                        buttons: [
                            ((st.playingTrackId == track.id && st.isPlaying) ? "Пауза" : "Воспроизвести", false, {
                                let next = stateValue.modify { cur in
                                    var c = cur
                                    let nowPlaying = runtime.toggleOrPlay(track: track, allTracks: &c.tracks)
                                    c.isPlaying = nowPlaying
                                    c.playingTrackId = runtime.playingTrackId
                                    return c
                                }
                                statePromise.set(next)
                            }),
                            ("Удалить из офлайн-базы", true, {
                                if runtime.playingTrackId == track.id {
                                    runtime.stop()
                                }
                                try? FileManager.default.removeItem(at: MTMediaTokWave21Tools.musicVaultDir().appendingPathComponent(track.fileName))
                                let next = stateValue.modify { cur in
                                    var c = cur
                                    c.tracks.removeAll { $0.id == track.id }
                                    MTMediaTokWave21Tools.saveMusicTracks(c.tracks)
                                    c.playingTrackId = runtime.playingTrackId
                                    c.isPlaying = runtime.player?.isPlaying ?? false
                                    return c
                                }
                                statePromise.set(next)
                            })
                        ]
                    )
                }
            }
        }
        model.sections.append(trackRows)

        return model
    }

    return mtMakeNativeListController(context: context, model: modelSignal)
}
