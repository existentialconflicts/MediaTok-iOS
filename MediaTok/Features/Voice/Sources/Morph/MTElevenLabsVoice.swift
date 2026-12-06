import Foundation
import UIKit
import Security
import CryptoKit
import AVFoundation
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import Display
import ItemListUI
import PresentationDataUtils
import MTCore
import MTSettingsUI
import MTFeaturesShared

// MARK: - ElevenLabs AI Voice Changer (Speech-to-Speech & TTS via User API Key)

public struct MTElevenLabsVoicePreset: Codable, Equatable {
    public let id: String
    public let name: String
    public let category: String

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case category
    }

    public init(id: String, name: String, category: String) {
        self.id = id
        self.name = name
        self.category = category
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.category = (try? c.decode(String.self, forKey: .category)) ?? "premade"
    }
}

internal enum MTVoiceSecretStorage {
    private static func xorObfuscate(_ input: Data, service: String, account: String) -> Data {
        guard !input.isEmpty else { return Data() }
        var out = [UInt8](repeating: 0, count: input.count)
        let src = [UInt8](input)
        var counter = 0
        var offset = 0
        while offset < src.count {
            let blockSeed = Data("MediaTok.SideloadFallback.v1|\(service)|\(account)|\(counter)".utf8)
            let stream = Array(SHA256.hash(data: blockSeed))
            let chunk = min(stream.count, src.count - offset)
            for i in 0 ..< chunk {
                out[offset + i] = src[offset + i] ^ stream[i]
            }
            offset += chunk
            counter += 1
        }
        return Data(out)
    }

    static func save(_ data: Data?, service: String, account: String, fallbackKey: String) {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(baseQuery as CFDictionary)
        guard let data, !data.isEmpty else {
            UserDefaults.standard.removeObject(forKey: fallbackKey)
            return
        }
        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        if SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess {
            UserDefaults.standard.removeObject(forKey: fallbackKey)
        } else {
            let masked = Self.xorObfuscate(data, service: service, account: account)
            UserDefaults.standard.set("mtfb1:" + masked.base64EncodedString(), forKey: fallbackKey)
        }
    }

    static func load(service: String, account: String, fallbackKey: String, legacyXorMask: [UInt8]? = nil) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
           let kcData = result as? Data, !kcData.isEmpty {
            return kcData
        }
        var recovered: Data?
        var wasLegacy = false
        if let encoded = UserDefaults.standard.string(forKey: fallbackKey), !encoded.isEmpty {
            if encoded.hasPrefix("mtfb1:") {
                let b64 = String(encoded.dropFirst("mtfb1:".count))
                if let masked = Data(base64Encoded: b64), !masked.isEmpty {
                    recovered = Self.xorObfuscate(masked, service: service, account: account)
                }
            } else if let legacyXorMask, !legacyXorMask.isEmpty, let masked = Data(base64Encoded: encoded), !masked.isEmpty {
                var unmasked = [UInt8](repeating: 0, count: masked.count)
                for (idx, byte) in masked.enumerated() {
                    unmasked[idx] = byte ^ legacyXorMask[idx % legacyXorMask.count]
                }
                recovered = Data(unmasked)
                wasLegacy = true
            }
        }
        if let recovered, !recovered.isEmpty {
            if wasLegacy {
                Self.save(recovered, service: service, account: account, fallbackKey: fallbackKey)
            } else {
                let addQuery: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: service,
                    kSecAttrAccount as String: account,
                    kSecValueData as String: recovered,
                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                ]
                let delQuery: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: service,
                    kSecAttrAccount as String: account
                ]
                SecItemDelete(delQuery as CFDictionary)
                if SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess {
                    UserDefaults.standard.removeObject(forKey: fallbackKey)
                }
            }
            return recovered
        }
        return nil
    }
}

public enum MTElevenLabsVoice {
    private static let keychainService = "org.mediatok.elevenlabs.v1"
    private static let keychainAccount = "xi_api_key"
    private static let apiKeyFallbackKey = "mediatok.elevenlabs.apikey.fb.v1"
    private static let enabledKey = "mediatok.elevenlabs.enabled.v1"
    private static let voiceIdKey = "mediatok.elevenlabs.voice_id.v1"
    private static let voiceNameKey = "mediatok.elevenlabs.voice_name.v1"
    private static let modelIdKey = "mediatok.elevenlabs.model_id.v1"
    private static let cachedVoicesKey = "mediatok.elevenlabs.cached_voices.v1"

