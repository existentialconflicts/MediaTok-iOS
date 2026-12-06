import Foundation
import UIKit
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import Display
import MTCore

/// Global 5-second Undo bar for message deletions (both local and "delete for everyone").
/// Hides deleted messages instantaneously in UI, batches consecutive deletions within 5s while
/// resetting the countdown, survives leaving the chat, and either restores messages on Undo
/// or commits real Telegram deletion when the 5-second timer completes.
public final class MTDeleteUndoManager: @unchecked Sendable {
    public static let shared = MTDeleteUndoManager()

    private struct PendingBatch {
        let context: AccountContext
        let messageIds: [MessageId]
        let type: InteractiveMessagesDeletionType
        let onLocalRestore: (() -> Void)?
    }

    private let lock = NSLock()
    private var pendingHiddenIds = Set<MessageId>()
    private var pendingBatches: [PendingBatch] = []
    private var commitTimer: Foundation.Timer?
    private var countdownTimer: Foundation.Timer?
    private var deadline: CFTimeInterval = 0.0
    private var barView: MTGlobalDeleteUndoBarView?
    private var backgroundObserver: NSObjectProtocol?

    private static let undoDuration: TimeInterval = 5.0

    private init() {
        self.backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.commitPendingImmediately()
        }
    }

    /// Registers the `MTChatScreenHooks.hidesMessage` filter once during app startup.
    public static func register() {
        MTChatScreenHooks.hidesMessage.register({ message, _, _ in
            return MTDeleteUndoManager.shared.isPendingDeletion(message.id)
        }, order: 10)
    }

    /// Thread-safe fast-path check called during chat history entry mapping.
    public func isPendingDeletion(_ messageId: MessageId) -> Bool {
        self.lock.lock()
        let hidden = self.pendingHiddenIds.contains(messageId)
        self.lock.unlock()
        return hidden
    }

    /// Queues message deletion behind a 5-second global Undo bar.
    public func enqueueDeletion(
        context: AccountContext,
        messageIds: [MessageId],
        type: InteractiveMessagesDeletionType,
        onLocalHide: (() -> Void)? = nil,
        onLocalRestore: (() -> Void)? = nil
    ) {
        guard !messageIds.isEmpty else {
            return
        }
        let work = { [weak self] in
            guard let self else {
                return
            }
            self.lock.lock()
            for id in messageIds {
                self.pendingHiddenIds.insert(id)
            }
            self.pendingBatches.append(PendingBatch(
                context: context,
                messageIds: messageIds,
                type: type,
                onLocalRestore: onLocalRestore
            ))
            let totalCount = self.pendingHiddenIds.count
            self.lock.unlock()

            onLocalHide?()
            MTMessageDecorationHooks.redrawAll()
            self.presentOrUpdateBar(context: context, totalCount: totalCount)
            self.resetTimers()
        }
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    private func resetTimers() {
        self.commitTimer?.invalidate()
        self.countdownTimer?.invalidate()
        self.deadline = CACurrentMediaTime() + Self.undoDuration

        self.commitTimer = Foundation.Timer.scheduledTimer(withTimeInterval: Self.undoDuration, repeats: false) { [weak self] _ in
            self?.commitPendingImmediately()
        }
        self.countdownTimer = Foundation.Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self else {
                return
            }
            let remaining = max(0.0, self.deadline - CACurrentMediaTime())
            self.barView?.updateRemainingSeconds(Int(ceil(remaining)))
        }
        self.barView?.restartProgressAnimation(duration: Self.undoDuration)
    }

    private func activeHostWindow(context: AccountContext) -> UIWindow? {
        if let mainWin = context.sharedContext.mainWindow?.viewController?.view.window {
            return mainWin
        }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        return windows.first(where: { $0.isKeyWindow && !$0.isHidden }) ?? windows.first(where: { !$0.isHidden })
    }

    private func presentOrUpdateBar(context: AccountContext, totalCount: Int) {
        guard let window = self.activeHostWindow(context: context) else {
            return
        }
        let isDark = context.sharedContext.currentPresentationData.with { $0.theme.overallDarkAppearance }
        if let existing = self.barView {
            if existing.superview !== window {
                existing.removeFromSuperview()
                window.addSubview(existing)
            }
            window.bringSubviewToFront(existing)
            existing.applyTheme(isDark: isDark)
            existing.updateCount(totalCount)
            self.layoutBar(existing, in: window)
            return
        }

        let bar = MTGlobalDeleteUndoBarView(isDark: isDark) { [weak self] in
            self?.undoPendingDeletions()
        }
        bar.tag = 94771
        bar.updateCount(totalCount)
        bar.alpha = 0.0
        bar.transform = CGAffineTransform(translationX: 0.0, y: 18.0)
        window.addSubview(bar)
        self.layoutBar(bar, in: window)
        self.barView = bar

        UIView.animate(withDuration: 0.24, delay: 0.0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0.4, options: [.allowUserInteraction]) {
            bar.alpha = 1.0
            bar.transform = .identity
        }
    }

    private func layoutBar(_ bar: UIView, in window: UIWindow) {
        let horizontalMargin: CGFloat = 14.0
        let width = min(440.0, max(240.0, window.bounds.width - horizontalMargin * 2.0))
        let height: CGFloat = 52.0
        let bottomInset = max(window.safeAreaInsets.bottom, 16.0) + 56.0
        let x = floor((window.bounds.width - width) * 0.5)
        let y = window.bounds.height - bottomInset - height
        bar.frame = CGRect(x: x, y: y, width: width, height: height)
    }

    private func dismissBar() {
        self.commitTimer?.invalidate()
        self.commitTimer = nil
        self.countdownTimer?.invalidate()
        self.countdownTimer = nil

        guard let bar = self.barView else {
            return
        }
        self.barView = nil
        UIView.animate(withDuration: 0.20, animations: {
            bar.alpha = 0.0
            bar.transform = CGAffineTransform(translationX: 0.0, y: 14.0)
        }, completion: { _ in
            bar.removeFromSuperview()
        })
    }

    private func undoPendingDeletions() {
        self.lock.lock()
        let batches = self.pendingBatches
        self.pendingBatches.removeAll()
        self.pendingHiddenIds.removeAll()
        self.lock.unlock()

        self.dismissBar()
        for batch in batches {
            batch.onLocalRestore?()
        }
        MTMessageDecorationHooks.redrawAll()
    }

    public func commitPendingImmediately() {
        self.lock.lock()
        let batches = self.pendingBatches
        self.pendingBatches.removeAll()
        self.pendingHiddenIds.removeAll()
        self.lock.unlock()

        if Thread.isMainThread {
            self.dismissBar()
        } else {
            DispatchQueue.main.async {
                self.dismissBar()
            }
        }
        guard !batches.isEmpty else {
            return
        }
        for batch in batches {
            let _ = batch.context.engine.messages.deleteMessagesInteractively(
                messageIds: batch.messageIds,
                type: batch.type
            ).startStandalone()
        }
    }
}

