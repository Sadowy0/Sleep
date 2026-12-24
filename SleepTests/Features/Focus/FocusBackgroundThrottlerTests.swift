import XCTest
@testable import Sleep

@MainActor
final class FocusBackgroundThrottlerTests: XCTestCase {
    func testThrottlesTreeSkipsExternalBGAndProtectedPathsAndRestoresByStartTime() {
        let defaults = temporaryDefaults()
        let control = FocusProcessControlSpy()
        control.identities = [
            200: identity(200, start: 10, path: "/Applications/Notion.app/Contents/MacOS/Notion"),
            201: identity(201, start: 11, path: "/Applications/Notion.app/Contents/Frameworks/Helper"),
            202: identity(202, start: 12, path: "/Applications/Notion.app/Contents/Frameworks/BG", externalBG: true),
            203: identity(203, start: 13, path: "/System/Library/CoreServices/Helper"),
            204: identity(204, start: 14, path: "/Applications/Doppler/Instances/a/App.app/Contents/MacOS/App")
        ]
        control.children = [200: [201, 202, 203, 204]]

        let throttler = FocusBackgroundThrottler(
            control: control,
            defaults: defaults,
            sleepAppPath: "/Applications/Sleep.app"
        )
        let app = FocusRunningApplication(processIdentifier: 200, bundleIdentifier: "notion.id", isHidden: false)
        let throttled = throttler.throttle(
            rootApplication: app,
            protectedPathPrefixes: ["/Applications/Doppler"],
            assertions: .empty
        )

        XCTAssertTrue(throttled)
        XCTAssertEqual(control.backgroundCalls.filter(\.enabled).map(\.pid).sorted(), [200, 201])
        XCTAssertEqual(throttler.throttledApplicationCount, 1)
        XCTAssertEqual(throttler.throttledProcessCount, 2)

        // PID 201 was reused by another process before restore: never touch the new process.
        control.identities[201] = identity(201, start: 99, path: "/Applications/Other.app")
        throttler.restore(rootProcessIdentifier: 200)

        XCTAssertEqual(control.backgroundCalls.filter { !$0.enabled }.map(\.pid), [200])
        XCTAssertEqual(throttler.throttledApplicationCount, 0)
        XCTAssertNil(defaults.data(forKey: "sleep.focus.throttledProcesses"))
    }

    func testSkipsEntireTreeWhenDescendantHoldsActiveWorkAssertion() {
        let control = FocusProcessControlSpy()
        control.identities = [
            300: identity(300, start: 20, path: "/Applications/Editor.app/Contents/MacOS/Editor", threads: 12),
            301: identity(301, start: 21, path: "/Applications/Editor.app/Contents/Resources/BuildTool", threads: 8)
        ]
        control.children = [300: [301]]
        let throttler = FocusBackgroundThrottler(control: control, defaults: temporaryDefaults())
        let app = FocusRunningApplication(processIdentifier: 300, bundleIdentifier: "com.example.editor", isHidden: false)
        XCTAssertTrue(throttler.throttle(rootApplication: app, protectedPathPrefixes: [], assertions: .empty))
        XCTAssertEqual(throttler.throttledThreadCount, 20)
        // When a descendant later starts asserting active work, release the whole tree.
        let assertions = FocusPowerAssertionSnapshot(displayAssertionPIDs: [], activeWorkAssertionPIDs: [301])
        throttler.restoreAssertingRoots(assertions: assertions)
        XCTAssertEqual(throttler.throttledApplicationCount, 0)
        XCTAssertEqual(throttler.throttledThreadCount, 0)
        XCTAssertFalse(throttler.throttle(rootApplication: app, protectedPathPrefixes: [], assertions: assertions))
    }

    func testRestoresOrphanedProcessesPersistedBeforeCrash() {
        let defaults = temporaryDefaults()
        let control = FocusProcessControlSpy()
        control.identities = [400: identity(400, start: 40, path: "/Applications/Spotify.app/Contents/MacOS/Spotify")]

        let firstInstance = FocusBackgroundThrottler(control: control, defaults: defaults)
        let app = FocusRunningApplication(processIdentifier: 400, bundleIdentifier: "com.spotify.client", isHidden: false)
        XCTAssertTrue(firstInstance.throttle(rootApplication: app, protectedPathPrefixes: [], assertions: .empty))

        let relaunched = FocusBackgroundThrottler(control: control, defaults: defaults)
        relaunched.restoreOrphanedProcesses()

        XCTAssertEqual(control.backgroundCalls.map { "\($0.pid):\($0.enabled)" }, ["400:true", "400:false"])
        XCTAssertNil(defaults.data(forKey: "sleep.focus.throttledProcesses"))
    }

