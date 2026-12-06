import Foundation
import MTCore

/// Saved named profile visibility template with multi-select and compact `mt-profile-tpl://` share support.
public struct MTProfileSavedTemplate: Codable, Equatable {
    public var id: String
    public var name: String
    public var values: [String: Bool]
    public var createdAt: Int64

    public init(id: String = UUID().uuidString, name: String, values: [String: Bool], createdAt: Int64 = Int64(Date().timeIntervalSince1970)) {
        self.id = id
        self.name = name
        self.values = values
        self.createdAt = createdAt
    }

    public func exportCode() -> String? {
        guard let data = try? JSONEncoder().encode(self) else {
            return nil
        }
        return "mt-profile-tpl://" + data.base64EncodedString()
    }

    public static func importCode(_ raw: String) -> MTProfileSavedTemplate? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "mt-profile-tpl://"
        let b64: String
        if trimmed.hasPrefix(prefix) {
            b64 = String(trimmed.dropFirst(prefix.count))
        } else {
            b64 = trimmed
        }
        guard !b64.isEmpty,
              let data = Data(base64Encoded: b64, options: [.ignoreUnknownCharacters]),
              var decoded = try? JSONDecoder().decode(MTProfileSavedTemplate.self, from: data) else {
            return nil
        }
        decoded.id = UUID().uuidString
        let cleanName = decoded.name.trimmingCharacters(in: .whitespacesAndNewlines)
        decoded.name = cleanName.isEmpty ? "Импортированный шаблон" : cleanName
        return decoded
    }
}

/// Granular per-element visibility controls for own profile ("Мой профиль") and other users'
/// profiles ("Чужой профиль"), plus 4 one-tap presets and a full Multi-Template Builder & Share store.
/// Linked via `MTFeaturesShared` so `PeerInfoData`, `PeerInfoStoryPaneNode`,
/// `PeerInfoScreen`, `ProfileScreen`, and `MTAppearance` read the exact same live settings.
public enum MTProfileElementVisibility {
    // MARK: - My Profile (Settings & Own Profile)

    public static let myShowBackButton = MTSetting<Bool>("profile.vis.my.backButton", default: true)
    public static let myShowQrButton = MTSetting<Bool>("profile.vis.my.qrButton", default: true)
    public static let myShowEditButton = MTSetting<Bool>("profile.vis.my.editButton", default: true)
    public static let myShowPostStoryButton = MTSetting<Bool>("profile.vis.my.postStoryButton", default: true)
    public static let myShowAvatarLoupe = MTSetting<Bool>("profile.vis.my.avatarLoupe", default: true)
    public static let myShowChangePhoto = MTSetting<Bool>("profile.vis.my.changePhoto", default: true)
    public static let myShowSetUsername = MTSetting<Bool>("profile.vis.my.setUsername", default: true)
    public static let myShowUsername = MTSetting<Bool>("profile.vis.my.username", default: true)
    public static let myShowPhone = MTSetting<Bool>("profile.vis.my.phone", default: true)
    public static let myShowBio = MTSetting<Bool>("profile.vis.my.bio", default: true)
    public static let myShowBirthday = MTSetting<Bool>("profile.vis.my.birthday", default: true)
    public static let myShowPersonalChannel = MTSetting<Bool>("profile.vis.my.personalChannel", default: true)
    public static let myShowBusinessInfo = MTSetting<Bool>("profile.vis.my.businessInfo", default: true)
    public static let myShowId = MTSetting<Bool>("profile.vis.my.id", default: true)
    public static let myShowRegDate = MTSetting<Bool>("profile.vis.my.regDate", default: true)
    public static let myShowStarRating = MTSetting<Bool>("profile.vis.my.starRating", default: true)
    public static let myShowWalletBalance = MTSetting<Bool>("profile.vis.my.walletBalance", default: true)
    public static let myShowAccountType = MTSetting<Bool>("profile.vis.my.accountType", default: true)
    public static let myShowGifts = MTSetting<Bool>("profile.vis.my.gifts", default: true)
    public static let myShowStoryArchive = MTSetting<Bool>("profile.vis.my.storyArchive", default: true)
    public static let myShowStories = MTSetting<Bool>("profile.vis.my.stories", default: true)
    public static let myShowAddAlbum = MTSetting<Bool>("profile.vis.my.addAlbum", default: true)

