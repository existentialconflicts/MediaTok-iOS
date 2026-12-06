import Foundation
import UIKit
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import Display
import ContextUI
import ItemListUI
import PresentationDataUtils
import AlertUI
import UndoUI
import MTCore
import MTHooks

// MARK: - Exact Seconds Duration Parser ("4 дня 5 месяцев 100 секунд")

public enum MTMassDeleteDurationParser {
    private static let tokenRegex = try? NSRegularExpression(
        pattern: "(\\d+)\\s*([а-яА-ЯёЁa-zA-Z]*)",
        options: []
    )

    public static func parseSeconds(_ raw: String) -> Int64? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty, let regex = tokenRegex else {
            return nil
        }
        let ns = trimmed as NSString
        let matches = regex.matches(in: trimmed, options: [], range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else {
            return nil
        }
        var total: Int64 = 0
        var matchedAny = false
        for m in matches where m.numberOfRanges >= 3 {
            let numStr = ns.substring(with: m.range(at: 1))
            guard let val = Int64(numStr), val >= 0 else {
                continue
            }
            let unit = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            let mult: Int64
            if unit.hasPrefix("г") || unit.hasPrefix("лет") || unit.hasPrefix("y") {
                mult = 365 * 86_400
            } else if unit.hasPrefix("мес") || unit.hasPrefix("mo") {
                mult = 30 * 86_400
            } else if unit.hasPrefix("нед") || unit.hasPrefix("w") {
                mult = 7 * 86_400
            } else if unit.hasPrefix("д") || unit.hasPrefix("d") {
                mult = 86_400
            } else if unit.hasPrefix("ч") || unit.hasPrefix("h") {
                mult = 3_600
            } else if unit.hasPrefix("мин") || unit == "м" || unit.hasPrefix("min") || unit == "m" {
                mult = 60
            } else {
                // Seconds ("с", "сек", "секунд", "s", "sec", or bare number)
                mult = 1
            }
            let (prod, overflow1) = val.multipliedReportingOverflow(by: mult)
            if overflow1 {
                return Int64(Int32.max)
            }
            let (sum, overflow2) = total.addingReportingOverflow(prod)
            total = overflow2 ? Int64(Int32.max) : sum
            matchedAny = true
        }
        return (matchedAny && total > 0) ? total : nil
    }

    public static func formatHuman(_ seconds: Int64) -> String {
        guard seconds > 0 else {
            return "0 сек."
        }
        var rem = seconds
        let months = rem / (30 * 86_400)
        rem %= (30 * 86_400)
        let days = rem / 86_400
        rem %= 86_400
        let hours = rem / 3_600
        rem %= 3_600
        let mins = rem / 60
        let secs = rem % 60

        var parts: [String] = []
        if months > 0 { parts.append("\(months) мес.") }
        if days > 0 { parts.append("\(days) дн.") }
        if hours > 0 { parts.append("\(hours) ч.") }
        if mins > 0 { parts.append("\(mins) мин.") }
        if secs > 0 || parts.isEmpty { parts.append("\(secs) сек.") }
        return parts.joined(separator: " ")
    }
}

// MARK: - Local Deletion History Log Store

public struct MTMassDeleteLogRecord: Codable, Equatable {
    public var id: String
    public var timestamp: Int64
    public var peerIdInt64: Int64
    public var chatTitle: String
    public var scopeDescription: String
    public var deletedCount: Int
    public var wasCancelled: Bool
    public var samples: [String]

    public init(
        id: String = UUID().uuidString,
        timestamp: Int64 = Int64(Date().timeIntervalSince1970),
        peerIdInt64: Int64,
        chatTitle: String,
        scopeDescription: String,
        deletedCount: Int,
        wasCancelled: Bool,
        samples: [String]
    ) {
        self.id = id
        self.timestamp = timestamp
        self.peerIdInt64 = peerIdInt64
        self.chatTitle = chatTitle
        self.scopeDescription = scopeDescription
        self.deletedCount = deletedCount
        self.wasCancelled = wasCancelled
        self.samples = samples
    }
}

public final class MTMassDeleteLogStore: @unchecked Sendable {
    public static let shared = MTMassDeleteLogStore()

    private let lock = NSLock()
    private var loaded = false
    private var records: [MTMassDeleteLogRecord] = []
    private let revisionPromise = ValuePromise<Int>(0, ignoreRepeated: false)
    private var revisionValue = 0

    public var revisionSignal: Signal<Int, NoError> {
        return self.revisionPromise.get()
    }

    private func fileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("mediatok", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("mass_delete_log.json")
    }

    private func ensureLoadedLocked() {
        guard !self.loaded else { return }
        self.loaded = true
        if let data = try? Data(contentsOf: self.fileURL()),
           let decoded = try? JSONDecoder().decode([MTMassDeleteLogRecord].self, from: data) {
            self.records = decoded
        }
    }

    private func persistLocked() {
        if let data = try? JSONEncoder().encode(self.records) {
            try? data.write(to: self.fileURL(), options: .atomic)
        }
    }

    public func allRecords() -> [MTMassDeleteLogRecord] {
        self.lock.lock()
        self.ensureLoadedLocked()
        let copy = self.records
        self.lock.unlock()
        return copy
    }

    public var count: Int {
        self.lock.lock()
        self.ensureLoadedLocked()
        let c = self.records.count
        self.lock.unlock()
        return c
    }