    public static let defaultVoices: [MTElevenLabsVoicePreset] = [
        MTElevenLabsVoicePreset(id: "21m00Tcm4TlvDq8ikWAM", name: "Rachel", category: "premade"),
        MTElevenLabsVoicePreset(id: "pNInz6obpgDQGcFmaJgB", name: "Adam", category: "premade"),
        MTElevenLabsVoicePreset(id: "ErXwobaYiN019PkySvjV", name: "Antoni", category: "premade"),
        MTElevenLabsVoicePreset(id: "EXAVITQu4vr4xnSDxMaL", name: "Bella", category: "premade"),
        MTElevenLabsVoicePreset(id: "TxGEqnHWrfWFTfGW9XjX", name: "Josh", category: "premade"),
        MTElevenLabsVoicePreset(id: "MF3mGyEYCl7XYWbV9V6O", name: "Elli", category: "premade")
    ]

    public static let models: [(id: String, title: String)] = [
        ("eleven_multilingual_sts_v2", "Multilingual STS v2 (Голос → Голос)"),
        ("eleven_multilingual_v2", "Multilingual v2 (Озвучка текста)"),
        ("eleven_flash_v2_5", "Flash v2.5 (Сверхбыстрый)")
    ]

    public static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    public static var selectedVoiceId: String {
        get { UserDefaults.standard.string(forKey: voiceIdKey) ?? defaultVoices[0].id }
        set { UserDefaults.standard.set(newValue, forKey: voiceIdKey) }
    }

    public static var selectedVoiceName: String {
        get { UserDefaults.standard.string(forKey: voiceNameKey) ?? defaultVoices[0].name }
        set { UserDefaults.standard.set(newValue, forKey: voiceNameKey) }
    }

    public static var selectedModelId: String {
        get { UserDefaults.standard.string(forKey: modelIdKey) ?? "eleven_multilingual_sts_v2" }
        set { UserDefaults.standard.set(newValue, forKey: modelIdKey) }
    }

    public static func loadApiKey() -> String {
        guard let data = MTVoiceSecretStorage.load(
            service: keychainService,
            account: keychainAccount,
            fallbackKey: apiKeyFallbackKey
        ),
              let key = String(data: data, encoding: .utf8) else {
            return ""
        }
        return key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func saveApiKey(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        MTVoiceSecretStorage.save(
            trimmed.isEmpty ? nil : Data(trimmed.utf8),
            service: keychainService,
            account: keychainAccount,
            fallbackKey: apiKeyFallbackKey
        )
    }

    public static func loadCachedVoices() -> [MTElevenLabsVoicePreset] {
        guard let data = UserDefaults.standard.data(forKey: cachedVoicesKey),
              let arr = try? JSONDecoder().decode([MTElevenLabsVoicePreset].self, from: data),
              !arr.isEmpty else {
            return defaultVoices
        }
        return arr
    }

    public static func fetchVoices(completion: @escaping (Result<[MTElevenLabsVoicePreset], Error>) -> Void) {
        let apiKey = loadApiKey()
        guard !apiKey.isEmpty else {
            completion(.failure(NSError(domain: "ElevenLabs", code: 401, userInfo: [NSLocalizedDescriptionKey: "Сначала укажи свой API-ключ ElevenLabs"])))
            return
        }
        guard let url = URL(string: "https://api.elevenlabs.io/v1/voices") else { return }
        var req = URLRequest(url: url, timeoutInterval: 15.0)
        req.httpMethod = "GET"
        req.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        URLSession.shared.dataTask(with: req) { data, response, error in
            if let error {
                DispatchQueue.main.async { completion(.failure(error)) }
                return
            }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200 ... 299).contains(code), let data else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "ElevenLabs", code: code, userInfo: [NSLocalizedDescriptionKey: "HTTP \(code): проверь API-ключ ElevenLabs"])))
                }
                return
            }
            if let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
               let rawVoices = root["voices"] as? [[String: Any]] {
                var parsed: [MTElevenLabsVoicePreset] = []
                for item in rawVoices {
                    if let vid = item["voice_id"] as? String, let name = item["name"] as? String {
                        let cat = (item["category"] as? String) ?? "custom"
                        parsed.append(MTElevenLabsVoicePreset(id: vid, name: name, category: cat))
                    }
                }
                if !parsed.isEmpty {
                    if let enc = try? JSONEncoder().encode(parsed) {
                        UserDefaults.standard.set(enc, forKey: cachedVoicesKey)
                    }
                    DispatchQueue.main.async { completion(.success(parsed)) }
                    return
                }
            }
            DispatchQueue.main.async { completion(.success(defaultVoices)) }
        }.resume()
    }

    /// Transforms an audio file via ElevenLabs Speech-to-Speech API using the user's xi-api-key.
    public static func convertVoiceAudio(
        inputFileURL: URL,
        completion: @escaping (Result<Data, Error>) -> Void
    ) {
        let apiKey = loadApiKey()
        guard !apiKey.isEmpty else {
            completion(.failure(NSError(domain: "ElevenLabs", code: 401, userInfo: [NSLocalizedDescriptionKey: "Не задан API-ключ ElevenLabs"])))
            return
        }
        guard let audioData = try? Data(contentsOf: inputFileURL), !audioData.isEmpty else {
            completion(.failure(NSError(domain: "ElevenLabs", code: 400, userInfo: [NSLocalizedDescriptionKey: "Пустой аудиофайл"])))
            return
        }
        let voiceId = selectedVoiceId
        let modelId = selectedModelId
        var allowedPathChars = CharacterSet.urlPathAllowed
        allowedPathChars.remove(charactersIn: "/")
        let encodedVoiceId = voiceId.addingPercentEncoding(withAllowedCharacters: allowedPathChars) ?? ""
        guard !encodedVoiceId.isEmpty,
              let url = URL(string: "https://api.elevenlabs.io/v1/speech-to-speech/\(encodedVoiceId)?output_format=mp3_44100_128") else {
            DispatchQueue.main.async {
                completion(.failure(NSError(domain: "ElevenLabs", code: 400, userInfo: [NSLocalizedDescriptionKey: MTStrings.Voice.ElevenLabs.invalidVoiceId])))
            }
            return
        }
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        func appendField(name: String, value: String) {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
            body.append(Data("\(value)\r\n".utf8))
        }
        appendField(name: "model_id", value: modelId)
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"audio\"; filename=\"voice.ogg\"\r\n".utf8))
        body.append(Data("Content-Type: audio/ogg\r\n\r\n".utf8))
        body.append(audioData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        var req = URLRequest(url: url, timeoutInterval: 45.0)
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        URLSession.shared.dataTask(with: req) { data, response, error in
            if let error {
                DispatchQueue.main.async { completion(.failure(error)) }
                return
            }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200 ... 299).contains(code), let data, !data.isEmpty else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "ElevenLabs", code: code, userInfo: [NSLocalizedDescriptionKey: "ElevenLabs HTTP \(code)"])))
                }
                return
            }
            DispatchQueue.main.async { completion(.success(data)) }
        }.resume()
    }

    public static func presentStudio(context: AccountContext, from navigationController: NavigationController? = nil) {
        let controller = MTElevenLabsStudioViewController(context: context)
        let nav = navigationController ?? (context.sharedContext.mainWindow?.viewController as? NavigationController)
        if let nav {
            nav.pushViewController(controller)
        }
    }
}

