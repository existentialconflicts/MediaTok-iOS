import Foundation
import UIKit
import CryptoKit
import CFNetwork
import Security
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import Display
import ItemListUI
import ContextUI
import MTCore
import MTHooks
import MTSettingsUI
import MTAppearanceSettings

/// MediaTok Wave 9 (Roadmap Wave 3 — Network, VPN Slot, Unlimited Accounts, Sync v2 & Security):
/// - #401 + #402 Universal VPN Slot (for user's future custom VPN/subscription) + Split Tunneling domain rules
/// - #422 Unlimited Accounts (999,999 in MTAccountLimit) + Per-Account Proxy Manager (`tg://proxy` / SOCKS5)
/// - #423 One-Click Clone MediaTok Settings & Profile across all connected accounts
/// - #495 + #409 MediaTok Sync v2 (HMAC-SHA256 owner signature + backup custom mirror)
/// - #406 + #415 Telegram DC1–DC5 Speedtest + Live DC & Connection Monitor
/// - #417 DNS-over-HTTPS (DoH) resolver for media hosts (Cloudflare / Google)
/// - #418 Auto-Retry 4K Banners (integrated in MTDiscordProfileStore.downloadLimitedData)
/// - #420 + #421 In-App GitHub Release & SHA-256 Update Verifier
public enum MTMediaTokWave9Tools {
    private static let vpnConfigKey = "mediatok.vpn.custom_uri.v1"
    private static let splitTunnelEnabledKey = "mediatok.vpn.split_tunnel.enabled.v1"
    private static let splitTunnelDomainsKey = "mediatok.vpn.split_tunnel.domains.v1"
    private static let accountProxiesKey = "mediatok.accounts.proxies.v1"
    private static let syncEd25519PrivKey = "mediatok.sync.v2.ed25519_priv.v1"
    private static let syncTofuKeysKey = "mediatok.sync.v2.tofu_pubkeys.v1"
    private static let syncMirrorKey = "mediatok.sync.v2.custom_mirror.v1"
    private static let dohEnabledKey = "mediatok.network.doh.enabled.v1"
    private static let dohProviderKey = "mediatok.network.doh.provider.v1"
    public static let vlessRunningPortDefaultsKey = "mediatok.vless.running_port.v1"
    public static let applyVpnUriNotification = Notification.Name("mediatok.vpn.apply_uri")

    private static let splitProxyLock = NSLock()
    private static var cachedProxyKey: String = ""
    private static var cachedProxySession: URLSession?
    private static let syncCryptoLock = NSLock()

    // MARK: - Keychain Secret Storage (VPN URI & Per-Account Proxies)

    private static let secretKeychainService = "org.mediatok.wave9.secrets"

    private static func keychainLoadData(account: String) -> Data? {
        return MTMediaTokCoreLogic.resilientSecretLoad(
            service: secretKeychainService,
            account: account,
            fallbackKey: "mediatok.wave9.secret.fb.\(account)"
        )
    }

    private static func keychainSaveData(_ data: Data?, account: String) {
        MTMediaTokCoreLogic.resilientSecretSave(
            data,
            service: secretKeychainService,
            account: account,
            fallbackKey: "mediatok.wave9.secret.fb.\(account)"
        )
    }

    // MARK: - #401 / #402 VPN Slot & Split Tunneling

    public static var customVpnUri: String {
        get {
            if let data = keychainLoadData(account: vpnConfigKey),
               let str = String(data: data, encoding: .utf8) {
                return str
            }
            if let legacy = UserDefaults.standard.string(forKey: vpnConfigKey), !legacy.isEmpty {
                keychainSaveData(Data(legacy.utf8), account: vpnConfigKey)
                UserDefaults.standard.removeObject(forKey: vpnConfigKey)
                return legacy
            }
            return ""
        }
        set {
            let clean = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            UserDefaults.standard.removeObject(forKey: vpnConfigKey)
            keychainSaveData(clean.isEmpty ? nil : Data(clean.utf8), account: vpnConfigKey)
        }
    }