    public func append(_ record: MTMassDeleteLogRecord) {
        self.lock.lock()
        self.ensureLoadedLocked()
        self.records.insert(record, at: 0)
        if self.records.count > 200 {
            self.records = Array(self.records.prefix(200))
        }
        self.persistLocked()
        self.revisionValue &+= 1
        let rev = self.revisionValue
        self.lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.revisionPromise.set(rev)
        }
    }

    public func remove(id: String) {
        self.lock.lock()
        self.ensureLoadedLocked()
        self.records.removeAll(where: { $0.id == id })
        self.persistLocked()
        self.revisionValue &+= 1
        let rev = self.revisionValue
        self.lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.revisionPromise.set(rev)
        }
    }

    public func clearAll() {
        self.lock.lock()
        self.ensureLoadedLocked()
        self.records.removeAll()
        self.persistLocked()
        self.revisionValue &+= 1
        let rev = self.revisionValue
        self.lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.revisionPromise.set(rev)
        }
    }
}

// MARK: - Full Mass Delete Own Messages Feature

public enum MTMassDeleteOwnMessages {
    public enum Scope: String, CaseIterable {
        case all
        case customDuration
        case last24h
        case last7d
        case mediaOnly

        var title: String {
            switch self {
            case .all:
                return "Все мои сообщения (за всё время)"
            case .customDuration:
                return "Точный период (мес. / дни / часы / сек.)"
            case .last24h:
                return "За последние 24 часа"
            case .last7d:
                return "За последние 7 дней"
            case .mediaOnly:
                return "Только медиа (фото и видео за всё время)"
            }
        }
    }

    public enum OrderDirection: String, CaseIterable {
        case newestFirst
        case oldestFirst

        var title: String {
            switch self {
            case .newestFirst:
                return "Сначала новые (снизу вверх — мгновенно)"
            case .oldestFirst:
                return "Сначала старые (сверху вниз)"
            }
        }
    }

    static func register() {
        MTChatScreenHooks.presentMassDeleteOwnMessages.register({ context, peerId, peerTitle, threadId, controller in
            MTMassDeleteOwnMessages.presentConfirmation(
                context: context,
                peerId: peerId,
                peerTitle: peerTitle,
                threadId: threadId,
                from: controller
            )
        }, order: 100)

        MTMessageMenuHooks.items.register({ menuCtx in
            guard let peerId = menuCtx.chatLocation.peerId else {
                return []
            }
            let ownPeerId = menuCtx.context.account.peerId
            let hasOwnMessage = menuCtx.messages.contains { msg in
                return (msg.author?.id == ownPeerId) || !msg.effectivelyIncoming(ownPeerId)
            }
            guard hasOwnMessage else {
                return []
            }
            let ctx = menuCtx.context
            let threadId = menuCtx.chatLocation.threadId
            let item: ContextMenuItem = .action(ContextMenuActionItem(
                text: "Удалить все мои сообщения",
                textColor: .destructive,
                icon: { theme in
                    return UIImage(systemName: "trash")?.withTintColor(theme.contextMenu.destructiveColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    DispatchQueue.main.async {
                        MTMassDeleteOwnMessages.presentConfirmation(
                            context: ctx,
                            peerId: peerId,
                            peerTitle: "этом чате",
                            threadId: threadId,
                            from: nil
                        )
                    }
                }
            ))
            return [MTMessageMenuEntry(position: .bottom, item: item)]
        }, order: 260)

        MTPeerInfoHooks.menuItems.register({ info in
            if info.isSettings {
                return []
            }
            if case let .channel(channel) = info.peer, case .broadcast = channel.info, !channel.flags.contains(.isCreator) && !channel.hasPermission(.deleteAllMessages) {
                return []
            }
            let targetPeerId = info.chatPeer?.id ?? info.peer.id
            let peerTitle = info.peer.compactDisplayTitle
            let threadId = info.sourceThreadId
            let context = info.context
            let hostController = info.controller

            return [.action(ContextMenuActionItem(
                text: "Удалить все мои сообщения",
                textColor: .destructive,
                icon: { theme in
                    return UIImage(systemName: "trash")?.withTintColor(theme.contextMenu.destructiveColor, renderingMode: .alwaysOriginal)
                },
                action: { _, f in
                    f(.default)
                    MTMassDeleteOwnMessages.presentConfirmation(
                        context: context,
                        peerId: targetPeerId,
                        peerTitle: peerTitle,
                        threadId: threadId,
                        from: hostController
                    )
                }
            ))]
        }, order: 185)

        MTChatScreenHooks.willSendText.register({ request, _ in
            let raw = request.state.inputText.string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard raw == ".deleteall" || raw == ".clearmy" else {
                return false
            }
            guard let peerId = request.chatLocation.peerId else {
                return false
            }
            request.replace(ChatTextInputState())
            let ctx = request.context
            let threadId = request.chatLocation.threadId
            DispatchQueue.main.async {
                MTMassDeleteOwnMessages.presentConfirmation(
                    context: ctx,
                    peerId: peerId,
                    peerTitle: "этом чате",
                    threadId: threadId,
                    from: nil
                )
            }
            return true
        }, order: 45)
    }

    public static func makeLogController(context: AccountContext) -> ViewController {
        weak var weakVC: ViewController?
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "dd.MM.yyyy HH:mm:ss"

        let args = MTMassDeleteLogArguments(
            selectRecord: { record in
                let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                let dateStr = dateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(record.timestamp)))
                let statusStr = record.wasCancelled ? "Остановлено пользователем" : "Завершено полностью"
                var body = "Чат: \(record.chatTitle)\nДата: \(dateStr)\nРежим: \(record.scopeDescription)\nСтатус: \(statusStr)\nУдалено сообщений: \(record.deletedCount)"
                if !record.samples.isEmpty {
                    body += "\n\nПримеры удалённых сообщений:\n" + record.samples.joined(separator: "\n")
                }
                let alert = textAlertController(
                    context: context,
                    title: record.chatTitle,
                    text: body,
                    actions: [
                        TextAlertAction(type: .destructiveAction, title: "Удалить запись", action: {
                            MTMassDeleteLogStore.shared.remove(id: record.id)
                        }),
                        TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
                    ]
                )
                if let weakVC {
                    weakVC.present(alert, in: .window(.root))
                } else {
                    context.sharedContext.mainWindow?.present(alert, on: .root)
                }
            },
            clearAll: {
                let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                let alert = textAlertController(
                    context: context,
                    title: "Очистить журнал?",
                    text: "Все записи об удалённых вами сообщениях будут удалены с этого устройства.",
                    actions: [
                        TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
                        TextAlertAction(type: .destructiveAction, title: "Очистить", action: {
                            MTMassDeleteLogStore.shared.clearAll()
                        })
                    ]
                )
                if let weakVC {
                    weakVC.present(alert, in: .window(.root))
                } else {
                    context.sharedContext.mainWindow?.present(alert, on: .root)
                }
            }
        )

