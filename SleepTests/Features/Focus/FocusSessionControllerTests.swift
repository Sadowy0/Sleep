import XCTest
@testable import Sleep

@MainActor
final class FocusSessionControllerTests: XCTestCase {
    func testFocusActivatesTargetAndOptionallyHidesOtherApplications() {
        let target = FocusApplicationTarget(
            bundleIdentifier: "com.example.agent",
            displayName: "Agent"
        )
        let targetApplication = FocusRunningApplication(
            processIdentifier: 101,
            bundleIdentifier: target.bundleIdentifier,
            isHidden: false
        )
        let otherApplication = FocusRunningApplication(
            processIdentifier: 202,
            bundleIdentifier: "com.example.browser",
            isHidden: false
        )
        let workspace = FocusWorkspaceSpy(
            targetApplication: targetApplication,
            regularApplications: [otherApplication]
        )
        let powerMonitor = FocusPowerMonitorSpy()
        let controller = makeController(
            target: target,
            hidesOtherApplications: true,
            workspace: workspace,
            powerMonitor: powerMonitor
        )

        controller.synchronize(with: .preventSystemSleep)

        XCTAssertTrue(controller.isActive)
        XCTAssertEqual(workspace.activatedApplications, [targetApplication])
        XCTAssertEqual(workspace.hiddenApplications, [otherApplication])
        XCTAssertEqual(powerMonitor.startCount, 1)
    }

    func testStoppingFocusRestoresOnlyApplicationsHiddenByFocus() {
        let target = FocusApplicationTarget(
            bundleIdentifier: "com.example.agent",
            displayName: "Agent"
        )
        let targetApplication = FocusRunningApplication(
            processIdentifier: 101,
            bundleIdentifier: target.bundleIdentifier,
            isHidden: false
        )
        let applicationHiddenBeforeFocus = FocusRunningApplication(
            processIdentifier: 202,
            bundleIdentifier: "com.example.hidden",
            isHidden: true
        )
        let applicationHiddenByFocus = FocusRunningApplication(
            processIdentifier: 303,
            bundleIdentifier: "com.example.browser",
            isHidden: false
        )
        let workspace = FocusWorkspaceSpy(
            targetApplication: targetApplication,
            regularApplications: [applicationHiddenBeforeFocus, applicationHiddenByFocus]
        )
        let powerMonitor = FocusPowerMonitorSpy()
        let controller = makeController(
            target: target,
            hidesOtherApplications: true,
            workspace: workspace,
            powerMonitor: powerMonitor
        )

        controller.synchronize(with: .preventSystemSleep)
        controller.synchronize(with: .allowSystemSleep)

        XCTAssertEqual(workspace.hiddenApplications, [applicationHiddenByFocus])
        XCTAssertEqual(workspace.unhiddenApplications, [applicationHiddenByFocus])
        XCTAssertEqual(powerMonitor.stopCount, 1)
        XCTAssertFalse(controller.isActive)
    }

    func testBatteryFloorEndsFocusAndReleasesKeepAwakePolicy() {
        let target = FocusApplicationTarget(
            bundleIdentifier: "com.example.agent",
            displayName: "Agent"
        )
        let targetApplication = FocusRunningApplication(
            processIdentifier: 101,
            bundleIdentifier: target.bundleIdentifier,
            isHidden: false
        )
        let workspace = FocusWorkspaceSpy(targetApplication: targetApplication)
        let powerMonitor = FocusPowerMonitorSpy(
            status: FocusPowerStatus(
                source: .battery,
                batteryPercentage: 15,
                isFinalBatteryWarning: false
            )
        )
        let sleepController = FocusSleepPolicyControllerSpy()
        let controller = FocusSessionController(
            sleepController: sleepController,
            targetStore: FocusTargetStoreSpy(selectedTarget: target),
            energySettings: FocusEnergySettingsSpy(hidesOtherApplications: false),
            workspace: workspace,
            powerMonitor: powerMonitor
        )

        controller.synchronize(with: .preventSystemSleep)

        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(sleepController.setPolicies, [.allowSystemSleep])
        XCTAssertEqual(powerMonitor.startCount, 1)
        XCTAssertEqual(powerMonitor.stopCount, 1)
    }