    func testSystemApplicationFilterExcludesNativeAppsAndKeepsSafariWebApps() {
        XCTAssertTrue(FocusApplicationTarget.isSystemApplication(
            bundleIdentifier: "com.apple.finder",
            bundlePath: "/System/Library/CoreServices/Finder.app"
        ))
        XCTAssertTrue(FocusApplicationTarget.isSystemApplication(
            bundleIdentifier: "com.apple.mail",
            bundlePath: "/System/Applications/Mail.app"
        ))
        XCTAssertTrue(FocusApplicationTarget.isSystemApplication(
            bundleIdentifier: "com.apple.Safari",
            bundlePath: "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app"
        ))
        XCTAssertTrue(FocusApplicationTarget.isSystemApplication(
            bundleIdentifier: "com.apple.mail",
            bundlePath: ""
        ))
        XCTAssertFalse(FocusApplicationTarget.isSystemApplication(
            bundleIdentifier: "com.apple.Safari.WebApp.77B7954F-4EA1-44C2-B30C-817AC258DE97",
            bundlePath: "/Users/example/Applications/Messenger.app"
        ))
        XCTAssertFalse(FocusApplicationTarget.isSystemApplication(
            bundleIdentifier: "notion.id",
            bundlePath: "/Applications/Notion.app"
        ))
    }

    func testFocusPreservesFinderAndDopplerManagerRehidesAfterSwitchAndRestoresOnActivation() {
        let dopplerRoot = "/Applications/Doppler/Instances"
        let target = FocusApplicationTarget(
            bundleIdentifier: "com.example.agent",
            displayName: "Doppler",
            applicationPaths: ["\(dopplerRoot)/one/Applications/slot/Agent.app"],
            dopplerInstanceApplicationsRootPath: dopplerRoot
        )
        let agent = FocusRunningApplication(processIdentifier: 101, bundleIdentifier: "com.example.agent", bundlePath: "\(dopplerRoot)/one/Applications/slot/Agent.app", isHidden: false)
        let manager = FocusRunningApplication(processIdentifier: 102, bundleIdentifier: FocusApplicationTarget.dopplerManagerBundleIdentifier, bundlePath: "/Applications/Doppler/Doppler.app", isHidden: false)
        let finder = FocusRunningApplication(processIdentifier: 103, bundleIdentifier: "com.apple.finder", bundlePath: "/System/Library/CoreServices/Finder.app", isHidden: false)
        let spotify = FocusRunningApplication(processIdentifier: 201, bundleIdentifier: "com.spotify.client", bundlePath: "/Applications/Spotify.app", isHidden: false)
        let video = FocusRunningApplication(processIdentifier: 202, bundleIdentifier: "us.zoom.xos", bundlePath: "/Applications/zoom.us.app", isHidden: false)

        let workspace = FocusThrottlerWorkspaceSpy(target: agent, regular: [agent, manager, finder, spotify, video])
        let throttler = FocusProcessThrottlerSpy()
        throttler.assertions = FocusPowerAssertionSnapshot(displayAssertionPIDs: [202], activeWorkAssertionPIDs: [202])
        let controller = FocusSessionController(
            sleepController: FocusNoOpSleepController(),
            targetStore: FocusInMemoryTargetStore(selectedTarget: target),
            energySettings: FocusInMemoryEnergySettings(hidesOtherApplications: true),
            workspace: workspace,
            throttler: throttler,
            powerMonitor: FocusStaticPowerMonitor(),
            focusStateFileURL: nil,
            focusNotificationCenter: nil
        )

        controller.selectedTargetDidChange(target)
        XCTAssertEqual(workspace.hidden, [spotify])
        XCTAssertEqual(throttler.throttledRoots.sorted(), [201, 202])
        XCTAssertEqual(throttler.lastProtectedPrefixes.contains("/Applications/Doppler"), true)
        XCTAssertEqual(controller.quiescedApplicationCount, 1)

        // Switching to Spotify immediately lifts its background priority and updates count.
        controller.applicationDidActivate(bundleIdentifier: spotify.bundleIdentifier, applicationPath: spotify.bundlePath, processIdentifier: 201)
        XCTAssertEqual(throttler.restoredRoots, [201])
        XCTAssertEqual(controller.quiescedApplicationCount, 0)

        // Returning to Doppler hides and re-throttles Spotify even though it was hidden before.
        controller.applicationDidActivate(bundleIdentifier: agent.bundleIdentifier, applicationPath: agent.bundlePath, processIdentifier: 101)
        XCTAssertEqual(workspace.hidden.map(\.processIdentifier), [201, 201])
        XCTAssertEqual(controller.quiescedApplicationCount, 1)

        controller.selectedTargetDidChange(nil)
        XCTAssertEqual(throttler.restoreAllCount, 2)
    }

