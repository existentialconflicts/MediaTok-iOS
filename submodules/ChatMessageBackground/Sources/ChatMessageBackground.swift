import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramPresentationData
import WallpaperBackgroundNode
import MTAppearanceSettings // MEDIATOK: bubble editor (fill opacity)

public enum ChatMessageBackgroundMergeType: Equatable {
    case None, Side, Top(side: Bool), Bottom, Both, Extracted
    
    public init(top: Bool, bottom: Bool, side: Bool) {
        if top && bottom {
            self = .Both
        } else if top {
            self = .Top(side: side)
        } else if bottom {
            if side {
                self = .Side
            } else {
                self = .Bottom
            }
        } else {
            if side {
                self = .Side
            } else {
                self = .None
            }
        }
    }
}

public enum ChatMessageBackgroundType: Equatable {
    case none
    case incoming(ChatMessageBackgroundMergeType)
    case outgoing(ChatMessageBackgroundMergeType)

    public static func ==(lhs: ChatMessageBackgroundType, rhs: ChatMessageBackgroundType) -> Bool {
        switch lhs {
            case .none:
                if case .none = rhs {
                    return true
                } else {
                    return false
                }
            case let .incoming(mergeType):
                if case .incoming(mergeType) = rhs {
                    return true
                } else {
                    return false
                }
            case let .outgoing(mergeType):
                if case .outgoing(mergeType) = rhs {
                    return true
                } else {
                    return false
                }
        }
    }
}

public class ChatMessageBackground: ASDisplayNode {
    public weak var backdropNode: ChatMessageBubbleBackdrop?
        
    public private(set) var type: ChatMessageBackgroundType?
    private var currentHighlighted: Bool?
    private var hasWallpaper: Bool?
    private var graphics: PrincipalThemeEssentialGraphics?
    private var maskMode: Bool?
    private let outlineImageNode: ASImageNode
    private weak var backgroundNode: WallpaperBackgroundNode?
    
    private var imageFrame: CGRect?
    private var imageView: UIImageView?
    private var imageViewImage: UIImage?
    // MEDIATOK: bubble fill opacity of the bubble editor; 1 = upstream
    private var mtFillAlpha: CGFloat = 1.0
    private var mtAestheticActive: Bool = false

    private var tearBands: [BubbleTearBand] = []
    private var tearMaskView: BubbleTearMaskView?
    
    public var customHighlightColor: UIColor? {
        didSet {
            self.imageView?.tintColor = self.customHighlightColor
        }
    }
    
    public var backgroundFrame: CGRect = .zero
    
    public var hasImage: Bool {
        self.imageViewImage != nil
    }
    
    public override init() {
        self.outlineImageNode = ASImageNode()
        self.outlineImageNode.displaysAsynchronously = false
        self.outlineImageNode.displayWithoutProcessing = true
        
        super.init()
                
        self.isUserInteractionEnabled = false
        self.addSubnode(self.outlineImageNode)
    }
    
    override public func didLoad() {
        super.didLoad()
        
        let imageView = UIImageView()
        self.imageView = imageView
        self.view.addSubview(imageView)
        
        imageView.image = self.imageViewImage
        imageView.tintColor = self.customHighlightColor
        imageView.alpha = self.mtFillAlpha // MEDIATOK: bubble fill opacity
        
        if let imageFrame = self.imageFrame {
            imageView.frame = imageFrame
        }
    }
    
    public func updateLayout(size: CGSize, transition: ContainedViewLayoutTransition) {
        let imageFrame = CGRect(origin: CGPoint(), size: size).insetBy(dx: -1.0, dy: -1.0)
        self.imageFrame = imageFrame
        if let imageView = self.imageView {
            transition.updateFrame(view: imageView, frame: imageFrame)
        }
        transition.updateFrame(node: self.outlineImageNode, frame: CGRect(origin: CGPoint(), size: size).insetBy(dx: -1.0, dy: -1.0))
        self.updateTearMask(size: size, animation: .None)
    }

    public func updateLayout(size: CGSize, transition: ListViewItemUpdateAnimation) {
        let imageFrame = CGRect(origin: CGPoint(), size: size).insetBy(dx: -1.0, dy: -1.0)
        self.imageFrame = imageFrame
        if let imageView = self.imageView {
            transition.animator.updateFrame(layer: imageView.layer, frame: imageFrame, completion: nil)
        }

        transition.animator.updateFrame(layer: self.outlineImageNode.layer, frame: CGRect(origin: CGPoint(), size: size).insetBy(dx: -1.0, dy: -1.0), completion: nil)
        self.updateTearMask(size: size, animation: transition)
    }

    public func setMaskMode(_ maskMode: Bool) {
        if let type = self.type, let hasWallpaper = self.hasWallpaper, let highlighted = self.currentHighlighted, let graphics = self.graphics, let backgroundNode = self.backgroundNode {
            self.setType(type: type, highlighted: highlighted, graphics: graphics, maskMode: maskMode, hasWallpaper: hasWallpaper, transition: .immediate, backgroundNode: backgroundNode)
        }
    }