    func testFocusDoesNotStartWhenSelectedTargetIsNotRunning() {
        let target = FocusApplicationTarget(
            bundleIdentifier: "com.example.agent",
            displayName: "Agent"
        )
        let workspace = FocusWorkspaceSpy(targetApplication: nil)
        let powerMonitor = FocusPowerMonitorSpy()
        let sleepController = FocusSleepPolicyControllerSpy()
        let controller = FocusSessionController(
            sleepController: sleepController,
            targetStore: FocusTargetStoreSpy(selectedTarget: target),
            energySettings: FocusEnergySettingsSpy(hidesOtherApplications: true),
            workspace: workspace,
            powerMonitor: powerMonitor
        )

        controller.synchronize(with: .preventSystemSleep)

        XCTAssertFalse(controller.isActive)
        XCTAssertTrue(workspace.activatedApplications.isEmpty)
        XCTAssertTrue(workspace.hiddenApplications.isEmpty)
        XCTAssertEqual(powerMonitor.startCount, 0)
        XCTAssertTrue(sleepController.setPolicies.isEmpty)
    }

    private func makeController(
        target: FocusApplicationTarget,
        hidesOtherApplications: Bool,
        workspace: FocusWorkspaceSpy,
        powerMonitor: FocusPowerMonitorSpy
    ) -> FocusSessionController {
        FocusSessionController(
            sleepController: FocusSleepPolicyControllerSpy(),
            targetStore: FocusTargetStoreSpy(selectedTarget: target),
            energySettings: FocusEnergySettingsSpy(hidesOtherApplications: hidesOtherApplications),
            workspace: workspace,
            powerMonitor: powerMonitor
        )
    }
}

private final class FocusTargetStoreSpy: FocusApplicationTargetStoring {
    var selectedTarget: FocusApplicationTarget?

    init(selectedTarget: FocusApplicationTarget?) {
        self.selectedTarget = selectedTarget
    }
}

private final class FocusEnergySettingsSpy: FocusEnergySettingsStoring {
    var hidesOtherApplications: Bool

    init(hidesOtherApplications: Bool) {
        self.hidesOtherApplications = hidesOtherApplications
    }
}

@MainActor
private final class FocusWorkspaceSpy: FocusApplicationWorkspaceManaging {
    var targetApplication: FocusRunningApplication?
    var availableRegularApplications: [FocusRunningApplication]
    private(set) var activatedApplications: [FocusRunningApplication] = []
    private(set) var hiddenApplications: [FocusRunningApplication] = []
    private(set) var unhiddenApplications: [FocusRunningApplication] = []

    init(
        targetApplication: FocusRunningApplication?,
        regularApplications: [FocusRunningApplication] = []
    ) {
        self.targetApplication = targetApplication
        self.availableRegularApplications = regularApplications
    }

    func runningApplication(withBundleIdentifier bundleIdentifier: String) -> FocusRunningApplication? {
        guard targetApplication?.bundleIdentifier == bundleIdentifier else { return nil }
        return targetApplication
    }

    func regularApplications(
        excludingBundleIdentifiers bundleIdentifiers: Set<String>
    ) -> [FocusRunningApplication] {
        availableRegularApplications.filter { !bundleIdentifiers.contains($0.bundleIdentifier) }
    }

    func activate(_ application: FocusRunningApplication) {
        activatedApplications.append(application)
    }

    func hide(_ application: FocusRunningApplication) -> Bool {
        hiddenApplications.append(application)
        return true
    }

    func unhide(_ application: FocusRunningApplication) -> Bool {
        unhiddenApplications.append(application)
        return true
    }
}

private final class FocusPowerMonitorSpy: FocusPowerMonitoring {
    var status: FocusPowerStatus
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private var handler: (() -> Void)?

    init(
        status: FocusPowerStatus = FocusPowerStatus(
            source: .external,
            batteryPercentage: nil,
            isFinalBatteryWarning: false
        )
    ) {
        self.status = status
    }

    func currentStatus() -> FocusPowerStatus { status }

    func start(handler: @escaping () -> Void) {
        startCount += 1
        self.handler = handler
    }

    func stop() {
        stopCount += 1
        handler = nil
    }
}

@MainActor
private final class FocusSleepPolicyControllerSpy: SleepPolicyControlling {
    private(set) var setPolicies: [SleepPolicy] = []

    func currentPolicy(
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    ) {
        completion(.success(.allowSystemSleep))
    }

    func setPolicy(
        _ policy: SleepPolicy,
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    ) {
        setPolicies.append(policy)
        completion(.success(policy))
    }
}
