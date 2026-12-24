import Cocoa
import XCTest

@testable import Sleep

@MainActor
final class SleepMenuControllerTests: XCTestCase {
    func testLeftClickOpensSettingsMenuDirectlyWithoutLegacyMainItems() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = SleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let presenter = SleepStatusPresenterSpy()
        var populateCount = 0
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            populateSettingsMenu: { menu in
                populateCount += 1
                menu.addItem(NSMenuItem(title: SleepSettingsStrings.focusApplicationTitle, action: nil, keyEquivalent: ""))
                menu.addItem(.separator())
                menu.addItem(NSMenuItem(title: SleepSettingsStrings.scheduleTitle, action: nil, keyEquivalent: ""))
            },
            iconPresenter: presenter,
            failureAlertPresenter: { _, _ in }
        )

        XCTAssertNil(statusItem.menu)
        let items = controller.settingsMenuItems
        XCTAssertEqual(populateCount, 1)
        XCTAssertEqual(items.count, 3)
        XCTAssertEqual(items[0].title, SleepSettingsStrings.focusApplicationTitle)
        XCTAssertTrue(items[1].isSeparatorItem)
        XCTAssertEqual(items[2].title, SleepSettingsStrings.scheduleTitle)
        XCTAssertFalse(items.contains { $0.submenu != nil })
        XCTAssertFalse(items.contains { $0.title == SleepModeStrings.turnOnSleep })
        XCTAssertFalse(items.contains { $0.title == SleepModeStrings.turnOffSleep })
        XCTAssertFalse(items.contains { $0.title == SleepModeStrings.settings })
        XCTAssertFalse(items.contains { $0.title == SleepModeStrings.focusApplication })
        XCTAssertEqual(presenter.lastDisplay?.policy, .allowSystemSleep)
        XCTAssertFalse(presenter.lastDisplay?.animate ?? true)
    }

    func testSettingsMenuCallsShowSettingsAndPopulatesDirectMenu() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        var showSettingsCalls = 0
        let sleepController = SleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            populateSettingsMenu: { menu in
                menu.addItem(NSMenuItem(title: SleepSettingsStrings.scheduleTitle, action: nil, keyEquivalent: ""))
            },
            iconPresenter: SleepStatusPresenterSpy(),
            showSettings: { showSettingsCalls += 1 },
            failureAlertPresenter: { _, _ in }
        )

        let menu = controller.settingsMenuItems.first?.menu
        let close: @MainActor () -> Void = {
            menu?.cancelTracking()
        }
        let timer = Timer(timeInterval: 0.05, repeats: false) { _ in
            MainActor.assumeIsolated { close() }
        }
        RunLoop.main.add(timer, forMode: .common)
        controller.statusItemActivated(nil)

        XCTAssertEqual(showSettingsCalls, 1)
        XCTAssertTrue(sleepController.setRequests.isEmpty)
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

        controller.refreshPolicy()
        controller.refreshPolicy()

        XCTAssertEqual(sleepController.currentPolicyRequests, 3)
        XCTAssertTrue(sleepController.setRequests.isEmpty)
    }

    func testStatusItemClickOpensSettingsMenuWithoutWriting() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = SleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let presenter = SleepStatusPresenterSpy()
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            populateSettingsMenu: { menu in
                menu.addItem(NSMenuItem(title: SleepSettingsStrings.focusApplicationTitle, action: nil, keyEquivalent: ""))
            },
            iconPresenter: presenter,
            failureAlertPresenter: { _, _ in }
        )

        let menu = controller.settingsMenuItems.first?.menu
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

    func testDockedModeKeepsStandaloneStatusItemHiddenAtLaunchAndWakeUntilFallback() {
        let item = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(item) }
        item.isVisible = true
        let dock = FocusMenuBarDockController()
        let controller = SleepMenuController(statusItem: item, sleepController: SleepPolicyControllerSpy(currentPolicy: .preventSystemSleep), iconPresenter: SleepStatusPresenterSpy(), dockController: dock, failureAlertPresenter: { _, _ in })
        XCTAssertFalse(item.isVisible)
        controller.systemEventObserverDidWake()
        controller.systemEventObserverScreenParametersDidChange()
        XCTAssertFalse(item.isVisible)
        dock.onDockStateChanged?(false)
        XCTAssertTrue(item.isVisible)
        dock.onDockStateChanged?(true)
        XCTAssertFalse(item.isVisible)
        dock.stop()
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
