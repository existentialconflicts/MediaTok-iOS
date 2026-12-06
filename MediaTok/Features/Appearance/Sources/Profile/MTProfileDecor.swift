import Foundation
import UIKit
import ObjectiveC
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramUIPreferences
import TelegramPresentationData
import TelegramStringFormatting
import AccountContext
import UndoUI
import MTCore
import MTHooks
import MTAppearanceSettings
import MTFeaturesShared

/// - ID, data center, dates of creation / joining and «mutual contact» as info rows — all from the
///   peer record on the device, no network, texts from MediaTok's own strings;
/// - the own animated header background (gif_wallpapers);
/// - no star-rating («level») badge (`MTPeerInfoHooks.hidesItem(.starRating)`, MTAppearancePendingPoints:
///   the header then keeps no room for it).
enum MTProfileDecor {
    private static var v2SyncDisposable: Disposable?
    fileprivate static var activeAccountPeerId: EnginePeer.Id?

    static func register() {
        MTPeerInfoHooks.infoRows.register({ context in
            return MTProfileDecor.rows(context)
        }, order: 100)

        MTPeerInfoHooks.hasHeaderBackground.register({ peerId in
            guard peerId == MTProfileDecor.activeAccountPeerId else {
                return false
            }
            let settings = MTProfileBackgroundSettings.current()
            return settings.enabled && MTAnimatedBackgrounds.fileURL(.profile) != nil
        })

        MTPeerInfoHooks.headerDidLayout.register({ header in
            MTProfileHeaderDecor.update(header)
        }, order: 100)

        MTLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            MTProfileDecor.activeAccountPeerId = context.account.peerId
            let defaults = UserDefaults.standard
            let stabilityResetKey = "mediatok.profile_v2.stability_reset.v1"
            let accountManager = context.sharedContext.accountManager
            if !defaults.bool(forKey: stabilityResetKey) {
                defaults.set(true, forKey: stabilityResetKey)
                MTAppearanceSettings.profileV2Enabled.set(false)
                MTAppearanceSettings.settingsV2Enabled.set(false)
                let _ = updateExperimentalUISettingsInteractively(accountManager: accountManager, { settings in
                    var settings = settings
                    settings.profileV2 = false
                    settings.settingsV2 = false
                    return settings
                }).start()
            }
            MTProfileDecor.v2SyncDisposable?.dispose()
            MTProfileDecor.v2SyncDisposable = (combineLatest(
                MTAppearanceSettings.profileV2Enabled.signal |> distinctUntilChanged,
                MTAppearanceSettings.settingsV2Enabled.signal |> distinctUntilChanged
            )
            |> deliverOnMainQueue).start(next: { profileV2, settingsV2 in
                let _ = updateExperimentalUISettingsInteractively(accountManager: accountManager, { settings in
                    if settings.profileV2 == profileV2 && settings.settingsV2 == settingsV2 {
                        return settings
                    }
                    var settings = settings
                    settings.profileV2 = profileV2
                    settings.settingsV2 = settingsV2
                    return settings
                }).start()
            })
        })
    }

    // MARK: Info rows

    private static func rows(_ info: MTPeerInfoContext) -> [MTPeerInfoRow] {
        let isOwn = info.isSettings || info.peer.id == info.context.account.peerId
        let showId = MTAppearanceSettings.profileShowId.value && MTProfileElementVisibility.showId(isOwn: isOwn)
        let showDataCenter = MTAppearanceSettings.profileShowDataCenter.value
        let showDates = MTAppearanceSettings.profileShowDates.value && MTProfileElementVisibility.showRegDate(isOwn: isOwn)
        let peer = info.peer
        let customId = MTProfileElementVisibility.showId(isOwn: isOwn) ? MTVisualProfileStore.shared.customAccountId(for: peer.id.mtKey) : nil
        let customDc = MTVisualProfileStore.shared.customDataCenter(for: peer.id.mtKey)
        let hasCustomId = customId != nil
        let hasCustomDc = customDc != nil
        if !showId && !showDataCenter && !showDates && !hasCustomId && !hasCustomDc {
            return []
        }
        let context = info.context
        let strings = context.sharedContext.currentPresentationData.with { $0 }.strings
        var result: [MTPeerInfoRow] = []

        if showId || hasCustomId {
            let idText = customId ?? MTProfileDecor.idText(peer)
            result.append(MTPeerInfoRow(id: "appearance.profile.id", label: MTStrings.Appearance.Profile.idLabel, text: idText, longTapAction: { [weak controller = info.controller] in
                MTProfileDecor.copy(idText, context: context, controller: controller)
            }))
        }

        if showDataCenter || hasCustomDc {
            let dcNumber: Int?
            if let customDc {
                dcNumber = customDc
            } else if showDataCenter, let resource = peer.smallProfileImage?.resource as? CloudPeerPhotoSizeMediaResource {
                dcNumber = Int(resource.datacenterId)
            } else {
                dcNumber = nil
            }
            if let dcNumber {
                let text = MTStrings.Appearance.Profile.dataCenterValue(number: "\(dcNumber)")
                result.append(MTPeerInfoRow(id: "appearance.profile.dataCenter", label: MTStrings.Appearance.Profile.dataCenterLabel, text: text, longTapAction: { [weak controller = info.controller] in
                    MTProfileDecor.copy(text, context: context, controller: controller)
                }))
            }
        }

        if showDates {
            switch peer {
            case let .channel(channel):
                // Skip redundant «Вы вступили» for joined channels; show only creation date for non-members.
                if case .member = channel.participationStatus {
                    break
                }
                let label: String
                if case .broadcast = channel.info {
                    label = MTStrings.Appearance.Profile.channelCreatedLabel
                } else {
                    label = MTStrings.Appearance.Profile.groupCreatedLabel
                }
                if channel.creationDate > 0 {
                    let text = stringForDate(timestamp: channel.creationDate, strings: strings)
                    result.append(MTPeerInfoRow(id: "appearance.profile.date", label: label, text: text, longTapAction: { [weak controller = info.controller] in
                        MTProfileDecor.copy(text, context: context, controller: controller)
                    }))
                }
            case let .legacyGroup(group):
                if group.creationDate > 0 {
                    let text = stringForDate(timestamp: group.creationDate, strings: strings)
                    result.append(MTPeerInfoRow(id: "appearance.profile.date", label: MTStrings.Appearance.Profile.groupCreatedLabel, text: text, longTapAction: { [weak controller = info.controller] in
                        MTProfileDecor.copy(text, context: context, controller: controller)
                    }))
                }
            case let .user(user):
                if user.flags.contains(.mutualContact) && user.id != context.account.peerId {
                    result.append(MTPeerInfoRow(id: "appearance.profile.mutual", label: MTStrings.Appearance.Profile.mutualContactLabel, text: MTStrings.Appearance.Profile.mutualContactValue))
                }
                // A member's profile opened from a group: when they joined it.
                if let groupId = info.sourceChatPeerId, let joined = MTMemberJoinDates.shared.joinDate(context: context, groupId: groupId, memberId: user.id, controller: info.controller) {
                    let text = stringForDate(timestamp: joined.date, strings: strings)
                    result.append(MTPeerInfoRow(id: "appearance.profile.joinedGroup", label: MTStrings.Appearance.Profile.memberJoinedLabel(chat: joined.groupTitle), text: text, longTapAction: { [weak controller = info.controller] in
                        MTProfileDecor.copy(text, context: context, controller: controller)
                    }))
                }
            case .secretChat, .community:
                break
            }
        }
        return result
    }

    /// The ID as bots and the Bot API see it: users as is, groups negative, channels with -100.
    private static func idText(_ peer: EnginePeer) -> String {
        let id = peer.id.id._internalGetInt64Value()
        switch peer {
        case .user, .secretChat:
            return "\(id)"
        case .legacyGroup:
            return "-\(id)"
        case .channel:
            return "-100\(id)"
        case .community:
            return "\(id)"
        }
    }

    private static func copy(_ text: String, context: AccountContext, controller: ViewController?) {
        UIPasteboard.general.string = text
        guard let controller else {
            return
        }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        controller.present(UndoOverlayController(presentationData: presentationData, content: .copy(text: MTStrings.Appearance.Profile.copied), elevatedLayout: false, animateInAsReplacement: false, action: { _ in
            return false
        }), in: .current)
    }
}

