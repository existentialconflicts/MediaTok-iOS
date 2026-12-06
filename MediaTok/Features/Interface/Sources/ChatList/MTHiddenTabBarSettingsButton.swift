import Foundation
import UIKit
import AsyncDisplayKit
import Display
import AppBundle
import ComponentFlow
import TelegramCore
import TelegramPresentationData
import AccountContext
import ChatListUI
import NavigationBarComponent
import PeerInfoScreen
import MTHooks

/// With the tab bar hidden («Скрыть панель вкладок») the root chat list places a compact Settings
/// gear in the left header capsule next to «Edit» (instead of crowding the right capsule alongside
/// compose/story/account avatar), so the centered «Чаты» title never gets squeezed or overlapped.
enum MTHiddenTabBarSettingsButton {
    private final class CachedNodeEntry {
        weak var context: AccountContext?
        let node: MTLeftSettingsEditNode

        init(context: AccountContext, node: MTLeftSettingsEditNode) {
            self.context = context
            self.node = node
        }
    }

    private static var cachedNodes: [ObjectIdentifier: CachedNodeEntry] = [:]

    static func register() {
        MTChatListHooks.headerLeftButton.register({ leftButton, header in
            guard case .chatList(groupId: .root) = header.location, InterfaceSnapshots.shared.current.tabBarStyle.hidesBar else {
                return leftButton
            }
            let context = header.context
            guard let existing = leftButton else {
                return NavigationBarComponent.Button(
                    id: "mt.settings",
                    content: .icon(imageName: "Chat List/Tabs/IconSettings"),
                    action: { _ in
                        MTHiddenTabBarSettingsButton.openSettings(context: context)
                    }
                )
            }
            // Keep «Done» intact while editing or reordering folder tabs.
            guard existing.id == AnyHashable("edit"), case let .text(title, isBold) = existing.content else {
                return leftButton
            }

            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let theme = presentationData.theme
            let node = MTHiddenTabBarSettingsButton.leftNode(for: context)
            node.update(
                title: title,
                isBold: isBold,
                buttonColor: theme.rootController.navigationBar.buttonColor,
                settingsTitle: presentationData.strings.Settings_Title,
                onSettings: {
                    MTHiddenTabBarSettingsButton.openSettings(context: context)
                },
                onEdit: existing.action
            )
            return NavigationBarComponent.Button(
                id: "mt.left.settingsEdit",
                content: .node(node),
                staysInRow: true,
                action: { _ in }
            )
        })
    }

    private static func leftNode(for context: AccountContext) -> MTLeftSettingsEditNode {
        let key = ObjectIdentifier(context)
        self.cachedNodes = self.cachedNodes.filter { $0.value.context != nil }
        if let entry = self.cachedNodes[key] {
            return entry.node
        }
        let node = MTLeftSettingsEditNode()
        self.cachedNodes[key] = CachedNodeEntry(context: context, node: node)
        return node
    }

    /// The Settings tab, or — when the tab bar is hidden — a Settings screen pushed on top
    /// (swipe back returns to the chats).
    static func openSettings(context: AccountContext) {
        guard let entry = MTRootRegistry.shared.allEntries.first(where: { $0.context === context }) else {
            return
        }
        if !InterfaceSnapshots.shared.current.tabBarStyle.hidesBar, let tabBarController = entry.tabBarController, let settings = entry.settings, let index = tabBarController.controllers.firstIndex(where: { $0 === settings }) {
            tabBarController.selectedIndex = index
            return
        }
        guard let navigationController = entry.navigationController else {
            return
        }
        let controller = PeerInfoScreenImpl(context: context, updatedPresentationData: nil, peerId: context.account.peerId, avatarInitiallyExpanded: false, isOpenedFromChat: false, reactionSourceMessageId: nil, callMessages: [], isSettings: true)
        navigationController.pushViewController(controller)
    }
}

/// Compact dual-action node hosted inside the left navigation glass pill: [ ⚙ | Edit ].
/// Uses native UIControl subviews (`HighlightableButton`) so each half highlights and fires
/// independently without forwarding touches to the parent `NavigationButtonComponent`.
private final class MTLeftSettingsEditNode: ASDisplayNode, NavigationButtonCustomDisplayNode {
    var isHighlightable: Bool {
        return false
    }

    private let settingsButton = HighlightableButton()
    private let editButton = HighlightableButton()
    private let settingsIconView = UIImageView()
    private let editLabel = UILabel()

