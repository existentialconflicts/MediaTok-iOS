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
import UndoUI
import MTCore
import MTHooks

/// Full deletion of all own messages in any DM, private group, public supergroup, or forum topic.
/// Uses server-backed `searchMessages(fromId: self)` paged in batches of 100 and deletes in
/// rate-limited chunks (`deleteMessagesInteractively(type: .forEveryone)`) in the background with
/// a live progress pill and an immediate Stop button.
public enum MTMassDeleteOwnMessages {
    public enum Scope: String, CaseIterable {
        case all
        case last24h
        case last7d
        case mediaOnly

        var title: String {
            switch self {
            case .all:
                return "Все мои сообщения"
            case .last24h:
                return "За последние 24 часа"
            case .last7d:
                return "За последние 7 дней"
            case .mediaOnly:
                return "Только медиа (фото и видео)"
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

        // Long-press on own message directly inside any chat -> "Удалить все мои сообщения" (strictly in this chat)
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
            // Broadcast channels where user is not posting own discussion messages are excluded.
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

    public static func presentConfirmation(
        context: AccountContext,
        peerId: PeerId,
        peerTitle: String,
        threadId: Int64?,
        from controller: ViewController?
    ) {
        if MTMassDeleteRunner.shared.isRunning {
            mtShowMassDeleteToast(context: context, text: "Удаление уже выполняется в фоне")
            return
        }

        let scopeBox = Atomic<Scope>(value: .all)
        let topicOnlyBox = Atomic<Bool>(value: threadId != nil)
        let revision = ValuePromise<Int>(0, ignoreRepeated: false)
        var rev = 0
        weak var weakScreen: ViewController?

        let bump: () -> Void = {
            rev += 1
            revision.set(rev)
        }

        let arguments = MTMassDeleteConfirmArguments(
            selectScope: { option in
                let _ = scopeBox.swap(option)
                bump()
            },
            selectTopicOnly: { onlyTopic in
                let _ = topicOnlyBox.swap(onlyTopic)
                bump()
            },
            startDeletion: {
                let finalScope = scopeBox.with { $0 }
                let finalThreadId = topicOnlyBox.with { $0 } ? threadId : nil
                if let nav = weakScreen?.navigationController as? NavigationController {
                    let _ = nav.popViewController(animated: true)
                } else {
                    weakScreen?.dismiss()
                }
                MTMassDeleteRunner.shared.start(
                    context: context,
                    peerId: peerId,
                    scope: finalScope,
                    threadId: finalThreadId
                )
            }
        )

        let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, revision.get())
        |> map { presentationData, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
            let selectedScope = scopeBox.with { $0 }
            let topicOnly = topicOnlyBox.with { $0 }
            var entries: [MTMassDeleteConfirmEntry] = [
                .scopeHeader("Что удалить (\(peerTitle))")
            ]
            for (idx, option) in Scope.allCases.enumerated() {
                entries.append(.scopeOption(idx, option, selectedScope == option))
            }
            entries.append(.scopeFooter("Удаляются только ваши сообщения в этом чате (остальные чаты Telegram не затрагиваются). Поиск идёт через сервер Telegram (личные чаты, закрытые и публичные супергруппы) с защитой от лимитов."))

            if threadId != nil {
                entries.append(.forumHeader("Область форума"))
                entries.append(.forumOption(true, "Только текущий топик", topicOnly))
                entries.append(.forumOption(false, "Вся группа целиком", !topicOnly))
            }

            entries.append(.startAction("Удалить: \(selectedScope.title)"))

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

private final class MTMassDeleteConfirmArguments {
    let selectScope: (MTMassDeleteOwnMessages.Scope) -> Void
    let selectTopicOnly: (Bool) -> Void
    let startDeletion: () -> Void

    init(
        selectScope: @escaping (MTMassDeleteOwnMessages.Scope) -> Void,
        selectTopicOnly: @escaping (Bool) -> Void,
        startDeletion: @escaping () -> Void
    ) {
        self.selectScope = selectScope
        self.selectTopicOnly = selectTopicOnly
        self.startDeletion = startDeletion
    }
}

private enum MTMassDeleteConfirmEntry: ItemListNodeEntry {
    case scopeHeader(String)
    case scopeOption(Int, MTMassDeleteOwnMessages.Scope, Bool)
    case scopeFooter(String)
    case forumHeader(String)
    case forumOption(Bool, String, Bool)
    case startAction(String)

    var section: ItemListSectionId {
        switch self {
        case .scopeHeader, .scopeOption, .scopeFooter:
            return 0
        case .forumHeader, .forumOption:
            return 1
        case .startAction:
            return 2
        }
    }

    var stableId: Int {
        switch self {
        case .scopeHeader:
            return 0
        case let .scopeOption(idx, _, _):
            return 10 + idx
        case .scopeFooter:
            return 50
        case .forumHeader:
            return 100
        case let .forumOption(onlyTopic, _, _):
            return onlyTopic ? 101 : 102
        case .startAction:
            return 200
        }
    }

    static func ==(lhs: MTMassDeleteConfirmEntry, rhs: MTMassDeleteConfirmEntry) -> Bool {
        switch lhs {
        case let .scopeHeader(text):
            if case .scopeHeader(text) = rhs { return true }
            return false
        case let .scopeOption(idx, scope, checked):
            if case .scopeOption(idx, scope, checked) = rhs { return true }
            return false
        case let .scopeFooter(text):
            if case .scopeFooter(text) = rhs { return true }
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
        }
    }

    static func <(lhs: MTMassDeleteConfirmEntry, rhs: MTMassDeleteConfirmEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! MTMassDeleteConfirmArguments
        switch self {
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
        case let .scopeFooter(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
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
    private var activeDisposable = MetaDisposable()
    private var progressPill: MTMassDeleteProgressPillView?

    var isRunning: Bool {
        self.lock.lock()
        let v = self.running
        self.lock.unlock()
        return v
    }

    func start(context: AccountContext, peerId: PeerId, scope: MTMassDeleteOwnMessages.Scope, threadId: Int64?) {
        self.lock.lock()
        if self.running {
            self.lock.unlock()
            return
        }
        self.running = true
        self.cancelled = false
        self.deletedCount = 0
        self.lock.unlock()

        DispatchQueue.main.async {
            self.showProgressPill(context: context, statusText: "Поиск ваших сообщений...")
        }

        let now = Int32(Date().timeIntervalSince1970)
        let minDate: Int32?
        let tags: MessageTags?
        switch scope {
        case .all:
            minDate = nil
            tags = nil
        case .last24h:
            minDate = now - 86_400
            tags = nil
        case .last7d:
            minDate = now - 7 * 86_400
            tags = nil
        case .mediaOnly:
            minDate = nil
            tags = .photoOrVideo
        }

        let location: SearchMessagesLocation = .peer(
            peerId: peerId,
            fromId: context.account.peerId,
            tags: tags,
            reactions: nil,
            threadId: threadId,
            minDate: minDate,
            maxDate: nil
        )
        self.collectAndDeleteNextPage(
            context: context,
            location: location,
            state: nil,
            seenIds: Set<MessageId>(),
            minDate: minDate
        )
    }

    func cancel() {
        self.lock.lock()
        self.cancelled = true
        self.lock.unlock()
        self.activeDisposable.set(nil)
    }

    private func isCancelled() -> Bool {
        self.lock.lock()
        let c = self.cancelled
        self.lock.unlock()
        return c
    }

    private func collectAndDeleteNextPage(
        context: AccountContext,
        location: SearchMessagesLocation,
        state: SearchMessagesState?,
        seenIds: Set<MessageId>,
        minDate: Int32?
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
            for message in result.messages {
                guard updatedSeen.insert(message.id).inserted else {
                    continue
                }
                if let minDate, message.timestamp < minDate {
                    continue
                }
                let isMine = (message.author?.id == ownPeerId) || !message.effectivelyIncoming(ownPeerId)
                if isMine {
                    batchToDelete.append(message.id)
                }
            }

            let continueNextPage = { [weak self] in
                guard let self else {
                    return
                }
                if self.isCancelled() {
                    self.finish(context: context, wasCancelled: true)
                    return
                }
                if result.completed || result.messages.isEmpty {
                    self.finish(context: context, wasCancelled: false)
                    return
                }
                // Gentle throttle between server search pages to avoid FLOOD_WAIT.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                    self?.collectAndDeleteNextPage(
                        context: context,
                        location: location,
                        state: nextState,
                        seenIds: updatedSeen,
                        minDate: minDate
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
                self.lock.lock()
                self.deletedCount += chunk.count
                let total = self.deletedCount
                self.lock.unlock()
                self.progressPill?.updateText("Удалено сообщений: \(total)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
                    self?.deleteChunks(context: context, chunks: chunks, index: index + 1, onDone: onDone)
                }
            })
        )
    }

    private func finish(context: AccountContext, wasCancelled: Bool) {
        self.lock.lock()
        let total = self.deletedCount
        self.running = false
        self.cancelled = false
        self.lock.unlock()
        self.activeDisposable.set(nil)

        DispatchQueue.main.async {
            self.hideProgressPill()
            let text: String
            if wasCancelled {
                text = "Остановлено. Удалено сообщений: \(total)"
            } else if total == 0 {
                text = "Ваших сообщений для удаления не найдено"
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
        let pill = MTMassDeleteProgressPillView(text: statusText) { [weak self] in
            self?.cancel()
        }
        let w = min(400.0, max(240.0, window.bounds.width - 28.0))
        let h: CGFloat = 46.0
        let y = max(window.safeAreaInsets.top + 8.0, 52.0)
        pill.frame = CGRect(x: floor((window.bounds.width - w) * 0.5), y: y, width: w, height: h)
        pill.alpha = 0.0
        window.addSubview(pill)
        self.progressPill = pill
        UIView.animate(withDuration: 0.22) {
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

        self.layer.cornerRadius = 14.0
        self.layer.shadowColor = UIColor.black.cgColor
        self.layer.shadowOpacity = 0.22
        self.layer.shadowRadius = 10.0
        self.layer.shadowOffset = CGSize(width: 0.0, height: 3.0)

        self.blurView.layer.cornerRadius = 14.0
        self.blurView.clipsToBounds = true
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
        let stopW: CGFloat = 96.0
        self.stopButton.frame = CGRect(x: self.bounds.width - stopW - 8.0, y: floor((self.bounds.height - 32.0) * 0.5), width: stopW, height: 32.0)
        let labelX = self.spinner.frame.maxX + 10.0
        self.label.frame = CGRect(x: labelX, y: floor((self.bounds.height - 20.0) * 0.5), width: max(60.0, self.stopButton.frame.minX - labelX - 6.0), height: 20.0)
    }

    @objc private func stopTapped() {
        self.onStop()
    }
}
