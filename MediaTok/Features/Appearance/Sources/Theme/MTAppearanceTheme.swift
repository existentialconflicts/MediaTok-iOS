import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import MTCore
import MTHooks
import MTAppearanceSettings

/// The appearance transformer of the theme chain (MTThemeHooks.presentationData): AMOLED, AMOLED
/// keyboard, hidden separators, bubble paint and corners — all as theme values (checkmark colors are
/// picked per state where the checks are drawn, see `derivedTheme`),
/// so the upstream theme caches (bubble images, checks, list resources) work unchanged and every
/// image is made once per value, never per layout. With the snapshot at its defaults the
/// PresentationData passes through untouched (upstream byte for byte).
public enum MTAppearanceTheme {
    static func register() {
        MTThemeHooks.presentationData.register({ presentationData, _ in
            return MTAppearanceTheme.transform(presentationData)
        }, order: 100)

        MTThemeHooks.bubbleShape.register({ shape in
            MTAppearanceTheme.transformBubbleShape(&shape)
        }, order: 100)

        MTChatScreenHooks.bubbleMaxWidth.register({ width, _, _ in
            guard let bubbles = MTAppearanceSnapshot.current.bubbles, bubbles.widthFraction < 1.0 else {
                return nil
            }
            return floor(width * CGFloat(bubbles.widthFraction))
        }, order: 100)

        // One theme rebuild per change of the snapshot (a slider writes once, on release). The first
        // value is the snapshot at launch: the first PresentationData already reflects it.
        var isFirst = true
        let _ = (MTAppearanceSnapshot.signal
        |> deliverOnMainQueue).start(next: { _ in
            if isFirst {
                isFirst = false
                return
            }
            MTThemeHooks.invalidate()
        })
    }

    // MARK: PresentationData

    private static let cache = MTDerivedThemeCache()

    static func transform(_ presentationData: PresentationData) -> PresentationData {
        let snapshot = MTAppearanceSnapshot.current
        if snapshot.isDefault && !MTAppearanceTheme.needsReadableBubbleFix(chat: presentationData.theme.chat) {
            return presentationData
        }
        let theme = MTAppearanceTheme.cache.theme(for: presentationData.theme, snapshot: snapshot)
        MTAppearanceTheme.sources.note(result: theme, source: presentationData.theme, corners: presentationData.chatBubbleCorners)
        return MTAppearanceTheme.presentationData(presentationData, theme: theme, chatBubbleCorners: MTAppearanceTheme.corners(presentationData.chatBubbleCorners, snapshot: snapshot))
    }

    /// Media corners and text insets of the bubble follow the editor's larger radius; the
    /// per-direction shapes come from `transformBubbleShape`.
    private static func corners(_ corners: PresentationChatBubbleCorners, snapshot: MTAppearanceSnapshot) -> PresentationChatBubbleCorners {
        var result = corners
        if let bubbles = snapshot.bubbles {
            let mainRadius = CGFloat(max(bubbles.incomingRadius, bubbles.outgoingRadius))
            result.mainRadius = mainRadius
            result.auxiliaryRadius = min(result.auxiliaryRadius, mainRadius)
        }
        return result
    }

    private static func presentationData(_ presentationData: PresentationData, theme: PresentationTheme, chatBubbleCorners: PresentationChatBubbleCorners) -> PresentationData {
        return PresentationData(strings: presentationData.strings, theme: theme, autoNightModeTriggered: presentationData.autoNightModeTriggered, chatWallpaper: presentationData.chatWallpaper, chatFontSize: presentationData.chatFontSize, chatBubbleCorners: chatBubbleCorners, listsFontSize: presentationData.listsFontSize, dateTimeFormat: presentationData.dateTimeFormat, nameDisplayOrder: presentationData.nameDisplayOrder, nameSortOrder: presentationData.nameSortOrder, reduceMotion: presentationData.reduceMotion, largeEmoji: presentationData.largeEmoji)
    }

