// Compiled into TelegramCore (filegroup //MediaTok/MTHooks:TelegramCoreHookSources).
// "Pinned chats beyond the server limit": the server keeps a prefix of a pinned list, a feature
// keeps the rest as a local tail. The points cover every place where a pinned list is limited, where
// the server's list replaces the stored one and where the stored list goes to the server — for
// «Чаты», the archive and «Избранное». Folders are not covered: a folder's pins are not limited on
// their own (only the folder's size is, and the whole folder is synchronized with the server).
// Handlers run inside Postbox transactions: snapshot reads, and the feature's own Postbox records
// through the passed `Transaction` only.

import Foundation
import Postbox
import MTCore

/// A pinned list with its own server limit.
public enum MTPinnedList: Equatable {
    /// «Чаты» (`.root`) or the archive (`.group(1)`): `transaction.getPinnedItemIds(groupId:)`.
    case chats(PeerGroupId)
    /// «Избранное»: pinned dialogs of Saved Messages, `transaction.getPeerPinnedThreads(peerId:)` of
    /// the account's own peer (a thread id is `PeerId.toInt64()` of the chat).
    case savedMessages
}

public struct MTPinLimitRequest {
    public let list: MTPinnedList
    /// The limit the server configuration allows this account (Premium included).
    public let serverLimit: Int
    public let isPremium: Bool
    public let accountPeerId: PeerId
}

public struct MTPinnedListRequest {
    public let list: MTPinnedList
    public let accountPeerId: PeerId
    /// The list stored on this device now (`listToServer`: the list just stored).
    public let local: [PinnedItemId]
    /// `listFromServer`: the server's list, about to replace `local`. `listToServer`: the list about
    /// to go to the server.
    public let proposed: [PinnedItemId]
    /// The limit the server allows this account for this list (Premium included) — the same value
    /// upstream checks when a chat is pinned.
    public let serverLimit: Int
    /// The current transaction: for the feature's own Postbox records.
    public let transaction: Transaction
}

/// One synchronization of «Чаты» or the archive (`messages.getPinnedDialogs`).
public struct MTPinnedSyncRequest {
    public let groupId: PeerGroupId
    public let accountPeerId: PeerId
    /// The stored list when the first change that is not synchronized yet was made; upstream treats
    /// it as what the server had.
    public let previous: [PinnedItemId]
    /// The stored list when the synchronization started.
    public let local: [PinnedItemId]
    /// The server's list.
    public let remote: [PinnedItemId]
    /// Upstream's merge of the three: what upstream stores and sends.
    public let merged: [PinnedItemId]
    public let serverLimit: Int
    /// The current transaction: for the feature's own Postbox records.
    public let transaction: Transaction
}

public struct MTPinnedSyncResult {
    /// Stored on this device.
    public let stored: [PinnedItemId]
    /// Sent to the server (`messages.reorderPinnedDialogs`); secret chats are dropped on the wire as
    /// upstream does.
    public let toServer: [PinnedItemId]

    public init(stored: [PinnedItemId], toServer: [PinnedItemId]) {
        self.stored = stored
        self.toServer = toServer
    }
}

public struct MTPinnedLocalNormalizeRequest {
    public let groupId: PeerGroupId
    public let accountPeerId: PeerId
    public let itemIds: [PinnedItemId]
    public let isUserReorder: Bool
    public let transaction: Transaction
}

public enum MTPinnedChatsHooks {
    /// Policy: how many chats may be pinned locally in a list (nil = the server limit). Asked when a
    /// chat is pinned in «Чаты», the archive or «Избранное»; never for folders.
    public static let pinLimit = MTHookPoint<(MTPinLimitRequest) -> Int?>("pinnedChats.pinLimit")

    /// Transformer: normalizes local pin order after a toggle or drag-reorder (e.g. keeping Top-Locked
    /// pins above regular pins in "All Chats").
    public static let normalizeLocalPins = MTHookPoint<(MTPinnedLocalNormalizeRequest) -> [PinnedItemId]>("pinnedChats.normalizeLocalPins")

    /// Transformer: the list stored when the server's list arrives (chat list holes, account state
    /// reset, the first page of Saved Messages, a reorder of Saved Messages pins from the server).
    public static let listFromServer = MTHookPoint<(MTPinnedListRequest) -> [PinnedItemId]>("pinnedChats.listFromServer")

    /// Policy: the merge of a «Чаты» / archive synchronization — what is stored and what goes to the
    /// server. The first non-nil answer wins; nil everywhere = upstream's merge.
    public static let sync = MTHookPoint<(MTPinnedSyncRequest) -> MTPinnedSyncResult?>("pinnedChats.sync")