    /// Cuts full-width bands out of the bubble. Bands are in this node's own coordinate space and
    /// must already have been through `resolveBubbleTearBands`.
    public func setTearBands(_ bands: [BubbleTearBand], animation: ListViewItemUpdateAnimation) {
        self.tearBands = bands
        self.updateTearMask(size: self.bounds.size, animation: animation)
    }

    /// `size` is passed rather than read from `bounds` because the layout passes above set the
    /// node's own frame afterwards — reading `bounds` here would mask against the previous size.
    private func updateTearMask(size: CGSize, animation: ListViewItemUpdateAnimation) {
        if self.tearBands.isEmpty {
            if let tearMaskView = self.tearMaskView {
                self.tearMaskView = nil
                self.view.mask = nil
                tearMaskView.removeFromSuperview()
            }
            return
        }

        let tearMaskView: BubbleTearMaskView
        if let current = self.tearMaskView {
            tearMaskView = current
        } else if let created = BubbleTearMaskView.make() {
            tearMaskView = created
            self.tearMaskView = created
            self.view.mask = created
        } else {
            // No `luminanceToAlpha` on this build: leave the bubble whole rather than mask it with
            // a surface that cannot punch holes.
            return
        }

        // The image view and the outline node are both inset by -1, and a mask layer clips to its
        // own bounds, so the mask has to cover more than `bounds`.
        let maskFrame = CGRect(origin: CGPoint(), size: size).insetBy(dx: -bubbleTearMaskInset, dy: -bubbleTearMaskInset)
        tearMaskView.frame = maskFrame
        tearMaskView.update(
            bands: self.tearBands.map { $0.offsetBy(dx: -maskFrame.minX, dy: -maskFrame.minY) },
            tailInsets: BubbleTearTailInsets(type: self.type ?? .none),
            animation: animation
        )
    }
    
    public func currentCorners(bubbleCorners: PresentationChatBubbleCorners) -> (topLeftRadius: CGFloat, topRightRadius: CGFloat, bottomLeftRadius: CGFloat, bottomRightRadius: CGFloat, drawTail: Bool)? {
        if !bubbleCorners.bubbleMode {
            // Bubble mode off draws bubbles without a tail (see PrincipalThemeEssentialGraphics).
            guard var corners = self.currentCornersWithTail(bubbleCorners: bubbleCorners) else {
                return nil
            }
            corners.drawTail = false
            return corners
        }
        return self.currentCornersWithTail(bubbleCorners: bubbleCorners)
    }
    