    // MARK: Live preview

    /// Themes made for the menu's preview while a slider is dragged; kept apart from `cache`, so
    /// dragging never pushes the app's own theme out of it.
    private static let previewCache = MTDerivedThemeCache()
    private static let sources = MTDerivedThemeSources()

    /// Propagates the original upstream source theme/corners when a downstream `MTThemeHooks.presentationData`
    /// transformer builds a new `PresentationTheme` with a modified `chat` instance.
    public static func propagateDerivedSource(result: PresentationTheme, from inputTheme: PresentationTheme, corners: PresentationChatBubbleCorners) {
        let base = MTAppearanceTheme.sources.source(of: inputTheme)
        MTAppearanceTheme.sources.note(
            result: result,
            source: base?.theme ?? inputTheme,
            corners: base?.corners ?? corners
        )
    }

    /// The PresentationData of the menu's live preview: the app's theme as the appearance settings
    /// make it with the dragged values. Call inside `MTAppearanceSnapshot.withPreview(_:_:)` (the
    /// preview's `draftScope`): the snapshot read here and by the bubble shapes drawn for the new
    /// theme is the draft. The menu's own PresentationData already went through this transformer,
    /// so it starts again from the theme the transformer was given (found by the theme's `chat`
    /// object, which the later transformers of the chain pass through unchanged).
    static func previewPresentationData(_ presentationData: PresentationData) -> PresentationData {
        var sourceTheme = presentationData.theme
        var sourceCorners = presentationData.chatBubbleCorners
        if let source = MTAppearanceTheme.sources.source(of: presentationData.theme) {
            sourceTheme = source.theme
            sourceCorners = source.corners
        }
        let snapshot = MTAppearanceSnapshot.current
        let theme = snapshot.isDefault ? sourceTheme : MTAppearanceTheme.previewCache.theme(for: sourceTheme, snapshot: snapshot)
        return MTAppearanceTheme.presentationData(presentationData, theme: theme, chatBubbleCorners: MTAppearanceTheme.corners(sourceCorners, snapshot: snapshot))
    }