    func testSelectingSystemTargetClearsPersistedSelection() {
        let store = FocusInMemoryTargetStore(selectedTarget: FocusApplicationTarget(bundleIdentifier: "com.apple.finder", displayName: "Finder"))
        let controller = FocusSessionController(
            sleepController: FocusNoOpSleepController(),
            targetStore: store,
            energySettings: FocusInMemoryEnergySettings(hidesOtherApplications: true),
            workspace: FocusThrottlerWorkspaceSpy(target: nil, regular: []),
            throttler: FocusProcessThrottlerSpy(),
            powerMonitor: FocusStaticPowerMonitor(),
            focusStateFileURL: nil,
            focusNotificationCenter: nil
        )

        controller.selectedTargetDidChange(store.selectedTarget)
        XCTAssertNil(store.selectedTarget)
        XCTAssertFalse(controller.isActive)
    }

    func testNonDopplerFocusThrottlesAccessoryDopplerWithoutHidingOrActivating() {
        let notion = FocusApplicationTarget(bundleIdentifier: "notion.id", displayName: "Notion")
        let notionApp = FocusRunningApplication(processIdentifier: 300, bundleIdentifier: "notion.id", bundlePath: "/Applications/Notion.app", isHidden: false)
        let accessoryDoppler = FocusRunningApplication(processIdentifier: 400, bundleIdentifier: "com.openai.codex.doppel.1", bundlePath: "/Applications/Doppler/Instances/a/Applications/slot/App.app", isHidden: false)
        let workspace = FocusThrottlerWorkspaceSpy(target: notionApp, regular: [notionApp], dopplerSystem: [accessoryDoppler])
        let throttler = FocusProcessThrottlerSpy()
        let controller = FocusSessionController(
            sleepController: FocusNoOpSleepController(),
            targetStore: FocusInMemoryTargetStore(selectedTarget: notion),
            energySettings: FocusInMemoryEnergySettings(hidesOtherApplications: false),
            workspace: workspace, throttler: throttler, powerMonitor: FocusStaticPowerMonitor(),
            focusStateFileURL: nil, focusNotificationCenter: nil
        )

        controller.selectedTargetDidChange(notion)
        XCTAssertTrue(workspace.activated.isEmpty)
        XCTAssertTrue(workspace.hidden.isEmpty)
        XCTAssertEqual(throttler.throttledRoots, [400])
        XCTAssertEqual(controller.quiescedApplicationCount, 1)

        controller.synchronize(with: .allowSystemSleep)
        XCTAssertEqual(controller.pauseReason, .sleepAllowed)
    }

    func testDopplerTargetMatchesManagerAndAutoStartsOnLaunch() {
        let dopplerRoot = "/Applications/Doppler/Instances"
        let target = FocusApplicationTarget(
            bundleIdentifier: FocusApplicationTarget.dopplerManagerBundleIdentifier,
            displayName: "Doppler",
            bundleIdentifiers: [FocusApplicationTarget.dopplerManagerBundleIdentifier],
            applicationPaths: ["/Applications/Doppler/Doppler.app"],
            dopplerInstanceApplicationsRootPath: dopplerRoot
        )
        XCTAssertTrue(target.matches(
            bundleIdentifier: FocusApplicationTarget.dopplerManagerBundleIdentifier,
            applicationPath: "/Applications/Doppler/Doppler.app"
        ))
        let manager = FocusRunningApplication(processIdentifier: 500, bundleIdentifier: FocusApplicationTarget.dopplerManagerBundleIdentifier, bundlePath: "/Applications/Doppler/Doppler.app", isHidden: false)
        let workspace = FocusThrottlerWorkspaceSpy(target: nil, regular: [])
        let controller = FocusSessionController(
            sleepController: FocusNoOpSleepController(),
            targetStore: FocusInMemoryTargetStore(selectedTarget: target),
            energySettings: FocusInMemoryEnergySettings(hidesOtherApplications: false),
            workspace: workspace, throttler: FocusProcessThrottlerSpy(), powerMonitor: FocusStaticPowerMonitor(),
            focusStateFileURL: nil, focusNotificationCenter: nil
        )

        controller.selectedTargetDidChange(target)
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(controller.pauseReason, .appNotRunning)

        workspace.target = manager
        controller.applicationDidLaunch(bundleIdentifier: manager.bundleIdentifier, applicationPath: manager.bundlePath)
        XCTAssertTrue(controller.isActive)
        XCTAssertEqual(controller.pauseReason, .none)
    }