        let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, MTMassDeleteLogStore.shared.revisionSignal)
        |> map { presentationData, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
            let records = MTMassDeleteLogStore.shared.allRecords()
            var entries: [MTMassDeleteLogEntry] = []
            if records.isEmpty {
                entries.append(.emptyInfo("Журнал пока пуст. Когда вы запустите массовое удаление своих сообщений в любом чате, здесь сохранится дата, название чата, количество и примеры удалённых сообщений."))
            } else {
                entries.append(.clearAction("Очистить журнал (\(records.count))"))
                entries.append(.header("ИСТОРИЯ УДАЛЕНИЙ"))
                for (idx, rec) in records.enumerated() {
                    let dateStr = dateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(rec.timestamp)))
                    let cancelSuffix = rec.wasCancelled ? " (остановлено)" : ""
                    let title = "\(rec.chatTitle) — \(rec.deletedCount) сообщ.\(cancelSuffix)"
                    let sub = "\(dateStr) • \(rec.scopeDescription)"
                    entries.append(.record(idx, rec, title, sub))
                }
            }

            let controllerState = ItemListControllerState(
                presentationData: ItemListPresentationData(presentationData),
                title: .text("Журнал удалений"),
                leftNavigationButton: nil,
                rightNavigationButton: nil,
                backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back),
                animateChanges: false
            )
            let listState = ItemListNodeState(
                presentationData: ItemListPresentationData(presentationData),
                entries: entries,
                style: .blocks,
                animateChanges: true
            )
            return (controllerState, (listState, args))
        }

        let vc = ItemListController(context: context, state: signal)
        weakVC = vc
        return vc
    }

    public static func presentConfirmation(
        context: AccountContext,
        peerId: PeerId,
        peerTitle: String,
        threadId: Int64?,
        from controller: ViewController?
    ) {
        let scopeBox = Atomic<Scope>(value: .all)
        let customDurationTextBox = Atomic<String>(value: "4 дня 5 месяцев 100 секунд")
        let directionBox = Atomic<OrderDirection>(value: .newestFirst)
        let topicOnlyBox = Atomic<Bool>(value: threadId != nil)
        let resolvedTitleBox = Atomic<String>(value: peerTitle)
        let revision = ValuePromise<Int>(0, ignoreRepeated: false)
        var rev = 0
        weak var weakScreen: ViewController?

        let bump: () -> Void = {
            rev &+= 1
            revision.set(rev)
        }

        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).startStandalone(next: { peer in
            if let title = peer?.compactDisplayTitle, !title.isEmpty {
                let _ = resolvedTitleBox.swap(title)
                bump()
            }
        })

        let arguments = MTMassDeleteConfirmArguments(
            selectScope: { option in
                let _ = scopeBox.swap(option)
                bump()
            },
            updateCustomDuration: { text in
                let _ = customDurationTextBox.swap(text)
                bump()
            },
            selectDirection: { dir in
                let _ = directionBox.swap(dir)
                bump()
            },
            selectTopicOnly: { onlyTopic in
                let _ = topicOnlyBox.swap(onlyTopic)
                bump()
            },
            stopRunning: {
                MTMassDeleteRunner.shared.cancel()
                bump()
            },
            openLog: {
                let logVC = MTMassDeleteOwnMessages.makeLogController(context: context)
                if let nav = weakScreen?.navigationController as? NavigationController {
                    nav.pushViewController(logVC)
                } else {
                    weakScreen?.push(logVC)
                }
            },
            startDeletion: {
                if MTMassDeleteRunner.shared.isRunning {
                    MTMassDeleteRunner.shared.cancel()
                    bump()
                    return
                }
                let finalScope = scopeBox.with { $0 }
                var customSeconds: Int64?
                if finalScope == .customDuration {
                    guard let parsed = MTMassDeleteDurationParser.parseSeconds(customDurationTextBox.with { $0 }), parsed > 0 else {
                        mtShowMassDeleteToast(context: context, text: "Укажите период, например: 4 дня 5 месяцев 100 секунд")
                        return
                    }
                    customSeconds = parsed
                }
                let finalDirection = directionBox.with { $0 }
                let finalThreadId = topicOnlyBox.with { $0 } ? threadId : nil
                let chatTitle = resolvedTitleBox.with { $0 }
                if let nav = weakScreen?.navigationController as? NavigationController {
                    let _ = nav.popViewController(animated: true)
                } else {
                    weakScreen?.dismiss()
                }
                MTMassDeleteRunner.shared.start(
                    context: context,
                    peerId: peerId,
                    chatTitle: chatTitle,
                    scope: finalScope,
                    customSeconds: customSeconds,
                    direction: finalDirection,
                    threadId: finalThreadId
                )
            }
        )

        let signal = combineLatest(
            queue: .mainQueue(),
            context.sharedContext.presentationData,
            revision.get(),
            MTMassDeleteRunner.shared.runningStateSignal,
            MTMassDeleteLogStore.shared.revisionSignal
        )
        |> map { presentationData, _, isRunning, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
            let selectedScope = scopeBox.with { $0 }
            let customRaw = customDurationTextBox.with { $0 }
            let parsedSeconds = MTMassDeleteDurationParser.parseSeconds(customRaw)
            let selectedDirection = directionBox.with { $0 }
            let topicOnly = topicOnlyBox.with { $0 }
            let chatTitle = resolvedTitleBox.with { $0 }
            let logCount = MTMassDeleteLogStore.shared.count

            var entries: [MTMassDeleteConfirmEntry] = []
            if isRunning {
                entries.append(.stopRunningAction("Остановить текущее удаление"))
            }

            entries.append(.scopeHeader("ЧТО УДАЛИТЬ (\(chatTitle))"))
            for (idx, option) in Scope.allCases.enumerated() {
                entries.append(.scopeOption(idx, option, selectedScope == option))
            }
            if selectedScope == .customDuration {
                entries.append(.durationInput(customRaw, "Напр.: 4 дня 5 месяцев 100 секунд"))
                let parsedHint: String
                if let parsedSeconds {
                    parsedHint = "Распознано: за последние \(MTMassDeleteDurationParser.formatHuman(parsedSeconds)) (\(parsedSeconds) сек.). Поддерживаются годы, месяцы (мес), недели (нед), дни (д), часы (ч), минуты (мин) и секунды (сек)."
                } else {
                    parsedHint = "Введите любой период: например «4 дня 5 месяцев 100 секунд», «12 ч 30 мин» или просто число секунд."
                }
                entries.append(.scopeFooter(parsedHint))
            } else {
                entries.append(.scopeFooter("Режим «Все мои сообщения» проходит всю историю чата без ограничения в 7 дней (от сегодняшнего дня до самого первого сообщения в личных чатах, группах и супергруппах). Другие чаты не затрагиваются."))
            }

            entries.append(.directionHeader("ПОРЯДОК УДАЛЕНИЯ"))
            for (idx, dir) in OrderDirection.allCases.enumerated() {
                entries.append(.directionOption(idx, dir, selectedDirection == dir))
            }

            if threadId != nil {
                entries.append(.forumHeader("ОБЛАСТЬ ФОРУМА"))
                entries.append(.forumOption(true, "Только текущий топик", topicOnly))
                entries.append(.forumOption(false, "Вся группа целиком", !topicOnly))
            }

            let startTitle: String
            if selectedScope == .customDuration, let parsedSeconds {
                startTitle = "Удалить за \(MTMassDeleteDurationParser.formatHuman(parsedSeconds))"
            } else {
                startTitle = "Удалить: \(selectedScope.title)"
            }
            entries.append(.startAction(startTitle))
            entries.append(.openLog("Журнал удалённых сообщений", logCount > 0 ? "\(logCount)" : ""))

            let controllerState = ItemListControllerState(
                presentationData: ItemListPresentationData(presentationData),
                title: .text("Удалить мои сообщения"),
                leftNavigationButton: nil,
                rightNavigationButton: nil,
                backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back),
                animateChanges: false
            )
            let listState = ItemListNodeState(
                presentationData: ItemListPresentationData(presentationData),
                entries: entries,
                style: .blocks,
                animateChanges: true
            )
            return (controllerState, (listState, arguments))
        }

        let screenController = ItemListController(context: context, state: signal)
        weakScreen = screenController
        if let nav = controller?.navigationController as? NavigationController {
            nav.pushViewController(screenController)
        } else if let controller {
            controller.push(screenController)
        } else if let rootNav = context.sharedContext.mainWindow?.viewController as? NavigationController {
            rootNav.pushViewController(screenController)
        } else {
            context.sharedContext.mainWindow?.present(screenController, on: .root)
        }
    }
}

