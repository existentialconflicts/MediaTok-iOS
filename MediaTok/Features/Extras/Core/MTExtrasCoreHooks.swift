// Compiled into TelegramCore (filegroup //MediaTok/Features/Extras:TelegramCoreSources).
// Points of the extended features that TelegramCore itself calls. Handlers are
// registered by `MTExtrasShared.register()` (MTFeaturesShared), which reads the settings.
// An empty point = upstream.

import Foundation
import Postbox
import SwiftSignalKit
import MTCore

public enum MTExtrasCoreHooks {
    /// Policy (any `true`): an in-chat text search the server answered with nothing looks for the
    /// query inside the words of the messages already on this device.
    public static let searchesPartialWords = MTHookPoint<() -> Bool>("extras.searchesPartialWords")

    /// Transformer of the text a restricted chat or message shows: `(text, reason, platform)`.
    public static let restrictionText = MTHookPoint<(String, String, String) -> String>("extras.restrictionText")
}

/// MediaTok hook target: `PeerUtils.restrictionText` and `RestrictedContentMessageAttribute.platformText`.
public func mtExtrasRestrictionText(_ text: String, reason: String, platform: String) -> String {
    if MTExtrasCoreHooks.restrictionText.isEmpty {
        return text
    }
    var result = text
    for handler in MTExtrasCoreHooks.restrictionText.handlers {
        result = handler(result, reason, platform)
    }
    return result
}

/// How many of the latest messages of a chat the on-device supplement/fallback looks through.
private let mtExtrasSearchScanLimit = 3000
/// How many results it merges at most.
private let mtExtrasSearchResultLimit = 200

private func mtExtrasSearchesPartialWords() -> Bool {
    if MTExtrasCoreHooks.searchesPartialWords.isEmpty {
        return false
    }
    for handler in MTExtrasCoreHooks.searchesPartialWords.handlers where handler() {
        return true
    }
    return false
}

/// MediaTok hook target: `TelegramEngine.Messages.searchMessages`. The upstream signal unchanged while
/// nobody asks for the supplement, and for every page after the first.
func mtExtrasWrapSearch(_ signal: Signal<(SearchMessagesResult, SearchMessagesState), NoError>, account: Account, location: SearchMessagesLocation, query: String, state: SearchMessagesState?) -> Signal<(SearchMessagesResult, SearchMessagesState), NoError> {
    if MTExtrasCoreHooks.searchesPartialWords.isEmpty || state != nil {
        return signal
    }
    return signal
    |> mapToSignal { result -> Signal<(SearchMessagesResult, SearchMessagesState), NoError> in
        return mtExtrasSearchFallback(account: account, location: location, query: query, state: state, result: result)
    }
}

private func mtExtrasNormalizeSearchText(_ value: String) -> String {
    return value
        .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        .replacingOccurrences(of: "ё", with: "е")
}

/// Telegram's server search splits only on whole words without Russian/Cyrillic morphology, so searching
/// a root or word form often returns 0 or 1 exact hit even when the chat has dozens of matching messages.
/// On the first page of an in-chat text search, we ALWAYS scan the on-device Postbox history for
/// case/diacritic-insensitive + е/ё-normalized substring matches (and multi-word queries) and merge any
/// missing hits directly into the server results in newest-first order.
func mtExtrasSearchFallback(account: Account, location: SearchMessagesLocation, query: String, state: SearchMessagesState?, result: (SearchMessagesResult, SearchMessagesState)) -> Signal<(SearchMessagesResult, SearchMessagesState), NoError> {
    if state != nil || !mtExtrasSearchesPartialWords() {
        return .single(result)
    }
    guard case let .peer(peerId, fromId, tags, reactions, threadId, minDate, maxDate) = location else {
        return .single(result)
    }
    if tags != nil || reactions != nil {
        return .single(result)
    }
    if (minDate ?? 0) != 0 || (maxDate ?? 0) != 0 {
        return .single(result)
    }
    let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmedQuery.isEmpty {
        return .single(result)
    }
    let queryTokens = trimmedQuery
        .split(whereSeparator: { $0.isWhitespace })
        .map { mtExtrasNormalizeSearchText(String($0)) }
        .filter { !$0.isEmpty }
    if queryTokens.isEmpty {
        return .single(result)
    }
    return account.postbox.transaction { transaction -> (SearchMessagesResult, SearchMessagesState) in
        let view = transaction.getMessagesHistoryViewState(input: .single(peerId: peerId, threadId: threadId), ignoreMessagesInTimestampRange: nil, ignoreMessageIds: Set(), count: mtExtrasSearchScanLimit, clipHoles: false, anchor: .upperBound, namespaces: .just(Set([Namespaces.Message.Cloud])))
        let existingIds = Set(result.0.messages.map(\.id))
        var extraMessages: [Message] = []
        for entry in view.entries.reversed() {
            let message = entry.message
            if existingIds.contains(message.id) {
                continue
            }
            if let fromId, message.author?.id != fromId {
                continue
            }
            let text = message.text
            if text.isEmpty {
                continue
            }
            let normalizedText = mtExtrasNormalizeSearchText(text)
            let allMatched = queryTokens.allSatisfy { tok in
                normalizedText.contains(tok)
            }
            if !allMatched {
                continue
            }
            extraMessages.append(message)
            if extraMessages.count >= mtExtrasSearchResultLimit {
                break
            }
        }
        if extraMessages.isEmpty {
            return result
        }
        var combined = result.0.messages + extraMessages
        combined.sort { lhs, rhs in
            if lhs.index != rhs.index {
                return lhs.index > rhs.index
            }
            return lhs.id > rhs.id
        }
        var readStates = result.0.readStates
        if readStates[peerId] == nil, let readState = transaction.getCombinedPeerReadState(peerId) {
            readStates[peerId] = readState
        }
        let newTotal = max(result.0.totalCount + Int32(extraMessages.count), Int32(combined.count))
        return (SearchMessagesResult(messages: combined, readStates: readStates, threadInfo: result.0.threadInfo, totalCount: newTotal, completed: result.0.completed), result.1)
    }
}