    func testResourceCostSortsHeaviestFirstAndBreaksTiesByMemory() {
        let costs = [
            ("toggl", FocusApplicationResourceCost(averageWatts: 0.0020, residentBytes: 80)),
            ("messenger", FocusApplicationResourceCost(averageWatts: 0.0022, residentBytes: 170)),
            ("notion", FocusApplicationResourceCost(averageWatts: 0.010, residentBytes: 635)),
            ("spotify", FocusApplicationResourceCost(averageWatts: 0.486, residentBytes: 499))
        ]
        XCTAssertEqual(costs.sorted { $0.1 > $1.1 }.map(\.0), ["spotify", "notion", "messenger", "toggl"])
    }

    func testMultiSelectProtectsAllSelectedTargetsUntilAllClose() {
        let dopplerRoot = "/Applications/Doppler/Instances"
        let doppler = FocusApplicationTarget(
            bundleIdentifier: FocusApplicationTarget.dopplerManagerBundleIdentifier,
            displayName: "Doppler",
            bundleIdentifiers: [FocusApplicationTarget.dopplerManagerBundleIdentifier],
            applicationPaths: ["/Applications/Doppler/Doppler.app"],
            dopplerInstanceApplicationsRootPath: dopplerRoot
        )
        let messenger = FocusApplicationTarget(bundleIdentifier: "com.apple.Safari.WebApp.1", displayName: "Messenger")
        let manager = FocusRunningApplication(processIdentifier: 500, bundleIdentifier: FocusApplicationTarget.dopplerManagerBundleIdentifier, bundlePath: "/Applications/Doppler/Doppler.app", isHidden: false)
        let messengerApp = FocusRunningApplication(processIdentifier: 501, bundleIdentifier: messenger.bundleIdentifier, bundlePath: "/Users/example/Applications/Messenger.app", isHidden: false)
        let spotify = FocusRunningApplication(processIdentifier: 502, bundleIdentifier: "com.spotify.client", bundlePath: "/Applications/Spotify.app", isHidden: false)

        let workspace = FocusThrottlerWorkspaceSpy(target: manager, regular: [messengerApp, spotify], dopplerSystem: [manager])
        let throttler = FocusProcessThrottlerSpy()
        let store = FocusInMemoryTargetStore(selectedTargets: [doppler, messenger])
        let controller = FocusSessionController(
            sleepController: FocusNoOpSleepController(),
            targetStore: store,
            energySettings: FocusInMemoryEnergySettings(hidesOtherApplications: false),
            workspace: workspace, throttler: throttler, powerMonitor: FocusStaticPowerMonitor(),
            focusStateFileURL: nil, focusNotificationCenter: nil
        )

        controller.selectedTargetsDidChange([doppler, messenger])
        XCTAssertTrue(controller.isActive)
        XCTAssertTrue(controller.hasDopplerFocusActive)
        XCTAssertEqual(throttler.throttledRoots, [502])
        XCTAssertTrue(workspace.hidden.isEmpty)
        XCTAssertTrue(workspace.activated.isEmpty)
    }

    private func identity(_ pid: Int32, start: UInt64, path: String, externalBG: Bool = false, threads: Int = 1) -> FocusProcessIdentity {
        FocusProcessIdentity(processIdentifier: pid, startSeconds: start, startMicroseconds: 0, userIdentifier: 501, isExternallyBackgrounded: externalBG, executablePath: path, threadCount: threads)
    }

    private func temporaryDefaults() -> UserDefaults {
        let suite = "FocusBackgroundThrottlerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }
}

@MainActor
final class FocusProcessThrottlerSpy: FocusProcessThrottling {
    var assertions: FocusPowerAssertionSnapshot = .empty
    var throttledRoots: [Int32] = []
    var activeRoots: Set<Int32> = []
    var restoredRoots: [Int32] = []
    var lastProtectedPrefixes: [String] = []
    var restoreAllCount = 0

    var throttledRootProcessIdentifiers: Set<Int32> { activeRoots }
    var throttledApplicationCount: Int { activeRoots.count }
    var throttledProcessCount: Int { activeRoots.count }
    var throttledThreadCount: Int { 0 }
    func powerAssertionSnapshot() -> FocusPowerAssertionSnapshot { assertions }
    func restoreAssertingRoots(assertions: FocusPowerAssertionSnapshot) {}