    private var currentTitle: String = ""
    private var currentIsBold: Bool = false
    private var currentColor: UIColor = .label
    private var currentSettingsTitle: String = "Settings"
    private var onSettings: (() -> Void)?
    private var onEdit: ((UIView) -> Void)?

    private var measuredEditWidth: CGFloat = 48.0
    private let settingsSlotWidth: CGFloat = 36.0

    override init() {
        super.init()
        self.isUserInteractionEnabled = true
    }

    override func didLoad() {
        super.didLoad()

        self.settingsIconView.contentMode = .scaleAspectFit
        self.settingsIconView.isUserInteractionEnabled = false
        self.settingsButton.accessibilityLabel = self.currentSettingsTitle
        self.settingsButton.addSubview(self.settingsIconView)
        self.settingsButton.addTarget(self, action: #selector(self.settingsTapped), for: .touchUpInside)
        self.view.addSubview(self.settingsButton)

        self.editLabel.textAlignment = .center
        self.editLabel.lineBreakMode = .byTruncatingTail
        self.editLabel.isUserInteractionEnabled = false
        self.editButton.addSubview(self.editLabel)
        self.editButton.addTarget(self, action: #selector(self.editTapped), for: .touchUpInside)
        self.view.addSubview(self.editButton)

        self.applyVisuals()
    }

    func update(
        title: String,
        isBold: Bool,
        buttonColor: UIColor,
        settingsTitle: String,
        onSettings: @escaping () -> Void,
        onEdit: @escaping (UIView) -> Void
    ) {
        let appearanceChanged = (self.currentTitle != title) || (self.currentIsBold != isBold) || (self.currentColor != buttonColor) || (self.currentSettingsTitle != settingsTitle)
        self.currentTitle = title
        self.currentIsBold = isBold
        self.currentColor = buttonColor
        self.currentSettingsTitle = settingsTitle
        self.onSettings = onSettings
        self.onEdit = onEdit

        let font = isBold ? Font.bold(17.0) : Font.medium(17.0)
        let textWidth = ceil((title as NSString).size(withAttributes: [.font: font]).width)
        self.measuredEditWidth = max(40.0, textWidth + 16.0)

        if appearanceChanged && self.isNodeLoaded {
            self.applyVisuals()
            self.setNeedsLayout()
        }
    }

    private func applyVisuals() {
        let font = self.currentIsBold ? Font.bold(17.0) : Font.medium(17.0)
        self.editLabel.font = font
        self.editLabel.textColor = self.currentColor
        self.editLabel.text = self.currentTitle
        self.editButton.accessibilityLabel = self.currentTitle
        self.settingsButton.accessibilityLabel = self.currentSettingsTitle

        if let baseIcon = UIImage(bundleImageName: "Chat List/Tabs/IconSettings") {
            self.settingsIconView.image = generateTintedImage(image: baseIcon, color: self.currentColor)
            self.settingsIconView.tintColor = nil
        } else {
            let cfg = UIImage.SymbolConfiguration(pointSize: 18.0, weight: .medium)
            self.settingsIconView.image = UIImage(systemName: "gearshape", withConfiguration: cfg)?.withRenderingMode(.alwaysTemplate)
            self.settingsIconView.tintColor = self.currentColor
        }
    }

    override func calculateSizeThatFits(_ constrainedSize: CGSize) -> CGSize {
        let height = constrainedSize.height > 0.0 ? min(44.0, constrainedSize.height) : 44.0
        let totalWidth = self.settingsSlotWidth + self.measuredEditWidth
        return CGSize(width: min(max(80.0, totalWidth), constrainedSize.width > 0.0 ? constrainedSize.width : totalWidth), height: height)
    }

    override func layout() {
        super.layout()
        let bounds = self.bounds
        let height = bounds.height

        let settingsWidth = min(self.settingsSlotWidth, bounds.width)
        self.settingsButton.frame = CGRect(x: 0.0, y: 0.0, width: settingsWidth, height: height)
        let iconSide: CGFloat = 22.0
        self.settingsIconView.frame = CGRect(
            x: floor((settingsWidth - iconSide) * 0.5) + 3.0,
            y: floor((height - iconSide) * 0.5),
            width: iconSide,
            height: iconSide
        )

        let editX = settingsWidth
        let editW = max(0.0, bounds.width - editX)
        self.editButton.frame = CGRect(x: editX, y: 0.0, width: editW, height: height)
        self.editLabel.frame = CGRect(x: 2.0, y: 0.0, width: max(0.0, editW - 10.0), height: height)
    }

    @objc private func settingsTapped() {
        self.onSettings?()
    }

    @objc private func editTapped() {
        self.onEdit?(self.editButton)
    }
}
