import CoreGraphics
import XCTest
@testable import Sleep

final class FocusMenuBarDockLayoutTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1800, height: 1169)
    private let auxLeft = CGRect(x: 0, y: 1131, width: 790, height: 38)
    private let auxRight = CGRect(x: 1010, y: 1131, width: 790, height: 38)

    func testBadgeVisibleOnlyWhenSystemSleepIsDisabled() {
        XCTAssertFalse(FocusMenuBarDockLayout.shouldShowBadge(for: nil))
        XCTAssertFalse(FocusMenuBarDockLayout.shouldShowBadge(for: .allowSystemSleep))
        XCTAssertTrue(FocusMenuBarDockLayout.shouldShowBadge(for: .preventSystemSleep))
    }

    func testAppKitRectConversionAndBadgePlacementInTopRightCorner() {
        let axRect = CGRect(x: 1386, y: 8.5, width: 22, height: 22)
        let focusSlot = FocusMenuBarDockLayout.appKitRect(
            fromAXRect: axRect,
            primaryScreenHeight: screen.height
        )
        XCTAssertEqual(focusSlot, CGRect(x: 1386, y: 1138.5, width: 22, height: 22))

        let badge = FocusMenuBarDockLayout.badgePanelFrame(for: focusSlot)
        XCTAssertEqual(badge.size, CGSize(width: 10, height: 10))
        XCTAssertGreaterThan(badge.midX, focusSlot.midX)
        XCTAssertGreaterThan(badge.midY, focusSlot.midY)
        XCTAssertLessThanOrEqual(badge.maxX, focusSlot.maxX + 2)
        XCTAssertLessThanOrEqual(badge.maxY, focusSlot.maxY + 2)

        let scrollZone = FocusMenuBarDockLayout.scrollHitRect(for: focusSlot)
        XCTAssertTrue(scrollZone.contains(CGPoint(x: focusSlot.midX, y: focusSlot.midY)))
        XCTAssertTrue(scrollZone.contains(CGPoint(x: badge.midX, y: badge.midY)))
    }

    func testSlotVisibilityRejectsOffscreenNotchAndBelowMenuBar() {
        let visibleAX = CGRect(x: 1386, y: 8.5, width: 22, height: 22)
        let visibleSlot = FocusMenuBarDockLayout.appKitRect(
            fromAXRect: visibleAX,
            primaryScreenHeight: screen.height
        )
        XCTAssertTrue(
            FocusMenuBarDockLayout.isSlotVisible(
                focusSlotRect: visibleSlot,
                axSlotRect: visibleAX,
                screenFrame: screen,
                auxiliaryTopLeftArea: auxLeft,
                auxiliaryTopRightArea: auxRight
            )
        )

        let notchAX = CGRect(x: 890, y: 8.5, width: 22, height: 22)
        let notchSlot = FocusMenuBarDockLayout.appKitRect(
            fromAXRect: notchAX,
            primaryScreenHeight: screen.height
        )
        XCTAssertFalse(
            FocusMenuBarDockLayout.isSlotVisible(
                focusSlotRect: notchSlot,
                axSlotRect: notchAX,
                screenFrame: screen,
                auxiliaryTopLeftArea: auxLeft,
                auxiliaryTopRightArea: auxRight
            )
        )

        let hiddenTopAX = CGRect(x: 1386, y: -12, width: 22, height: 22)
        let hiddenTopSlot = FocusMenuBarDockLayout.appKitRect(
            fromAXRect: hiddenTopAX,
            primaryScreenHeight: screen.height
        )
        XCTAssertFalse(
            FocusMenuBarDockLayout.isSlotVisible(
                focusSlotRect: hiddenTopSlot,
                axSlotRect: hiddenTopAX,
                screenFrame: screen,
                auxiliaryTopLeftArea: auxLeft,
                auxiliaryTopRightArea: auxRight
            )
        )

        let belowBarAX = CGRect(x: 1386, y: 120, width: 22, height: 22)
        let belowBarSlot = FocusMenuBarDockLayout.appKitRect(
            fromAXRect: belowBarAX,
            primaryScreenHeight: screen.height
        )
        XCTAssertFalse(
            FocusMenuBarDockLayout.isSlotVisible(
                focusSlotRect: belowBarSlot,
                axSlotRect: belowBarAX,
                screenFrame: screen,
                auxiliaryTopLeftArea: auxLeft,
                auxiliaryTopRightArea: auxRight
            )
        )
    }

    func testMissingAnchorNeverRestoresGhostStandaloneAfterDocking() {
        XCTAssertEqual(
            FocusMenuBarDockLayout.missingAnchorAction(
                hostRunning: true,
                accessibilityTrusted: true,
                hasEverDocked: true,
                missingAnchorTicks: 999,
                restoreAfterMissingTicks: 55
            ),
            .hideOverlay
        )
        XCTAssertEqual(
            FocusMenuBarDockLayout.missingAnchorAction(
                hostRunning: true,
                accessibilityTrusted: false,
                hasEverDocked: true,
                missingAnchorTicks: 1,
                restoreAfterMissingTicks: 55
            ),
            .restoreStandalone
        )
        XCTAssertEqual(
            FocusMenuBarDockLayout.missingAnchorAction(
                hostRunning: false,
                accessibilityTrusted: true,
                hasEverDocked: true,
                missingAnchorTicks: 1,
                restoreAfterMissingTicks: 55
            ),
            .restoreStandalone
        )
        XCTAssertEqual(
            FocusMenuBarDockLayout.missingAnchorAction(
                hostRunning: true,
                accessibilityTrusted: true,
                hasEverDocked: false,
                missingAnchorTicks: 55,
                restoreAfterMissingTicks: 55
            ),
            .restoreStandalone
        )
    }

    @MainActor
    func testAnimatedSunBadgeFramesEndpointDimensionsAndTemplate() {
        let frames = FocusMenuBarBadgeView.badgeAnimationFrames
        XCTAssertEqual(frames.count, FocusMenuBarBadgeView.animationFrameCount)
        XCTAssertGreaterThanOrEqual(frames.count, 16)
        XCTAssertEqual(frames.first?.size, FocusMenuBarDockLayout.badgePanelSize)
        XCTAssertEqual(frames.last?.size, FocusMenuBarDockLayout.badgePanelSize)
        XCTAssertTrue(frames.first?.isTemplate == true)
        XCTAssertTrue(frames.last?.isTemplate == true)
    }
}