/// When a member joined a group, for the profile opened from that group.
/// Only from data on the device, as the row's description promises: a basic group's cached
/// participant list carries the date. A supergroup keeps no participant list on the device, and
/// asking the server (`channels.getParticipant`) would tell it whose profile was opened from which
/// group — so a supergroup member gets no row. The rows are built synchronously from what is known;
/// an unknown date is read once, then the profile is laid out again (`requestLayout`) and reads the
/// answer here. Main thread; answers live for the session.
final class MTMemberJoinDates {
    struct Joined {
        let date: Int32
        let groupTitle: String
    }

    private enum State {
        case loading
        case known(Joined?)
    }

    static let shared = MTMemberJoinDates()

    private let lock = NSLock()
    private var states: [String: State] = [:]

    private init() {
    }

    func joinDate(context: AccountContext, groupId: EnginePeer.Id, memberId: EnginePeer.Id, controller: ViewController?) -> Joined? {
        // Basic groups only: see the type's comment (no network).
        guard groupId.namespace == Namespaces.Peer.CloudGroup else {
            return nil
        }
        let key = "\(context.account.id.mt.rawValue):\(groupId.mtKey.stringValue):\(memberId.mtKey.stringValue)"
        self.lock.lock()
        if let state = self.states[key] {
            self.lock.unlock()
            switch state {
            case let .known(joined):
                return joined
            case .loading:
                return nil
            }
        }
        self.states[key] = .loading
        self.lock.unlock()

        let title: Signal<String, NoError> = context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: groupId))
        |> map { peer -> String in
            guard let peer else {
                return ""
            }
            switch peer {
            case let .channel(channel):
                return channel.title
            case let .legacyGroup(group):
                return group.title
            default:
                return ""
            }
        }
        // The group's cached participants (Postbox), never the network.
        let date: Signal<Int32?, NoError> = context.engine.data.get(TelegramEngine.EngineData.Item.Peer.LegacyGroupParticipants(id: groupId))
        |> map { participants -> Int32? in
            guard case let .known(list) = participants else {
                return nil
            }
            for participant in list where participant.peerId == memberId {
                switch participant {
                case let .member(_, _, invitedAt, _), let .admin(_, _, invitedAt, _):
                    return invitedAt
                case .creator:
                    return nil
                }
            }
            return nil
        }
        let _ = (combineLatest(date |> take(1), title)
        |> deliverOnMainQueue).start(next: { [weak controller] date, title in
            var joined: Joined?
            if let date, date > 0 {
                joined = Joined(date: date, groupTitle: title)
            }
            self.lock.lock()
            self.states[key] = .known(joined)
            self.lock.unlock()
            if joined != nil {
                MTPeerInfoHooks.requestSafeLayout(controller)
                MTPeerInfoHooks.invalidateLayout()
            }
        })
        return nil
    }
}