    /// Transformer: the Saved Messages list sent to the server (`messages.reorderPinnedSavedDialogs`)
    /// when a chat is pinned or the pins are reordered there.
    public static let listToServer = MTHookPoint<(MTPinnedListRequest) -> [PinnedItemId]>("pinnedChats.listToServer")
}

public enum MTLimitHooks {
    /// Policy: how many recently searched chats are kept (upstream: 20).
    public static let recentSearchLimit = MTHookPoint<(Int) -> Int?>("limits.recentSearch")
}

/// The server's limit for a list, computed the way `_internal_toggleItemPinned` computes it (the
/// account's own Premium flag as the server reported it, the app configuration).
private func mtPinnedServerLimit(_ list: MTPinnedList, accountPeerId: PeerId, transaction: Transaction) -> Int {
    let isPremium = transaction.getPeer(accountPeerId)?.isPremium ?? false
    let appConfiguration = transaction.getPreferencesEntry(key: PreferencesKeys.appConfiguration)?.get(AppConfiguration.self) ?? .defaultValue
    let limits = UserLimitsConfiguration(appConfiguration: appConfiguration, isPremium: isPremium)
    switch list {
    case let .chats(groupId):
        if case .root = groupId {
            return Int(limits.maxPinnedChatCount)
        }
        return Int(limits.maxArchivedPinnedChatCount)
    case .savedMessages:
        return Int(limits.maxPinnedSavedChatCount)
    }
}

private func mtPinnedThreadId(_ itemId: PinnedItemId) -> Int64 {
    switch itemId {
    case let .peer(peerId):
        return peerId.toInt64()
    }
}

private func mtPinnedPeerId(_ itemId: PinnedItemId) -> PeerId {
    switch itemId {
    case let .peer(peerId):
        return peerId
    }
}

private func mtPinLimit(_ request: MTPinLimitRequest) -> Int {
    for handler in MTPinnedChatsHooks.pinLimit.handlers {
        if let value = handler(request) {
            return max(request.serverLimit, value)
        }
    }
    return request.serverLimit
}

/// MediaTok hook target: `_internal_toggleItemPinned` («Чаты», archive).
func mtPinnedChatsLimit(_ serverLimit: Int, groupId: PeerGroupId, isPremium: Bool, accountPeerId: PeerId) -> Int {
    if MTPinnedChatsHooks.pinLimit.isEmpty {
        return serverLimit
    }
    return mtPinLimit(MTPinLimitRequest(list: .chats(groupId), serverLimit: serverLimit, isPremium: isPremium, accountPeerId: accountPeerId))
}

/// MediaTok hook target: `TelegramEngine.Peers.toggleForumChannelTopicPinned` for the account's own
/// peer («Избранное»).
func mtPinnedSavedChatsLimit(_ serverLimit: Int, isPremium: Bool, accountPeerId: PeerId) -> Int {
    if MTPinnedChatsHooks.pinLimit.isEmpty {
        return serverLimit
    }
    return mtPinLimit(MTPinLimitRequest(list: .savedMessages, serverLimit: serverLimit, isPremium: isPremium, accountPeerId: accountPeerId))
}

private func mtPinnedListFromServer(_ list: MTPinnedList, proposed: [PinnedItemId], local: [PinnedItemId], accountPeerId: PeerId, transaction: Transaction) -> [PinnedItemId] {
    let serverLimit = mtPinnedServerLimit(list, accountPeerId: accountPeerId, transaction: transaction)
    var result = proposed
    for handler in MTPinnedChatsHooks.listFromServer.handlers {
        result = handler(MTPinnedListRequest(list: list, accountPeerId: accountPeerId, local: local, proposed: result, serverLimit: serverLimit, transaction: transaction))
    }
    return result
}

/// MediaTok hook target: the server's «Чаты» / archive list replaces the stored one (`Holes`,
/// `ResetState`).
func mtPinnedItemIdsFromServer(_ proposed: [PinnedItemId], groupId: PeerGroupId, transaction: Transaction) -> [PinnedItemId] {
    if MTPinnedChatsHooks.listFromServer.isEmpty {
        return proposed
    }
    guard let accountPeerId = mtAccountPeerId(transaction: transaction) else {
        return proposed
    }
    return mtPinnedListFromServer(.chats(groupId), proposed: proposed, local: transaction.getPinnedItemIds(groupId: groupId), accountPeerId: accountPeerId, transaction: transaction)
}