private final class MTElevenLabsStudioViewController: ViewController {
    private let accountContext: AccountContext
    private var tableView: UITableView?
    private var voices: [MTElevenLabsVoicePreset] = MTElevenLabsVoice.loadCachedVoices()
    private var isFetching = false

    init(context: AccountContext) {
        self.accountContext = context
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: presentationData))
        self.title = "ElevenLabs AI Голос"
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
        let topInset = self.navigationLayout(layout: layout).navigationFrame.maxY
        self.tableView?.frame = CGRect(x: 0, y: topInset, width: layout.size.width, height: max(0, layout.size.height - topInset))
    }

    private func showToast(_ text: String) {
        let presentationData = self.accountContext.sharedContext.currentPresentationData.with { $0 }
        let alert = textAlertController(context: self.accountContext, title: "ElevenLabs", text: text, actions: [
            TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
        ])
        self.present(alert, in: .window(.root))
    }
}

extension MTElevenLabsStudioViewController: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int {
        return 3
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return "Подключение API (Keychain)"
        case 1: return "Модель и свой Voice ID"
        default: return "Голоса ElevenLabs (\(self.voices.count))"
        }
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 0 {
            return "API-ключ хранится локально в iOS Keychain и передаётся напрямую в api.elevenlabs.io."
        }
        return nil
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return 3
        case 1: return 2
        default: return self.voices.count
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "elCell") ?? UITableViewCell(style: .value1, reuseIdentifier: "elCell")
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.detailTextLabel?.text = nil

        if indexPath.section == 0 {
            if indexPath.row == 0 {
                cell.textLabel?.text = "Включить ElevenLabs для ГС"
                let sw = UISwitch()
                sw.isOn = MTElevenLabsVoice.isEnabled
                sw.addTarget(self, action: #selector(self.toggleEnabled(_:)), for: .valueChanged)
                cell.accessoryView = sw
            } else if indexPath.row == 1 {
                let hasKey = !MTElevenLabsVoice.loadApiKey().isEmpty
                cell.textLabel?.text = "API-ключ (xi-api-key)"
                cell.detailTextLabel?.text = hasKey ? "Задан" : "Указать…"
                cell.accessoryType = .disclosureIndicator
            } else {
                cell.textLabel?.text = self.isFetching ? "Загрузка голосов…" : "Загрузить мои голоса с аккаунта"
                cell.textLabel?.textColor = .systemBlue
            }
        } else if indexPath.section == 1 {
            if indexPath.row == 0 {
                let curModel = MTElevenLabsVoice.models.first(where: { $0.id == MTElevenLabsVoice.selectedModelId })?.title ?? MTElevenLabsVoice.selectedModelId
                cell.textLabel?.text = "Модель"
                cell.detailTextLabel?.text = curModel
                cell.accessoryType = .disclosureIndicator
            } else {
                cell.textLabel?.text = "Ввести Voice ID вручную"
                cell.detailTextLabel?.text = MTElevenLabsVoice.selectedVoiceName
                cell.accessoryType = .disclosureIndicator
            }
        } else {
            let v = self.voices[indexPath.row]
            cell.textLabel?.text = v.name
            cell.textLabel?.textColor = .label
            cell.detailTextLabel?.text = v.category
            cell.accessoryType = (v.id == MTElevenLabsVoice.selectedVoiceId) ? .checkmark : .none
        }
        return cell
    }

    @objc private func toggleEnabled(_ sender: UISwitch) {
        MTElevenLabsVoice.isEnabled = sender.isOn
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            if indexPath.row == 1 {
                let current = MTElevenLabsVoice.loadApiKey()
                let sheet = ActionSheetController(presentationData: self.accountContext.sharedContext.currentPresentationData.with { $0 })
                let paste = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                var items: [ActionSheetButtonItem] = []
                if !paste.isEmpty {
                    items.append(ActionSheetButtonItem(title: "Вставить ключ из буфера обмена", color: .accent, action: { [weak self, weak sheet] in
                        sheet?.dismissAnimated()
                        MTElevenLabsVoice.saveApiKey(paste)
                        self?.tableView?.reloadData()
                        self?.showToast("API-ключ сохранён в Keychain")
                    }))
                }
                if !current.isEmpty {
                    items.append(ActionSheetButtonItem(title: "Удалить сохранённый ключ", color: .destructive, action: { [weak self, weak sheet] in
                        sheet?.dismissAnimated()
                        MTElevenLabsVoice.saveApiKey("")
                        self?.tableView?.reloadData()
                    }))
                }
                if items.isEmpty {
                    self.showToast("Скопируй свой xi-api-key из кабинета elevenlabs.io в буфер обмена и нажми сюда снова.")
                    return
                }
                sheet.setItemGroups([
                    ActionSheetItemGroup(items: items),
                    ActionSheetItemGroup(items: [ActionSheetButtonItem(title: "Отмена", color: .accent, action: { [weak sheet] in sheet?.dismissAnimated() })])
                ])
                self.present(sheet, in: .window(.root))
            } else if indexPath.row == 2, !self.isFetching {
                self.isFetching = true
                self.tableView?.reloadData()
                MTElevenLabsVoice.fetchVoices { [weak self] result in
                    guard let self else { return }
                    self.isFetching = false
                    switch result {
                    case let .success(list):
                        self.voices = list
                        self.tableView?.reloadData()
                        self.showToast("Загружено голосов: \(list.count)")
                    case let .failure(err):
                        self.tableView?.reloadData()
                        self.showToast(err.localizedDescription)
                    }
                }
            }
        } else if indexPath.section == 1 {
            if indexPath.row == 0 {
                let sheet = ActionSheetController(presentationData: self.accountContext.sharedContext.currentPresentationData.with { $0 })
                let items: [ActionSheetButtonItem] = MTElevenLabsVoice.models.map { m in
                    ActionSheetButtonItem(title: m.title, color: .accent, action: { [weak self, weak sheet] in
                        sheet?.dismissAnimated()
                        MTElevenLabsVoice.selectedModelId = m.id
                        self?.tableView?.reloadData()
                    })
                }
                sheet.setItemGroups([
                    ActionSheetItemGroup(items: items),
                    ActionSheetItemGroup(items: [ActionSheetButtonItem(title: "Отмена", color: .accent, action: { [weak sheet] in sheet?.dismissAnimated() })])
                ])
                self.present(sheet, in: .window(.root))
            } else {
                let paste = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if paste.count >= 10 && paste.count <= 40 && !paste.contains(" ") {
                    MTElevenLabsVoice.selectedVoiceId = paste
                    MTElevenLabsVoice.selectedVoiceName = "Custom (\(paste.prefix(6))…)"
                    self.tableView?.reloadData()
                    self.showToast("Установлен Voice ID из буфера: \(paste)")
                } else {
                    self.showToast("Скопируй Voice ID из ElevenLabs в буфер обмена и нажми сюда.")
                }
            }
        } else {
            let v = self.voices[indexPath.row]
            MTElevenLabsVoice.selectedVoiceId = v.id
            MTElevenLabsVoice.selectedVoiceName = v.name
            self.tableView?.reloadData()
        }
    }
}