    private func currentCornersWithTail(bubbleCorners: PresentationChatBubbleCorners) -> (topLeftRadius: CGFloat, topRightRadius: CGFloat, bottomLeftRadius: CGFloat, bottomRightRadius: CGFloat, drawTail: Bool)? {
        guard let type = self.type else {
            return nil
        }
        
        let maxRadius = bubbleCorners.mainRadius
        let minRadius = bubbleCorners.auxiliaryRadius
        
        switch type {
        case .none:
            return nil
        case let .incoming(mergeType):
            switch mergeType {
            case .None:
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: true, neighbors: .none)
            case let .Top(side):
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: true, neighbors: .top(side: side))
            case .Bottom:
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: true, neighbors: .bottom)
            case .Both:
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: true, neighbors: .both)
            case .Side:
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: true, neighbors: .side)
            case .Extracted:
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: true, neighbors: .extracted)
            }
        case let .outgoing(mergeType):
            switch mergeType {
            case .None:
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: false, neighbors: .none)
            case let .Top(side):
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: false, neighbors: .top(side: side))
            case .Bottom:
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: false, neighbors: .bottom)
            case .Both:
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: false, neighbors: .both)
            case .Side:
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: false, neighbors: .side)
            case .Extracted:
                return messageBubbleArguments(maxCornerRadius: maxRadius, minCornerRadius: minRadius, incoming: false, neighbors: .extracted)
            }
        }
    }
    
    public func setType(type: ChatMessageBackgroundType, highlighted: Bool, graphics: PrincipalThemeEssentialGraphics, maskMode: Bool, hasWallpaper: Bool, transition: ContainedViewLayoutTransition, backgroundNode: WallpaperBackgroundNode?) {
        let previousType = self.type
        let mtPerceptual = (self.backdropNode?.solidFill == nil) && (mtPerceptualBackdropParams(for: type) != nil)
        // `self.maskMode` is never stored, so this never returns and the image below follows the
        // wallpaper's `hasBubbleBackground` on every pass. `ChatMessageBubbleBackdrop.updateContent`
        // follows the same answer; a guard that returns here must also compare that answer, or a
        // flip leaves the bubble drawn by neither.
        if let currentType = previousType, currentType == type, self.currentHighlighted == highlighted, self.graphics === graphics, backgroundNode === self.backgroundNode, self.maskMode == maskMode, self.hasWallpaper == hasWallpaper, self.mtAestheticActive == mtPerceptual {
            return
        }
        self.type = type
        self.currentHighlighted = highlighted
        self.graphics = graphics
        self.backgroundNode = backgroundNode
        self.hasWallpaper = hasWallpaper
        self.mtAestheticActive = mtPerceptual
        // MEDIATOK: bubble fill opacity (appearance snapshot; a change rebuilds the theme, so `graphics` changes too)
        self.mtFillAlpha = CGFloat(MTAppearanceSnapshot.current.bubbles?.backgroundAlpha ?? 1.0)
        self.imageView?.alpha = self.mtFillAlpha
        
        var image: UIImage?
        
        switch type {
        case .none:
            image = nil
        case let .incoming(mergeType):
            if mtPerceptual && !highlighted {
                image = nil
            } else if maskMode, let backgroundNode = backgroundNode, backgroundNode.hasBubbleBackground(for: .incoming), !highlighted {
                image = nil
            } else {
                switch mergeType {
                case .None:
                    image = highlighted ? graphics.chatMessageBackgroundIncomingHighlightedImage : graphics.chatMessageBackgroundIncomingImage
                case let .Top(side):
                    if side {
                        image = highlighted ? graphics.chatMessageBackgroundIncomingMergedTopSideHighlightedImage : graphics.chatMessageBackgroundIncomingMergedTopSideImage
                    } else {
                        image = highlighted ? graphics.chatMessageBackgroundIncomingMergedTopHighlightedImage : graphics.chatMessageBackgroundIncomingMergedTopImage
                    }
                case .Bottom:
                    image = highlighted ? graphics.chatMessageBackgroundIncomingMergedBottomHighlightedImage : graphics.chatMessageBackgroundIncomingMergedBottomImage
                case .Both:
                    image = highlighted ? graphics.chatMessageBackgroundIncomingMergedBothHighlightedImage : graphics.chatMessageBackgroundIncomingMergedBothImage
                case .Side:
                    image = highlighted ? graphics.chatMessageBackgroundIncomingMergedSideHighlightedImage : graphics.chatMessageBackgroundIncomingMergedSideImage
                case .Extracted:
                    image = graphics.chatMessageBackgroundIncomingExtractedImage
                }
            }
        case let .outgoing(mergeType):
            if mtPerceptual && !highlighted {
                image = nil
            } else if maskMode, let backgroundNode = backgroundNode, backgroundNode.hasBubbleBackground(for: .outgoing), !highlighted {
                image = nil
            } else {
                switch mergeType {
                case .None:
                    image = highlighted ? graphics.chatMessageBackgroundOutgoingHighlightedImage : graphics.chatMessageBackgroundOutgoingImage
                case let .Top(side):
                    if side {
                        image = highlighted ? graphics.chatMessageBackgroundOutgoingMergedTopSideHighlightedImage : graphics.chatMessageBackgroundOutgoingMergedTopSideImage
                    } else {
                        image = highlighted ? graphics.chatMessageBackgroundOutgoingMergedTopHighlightedImage : graphics.chatMessageBackgroundOutgoingMergedTopImage
                    }
                case .Bottom:
                    image = highlighted ? graphics.chatMessageBackgroundOutgoingMergedBottomHighlightedImage : graphics.chatMessageBackgroundOutgoingMergedBottomImage
                case .Both:
                    image = highlighted ? graphics.chatMessageBackgroundOutgoingMergedBothHighlightedImage : graphics.chatMessageBackgroundOutgoingMergedBothImage
                case .Side:
                    image = highlighted ? graphics.chatMessageBackgroundOutgoingMergedSideHighlightedImage : graphics.chatMessageBackgroundOutgoingMergedSideImage
                case .Extracted:
                    image = graphics.chatMessageBackgroundOutgoingExtractedImage
                }
            }
        }
        
        let outlineImage: UIImage?
        if hasWallpaper || mtPerceptual || MTAppearanceSnapshot.current.wallpaper4kActive {
            switch type {
            case .none:
                outlineImage = nil
            case let .incoming(mergeType):
                switch mergeType {
                case .None:
                    outlineImage = graphics.chatMessageBackgroundIncomingOutlineImage
                case let .Top(side):
                    if side {
                        outlineImage = graphics.chatMessageBackgroundIncomingMergedTopSideOutlineImage
                    } else {
                        outlineImage = graphics.chatMessageBackgroundIncomingMergedTopOutlineImage
                    }
                case .Bottom:
                    outlineImage = graphics.chatMessageBackgroundIncomingMergedBottomOutlineImage
                case .Both:
                    outlineImage = graphics.chatMessageBackgroundIncomingMergedBothOutlineImage
                case .Side:
                    outlineImage = graphics.chatMessageBackgroundIncomingMergedSideOutlineImage
                case .Extracted:
                    outlineImage = graphics.chatMessageBackgroundIncomingExtractedOutlineImage
                }
            case let .outgoing(mergeType):
                switch mergeType {
                case .None:
                    outlineImage = graphics.chatMessageBackgroundOutgoingOutlineImage
                case let .Top(side):
                    if side {
                        outlineImage = graphics.chatMessageBackgroundOutgoingMergedTopSideOutlineImage
                    } else {
                        outlineImage = graphics.chatMessageBackgroundOutgoingMergedTopOutlineImage
                    }
                case .Bottom:
                    outlineImage = graphics.chatMessageBackgroundOutgoingMergedBottomOutlineImage
                case .Both:
                    outlineImage = graphics.chatMessageBackgroundOutgoingMergedBothOutlineImage
                case .Side:
                    outlineImage = graphics.chatMessageBackgroundOutgoingMergedSideOutlineImage
                case .Extracted:
                    outlineImage = graphics.chatMessageBackgroundOutgoingExtractedOutlineImage
                }
            }
        } else {
            outlineImage = nil
        }
        
        if let previousType = previousType, previousType != .none, type == .none {
            if transition.isAnimated, let imageView = self.imageView {
                let tempLayer = CALayer()
                tempLayer.contents = imageView.layer.contents
                tempLayer.contentsScale = imageView.layer.contentsScale
                tempLayer.rasterizationScale = imageView.layer.rasterizationScale
                tempLayer.contentsGravity = imageView.layer.contentsGravity
                tempLayer.contentsCenter = imageView.layer.contentsCenter
                
                tempLayer.frame = imageView.frame
                self.layer.insertSublayer(tempLayer, above: imageView.layer)
                transition.updateAlpha(layer: tempLayer, alpha: 0.0, completion: { [weak tempLayer] _ in
                    tempLayer?.removeFromSuperlayer()
                })
            }
        } else if transition.isAnimated, let imageView = self.imageView {
            if let previousContents = imageView.layer.contents {
                if let image = image {
                    if (previousContents as AnyObject) !== image.cgImage {
                        imageView.layer.animate(from: previousContents as AnyObject, to: image.cgImage! as AnyObject, keyPath: "contents", timingFunction: CAMediaTimingFunctionName.easeInEaseOut.rawValue, duration: 0.42)
                    }
                } else {
                    let tempLayer = CALayer()
                    tempLayer.contents = imageView.layer.contents
                    tempLayer.contentsScale = imageView.layer.contentsScale
                    tempLayer.rasterizationScale = imageView.layer.rasterizationScale
                    tempLayer.contentsGravity = imageView.layer.contentsGravity
                    tempLayer.contentsCenter = imageView.layer.contentsCenter
                    tempLayer.compositingFilter = imageView.layer.compositingFilter
                    
                    tempLayer.frame = imageView.frame
                    
                    imageView.superview?.layer.insertSublayer(tempLayer, above: imageView.layer)
                    transition.updateAlpha(layer: tempLayer, alpha: 0.0, completion: { [weak tempLayer] _ in
                        tempLayer?.removeFromSuperlayer()
                    })
                }
            }
        }
        
        self.imageViewImage = image
        if let imageView = self.imageView {
            imageView.image = image
        }
        
        self.outlineImageNode.image = outlineImage
    }

    public func animateFrom(sourceView: UIView, transition: CombinedTransition) {
        if transition.isAnimated {
            self.imageView?.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.1)
            self.outlineImageNode.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.1)
            
            let sourceViewFrame = sourceView.frame

            self.view.addSubview(sourceView)

            sourceView.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.15, removeOnCompletion: false, completion: { [weak sourceView] _ in
                sourceView?.removeFromSuperview()
            })

            if let imageView = self.imageView {
                transition.animateFrame(layer: imageView.layer, from: sourceView.frame)
                transition.updateFrame(layer: sourceView.layer, frame: CGRect(origin: imageView.frame.origin, size: CGSize(width: imageView.frame.width - 7.0, height: imageView.frame.height)))
            }
            transition.animateFrame(layer: self.outlineImageNode.layer, from: sourceViewFrame)
        }
    }
}