    /// A new theme instance for a non-default snapshot: colors where the snapshot changes them,
    /// and in any case a new identity, so screens that only lay out differently (hidden time,
    /// wide posts…) re-lay out once.
    static func derivedTheme(_ source: PresentationTheme, snapshot: MTAppearanceSnapshot) -> PresentationTheme {
        var rootController = source.rootController
        var list = source.list
        var chatList = source.chatList
        var chat = source.chat
        var actionSheet = source.actionSheet
        var contextMenu = source.contextMenu
        var inAppNotification = source.inAppNotification

        if snapshot.amoled && source.overallDarkAppearance {
            let black = UIColor(rgb: 0x000000)
            let elevated = UIColor(rgb: 0x0e0e0e)
            let raised = UIColor(rgb: 0x141414)
            let pressed = UIColor(rgb: 0x1d1d1d)

            list = list.withUpdated(blocksBackgroundColor: black, modalBlocksBackgroundColor: black, plainBackgroundColor: black, modalPlainBackgroundColor: black, itemBlocksBackgroundColor: elevated, itemModalBlocksBackgroundColor: elevated, itemHighlightedBackgroundColor: pressed)
            chatList = chatList.withUpdated(backgroundColor: black, itemBackgroundColor: black, pinnedItemBackgroundColor: elevated, itemHighlightedBackgroundColor: pressed, pinnedItemHighlightedBackgroundColor: pressed, itemSelectedBackgroundColor: pressed)
            rootController = rootController.withUpdated(
                tabBar: rootController.tabBar.withUpdated(backgroundColor: black),
                navigationBar: rootController.navigationBar.withUpdated(blurredBackgroundColor: black.withAlphaComponent(0.9), opaqueBackgroundColor: black),
                navigationSearchBar: rootController.navigationSearchBar.withUpdated(backgroundColor: black, inputFillColor: raised)
            )
            chat = chat.withUpdated(inputPanel: chat.inputPanel.withUpdated(panelBackgroundColor: black, panelBackgroundColorNoWallpaper: black, inputBackgroundColor: raised))
            actionSheet = actionSheet.withUpdated(opaqueItemBackgroundColor: elevated, opaqueItemHighlightedBackgroundColor: pressed)
            contextMenu = contextMenu.withUpdated(backgroundColor: elevated, itemHighlightedBackgroundColor: pressed)
            inAppNotification = inAppNotification.withUpdated(fillColor: elevated)
        }

        if snapshot.amoledKeyboard {
            // Telegram's own inputs ask for the dark keyboard in any theme, as in legacy format; the
            // keyboard itself is painted black by MTAmoledKeyboard. The panels Telegram draws itself go
            // black in a dark theme only (a light theme's icons would vanish on black).
            rootController = rootController.withUpdated(keyboardColor: .dark)
            if source.overallDarkAppearance {
                let black = UIColor(rgb: 0x000000)
                chat = chat.withUpdated(
                    inputMediaPanel: chat.inputMediaPanel.withUpdated(stickersBackgroundColor: black, gifsBackgroundColor: black, backgroundColor: black),
                    inputButtonPanel: chat.inputButtonPanel.withUpdated(panelBackgroundColor: black)
                )
            }
        }

        if snapshot.hideSeparators {
            // An explicit list of every cell and bar hairline the theme owns. Alpha 0 keeps the
            // RGB, so code that derives another color from a separator still gets a sane value.
            func hidden(_ color: UIColor) -> UIColor {
                return color.withAlphaComponent(0.0)
            }
            list = list.withUpdated(itemBlocksSeparatorColor: hidden(list.itemBlocksSeparatorColor), itemPlainSeparatorColor: hidden(list.itemPlainSeparatorColor))
            chatList = chatList.withUpdated(itemSeparatorColor: hidden(chatList.itemSeparatorColor))
            rootController = rootController.withUpdated(
                tabBar: rootController.tabBar.withUpdated(separatorColor: hidden(rootController.tabBar.separatorColor)),
                navigationBar: rootController.navigationBar.withUpdated(separatorColor: hidden(rootController.navigationBar.separatorColor)),
                navigationSearchBar: rootController.navigationSearchBar.withUpdated(separatorColor: hidden(rootController.navigationSearchBar.separatorColor))
            )
            chat = chat.withUpdated(
                inputPanel: chat.inputPanel.withUpdated(panelSeparatorColor: hidden(chat.inputPanel.panelSeparatorColor)),
                inputMediaPanel: chat.inputMediaPanel.withUpdated(panelSeparatorColor: hidden(chat.inputMediaPanel.panelSeparatorColor)),
                inputButtonPanel: chat.inputButtonPanel.withUpdated(panelSeparatorColor: hidden(chat.inputButtonPanel.panelSeparatorColor))
            )
            actionSheet = actionSheet.withUpdated(opaqueItemSeparatorColor: hidden(actionSheet.opaqueItemSeparatorColor))
            contextMenu = contextMenu.withUpdated(itemSeparatorColor: hidden(contextMenu.itemSeparatorColor))
            let expanded = inAppNotification.expandedNotification
            inAppNotification = inAppNotification.withUpdated(expandedNotification: expanded.withUpdated(navigationBar: expanded.navigationBar.withUpdated(separatorColor: hidden(expanded.navigationBar.separatorColor))))
        }

        // Checkmark colors are not put into the theme: it has one color for read and delivered both,
        // so «delivered» drew in the read color. The bubble picks per state (`mtCustomCheckImages`,
        // ChatMessageDateAndStatusNode), the chat list too (`mtChatListCheckmarkColor`, ChatListItem);
        // an automatic color keeps the theme's own.

        if let bubbles = snapshot.bubbles, bubbles.outlineAlpha > 0.0 {
            let message = chat.message
            chat = chat.withUpdated(message: message.withUpdated(
                incoming: message.incoming.withUpdated(bubble: MTAppearanceTheme.outlined(message.incoming.bubble, color: message.incoming.primaryTextColor, alpha: bubbles.outlineAlpha)),
                outgoing: message.outgoing.withUpdated(bubble: MTAppearanceTheme.outlined(message.outgoing.bubble, color: message.outgoing.primaryTextColor, alpha: bubbles.outlineAlpha))
            ))
        }

        if snapshot.aestheticsStyle != "off" {
            chat = MTAppearanceTheme.applyAestheticStyle(
                chat: chat,
                styleId: snapshot.aestheticsStyle,
                mode: MTChatBubbleRenderMode.resolved(snapshot.aestheticsBubbleMode),
                isDark: source.overallDarkAppearance,
                preserveCustomOutline: (snapshot.bubbles?.outlineAlpha ?? 0.0) > 0.0
            )
        } else if snapshot.wallpaper4kActive || snapshot.wallpaperGradientSpec != "off" {
            chat = MTAppearanceTheme.applyGlassServicePills(chat: chat)
        }

        chat = MTAppearanceTheme.enforceReadableBubbleText(chat: chat)

        let result = PresentationTheme(name: source.name, index: source.index, referenceTheme: source.referenceTheme, overallDarkAppearance: source.overallDarkAppearance, intro: source.intro, passcode: source.passcode, rootController: rootController, list: list, chatList: chatList, chat: chat, actionSheet: actionSheet, contextMenu: contextMenu, inAppNotification: inAppNotification, chart: source.chart, preview: source.preview)
        result.starGift = source.starGift
        result.forceSync = source.forceSync
        return result
    }

