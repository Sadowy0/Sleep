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
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            iconPresenter: presenter,
            failureAlertPresenter: { _, _ in }
        )

        XCTAssertNil(statusItem.menu)
        XCTAssertEqual(controller.mainMenuItems.first?.title, SleepModeStrings.turnOffSleep)
        XCTAssertEqual(controller.mainMenuItems.first?.state, .off)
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

        let items = controller.mainMenuItems
        XCTAssertEqual(items.count, 4)
        XCTAssertEqual(items[0].title, SleepModeStrings.turnOffSleep)
        XCTAssertEqual(items[0].state, .off)
        XCTAssertTrue(items[1].isSeparatorItem)
        XCTAssertEqual(items[2].title, SleepModeStrings.focusApplication)
        XCTAssertEqual(items[2].submenu?.items.first?.title, SleepModeStrings.focusDopplerApplications)
        XCTAssertEqual(items[3].title, SleepModeStrings.settings)
        XCTAssertEqual(items[3].state, .off)
        XCTAssertFalse(items.contains { $0.title == "Quit" })

        guard let target = items[3].target as? NSObject,
              let action = items[3].action else {
            return XCTFail("Expected settings item to have target and action")
        }
        target.perform(action, with: items[3])
        XCTAssertEqual(settingsOpenRequests, 1)
        withExtendedLifetime(controller) {}
    }

    func testContextMenuContainsStartAtLoginAboveQuit() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let loginItemManager = LoginItemManagerSpy()
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: SleepPolicyControllerSpy(currentPolicy: .allowSystemSleep),
            iconPresenter: SleepStatusPresenterSpy(),
            loginItemManager: loginItemManager,
            failureAlertPresenter: { _, _ in }
        )

        let items = controller.contextMenuItems
        XCTAssertEqual(items.count, 3)
        XCTAssertEqual(items[0].title, SleepSettingsStrings.loginTitle)
        XCTAssertEqual(items[0].state, .off)
        XCTAssertTrue(items[1].isSeparatorItem)
        XCTAssertEqual(items[2].title, SleepModeStrings.quit)
        XCTAssertEqual(items[2].keyEquivalent, "")
        XCTAssertEqual(items[2].action, #selector(SleepMenuController.quitApp))
        withExtendedLifetime(controller) {}
    }

    func testStartAtLoginMenuItemTogglesTheAppLoginItem() {
        let manager = LoginItemManagerSpy()
        let controller = SleepMenuLoginItemController(
            loginItemManager: manager,
            failureAlertPresenter: { _, _ in }
        )
        controller.reload()

        guard let target = controller.menuItem.target as? NSObject,
              let action = controller.menuItem.action else {
            return XCTFail("Expected Start at Login action")
        }
        target.perform(action, with: controller.menuItem)

        XCTAssertEqual(manager.setEnabledRequests, [true])
        XCTAssertEqual(controller.menuItem.state, .on)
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
        XCTAssertEqual(controller.mainMenuItems.first?.title, SleepModeStrings.turnOnSleep)
        XCTAssertEqual(controller.mainMenuItems.first?.state, .off)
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

        XCTAssertEqual(controller.mainMenuItems.first?.title, SleepModeStrings.turnOnSleep)
        XCTAssertEqual(presenter.lastDisplay?.policy, .preventSystemSleep)
        XCTAssertTrue(presenter.lastDisplay?.animate ?? false)
        withExtendedLifetime(controller) {}
    }

    func testUnknownPolicyMustBeReadBeforeToggle() {
        let item = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(item) }
        let spy = SleepPolicyControllerSpy(currentPolicy: .preventSystemSleep, currentError: MenuTestError.failed)
        let controller = SleepMenuController(statusItem: item, sleepController: spy)
        controller.performPrimaryAction()
        XCTAssertTrue(spy.setRequests.isEmpty)
        spy.currentError = nil
        controller.performPrimaryAction()
        XCTAssertEqual(spy.setRequests, [.allowSystemSleep])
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
        XCTAssertEqual(controller.mainMenuItems.first?.title, SleepModeStrings.turnOffSleep)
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

        XCTAssertEqual(controller.mainMenuItems.first?.title, SleepModeStrings.turnOffSleep)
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
        XCTAssertTrue(allowedTitles.contains(controller.mainMenuItems.first?.title ?? ""))

        controller.performPrimaryAction()
        XCTAssertTrue(allowedTitles.contains(controller.mainMenuItems.first?.title ?? ""))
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

        controller.refreshPolicy()
        controller.refreshPolicy()

        XCTAssertEqual(sleepController.currentPolicyRequests, 3)
        XCTAssertTrue(sleepController.setRequests.isEmpty)
    }

    func testStatusItemClickOpensMenuWithoutWriting() {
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

        let menu = controller.mainMenuItems.first?.menu
        var opened = false
        let close: @MainActor () -> Void = {
            opened = statusItem.button?.isHighlighted == true
            menu?.cancelTracking()
        }
        let timer = Timer(timeInterval: 0.05, repeats: false) { _ in
            MainActor.assumeIsolated { close() }
        }
        RunLoop.main.add(timer, forMode: .common)
        controller.statusItemActivated(nil)
        XCTAssertTrue(opened)
        XCTAssertTrue(sleepController.setRequests.isEmpty)
        withExtendedLifetime(controller) {}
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

@MainActor
private final class LoginItemManagerSpy: LoginItemManaging {
    var status: LoginItemStatus = .notRegistered
    private(set) var setEnabledRequests: [Bool] = []

    func currentStatus() -> LoginItemStatus { status }

    func setEnabled(_ enabled: Bool) throws {
        setEnabledRequests.append(enabled)
        status = enabled ? .enabled : .notRegistered
    }

    func openLoginItemsSettings() {}
}

private enum MenuTestError: Error {
    case failed
}