public final class ChatMessageShadowNode: ASDisplayNode {
    private let contentNode: ASImageNode
    private var graphics: PrincipalThemeEssentialGraphics?
    
    public override init() {
        self.contentNode = ASImageNode()
        self.contentNode.isLayerBacked = true
        self.contentNode.displaysAsynchronously = false
        self.contentNode.displayWithoutProcessing = true
        
        super.init()
        
        self.transform = CATransform3DMakeRotation(CGFloat.pi, 0.0, 0.0, 1.0)
        
        self.isLayerBacked = true
        
        self.addSubnode(self.contentNode)
    }
    
    public func setType(type: ChatMessageBackgroundType, hasWallpaper: Bool, graphics: PrincipalThemeEssentialGraphics) {
        let shadowImage: UIImage?
        
        if hasWallpaper {
            switch type {
            case .none:
                shadowImage = nil
            case let .incoming(mergeType):
                switch mergeType {
                case .None:
                    shadowImage = graphics.chatMessageBackgroundIncomingShadowImage
                case let .Top(side):
                    if side {
                        shadowImage = graphics.chatMessageBackgroundIncomingMergedTopSideShadowImage
                    } else {
                        shadowImage = graphics.chatMessageBackgroundIncomingMergedTopShadowImage
                    }
                case .Bottom:
                    shadowImage = graphics.chatMessageBackgroundIncomingMergedBottomShadowImage
                case .Both:
                    shadowImage = graphics.chatMessageBackgroundIncomingMergedBothShadowImage
                case .Side:
                    shadowImage = graphics.chatMessageBackgroundIncomingMergedSideShadowImage
                case .Extracted:
                    shadowImage = nil
                }
            case let .outgoing(mergeType):
                switch mergeType {
                case .None:
                    shadowImage = graphics.chatMessageBackgroundOutgoingShadowImage
                case let .Top(side):
                    if side {
                        shadowImage = graphics.chatMessageBackgroundOutgoingMergedTopSideShadowImage
                    } else {
                        shadowImage = graphics.chatMessageBackgroundOutgoingMergedTopShadowImage
                    }
                case .Bottom:
                    shadowImage = graphics.chatMessageBackgroundOutgoingMergedBottomShadowImage
                case .Both:
                    shadowImage = graphics.chatMessageBackgroundOutgoingMergedBothShadowImage
                case .Side:
                    shadowImage = graphics.chatMessageBackgroundOutgoingMergedSideShadowImage
                case .Extracted:
                    shadowImage = nil
                }
            }
        } else {
            shadowImage = nil
        }
        
        self.contentNode.image = shadowImage
    }
    
