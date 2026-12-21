import Cocoa
import XCTest

@testable import Sleep

@MainActor
final class SleepStatusIconPresenterTests: XCTestCase {
    func testAnimationTimingIsSlowAtTheEndsAndFastestInTheMiddle() {
        let startStep = SleepStatusIconAnimationDriver.timingProgress(0.1)
            - SleepStatusIconAnimationDriver.timingProgress(0)
        let middleStep = SleepStatusIconAnimationDriver.timingProgress(0.6)
            - SleepStatusIconAnimationDriver.timingProgress(0.5)
        let endStep = SleepStatusIconAnimationDriver.timingProgress(1)
            - SleepStatusIconAnimationDriver.timingProgress(0.9)

        XCTAssertEqual(SleepStatusIconAnimationDriver.timingProgress(0), 0)
        XCTAssertEqual(SleepStatusIconAnimationDriver.timingProgress(1), 1)
        XCTAssertGreaterThan(middleStep, startStep)
        XCTAssertGreaterThan(middleStep, endStep)
        XCTAssertEqual(startStep, endStep, accuracy: 0.000_001)
        XCTAssertLessThan(startStep, 0.01)
    }

    func testPresenterReusesImageWhenThePolicyDidNotChange() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let presenter = SleepStatusIconPresenter(
            button: statusItem.button,
            reduceMotionProvider: { true }
        )
        presenter.display(
            policy: .allowSystemSleep,
            statusDescription: "System sleep is on",
            animate: false
        )
        let firstImage = statusItem.button?.image

        presenter.display(
            policy: .allowSystemSleep,
            statusDescription: "Checking system sleep…",
            animate: true
        )