private final class MTMassDeleteLogArguments {
    let selectRecord: (MTMassDeleteLogRecord) -> Void
    let clearAll: () -> Void

    init(selectRecord: @escaping (MTMassDeleteLogRecord) -> Void, clearAll: @escaping () -> Void) {
        self.selectRecord = selectRecord
        self.clearAll = clearAll
    }
}

private enum MTMassDeleteLogEntry: ItemListNodeEntry {
    case emptyInfo(String)
    case clearAction(String)
    case header(String)
    case record(Int, MTMassDeleteLogRecord, String, String)

    var section: ItemListSectionId {
        switch self {
        case .emptyInfo, .clearAction:
            return 0
        case .header, .record:
            return 1
        }
    }

    var stableId: String {
        switch self {
        case .emptyInfo:
            return "empty"
        case .clearAction:
            return "clear"
        case .header:
            return "header"
        case let .record(_, rec, _, _):
            return "rec_\(rec.id)"
        }
    }

    static func ==(lhs: MTMassDeleteLogEntry, rhs: MTMassDeleteLogEntry) -> Bool {
        switch lhs {
        case let .emptyInfo(a):
            if case .emptyInfo(a) = rhs { return true }
            return false
        case let .clearAction(a):
            if case .clearAction(a) = rhs { return true }
            return false
        case let .header(a):
            if case .header(a) = rhs { return true }
            return false
        case let .record(i1, r1, t1, s1):
            if case let .record(i2, r2, t2, s2) = rhs {
                return i1 == i2 && r1 == r2 && t1 == t2 && s1 == s2
            }
            return false
        }
    }

