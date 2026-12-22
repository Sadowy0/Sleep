import CoreGraphics
import Foundation

/// Pure geometry and visibility rules for docking Sleep's small sun badge
/// into the top-right hollow of the macOS system Focus crescent moon.
enum FocusMenuBarDockLayout {
    enum MissingAnchorAction: Equatable, Sendable {
        case hideOverlay
        case restoreStandalone
    }

    static let badgePanelSize = CGSize(width: 12, height: 12)
    static let badgeOffsetFromFocusCenter = CGPoint(x: 5.5, y: 4.7)

    static func shouldShowBadge(for policy: SleepPolicy?) -> Bool {
        policy == .preventSystemSleep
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
        if !hostRunning || !accessibilityTrusted {
            return .restoreStandalone
        }
        if hasEverDocked {
            return .hideOverlay
        }
        return missingAnchorTicks >= restoreAfterMissingTicks ? .restoreStandalone : .hideOverlay
    }

    static func appKitRect(fromAXRect axRect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: axRect.origin.x,
            y: primaryScreenHeight - axRect.maxY,
            width: axRect.width,
            height: axRect.height
        )
    }

    static func activeMenuBarRegion(
        focusSlotRect: CGRect,
        screenFrame: CGRect,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?
    ) -> CGRect {
        if let left = auxiliaryTopLeftArea,
           auxiliaryTopRightArea != nil,
           focusSlotRect.midX <= left.maxX {
            return left
        }
        if let right = auxiliaryTopRightArea {
            return right
        }
        return screenFrame
    }

    static func isInsideNotch(
        focusSlotRect: CGRect,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?
    ) -> Bool {
        guard let left = auxiliaryTopLeftArea, let right = auxiliaryTopRightArea else {
            return false
        }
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
        guard focusSlotRect.width > 4,
              focusSlotRect.height > 4,
              axSlotRect.minY >= -2 else {
            return false
        }
        let center = CGPoint(x: focusSlotRect.midX, y: focusSlotRect.midY)
        guard screenFrame.contains(center) else { return false }
        guard focusSlotRect.midY >= screenFrame.maxY - 48,
              focusSlotRect.maxY <= screenFrame.maxY + 6 else {
            return false
        }
        guard !isInsideNotch(
            focusSlotRect: focusSlotRect,
            auxiliaryTopLeftArea: auxiliaryTopLeftArea,
            auxiliaryTopRightArea: auxiliaryTopRightArea
        ) else {
            return false
        }
        let region = activeMenuBarRegion(
            focusSlotRect: focusSlotRect,
            screenFrame: screenFrame,
            auxiliaryTopLeftArea: auxiliaryTopLeftArea,
            auxiliaryTopRightArea: auxiliaryTopRightArea
        )
        return focusSlotRect.minX >= region.minX - 2
            && focusSlotRect.maxX <= region.maxX + 2
    }

    /// Places a compact `12×12` clickable badge inside the top-right corner
    /// of the Focus icon slot, keeping the lower-left crescent clickable.
    static func badgePanelFrame(for focusSlotRect: CGRect) -> CGRect {
        let centerX = focusSlotRect.midX + badgeOffsetFromFocusCenter.x
        let centerY = focusSlotRect.midY + badgeOffsetFromFocusCenter.y
        return CGRect(
            x: (centerX - badgePanelSize.width / 2).rounded(),
            y: (centerY - badgePanelSize.height / 2).rounded(),
            width: badgePanelSize.width,
            height: badgePanelSize.height
        )
    }

    /// Slightly padded vertical/horizontal scroll hit zone over the Focus icon.
    static func scrollHitRect(for focusSlotRect: CGRect) -> CGRect {
        focusSlotRect.insetBy(dx: -2, dy: -4)
    }
}