/// MediaTok hook target: `applyLoadMessageHistoryThreadsResults` — the first page of a thread list
/// carries its pins. Only the account's own peer (Saved Messages) is a pinned chat list; forums and
/// monoforums pass through untouched.
func mtPinnedSavedThreadIdsFromServer(_ threadIds: [Int64], peerId: PeerId, accountPeerId: PeerId, transaction: Transaction) -> [Int64] {
    if MTPinnedChatsHooks.listFromServer.isEmpty || peerId != accountPeerId {
        return threadIds
    }
    let local = transaction.getPeerPinnedThreads(peerId: accountPeerId).map { PinnedItemId.peer(PeerId($0)) }
    let proposed = threadIds.map { PinnedItemId.peer(PeerId($0)) }
    return mtPinnedListFromServer(.savedMessages, proposed: proposed, local: local, accountPeerId: accountPeerId, transaction: transaction).map(mtPinnedThreadId)
}

/// MediaTok hook target: replay of `updatePinnedSavedDialogs` with an order.
func mtPinnedSavedPeerIdsFromServer(_ peerIds: [PeerId], accountPeerId: PeerId, transaction: Transaction) -> [PeerId] {
    if MTPinnedChatsHooks.listFromServer.isEmpty {
        return peerIds
    }
    let local = transaction.getPeerPinnedThreads(peerId: accountPeerId).map { PinnedItemId.peer(PeerId($0)) }
    return mtPinnedListFromServer(.savedMessages, proposed: peerIds.map(PinnedItemId.peer), local: local, accountPeerId: accountPeerId, transaction: transaction).map(mtPinnedPeerId)
}

/// MediaTok hook target: `_internal_setForumChannelPinnedTopics` for the account's own peer — the
/// stored Saved Messages list (`threadIds`) is about to go to the server.
func mtPinnedSavedThreadIdsToServer(_ threadIds: [Int64], accountPeerId: PeerId, transaction: Transaction) -> [Int64] {
    if MTPinnedChatsHooks.listToServer.isEmpty {
        return threadIds
    }
    let serverLimit = mtPinnedServerLimit(.savedMessages, accountPeerId: accountPeerId, transaction: transaction)
    let stored = threadIds.map { PinnedItemId.peer(PeerId($0)) }
    var result = stored
    for handler in MTPinnedChatsHooks.listToServer.handlers {
        result = handler(MTPinnedListRequest(list: .savedMessages, accountPeerId: accountPeerId, local: stored, proposed: result, serverLimit: serverLimit, transaction: transaction))
    }
    return result.map(mtPinnedThreadId)
}

/// MediaTok hook target: `synchronizePinnedChats`, in the transaction that stores the merge. Returns
/// what to store and what to send; upstream's merge for both while the point is empty.
func mtPinnedChatsSync(previous: [PinnedItemId], local: [PinnedItemId], remote: [PinnedItemId], merged: [PinnedItemId], groupId: PeerGroupId, accountPeerId: PeerId, transaction: Transaction) -> (stored: [PinnedItemId], toServer: [PinnedItemId]) {
    if MTPinnedChatsHooks.sync.isEmpty {
        return (merged, merged)
    }
    let request = MTPinnedSyncRequest(groupId: groupId, accountPeerId: accountPeerId, previous: previous, local: local, remote: remote, merged: merged, serverLimit: mtPinnedServerLimit(.chats(groupId), accountPeerId: accountPeerId, transaction: transaction), transaction: transaction)
    for handler in MTPinnedChatsHooks.sync.handlers {
        if let result = handler(request) {
            return (result.stored, result.toServer)
        }
    }
    return (merged, merged)
}

/// MediaTok hook target: `_internal_toggleItemPinned` and `_internal_reorderPinnedItemIds`.
func mtNormalizeLocalPinnedItemIds(_ itemIds: [PinnedItemId], groupId: PeerGroupId, accountPeerId: PeerId?, isUserReorder: Bool, transaction: Transaction) -> [PinnedItemId] {
    guard !MTPinnedChatsHooks.normalizeLocalPins.isEmpty else {
        return itemIds
    }
    guard let resolvedAccountPeerId = accountPeerId ?? mtAccountPeerId(transaction: transaction) else {
        return itemIds
    }
    var result = itemIds
    for handler in MTPinnedChatsHooks.normalizeLocalPins.handlers {
        result = handler(MTPinnedLocalNormalizeRequest(groupId: groupId, accountPeerId: resolvedAccountPeerId, itemIds: result, isUserReorder: isUserReorder, transaction: transaction))
    }
    return result
}

func mtRecentSearchLimit(_ limit: Int) -> Int {
    if MTLimitHooks.recentSearchLimit.isEmpty {
        return limit
    }
    for handler in MTLimitHooks.recentSearchLimit.handlers {
        if let value = handler(limit) {
            return value
        }
    }
    return limit
}
