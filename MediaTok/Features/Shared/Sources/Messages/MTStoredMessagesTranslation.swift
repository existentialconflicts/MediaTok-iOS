import Foundation
import Postbox
import SwiftSignalKit
import TelegramCore
import MTCore

/// Translates stored messages of a chat through a translator of plain texts and keeps the result in
/// `TranslationMessageAttribute`, like upstream: the text, a poll's question, options and solution,
/// a voice message's transcription. Rich messages (an InstantPage body) are not touched here.
///
/// Two users: the Google / system providers (MTMessages, `MTTranslationHooks.translateMessages`) and
/// the chat translation without Premium through Telegram's own text translation
/// (`MTMessagesPolicy.translateChatWithoutPremium`).
public enum MTStoredMessagesTranslation {
    public typealias TranslateTexts = ([(String, [MessageTextEntity])]) -> Signal<[(String, [MessageTextEntity])], TranslationError>

    private enum Item {
        case text(MessageId, String, [MessageTextEntity])
        case coalescedBurst(anchorId: MessageId, count: Int, stitchedText: String, shiftedEntities: [MessageTextEntity])
        case poll(MessageId, TelegramMediaPoll)
        case transcription(MessageId, String)
    }

    private static func collectCoalescedTextItems(from run: [Message], config: MTBurstCoalescerConfig) -> [Item] {
        guard config.aiCoalescingEnabled && run.count > 1 else {
            return run.map { m in
                .text(m.id, m.text, m.textEntitiesAttribute?.entities ?? [])
            }
        }
        let sortedRun = run.sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp {
                return lhs.timestamp < rhs.timestamp
            }
            return lhs.id.id < rhs.id.id
        }
        var byId: [Int32: Message] = [:]
        var originalEntitiesByMsg: [Int32: [MessageTextEntity]] = [:]
        var inputs: [MTCoalescableMessage] = []
        inputs.reserveCapacity(sortedRun.count)

        for m in sortedRun {
            byId[m.id.id] = m
            let ents = m.textEntitiesAttribute?.entities ?? []
            originalEntitiesByMsg[m.id.id] = ents
            let mappedEnts: [MTCoalescableEntity] = ents.enumerated().map { idx, ent in
                MTCoalescableEntity(
                    startUtf16: ent.range.lowerBound,
                    endUtf16: ent.range.upperBound,
                    kindTag: "\(m.id.id):\(idx)"
                )
            }
            let replyId = m.attributes.compactMap { $0 as? ReplyMessageAttribute }.first?.messageId.id
            let isGroup = m.id.peerId.namespace != Namespaces.Peer.CloudUser && m.id.peerId.namespace != Namespaces.Peer.SecretChat
            let authorRaw = (m.author?.id ?? m.id.peerId).toInt64()
            let hasIncompatibleMedia = m.media.contains { media in
                !(media is TelegramMediaWebpage)
            }
            inputs.append(MTCoalescableMessage(
                id: m.id.id,
                peerId: m.id.peerId.toInt64(),
                authorId: authorRaw,
                threadId: m.threadId ?? 0,
                isOutgoing: !m.flags.contains(.Incoming),
                isGroupChat: isGroup,
                timestamp: m.timestamp,
                replyToMessageId: replyId,
                isForwarded: m.forwardInfo != nil,
                isServiceOrIncompatibleMedia: hasIncompatibleMedia,
                text: m.text,
                entities: mappedEnts
            ))
        }

        let bursts = MTBurstCoalescerEngine.coalesce(inputs, config: config)
        var out: [Item] = []
        out.reserveCapacity(bursts.count)