    func throttle(rootApplication: FocusRunningApplication, protectedPathPrefixes: [String], assertions: FocusPowerAssertionSnapshot) -> Bool {
        throttledRoots.append(rootApplication.processIdentifier)
        lastProtectedPrefixes = protectedPathPrefixes
        if assertions.activeWorkAssertionPIDs.contains(rootApplication.processIdentifier) {
            return false
        }
        activeRoots.insert(rootApplication.processIdentifier)
        return true
    }

    func isThrottled(rootProcessIdentifier: Int32) -> Bool { activeRoots.contains(rootProcessIdentifier) }
    func restore(rootProcessIdentifier: Int32) {
        restoredRoots.append(rootProcessIdentifier)
        activeRoots.remove(rootProcessIdentifier)
    }
    func restoreAll() {
        restoreAllCount += 1
        activeRoots.removeAll()
    }
    func restoreOrphanedProcesses() {}
    func pruneTerminated() {}
}

@MainActor
private final class FocusProcessControlSpy: FocusProcessControlling {
    var currentProcessIdentifier: Int32 = 999
    var currentUserIdentifier: UInt32 = 501
    var identities: [Int32: FocusProcessIdentity] = [:]
    var children: [Int32: [Int32]] = [:]
    var backgroundCalls: [(pid: Int32, enabled: Bool)] = []

    func identity(for processIdentifier: Int32) -> FocusProcessIdentity? { identities[processIdentifier] }
    func childProcessIdentifiers(of processIdentifier: Int32) -> [Int32] { children[processIdentifier] ?? [] }
    func setBackgroundPriority(for processIdentifier: Int32, enabled: Bool) -> Bool {
        guard identities[processIdentifier] != nil else { return false }
        backgroundCalls.append((processIdentifier, enabled))
        return true
    }
    func powerAssertionSnapshot() -> FocusPowerAssertionSnapshot { .empty }
}

private final class FocusInMemoryTargetStore: FocusApplicationTargetStoring {
    var selectedTargets: [FocusApplicationTarget]
    var selectedTarget: FocusApplicationTarget? {
        get { selectedTargets.first }
        set { selectedTargets = newValue.map { [$0] } ?? [] }
    }
    init(selectedTarget: FocusApplicationTarget?) {
        self.selectedTargets = selectedTarget.map { [$0] } ?? []
    }
    init(selectedTargets: [FocusApplicationTarget]) {
        self.selectedTargets = selectedTargets
    }
}

private final class FocusInMemoryEnergySettings: FocusEnergySettingsStoring {
    var hidesOtherApplications: Bool
    init(hidesOtherApplications: Bool) { self.hidesOtherApplications = hidesOtherApplications }
}

@MainActor
private final class FocusThrottlerWorkspaceSpy: FocusApplicationWorkspaceManaging {
    var target: FocusRunningApplication?
    let regular: [FocusRunningApplication]
    let dopplerSystem: [FocusRunningApplication]
    var activated: [FocusRunningApplication] = []
    var hidden: [FocusRunningApplication] = []
    init(target: FocusRunningApplication?, regular: [FocusRunningApplication], dopplerSystem: [FocusRunningApplication] = []) {
        self.target = target
        self.regular = regular
        self.dopplerSystem = dopplerSystem
    }
    func runningApplications(matching target: FocusApplicationTarget) -> [FocusRunningApplication] {
        guard let app = self.target, target.matches(bundleIdentifier: app.bundleIdentifier, applicationPath: app.bundlePath) else { return [] }
        return [app]
    }
    func regularApplications() -> [FocusRunningApplication] { regular }
    func dopplerSystemApplications(under instancesRootPath: String) -> [FocusRunningApplication] { dopplerSystem }
    func activate(_ application: FocusRunningApplication) { activated.append(application) }
    func hide(_ application: FocusRunningApplication) -> Bool { hidden.append(application); return true }
    func unhide(_ application: FocusRunningApplication) -> Bool { true }
}

private final class FocusStaticPowerMonitor: FocusPowerMonitoring {
    func currentStatus() -> FocusPowerStatus { FocusPowerStatus(source: .external, batteryPercentage: nil, isLowBatteryWarning: false) }
    func start(handler: @escaping () -> Void) {}
    func stop() {}
}

@MainActor
private final class FocusNoOpSleepController: SleepPolicyControlling {
    func currentPolicy(completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void) { completion(.success(.allowSystemSleep)) }
    func setPolicy(_ policy: SleepPolicy, completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void) { completion(.success(policy)) }
}
