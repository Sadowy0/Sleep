import XCTest
@testable import Sleep
@MainActor
final class FocusSessionControllerTests: XCTestCase {
    func testSelectingApplicationStartsInactiveFocus() {
        let target = FocusApplicationTarget(bundleIdentifier: "com.example.agent", displayName: "Agent")
        let sleepController = FocusSleepPolicyControllerSpy()
        let controller = makeController(target: target, hidesOtherApplications: false,
            workspace: FocusWorkspaceSpy(targetApplication: runningApplication(101, target.bundleIdentifier)),
            powerMonitor: FocusPowerMonitorSpy(), sleepController: sleepController)
        controller.selectedTargetDidChange(target)
        XCTAssertTrue(controller.isActive)
        XCTAssertEqual(sleepController.setPolicies, [.preventSystemSleep])
    }
    func testExplicitSelectionActivatesTargetAndOptionallyHidesOtherApplications() {
        let target = FocusApplicationTarget(bundleIdentifier: "com.example.agent", displayName: "Agent")
        let targetApp = runningApplication(101, target.bundleIdentifier)
        let otherApp = runningApplication(202, "com.example.browser")
        let workspace = FocusWorkspaceSpy(targetApplication: targetApp, regularApplications: [otherApp])
        let powerMonitor = FocusPowerMonitorSpy(), sleepController = FocusSleepPolicyControllerSpy()
        let controller = makeController(target: target, hidesOtherApplications: true, workspace: workspace, powerMonitor: powerMonitor, sleepController: sleepController)
        controller.selectedTargetDidChange(target)
        XCTAssertTrue(controller.isActive)
        XCTAssertTrue(workspace.activatedApplications.isEmpty)
        XCTAssertEqual(workspace.hiddenApplications, [otherApp])
        XCTAssertEqual(powerMonitor.startCount, 1)
        XCTAssertEqual(sleepController.setPolicies, [.preventSystemSleep])
    }

    func testStoppingFocusRestoresOnlyApplicationsHiddenByFocus() {
        let target = FocusApplicationTarget(bundleIdentifier: "com.example.agent", displayName: "Agent")
        let targetApp = runningApplication(101, target.bundleIdentifier)
        let hiddenBefore = runningApplication(202, "com.example.hidden", hidden: true)
        let hiddenByFocus = runningApplication(303, "com.example.browser")
        let workspace = FocusWorkspaceSpy(targetApplication: targetApp, regularApplications: [hiddenBefore, hiddenByFocus])
        let powerMonitor = FocusPowerMonitorSpy(), sleepController = FocusSleepPolicyControllerSpy()
        let controller = makeController(target: target, hidesOtherApplications: true, workspace: workspace, powerMonitor: powerMonitor, sleepController: sleepController)
        controller.synchronize(with: .preventSystemSleep)
        controller.synchronize(with: .allowSystemSleep)
        XCTAssertEqual(workspace.hiddenApplications, [hiddenByFocus])
        XCTAssertEqual(workspace.unhiddenApplications, [hiddenByFocus])
        XCTAssertEqual(powerMonitor.stopCount, 1)
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(sleepController.setPolicies, [.preventSystemSleep, .allowSystemSleep])
    }