    public func updateLayout(backgroundFrame: CGRect, animator: ControlledTransitionAnimator) {
        animator.updateFrame(layer: self.contentNode.layer, frame: CGRect(origin: CGPoint(x: backgroundFrame.minX - 10.0, y: backgroundFrame.minY - 10.0), size: CGSize(width: backgroundFrame.width + 20.0, height: backgroundFrame.height + 20.0)), completion: nil)
    }
    
    public func updateLayout(backgroundFrame: CGRect, transition: ContainedViewLayoutTransition) {
        transition.updateFrame(layer: self.contentNode.layer, frame: CGRect(origin: CGPoint(x: backgroundFrame.minX - 10.0, y: backgroundFrame.minY - 10.0), size: CGSize(width: backgroundFrame.width + 20.0, height: backgroundFrame.height + 20.0)), completion: nil)
    }
}


private let maskInset: CGFloat = 1.0

public func bubbleMaskForType(_ type: ChatMessageBackgroundType, graphics: PrincipalThemeEssentialGraphics) -> UIImage? {
    let image: UIImage?
    switch type {
    case .none:
        image = nil
    case let .incoming(mergeType):
        switch mergeType {
        case .None:
            image = graphics.chatMessageBackgroundIncomingMaskImage
        case let .Top(side):
            if side {
                image = graphics.chatMessageBackgroundIncomingMergedTopSideMaskImage
            } else {
                image = graphics.chatMessageBackgroundIncomingMergedTopMaskImage
            }
        case .Bottom:
            image = graphics.chatMessageBackgroundIncomingMergedBottomMaskImage
        case .Both:
            image = graphics.chatMessageBackgroundIncomingMergedBothMaskImage
        case .Side:
            image = graphics.chatMessageBackgroundIncomingMergedSideMaskImage
        case .Extracted:
            image = graphics.chatMessageBackgroundIncomingExtractedMaskImage
        }
    case let .outgoing(mergeType):
        switch mergeType {
        case .None:
            image = graphics.chatMessageBackgroundOutgoingMaskImage
        case let .Top(side):
            if side {
                image = graphics.chatMessageBackgroundOutgoingMergedTopSideMaskImage
            } else {
                image = graphics.chatMessageBackgroundOutgoingMergedTopMaskImage
            }
        case .Bottom:
            image = graphics.chatMessageBackgroundOutgoingMergedBottomMaskImage
        case .Both:
            image = graphics.chatMessageBackgroundOutgoingMergedBothMaskImage
        case .Side:
            image = graphics.chatMessageBackgroundOutgoingMergedSideMaskImage
        case .Extracted:
            image = graphics.chatMessageBackgroundOutgoingExtractedMaskImage
        }
    }
    return image
}

/// MediaTok perceptual 2D OKLCH gradient & live frosted-glass bubble backdrop node.
private func mtPerceptualBackdropParams(for type: ChatMessageBackgroundType) -> (styleId: String, mode: MTChatBubbleRenderMode, incoming: Bool)? {
    let snap = MTAppearanceSnapshot.current
    guard snap.aestheticsStyle != "off" else {
        return nil
    }
    let mode = MTChatBubbleRenderMode.resolved(snap.aestheticsBubbleMode)
    switch type {
    case .none:
        return nil
    case let .incoming(mergeType):
        if mergeType == .Extracted || mode != .glass {
            return nil
        }
        return (snap.aestheticsStyle, mode, true)
    case let .outgoing(mergeType):
        if mergeType == .Extracted {
            return nil
        }
        return (snap.aestheticsStyle, mode, false)
    }
}

private final class MTPerceptualBubbleBackdropNode: ASDisplayNode, WallpaperBubbleBackgroundNode {
    var implicitContentUpdate: Bool = true
    private let texture: CGImage
    private let portalView: PortalView?
    private let glazeLayer: CALayer?

    init(texture: CGImage, portalView: PortalView?) {
        self.texture = texture
        self.portalView = portalView
        if portalView != nil {
            let glaze = CALayer()
            glaze.contents = texture
            glaze.contentsGravity = .resize
            glaze.magnificationFilter = .linear
            glaze.minificationFilter = .linear
            self.glazeLayer = glaze
        } else {
            self.glazeLayer = nil
        }
        super.init()
        self.clipsToBounds = true
        if portalView == nil {
            self.isLayerBacked = true
        }
    }