        XCTAssertTrue(firstImage === statusItem.button?.image)
        XCTAssertEqual(statusItem.button?.toolTip, "Checking system sleep…")
    }

    func testPresenterChangesTheImageWhenTheConfirmedPolicyChanges() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let presenter = SleepStatusIconPresenter(
            button: statusItem.button,
            reduceMotionProvider: { true }
        )
        presenter.display(
            policy: .allowSystemSleep,
            statusDescription: "System sleep is on",
            animate: false
        )
        let allowedImage = statusItem.button?.image

        presenter.display(
            policy: .preventSystemSleep,
            statusDescription: "System sleep is off",
            animate: false
        )

        XCTAssertFalse(allowedImage === statusItem.button?.image)
    }

    func testPresenterUsesAnIconOnlyFallbackUntilPolicyIsVerified() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let presenter = SleepStatusIconPresenter(
            button: statusItem.button,
            reduceMotionProvider: { true }
        )
        presenter.displayPending(statusDescription: "Checking system sleep…")

        XCTAssertNotNil(statusItem.button?.image)
        XCTAssertEqual(statusItem.button?.title, "")
        XCTAssertEqual(statusItem.button?.toolTip, "Checking system sleep…")

        presenter.display(
            policy: .allowSystemSleep,
            statusDescription: "System sleep is on",
            animate: false
        )

        XCTAssertNotNil(statusItem.button?.image)
        XCTAssertEqual(statusItem.button?.title, "")
    }

    func testPresenterAnimatesMoonAndEachStarForBothPolicyTransitions() async throws {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let presenter = SleepStatusIconPresenter(
            button: statusItem.button,
            reduceMotionProvider: { false },
            animationDuration: 0.36
        )
        presenter.display(
            policy: .preventSystemSleep,
            statusDescription: "System sleep is off",
            animate: false
        )
        presenter.display(
            policy: .allowSystemSleep,
            statusDescription: "System sleep is on",
            animate: true
        )
        let firstActivationFrame = statusItem.button?.image

        try await waitForImageChange(
            from: firstActivationFrame,
            on: statusItem.button
        )

        try await Task.sleep(for: .milliseconds(460))
        let enabledImage = statusItem.button?.image

        try await Task.sleep(for: .milliseconds(120))
        XCTAssertTrue(enabledImage === statusItem.button?.image)
        XCTAssertEqual(
            enabledImage?.tiffRepresentation,
            SleepModeIconFactory.image(for: .allowSystemSleep)?.tiffRepresentation
        )

        presenter.display(
            policy: .preventSystemSleep,
            statusDescription: "System sleep is off",
            animate: true
        )
        let firstDeactivationFrame = statusItem.button?.image

        try await waitForImageChange(
            from: firstDeactivationFrame,
            on: statusItem.button
        )

        try await Task.sleep(for: .milliseconds(460))
        let disabledImage = statusItem.button?.image

        try await Task.sleep(for: .milliseconds(120))
        XCTAssertTrue(disabledImage === statusItem.button?.image)
        XCTAssertEqual(
            disabledImage?.tiffRepresentation,
            SleepModeIconFactory.image(for: .preventSystemSleep)?.tiffRepresentation
        )
    }

    func testPresenterDoesNotAnimateTheInitialPolicyRead() async throws {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let presenter = SleepStatusIconPresenter(
            button: statusItem.button,
            reduceMotionProvider: { false },
            animationDuration: 0.70
        )
        presenter.display(
            policy: .allowSystemSleep,
            statusDescription: "System sleep is on",
            animate: false
        )
        let initialImage = statusItem.button?.image

        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(initialImage === statusItem.button?.image)
    }

    func testPresenterSkipsPolicyTransitionAnimationWhenReduceMotionIsEnabled() async throws {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let presenter = SleepStatusIconPresenter(
            button: statusItem.button,
            reduceMotionProvider: { true },
            animationDuration: 0.70
        )
        presenter.display(
            policy: .preventSystemSleep,
            statusDescription: "System sleep is off",
            animate: false
        )
        presenter.display(
            policy: .allowSystemSleep,
            statusDescription: "System sleep is on",
            animate: true
        )
        let finalImage = statusItem.button?.image

        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(finalImage === statusItem.button?.image)
    }

    func testPresenterReversesAnInFlightTransitionWithoutChangingTheVisibleFrame() async throws {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let presenter = SleepStatusIconPresenter(
            button: statusItem.button,
            reduceMotionProvider: { false },
            animationDuration: 0.24
        )
        presenter.display(
            policy: .allowSystemSleep,
            statusDescription: "System sleep is on",
            animate: false
        )
        presenter.display(
            policy: .preventSystemSleep,
            statusDescription: "System sleep is off",
            animate: true
        )

        try await Task.sleep(for: .milliseconds(80))
        let interruptedFrame = statusItem.button?.image?.tiffRepresentation
        XCTAssertNotNil(interruptedFrame)

        presenter.display(
            policy: .allowSystemSleep,
            statusDescription: "System sleep is on",
            animate: true
        )
        XCTAssertEqual(statusItem.button?.image?.tiffRepresentation, interruptedFrame)

        try await Task.sleep(for: .milliseconds(220))
        XCTAssertEqual(
            statusItem.button?.image?.tiffRepresentation,
            SleepModeIconFactory.image(for: .allowSystemSleep)?.tiffRepresentation
        )
    }

    func testPresenterRefreshUpdatesImage() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let presenter = SleepStatusIconPresenter(
            button: statusItem.button,
            reduceMotionProvider: { true }
        )
        presenter.display(
            policy: .preventSystemSleep,
            statusDescription: "System sleep is off",
            animate: false
        )
        let initialImage = statusItem.button?.image
        XCTAssertNotNil(initialImage)

        statusItem.button?.image = nil
        presenter.refresh(animate: false)
        XCTAssertNotNil(statusItem.button?.image)
    }

    func testPresenterDisplayPendingSetsCorrectStateAndClearsDisplayedPolicy() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let presenter = SleepStatusIconPresenter(
            button: statusItem.button,
            reduceMotionProvider: { true }
        )
        presenter.display(
            policy: .allowSystemSleep,
            statusDescription: "System sleep is on",
            animate: false
        )
        XCTAssertEqual(statusItem.button?.toolTip, "System sleep is on")

        presenter.displayPending(statusDescription: "Checking system sleep…")
        XCTAssertEqual(statusItem.button?.toolTip, "Checking system sleep…")
        XCTAssertEqual(statusItem.button?.title, "")
        XCTAssertNotNil(statusItem.button?.image)
    }

    func testPresenterRefreshWithAnimationEnabled() async throws {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let presenter = SleepStatusIconPresenter(
            button: statusItem.button,
            reduceMotionProvider: { false },
            animationDuration: 0.20
        )
        presenter.display(
            policy: .allowSystemSleep,
            statusDescription: "System sleep is on",
            animate: false
        )
        presenter.refresh(animate: true)

        try await Task.sleep(for: .milliseconds(300))
        XCTAssertNotNil(statusItem.button?.image)
        XCTAssertEqual(
            statusItem.button?.image?.tiffRepresentation,
            SleepModeIconFactory.image(for: .allowSystemSleep)?.tiffRepresentation
        )
    }

    private func makeStatusItem() -> NSStatusItem {
        NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    }

    private func waitForImageChange(
        from originalImage: NSImage?,
        on button: NSStatusBarButton?
    ) async throws {
        for _ in 0..<25 {
            if originalImage !== button?.image {
                return
            }
            try await Task.sleep(for: .milliseconds(20))
        }

        XCTFail("The status icon did not advance within 500 milliseconds")
    }
}