    static func <(lhs: MTMassDeleteLogEntry, rhs: MTMassDeleteLogEntry) -> Bool {
        let order: (MTMassDeleteLogEntry) -> Int = { e in
            switch e {
            case .emptyInfo: return 0
            case .clearAction: return 1
            case .header: return 10
            case let .record(idx, _, _, _): return 20 + idx
            }
        }
        return order(lhs) < order(rhs)
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! MTMassDeleteLogArguments
        switch self {
        case let .emptyInfo(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .clearAction(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .destructive, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                args.clearAll()
            })
        case let .header(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .record(_, rec, title, sub):
            return ItemListCheckboxItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                subtitle: sub,
                style: .right,
                checked: false,
                zeroSeparatorInsets: false,
                sectionId: self.section,
                action: {
                    args.selectRecord(rec)
                }
            )
        }
    }
}

private final class MTMassDeleteConfirmArguments {
    let selectScope: (MTMassDeleteOwnMessages.Scope) -> Void
    let updateCustomDuration: (String) -> Void
    let selectDirection: (MTMassDeleteOwnMessages.OrderDirection) -> Void
    let selectTopicOnly: (Bool) -> Void
    let stopRunning: () -> Void
    let openLog: () -> Void
    let startDeletion: () -> Void

    init(
        selectScope: @escaping (MTMassDeleteOwnMessages.Scope) -> Void,
        updateCustomDuration: @escaping (String) -> Void,
        selectDirection: @escaping (MTMassDeleteOwnMessages.OrderDirection) -> Void,
        selectTopicOnly: @escaping (Bool) -> Void,
        stopRunning: @escaping () -> Void,
        openLog: @escaping () -> Void,
        startDeletion: @escaping () -> Void
    ) {
        self.selectScope = selectScope
        self.updateCustomDuration = updateCustomDuration
        self.selectDirection = selectDirection
        self.selectTopicOnly = selectTopicOnly
        self.stopRunning = stopRunning
        self.openLog = openLog
        self.startDeletion = startDeletion
    }
}

private enum MTMassDeleteConfirmEntry: ItemListNodeEntry {
    case stopRunningAction(String)
    case scopeHeader(String)
    case scopeOption(Int, MTMassDeleteOwnMessages.Scope, Bool)
    case durationInput(String, String)
    case scopeFooter(String)
    case directionHeader(String)
    case directionOption(Int, MTMassDeleteOwnMessages.OrderDirection, Bool)
    case forumHeader(String)
    case forumOption(Bool, String, Bool)
    case startAction(String)
    case openLog(String, String)

    var section: ItemListSectionId {
        switch self {
        case .stopRunningAction:
            return 0
        case .scopeHeader, .scopeOption, .durationInput, .scopeFooter:
            return 1
        case .directionHeader, .directionOption:
            return 2
        case .forumHeader, .forumOption:
            return 3
        case .startAction:
            return 4
        case .openLog:
            return 5
        }
    }

    var stableId: Int {
        switch self {
        case .stopRunningAction:
            return 1
        case .scopeHeader:
            return 10
        case let .scopeOption(idx, _, _):
            return 20 + idx
        case .durationInput:
            return 45
        case .scopeFooter:
            return 50
        case .directionHeader:
            return 70
        case let .directionOption(idx, _, _):
            return 75 + idx
        case .forumHeader:
            return 100
        case let .forumOption(onlyTopic, _, _):
            return onlyTopic ? 101 : 102
        case .startAction:
            return 200
        case .openLog:
            return 250
        }
    }

    static func ==(lhs: MTMassDeleteConfirmEntry, rhs: MTMassDeleteConfirmEntry) -> Bool {
        switch lhs {
        case let .stopRunningAction(t):
            if case .stopRunningAction(t) = rhs { return true }
            return false
        case let .scopeHeader(text):
            if case .scopeHeader(text) = rhs { return true }
            return false
        case let .scopeOption(idx, scope, checked):
            if case .scopeOption(idx, scope, checked) = rhs { return true }
            return false
        case let .durationInput(text, ph):
            if case .durationInput(text, ph) = rhs { return true }
            return false
        case let .scopeFooter(text):
            if case .scopeFooter(text) = rhs { return true }
            return false
        case let .directionHeader(text):
            if case .directionHeader(text) = rhs { return true }
            return false
        case let .directionOption(idx, dir, checked):
            if case .directionOption(idx, dir, checked) = rhs { return true }
            return false
        case let .forumHeader(text):
            if case .forumHeader(text) = rhs { return true }
            return false
        case let .forumOption(onlyTopic, title, checked):
            if case .forumOption(onlyTopic, title, checked) = rhs { return true }
            return false
        case let .startAction(title):
            if case .startAction(title) = rhs { return true }
            return false
        case let .openLog(title, label):
            if case .openLog(title, label) = rhs { return true }
            return false
        }
    }