    override func didLoad() {
        super.didLoad()
        if let portalView = self.portalView {
            portalView.view.isUserInteractionEnabled = false
            portalView.view.frame = self.bounds
            self.view.addSubview(portalView.view)
        } else {
            self.layer.contents = self.texture
            self.layer.contentsGravity = .resize
            self.layer.magnificationFilter = .linear
            self.layer.minificationFilter = .linear
        }
        if let glazeLayer = self.glazeLayer {
            glazeLayer.frame = self.bounds
            self.layer.addSublayer(glazeLayer)
        }
    }

    override func layout() {
        super.layout()
        self.syncGlassSublayers(to: self.bounds)
    }

    override var frame: CGRect {
        didSet {
            if oldValue.size != self.bounds.size {
                self.syncGlassSublayers(to: self.bounds)
            }
        }
    }

    private func syncGlassSublayers(to bounds: CGRect) {
        guard self.portalView != nil || self.glazeLayer != nil else {
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.portalView?.view.frame = bounds
        self.glazeLayer?.frame = bounds
        CATransaction.commit()
    }

    func updateChildFrames(size: CGSize, animator: ControlledTransitionAnimator) {
        let localBounds = CGRect(origin: .zero, size: size)
        if let portalView = self.portalView {
            animator.updateFrame(layer: portalView.view.layer, frame: localBounds, completion: nil)
        }
        if let glazeLayer = self.glazeLayer {
            animator.updateFrame(layer: glazeLayer, frame: localBounds, completion: nil)
        }
    }

    func updateChildFrames(size: CGSize, transition: ContainedViewLayoutTransition) {
        let localBounds = CGRect(origin: .zero, size: size)
        if let portalView = self.portalView {
            transition.updateFrame(layer: portalView.view.layer, frame: localBounds)
        }
        if let glazeLayer = self.glazeLayer {
            transition.updateFrame(layer: glazeLayer, frame: localBounds)
        }
    }

    func reloadBindings() {
        self.portalView?.reloadPortal()
    }
}

/// A bubble background of one colour, in place of the wallpaper's: `ChatMessageBubbleBackdrop.solidFill`.
private final class SolidBubbleBackgroundNode: ASDisplayNode, WallpaperBubbleBackgroundNode {
    var implicitContentUpdate: Bool = true

    init(color: UIColor) {
        super.init()

        self.isLayerBacked = true
        self.backgroundColor = color
    }

    func reloadBindings() {
    }
}

public final class ChatMessageBubbleBackdrop: ASDisplayNode {
    public private(set) var backgroundContent: WallpaperBubbleBackgroundNode?

    /// One colour the bubble is painted in instead of the wallpaper's bubble background (its gradient, the wallpaper
    /// behind a translucent fill): the content's `ChatMessageBubbleContentProperties.bubbleFill`, sdk-v1 §5.1's rule
    /// for a message widget in a gradient bubble. Applied by the next `setType`; nil, the wallpaper's.
    public var solidFill: UIColor?
    
    private var currentType: ChatMessageBackgroundType?
    private var currentMaskMode: Bool?
    /// The wallpaper's `hasBubbleBackground` answer `backgroundContent` was built for.
    private var contentDrawsBubble: Bool?
    /// The `solidFill` `backgroundContent` was built for.
    private var contentSolidFill: UIColor?
    private var contentAestheticKey: String = ""
    private var theme: ChatPresentationThemeData?
    private var essentialGraphics: PrincipalThemeEssentialGraphics?
    private weak var backgroundNode: WallpaperBackgroundNode?
    
    // Not a bare `UIImageView` any more: when the bubble is torn this view also carries the
    // `luminanceToAlpha` filter and the black bands. See `BubbleBackdropMaskView`.
    //
    // Still public — `ChatMessageInstantVideoBubbleContentNode` sets `overrideMask` and adds its
    // own round `BubbleMaskLayer` as a sublayer here. That keeps working: the extra layer lands
    // above the (now empty) shape image, and an instant-video bubble never carries unsupported
    // content, so it is never torn and never filtered.
    public var maskView: BubbleBackdropMaskView?
    private var fixedMaskMode: Bool?
    private var tearBands: [BubbleTearBand] = []

    
    public var overrideMask: Bool = false {
        didSet {
            self.maskView?.image = nil
        }
    }
    
    public var hasImage: Bool {
        return self.backgroundContent != nil
    }
    
    public override var frame: CGRect {
        didSet {
            if let maskView = self.maskView {
                let maskFrame = self.bounds.insetBy(dx: -maskInset, dy: -maskInset)
                if maskView.frame != maskFrame {
                    maskView.frame = maskFrame
                }
            }
            if let backgroundContent = self.backgroundContent {
                backgroundContent.frame = self.bounds
            }
        }
    }
    
    public override init() {
        super.init()
        
        self.clipsToBounds = true
    }
    