        for burst in bursts {
            guard let anchorMsg = byId[burst.anchorMessageId] else {
                continue
            }
            if !burst.isMultiMessageBurst {
                out.append(.text(anchorMsg.id, anchorMsg.text, anchorMsg.textEntitiesAttribute?.entities ?? []))
                continue
            }
            let stitchedLenUtf16 = (burst.stitchedText as NSString).length
            var reconstructed: [MessageTextEntity] = []
            for shifted in burst.shiftedEntities {
                let parts = shifted.kindTag.split(separator: ":")
                guard parts.count == 2,
                      let origMsgId = Int32(parts[0]),
                      let origIdx = Int(parts[1]),
                      let origList = originalEntitiesByMsg[origMsgId],
                      origIdx >= 0 && origIdx < origList.count else {
                    continue
                }
                let lower = max(0, min(stitchedLenUtf16, shifted.startUtf16))
                let upper = max(lower, min(stitchedLenUtf16, shifted.endUtf16))
                if upper > lower {
                    reconstructed.append(MessageTextEntity(range: lower ..< upper, type: origList[origIdx].type))
                }
            }
            out.append(.coalescedBurst(
                anchorId: anchorMsg.id,
                count: burst.count,
                stitchedText: burst.stitchedText,
                shiftedEntities: reconstructed
            ))
        }
        return out
    }

    /// `maxTextsPerCall`: the most texts one translator call gets (a poll is never split); nil = all
    /// in one call. Calls go one after another: a burst of parallel requests is what a server limits.
    public static func translate(postbox: Postbox, messageIds: [MessageId], toLang: String, maxTextsPerCall: Int? = nil, translateTexts: @escaping TranslateTexts) -> Signal<Void, TranslationError> {
        let burstConfig = MTBurstCoalescerStore.shared.currentConfig()
        return postbox.transaction { transaction -> [Item] in
            var items: [Item] = []
            var pendingPlainTextRun: [Message] = []
            func flushPlainTextRun() {
                if !pendingPlainTextRun.isEmpty {
                    items.append(contentsOf: MTStoredMessagesTranslation.collectCoalescedTextItems(from: pendingPlainTextRun, config: burstConfig))
                    pendingPlainTextRun.removeAll(keepingCapacity: true)
                }
            }
            for id in messageIds {
                guard let message = transaction.getMessage(id) else {
                    continue
                }
                if message.attributes.contains(where: { $0 is RichTextMessageAttribute }) {
                    flushPlainTextRun()
                    continue
                }
                if let poll = message.media.first(where: { $0 is TelegramMediaPoll }) as? TelegramMediaPoll {
                    flushPlainTextRun()
                    items.append(.poll(id, poll))
                } else if let transcription = message.attributes.first(where: { $0 is AudioTranscriptionMessageAttribute }) as? AudioTranscriptionMessageAttribute, !transcription.text.isEmpty, !transcription.isPending {
                    flushPlainTextRun()
                    items.append(.transcription(id, transcription.text))
                } else if !message.text.isEmpty {
                    pendingPlainTextRun.append(message)
                }
            }
            flushPlainTextRun()
            return items
        }
        |> castError(TranslationError.self)
        |> mapToSignal { items -> Signal<Void, TranslationError> in
            if items.isEmpty {
                return .single(Void())
            }
            var batches: [[Item]] = [[]]
            var batchSize = 0
            for item in items {
                let size = MTStoredMessagesTranslation.texts(of: item).count
                if let maxTextsPerCall, batchSize > 0, batchSize + size > maxTextsPerCall {
                    batches.append([])
                    batchSize = 0
                }
                batches[batches.count - 1].append(item)
                batchSize += size
            }
            var signal: Signal<Void, TranslationError> = .single(Void())
            for batch in batches {
                signal = signal
                |> mapToSignal { _ -> Signal<Void, TranslationError> in
                    return MTStoredMessagesTranslation.translate(batch: batch, postbox: postbox, toLang: toLang, translateTexts: translateTexts)
                }
            }
            return signal
        }
    }

    private static func texts(of item: Item) -> [(String, [MessageTextEntity])] {
        switch item {
        case let .text(_, text, entities):
            return [(text, entities)]
        case let .coalescedBurst(_, _, stitchedText, shiftedEntities):
            return [(stitchedText, shiftedEntities)]
        case let .poll(_, poll):
            var texts: [(String, [MessageTextEntity])] = [(poll.text, poll.textEntities)]
            for option in poll.options {
                texts.append((option.text, option.entities))
            }
            if let solution = poll.results.solution {
                texts.append((solution.text, solution.entities))
            }
            return texts
        case let .transcription(_, text):
            return [(text, [])]
        }
    }

    private static func translate(batch: [Item], postbox: Postbox, toLang: String, translateTexts: @escaping TranslateTexts) -> Signal<Void, TranslationError> {
        var texts: [(String, [MessageTextEntity])] = []
        for item in batch {
            texts.append(contentsOf: MTStoredMessagesTranslation.texts(of: item))
        }
        return translateTexts(texts)
        |> mapToSignal { results -> Signal<Void, TranslationError> in
            return postbox.transaction { transaction -> Void in
                var cursor = 0
                func next() -> (String, [MessageTextEntity]) {
                    let value = cursor < results.count ? results[cursor] : ("", [])
                    cursor += 1
                    return value
                }
                for item in batch {
                    let id: MessageId
                    let attribute: TranslationMessageAttribute?
                    switch item {
                    case let .text(messageId, _, _):
                        id = messageId
                        let value = next()
                        attribute = value.0.isEmpty ? nil : TranslationMessageAttribute(text: value.0, entities: value.1, toLang: toLang)
                    case let .coalescedBurst(anchorId, count, _, _):
                        id = anchorId
                        let value = next()
                        if value.0.isEmpty {
                            attribute = nil
                        } else {
                            let header = "[Перевод серии из \(count) сообщений]\n"
                            let shift = (header as NSString).length
                            let fullText = header + value.0
                            let maxLen = (fullText as NSString).length
                            let shiftedEnts: [MessageTextEntity] = value.1.compactMap { e in
                                let lo = max(0, min(maxLen, e.range.lowerBound + shift))
                                let hi = max(lo, min(maxLen, e.range.upperBound + shift))
                                return hi > lo ? MessageTextEntity(range: lo ..< hi, type: e.type) : nil
                            }
                            attribute = TranslationMessageAttribute(text: fullText, entities: shiftedEnts, toLang: toLang)
                        }
                    case let .poll(messageId, poll):
                        id = messageId
                        let title = next()
                        var options: [TranslationMessageAttribute.Additional] = []
                        for option in poll.options {
                            let value = next()
                            options.append(TranslationMessageAttribute.Additional(text: value.0.isEmpty ? option.text : value.0, entities: value.0.isEmpty ? option.entities : value.1))
                        }
                        var solution: TranslationMessageAttribute.Additional?
                        if poll.results.solution != nil {
                            let value = next()
                            if !value.0.isEmpty {
                                solution = TranslationMessageAttribute.Additional(text: value.0, entities: value.1)
                            }
                        }
                        attribute = TranslationMessageAttribute(text: title.0.isEmpty ? poll.text : title.0, entities: title.0.isEmpty ? poll.textEntities : title.1, additional: options, pollSolution: solution, toLang: toLang)
                    case let .transcription(messageId, _):
                        id = messageId
                        let value = next()
                        attribute = value.0.isEmpty ? nil : TranslationMessageAttribute(text: value.0, entities: value.1, toLang: toLang)
                    }
                    // An empty answer (a service that returned fewer texts) leaves the message as it
                    // is instead of showing an empty «translation».
                    guard let attribute else {
                        continue
                    }
                    transaction.updateMessage(id, update: { current in
                        let forwardInfo = current.forwardInfo.flatMap(StoreMessageForwardInfo.init)
                        var attributes = current.attributes.filter { !($0 is TranslationMessageAttribute) }
                        attributes.append(attribute)
                        return .update(StoreMessage(id: current.id, customStableId: nil, globallyUniqueId: current.globallyUniqueId, groupingKey: current.groupingKey, threadId: current.threadId, timestamp: current.timestamp, flags: StoreMessageFlags(current.flags), tags: current.tags, globalTags: current.globalTags, localTags: current.localTags, forwardInfo: forwardInfo, authorId: current.author?.id, text: current.text, attributes: attributes, media: current.media))
                    })
                }
            }
            |> castError(TranslationError.self)
        }
    }
}