    private static func uiColorRGB24(_ color: UIColor) -> UInt32 {
        var r: CGFloat = 0.0
        var g: CGFloat = 0.0
        var b: CGFloat = 0.0
        var a: CGFloat = 0.0
        if color.getRed(&r, green: &g, blue: &b, alpha: &a) {
            let ri = UInt32(min(255, max(0, Int((r * 255.0).rounded()))))
            let gi = UInt32(min(255, max(0, Int((g * 255.0).rounded()))))
            let bi = UInt32(min(255, max(0, Int((b * 255.0).rounded()))))
            return (ri << 16) | (gi << 8) | bi
        }
        var w: CGFloat = 0.0
        if color.getWhite(&w, alpha: &a) {
            let wi = UInt32(min(255, max(0, Int((w * 255.0).rounded()))))
            return (wi << 16) | (wi << 8) | wi
        }
        return 0x121317
    }

    private static func averageStopsLuminance(_ stops: [UIColor]) -> Double? {
        let opaque = stops.filter { $0.alpha >= 0.70 }
        guard !opaque.isEmpty else {
            return nil
        }
        var sum = 0.0
        for color in opaque {
            sum += MTChatAestheticsCore.perceptualLuminance(rgb: uiColorRGB24(color))
        }
        return sum / Double(opaque.count)
    }

    private static func bubbleNeedsContrastFix(_ bubble: PresentationThemePartedColors) -> Bool {
        let fgL = MTChatAestheticsCore.perceptualLuminance(rgb: uiColorRGB24(bubble.primaryTextColor))
        guard fgL > 0.50 else {
            return false
        }
        let candidates = [
            averageStopsLuminance(bubble.bubble.withWallpaper.fill),
            averageStopsLuminance(bubble.bubble.withoutWallpaper.fill)
        ].compactMap { $0 }
        for bgL in candidates where bgL > 0.50 {
            let ratio = (max(bgL, fgL) + 0.05) / (min(bgL, fgL) + 0.05)
            if ratio < 3.0 {
                return true
            }
        }
        return false
    }

    private static func needsReadableBubbleFix(chat: PresentationThemeChat) -> Bool {
        return bubbleNeedsContrastFix(chat.message.outgoing) || bubbleNeedsContrastFix(chat.message.incoming)
    }