private final class MTGlobalDeleteUndoBarView: UIView {
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
    private let ringTrackLayer = CAShapeLayer()
    private let ringProgressLayer = CAShapeLayer()
    private let secondsLabel = UILabel()
    private let titleLabel = UILabel()
    private let undoButton = UIButton(type: .system)
    private let onUndo: () -> Void

    init(isDark: Bool, onUndo: @escaping () -> Void) {
        self.onUndo = onUndo
        super.init(frame: .zero)

        self.layer.cornerRadius = 15.0
        self.layer.shadowColor = UIColor.black.cgColor
        self.layer.shadowOpacity = 0.24
        self.layer.shadowRadius = 12.0
        self.layer.shadowOffset = CGSize(width: 0.0, height: 4.0)

        self.blurView.layer.cornerRadius = 15.0
        self.blurView.clipsToBounds = true
        self.addSubview(self.blurView)

        self.ringTrackLayer.fillColor = UIColor.clear.cgColor
        self.ringTrackLayer.lineWidth = 2.2
        self.blurView.contentView.layer.addSublayer(self.ringTrackLayer)

        self.ringProgressLayer.fillColor = UIColor.clear.cgColor
        self.ringProgressLayer.lineWidth = 2.2
        self.ringProgressLayer.lineCap = .round
        self.blurView.contentView.layer.addSublayer(self.ringProgressLayer)

        self.secondsLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 12.0, weight: .semibold)
        self.secondsLabel.textAlignment = .center
        self.secondsLabel.text = "5"
        self.blurView.contentView.addSubview(self.secondsLabel)