    public func setMaskMode(_ maskMode: Bool) {
        if let currentType = self.currentType, let theme = self.theme, let essentialGraphics = self.essentialGraphics, let backgroundNode = self.backgroundNode {
            self.setType(type: currentType, theme: theme, essentialGraphics: essentialGraphics, maskMode: maskMode, backgroundNode: backgroundNode)
        }
    }

    /// Cuts full-width bands out of the wallpaper backdrop. Bands are in this node's own
    /// coordinate space and must already have been through `resolveBubbleTearBands`.
    public func setTearBands(_ bands: [BubbleTearBand], animation: ListViewItemUpdateAnimation) {
        self.tearBands = bands
        self.updateTearBands(animation: animation)
    }

    private func updateTearBands(animation: ListViewItemUpdateAnimation) {
        guard let maskView = self.maskView else {
            return
        }
        // The mask sits at `bounds.insetBy(-maskInset, -maskInset)`, so its origin is a constant
        // (-1, -1) offset from the node's own space regardless of size.
        let maskOrigin = maskView.frame.origin
        maskView.update(
            bands: self.tearBands.map { $0.offsetBy(dx: -maskOrigin.x, dy: -maskOrigin.y) },
            tailInsets: BubbleTearTailInsets(type: self.currentType ?? .none),
            animation: animation
        )
    }
        
    public func setType(type: ChatMessageBackgroundType, theme: ChatPresentationThemeData, essentialGraphics: PrincipalThemeEssentialGraphics, maskMode inputMaskMode: Bool, backgroundNode: WallpaperBackgroundNode?) {
        let mtParams = (self.solidFill == nil) ? mtPerceptualBackdropParams(for: type) : nil
        let maskMode = self.fixedMaskMode ?? (mtParams != nil ? true : inputMaskMode)

        var typeUpdated = false
        if self.currentType != type || self.theme != theme || self.currentMaskMode != maskMode || self.essentialGraphics !== essentialGraphics || self.backgroundNode !== backgroundNode {
            typeUpdated = self.currentType != type || self.theme != theme || self.currentMaskMode != maskMode || self.backgroundNode !== backgroundNode

            self.currentType = type
            self.theme = theme
            self.essentialGraphics = essentialGraphics
            self.backgroundNode = backgroundNode
            
            if maskMode != self.currentMaskMode {
                self.currentMaskMode = maskMode
                
                if maskMode {
                    let maskView: BubbleBackdropMaskView
                    if let current = self.maskView {
                        maskView = current
                    } else {
                        maskView = BubbleBackdropMaskView()
                        maskView.frame = self.bounds.insetBy(dx: -maskInset, dy: -maskInset)
                        self.maskView = maskView
                        self.view.mask = maskView
                    }
                } else {
                    if let _ = self.maskView {
                        self.view.mask = nil
                        self.maskView = nil
                    }
                }
            }

            if let backgroundContent = self.backgroundContent {
                backgroundContent.frame = self.bounds
            }

            if let maskView = self.maskView {
                maskView.image = self.overrideMask ? nil : bubbleMaskForType(type, graphics: essentialGraphics)
            }
            // MEDIATOK: bubble fill opacity of the bubble editor (appearance snapshot)
            self.backgroundContent?.alpha = CGFloat(MTAppearanceSnapshot.current.bubbles?.backgroundAlpha ?? 1.0)

            // A mask created or re-imaged just now has no bands yet.
            self.updateTearBands(animation: .None)
        }

        // Outside the block above on purpose: see `updateContent`.
        self.updateContent(type: type, backgroundNode: backgroundNode, typeUpdated: typeUpdated)
    }