    private static func fixLightBubbleText(_ part: PresentationThemePartedColors) -> PresentationThemePartedColors {
        let darkText = UIColor(rgb: 0x121317)
        let darkSecondary = UIColor(rgb: 0x45474D, alpha: 0.80)
        return part.withUpdated(
            primaryTextColor: darkText,
            secondaryTextColor: darkSecondary,
            linkTextColor: UIColor(rgb: 0x0A58CA),
            linkHighlightColor: UIColor(rgb: 0x0A58CA, alpha: 0.16),
            accentTextColor: darkText,
            accentControlColor: darkText,
            accentControlDisabledColor: darkSecondary,
            mediaActiveControlColor: darkText,
            mediaInactiveControlColor: darkText.withAlphaComponent(0.36),
            pendingActivityColor: darkSecondary,
            fileTitleColor: darkText,
            fileDescriptionColor: darkSecondary,
            fileDurationColor: darkSecondary,
            polls: part.polls.withUpdated(
                radioButton: darkSecondary,
                radioProgress: darkText,
                highlight: darkText.withAlphaComponent(0.10),
                separator: darkText.withAlphaComponent(0.15),
                bar: darkText,
                barIconForeground: .white
            )
        )
    }

    private static func enforceReadableBubbleText(chat: PresentationThemeChat) -> PresentationThemeChat {
        var outgoing = chat.message.outgoing
        var incoming = chat.message.incoming
        var checkColor: UIColor?
        var changed = false
        if bubbleNeedsContrastFix(outgoing) {
            outgoing = fixLightBubbleText(outgoing)
            checkColor = UIColor(rgb: 0x121317, alpha: 0.85)
            changed = true
        }
        if bubbleNeedsContrastFix(incoming) {
            incoming = fixLightBubbleText(incoming)
            changed = true
        }
        guard changed else {
            return chat
        }
        return chat.withUpdated(
            message: chat.message.withUpdated(
                incoming: incoming,
                outgoing: outgoing,
                outgoingCheckColor: checkColor
            )
        )
    }

    private static func outlined(_ bubble: PresentationThemeBubbleColor, color: UIColor, alpha: Double) -> PresentationThemeBubbleColor {
        let stroke = color.withAlphaComponent(CGFloat(alpha))
        return bubble.withUpdated(
            withWallpaper: bubble.withWallpaper.withUpdated(stroke: stroke),
            withoutWallpaper: bubble.withoutWallpaper.withUpdated(stroke: stroke)
        )
    }

    private static func applyGlassServicePills(chat: PresentationThemeChat) -> PresentationThemeChat {
        let pillFill = UIColor(rgb: 0x12141C, alpha: 0.50)
        let pillFloating = UIColor(rgb: 0x12141C, alpha: 0.62)
        let pillText = UIColor(rgb: 0xF8F9FC)
        let comp = chat.serviceMessage.components
        let updatedDefault = comp.withDefaultWallpaper.withUpdated(
            fill: pillFill,
            primaryText: pillText,
            dateFillStatic: pillFill,
            dateFillFloating: pillFloating
        )
        let updatedCustom = comp.withCustomWallpaper.withUpdated(
            fill: pillFill,
            primaryText: pillText,
            dateFillStatic: pillFill,
            dateFillFloating: pillFloating
        )
        return chat.withUpdated(
            serviceMessage: chat.serviceMessage.withUpdated(
                components: PresentationThemeServiceMessageColor(
                    withDefaultWallpaper: updatedDefault,
                    withCustomWallpaper: updatedCustom
                )
            )
        )
    }