/// The own profile header: the animated background behind the avatar. Attached once per header node;
/// the per-layout work is a frame update.
///
/// The background banner comes with the header layout (`MTPeerInfoHeader.backgroundContainerView`);
/// the first subview of the header is only the fallback. It is kept weakly.
private final class MTProfileHeaderDecor {
    private static var key: UInt8 = 0

    private weak var hostView: UIView?
    private let isProfileV2Host: Bool
    private var videoView: MTLoopingVideoView?
    private weak var bannerView: UIView?
    private var disposable: Disposable?
    private var lastWidth: CGFloat = 0.0

    private init(hostView: UIView, isProfileV2Host: Bool) {
        self.hostView = hostView
        self.isProfileV2Host = isProfileV2Host
        self.disposable = (MTProfileBackgroundSettings.signal
        |> deliverOnMainQueue).start(next: { [weak self] _ in
            self?.applyBackground()
        })
    }

    deinit {
        self.disposable?.dispose()
    }

    static func update(_ header: MTPeerInfoHeader) {
        MTProfileDecor.activeAccountPeerId = header.context.account.peerId
        let isOwn = header.isSettings || header.peer?.id == header.context.account.peerId
        if !isOwn {
            return
        }
        let targetView = header.resolvedHostView
        let assocHost = header.associationObject
        let decor: MTProfileHeaderDecor
        if let current = objc_getAssociatedObject(assocHost, &MTProfileHeaderDecor.key) as? MTProfileHeaderDecor {
            decor = current
        } else {
            decor = MTProfileHeaderDecor(hostView: targetView, isProfileV2Host: header.hostView != nil)
            objc_setAssociatedObject(assocHost, &MTProfileHeaderDecor.key, decor, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        decor.hostView = targetView
        decor.lastWidth = header.width
        if let bannerView = header.backgroundContainerView {
            decor.bannerView = bannerView
        }
        decor.applyBackground()
    }

    private func applyBackground() {
        guard let hostView = self.hostView else {
            return
        }
        let settings = MTProfileBackgroundSettings.current()
        guard settings.enabled, let url = MTAnimatedBackgrounds.fileURL(.profile) else {
            if let videoView = self.videoView {
                self.videoView = nil
                videoView.setVideo(url: nil, version: 0)
                videoView.removeFromSuperview()
            }
            return
        }
        // The header's background banner (cover, emoji pattern); the video goes right above it,
        // under the avatar, the name and the buttons.
        guard let banner = self.bannerView ?? hostView.subviews.first(where: { !($0 is MTLoopingVideoView) }) else {
            return
        }
        let videoView: MTLoopingVideoView
        if let current = self.videoView {
            videoView = current
        } else {
            videoView = MTLoopingVideoView(frame: CGRect())
            videoView.isUserInteractionEnabled = false
            self.videoView = videoView
        }
        if self.isProfileV2Host, let bannerContainer = self.bannerView {
            if videoView.superview !== bannerContainer {
                bannerContainer.insertSubview(videoView, at: 0)
            }
            videoView.frame = bannerContainer.bounds
        } else {
            if videoView.superview !== hostView {
                if banner.superview === hostView {
                    hostView.insertSubview(videoView, aboveSubview: banner)
                } else {
                    hostView.insertSubview(videoView, at: 0)
                }
            }
            let bannerBottom = banner.frame.maxY
            videoView.frame = CGRect(x: 0.0, y: 0.0, width: max(self.lastWidth, banner.frame.width), height: max(0.0, bannerBottom))
        }
        videoView.alpha = CGFloat(settings.opacity)
        videoView.setVideo(url: url, version: settings.version)
    }
}

struct MTProfileBackgroundSettings: Equatable {
    var enabled: Bool
    var opacity: Double
    var version: Int

    static func current() -> MTProfileBackgroundSettings {
        return MTProfileBackgroundSettings(enabled: MTAppearanceSettings.profileBackground.value, opacity: mtClampPercent(MTAppearanceSettings.profileBackgroundOpacity.value), version: MTAppearanceSettings.profileBackgroundVersion.value)
    }

    static var signal: Signal<MTProfileBackgroundSettings, NoError> {
        return MTSettingsStore.shared.revision
        |> map { _ -> MTProfileBackgroundSettings in
            return MTProfileBackgroundSettings.current()
        }
        |> distinctUntilChanged
    }
}