    func testBatteryFloorEndsFocusAndReleasesKeepAwakePolicy() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let markerURL = root.appendingPathComponent(".sleep-focus.json")
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { trashTemporaryDirectory(root) }
        let target = FocusApplicationTarget(
            bundleIdentifier: "com.example.agent", displayName: "Doppler",
            dopplerInstanceApplicationsRootPath: root.path
        )
        let targetApp = runningApplication(101, target.bundleIdentifier)
        let workspace = FocusWorkspaceSpy(targetApplication: targetApp)
        let powerMonitor = FocusPowerMonitorSpy(status: FocusPowerStatus(source: .battery, batteryPercentage: 20, isLowBatteryWarning: false))
        let sleepController = FocusSleepPolicyControllerSpy()
        let controller = makeController(
            target: target, hidesOtherApplications: false, workspace: workspace,
            powerMonitor: powerMonitor, sleepController: sleepController,
            focusStateFileURL: markerURL
        )
        controller.synchronize(with: .preventSystemSleep)
        XCTAssertFalse(controller.isActive)
        XCTAssertFalse(FileManager.default.fileExists(atPath: markerURL.path))
        XCTAssertEqual(sleepController.setPolicies, [.preventSystemSleep, .allowSystemSleep])
    }

    func testFocusDoesNotStartWhenSelectedTargetIsNotRunning() {
        let target = FocusApplicationTarget(bundleIdentifier: "com.example.agent", displayName: "Agent")
        let workspace = FocusWorkspaceSpy(targetApplication: nil)
        let powerMonitor = FocusPowerMonitorSpy(), sleepController = FocusSleepPolicyControllerSpy()
        let controller = makeController(target: target, hidesOtherApplications: true, workspace: workspace, powerMonitor: powerMonitor, sleepController: sleepController)
        controller.synchronize(with: .preventSystemSleep)
        XCTAssertFalse(controller.isActive)
        XCTAssertTrue(workspace.activatedApplications.isEmpty)
        XCTAssertTrue(workspace.hiddenApplications.isEmpty)
        XCTAssertEqual(powerMonitor.startCount, 0)
        XCTAssertTrue(sleepController.setPolicies.isEmpty)
    }

    func testDopplerFocusKeepsInstanceApplicationsVisibleAsOneGroup() {
        let firstPath = "/Applications/Doppler/Instances/one/Applications/first.app"
        let secondPath = "/Applications/Doppler/Instances/two/Applications/second.app"
        let target = FocusApplicationTarget(
            bundleIdentifier: "com.example.agent",
            displayName: "Doppler",
            bundleIdentifiers: ["com.example.agent"],
            applicationPaths: [firstPath, secondPath],
            dopplerInstanceApplicationsRootPath: "/Applications/Doppler/Instances"
        )
        let firstApplication = runningApplication(101, "com.example.agent", firstPath)
        let secondApplication = runningApplication(102, "com.example.agent", secondPath)
        let unrelatedCopy = runningApplication(103, "com.example.agent", "/Applications/Example.app")
        let workspace = FocusWorkspaceSpy(
            targetApplication: firstApplication,
            targetApplications: [secondApplication],
            regularApplications: [firstApplication, secondApplication, unrelatedCopy]
        )
        let controller = makeController(
            target: target,
            hidesOtherApplications: true,
            workspace: workspace,
            powerMonitor: FocusPowerMonitorSpy()
        )

        controller.selectedTargetDidChange(target)
        controller.synchronize(with: .preventSystemSleep)
        XCTAssertTrue(workspace.activatedApplications.isEmpty)
        XCTAssertEqual(workspace.hiddenApplications, [unrelatedCopy])
    }

    func testNewDopplerInstanceLaunchDuringFocusIsIncludedInGroup() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sleep-focus-\(UUID().uuidString)", isDirectory: true)
        defer { trashTemporaryDirectory(root) }
        let first = runningApplication(101, "com.example.first", root
            .appendingPathComponent("one/Applications/slot/First.app").path)
        let newlyLaunched = runningApplication(102, "com.example.second", root
            .appendingPathComponent("two/Applications/slot/Second.app").path)
        try writeBundle(URL(fileURLWithPath: newlyLaunched.bundlePath),
                        identifier: newlyLaunched.bundleIdentifier, managed: true)
        let browser = runningApplication(201, "com.example.browser")
        let target = FocusApplicationTarget(
            bundleIdentifier: first.bundleIdentifier,
            displayName: "Doppler",
            bundleIdentifiers: [first.bundleIdentifier],
            applicationPaths: [first.bundlePath],
            dopplerInstanceApplicationsRootPath: root.path
        )
        let workspace = FocusWorkspaceSpy(
            targetApplication: first,
            regularApplications: [first, browser]
        )
        let controller = makeController(
            target: target,
            hidesOtherApplications: true,
            workspace: workspace,
            powerMonitor: FocusPowerMonitorSpy()
        )

        controller.synchronize(with: .preventSystemSleep)
        workspace.targetApplications = [newlyLaunched]
        workspace.availableRegularApplications.append(newlyLaunched)
        controller.applicationDidLaunch(
            bundleIdentifier: newlyLaunched.bundleIdentifier,
            applicationPath: newlyLaunched.bundlePath
        )

        XCTAssertEqual(workspace.hiddenApplications, [browser])
    }

    func testDopplerProviderBuildsAPathScopedGroupFromInstanceBundles() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sleep-focus-\(UUID().uuidString)", isDirectory: true)
        defer { trashTemporaryDirectory(root) }
        XCTAssertNil(DopplerFocusApplicationProvider.target(in: root))
        let first = root.appendingPathComponent("one/Applications/first/Agent One.app", isDirectory: true)
        let second = root.appendingPathComponent("two/Applications/second/Agent Two.app", isDirectory: true)
        let unrelated = root.appendingPathComponent("two/Applications/other/Other.app", isDirectory: true)
        let browser = root.appendingPathComponent("one/Browser/Application/Browser.app", isDirectory: true)
        let terminal = root.appendingPathComponent("two/terminal-app/Terminal.app", isDirectory: true)
        try writeBundle(first, identifier: "com.example.agent", managed: true)
        try writeBundle(second, identifier: "com.example.agent", managed: true)
        try writeBundle(unrelated, identifier: "com.example.other", managed: false)
        try writeBundle(browser, identifier: "com.example.browser", managed: true)
        try writeBundle(terminal, identifier: "com.example.terminal", managed: true)
        let target = DopplerFocusApplicationProvider.target(in: root)
        XCTAssertEqual(target?.bundleIdentifier, "com.example.agent")
        XCTAssertEqual(target?.displayName, "Doppler")
        XCTAssertEqual(target?.bundleIdentifiers, ["com.example.agent", "com.example.browser", "com.example.other", "com.example.terminal"])
        XCTAssertEqual(target?.applicationPaths, [first.path, second.path, unrelated.path, browser.path, terminal.path].sorted())
        XCTAssertEqual(target?.dopplerInstanceApplicationsRootPath, root.path)
        let launchedDuringFocus = root.appendingPathComponent("two/Applications/new/Future App.app")
        try writeBundle(launchedDuringFocus, identifier: "com.example.future", managed: false)
        XCTAssertTrue(target?.matches(
            bundleIdentifier: "com.example.future", applicationPath: launchedDuringFocus.path
        ) == true)
        XCTAssertFalse(target?.matches(
            bundleIdentifier: "com.example.outside",
            applicationPath: root.appendingPathComponent("one/Cache/Outside.app").path
        ) ?? true)
    }
    func testTargetActivationAndUnrelatedLaunchRequietApplications() {
        let target = FocusApplicationTarget(bundleIdentifier: "com.example.agent", displayName: "Agent")
        let targetApp = runningApplication(101, target.bundleIdentifier)
        let otherApp = runningApplication(202, "com.example.browser")
        let workspace = FocusWorkspaceSpy(targetApplication: targetApp, regularApplications: [otherApp])
        let controller = makeController(
            target: target, hidesOtherApplications: true,
            workspace: workspace, powerMonitor: FocusPowerMonitorSpy()
        )

        controller.synchronize(with: .preventSystemSleep)
        workspace.availableRegularApplications.append(runningApplication(203, "com.example.editor"))
        controller.applicationDidActivate(bundleIdentifier: target.bundleIdentifier, applicationPath: "")
        let launchedApp = runningApplication(204, "com.example.player")
        workspace.availableRegularApplications.append(launchedApp)
        controller.applicationDidLaunch(bundleIdentifier: launchedApp.bundleIdentifier, applicationPath: launchedApp.bundlePath)

        XCTAssertEqual(workspace.hiddenApplications.map(\.bundleIdentifier), ["com.example.browser", "com.example.editor", "com.example.player"])
    }

    func testSeriousAndCriticalThermalsReleaseKeepAwake() {
        for thermalState in [ProcessInfo.ThermalState.serious, .critical] {
            let target = FocusApplicationTarget(bundleIdentifier: "com.example.agent", displayName: "Agent")
            let sleepController = FocusSleepPolicyControllerSpy()
            let thermalProcessInfo = ProcessInfoThermalSpy()
            let controller = makeController(
                target: target, hidesOtherApplications: false,
                workspace: FocusWorkspaceSpy(targetApplication: runningApplication(101, target.bundleIdentifier)),
                powerMonitor: FocusPowerMonitorSpy(status: FocusPowerStatus(source: .external, batteryPercentage: nil, isLowBatteryWarning: false)),
                sleepController: sleepController, processInfo: thermalProcessInfo
            )

            controller.synchronize(with: .preventSystemSleep)
            XCTAssertEqual(sleepController.setPolicies, [.preventSystemSleep])

            thermalProcessInfo.stubbedThermalState = thermalState
            NotificationCenter.default.post(name: ProcessInfo.thermalStateDidChangeNotification, object: thermalProcessInfo)
            XCTAssertEqual(sleepController.setPolicies, [.preventSystemSleep, .allowSystemSleep])
            XCTAssertFalse(controller.isActive)
        }
    }

    func testLowPowerModeOnBatteryKeepsSessionActive() {
        let target = FocusApplicationTarget(bundleIdentifier: "com.example.agent", displayName: "Agent")
        let sleepController = FocusSleepPolicyControllerSpy()
        let processInfoSpy = ProcessInfoThermalSpy()
        let controller = makeController(
            target: target, hidesOtherApplications: false,
            workspace: FocusWorkspaceSpy(targetApplication: runningApplication(101, target.bundleIdentifier)),
            powerMonitor: FocusPowerMonitorSpy(status: FocusPowerStatus(source: .battery, batteryPercentage: 80, isLowBatteryWarning: false)),
            sleepController: sleepController, processInfo: processInfoSpy
        )

        controller.synchronize(with: .preventSystemSleep)
        XCTAssertEqual(sleepController.setPolicies, [.preventSystemSleep])

        processInfoSpy.stubbedIsLowPowerModeEnabled = true
        NotificationCenter.default.post(name: NSNotification.Name.NSProcessInfoPowerStateDidChange, object: nil)
        XCTAssertEqual(sleepController.setPolicies, [.preventSystemSleep])
        XCTAssertTrue(controller.isActive)
    }

    func testFocusPublishesDopplerStateAndPreservesTelegram() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let markerURL = root.appendingPathComponent(".sleep-focus.json")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { trashTemporaryDirectory(root) }
        let target = FocusApplicationTarget(
            bundleIdentifier: "com.example.agent", displayName: "Doppler",
            dopplerInstanceApplicationsRootPath: root.path
        )
        let targetApp = runningApplication(101, target.bundleIdentifier)
        let telegramApp = runningApplication(102, "ru.keepcoder.Telegram")
        let browserApp = runningApplication(103, "com.example.browser")
        let workspace = FocusWorkspaceSpy(targetApplication: targetApp, regularApplications: [telegramApp, browserApp])
        let controller = makeController(
            target: target, hidesOtherApplications: true,
            workspace: workspace, powerMonitor: FocusPowerMonitorSpy(),
            focusStateFileURL: markerURL
        )

        controller.synchronize(with: .preventSystemSleep)
        let marker = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: markerURL)) as? [String: Any])
        XCTAssertEqual(marker["active"] as? Bool, true)
        XCTAssertEqual(marker["processIdentifier"] as? Int, Int(ProcessInfo.processInfo.processIdentifier))
        XCTAssertEqual(marker["bundleIdentifier"] as? String, Bundle.main.bundleIdentifier)
        XCTAssertEqual(workspace.hiddenApplications, [browserApp])
        XCTAssertFalse(workspace.hiddenApplications.contains(telegramApp))
        controller.synchronize(with: .allowSystemSleep)
        XCTAssertFalse(FileManager.default.fileExists(atPath: markerURL.path))
    }

    func testLowBatteryWarningReleasesKeepAwake() {
        let target = FocusApplicationTarget(bundleIdentifier: "com.example.agent", displayName: "Agent")
        let controller = makeController(
            target: target, hidesOtherApplications: false,
            workspace: FocusWorkspaceSpy(targetApplication: runningApplication(101, target.bundleIdentifier)),
            powerMonitor: FocusPowerMonitorSpy(status: FocusPowerStatus(source: .battery, batteryPercentage: 40, isLowBatteryWarning: true)),
            sleepController: FocusSleepPolicyControllerSpy()
        )
        controller.synchronize(with: .preventSystemSleep)
        XCTAssertFalse(controller.isActive)
    }

    private func trashTemporaryDirectory(_ url: URL) {
        let process = Process()
        let helper = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/doppler/agent-bin/agent-trash")
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        let command = FileManager.default.isExecutableFile(atPath: helper.path) ? helper.path : "agent-trash"
        process.arguments = [command, url.path]
        do { try process.run(); process.waitUntilExit(); XCTAssertEqual(process.terminationStatus, 0) }
        catch { XCTFail("Temporary directory retained: \(error)") }
    }
    private func writeBundle(_ url: URL, identifier: String, managed: Bool) throws {
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": identifier, "DoppelManagedApplication": managed]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
    }

    private func makeController(
        target: FocusApplicationTarget, hidesOtherApplications: Bool,
        workspace: FocusWorkspaceSpy, powerMonitor: FocusPowerMonitorSpy,
        sleepController: FocusSleepPolicyControllerSpy = FocusSleepPolicyControllerSpy(),
        processInfo: ProcessInfo = .processInfo,
        focusStateFileURL: URL? = nil
    ) -> FocusSessionController {
        FocusSessionController(
            sleepController: sleepController, targetStore: FocusTargetStoreSpy(selectedTarget: target),
            energySettings: FocusEnergySettingsSpy(hidesOtherApplications: hidesOtherApplications),
            workspace: workspace, throttler: FocusProcessThrottlerSpy(), powerMonitor: powerMonitor,
            processInfo: processInfo, focusStateFileURL: focusStateFileURL, focusNotificationCenter: nil
        )
    }

    private func runningApplication(
        _ pid: Int32, _ bundleIdentifier: String, _ path: String = "", hidden: Bool = false
    ) -> FocusRunningApplication {
        FocusRunningApplication(processIdentifier: pid, bundleIdentifier: bundleIdentifier, bundlePath: path, isHidden: hidden)
    }
}