    static func <(lhs: MTMassDeleteConfirmEntry, rhs: MTMassDeleteConfirmEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! MTMassDeleteConfirmArguments
        switch self {
        case let .stopRunningAction(title):
            return ItemListActionItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                kind: .destructive,
                alignment: .natural,
                sectionId: self.section,
                style: .blocks,
                action: {
                    arguments.stopRunning()
                }
            )
        case let .scopeHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .scopeOption(_, option, checked):
            return ItemListCheckboxItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: option.title,
                style: .left,
                checked: checked,
                zeroSeparatorInsets: false,
                sectionId: self.section,
                action: {
                    arguments.selectScope(option)
                }
            )
        case let .durationInput(text, placeholder):
            return ItemListSingleLineInputItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: NSAttributedString(),
                text: text,
                placeholder: placeholder,
                type: .regular(capitalization: false, autocorrection: false),
                returnKeyType: .done,
                clearType: .always,
                sectionId: self.section,
                textUpdated: { updated in
                    arguments.updateCustomDuration(updated)
                },
                action: {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            )
        case let .scopeFooter(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .directionHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .directionOption(_, dir, checked):
            return ItemListCheckboxItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: dir.title,
                style: .left,
                checked: checked,
                zeroSeparatorInsets: false,
                sectionId: self.section,
                action: {
                    arguments.selectDirection(dir)
                }
            )
        case let .forumHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .forumOption(onlyTopic, title, checked):
            return ItemListCheckboxItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                style: .left,
                checked: checked,
                zeroSeparatorInsets: false,
                sectionId: self.section,
                action: {
                    arguments.selectTopicOnly(onlyTopic)
                }
            )
        case let .startAction(title):
            return ItemListActionItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                kind: .destructive,
                alignment: .natural,
                sectionId: self.section,
                style: .blocks,
                action: {
                    arguments.startDeletion()
                }
            )
        case let .openLog(title, label):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                label: label,
                sectionId: self.section,
                style: .blocks,
                action: {
                    arguments.openLog()
                }
            )
        }
    }
}

private func mtShowMassDeleteToast(context: AccountContext, text: String) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    context.sharedContext.mainWindow?.present(
        UndoOverlayController(
            presentationData: presentationData,
            content: .info(title: nil, text: text, timeout: nil, customUndoText: nil),
            elevatedLayout: false,
            action: { _ in return false }
        ),
        on: .root
    )
}

private final class MTMassDeleteRunner: @unchecked Sendable {
    static let shared = MTMassDeleteRunner()

    private let lock = NSLock()
    private var running = false
    private var cancelled = false
    private var deletedCount = 0
    private var activePeerId: PeerId?
    private var activeChatTitle: String = ""
    private var activeScopeDescription: String = ""
    private var collectedSamples: [String] = []
    private var activeDisposable = MetaDisposable()
    private var progressPill: MTMassDeleteProgressPillView?
    private let runningStatePromise = ValuePromise<Bool>(false, ignoreRepeated: true)

    var runningStateSignal: Signal<Bool, NoError> {
        return self.runningStatePromise.get()
    }

    var isRunning: Bool {
        self.lock.lock()
        let v = self.running
        self.lock.unlock()
        return v
    }

    func start(
        context: AccountContext,
        peerId: PeerId,
        chatTitle: String,
        scope: MTMassDeleteOwnMessages.Scope,
        customSeconds: Int64?,
        direction: MTMassDeleteOwnMessages.OrderDirection,
        threadId: Int64?
    ) {
        let scopeDesc: String
        if scope == .customDuration, let customSeconds {
            scopeDesc = "За \(MTMassDeleteDurationParser.formatHuman(customSeconds))"
        } else {
            scopeDesc = scope.title
        }

        self.lock.lock()
        if self.running {
            self.lock.unlock()
            return
        }
        self.running = true
        self.cancelled = false
        self.deletedCount = 0
        self.activePeerId = peerId
        self.activeChatTitle = chatTitle
        self.activeScopeDescription = scopeDesc
        self.collectedSamples = []
        self.lock.unlock()

        DispatchQueue.main.async {
            self.runningStatePromise.set(true)
            self.showProgressPill(context: context, statusText: "Поиск ваших сообщений...")
        }

        let now = Int64(Date().timeIntervalSince1970)
        let minDate: Int32?
        let tags: MessageTags?
        switch scope {
        case .all:
            minDate = nil
            tags = nil
        case .customDuration:
            let sec = max(Int64(1), customSeconds ?? 3600)
            let target = max(Int64(1), now - sec)
            minDate = Int32(clamping: target)
            tags = nil
        case .last24h:
            minDate = Int32(clamping: now - 86_400)
            tags = nil
        case .last7d:
            minDate = Int32(clamping: now - 7 * 86_400)
            tags = nil
        case .mediaOnly:
            minDate = nil
            tags = .photoOrVideo
        }

        // In 1-on-1 DMs (CloudUser) and basic groups (CloudGroup), MTProto `messages.search(from_id:)`
        // fails or returns partial server index. Passing `fromId: nil` with `minDate: nil` uses
        // `messages.getHistory` directly across 100% of chat history from today to message #1,
        // stopping early once `message.timestamp < minDate`.
        let usesFullHistoryWalk = (peerId.namespace == Namespaces.Peer.CloudUser || peerId.namespace == Namespaces.Peer.CloudGroup) && tags == nil && threadId == nil
        let location: SearchMessagesLocation = .peer(
            peerId: peerId,
            fromId: usesFullHistoryWalk ? nil : context.account.peerId,
            tags: tags,
            reactions: nil,
            threadId: threadId,
            minDate: usesFullHistoryWalk ? nil : minDate,
            maxDate: nil
        )

        self.collectAndProcessNextPage(
            context: context,
            location: location,
            state: nil,
            seenIds: Set<MessageId>(),
            pendingOldestFirstIds: [],
            minDate: minDate,
            direction: direction
        )
    }

    func cancel() {
        self.lock.lock()
        let wasRunning = self.running
        self.cancelled = true
        self.lock.unlock()
        self.activeDisposable.set(nil)
        if wasRunning {
            DispatchQueue.main.async {
                self.progressPill?.updateText("Остановка...")
            }
        }
    }

