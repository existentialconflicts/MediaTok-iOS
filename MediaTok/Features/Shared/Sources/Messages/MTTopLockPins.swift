import Foundation
import Postbox
import TelegramCore
import MTCore

/// Top-Locked Pins ("Зафиксировать сверху") for the main "All Chats" (`.root`, no folder filter) list.
/// Top-locked chats always stay pinned above regular pins, are immune to normal pin operations and
/// server pin sync, place newly top-locked chats at the top of the block, and allow drag-reordering
/// within the top-locked block.
public enum MTTopLockPins {
    public static let byAccountPeer = MTSetting<[String: [Int64]]>("chats.topLockPinsByPeer", default: [:])

    private static let lock = NSLock()

    public static func declare() {
        let _ = MTTopLockPins.byAccountPeer.value
    }

    private static func key(for accountPeerId: PeerId) -> String {
        return "\(accountPeerId.toInt64())"
    }

    public static func orderedPeerIds(accountPeerId: PeerId) -> [Int64] {
        self.lock.lock()
        let result = MTTopLockPins.byAccountPeer.value[key(for: accountPeerId)] ?? []
        self.lock.unlock()
        return result
    }

    public static func isTopLocked(_ peerId: PeerId, accountPeerId: PeerId) -> Bool {
        let target = peerId.toInt64()
        self.lock.lock()
        let list = MTTopLockPins.byAccountPeer.value[key(for: accountPeerId)] ?? []
        let found = list.contains(target)
        self.lock.unlock()
        return found
    }

    public static func setOrderedPeerIds(_ ids: [Int64], accountPeerId: PeerId) {
        var unique: [Int64] = []
        var seen = Set<Int64>()
        for id in ids where seen.insert(id).inserted {
            unique.append(id)
        }
        self.lock.lock()
        var map = MTTopLockPins.byAccountPeer.value
        let k = key(for: accountPeerId)
        if unique.isEmpty {
            map.removeValue(forKey: k)
        } else {
            map[k] = unique
        }
        MTTopLockPins.byAccountPeer.set(map)
        self.lock.unlock()
    }

    /// Toggles top-lock status for `peerId`. Newly top-locked chats are inserted at index 0 (top of block).
    /// Returns `true` if now top-locked, `false` if unlocked.
    @discardableResult
    public static func toggle(_ peerId: PeerId, accountPeerId: PeerId) -> Bool {
        let raw = peerId.toInt64()
        var list = orderedPeerIds(accountPeerId: accountPeerId)
        if let idx = list.firstIndex(of: raw) {
            list.remove(at: idx)
            setOrderedPeerIds(list, accountPeerId: accountPeerId)
            return false
        } else {
            list.insert(raw, at: 0)
            setOrderedPeerIds(list, accountPeerId: accountPeerId)
            return true
        }
    }

    /// Enforces top-lock invariants on a `.root` chat list pinned order.
    /// - When `isUserReorder == true`: updates the top-locked block's internal order to match the
    ///   user's drag order while keeping every top-locked item strictly above regular pins.
    /// - When `isUserReorder == false`: prepends all top-locked items in their locked order ahead
    ///   of all regular pins, preventing regular pin/unpin or server sync from displacing them.
    public static func enforceTopLockOrder(
        items: [PinnedItemId],
        accountPeerId: PeerId,
        isUserReorder: Bool
    ) -> [PinnedItemId] {
        let lockedRaw = orderedPeerIds(accountPeerId: accountPeerId)
        if lockedRaw.isEmpty {
            return items
        }
        let lockedSet = Set(lockedRaw)

        if isUserReorder {
            var draggedLockedRaw: [Int64] = []
            var nonLocked: [PinnedItemId] = []
            for item in items {
                switch item {
                case let .peer(pid):
                    let raw = pid.toInt64()
                    if lockedSet.contains(raw) {
                        draggedLockedRaw.append(raw)
                    } else {
                        nonLocked.append(item)
                    }
                }
            }
            // Append any locked peers missing from the dragged slice (e.g. partial list) at the end of the locked block.
            for raw in lockedRaw where !draggedLockedRaw.contains(raw) {
                draggedLockedRaw.append(raw)
            }
            if draggedLockedRaw != lockedRaw {
                setOrderedPeerIds(draggedLockedRaw, accountPeerId: accountPeerId)
            }
            let lockedItems = draggedLockedRaw.map { PinnedItemId.peer(PeerId($0)) }
            return lockedItems + nonLocked
        } else {
            let lockedItems = lockedRaw.map { PinnedItemId.peer(PeerId($0)) }
            let regular = items.filter { item in
                switch item {
                case let .peer(pid):
                    return !lockedSet.contains(pid.toInt64())
                }
            }
            return lockedItems + regular
        }
    }
}