private final class ProcessInfoThermalSpy: ProcessInfo, @unchecked Sendable {
    var stubbedThermalState: ProcessInfo.ThermalState = .nominal
    var stubbedIsLowPowerModeEnabled = false
    override var thermalState: ProcessInfo.ThermalState { stubbedThermalState }
    override var isLowPowerModeEnabled: Bool { stubbedIsLowPowerModeEnabled }
}

private final class FocusTargetStoreSpy: FocusApplicationTargetStoring {
    var selectedTarget: FocusApplicationTarget?
    init(selectedTarget: FocusApplicationTarget?) { self.selectedTarget = selectedTarget }
}

private final class FocusEnergySettingsSpy: FocusEnergySettingsStoring {
    var hidesOtherApplications: Bool
    init(hidesOtherApplications: Bool) { self.hidesOtherApplications = hidesOtherApplications }
}

@MainActor
private final class FocusWorkspaceSpy: FocusApplicationWorkspaceManaging {
    var targetApplication: FocusRunningApplication?
    var targetApplications: [FocusRunningApplication]
    var availableRegularApplications: [FocusRunningApplication]
    private(set) var activatedApplications: [FocusRunningApplication] = []
    private(set) var hiddenApplications: [FocusRunningApplication] = []
    private(set) var unhiddenApplications: [FocusRunningApplication] = []