    private static func applyAestheticStyle(
        chat: PresentationThemeChat,
        styleId: String,
        mode: MTChatBubbleRenderMode,
        isDark: Bool,
        preserveCustomOutline: Bool
    ) -> PresentationThemeChat {
        let spec = MTChatAestheticsCore.style(for: styleId)
        guard spec.id != "off" else {
            return chat
        }

        let accent = UIColor(rgb: spec.accentRGB)
        let midOutgoingRGB = MTChatAestheticsCore.perceptualMidpointRGB(for: spec.id)
        let midOutgoing = UIColor(rgb: midOutgoingRGB)
        let resolvedOutTextRGB = MTChatAestheticsCore.readableTextRGB(over: midOutgoingRGB, preferred: spec.outgoingTextRGB)
        let outText = UIColor(rgb: resolvedOutTextRGB)
        let outSecondary = outText.withAlphaComponent(CGFloat(spec.outgoingSecondaryAlpha))

        let outFillColor: UIColor = (mode == .glass) ? midOutgoing.withAlphaComponent(CGFloat(spec.glassAlpha)) : midOutgoing
        let outHighlight: UIColor = midOutgoing.withAlphaComponent(0.82)
        let outDefaultStroke: UIColor = (mode == .glass)
            ? UIColor(white: 1.0, alpha: 0.24)
            : UIColor(white: 1.0, alpha: 0.12)

        let msg = chat.message
        let outWithWp = msg.outgoing.bubble.withWallpaper
        let outNoWp = msg.outgoing.bubble.withoutWallpaper
        let updatedOutgoingBubble = PresentationThemeBubbleColor(
            withWallpaper: outWithWp.withUpdated(
                fill: [outFillColor],
                highlightedFill: outHighlight,
                stroke: preserveCustomOutline ? outWithWp.stroke : outDefaultStroke,
                reactionInactiveBackground: UIColor(white: 1.0, alpha: 0.16),
                reactionInactiveForeground: outText,
                reactionActiveBackground: outText,
                reactionActiveForeground: midOutgoing
            ),
            withoutWallpaper: outNoWp.withUpdated(
                fill: [outFillColor],
                highlightedFill: outHighlight,
                stroke: preserveCustomOutline ? outNoWp.stroke : outDefaultStroke,
                reactionInactiveBackground: UIColor(white: 1.0, alpha: 0.16),
                reactionInactiveForeground: outText,
                reactionActiveBackground: outText,
                reactionActiveForeground: midOutgoing
            )
        )

        let updatedOutgoing = msg.outgoing.withUpdated(
            bubble: updatedOutgoingBubble,
            primaryTextColor: outText,
            secondaryTextColor: outSecondary,
            linkTextColor: outText,
            linkHighlightColor: outText.withAlphaComponent(0.18),
            accentTextColor: outText,
            accentControlColor: outText,
            accentControlDisabledColor: outSecondary,
            mediaActiveControlColor: outText,
            mediaInactiveControlColor: outText.withAlphaComponent(0.38),
            pendingActivityColor: outSecondary,
            fileTitleColor: outText,
            fileDescriptionColor: outSecondary,
            fileDurationColor: outSecondary,
            polls: msg.outgoing.polls.withUpdated(
                radioButton: outSecondary,
                radioProgress: outText,
                highlight: outText.withAlphaComponent(0.12),
                separator: outText.withAlphaComponent(0.16),
                bar: outText,
                barIconForeground: midOutgoing
            )
        )

        let inFillColor: UIColor
        let inHighlight: UIColor
        let inDefaultStroke: UIColor
        let inPrimaryText: UIColor
        let inSecondaryText: UIColor

        if mode == .glass {
            inFillColor = UIColor(rgb: 0x161821, alpha: 0.66)
            inHighlight = UIColor(rgb: 0x242836, alpha: 0.80)
            inDefaultStroke = UIColor(white: 1.0, alpha: 0.18)
            inPrimaryText = UIColor(rgb: 0xF8F9FC)
            inSecondaryText = UIColor(rgb: 0xF8F9FC, alpha: 0.66)
        } else if isDark {
            inFillColor = UIColor(rgb: spec.incomingDarkRGB, alpha: 0.95)
            inHighlight = UIColor(rgb: spec.incomingDarkRGB).withMultipliedBrightnessBy(1.22)
            inDefaultStroke = UIColor(white: 1.0, alpha: 0.08)
            inPrimaryText = UIColor(rgb: 0xF5F7FA)
            inSecondaryText = UIColor(rgb: 0xF5F7FA, alpha: 0.56)
        } else {
            inFillColor = UIColor(rgb: spec.incomingLightRGB, alpha: 0.96)
            inHighlight = UIColor(rgb: 0xE5E8F0)
            inDefaultStroke = UIColor(rgb: 0x000000, alpha: 0.06)
            inPrimaryText = UIColor(rgb: 0x121317)
            inSecondaryText = UIColor(rgb: 0x45474D, alpha: 0.76)
        }

        let inWithWp = msg.incoming.bubble.withWallpaper
        let inNoWp = msg.incoming.bubble.withoutWallpaper
        let inInactiveReactionBg = (mode == .glass || isDark)
            ? UIColor(white: 1.0, alpha: 0.10)
            : accent.withAlphaComponent(0.10)
        let inInactiveReactionFg = (mode == .glass || isDark)
            ? UIColor(rgb: 0xF5F7FA)
            : accent

        let updatedIncomingBubble = PresentationThemeBubbleColor(
            withWallpaper: inWithWp.withUpdated(
                fill: [inFillColor],
                highlightedFill: inHighlight,
                stroke: preserveCustomOutline ? inWithWp.stroke : inDefaultStroke,
                reactionInactiveBackground: inInactiveReactionBg,
                reactionInactiveForeground: inInactiveReactionFg,
                reactionActiveBackground: accent,
                reactionActiveForeground: .white
            ),
            withoutWallpaper: inNoWp.withUpdated(
                fill: [inFillColor],
                highlightedFill: inHighlight,
                stroke: preserveCustomOutline ? inNoWp.stroke : inDefaultStroke,
                reactionInactiveBackground: inInactiveReactionBg,
                reactionInactiveForeground: inInactiveReactionFg,
                reactionActiveBackground: accent,
                reactionActiveForeground: .white
            )
        )

        let updatedIncoming = msg.incoming.withUpdated(
            bubble: updatedIncomingBubble,
            primaryTextColor: inPrimaryText,
            secondaryTextColor: inSecondaryText,
            linkTextColor: accent,
            linkHighlightColor: accent.withAlphaComponent(0.16),
            accentTextColor: accent,
            accentControlColor: accent,
            accentControlDisabledColor: inSecondaryText,
            mediaActiveControlColor: accent,
            mediaInactiveControlColor: accent.withAlphaComponent(0.32),
            pendingActivityColor: inSecondaryText,
            fileTitleColor: inPrimaryText,
            fileDescriptionColor: inSecondaryText,
            fileDurationColor: inSecondaryText,
            polls: msg.incoming.polls.withUpdated(
                radioButton: inSecondaryText,
                radioProgress: accent,
                highlight: accent.withAlphaComponent(0.12),
                separator: inSecondaryText.withAlphaComponent(0.22),
                bar: accent,
                barIconForeground: .white
            )
        )

        let updatedMessage = msg.withUpdated(
            incoming: updatedIncoming,
            outgoing: updatedOutgoing,
            outgoingCheckColor: outText.withAlphaComponent(0.95),
            selectionControlColors: msg.selectionControlColors.withUpdated(fillColor: accent, foregroundColor: .white)
        )

        let updatedInputPanel = chat.inputPanel.withUpdated(
            panelControlAccentColor: accent,
            actionControlFillColor: accent,
            actionControlForegroundColor: .white,
            mediaRecordingDotColor: accent,
            mediaRecordingControl: chat.inputPanel.mediaRecordingControl.withUpdated(
                buttonColor: accent,
                micLevelColor: accent.withAlphaComponent(0.24),
                activeIconColor: .white
            )
        )

        let withPills = MTAppearanceTheme.applyGlassServicePills(chat: chat)
        return withPills.withUpdated(
            animateMessageColors: false,
            message: updatedMessage,
            inputPanel: updatedInputPanel
        )
    }