    /// Runs on every pass, not only when the type changes, because `ChatMessageBackground.setType`
    /// re-asks `hasBubbleBackground` on every pass and drops its own image when the wallpaper says
    /// yes. If the answer flips after a bubble's first layout and only one of the two follows it,
    /// neither draws: the bubble's contents sit on the bare wallpaper.
    ///
    /// Internal for the tests; everything else goes through `setType`.
    func updateContent(type: ChatMessageBackgroundType, backgroundNode: WallpaperBackgroundNode?, typeUpdated: Bool) {
        let drawsBubble: Bool
        switch type {
        case .none:
            drawsBubble = false
        case .incoming:
            drawsBubble = backgroundNode?.hasBubbleBackground(for: .incoming) ?? false
        case .outgoing:
            drawsBubble = backgroundNode?.hasBubbleBackground(for: .outgoing) ?? false
        }
        let solidFill = self.solidFill
        let mtParams = (solidFill == nil) ? mtPerceptualBackdropParams(for: type) : nil
        let isDark = self.theme?.theme.overallDarkAppearance ?? true
        let aestheticKey: String
        if let mtParams {
            aestheticKey = "\(mtParams.styleId)#\(mtParams.mode.rawValue)#\(mtParams.incoming ? 1 : 0)#\(isDark ? 1 : 0)#\(MTAppearanceSnapshot.current.customAestheticsRevision)"
        } else {
            aestheticKey = ""
        }
        if !typeUpdated && self.contentDrawsBubble == drawsBubble && self.contentSolidFill == solidFill && self.contentAestheticKey == aestheticKey {
            return
        }
        self.contentDrawsBubble = drawsBubble
        self.contentSolidFill = solidFill
        self.contentAestheticKey = aestheticKey

        if let backgroundContent = self.backgroundContent {
            self.backgroundContent = nil
            backgroundContent.removeFromSupernode()
        }

        if let solidFill, type != .none {
            // In mask mode the bubble's mask shapes it, and `ChatMessageBackground` draws no image over it when the
            // wallpaper draws the bubble (a gradient fill's images are knocked out anyway); without mask mode (a plain
            // colour wallpaper) the knocked-out image frames it, as it frames the gradient.
            let backgroundContent = SolidBubbleBackgroundNode(color: solidFill)
            backgroundContent.frame = self.bounds
            self.backgroundContent = backgroundContent
            self.insertSubnode(backgroundContent, at: 0)
            return
        }

        if let mtParams,
           let texture = MTChatAestheticsCore.bubbleTextureCGImage(
               styleId: mtParams.styleId,
               mode: mtParams.mode,
               incoming: mtParams.incoming,
               isDarkTheme: isDark
           ) {
            let portal: PortalView? = (mtParams.mode == .glass) ? backgroundNode?.makeFreeBackground() : nil
            let backgroundContent = MTPerceptualBubbleBackdropNode(texture: texture, portalView: portal)
            backgroundContent.frame = self.bounds
            backgroundContent.alpha = CGFloat(MTAppearanceSnapshot.current.bubbles?.backgroundAlpha ?? 1.0)
            self.backgroundContent = backgroundContent
            self.insertSubnode(backgroundContent, at: 0)
            return
        }

        switch type {
        case .none:
            break
        case .incoming:
            if let backgroundContent = backgroundNode?.makeBubbleBackground(for: .incoming) {
                backgroundContent.frame = self.bounds
                self.backgroundContent = backgroundContent
                self.insertSubnode(backgroundContent, at: 0)
            }
        case .outgoing:
            if let backgroundContent = backgroundNode?.makeBubbleBackground(for: .outgoing) {
                backgroundContent.frame = self.bounds
                self.backgroundContent = backgroundContent
                self.insertSubnode(backgroundContent, at: 0)
            }
        }
    }
        
    
    public func updateFrame(_ value: CGRect, animator: ControlledTransitionAnimator, completion: @escaping () -> Void = {}) {
        if let maskView = self.maskView {
            maskView.updateFrame(CGRect(origin: CGPoint(x: 0.0, y: 0.0), size: CGSize(width: value.size.width, height: value.size.height)).insetBy(dx: -maskInset, dy: -maskInset), animator: animator)
        }
        if let backgroundContent = self.backgroundContent {
            animator.updateFrame(layer: backgroundContent.layer, frame: CGRect(origin: CGPoint(x: 0.0, y: 0.0), size: value.size), completion: nil)
            if let perceptual = backgroundContent as? MTPerceptualBubbleBackdropNode {
                perceptual.updateChildFrames(size: value.size, animator: animator)
            }
        }
        animator.updateFrame(layer: self.layer, frame: value, completion: { _ in
            completion()
        })
    }
    
    public func updateFrame(_ value: CGRect, transition: ContainedViewLayoutTransition, completion: @escaping () -> Void = {}) {
        if let maskView = self.maskView {
            maskView.updateFrame(CGRect(origin: CGPoint(x: 0.0, y: 0.0), size: CGSize(width: value.size.width, height: value.size.height)).insetBy(dx: -maskInset, dy: -maskInset), transition: transition)
        }
        if let backgroundContent = self.backgroundContent {
            transition.updateFrame(layer: backgroundContent.layer, frame: CGRect(origin: CGPoint(x: 0.0, y: 0.0), size: value.size))
            if let perceptual = backgroundContent as? MTPerceptualBubbleBackdropNode {
                perceptual.updateChildFrames(size: value.size, transition: transition)
            }
        }
        transition.updateFrame(node: self, frame: value, completion: { _ in
            completion()
        })
    }

    public func updateFrame(_ value: CGRect, transition: CombinedTransition, completion: @escaping () -> Void = {}) {
        if let maskView = self.maskView {
            maskView.updateFrame(CGRect(origin: CGPoint(x: 0.0, y: 0.0), size: CGSize(width: value.size.width, height: value.size.height)).insetBy(dx: -maskInset, dy: -maskInset), transition: transition)
        }
        if let backgroundContent = self.backgroundContent {
            transition.updateFrame(layer: backgroundContent.layer, frame: CGRect(origin: CGPoint(x: 0.0, y: 0.0), size: CGSize(width: value.size.width, height: value.size.height)))
        }
        transition.updateFrame(layer: self.layer, frame: value, completion: { _ in
            completion()
        })
    }

    public func animateFrom(sourceView: UIView, transition: CombinedTransition) {
        if transition.isAnimated {
            let previousFrame = self.frame
            self.updateFrame(CGRect(origin: CGPoint(x: previousFrame.minX, y: sourceView.frame.minY), size: sourceView.frame.size), transition: .immediate)
            self.updateFrame(previousFrame, transition: transition)

            self.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.1)
        }
    }
}