    // MARK: - Other Profile

    public static let otherShowBackButton = MTSetting<Bool>("profile.vis.other.backButton", default: true)
    public static let otherShowEditButton = MTSetting<Bool>("profile.vis.other.editButton", default: true)
    public static let otherShowPostStoryButton = MTSetting<Bool>("profile.vis.other.postStoryButton", default: true)
    public static let otherShowUsername = MTSetting<Bool>("profile.vis.other.username", default: true)
    public static let otherShowPhone = MTSetting<Bool>("profile.vis.other.phone", default: true)
    public static let otherShowBio = MTSetting<Bool>("profile.vis.other.bio", default: true)
    public static let otherShowBirthday = MTSetting<Bool>("profile.vis.other.birthday", default: true)
    public static let otherShowNote = MTSetting<Bool>("profile.vis.other.note", default: true)
    public static let otherShowPersonalChannel = MTSetting<Bool>("profile.vis.other.personalChannel", default: true)
    public static let otherShowBusinessInfo = MTSetting<Bool>("profile.vis.other.businessInfo", default: true)
    public static let otherShowId = MTSetting<Bool>("profile.vis.other.id", default: true)
    public static let otherShowRegDate = MTSetting<Bool>("profile.vis.other.regDate", default: true)
    public static let otherShowStarRating = MTSetting<Bool>("profile.vis.other.starRating", default: true)
    public static let otherShowWalletBalance = MTSetting<Bool>("profile.vis.other.walletBalance", default: true)
    public static let otherShowAccountType = MTSetting<Bool>("profile.vis.other.accountType", default: true)
    public static let otherShowGifts = MTSetting<Bool>("profile.vis.other.gifts", default: true)
    public static let otherShowStories = MTSetting<Bool>("profile.vis.other.stories", default: true)

    private static let customTemplateKey = "mediatok.profile.visibility.custom_template.v1"
    private static let savedTemplatesKey = "mediatok.profile.visibility.saved_templates.v2"
    private static let activeTemplateIdsKey = "mediatok.profile.visibility.active_template_ids.v2"

    public static var mySettings: [MTSetting<Bool>] {
        return [
            myShowBackButton,
            myShowQrButton,
            myShowEditButton,
            myShowPostStoryButton,
            myShowAvatarLoupe,
            myShowChangePhoto,
            myShowSetUsername,
            myShowUsername,
            myShowPhone,
            myShowBio,
            myShowBirthday,
            myShowPersonalChannel,
            myShowBusinessInfo,
            myShowId,
            myShowRegDate,
            myShowStarRating,
            myShowWalletBalance,
            myShowAccountType,
            myShowGifts,
            myShowStoryArchive,
            myShowStories,
            myShowAddAlbum
        ]
    }

    public static var otherSettings: [MTSetting<Bool>] {
        return [
            otherShowBackButton,
            otherShowEditButton,
            otherShowPostStoryButton,
            otherShowUsername,
            otherShowPhone,
            otherShowBio,
            otherShowBirthday,
            otherShowNote,
            otherShowPersonalChannel,
            otherShowBusinessInfo,
            otherShowId,
            otherShowRegDate,
            otherShowStarRating,
            otherShowWalletBalance,
            otherShowAccountType,
            otherShowGifts,
            otherShowStories
        ]
    }

    public static var allSettings: [MTSetting<Bool>] {
        return mySettings + otherSettings
    }

    public static func declare() {
        for setting in allSettings {
            let _ = setting.value
        }
    }

    // MARK: - Scoped Accessors

