import AppKit
import XCTest
@testable import Sleep

@MainActor
final class SleepMenuControllerEventsTests: XCTestCase {
    func testDownwardDragRecognizesSettingsGesture() {
        let recognizer = SleepStatusItemGestureRecognizer(minimumDownwardDistance: 8)

        XCTAssertEqual(recognizer.handle(mouseEvent(.leftMouseDown, y: 16)), .ignored)
        XCTAssertEqual(recognizer.handle(mouseEvent(.leftMouseUp, y: 7)), .showSettings)
    }

    func testTapRecognizesPrimaryActionInsteadOfSettingsGesture() {
        let recognizer = SleepStatusItemGestureRecognizer(minimumDownwardDistance: 8)

        XCTAssertEqual(recognizer.handle(mouseEvent(.leftMouseDown, y: 16)), .ignored)
        XCTAssertEqual(recognizer.handle(mouseEvent(.leftMouseUp, y: 15)), .primaryAction)
    }

    func testOneTogglePerGestureInEitherDirection() {
        var scroll = SleepStatusItemScrollRecognizer()
        XCTAssertFalse(scroll.handle(verticalDelta: 5, time: 0, phase: .began, precise: true))
        XCTAssertTrue(scroll.handle(verticalDelta: 7, time: 0.1, phase: .changed, precise: true))
        XCTAssertFalse(scroll.handle(verticalDelta: 44, time: 0.6, phase: .changed, precise: true))
        XCTAssertFalse(scroll.handle(verticalDelta: 44, time: 0.7, phase: [], precise: true, momentum: true))
        XCTAssertTrue(scroll.handle(verticalDelta: -13, time: 1, phase: .began, precise: true))
        XCTAssertTrue(scroll.handle(verticalDelta: 1, time: 2, phase: [], precise: false))
        XCTAssertFalse(scroll.handle(verticalDelta: -1, time: 2.1, phase: [], precise: false))
        XCTAssertTrue(scroll.handle(verticalDelta: -1, time: 2.4, phase: [], precise: false))
    }

    private func mouseEvent(_ type: NSEvent.EventType, y: CGFloat) -> NSEvent {
        NSEvent.mouseEvent(
            with: type,
            location: NSPoint(x: 2, y: y),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )!
    }

    func testShortcutsAndIntentsDefinitions() {
        XCTAssertEqual(ToggleSleepModeIntent.title.key, "shortcuts.toggle.title")
        XCTAssertEqual(SetSleepModeIntent.title.key, "shortcuts.set.title")
        XCTAssertEqual(GetSleepStatusIntent.title.key, "shortcuts.get.title")
        XCTAssertFalse(ToggleSleepModeIntent.openAppWhenRun)
        XCTAssertFalse(SetSleepModeIntent.openAppWhenRun)
        XCTAssertFalse(GetSleepStatusIntent.openAppWhenRun)
        XCTAssertEqual(SleepShortcuts.shortcutTileColor, .navy)
        XCTAssertEqual(SleepShortcuts.appShortcuts.count, 3)
    }

    func testAppIntentsPerformExecution() async throws {
        let spy = EventsSleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        SleepIntentOperations.controllerOverride = spy
        defer { SleepIntentOperations.controllerOverride = nil }

        let toggleResult = try await ToggleSleepModeIntent().perform()
        XCTAssertEqual(toggleResult.value, false)
        XCTAssertEqual(spy.setRequests, [.preventSystemSleep])

        let setIntent = SetSleepModeIntent()
        setIntent.allowSleep = true
        let setResult = try await setIntent.perform()
        XCTAssertEqual(setResult.value, true)
        XCTAssertEqual(spy.setRequests, [.preventSystemSleep, .allowSystemSleep])

        let getResult = try await GetSleepStatusIntent().perform()
        XCTAssertEqual(getResult.value, true)
    }

    func testAppIntentsPerformThrowsWhenPolicyControllerFails() async {
        enum IntentTestError: Error { case failed }
        let spy = EventsSleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        spy.setPolicyError = IntentTestError.failed
        SleepIntentOperations.controllerOverride = spy
        defer { SleepIntentOperations.controllerOverride = nil }

        do {
            _ = try await ToggleSleepModeIntent().perform()
            XCTFail("Expected error to be thrown")
        } catch {
            XCTAssertTrue(error is IntentTestError)
        }
    }