    private func isCancelled() -> Bool {
        self.lock.lock()
        let c = self.cancelled
        self.lock.unlock()
        return c
    }

    private func recordSample(for message: EngineMessage) {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard self.collectedSamples.count < 15 else {
            return
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yy HH:mm"
        let dt = formatter.string(from: Date(timeIntervalSince1970: TimeInterval(message.timestamp)))
        let rawText = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ")
        let snippet: String
        if !rawText.isEmpty {
            snippet = rawText.count > 64 ? String(rawText.prefix(64)) + "..." : rawText
        } else if !message.media.isEmpty {
            snippet = "[Медиафайл]"
        } else {
            snippet = "[Сообщение #\(message.id.id)]"
        }
        self.collectedSamples.append("[\(dt)] \(snippet)")
    }

    private func collectAndProcessNextPage(
        context: AccountContext,
        location: SearchMessagesLocation,
        state: SearchMessagesState?,
        seenIds: Set<MessageId>,
        pendingOldestFirstIds: [MessageId],
        minDate: Int32?,
        direction: MTMassDeleteOwnMessages.OrderDirection
    ) {
        if self.isCancelled() {
            self.finish(context: context, wasCancelled: true)
            return
        }
        let ownPeerId = context.account.peerId
        let signal = context.engine.messages.searchMessages(
            location: location,
            query: "",
            state: state,
            limit: 100
        )
        |> take(1)

        self.activeDisposable.set(signal.start(next: { [weak self] result, nextState in
            guard let self else {
                return
            }
            if self.isCancelled() {
                self.finish(context: context, wasCancelled: true)
                return
            }

            var updatedSeen = seenIds
            var batchToDelete: [MessageId] = []
            var newMessagesInPage = 0
            var reachedOlderThanMinDate = false

            for rawMessage in result.messages {
                guard updatedSeen.insert(rawMessage.id).inserted else {
                    continue
                }
                newMessagesInPage += 1
                if let minDate, rawMessage.timestamp < minDate {
                    reachedOlderThanMinDate = true
                    continue
                }
                let engineMsg = EngineMessage(rawMessage)
                let isMine = (rawMessage.author?.id == ownPeerId) || !rawMessage.effectivelyIncoming(ownPeerId)
                if isMine {
                    batchToDelete.append(rawMessage.id)
                    self.recordSample(for: engineMsg)
                }
            }

            let isHistoryDone = result.completed || result.messages.isEmpty || newMessagesInPage == 0 || reachedOlderThanMinDate

            if direction == .oldestFirst {
                var accumulated = pendingOldestFirstIds
                accumulated.append(contentsOf: batchToDelete)
                DispatchQueue.main.async { [weak self] in
                    self?.progressPill?.updateText("Найдено своих: \(accumulated.count)...")
                }
                if isHistoryDone {
                    if accumulated.isEmpty {
                        self.finish(context: context, wasCancelled: false)
                    } else {
                        let orderedOldToNew = accumulated.sorted { $0.id < $1.id }
                        let chunks = stride(from: 0, to: orderedOldToNew.count, by: 100).map {
                            Array(orderedOldToNew[$0 ..< min($0 + 100, orderedOldToNew.count)])
                        }
                        self.deleteChunks(context: context, chunks: chunks, index: 0) { [weak self] in
                            self?.finish(context: context, wasCancelled: false)
                        }
                    }
                } else {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                        guard let self else { return }
                        if self.isCancelled() {
                            self.finish(context: context, wasCancelled: true)
                            return
                        }
                        self.collectAndProcessNextPage(
                            context: context,
                            location: location,
                            state: nextState,
                            seenIds: updatedSeen,
                            pendingOldestFirstIds: accumulated,
                            minDate: minDate,
                            direction: direction
                        )
                    }
                }
                return
            }

            let continueNextPage = { [weak self] in
                guard let self else {
                    return
                }
                if self.isCancelled() {
                    self.finish(context: context, wasCancelled: true)
                    return
                }
                if isHistoryDone {
                    self.finish(context: context, wasCancelled: false)
                    return
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.50) { [weak self] in
                    guard let self else { return }
                    if self.isCancelled() {
                        self.finish(context: context, wasCancelled: true)
                        return
                    }
                    self.collectAndProcessNextPage(
                        context: context,
                        location: location,
                        state: nextState,
                        seenIds: updatedSeen,
                        pendingOldestFirstIds: [],
                        minDate: minDate,
                        direction: direction
                    )
                }
            }

            if batchToDelete.isEmpty {
                continueNextPage()
            } else {
                self.deleteChunks(
                    context: context,
                    chunks: stride(from: 0, to: batchToDelete.count, by: 100).map {
                        Array(batchToDelete[$0 ..< min($0 + 100, batchToDelete.count)])
                    },
                    index: 0,
                    onDone: continueNextPage
                )
            }
        }))
    }

    private func deleteChunks(
        context: AccountContext,
        chunks: [[MessageId]],
        index: Int,
        onDone: @escaping () -> Void
    ) {
        if self.isCancelled() {
            self.finish(context: context, wasCancelled: true)
            return
        }
        guard index < chunks.count else {
            onDone()
            return
        }
        let chunk = chunks[index]
        self.activeDisposable.set(
            (context.engine.messages.deleteMessagesInteractively(messageIds: chunk, type: .forEveryone)
            |> deliverOnMainQueue).start(completed: { [weak self] in
                guard let self else {
                    return
                }
                if self.isCancelled() {
                    self.finish(context: context, wasCancelled: true)
                    return
                }
                self.lock.lock()
                self.deletedCount += chunk.count
                let total = self.deletedCount
                self.lock.unlock()
                self.progressPill?.updateText("Удалено сообщений: \(total)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                    guard let self else { return }
                    if self.isCancelled() {
                        self.finish(context: context, wasCancelled: true)
                        return
                    }
                    self.deleteChunks(context: context, chunks: chunks, index: index + 1, onDone: onDone)
                }
            })
        )
    }

