import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import ContextUI
import AppBundle
import PeerInfoUI
import MTCore
import MTHooks
import MTFeaturesShared

/// Items MTExtras adds to the «…» menu of a group's or channel's profile (MTPeerInfoHooks.menuItems):
/// «Администраторы» for every member of a group.
enum MTExtrasProfileMenu {
    static func register() {
        MTPeerInfoHooks.menuItems.register({ info in
            return MTExtrasProfileMenu.items(info)
        })
    }

    private static func items(_ info: MTPeerInfoContext) -> [ContextMenuItem] {
        if info.isSettings || !MTProfileVisibilitySettings.showGroupAdmins.value {
            return []
        }
        let chatPeer = info.chatPeer ?? info.peer
        var items: [ContextMenuItem] = []
        if case let .channel(channel) = chatPeer {
            if MTExtrasSettings.administratorsMenuItem.value, case .group = channel.info {
                items.append(MTExtrasProfileMenu.administratorsItem(info, peerId: chatPeer.id))
            }
        }
        return items
    }

    private static func administratorsItem(_ info: MTPeerInfoContext, peerId: EnginePeer.Id) -> ContextMenuItem {
        let context = info.context
        let controller = info.controller
        return .action(ContextMenuActionItem(text: MTStrings.Extras.Profile.administrators, icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Groups"), color: theme.contextMenu.primaryColor)
        }, action: { [weak controller] _, f in
            f(.dismissWithoutContent)
            controller?.push(channelAdminsController(context: context, peerId: peerId))
        }))
    }
}