    public static func showBackButton(isOwn: Bool) -> Bool {
        return isOwn ? myShowBackButton.value : otherShowBackButton.value
    }

    public static func showEditButton(isOwn: Bool) -> Bool {
        return isOwn ? myShowEditButton.value : otherShowEditButton.value
    }

    public static func showPostStoryButton(isOwn: Bool) -> Bool {
        return isOwn ? myShowPostStoryButton.value : otherShowPostStoryButton.value
    }

    public static func showUsername(isOwn: Bool) -> Bool {
        return isOwn ? myShowUsername.value : otherShowUsername.value
    }

    public static func showPhone(isOwn: Bool) -> Bool {
        return isOwn ? myShowPhone.value : otherShowPhone.value
    }

    public static func showBio(isOwn: Bool) -> Bool {
        return isOwn ? myShowBio.value : otherShowBio.value
    }

    public static func showBirthday(isOwn: Bool) -> Bool {
        return isOwn ? myShowBirthday.value : otherShowBirthday.value
    }

    public static func showNote(isOwn: Bool) -> Bool {
        return isOwn ? true : otherShowNote.value
    }

    public static func showPersonalChannel(isOwn: Bool) -> Bool {
        return isOwn ? myShowPersonalChannel.value : otherShowPersonalChannel.value
    }

    public static func showBusinessInfo(isOwn: Bool) -> Bool {
        return isOwn ? myShowBusinessInfo.value : otherShowBusinessInfo.value
    }

    public static func showId(isOwn: Bool) -> Bool {
        return isOwn ? myShowId.value : otherShowId.value
    }

    public static func showRegDate(isOwn: Bool) -> Bool {
        return isOwn ? myShowRegDate.value : otherShowRegDate.value
    }

    public static func showStarRating(isOwn: Bool) -> Bool {
        return isOwn ? myShowStarRating.value : otherShowStarRating.value
    }

    public static func showWalletBalance(isOwn: Bool) -> Bool {
        return isOwn ? myShowWalletBalance.value : otherShowWalletBalance.value
    }

    public static func showAccountType(isOwn: Bool) -> Bool {
        return isOwn ? myShowAccountType.value : otherShowAccountType.value
    }

    public static func showGifts(isOwn: Bool) -> Bool {
        return isOwn ? myShowGifts.value : otherShowGifts.value
    }

    public static func showStories(isOwn: Bool) -> Bool {
        return isOwn ? myShowStories.value : otherShowStories.value
    }

    public static func hasAnyHiddenTopBarButton(isOwn: Bool, isSettings: Bool) -> Bool {
        if isSettings {
            return !myShowQrButton.value || !myShowAvatarLoupe.value || !myShowEditButton.value || !myShowBackButton.value
        }
        if isOwn {
            return !myShowBackButton.value || !myShowEditButton.value || !myShowPostStoryButton.value
        }
        return !otherShowBackButton.value || !otherShowEditButton.value || !otherShowPostStoryButton.value
    }

    // MARK: - 4 One-Tap Templates & Multi-Template Store

    public static func applyStandardTemplate() {
        for s in allSettings {
            s.set(true)
        }
        setActiveTemplateIds([])
    }

    public static func applyMinimalismTemplate() {
        for s in allSettings {
            s.set(true)
        }
        myShowPostStoryButton.set(false)
        myShowAvatarLoupe.set(false)
        myShowChangePhoto.set(false)
        myShowSetUsername.set(false)
        myShowStarRating.set(false)
        myShowWalletBalance.set(false)
        myShowAccountType.set(false)
        myShowGifts.set(false)
        myShowStoryArchive.set(false)
        myShowStories.set(false)
        myShowAddAlbum.set(false)
        myShowBusinessInfo.set(false)

        otherShowPostStoryButton.set(false)
        otherShowStarRating.set(false)
        otherShowWalletBalance.set(false)
        otherShowAccountType.set(false)
        otherShowGifts.set(false)
        otherShowStories.set(false)
        otherShowBusinessInfo.set(false)
        setActiveTemplateIds([])
    }