    func testScreenWakeAndSleepNotificationHandling() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = EventsSleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            iconPresenter: EventsSleepStatusPresenterSpy(),
            failureAlertPresenter: { _, _ in }
        )

        let initialRequests = sleepController.currentPolicyRequests
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        XCTAssertGreaterThan(sleepController.currentPolicyRequests, initialRequests)
        withExtendedLifetime(controller) {}
    }

    func testSystemWillSleepNotificationHandling() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = EventsSleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            iconPresenter: EventsSleepStatusPresenterSpy(),
            failureAlertPresenter: { _, _ in }
        )

        let initialRequests = sleepController.currentPolicyRequests
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        XCTAssertGreaterThan(sleepController.currentPolicyRequests, initialRequests)
        withExtendedLifetime(controller) {}
    }

    func testScreenParametersChangedNotificationHandling() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = EventsSleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            iconPresenter: EventsSleepStatusPresenterSpy(),
            failureAlertPresenter: { _, _ in }
        )

        let initialRequests = sleepController.currentPolicyRequests
        NotificationCenter.default.post(
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        XCTAssertGreaterThan(sleepController.currentPolicyRequests, initialRequests)
        withExtendedLifetime(controller) {}
    }

    func testSessionDidResignAndBecomeActiveNotificationHandling() {
        let statusItem = makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        let sleepController = EventsSleepPolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let controller = SleepMenuController(
            statusItem: statusItem,
            sleepController: sleepController,
            iconPresenter: EventsSleepStatusPresenterSpy(),
            failureAlertPresenter: { _, _ in }
        )

        let initialRequests = sleepController.currentPolicyRequests
        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.sessionDidResignActiveNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil
        )
        XCTAssertGreaterThan(sleepController.currentPolicyRequests, initialRequests)
        withExtendedLifetime(controller) {}
    }

    func testSystemEventObserverNotifiesDelegateAndTogglesScreenSleepState() {
        final class ObserverDelegateSpy: SleepMenuSystemEventObserving {
            var didWakeCalled = false
            var screensDidWakeCalled = false
            var screensDidSleepCalled = false
            var systemWillSleepCalled = false
            var sessionDidResignActiveCalled = false
            var sessionDidBecomeActiveCalled = false
            var screenParametersDidChangeCalled = false
            var policyChanges: [SleepPolicy] = []

            func systemEventObserverDidWake() { didWakeCalled = true }
            func systemEventObserverScreensDidWake() { screensDidWakeCalled = true }
            func systemEventObserverScreensDidSleep() { screensDidSleepCalled = true }
            func systemEventObserverSystemWillSleep() { systemWillSleepCalled = true }
            func systemEventObserverSessionDidResignActive() { sessionDidResignActiveCalled = true }
            func systemEventObserverSessionDidBecomeActive() { sessionDidBecomeActiveCalled = true }
            func systemEventObserverScreenParametersDidChange() { screenParametersDidChangeCalled = true }
            func systemEventObserverPolicyDidChange(to policy: SleepPolicy) { policyChanges.append(policy) }
        }

        let spy = ObserverDelegateSpy()
        let observer = SleepMenuSystemEventObserver(delegate: spy)
        XCTAssertNotNil(observer)

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        XCTAssertTrue(spy.screensDidSleepCalled)

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        XCTAssertTrue(spy.screensDidWakeCalled)

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        XCTAssertTrue(spy.systemWillSleepCalled)

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        XCTAssertTrue(spy.didWakeCalled)

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        XCTAssertTrue(spy.sessionDidResignActiveCalled)

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        XCTAssertTrue(spy.sessionDidBecomeActiveCalled)

        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        XCTAssertTrue(spy.screenParametersDidChangeCalled)

        NotificationCenter.default.post(
            name: .sleepPolicyDidChange,
            object: SleepPolicy.preventSystemSleep
        )
        XCTAssertEqual(spy.policyChanges, [.preventSystemSleep])
    }

    private func makeStatusItem() -> NSStatusItem {
        NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    }
}

@MainActor
private final class EventsSleepPolicyControllerSpy: SleepPolicyControlling {
    private(set) var currentPolicy: SleepPolicy
    private(set) var currentPolicyRequests = 0
    private(set) var setRequests: [SleepPolicy] = []
    var setPolicyError: Error?

    init(currentPolicy: SleepPolicy) { self.currentPolicy = currentPolicy }

    func currentPolicy(completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void) {
        currentPolicyRequests += 1
        completion(.success(currentPolicy))
    }

    func setPolicy(_ policy: SleepPolicy, completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void) {
        setRequests.append(policy)
        if let setPolicyError {
            completion(.failure(setPolicyError))
            return
        }
        currentPolicy = policy
        completion(.success(policy))
    }
}

@MainActor
private final class EventsSleepStatusPresenterSpy: SleepStatusPresenting {
    func display(policy: SleepPolicy, statusDescription: String, animate: Bool) {}
    func displayPending(statusDescription: String) {}
    func refresh(animate: Bool) {}
}