    init(targetApplication: FocusRunningApplication?, targetApplications: [FocusRunningApplication] = [], regularApplications: [FocusRunningApplication] = []) {
        self.targetApplication = targetApplication
        self.targetApplications = targetApplications
        self.availableRegularApplications = regularApplications
    }

    func runningApplications(matching target: FocusApplicationTarget) -> [FocusRunningApplication] {
        ([targetApplication].compactMap { $0 } + targetApplications).filter {
            target.matches(bundleIdentifier: $0.bundleIdentifier, applicationPath: $0.bundlePath)
        }
    }

    func regularApplications() -> [FocusRunningApplication] { availableRegularApplications }
    func activate(_ application: FocusRunningApplication) { activatedApplications.append(application) }
    func hide(_ application: FocusRunningApplication) -> Bool { hiddenApplications.append(application); return true }
    func unhide(_ application: FocusRunningApplication) -> Bool { unhiddenApplications.append(application); return true }
}

private final class FocusPowerMonitorSpy: FocusPowerMonitoring {
    var status: FocusPowerStatus
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private var handler: (() -> Void)?

    init(status: FocusPowerStatus = FocusPowerStatus(source: .external, batteryPercentage: nil, isLowBatteryWarning: false)) {
        self.status = status
    }

    func currentStatus() -> FocusPowerStatus { status }
    func start(handler: @escaping () -> Void) { startCount += 1; self.handler = handler }
    func stop() { stopCount += 1; handler = nil }
}

@MainActor
private final class FocusSleepPolicyControllerSpy: SleepPolicyControlling {
    private(set) var setPolicies: [SleepPolicy] = []
    func currentPolicy(completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void) { completion(.success(.allowSystemSleep)) }
    func setPolicy(_ policy: SleepPolicy, completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void) {
        setPolicies.append(policy)
        completion(.success(policy))
    }
}
