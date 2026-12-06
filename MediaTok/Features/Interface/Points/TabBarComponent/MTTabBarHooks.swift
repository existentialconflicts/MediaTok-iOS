// Compiled into TabBarComponent (filegroup //MediaTok/Features/Interface:TabBarComponentPointSources),
// used by TabBarComponent and TabBarUI. Owner: MediaTok (tab bar organizer, labels, wide bar, height).
// One style snapshot per layout of the bar; no reads per item.

import Foundation
import UIKit
import MTCore

/// How the main tab bar looks. `.upstream` = Telegram's bar.
public struct MTTabBarStyle: Equatable {
    public var hidesTitles: Bool
    /// No 500 pt cap and narrow side insets.
    public var isWide: Bool
    /// The narrow bar of legacy / the legacy MediaTok («Широкая панель» off): as wide as its tabs
    /// need — fewer tabs, a narrower bar — instead of Telegram's stretching over the whole width
    /// (`mtTabBarAvailableWidth`). Off for Telegram's own bars (`.upstream`).
    public var fitsItems: Bool
    /// The bar is taken off the screen (the app's own hide requests still work on top).
    public var hidesBar: Bool
    /// Extra height of the items, pt.
    public var heightOffset: CGFloat
    /// Lift of the bar above the bottom edge, pt.
    public var bottomOffset: CGFloat
    /// Changes whenever own labels change, so cached layouts of the bar refresh.
    public var titlesRevision: Int

    public init(hidesTitles: Bool, isWide: Bool, fitsItems: Bool, hidesBar: Bool, heightOffset: CGFloat, bottomOffset: CGFloat, titlesRevision: Int) {
        self.hidesTitles = hidesTitles
        self.isWide = isWide
        self.fitsItems = fitsItems
        self.hidesBar = hidesBar
        self.heightOffset = heightOffset
        self.bottomOffset = bottomOffset
        self.titlesRevision = titlesRevision
    }

    public static let upstream = MTTabBarStyle(hidesTitles: false, isWide: false, fitsItems: false, hidesBar: false, heightOffset: 0.0, bottomOffset: 0.0, titlesRevision: 0)

    /// Height of a tab before `heightOffset`: Telegram's 56 pt, or 40 pt without labels — the compact
    /// bar of legacy / the legacy MediaTok (`showTabNames` off), 48 pt with its glass inset.
    public var baseItemHeight: CGFloat {
        return self.hidesTitles ? 40.0 : 56.0
    }
}

/// The width the bar lays its tabs out in. A narrow bar (`fitsItems`) is legacy: four tabs
/// keep the width, three get 80 % of it, two 67 %, one 57 %; without the search button it is also
/// that button's width narrower. In the iOS 27 system layout (`isSystemLayout`), `tabBarSystemItemsLayout`
/// already sizes 1–3 tabs to fit their content and expands 4+ tabs across the full bar width.
/// The open search field always gets the whole width.
public func mtTabBarAvailableWidth(_ width: CGFloat, style: MTTabBarStyle, itemCount: Int, hasSearch: Bool, isSearchActive: Bool, searchButtonWidth: CGFloat, isSystemLayout: Bool = false) -> CGFloat {
    if !style.fitsItems || isSearchActive || isSystemLayout {
        return width
    }
    let reducer: CGFloat
    switch itemCount {
    case 1:
        reducer = 1.75
    case 2:
        reducer = 1.5
    case 3:
        reducer = 1.25
    default:
        reducer = 1.0
    }
    var result = floor(width / reducer)
    if !hasSearch {
        result -= searchButtonWidth
    }
    return max(0.0, result)
}

public enum MTTabBarHooks {
    /// Provider of the style (first registered wins). Main thread, once per layout of the bar.
    public static let style = MTHookPoint<() -> MTTabBarStyle>("tabBar.style")

    /// Policy: an own label for a tab's item (nil = the controller's title). Main thread.
    public static let itemTitle = MTHookPoint<(UITabBarItem) -> String?>("tabBar.itemTitle")
}

/// The current style of the bar.
public func mtTabBarStyle() -> MTTabBarStyle {
    if MTTabBarHooks.style.isEmpty {
        return .upstream
    }
    return MTTabBarHooks.style.handlers[0]()
}

/// The label of a tab's item: an own label or Telegram's.
public func mtTabBarItemTitle(_ item: UITabBarItem) -> String? {
    if MTTabBarHooks.itemTitle.isEmpty {
        return item.title
    }
    for handler in MTTabBarHooks.itemTitle.handlers {
        if let value = handler(item) {
            return value
        }
    }
    return item.title
}