    private func finish(context: AccountContext, wasCancelled: Bool) {
        self.lock.lock()
        guard self.running else {
            self.lock.unlock()
            return
        }
        let total = self.deletedCount
        let peerIdInt64 = self.activePeerId?.toInt64() ?? 0
        let chatTitle = self.activeChatTitle
        let scopeDesc = self.activeScopeDescription
        let samples = self.collectedSamples
        self.running = false
        self.cancelled = false
        self.lock.unlock()
        self.activeDisposable.set(nil)

        if total > 0 || wasCancelled {
            MTMassDeleteLogStore.shared.append(MTMassDeleteLogRecord(
                peerIdInt64: peerIdInt64,
                chatTitle: chatTitle.isEmpty ? "Чат" : chatTitle,
                scopeDescription: scopeDesc,
                deletedCount: total,
                wasCancelled: wasCancelled,
                samples: samples
            ))
        }

        DispatchQueue.main.async {
            self.runningStatePromise.set(false)
            self.hideProgressPill()
            let text: String
            if wasCancelled {
                text = "Остановлено. Удалено сообщений: \(total)"
            } else if total == 0 {
                text = "Ваших сообщений за выбранный период не найдено"
            } else {
                text = "Готово. Удалено сообщений: \(total)"
            }
            mtShowMassDeleteToast(context: context, text: text)
        }
    }

    private func showProgressPill(context: AccountContext, statusText: String) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        guard let window = context.sharedContext.mainWindow?.viewController?.view.window
            ?? windows.first(where: { $0.isKeyWindow && !$0.isHidden })
            ?? windows.first(where: { !$0.isHidden }) else {
            return
        }
        self.progressPill?.removeFromSuperview()
        let pill = MTMassDeleteProgressPillView(text: statusText) { [weak self, weak context] in
            guard let self else { return }
            self.cancel()
            if let context {
                self.finish(context: context, wasCancelled: true)
            }
        }
        // Tag 94771 enables top-level hit-testing inside Telegram's custom NativeWindow / Window1.hitTest!
        pill.tag = 94771
        let w = min(400.0, max(240.0, window.bounds.width - 28.0))
        let h: CGFloat = 48.0
        let y = max(window.safeAreaInsets.top + 8.0, 52.0)
        pill.frame = CGRect(x: floor((window.bounds.width - w) * 0.5), y: y, width: w, height: h)
        pill.alpha = 0.0
        window.addSubview(pill)
        window.bringSubviewToFront(pill)
        self.progressPill = pill
        UIView.animate(withDuration: 0.22, delay: 0.0, options: [.allowUserInteraction]) {
            pill.alpha = 1.0
        }
    }

    private func hideProgressPill() {
        guard let pill = self.progressPill else {
            return
        }
        self.progressPill = nil
        UIView.animate(withDuration: 0.2, animations: {
            pill.alpha = 0.0
        }, completion: { _ in
            pill.removeFromSuperview()
        })
    }
}

private final class MTMassDeleteProgressPillView: UIView {
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let label = UILabel()
    private let stopButton = UIButton(type: .system)
    private let onStop: () -> Void

    init(text: String, onStop: @escaping () -> Void) {
        self.onStop = onStop
        super.init(frame: .zero)
        self.isUserInteractionEnabled = true

        self.layer.cornerRadius = 14.0
        self.layer.shadowColor = UIColor.black.cgColor
        self.layer.shadowOpacity = 0.22
        self.layer.shadowRadius = 10.0
        self.layer.shadowOffset = CGSize(width: 0.0, height: 3.0)

        self.blurView.layer.cornerRadius = 14.0
        self.blurView.clipsToBounds = true
        self.blurView.isUserInteractionEnabled = true
        self.addSubview(self.blurView)

        self.spinner.color = .white
        self.spinner.startAnimating()
        self.blurView.contentView.addSubview(self.spinner)

        self.label.text = text
        self.label.font = UIFont.systemFont(ofSize: 13.5, weight: .medium)
        self.label.textColor = .white
        self.blurView.contentView.addSubview(self.label)

        self.stopButton.setTitle("Остановить", for: .normal)
        self.stopButton.setTitleColor(UIColor(red: 1.0, green: 0.40, blue: 0.36, alpha: 1.0), for: .normal)
        self.stopButton.titleLabel?.font = UIFont.systemFont(ofSize: 14.0, weight: .semibold)
        self.stopButton.addTarget(self, action: #selector(self.stopTapped), for: .touchUpInside)
        self.blurView.contentView.addSubview(self.stopButton)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) not supported")
    }

    func updateText(_ text: String) {
        self.label.text = text
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.blurView.frame = self.bounds
        self.spinner.frame = CGRect(x: 12.0, y: floor((self.bounds.height - 20.0) * 0.5), width: 20.0, height: 20.0)
        let stopW: CGFloat = 108.0
        self.stopButton.frame = CGRect(x: self.bounds.width - stopW - 6.0, y: 0.0, width: stopW, height: self.bounds.height)
        let labelX = self.spinner.frame.maxX + 10.0
        self.label.frame = CGRect(x: labelX, y: floor((self.bounds.height - 20.0) * 0.5), width: max(60.0, self.stopButton.frame.minX - labelX - 6.0), height: 20.0)
    }

    @objc private func stopTapped() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        self.onStop()
    }
}