    // MARK: Bubble shape

    /// Per-direction radii of the bubble editor and tail-less bubbles. Bubble images are cached per
    /// theme, and a change of the snapshot makes a new theme, so this runs once per image.
    static func transformBubbleShape(_ shape: inout MTBubbleShape) {
        let snapshot = MTAppearanceSnapshot.current
        if let bubbles = snapshot.bubbles {
            let radius = CGFloat(shape.incoming ? bubbles.incomingRadius : bubbles.outgoingRadius)
            if shape.maxCornerRadius > 0.0 {
                shape.minCornerRadius = min(radius, shape.minCornerRadius * radius / shape.maxCornerRadius)
            } else {
                shape.minCornerRadius = radius
            }
            shape.maxCornerRadius = radius
        }
        if snapshot.hideTails {
            // The corners stay as the neighbours make them (the last bubble of a group keeps its
            // small corner on the merged side); only the tail goes.
            shape.drawsTail = false
        }
    }
}

/// What the transformer was given for each theme it made (the theme and the bubble corners), keyed
/// by the made theme's `chat` object: later transformers of the chain (the chat list style) make new
/// theme objects but pass `chat` through. Everything is held weakly; a few entries at most.
private final class MTDerivedThemeSources {
    private final class Entry {
        weak var resultChat: PresentationThemeChat?
        weak var source: PresentationTheme?
        let corners: PresentationChatBubbleCorners

