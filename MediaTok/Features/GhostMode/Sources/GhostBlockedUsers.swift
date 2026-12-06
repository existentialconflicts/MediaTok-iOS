import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import MTCore
import MTHooks
import ChatListUI
import MTFeaturesShared

/// The blocked list of each account, for «Скрыть сообщения заблокированных». One loader per account,
/// only while the switch is on; it walks every page (the old code stopped at the first 200) and is
/// refreshed from the foreground scheduler — chat screens never create their own lists any more.
/// Lookups read an immutable set: the history builder asks for every message.
final class MTGhostBlockedPeers {
    static let shared = MTGhostBlockedPeers()

    private let sets = Atomic<[MTAccountID: Set<PeerId>]>(value: [:])
    // Main thread.
    private var loaders: [MTAccountID: (BlockedPeersContext, Disposable)] = [:]

    private init() {
    }

    func contains(_ peerId: PeerId, account: MTAccountID) -> Bool {
        guard MTGhostSettings.hideBlockedMessages.value(for: account) else {
            return false
        }
        return self.sets.with { $0[account]?.contains(peerId) ?? false }
    }

    /// Main thread.
    func reload(context: AccountContext) {
        let account = context.account.id.mt
        guard MTGhostSettings.hideBlockedMessages.value(for: account) else {
            self.clear(account: account)
            return
        }
        if self.loaders[account] != nil {
            return
        }
        let blockedContext = BlockedPeersContext(account: context.account, subject: .blocked)
        let disposable = (blockedContext.state
        |> deliverOnMainQueue).start(next: { [weak self, weak blockedContext] state in
            guard let self = self else {
                return
            }
            if state.canLoadMore {
                if !state.isLoadingMore {
                    blockedContext?.loadMore()
                }
                return
            }
            let peerIds = Set(state.peers.map { $0.peerId })
            let _ = self.sets.modify { current in
                var current = current
                current[account] = peerIds
                return current
            }
            // Done: drop the context, the set is what the hooks read.
            Queue.mainQueue().async {
                if let (_, disposable) = self.loaders.removeValue(forKey: account) {
                    disposable.dispose()
                }
            }
        })
        self.loaders[account] = (blockedContext, disposable)
    }

    func clear(account: MTAccountID) {
        if let (_, disposable) = self.loaders.removeValue(forKey: account) {
            disposable.dispose()
        }
        let _ = self.sets.modify { current in
            var current = current
            current.removeValue(forKey: account)
            return current
        }
    }

    /// Whether a message of a group or channel comes from a blocked author.
    /// Direct messages (CloudUser / SecretChat) are NEVER hidden, and when `hideBlockedMessages`
    /// is off (`false`), nothing is ever hidden.
    func isHidden(_ message: Message, account: MTAccountID, accountPeerId: PeerId) -> Bool {
        guard MTGhostSettings.hideBlockedMessages.value(for: account) else {
            return false
        }
        let namespace = message.id.peerId.namespace
        guard namespace != Namespaces.Peer.CloudUser && namespace != Namespaces.Peer.SecretChat else {
            return false
        }
        guard namespace == Namespaces.Peer.CloudGroup || namespace == Namespaces.Peer.CloudChannel else {
            return false
        }
        guard let author = message.author, author.id != accountPeerId, author.id != message.id.peerId else {
            return false
        }
        return self.contains(author.id, account: account)
    }

    static func register() {
        MTChatScreenHooks.hidesMessage.register({ message, context, _ in
            let account = context.account.id.mt
            guard MTGhostSettings.hideBlockedMessages.value(for: account) else {
                return false
            }
            let ns = message.id.peerId.namespace
            if ns == Namespaces.Peer.CloudUser || ns == Namespaces.Peer.SecretChat {
                return false
            }
            return MTGhostBlockedPeers.shared.isHidden(message, account: account, accountPeerId: context.account.peerId)
        })
        MTChatListHooks.previewText.register({ rowContext in
            let context = rowContext.context
            guard let message = rowContext.messages.last?._asMessage() else {
                return nil
            }
            if !MTGhostBlockedPeers.shared.isHidden(message, account: context.account.id.mt, accountPeerId: context.account.peerId) {
                return nil
            }
            let fontSize = context.sharedContext.currentPresentationData.with { $0 }.listsFontSize.itemListBaseFontSize
            return NSAttributedString(string: MTStrings.GhostMode.Blocked.hiddenPreview, font: Font.regular(floor(fontSize * 15.0 / 17.0)), textColor: rowContext.theme.chatList.messageTextColor)
        }, order: 200)
        // The author line of a hidden message goes with it.
        MTChatListHooks.hidesLastMessageAuthor.register({ rowContext in
            let context = rowContext.context
            guard let message = rowContext.messages.last?._asMessage() else {
                return false
            }
            return MTGhostBlockedPeers.shared.isHidden(message, account: context.account.id.mt, accountPeerId: context.account.peerId)
        })
    }
}