        self.titleLabel.font = UIFont.systemFont(ofSize: 14.5, weight: .medium)
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.blurView.contentView.addSubview(self.titleLabel)

        self.undoButton.setTitle("Отменить", for: .normal)
        self.undoButton.titleLabel?.font = UIFont.systemFont(ofSize: 15.0, weight: .semibold)
        self.undoButton.addTarget(self, action: #selector(self.undoTapped), for: .touchUpInside)
        self.blurView.contentView.addSubview(self.undoButton)

        self.applyTheme(isDark: isDark)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) not supported")
    }

    func applyTheme(isDark: Bool) {
        self.blurView.effect = UIBlurEffect(style: isDark ? .systemChromeMaterialDark : .systemChromeMaterialDark)
        self.secondsLabel.textColor = .white
        self.titleLabel.textColor = .white
        self.ringTrackLayer.strokeColor = UIColor(white: 1.0, alpha: 0.22).cgColor
        self.ringProgressLayer.strokeColor = UIColor.white.cgColor
        self.undoButton.setTitleColor(UIColor(red: 0.36, green: 0.78, blue: 1.0, alpha: 1.0), for: .normal)
    }

    func updateCount(_ count: Int) {
        self.titleLabel.text = "Удалено (\(count))"
        self.setNeedsLayout()
    }

    func updateRemainingSeconds(_ seconds: Int) {
        self.secondsLabel.text = "\(max(1, seconds))"
    }

    func restartProgressAnimation(duration: TimeInterval) {
        self.secondsLabel.text = "\(Int(ceil(duration)))"
        self.ringProgressLayer.removeAnimation(forKey: "mtUndoCountdown")
        self.ringProgressLayer.strokeEnd = 0.0
        let anim = CABasicAnimation(keyPath: "strokeEnd")
        anim.fromValue = 1.0
        anim.toValue = 0.0
        anim.duration = duration
        anim.timingFunction = CAMediaTimingFunction(name: .linear)
        anim.isRemovedOnCompletion = false
        anim.fillMode = .forwards
        self.ringProgressLayer.add(anim, forKey: "mtUndoCountdown")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.blurView.frame = self.bounds

        let ringSize: CGFloat = 26.0
        let ringRect = CGRect(
            x: 14.0,
            y: floor((self.bounds.height - ringSize) * 0.5),
            width: ringSize,
            height: ringSize
        )
        let center = CGPoint(x: ringRect.midX, y: ringRect.midY)
        let radius = (ringSize - 3.0) * 0.5
        let circlePath = UIBezierPath(
            arcCenter: center,
            radius: radius,
            startAngle: -CGFloat.pi * 0.5,
            endAngle: CGFloat.pi * 1.5,
            clockwise: true
        ).cgPath
        self.ringTrackLayer.path = circlePath
        self.ringProgressLayer.path = circlePath
        self.secondsLabel.frame = ringRect

        let undoSize = self.undoButton.sizeThatFits(CGSize(width: 120.0, height: 36.0))
        let undoWidth = max(84.0, undoSize.width + 16.0)
        self.undoButton.frame = CGRect(
            x: self.bounds.width - undoWidth - 10.0,
            y: floor((self.bounds.height - 36.0) * 0.5),
            width: undoWidth,
            height: 36.0
        )

        let titleX = ringRect.maxX + 12.0
        let titleW = max(60.0, self.undoButton.frame.minX - titleX - 8.0)
        self.titleLabel.frame = CGRect(
            x: titleX,
            y: floor((self.bounds.height - 22.0) * 0.5),
            width: titleW,
            height: 22.0
        )
    }

    @objc private func undoTapped() {
        self.onUndo()
    }
}