        init(resultChat: PresentationThemeChat, source: PresentationTheme, corners: PresentationChatBubbleCorners) {
            self.resultChat = resultChat
            self.source = source
            self.corners = corners
        }
    }

    private let lock = NSLock()
    private var entries: [Entry] = []

    func note(result: PresentationTheme, source: PresentationTheme, corners: PresentationChatBubbleCorners) {
        if result === source {
            return
        }
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        if self.entries.contains(where: { $0.resultChat === result.chat && $0.source === source && $0.corners == corners }) {
            return
        }
        self.entries.removeAll(where: { $0.resultChat == nil || $0.source == nil || $0.resultChat === result.chat })
        if self.entries.count >= 8 {
            self.entries.removeFirst()
        }
        self.entries.append(Entry(resultChat: result.chat, source: source, corners: corners))
    }

    func source(of theme: PresentationTheme) -> (theme: PresentationTheme, corners: PresentationChatBubbleCorners)? {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        for entry in self.entries.reversed() {
            if entry.resultChat === theme.chat, let source = entry.source {
                return (source, entry.corners)
            }
        }
        return nil
    }
}

/// Derived themes keyed by (source theme, snapshot). The source is held weakly: a new upstream theme
/// object never matches a dead one's identifier by accident.
private final class MTDerivedThemeCache {
    private final class Entry {
        weak var source: PresentationTheme?
        let snapshot: MTAppearanceSnapshot
        let result: PresentationTheme

        init(source: PresentationTheme, snapshot: MTAppearanceSnapshot, result: PresentationTheme) {
            self.source = source
            self.snapshot = snapshot
            self.result = result
        }
    }

    private let lock = NSLock()
    private var entries: [Entry] = []

    func theme(for source: PresentationTheme, snapshot: MTAppearanceSnapshot) -> PresentationTheme {
        self.lock.lock()
        if let entry = self.entries.first(where: { $0.source === source && $0.snapshot == snapshot }) {
            let result = entry.result
            self.lock.unlock()
            return result
        }
        self.lock.unlock()

        let result = MTAppearanceTheme.derivedTheme(source, snapshot: snapshot)

        self.lock.lock()
        self.entries.removeAll(where: { $0.source == nil })
        if self.entries.count >= 6 {
            self.entries.removeFirst()
        }
        self.entries.append(Entry(source: source, snapshot: snapshot, result: result))
        self.lock.unlock()
        return result
    }
}