    public static var isSplitTunnelEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: MTMediaTokWave9Tools.splitTunnelEnabledKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: MTMediaTokWave9Tools.splitTunnelEnabledKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: MTMediaTokWave9Tools.splitTunnelEnabledKey) }
    }

    public static var splitTunnelDomains: [String] {
        get {
            if let arr = UserDefaults.standard.stringArray(forKey: MTMediaTokWave9Tools.splitTunnelDomainsKey), !arr.isEmpty {
                return arr
            }
            return ["telegram.org", "t.me", "workers.dev", "catbox.moe", "files.catbox.moe", "ntfy.sh", "lrclib.net"]
        }
        set {
            UserDefaults.standard.set(newValue, forKey: MTMediaTokWave9Tools.splitTunnelDomainsKey)
        }
    }

    private static func clearCachedProxySessionLocked() {
        if let old = cachedProxySession {
            cachedProxySession = nil
            cachedProxyKey = ""
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5.0) {
                old.finishTasksAndInvalidate()
            }
        }
    }

    /// Returns a URLSession routed via the active local VLESS/Xray SOCKS5 loopback proxy
    /// when Split Tunneling matches the URL host, otherwise `URLSession.shared`.
    public static func urlSession(for url: URL) -> URLSession {
        guard MTMediaTokWave9Tools.isSplitTunnelEnabled,
              let host = url.host?.lowercased() else {
            splitProxyLock.lock()
            clearCachedProxySessionLocked()
            splitProxyLock.unlock()
            return URLSession.shared
        }
        let port = UserDefaults.standard.integer(forKey: MTMediaTokWave9Tools.vlessRunningPortDefaultsKey)
        guard (1024 ... 65535).contains(port),
              case let .socks5(proxyHost, proxyPort, username, password)? = MTNetwork.shared.proxyProvider?(),
              proxyHost == "127.0.0.1", proxyPort == port,
              let username, !username.isEmpty, let password, !password.isEmpty else {
            splitProxyLock.lock()
            clearCachedProxySessionLocked()
            splitProxyLock.unlock()
            return URLSession.shared
        }
        let matches = MTMediaTokWave9Tools.splitTunnelDomains.contains { domain in
            let d = domain.lowercased()
            return host == d || host.hasSuffix(".\(d)")
        }
        guard matches else {
            return URLSession.shared
        }
        let cacheKey = "\(proxyPort):\(username):\(password)"
        splitProxyLock.lock()
        defer { splitProxyLock.unlock() }
        if let existing = cachedProxySession, cachedProxyKey == cacheKey {
            return existing
        }
        if let old = cachedProxySession {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5.0) {
                old.finishTasksAndInvalidate()
            }
        }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.connectionProxyDictionary = [
            "SOCKSEnable": 1,
            "SOCKSProxy": proxyHost,
            "SOCKSPort": proxyPort,
            kCFStreamPropertySOCKSVersion as String: kCFStreamSocketSOCKSVersion5 as String,
            kCFStreamPropertySOCKSUser as String: username,
            kCFStreamPropertySOCKSPassword as String: password
        ]
        let session = URLSession(configuration: cfg)
        cachedProxyKey = cacheKey
        cachedProxySession = session
        return session
    }

    // MARK: - #417 DoH (DNS-over-HTTPS)

    public static var isDohEnabled: Bool {
        get { return UserDefaults.standard.bool(forKey: MTMediaTokWave9Tools.dohEnabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: MTMediaTokWave9Tools.dohEnabledKey) }
    }

    /// "cloudflare" or "google"
    public static var dohProvider: String {
        get { return UserDefaults.standard.string(forKey: MTMediaTokWave9Tools.dohProviderKey) ?? "cloudflare" }
        set { UserDefaults.standard.set(newValue, forKey: MTMediaTokWave9Tools.dohProviderKey) }
    }

    // MARK: - #495 / #409 MediaTok Sync v2 (Ed25519 Asymmetric Signature + TOFU + Backup Mirror)

    public static var customSyncMirrorUrl: String {
        get {
            return (UserDefaults.standard.string(forKey: MTMediaTokWave9Tools.syncMirrorKey) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        set {
            UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: MTMediaTokWave9Tools.syncMirrorKey)
        }
    }

    public static var customSyncMirrorBase: String {
        get { return MTMediaTokWave9Tools.customSyncMirrorUrl }
        set { MTMediaTokWave9Tools.customSyncMirrorUrl = newValue }
    }

    public static func customSyncMirrorURL(forTopic topic: String) -> URL? {
        let base = MTMediaTokWave9Tools.customSyncMirrorBase
        guard !base.isEmpty, base.hasPrefix("https://") else { return nil }
        let trimmed = base.hasSuffix("/") ? String(base.dropLast()) : base
        return URL(string: "\(trimmed)/\(topic)")
    }

    private static let syncKeychainService = "org.mediatok.sync.v2"

    private static func readKeychainData(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: MTMediaTokWave9Tools.syncKeychainService,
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

    private static func writeKeychainData(_ data: Data, account: String) -> Bool {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: MTMediaTokWave9Tools.syncKeychainService,
            kSecAttrAccount as String: account
        ]
        let updateAttrs: [String: Any] = [
            kSecValueData as String: data
        ]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, updateAttrs as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }
        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        return addStatus == errSecSuccess
    }

    private static func ensureEd25519Key(dialogId: Int64? = nil) -> Curve25519.Signing.PrivateKey {
        MTMediaTokWave9Tools.syncCryptoLock.lock()
        defer { MTMediaTokWave9Tools.syncCryptoLock.unlock() }

        let account: String
        let fallbackDefaultsKey: String
        if let dialogId, dialogId != 0 {
            account = "mediatok.sync.v2.ed25519.\(dialogId)"
            fallbackDefaultsKey = "\(MTMediaTokWave9Tools.syncEd25519PrivKey).\(dialogId)"
        } else {
            account = "mediatok.sync.v2.ed25519.default"
            fallbackDefaultsKey = MTMediaTokWave9Tools.syncEd25519PrivKey
        }

        let resolvedKey: Curve25519.Signing.PrivateKey
        if let raw = MTMediaTokWave9Tools.readKeychainData(account: account),
           let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) {
            resolvedKey = key
        } else if let b64 = UserDefaults.standard.string(forKey: fallbackDefaultsKey),
                  let raw = Data(base64Encoded: b64),
                  let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) {
            if MTMediaTokWave9Tools.writeKeychainData(raw, account: account) {
                UserDefaults.standard.removeObject(forKey: fallbackDefaultsKey)
            }
            resolvedKey = key
        } else {
            let key = Curve25519.Signing.PrivateKey()
            let raw = key.rawRepresentation
            if !MTMediaTokWave9Tools.writeKeychainData(raw, account: account) {
                UserDefaults.standard.set(raw.base64EncodedString(), forKey: fallbackDefaultsKey)
            }
            resolvedKey = key
        }

        // Pre-pin this device's own Ed25519 public key into the peer's TOFU keyset
        if let dialogId, dialogId != 0 {
            let keyId = "\(dialogId)"
            let ownPub = resolvedKey.publicKey.rawRepresentation.base64EncodedString()
            var pinnedMap = UserDefaults.standard.dictionary(forKey: MTMediaTokWave9Tools.syncTofuKeysKey) as? [String: String] ?? [:]
            var trusted = (pinnedMap[keyId] ?? "").split(separator: ",").map(String.init).filter { !$0.isEmpty }
            if !trusted.contains(ownPub) {
                trusted.insert(ownPub, at: 0)
                if trusted.count > 1 {
                    trusted = [ownPub]
                }
                pinnedMap[keyId] = trusted.joined(separator: ",")
                UserDefaults.standard.set(pinnedMap, forKey: MTMediaTokWave9Tools.syncTofuKeysKey)
            }
        }
        return resolvedKey
    }

    public static func syncOwnerPublicKeyBase64(dialogId: Int64? = nil) -> String {
        return MTMediaTokWave9Tools.ensureEd25519Key(dialogId: dialogId).publicKey.rawRepresentation.base64EncodedString()
    }

    public static func syncOwnerKeyFingerprint(dialogId: Int64? = nil) -> String {
        let pub = MTMediaTokWave9Tools.ensureEd25519Key(dialogId: dialogId).publicKey.rawRepresentation
        let digest = SHA256.hash(data: pub)
        return digest.prefix(6).map { String(format: "%02X", $0) }.joined(separator: ":")
    }

    public static func signSyncPayload(_ material: String, dialogId: Int64? = nil) -> String {
        return MTMediaTokWave9Tools.signSyncPayloadData(Data(material.utf8), dialogId: dialogId)
    }

    public static func signSyncPayloadData(_ data: Data, dialogId: Int64? = nil) -> String {
        let key = MTMediaTokWave9Tools.ensureEd25519Key(dialogId: dialogId)
        guard let sig = try? key.signature(for: data) else { return "" }
        return sig.base64EncodedString()
    }

    public static func signSyncV2Message(_ message: String, dialogId: Int64? = nil) -> (pubBase64: String, sigBase64: String)? {
        let key = MTMediaTokWave9Tools.ensureEd25519Key(dialogId: dialogId)
        let data = Data(message.utf8)
        guard let sig = try? key.signature(for: data) else {
            return nil
        }
        let pubBase64 = key.publicKey.rawRepresentation.base64EncodedString()
        let sigBase64 = sig.base64EncodedString()
        guard !pubBase64.isEmpty, !sigBase64.isEmpty else {
            return nil
        }
        return (pubBase64: pubBase64, sigBase64: sigBase64)
    }

    /// Verifies an incoming Sync v2 Ed25519 signature over canonical `Data` with multi-device TOFU keyset per `dialogId` (up to 4 devices: iOS + Windows + Android).
    public static func verifySyncSignatureData(dialogId: Int64, material: Data, signatureBase64: String, publicKeyBase64: String) -> Bool {
        guard !signatureBase64.isEmpty, !publicKeyBase64.isEmpty else {
            return false
        }
        guard let pubData = Data(base64Encoded: publicKeyBase64),
              let sigData = Data(base64Encoded: signatureBase64),
              let pubKey = try? Curve25519.Signing.PublicKey(rawRepresentation: pubData),
              pubKey.isValidSignature(sigData, for: material) else {
            return false
        }

        MTMediaTokWave9Tools.syncCryptoLock.lock()
        defer { MTMediaTokWave9Tools.syncCryptoLock.unlock() }

        let keyId = "\(dialogId)"
        var pinnedMap = UserDefaults.standard.dictionary(forKey: MTMediaTokWave9Tools.syncTofuKeysKey) as? [String: String] ?? [:]
        let existingRaw = pinnedMap[keyId] ?? ""
        let trustedKeys = existingRaw.split(separator: ",").map(String.init).filter { !$0.isEmpty }
        if trustedKeys.contains(publicKeyBase64) {
            return true
        }
        if trustedKeys.isEmpty {
            pinnedMap[keyId] = publicKeyBase64
            UserDefaults.standard.set(pinnedMap, forKey: MTMediaTokWave9Tools.syncTofuKeysKey)
            return true
        }
        return false
    }

    /// Verifies an incoming Sync v2 Ed25519 signature with TOFU (Trust On First Use) pinning per `dialogId`.
    /// Returns `true` for legacy unsigned payloads ONLY if no Ed25519 key was previously pinned for `dialogId`.
    public static func verifySyncSignature(dialogId: Int64, material: String, signatureBase64: String?, publicKeyBase64: String?) -> Bool {
        guard let sigB64 = signatureBase64, !sigB64.isEmpty,
              let pubB64 = publicKeyBase64, !pubB64.isEmpty else {
            MTMediaTokWave9Tools.syncCryptoLock.lock()
            defer { MTMediaTokWave9Tools.syncCryptoLock.unlock() }
            let keyId = "\(dialogId)"
            let pinnedMap = UserDefaults.standard.dictionary(forKey: MTMediaTokWave9Tools.syncTofuKeysKey) as? [String: String] ?? [:]
            // Reject unsigned updates if this peer already published an Ed25519-signed Sync v2 profile (downgrade protection)
            return pinnedMap[keyId] == nil
        }
        return MTMediaTokWave9Tools.verifySyncSignatureData(dialogId: dialogId, material: Data(material.utf8), signatureBase64: sigB64, publicKeyBase64: pubB64)
    }

    // MARK: - Registration

    public static func register() {
        MTChatScreenHooks.willSendText.register({ request, _ in
            return MTMediaTokWave9Tools.interceptCommands(request)
        }, order: 30)
        MTLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            MTMediaTokWave9Tools.maybeAutoCheckUpdatesOnLaunch(context: context)
        }, order: 55)
    }

    private static func interceptCommands(_ request: MTComposedTextRequest) -> Bool {
        let raw = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return false }
        let lower = raw.lowercased()

        if lower == ".dc" || lower == ".speedtest" || lower == ".ping" {
            request.replace(ChatTextInputState())
            MTMediaTokWave9Tools.presentDcSpeedtest(context: request.context)
            return true
        }
        if lower == ".vpn" || lower == ".network" {
            request.replace(ChatTextInputState())
            MTMediaTokWave9Tools.presentWave3NetworkHub(context: request.context)
            return true
        }
        if lower == ".update" || lower == ".sha256" {
            request.replace(ChatTextInputState())
            MTMediaTokWave9Tools.checkGitHubReleaseWithSha256(context: request.context)
            return true
        }
        return false
    }

    // MARK: - Wave 3 Network & Security Hub

    public static func presentWave3NetworkHub(context: AccountContext) {
        let controller = mtMakeNativeWave3NetworkHubController(context: context)
        mtPushNativeController(controller, context: context)
    }

    // MARK: - #406 / #415 DC1-DC5 Speedtest Launcher

    public static func presentDcSpeedtest(context: AccountContext) {
        DispatchQueue.main.async {
            let controller = mtMakeNativeDcSpeedtestController(context: context)
            mtPushNativeController(controller, context: context)
        }
    }

    // MARK: - #401 / #402 VPN Slot & Split Tunneling UI

    fileprivate static func presentVpnSlotSheet(context: AccountContext) {
        let hasUri = !MTMediaTokWave9Tools.customVpnUri.isEmpty
        let splitState = MTMediaTokWave9Tools.isSplitTunnelEnabled ? "ВКЛ" : "ВЫКЛ"
        let domainsCount = MTMediaTokWave9Tools.splitTunnelDomains.count
        mtPresentNativeActionSheet(
            context: context,
            title: "VPN-слот: \(hasUri ? "Конфиг задан" : "Не задан") · Split Tunneling: \(splitState) (\(domainsCount) доменов)",
            buttons: [
                ("Вставить ссылку/подписку VPN (VLESS/WG/URL)", false, {
                    mtPresentNativePrompt(
                        context: context,
                        title: "VPN-конфиг",
                        subtitle: "Поддерживается vless://, vmess://, ss://, wg:// или https:// подписка:",
                        value: MTMediaTokWave9Tools.customVpnUri,
                        placeholder: "vless://... или https://...",
                        characterLimit: 512,
                        apply: { raw in
                            let val = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                            MTMediaTokWave9Tools.customVpnUri = val
                            if !val.isEmpty {
                                NotificationCenter.default.post(name: MTMediaTokWave9Tools.applyVpnUriNotification, object: nil, userInfo: ["uri": val])
                            }
                            mtPresentNativeToast(context: context, text: val.isEmpty ? "VPN-слот очищен" : "VPN-конфиг сохранён")
                        }
                    )
                }),
                (MTMediaTokWave9Tools.isSplitTunnelEnabled ? "Выключить Split Tunneling" : "Включить Split Tunneling", false, {
                    MTMediaTokWave9Tools.isSplitTunnelEnabled.toggle()
                    mtPresentNativeToast(context: context, text: "Split Tunneling: \(MTMediaTokWave9Tools.isSplitTunnelEnabled ? "ВКЛ" : "ВЫКЛ")")
                }),
                ("Редактировать домены Split Tunneling", false, {
                    mtPresentNativePrompt(
                        context: context,
                        title: "Домены Split Tunneling",
                        subtitle: "Укажите домены через запятую:",
                        value: MTMediaTokWave9Tools.splitTunnelDomains.joined(separator: ", "),
                        placeholder: "telegram.org, catbox.moe, ntfy.sh",
                        characterLimit: 512,
                        apply: { raw in
                            let parsed = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                            if !parsed.isEmpty {
                                MTMediaTokWave9Tools.splitTunnelDomains = parsed
                                mtPresentNativeToast(context: context, text: "Сохранено доменов: \(parsed.count)")
                            }
                        }
                    )
                })
            ]
        )
    }

    // MARK: - #422 Per-Account Proxy Manager

    private static func loadAccountProxies() -> [String: String] {
        if let data = keychainLoadData(account: accountProxiesKey),
           let map = (try? JSONDecoder().decode([String: String].self, from: data)) {
            return map
        }
        if let legacy = UserDefaults.standard.dictionary(forKey: accountProxiesKey) as? [String: String], !legacy.isEmpty {
            saveAccountProxies(legacy)
            UserDefaults.standard.removeObject(forKey: accountProxiesKey)
            return legacy
        }
        return [:]
    }

    private static func saveAccountProxies(_ map: [String: String]) {
        UserDefaults.standard.removeObject(forKey: accountProxiesKey)
        if map.isEmpty {
            keychainSaveData(nil, account: accountProxiesKey)
        } else if let data = try? JSONEncoder().encode(map) {
            keychainSaveData(data, account: accountProxiesKey)
        }
    }

    fileprivate static func presentAccountProxyManager(context: AccountContext) {
        let _ = (context.sharedContext.activeAccountsWithInfo
            |> take(1)
            |> deliverOnMainQueue).startStandalone(next: { (_, accounts) in
                let proxies = MTMediaTokWave9Tools.loadAccountProxies()
                let buttons: [(String, Bool, () -> Void)] = accounts.map { acc in
                    let key = "\(acc.account.id.mt.rawValue)"
                    let title = acc.peer.debugDisplayTitle
                    let hasProxy = !(proxies[key]?.isEmpty ?? true)
                    let label = hasProxy ? "\(title) · Прокси задан" : title
                    return (label, false, {
                        mtPresentNativePrompt(
                            context: context,
                            title: "Прокси для \(title)",
                            subtitle: "Вставьте ссылку tg://proxy?server=... или host:port (оставьте пустым для удаления):",
                            value: proxies[key] ?? "",
                            placeholder: "tg://proxy?server=...&port=443&secret=...",
                            characterLimit: 256,
                            apply: { raw in
                                var updated = MTMediaTokWave9Tools.loadAccountProxies()
                                let val = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                                if val.isEmpty {
                                    updated.removeValue(forKey: key)
                                } else {
                                    updated[key] = val
                                }
                                MTMediaTokWave9Tools.saveAccountProxies(updated)
                                mtPresentNativeToast(context: context, text: val.isEmpty ? "Прокси удалён" : "Прокси привязан к \(title)")
                            }
                        )
                    })
                }
                mtPresentNativeActionSheet(
                    context: context,
                    title: "Прокси по аккаунтам (подключено: \(accounts.count))",
                    buttons: buttons
                )
            })
    }

    // MARK: - #423 Clone Settings & Profile to All Connected Accounts

    public static func cloneSettingsToAllAccounts(context: AccountContext) {
        let sourcePeerId = context.account.peerId
        let sourceAccountId = context.account.id.mt
        let sourceProfile = MTDiscordProfileStore.shared.profile(for: sourcePeerId)
        let sourceVisual = MTVisualProfileStore.shared.override(for: sourcePeerId.mtKey)
        let exportedSettings = MTSettingsStore.shared.exportData(accounts: [sourceAccountId])
        let _ = (context.sharedContext.activeAccountsWithInfo
            |> take(1)
            |> deliverOnMainQueue).startStandalone(next: { (_, accounts) in
                let others = accounts.filter { $0.account.peerId != sourcePeerId }
                guard !others.isEmpty else {
                    MTMediaTokWave5Tools.showToast(context: context, text: "Подключён только 1 аккаунт — клонировать некуда")
                    return
                }
                let targets: [(peerId: PeerId, accountId: MTAccountID)] = others.map { ($0.account.peerId, $0.account.id.mt) }
                DispatchQueue.global(qos: .userInitiated).async {
                    var clonedCount = 0
                    for target in targets {
                        let dstPeerId = target.peerId
                        let dstAccountId = target.accountId

                        // 1) Clone per-account MTSettingsStore settings
                        if let diff = try? MTSettingsStore.shared.importPreview(exportedSettings, accountMapping: [sourceAccountId: dstAccountId]) {
                            MTSettingsStore.shared.applyImport(diff)
                        }

                        // 2) Clone visual profile override (bio/name/badge/worn gift), preserving destination's own local/remote avatar
                        if var cleanVisual = sourceVisual {
                            let existingDst = MTVisualProfileStore.shared.override(for: dstPeerId.mtKey)
                            cleanVisual.avatarFileName = existingDst?.avatarFileName ?? ""
                            cleanVisual.avatarWidth = existingDst?.avatarWidth ?? 0
                            cleanVisual.avatarHeight = existingDst?.avatarHeight ?? 0
                            cleanVisual.avatarFileId = existingDst?.avatarFileId ?? 0
                            cleanVisual.avatarVideoFileName = existingDst?.avatarVideoFileName ?? ""
                            cleanVisual.avatarVideoFileId = existingDst?.avatarVideoFileId ?? 0
                            cleanVisual.remotePhotoUrl = existingDst?.remotePhotoUrl ?? ""
                            cleanVisual.remoteVideoUrl = existingDst?.remoteVideoUrl ?? ""
                            cleanVisual.remoteUpdatedAt = existingDst?.remoteUpdatedAt ?? 0
                            MTVisualProfileStore.shared.setOverride(cleanVisual, for: dstPeerId.mtKey)
                        }

                        // 3) Deep-copy Discord profile + duplicate media files so accounts never share/delete each other's files
                        if let sourceProfile {
                            var copy = sourceProfile
                            copy.bannerFileName = ""
                            if let bannerUrl = MTDiscordProfileStore.shared.bannerFileURL(for: sourceProfile),
                               let data = try? Data(contentsOf: bannerUrl),
                               let newBanner = MTDiscordProfileStore.shared.saveBannerData(data, for: dstPeerId) {
                                copy.bannerFileName = newBanner
                            }
                            copy.musicFileName = ""
                            if sourceProfile.musicPlaylist.isEmpty,
                               let musicUrl = MTDiscordProfileStore.shared.musicFileURL(for: sourceProfile),
                               let data = try? Data(contentsOf: musicUrl),
                               let newMusic = MTDiscordProfileStore.shared.saveMusicData(data, ext: musicUrl.pathExtension, for: dstPeerId) {
                                copy.musicFileName = newMusic
                            }
                            copy.voiceBioFileName = ""
                            if let vbioUrl = MTDiscordProfileStore.shared.voiceBioFileURL(for: sourceProfile),
                               let data = try? Data(contentsOf: vbioUrl),
                               let newVbio = MTDiscordProfileStore.shared.saveVoiceBioData(data, ext: vbioUrl.pathExtension, for: dstPeerId) {
                                copy.voiceBioFileName = newVbio
                            }
                            var clonedTracks: [MTProfileTrack] = []
                            for track in sourceProfile.musicPlaylist {
                                var tCopy = track
                                tCopy.fileName = ""
                                if let tUrl = MTDiscordProfileStore.shared.trackFileURL(track),
                                   let tData = try? Data(contentsOf: tUrl),
                                   let newTrackFile = MTDiscordProfileStore.shared.saveMusicData(tData, ext: tUrl.pathExtension, for: dstPeerId) {
                                    tCopy.fileName = newTrackFile
                                }
                                clonedTracks.append(tCopy)
                            }
                            copy.musicPlaylist = clonedTracks
                            copy.updatedAt = Int64(Date().timeIntervalSince1970)
                            MTDiscordProfileStore.shared.setProfile(copy, for: dstPeerId, publishGlobally: false)
                            clonedCount += 1
                        }
                    }
                    let finalClonedCount = clonedCount
                    DispatchQueue.main.async {
                        MTMediaTokWave5Tools.showToast(context: context, text: "Настройки, медиа и профиль клонированы на \(targets.count) акк. (профилей: \(finalClonedCount))")
                    }
                }
            })
    }

    // MARK: - #495 / #409 MediaTok Sync v2 UI

    fileprivate static func presentSyncV2Sheet(context: AccountContext) {
        let ownDialogId = context.account.peerId.id._internalGetInt64Value()
        let fp = MTMediaTokWave9Tools.syncOwnerKeyFingerprint(dialogId: ownDialogId)
        let mirror = MTMediaTokWave9Tools.customSyncMirrorUrl.isEmpty ? "Cloudflare R2 CDN (по умолчанию)" : MTMediaTokWave9Tools.customSyncMirrorUrl
        mtPresentNativePrompt(
            context: context,
            title: "MediaTok Sync v2 (Ed25519)",
            subtitle: "Ключ владельца: \(fp) · Сервер Sync v2: \(mirror). Укажите свой домен Sync v2 (https://sync.domain.com) или оставьте пустым:",
            value: MTMediaTokWave9Tools.customSyncMirrorUrl,
            placeholder: "https://sync.my-domain.com",
            characterLimit: 256,
            apply: { raw in
                let val = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                MTMediaTokWave9Tools.customSyncMirrorUrl = val
                mtPresentNativeToast(context: context, text: val.isEmpty ? "Используется стандартный сервер Sync v2" : "Сервер Sync v2 сохранён")
            }
        )
    }

    // MARK: - #417 DoH (DNS-over-HTTPS) UI & Live Test

    fileprivate static func presentDohSheet(context: AccountContext) {
        let st = MTMediaTokWave9Tools.isDohEnabled ? "ВКЛ (\(MTMediaTokWave9Tools.dohProvider))" : "ВЫКЛ"
        mtPresentNativeActionSheet(
            context: context,
            title: "DNS-over-HTTPS (DoH) · Статус: \(st)",
            buttons: [
                (MTMediaTokWave9Tools.isDohEnabled ? "Выключить DoH" : "Включить DoH", false, {
                    MTMediaTokWave9Tools.isDohEnabled.toggle()
                    mtPresentNativeToast(context: context, text: "DoH: \(MTMediaTokWave9Tools.isDohEnabled ? "ВКЛ" : "ВЫКЛ")")
                }),
                ("Провайдер: Cloudflare (1.1.1.1)", false, {
                    MTMediaTokWave9Tools.isDohEnabled = true
                    MTMediaTokWave9Tools.dohProvider = "cloudflare"
                    mtPresentNativeToast(context: context, text: "DoH: Cloudflare 1.1.1.1")
                }),
                ("Провайдер: Google (8.8.8.8)", false, {
                    MTMediaTokWave9Tools.isDohEnabled = true
                    MTMediaTokWave9Tools.dohProvider = "google"
                    mtPresentNativeToast(context: context, text: "DoH: Google 8.8.8.8")
                }),
                ("Проверить резолвинг catbox.moe через DoH", false, {
                    MTMediaTokWave9Tools.testDohResolve(host: "catbox.moe", context: context)
                })
            ]
        )
    }

    private static func testDohResolve(host: String, context: AccountContext) {
        let endpoint = MTMediaTokWave9Tools.dohProvider == "google"
            ? "https://dns.google/resolve?name=\(host)&type=A"
            : "https://cloudflare-dns.com/dns-query?name=\(host)&type=A"
        guard let url = URL(string: endpoint) else { return }
        var req = URLRequest(url: url, timeoutInterval: 8.0)
        req.setValue("application/dns-json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: req) { data, _, _ in
            DispatchQueue.main.async {
                guard let data,
                      let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                      let answers = json["Answer"] as? [[String: Any]],
                      let ip = answers.first(where: { ($0["type"] as? Int) == 1 })?["data"] as? String else {
                    mtPresentNativeToast(context: context, text: "DoH: не удалось разрешить \(host)")
                    return
                }
                mtPresentNativeToast(context: context, text: "DoH (\(MTMediaTokWave9Tools.dohProvider)): \(host) → \(ip)")
            }
        }.resume()
    }

    // MARK: - #420 / #421 Clean Native Update Center & Instant Launch Auto-Updater

    public static let esignSourceUrl = "https://github.com/existentialconflicts/MediaTok-iOS/releases/latest/download/apps.json"
    private static let autoUpdateEnabledKey = "mt_ios_auto_update_enabled"
    private static let otaManifestUrlAccount = "ota_manifest_url"
    private static var didScheduleLaunchCheck = false

    public struct MTReleaseInfo: Equatable {
        public let tag: String
        public let remoteBuild: Int
        public let sizeMB: String
        public let downloadUrl: String
        public let notes: String
    }

    private static func isValidOtaHttpsUrl(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty else {
            return false
        }
        return true
    }

    public static var otaManifestUrl: String {
        get {
            let bundledRaw = (Bundle.main.object(forInfoDictionaryKey: "MTOtaManifestURL") as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let bundledValid = isValidOtaHttpsUrl(bundledRaw) ? bundledRaw : ""
            if let data = keychainLoadData(account: otaManifestUrlAccount),
               let str = String(data: data, encoding: .utf8) {
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                if isValidOtaHttpsUrl(trimmed) {
                    // Auto-migrate stale legacy Worker host to freshly bundled OTA host
                    if trimmed.contains("ownermediatok.workers.dev") && !bundledValid.isEmpty && !bundledValid.contains("ownermediatok.workers.dev") {
                        keychainSaveData(Data(bundledValid.utf8), account: otaManifestUrlAccount)
                        return bundledValid
                    }
                    return trimmed
                }
            }
            if !bundledValid.isEmpty {
                return bundledValid
            }
            return ""
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                keychainSaveData(nil, account: otaManifestUrlAccount)
                return
            }
            guard isValidOtaHttpsUrl(trimmed) else { return }
            keychainSaveData(Data(trimmed.utf8), account: otaManifestUrlAccount)
        }
    }

    public static var isAutoUpdateEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: autoUpdateEnabledKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: autoUpdateEnabledKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: autoUpdateEnabledKey)
        }
    }

    static var currentAppVersion: String {
        if let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String, !v.isEmpty {
            return v
        }
        return "13.5"
    }

    static var currentBuildString: String {
        if let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String, !b.isEmpty {
            return b
        }
        return MTMediaTokWave7Tools.currentBuildNumber
    }

    static var currentBuildInt: Int {
        return Int(currentBuildString) ?? Int(MTMediaTokWave7Tools.currentBuildNumber) ?? 0
    }

    static func parseAppVersion(from tag: String) -> String {
        guard let range = tag.range(of: "^ios-v(.+)-b\\d+$", options: .regularExpression) else {
            return currentAppVersion
        }
        let inner = tag[range].dropFirst(5)
        if let dashIdx = inner.lastIndex(of: "-") {
            let ver = String(inner[..<dashIdx])
            if !ver.isEmpty { return ver }
        }
        return currentAppVersion
    }

    private static func parseBuildNumber(from tag: String) -> Int {
        guard let range = tag.range(of: "-b(\\d+)$", options: .regularExpression) else {
            return 0
        }
        let digits = tag[range].dropFirst(2)
        return Int(digits) ?? 0
    }

    private static func cleanReleaseNotes(_ raw: String, maxLines: Int = 8) -> String {
        let lines = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
            .map { line -> String in
                var s = line.trimmingCharacters(in: .whitespaces)
                while s.hasPrefix("#") { s.removeFirst() }
                s = s.trimmingCharacters(in: .whitespaces)
                s = s.replacingOccurrences(of: "**", with: "")
                s = s.replacingOccurrences(of: "`", with: "")
                if s.hasPrefix("- ") || s.hasPrefix("* ") {
                    s = "• " + String(s.dropFirst(2))
                }
                return s
            }
            .filter { !$0.isEmpty && !$0.hasPrefix("SHA256") && !$0.hasPrefix("http") }
        if lines.isEmpty {
            return "Улучшения стабильности, скорости и новые возможности MediaTok."
        }
        return lines.prefix(maxLines).joined(separator: "\n")
    }

    private static func parseAppsJsonRelease(_ data: Data) -> MTReleaseInfo? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let apps = json["apps"] as? [[String: Any]],
              let app = apps.first else {
            return nil
        }
        let latestVersion = (app["versions"] as? [[String: Any]])?.first
        let versionStr = (latestVersion?["version"] as? String) ?? (app["version"] as? String) ?? ""
        let downloadUrl = (latestVersion?["downloadURL"] as? String) ?? (app["downloadURL"] as? String) ?? ""
        let buildStr = (latestVersion?["buildVersion"] as? String) ?? ""
        var remoteBuild = Int(buildStr) ?? 0
        if remoteBuild == 0 {
            if let lastDot = versionStr.lastIndex(of: "."),
               let parsedFromVer = Int(versionStr[versionStr.index(after: lastDot)...]) {
                remoteBuild = parsedFromVer
            }
        }
        if remoteBuild == 0, !downloadUrl.isEmpty {
            for part in downloadUrl.components(separatedBy: "/") {
                let b = parseBuildNumber(from: part)
                if b > 0 {
                    remoteBuild = b
                    break
                }
            }
        }
        guard remoteBuild > 0 else {
            return nil
        }
        var tag = ""
        if !downloadUrl.isEmpty,
           let marker = downloadUrl.range(of: "/releases/download/") {
            let afterMarker = downloadUrl[marker.upperBound...]
            if let slashIdx = afterMarker.firstIndex(of: "/") {
                tag = String(afterMarker[..<slashIdx])
            }
        }
        if tag.isEmpty {
            let appVer: String
            if let lastDot = versionStr.lastIndex(of: "."),
               Int(versionStr[versionStr.index(after: lastDot)...]) == remoteBuild {
                appVer = String(versionStr[..<lastDot])
            } else {
                appVer = versionStr.isEmpty ? currentAppVersion : versionStr
            }
            tag = "ios-v\(appVer)-b\(remoteBuild)"
        }
        let sizeBytes = (latestVersion?["size"] as? NSNumber)?.int64Value ?? (app["size"] as? NSNumber)?.int64Value ?? 0
        let sizeMB = sizeBytes > 0
            ? String(format: "%.1f МБ", Double(sizeBytes) / 1_048_576.0)
            : "—"
        let rawBody = (latestVersion?["localizedDescription"] as? String)
            ?? (app["versionDescription"] as? String)
            ?? (app["localizedDescription"] as? String)
            ?? ""
        return MTReleaseInfo(
            tag: tag,
            remoteBuild: remoteBuild,
            sizeMB: sizeMB,
            downloadUrl: downloadUrl,
            notes: cleanReleaseNotes(rawBody)
        )
    }

    private static func fetchLatestReleaseFromAppsJson(completion: @escaping (MTReleaseInfo?) -> Void) {
        guard let url = URL(string: esignSourceUrl) else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 10.0)
        req.setValue("MediaTok-iOS/\(currentBuildString)", forHTTPHeaderField: "User-Agent")
        urlSession(for: url).dataTask(with: req) { data, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let parsed: MTReleaseInfo?
            if error == nil, (200 ..< 300).contains(status), let data {
                parsed = parseAppsJsonRelease(data)
            } else {
                parsed = nil
            }
            DispatchQueue.main.async {
                completion(parsed)
            }
        }.resume()
    }

    private static func otaMetaJsonUrl(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidOtaHttpsUrl(trimmed),
              var comps = URLComponents(string: trimmed) else {
            return nil
        }
        var trimmedPath = comps.path
        while trimmedPath.hasSuffix("/") {
            trimmedPath.removeLast()
        }
        if let range = trimmedPath.range(of: "/manifest.plist", options: [.backwards]) {
            let prefix = String(trimmedPath[..<range.lowerBound])
            comps.path = "\(prefix)/meta.json"
        } else if let range = trimmedPath.range(of: "/install", options: [.backwards]) {
            let prefix = String(trimmedPath[..<range.lowerBound])
            comps.path = "\(prefix)/meta.json"
        } else {
            comps.path = "/meta.json"
        }
        comps.fragment = nil
        return comps.url
    }

    private static func parseOtaMetaJsonRelease(_ data: Data) -> MTReleaseInfo? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }
        let payload = (root["ios"] as? [String: Any]) ?? root
        let versionStr = ((payload["version"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawTag = ((payload["tag"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        var remoteBuild = 0
        if let n = payload["build"] as? NSNumber {
            remoteBuild = n.intValue
        } else if let s = payload["build"] as? String {
            let cleaned = s.trimmingCharacters(in: .whitespacesAndNewlines)
            let digits = (cleaned.hasPrefix("b") || cleaned.hasPrefix("B")) ? String(cleaned.dropFirst()) : cleaned
            remoteBuild = Int(digits) ?? 0
        }
        if remoteBuild <= 0, !rawTag.isEmpty {
            remoteBuild = parseBuildNumber(from: rawTag)
        }
        if remoteBuild <= 0, let lastDot = versionStr.lastIndex(of: "."),
           let parsedFromVer = Int(versionStr[versionStr.index(after: lastDot)...]) {
            remoteBuild = parsedFromVer
        }
        guard remoteBuild > 0 else {
            return nil
        }

        let resolvedAppVer: String
        if !versionStr.isEmpty {
            if let lastDot = versionStr.lastIndex(of: "."),
               Int(versionStr[versionStr.index(after: lastDot)...]) == remoteBuild {
                resolvedAppVer = String(versionStr[..<lastDot])
            } else {
                resolvedAppVer = versionStr
            }
        } else if !rawTag.isEmpty {
            resolvedAppVer = parseAppVersion(from: rawTag)
        } else {
            resolvedAppVer = currentAppVersion
        }

        let resolvedTag: String
        if !rawTag.isEmpty, rawTag.range(of: "^ios-v.+\\-b\\d+$", options: .regularExpression) != nil {
            resolvedTag = rawTag
        } else {
            resolvedTag = "ios-v\(resolvedAppVer)-b\(remoteBuild)"
        }

        let sizeMB: String
        if let sizeNum = payload["size"] as? NSNumber {
            let bytes = sizeNum.int64Value
            sizeMB = bytes > 0 ? String(format: "%.1f МБ", Double(bytes) / 1_048_576.0) : "—"
        } else if let sizeStr = (payload["size"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !sizeStr.isEmpty {
            if let bytes = Int64(sizeStr), bytes > 0 {
                sizeMB = String(format: "%.1f МБ", Double(bytes) / 1_048_576.0)
            } else {
                sizeMB = sizeStr
            }
        } else {
            sizeMB = "—"
        }

        let rawNotes: String
        if let notesArr = payload["notes"] as? [String] {
            rawNotes = notesArr.joined(separator: "\n")
        } else {
            rawNotes = (payload["notes"] as? String) ?? (payload["body"] as? String) ?? ""
        }
        let downloadUrl = (payload["downloadUrl"] as? String) ?? (payload["download_url"] as? String) ?? ""
        return MTReleaseInfo(
            tag: resolvedTag,
            remoteBuild: remoteBuild,
            sizeMB: sizeMB,
            downloadUrl: downloadUrl,
            notes: cleanReleaseNotes(rawNotes)
        )
    }

    private static func fetchLatestReleaseFromGitHub(completion: @escaping (MTReleaseInfo?) -> Void) {
        guard let url = URL(string: "https://api.github.com/repos/existentialconflicts/MediaTok-iOS/releases/latest") else {
            fetchLatestReleaseFromAppsJson(completion: completion)
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 10.0)
        req.setValue("MediaTok-iOS/\(currentBuildString)", forHTTPHeaderField: "User-Agent")
        urlSession(for: url).dataTask(with: req) { data, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if error == nil,
               (200 ..< 300).contains(status),
               let data,
               let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
               let tag = json["tag_name"] as? String {
                let remoteBuild = parseBuildNumber(from: tag)
                let assets = (json["assets"] as? [[String: Any]]) ?? []
                let ipa = assets.first(where: { (($0["name"] as? String) ?? "").hasSuffix(".ipa") })
                let sizeBytes = (ipa?["size"] as? NSNumber)?.int64Value ?? 0
                let sizeMB = sizeBytes > 0
                    ? String(format: "%.1f МБ", Double(sizeBytes) / 1_048_576.0)
                    : "—"
                let downloadUrl = (ipa?["browser_download_url"] as? String) ?? ""
                let rawBody = (json["body"] as? String) ?? ""
                let parsed = MTReleaseInfo(
                    tag: tag,
                    remoteBuild: remoteBuild,
                    sizeMB: sizeMB,
                    downloadUrl: downloadUrl,
                    notes: cleanReleaseNotes(rawBody)
                )
                DispatchQueue.main.async {
                    completion(parsed)
                }
                return
            }
            fetchLatestReleaseFromAppsJson(completion: completion)
        }.resume()
    }

    private static func fetchLatestRelease(completion: @escaping (MTReleaseInfo?) -> Void) {
        let configuredOta = otaManifestUrl
        if !configuredOta.isEmpty, let metaUrl = otaMetaJsonUrl(from: configuredOta) {
            var req = URLRequest(url: metaUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10.0)
            req.setValue("MediaTok-iOS/\(currentBuildString)", forHTTPHeaderField: "User-Agent")
            urlSession(for: metaUrl).dataTask(with: req) { data, response, error in
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if error == nil,
                   (200 ..< 300).contains(status),
                   let data,
                   let parsed = parseOtaMetaJsonRelease(data) {
                    DispatchQueue.main.async {
                        completion(parsed)
                    }
                    return
                }
                // Silent fallback without logging token-bearing URL or error details
                fetchLatestReleaseFromGitHub(completion: completion)
            }.resume()
            return
        }
        fetchLatestReleaseFromGitHub(completion: completion)
    }

    private static func normalizedOtaManifestUrl(_ raw: String) -> String {
        guard var comps = URLComponents(string: raw) else {
            return raw
        }
        var trimmedPath = comps.path
        while trimmedPath.hasSuffix("/") {
            trimmedPath.removeLast()
        }
        if trimmedPath == "/install" || trimmedPath.hasSuffix("/install") {
            let prefix = String(trimmedPath.dropLast("/install".count))
            comps.path = "\(prefix)/manifest.plist"
        } else if trimmedPath.isEmpty {
            comps.path = "/manifest.plist"
        }
        return comps.string ?? raw
    }

    public static func openPrivateOtaInstall(context: AccountContext) {
        let raw = otaManifestUrl
        guard !raw.isEmpty, raw.lowercased().hasPrefix("https://") else {
            presentOtaLinkPrompt(context: context)
            return
        }
        let manifest = normalizedOtaManifestUrl(raw)
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=?+#")
        let encoded = manifest.addingPercentEncoding(withAllowedCharacters: allowed) ?? manifest
        guard let itmsUrl = URL(string: "itms-services://?action=download-manifest&url=\(encoded)") else {
            mtPresentNativeToast(context: context, text: "Некорректная ссылка обновления")
            return
        }
        UIApplication.shared.open(itmsUrl, options: [:]) { opened in
            if !opened {
                mtPresentNativeToast(context: context, text: "Не удалось запустить системную установку")
            }
        }
    }

    private static func performUpdateAction(context: AccountContext, downloadUrl: String) {
        if !otaManifestUrl.isEmpty {
            openPrivateOtaInstall(context: context)
        } else if !downloadUrl.isEmpty {
            openEsignInstallIpa(context: context, downloadUrl: downloadUrl)
        } else {
            presentOtaLinkPrompt(context: context)
        }
    }

    private static func presentOtaLinkPrompt(context: AccountContext, onUpdated: (() -> Void)? = nil) {
        mtPresentNativePrompt(
            context: context,
            title: "Прямое обновление",
            subtitle: "Вставьте личную HTTPS-ссылку обновления. Она хранится только в Keychain на вашем устройстве:",
            value: otaManifestUrl,
            placeholder: "https://…/manifest.plist?key=…",
            apply: { value in
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    otaManifestUrl = ""
                    mtPresentNativeToast(context: context, text: "Ссылка обновления удалена")
                    onUpdated?()
                    return
                }
                guard isValidOtaHttpsUrl(trimmed) else {
                    mtPresentNativeToast(context: context, text: "Нужна корректная HTTPS-ссылка (https://...)")
                    return
                }
                otaManifestUrl = trimmed
                mtPresentNativeToast(context: context, text: "Прямое обновление подключено")
                onUpdated?()
            }
        )
    }

    public static func presentOtaSettingsSheet(context: AccountContext) {
        presentUpdateCenter(context: context)
    }

    public static func openEsignAddSource(context: AccountContext) {
        UIPasteboard.general.string = esignSourceUrl
        let candidates = [
            "enq-app://source/\(esignSourceUrl)",
            "esign://source/\(esignSourceUrl)"
        ]
        func tryOpen(_ idx: Int) {
            guard idx < candidates.count, let url = URL(string: candidates[idx]) else {
                mtPresentNativeToast(context: context, text: "Ссылка источника скопирована")
                return
            }
            UIApplication.shared.open(url, options: [:]) { opened in
                if !opened {
                    tryOpen(idx + 1)
                }
            }
        }
        tryOpen(0)
    }

    public static func openEsignInstallIpa(context: AccountContext, downloadUrl: String) {
        let trimmed = downloadUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = URL(string: trimmed),
              let scheme = parsed.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              let host = parsed.host, !host.isEmpty else {
            mtPresentNativeToast(context: context, text: "Некорректная ссылка на обновление")
            return
        }
        UIPasteboard.general.string = trimmed
        let candidates = [
            "enq-app://install/\(trimmed)",
            "esign://install/\(trimmed)",
            trimmed
        ]
        func tryOpen(_ idx: Int) {
            guard idx < candidates.count, let url = URL(string: candidates[idx]) else {
                mtPresentNativeToast(context: context, text: "Ссылка на обновление скопирована")
                return
            }
            UIApplication.shared.open(url, options: [:]) { opened in
                if !opened {
                    tryOpen(idx + 1)
                }
            }
        }
        tryOpen(0)
    }

    public static func presentUpdateCenter(context: AccountContext, from sourceController: ViewController? = nil, initialInfo: MTReleaseInfo? = nil) {
        struct UpdateScreenState: Equatable {
            var isChecking: Bool
            var info: MTReleaseInfo?
            var failed: Bool
            var autoCheck: Bool
            var directConfigured: Bool
        }

        let initialState = UpdateScreenState(
            isChecking: initialInfo == nil,
            info: initialInfo,
            failed: false,
            autoCheck: isAutoUpdateEnabled,
            directConfigured: !otaManifestUrl.isEmpty
        )
        let statePromise = ValuePromise<UpdateScreenState>(initialState, ignoreRepeated: false)
        let stateAtom = Atomic<UpdateScreenState>(value: initialState)

        func updateState(_ mutate: @escaping (inout UpdateScreenState) -> Void) {
            let next = stateAtom.modify { s in
                var copy = s
                mutate(&copy)
                return copy
            }
            statePromise.set(next)
        }

        func reloadRelease() {
            updateState {
                $0.isChecking = true
                $0.failed = false
            }
            fetchLatestRelease { info in
                updateState {
                    $0.isChecking = false
                    $0.info = info
                    $0.failed = (info == nil)
                    $0.directConfigured = !otaManifestUrl.isEmpty
                }
            }
        }

        let localBuild = currentBuildInt

        let modelSignal: Signal<MTNativeScreenModel, NoError> = statePromise.get()
        |> map { st in
            var model = MTNativeScreenModel(title: "Обновление")
            let remoteBuild = st.info?.remoteBuild ?? 0
            let hasNew = remoteBuild > localBuild
            let sizeText = st.info?.sizeMB ?? "—"

            let statusLabel: String
            if st.isChecking {
                statusLabel = "Проверка…"
            } else if st.failed {
                statusLabel = "Нет связи"
            } else if hasNew {
                statusLabel = "b\(remoteBuild) · \(sizeText)"
            } else {
                statusLabel = "Актуальная"
            }

            var mainSection: [MTNativeRow] = [
                .init(id: "u_hdr", kind: .header("MediaTok")),
                .init(id: "u_cur", kind: .disclosure(
                    title: "Текущая версия",
                    label: "\(currentAppVersion) (b\(localBuild))",
                    icon: .system("checkmark.seal.fill"),
                    enabled: true
                )),
                .init(id: "u_status", kind: .disclosure(
                    title: hasNew ? "Доступна версия" : "Состояние",
                    label: statusLabel,
                    icon: .system(hasNew ? "sparkles" : "arrow.down.circle"),
                    enabled: true
                ))
            ]

            if let info = st.info {
                mainSection.append(.init(
                    id: "u_about",
                    kind: .disclosure(
                        title: "Об обновлении",
                        label: "b\(info.remoteBuild)",
                        icon: .system("info.circle"),
                        enabled: true
                    )
                ))
            }

            if hasNew {
                mainSection.append(.init(
                    id: "u_install",
                    kind: .action(
                        title: "Обновить до b\(remoteBuild)",
                        destructive: false,
                        enabled: !st.isChecking
                    )
                ))
            } else {
                mainSection.append(.init(
                    id: "u_recheck",
                    kind: .action(
                        title: st.isChecking ? "Проверка…" : "Проверить обновления",
                        destructive: false,
                        enabled: !st.isChecking
                    )
                ))
                if st.directConfigured {
                    mainSection.append(.init(
                        id: "u_reinstall",
                        kind: .action(
                            title: "Переустановить через OTA",
                            destructive: false,
                            enabled: !st.isChecking
                        )
                    ))
                }
            }

            let footerText: String
            if hasNew {
                footerText = "Нажмите «Обновить», чтобы установить новую версию поверх текущей без потери чатов и настроек."
            } else if st.isChecking {
                footerText = "Проверяем наличие новой версии MediaTok…"
            } else if st.failed {
                footerText = "Не удалось связаться с сервером обновлений. Проверьте подключение и попробуйте снова."
            } else {
                footerText = "Установлена последняя версия MediaTok. Нажмите «Об обновлении», чтобы посмотреть список изменений."
            }
            mainSection.append(.init(id: "u_ftr", kind: .footer(footerText)))
            model.sections.append(mainSection)

            model.sections.append([
                .init(id: "p_hdr", kind: .header("Параметры")),
                .init(id: "p_auto", kind: .toggle(title: "Проверять при запуске", value: st.autoCheck, enabled: true)),
                .init(id: "p_direct", kind: .disclosure(
                    title: "Прямое обновление",
                    label: st.directConfigured ? "Подключено" : "Настроить",
                    icon: .system("lock.shield"),
                    enabled: true
                )),
                .init(id: "p_check_now", kind: .action(title: "Проверить сейчас", destructive: false, enabled: !st.isChecking))
            ])

            let showAboutDetails: () -> Void = {
                guard let info = st.info else {
                    mtPresentNativeToast(context: context, text: "Сведения об обновлении ещё загружаются")
                    return
                }
                let remoteVer = parseAppVersion(from: info.tag)
                let header = "MediaTok \(remoteVer) (b\(info.remoteBuild)) · \(info.sizeMB)\n\n"
                mtPresentNativeAlert(
                    context: context,
                    title: "Что нового в b\(info.remoteBuild)",
                    text: header + info.notes,
                    confirmTitle: hasNew ? "Обновить" : nil,
                    confirmAction: hasNew ? {
                        performUpdateAction(context: context, downloadUrl: info.downloadUrl)
                    } : nil
                )
            }

            model.tap["u_cur"] = showAboutDetails
            model.tap["u_status"] = showAboutDetails
            model.tap["u_about"] = showAboutDetails
            model.tap["u_install"] = {
                performUpdateAction(context: context, downloadUrl: st.info?.downloadUrl ?? "")
            }
            model.tap["u_reinstall"] = {
                mtPresentNativeAlert(
                    context: context,
                    title: "Переустановить текущую версию?",
                    text: "Установлена актуальная сборка MediaTok \(currentAppVersion) (b\(localBuild)). Запустить системную OTA-установку заново?",
                    confirmTitle: "Переустановить",
                    confirmAction: {
                        openPrivateOtaInstall(context: context)
                    }
                )
            }
            model.tap["u_recheck"] = {
                reloadRelease()
            }
            model.tap["p_check_now"] = {
                reloadRelease()
            }
            model.toggle["p_auto"] = { enabled in
                isAutoUpdateEnabled = enabled
                updateState { $0.autoCheck = enabled }
            }
            model.tap["p_direct"] = {
                presentOtaLinkPrompt(context: context) {
                    updateState { $0.directConfigured = !otaManifestUrl.isEmpty }
                }
            }
            return model
        }

        let controller = mtMakeNativeListController(context: context, model: modelSignal)
        mtPushNativeController(controller, context: context, from: sourceController)
        if initialInfo == nil {
            reloadRelease()
        }
    }

    public static func checkGitHubReleaseWithSha256(context: AccountContext, silentIfUpToDate: Bool = false) {
        if !silentIfUpToDate {
            presentUpdateCenter(context: context)
            return
        }
        fetchLatestRelease { info in
            guard let info else { return }
            let localBuild = currentBuildInt
            guard info.remoteBuild > localBuild else { return }
            let shortNotes = cleanReleaseNotes(info.notes, maxLines: 5)
            let remoteVer = parseAppVersion(from: info.tag)
            mtPresentNativeAlert(
                context: context,
                title: "Доступно обновление",
                text: "MediaTok \(remoteVer) (b\(info.remoteBuild)) · \(info.sizeMB)\n\n\(shortNotes)",
                confirmTitle: "Обновить",
                confirmAction: {
                    performUpdateAction(context: context, downloadUrl: info.downloadUrl)
                }
            )
        }
    }

    public static func maybeAutoCheckUpdatesOnLaunch(context: AccountContext) {
        guard isAutoUpdateEnabled else { return }
        splitProxyLock.lock()
        guard !didScheduleLaunchCheck else {
            splitProxyLock.unlock()
            return
        }
        didScheduleLaunchCheck = true
        splitProxyLock.unlock()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            checkGitHubReleaseWithSha256(context: context, silentIfUpToDate: true)
        }
    }
}

// MARK: - Native Wave 3 Network & Security Hub Controller

private func mtMakeNativeWave3NetworkHubController(context: AccountContext) -> ViewController {
    let modelSignal: Signal<MTNativeScreenModel, NoError> = .single(0)
    |> map { _ in
        var model = MTNativeScreenModel(title: "Сеть, VPN и Синхронизация")
        let dcId = context.account.network.datacenterId
        let ownDialogId = context.account.peerId.id._internalGetInt64Value()
        let vpnLabel = MTMediaTokWave9Tools.customVpnUri.isEmpty ? "Свободен" : "Задан"
        let dohLabel = MTMediaTokWave9Tools.isDohEnabled ? MTMediaTokWave9Tools.dohProvider : "Выкл"

        model.sections.append([
            .init(id: "n_hdr", kind: .header("Сеть и прокси (DC\(dcId))")),
            .init(id: "dc_speed", kind: .disclosure(title: "Спидтест DC1–DC5 и пинг CDN", label: "Открыть", icon: .system("antenna.radiowaves.left.and.right"), enabled: true)),
            .init(id: "vpn_slot", kind: .disclosure(title: "VPN-слот и Split Tunneling", label: vpnLabel, icon: .system("shield.lefthalf.filled"), enabled: true)),
            .init(id: "acc_proxy", kind: .disclosure(title: "Прокси по аккаунтам", label: "Настроить", icon: .system("person.2"), enabled: true)),
            .init(id: "doh_cfg", kind: .disclosure(title: "DNS-over-HTTPS (DoH) для медиа", label: dohLabel, icon: .system("lock.icloud"), enabled: true))
        ])

        model.tap["dc_speed"] = { MTMediaTokWave9Tools.presentDcSpeedtest(context: context) }
        model.tap["vpn_slot"] = { MTMediaTokWave9Tools.presentVpnSlotSheet(context: context) }
        model.tap["acc_proxy"] = { MTMediaTokWave9Tools.presentAccountProxyManager(context: context) }
        model.tap["doh_cfg"] = { MTMediaTokWave9Tools.presentDohSheet(context: context) }

        model.sections.append([
            .init(id: "s_hdr", kind: .header("Аккаунты и обновления")),
            .init(id: "clone_all", kind: .action(title: "Клонировать настройки и профиль на все аккаунты", destructive: false, enabled: true)),
            .init(id: "sync_v2", kind: .disclosure(title: "MediaTok Sync v2 (Ed25519)", label: MTMediaTokWave9Tools.syncOwnerKeyFingerprint(dialogId: ownDialogId), icon: .system("key"), enabled: true)),
            .init(id: "chk_rel", kind: .disclosure(title: "Обновление", label: "b\(MTMediaTokWave9Tools.currentBuildString)", icon: .system("arrow.down.circle"), enabled: true))
        ])

        model.tap["clone_all"] = { MTMediaTokWave9Tools.cloneSettingsToAllAccounts(context: context) }
        model.tap["sync_v2"] = { MTMediaTokWave9Tools.presentSyncV2Sheet(context: context) }
        model.tap["chk_rel"] = { MTMediaTokWave9Tools.checkGitHubReleaseWithSha256(context: context) }

        return model
    }

    return mtMakeNativeListController(context: context, model: modelSignal)
}

// MARK: - #406 / #415 Native Telegram ItemListController DC1–DC5 Speedtest

private struct MTDcPingTarget: Equatable {
    let id: String
    let title: String
    let region: String
    let url: String
    var ms: Int?
    var failed: Bool = false
}

private func mtMakeNativeDcSpeedtestController(context: AccountContext) -> ItemListController {
    let initialTargets: [MTDcPingTarget] = [
        MTDcPingTarget(id: "dc1", title: "DC1 (Pluto)", region: "Майами, США", url: "https://pluto.web.telegram.org/apiw1"),
        MTDcPingTarget(id: "dc2", title: "DC2 (Venus)", region: "Амстердам, ЕС", url: "https://venus.web.telegram.org/apiw1"),
        MTDcPingTarget(id: "dc3", title: "DC3 (Aurora)", region: "Майами, США", url: "https://aurora.web.telegram.org/apiw1"),
        MTDcPingTarget(id: "dc4", title: "DC4 (Vesta)", region: "Амстердам, ЕС", url: "https://vesta.web.telegram.org/apiw1"),
        MTDcPingTarget(id: "dc5", title: "DC5 (Flora)", region: "Сингапур, Азия", url: "https://flora.web.telegram.org/apiw1"),
        MTDcPingTarget(id: "catbox", title: "Catbox 4K CDN", region: "Баннеры и медиа", url: "https://catbox.moe/"),
        MTDcPingTarget(id: "ntfy", title: "MediaTok Sync (ntfy)", region: "Глобальный синк", url: "https://ntfy.sh/v1/health")
    ]
    let targetsAtomic = Atomic<[MTDcPingTarget]>(value: initialTargets)
    let generationAtomic = Atomic<Int>(value: 0)
    let statePromise = ValuePromise<[MTDcPingTarget]>(initialTargets, ignoreRepeated: true)
    weak var controllerRef: ItemListController?

    let runTests: () -> Void = {
        let gen = generationAtomic.modify { $0 + 1 }
        let reset = targetsAtomic.modify { cur in
            cur.map { t in var c = t; c.ms = nil; c.failed = false; return c }
        }
        statePromise.set(reset)
        for idx in 0 ..< reset.count {
            guard let url = URL(string: reset[idx].url) else { continue }
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 6.0)
            req.httpMethod = "HEAD"
            let started = Date()
            URLSession.shared.dataTask(with: req) { _, response, error in
                let elapsed = max(1, Int(Date().timeIntervalSince(started) * 1000.0))
                let ok = (response != nil && error == nil)
                DispatchQueue.main.async {
                    guard generationAtomic.with({ $0 }) == gen else { return }
                    let updated = targetsAtomic.modify { cur in
                        var next = cur
                        if idx < next.count {
                            next[idx].ms = ok ? elapsed : nil
                            next[idx].failed = !ok
                        }
                        return next
                    }
                    statePromise.set(updated)
                }
            }.resume()
        }
    }

    let dcId = context.account.network.datacenterId
    let model = statePromise.get()
    |> map { targets -> MTNativeScreenModel in
        var screen = MTNativeScreenModel(title: "Спидтест DC1–DC5")
        screen.rightButton = (title: "Повторить", enabled: true, action: { runTests() })

        var rows: [MTNativeRow] = [
            MTNativeRow(id: "h_dc", kind: .header("Активный сервер аккаунта: DC\(dcId)"))
        ]
        for t in targets {
            let label: String
            if t.failed {
                label = "Недоступен"
            } else if let ms = t.ms {
                label = "\(ms) мс"
            } else {
                label = "Замер..."
            }
            rows.append(MTNativeRow(
                id: t.id,
                kind: .disclosure(title: "\(t.title) · \(t.region)", label: label, icon: nil, enabled: true)
            ))
        }
        screen.sections.append(rows)

        screen.sections.append([
            MTNativeRow(id: "h_actions", kind: .header("Подключение Telegram")),
            MTNativeRow(id: "nativeProxy", kind: .action(title: "Нативные прокси Telegram (MTProto / SOCKS5)", destructive: false, enabled: true)),
            MTNativeRow(id: "reconnect", kind: .action(title: "Force Reconnect (переподключить сеть)", destructive: false, enabled: true))
        ])

        screen.tap["nativeProxy"] = {
            let proxyVC = context.sharedContext.makeProxySettingsController(context: context)
            mtPushNativeController(proxyVC, context: context, from: controllerRef)
        }
        screen.tap["reconnect"] = {
            MTMediaTokWave7Tools.forceReconnect(context: context)
        }
        return screen
    }

    let controller = mtMakeNativeListController(context: context, model: model)
    controllerRef = controller
    runTests()
    return controller
}
