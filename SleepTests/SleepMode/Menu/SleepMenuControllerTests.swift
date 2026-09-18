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
        XCTAssertEqual(statusItem.menu?.items.first?.state, .off)
        XCTAssertEqual(presenter.lastDisplay?.policy, .allowSystemSleep)
        XCTAssertFalse(presenter.lastDisplay?.animate ?? true)
    }

    func testMenuShowsSettingsUnderSeparatorAndOpensSettings() {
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

        guard let menu = statusItem.menu else {
            return XCTFail("Expected menu to be installed")
        }
        XCTAssertEqual(menu.items.count, 3)
        XCTAssertEqual(menu.items[0].title, SleepModeStrings.turnOffSleep)
        XCTAssertEqual(menu.items[0].state, .off)
        XCTAssertTrue(menu.items[1].isSeparatorItem)
        XCTAssertEqual(menu.items[2].title, SleepModeStrings.settings)
        XCTAssertEqual(menu.items[2].state, .off)
        XCTAssertFalse(menu.items.contains { $0.title == "Quit" })

        guard let target = menu.items[2].target as? NSObject,
              let action = menu.items[2].action else {
            return XCTFail("Expected settings item to have target and action")
        }
        target.perform(action, with: menu.items[2])
        XCTAssertEqual(settingsOpenRequests, 1)
        withExtendedLifetime(controller) {}
    }

    func testContextMenuContainsQuitSleepItem() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: SleepPolicyControllerSpy(currentPolicy: .allowSystemSleep),
            iconPresenter: SleepStatusPresenterSpy(),
            failureAlertPresenter: { _, _ in }
        )

        let items = controller.contextMenuItems
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.title, SleepModeStrings.quit)
        XCTAssertEqual(items.first?.keyEquivalent, "")
        XCTAssertEqual(items.first?.action, #selector(SleepMenuController.quitApp))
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

    func testExternalPolicyChangeNotificationUpdatesStateAndIcon() {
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

        NotificationCenter.default.post(
            name: .sleepPolicyDidChange,
            object: SleepPolicy.preventSystemSleep
        )

        XCTAssertEqual(statusItem.menu?.items.first?.title, SleepModeStrings.turnOnSleep)
        XCTAssertEqual(presenter.lastDisplay?.policy, .preventSystemSleep)
        XCTAssertTrue(presenter.lastDisplay?.animate ?? false)
        withExtendedLifetime(controller) {}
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
        XCTAssertEqual(statusItem.menu?.items.first?.title, SleepModeStrings.turnOffSleep)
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

        XCTAssertEqual(statusItem.menu?.items.first?.title, SleepModeStrings.turnOffSleep)
        XCTAssertTrue(alerts.isEmpty)
    }

    func testPrimaryMenuItemHasOnlyTwoTitlesEver() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = SleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            iconPresenter: SleepStatusPresenterSpy(),
            failureAlertPresenter: { _, _ in }
        )

        let allowedTitles = [SleepModeStrings.turnOffSleep, SleepModeStrings.turnOnSleep]
        XCTAssertTrue(allowedTitles.contains(statusItem.menu?.items.first?.title ?? ""))

        controller.performPrimaryAction()
        XCTAssertTrue(allowedTitles.contains(statusItem.menu?.items.first?.title ?? ""))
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

    func refresh(animate: Bool) {}
}

private enum MenuTestError: Error {
    case failed
}