    public static func applyAnonymousScreenshotTemplate() {
        myShowBackButton.set(false)
        myShowQrButton.set(false)
        myShowEditButton.set(false)
        myShowPostStoryButton.set(false)
        myShowAvatarLoupe.set(false)
        myShowChangePhoto.set(false)
        myShowSetUsername.set(false)
        myShowUsername.set(true)
        myShowPhone.set(false)
        myShowBio.set(true)
        myShowBirthday.set(false)
        myShowPersonalChannel.set(false)
        myShowBusinessInfo.set(false)
        myShowId.set(false)
        myShowRegDate.set(false)
        myShowStarRating.set(false)
        myShowWalletBalance.set(false)
        myShowAccountType.set(false)
        myShowGifts.set(false)
        myShowStoryArchive.set(false)
        myShowStories.set(false)
        myShowAddAlbum.set(false)

        otherShowBackButton.set(false)
        otherShowEditButton.set(false)
        otherShowPostStoryButton.set(false)
        otherShowUsername.set(true)
        otherShowPhone.set(false)
        otherShowBio.set(true)
        otherShowBirthday.set(false)
        otherShowNote.set(false)
        otherShowPersonalChannel.set(false)
        otherShowBusinessInfo.set(false)
        otherShowId.set(false)
        otherShowRegDate.set(false)
        otherShowStarRating.set(false)
        otherShowWalletBalance.set(false)
        otherShowAccountType.set(false)
        otherShowGifts.set(false)
        otherShowStories.set(false)
        setActiveTemplateIds([])
    }

    public static var hasCustomTemplate: Bool {
        return !savedTemplates().isEmpty || UserDefaults.standard.dictionary(forKey: customTemplateKey) != nil
    }

    public static func savedTemplates() -> [MTProfileSavedTemplate] {
        if let data = UserDefaults.standard.data(forKey: savedTemplatesKey),
           let decoded = try? JSONDecoder().decode([MTProfileSavedTemplate].self, from: data) {
            return decoded
        }
        if let legacy = UserDefaults.standard.dictionary(forKey: customTemplateKey) as? [String: Bool], !legacy.isEmpty {
            let migrated = [MTProfileSavedTemplate(name: "Мой шаблон 1", values: legacy)]
            saveTemplates(migrated)
            return migrated
        }
        return []
    }

    public static func saveTemplates(_ list: [MTProfileSavedTemplate]) {
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: savedTemplatesKey)
        }
    }

    public static func activeTemplateIds() -> Set<String> {
        let arr = UserDefaults.standard.stringArray(forKey: activeTemplateIdsKey) ?? []
        return Set(arr)
    }

    public static func setActiveTemplateIds(_ ids: Set<String>) {
        UserDefaults.standard.set(Array(ids), forKey: activeTemplateIdsKey)
    }

    public static func saveCustomTemplate(name: String = "Мой шаблон", extra: [String: Bool] = [:]) -> MTProfileSavedTemplate {
        var snapshot: [String: Bool] = [:]
        for s in allSettings {
            snapshot[s.key] = s.value
        }
        for (k, v) in extra {
            snapshot[k] = v
        }
        UserDefaults.standard.set(snapshot, forKey: customTemplateKey)
        var list = savedTemplates()
        let tpl = MTProfileSavedTemplate(name: name, values: snapshot)
        list.append(tpl)
        saveTemplates(list)
        return tpl
    }

    @discardableResult
    public static func applyCustomTemplate() -> [String: Bool]? {
        if let first = savedTemplates().last {
            for s in allSettings {
                if let val = first.values[s.key] {
                    s.set(val)
                }
            }
            setActiveTemplateIds([first.id])
            return first.values
        }
        guard let stored = UserDefaults.standard.dictionary(forKey: customTemplateKey) as? [String: Bool] else {
            return nil
        }
        for s in allSettings {
            if let val = stored[s.key] {
                s.set(val)
            }
        }
        return stored
    }
}
