import Cocoa
import XCTest

@testable import Sleep

@MainActor
final class SleepMenuControllerTests: XCTestCase {
    func testInitialMenuShowsTurnOffSleepWhenSystemSleepIsEnabled() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = SleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let presenter = SleepStatusPresenterSpy()
        _ = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            iconPresenter: presenter,
            failureAlertPresenter: { _, _ in }
        )

        XCTAssertEqual(statusItem.menu?.items.first?.title, SleepModeStrings.turnOffSleep)
        XCTAssertEqual(statusItem.menu?.items.first?.state, .on)
        XCTAssertEqual(menuFooter(for: statusItem)?.quitButton.title, "Quit")
        XCTAssertEqual(presenter.lastDisplay?.policy, .allowSystemSleep)
        XCTAssertFalse(presenter.lastDisplay?.animate ?? true)
    }

    func testFooterPlacesTheSettingsGearToTheLeftOfQuitAndOpensSettings() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        var settingsOpenRequests = 0
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: SleepPolicyControllerSpy(currentPolicy: .allowSystemSleep),
            iconPresenter: SleepStatusPresenterSpy(),
            showSettings: { settingsOpenRequests += 1 },
            failureAlertPresenter: { _, _ in }
        )

        guard let footer = menuFooter(for: statusItem) else {
            return XCTFail("Expected a custom settings and quit footer")
        }
        footer.layoutSubtreeIfNeeded()
        footer.settingsButton.performClick(nil)

        XCTAssertEqual(settingsOpenRequests, 1)
        XCTAssertLessThan(footer.settingsButton.frame.midX, footer.quitButton.frame.midX)
        XCTAssertEqual(footer.settingsButton.bezelStyle, .regularSquare)
        XCTAssertEqual(footer.quitButton.bezelStyle, .regularSquare)
        XCTAssertFalse(footer.settingsButton.isBordered)
        XCTAssertFalse(footer.quitButton.isBordered)
        XCTAssertTrue(footer.settingsButton.superview === footer)
        XCTAssertTrue(footer.quitButton.superview === footer)
        XCTAssertEqual(footer.quitButton.title, "Quit")
        withExtendedLifetime(controller) {}
    }

    func testSuccessfulToggleWritesPersistentPolicyAndUpdatesVerifiedUI() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = SleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let presenter = SleepStatusPresenterSpy()
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            iconPresenter: presenter,
            failureAlertPresenter: { _, _ in }
        )

        controller.performPrimaryAction()

        XCTAssertEqual(sleepController.setRequests, [.preventSystemSleep])
        XCTAssertEqual(sleepController.currentPolicyValue, .preventSystemSleep)
        XCTAssertEqual(statusItem.menu?.items.first?.title, SleepModeStrings.turnOnSleep)
        XCTAssertEqual(statusItem.menu?.items.first?.state, .off)
        XCTAssertEqual(presenter.lastDisplay?.policy, .preventSystemSleep)
        XCTAssertTrue(presenter.lastDisplay?.animate ?? false)
    }

    func testFailedToggleDoesNotClaimTheRequestedSystemState() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = SleepPolicyControllerSpy(
            currentPolicy: .allowSystemSleep,
            setError: MenuTestError.failed
        )
        let presenter = SleepStatusPresenterSpy()
        var alerts: [(String, String)] = []
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            iconPresenter: presenter,
            failureAlertPresenter: { title, message in alerts.append((title, message)) }
        )

        controller.performPrimaryAction()

        XCTAssertEqual(sleepController.currentPolicyValue, .allowSystemSleep)
        XCTAssertEqual(sleepController.setRequests, [.preventSystemSleep])
        XCTAssertEqual(statusItem.menu?.items.first?.title, SleepModeStrings.retry)
        XCTAssertEqual(presenter.lastDisplay?.policy, .allowSystemSleep)
        XCTAssertFalse(presenter.lastDisplay?.animate ?? true)
        XCTAssertEqual(alerts.count, 1)
    }

    func testCancelledAdministratorPromptDoesNotShowAFailureAlert() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = SleepPolicyControllerSpy(
            currentPolicy: .allowSystemSleep,
            setError: SleepPolicyError.authorizationCancelled
        )
        var alerts: [(String, String)] = []
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            iconPresenter: SleepStatusPresenterSpy(),
            failureAlertPresenter: { title, message in alerts.append((title, message)) }
        )

        controller.performPrimaryAction()

        XCTAssertEqual(statusItem.menu?.items.first?.title, SleepModeStrings.retry)
        XCTAssertTrue(alerts.isEmpty)
    }

    func testOpeningMenuReadsCurrentPolicyWithoutWritingIt() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = SleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            iconPresenter: SleepStatusPresenterSpy(),
            failureAlertPresenter: { _, _ in }
        )

        guard let menu = statusItem.menu else {
            return XCTFail("Sleep menu was not installed")
        }
        controller.menuWillOpen(menu)
        controller.menuWillOpen(menu)

        XCTAssertEqual(sleepController.currentPolicyRequests, 3)
        XCTAssertTrue(sleepController.setRequests.isEmpty)
    }

    private func makeStatusItem() -> NSStatusItem {
        NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    }

    private func menuFooter(for statusItem: NSStatusItem) -> SleepMenuFooterView? {
        statusItem.menu?.items.last?.view as? SleepMenuFooterView
    }
}

@MainActor
private final class SleepPolicyControllerSpy: SleepPolicyControlling {
    var currentPolicyValue: SleepPolicy
    var currentError: Error?
    var setError: Error?
    private(set) var currentPolicyRequests = 0
    private(set) var setRequests: [SleepPolicy] = []

    init(
        currentPolicy: SleepPolicy = .allowSystemSleep,
        currentError: Error? = nil,
        setError: Error? = nil
    ) {
        currentPolicyValue = currentPolicy
        self.currentError = currentError
        self.setError = setError
    }

    func currentPolicy(
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    ) {
        currentPolicyRequests += 1
        if let currentError {
            completion(.failure(currentError))
        } else {
            completion(.success(currentPolicyValue))
        }
    }

    func setPolicy(
        _ policy: SleepPolicy,
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    ) {
        setRequests.append(policy)
        if let setError {
            completion(.failure(setError))
        } else {
            currentPolicyValue = policy
            completion(.success(policy))
        }
    }
}

@MainActor
private final class SleepStatusPresenterSpy: SleepStatusPresenting {
    struct Display: Equatable {
        let policy: SleepPolicy
        let statusDescription: String
        let animate: Bool
    }

    private(set) var lastDisplay: Display?
    private(set) var pendingDescriptions: [String] = []

    func display(
        policy: SleepPolicy,
        statusDescription: String,
        animate: Bool
    ) {
        lastDisplay = Display(
            policy: policy,
            statusDescription: statusDescription,
            animate: animate
        )
    }

    func displayPending(statusDescription: String) {
        pendingDescriptions.append(statusDescription)
    }
}

private enum MenuTestError: Error {
    case failed
}
