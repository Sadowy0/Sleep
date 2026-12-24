import AppKit
import Foundation

/// Pure geometry and visibility rules for docking Sleep's compact badge
/// (lightning bolt for manual keep-awake, clock for Daily Schedule) as an
/// upper-right superscript clear of every macOS Focus mode icon.
enum FocusMenuBarBadgeStyle: Equatable, Sendable {
    case bolt
    case clock
}

enum FocusMenuBarDockLayout {
    enum MissingAnchorAction: Equatable, Sendable {
        case hideOverlay
        case restoreStandalone
    }

    static let badgePanelSize = CGSize(width: 10, height: 10)
    // Keep an unidentified symbol clear while staying slightly above its center.
    static let badgeOffsetFromFocusCenter = CGPoint(x: 15.0, y: 6.5)

    static func shouldShowBadge(for policy: SleepPolicy?) -> Bool {
        policy == .preventSystemSleep
    }

    static func badgeStyle(for policy: SleepPolicy?, scheduleEnabled: Bool) -> FocusMenuBarBadgeStyle? {
        if scheduleEnabled { return .clock }
        return shouldShowBadge(for: policy) ? .bolt : nil
    }

    /// Once docked to the system Focus icon, a missing AX slot means Focus was
    /// collapsed behind the menu-bar expander (`>>`), tucked under the notch,
    /// or hidden in fullscreen. Never pop a ghost standalone Sleep icon back
    /// onto the bar while the menu-bar host runs and AX trust holds.
    static func missingAnchorAction(
        hostRunning: Bool,
        accessibilityTrusted: Bool,
        hasEverDocked: Bool,
        missingAnchorTicks: Int,
        restoreAfterMissingTicks: Int
    ) -> MissingAnchorAction {
        if !hostRunning || !accessibilityTrusted { return .restoreStandalone }
        if hasEverDocked { return .hideOverlay }
        return missingAnchorTicks >= restoreAfterMissingTicks ? .restoreStandalone : .hideOverlay
    }

    static func appKitRect(fromAXRect axRect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: axRect.origin.x, y: primaryScreenHeight - axRect.maxY, width: axRect.width, height: axRect.height)
    }

    static func activeMenuBarRegion(
        focusSlotRect: CGRect,
        screenFrame: CGRect,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?
    ) -> CGRect {
        if let left = auxiliaryTopLeftArea, auxiliaryTopRightArea != nil, focusSlotRect.midX <= left.maxX {
            return left
        }
        return auxiliaryTopRightArea ?? screenFrame
    }

    static func isInsideNotch(
        focusSlotRect: CGRect,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?
    ) -> Bool {
        guard let left = auxiliaryTopLeftArea, let right = auxiliaryTopRightArea else { return false }
        return focusSlotRect.midX > left.maxX && focusSlotRect.midX < right.minX
    }

    /// Returns true only when the Focus slot sits visibly inside the active
    /// menu-bar band (never off-screen, below the menu bar, or in the notch).
    static func isSlotVisible(
        focusSlotRect: CGRect,
        axSlotRect: CGRect,
        screenFrame: CGRect,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?
    ) -> Bool {
        guard focusSlotRect.width > 4, focusSlotRect.height > 4, axSlotRect.minY >= -2 else { return false }
        guard screenFrame.contains(CGPoint(x: focusSlotRect.midX, y: focusSlotRect.midY)) else { return false }
        guard focusSlotRect.midY >= screenFrame.maxY - 48, focusSlotRect.maxY <= screenFrame.maxY + 6 else { return false }
        guard !isInsideNotch(
            focusSlotRect: focusSlotRect,
            auxiliaryTopLeftArea: auxiliaryTopLeftArea,
            auxiliaryTopRightArea: auxiliaryTopRightArea
        ) else { return false }
        let region = activeMenuBarRegion(
            focusSlotRect: focusSlotRect,
            screenFrame: screenFrame,
            auxiliaryTopLeftArea: auxiliaryTopLeftArea,
            auxiliaryTopRightArea: auxiliaryTopRightArea
        )
        return focusSlotRect.minX >= region.minX - 2 && focusSlotRect.maxX <= region.maxX + 2
    }

    static func isMenuBarVisible(
        on screenFrame: CGRect,
        menuBarAXRects: [CGRect]?,
        primaryScreenHeight: CGFloat
    ) -> Bool {
        guard let menuBarAXRects, primaryScreenHeight > 0 else { return true }
        let minWidth = min(screenFrame.width * 0.5, 200)
        return menuBarAXRects.contains { axRect in
            let rect = appKitRect(fromAXRect: axRect, primaryScreenHeight: primaryScreenHeight)
            return rect.width >= minWidth
                && rect.maxY >= screenFrame.maxY - 6
                && rect.minY < screenFrame.maxY - 2
                && rect.maxX > screenFrame.minX
                && rect.minX < screenFrame.maxX
        }
    }

    /// Places a compact `10×10` clickable superscript badge immediately to the
    /// top-right of the Focus icon slot so it never overlaps any Focus mode glyph
    /// while staying clear of the neighboring menu-bar item.
    static func badgePanelFrame(for focusSlotRect: CGRect, offset: CGPoint = badgeOffsetFromFocusCenter) -> CGRect {
        let centerX = focusSlotRect.midX + offset.x
        let centerY = focusSlotRect.midY + offset.y
        return CGRect(
            x: (centerX - badgePanelSize.width / 2).rounded(),
            y: (centerY - badgePanelSize.height / 2).rounded(),
            width: badgePanelSize.width,
            height: badgePanelSize.height
        )
    }

    /// Full menu-bar band scroll/swipe hit zone over the Focus icon and docked badge.
    static func scrollHitRect(for focusSlotRect: CGRect, offset: CGPoint = badgeOffsetFromFocusCenter) -> CGRect {
        focusSlotRect.insetBy(dx: -3, dy: -8).union(badgePanelFrame(for: focusSlotRect, offset: offset))
    }
}
