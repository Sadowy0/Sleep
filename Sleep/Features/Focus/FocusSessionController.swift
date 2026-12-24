import AppKit
import Foundation

/// Coordinates a single app-anchored focus session, quiescing inactive
/// background apps (App Nap + reversible Darwin background priority) without
/// terminating apps or changing global `disablesleep` policy.
@MainActor
final class FocusSessionController {
    private let sleepController: any SleepPolicyControlling
    private let targetStore: any FocusApplicationTargetStoring
    private let energySettings: any FocusEnergySettingsStoring
    private let workspace: any FocusApplicationWorkspaceManaging
    private let throttler: any FocusProcessThrottling
    private let powerMonitor: any FocusPowerMonitoring
    private let processInfo: ProcessInfo
    private let terminationGracePeriod: TimeInterval
    private let focusStateFileURL: URL?
    private let focusNotificationCenter: DistributedNotificationCenter?
    private let minimumBatteryPercentage = 20

    private var activeTargets: [FocusApplicationTarget] = []
    private var hiddenApplications: [Int32: FocusRunningApplication] = [:]
    private var terminationTask: Task<Void, Never>?
    private var thermalObserver: NSObjectProtocol?
    private var powerStateObserver: NSObjectProtocol?
    private var screenSleepObserver: NSObjectProtocol?
    private var screenWakeObserver: NSObjectProtocol?
    private var isMonitoringPower = false
    private var isScreensAsleep = false
    private var isKeepingAwake = false
    private var sweepTimer: Timer?
    private static let sweepInterval: TimeInterval = 30

    private(set) var pauseReason: FocusSessionPauseReason = .none
    var isActive: Bool { !activeTargets.isEmpty }
    var hasDopplerFocusActive: Bool { activeTargets.contains(where: \.isDopplerFocusTarget) }
    var quiescedApplicationCount: Int {
        guard isActive else { return 0 }
        return Set(hiddenApplications.keys).union(throttler.throttledRootProcessIdentifiers).count
    }
    var throttledProcessCount: Int { throttler.throttledProcessCount }
    var throttledThreadCount: Int { throttler.throttledThreadCount }
    var onPowerAssertionFailure: (@MainActor (Error) -> Void)?
    var onStateChange: (@MainActor () -> Void)?
    var currentPowerStatus: FocusPowerStatus { powerMonitor.currentStatus() }

    func hasRunningApplication(matching target: FocusApplicationTarget) -> Bool {
        !workspace.runningApplications(matching: target).isEmpty
    }

    init(
        sleepController: any SleepPolicyControlling,
        targetStore: any FocusApplicationTargetStoring,
        energySettings: any FocusEnergySettingsStoring,
        workspace: any FocusApplicationWorkspaceManaging = NSWorkspaceFocusApplicationWorkspace(),
        throttler: any FocusProcessThrottling = FocusBackgroundThrottler(),
        powerMonitor: any FocusPowerMonitoring = SystemFocusPowerMonitor(),
        processInfo: ProcessInfo = .processInfo,
        terminationGracePeriod: TimeInterval = 10,
        focusStateFileURL: URL? = DopplerFocusApplicationProvider.instancesURL
            .appendingPathComponent(".sleep-focus.json"),
        focusNotificationCenter: DistributedNotificationCenter? = .default()
    ) {
        self.sleepController = sleepController; self.targetStore = targetStore
        self.energySettings = energySettings; self.workspace = workspace
        self.throttler = throttler; self.powerMonitor = powerMonitor
        self.processInfo = processInfo
        self.terminationGracePeriod = terminationGracePeriod
        self.focusStateFileURL = focusStateFileURL
        self.focusNotificationCenter = focusNotificationCenter
        _ = processInfo.thermalState
        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: processInfo, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated { self.refreshSafetyState() }
        }
        powerStateObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated { self.refreshSafetyState() }
        }
        let ws = NSWorkspace.shared.notificationCenter
        screenSleepObserver = ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.isScreensAsleep = true; self?.sweepTimer?.invalidate(); self?.sweepTimer = nil }
        }
        screenWakeObserver = ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isScreensAsleep = false
                if self.isActive { self.quietOtherApplications(); self.startSweepTimerIfNeeded() }
            }
        }
    }

    isolated deinit {
        terminationTask?.cancel()
        sweepTimer?.invalidate()
        if let thermalObserver { NotificationCenter.default.removeObserver(thermalObserver) }
        if let powerStateObserver { NotificationCenter.default.removeObserver(powerStateObserver) }
        let ws = NSWorkspace.shared.notificationCenter
        if let screenSleepObserver { ws.removeObserver(screenSleepObserver) }
        if let screenWakeObserver { ws.removeObserver(screenWakeObserver) }
        powerMonitor.stop()
    }

    func restoreOrphanedResourcesIfInactive() {
        guard !isActive else { return }
        throttler.restoreOrphanedProcesses()
    }

    func synchronize(with policy: SleepPolicy) {
        switch policy {
        case .preventSystemSleep:
            guard !isKeepingAwake else { onStateChange?(); return }
            startSessionIfPossible()
        case .allowSystemSleep:
            stopSession(reason: targetStore.selectedTarget == nil ? .none : .sleepAllowed)
        }
    }

    func selectedTargetDidChange(_ target: FocusApplicationTarget?) {
        selectedTargetsDidChange(target.map { [$0] } ?? [])
    }

    func selectedTargetsDidChange(_ targets: [FocusApplicationTarget]) {
        stopSession(reason: .none)
        let cleaned = targets.filter { !$0.isSystemFocusTarget }
        if cleaned.count != targets.count { targetStore.selectedTargets = cleaned }
        guard !cleaned.isEmpty else { return }
        startSessionIfPossible()
    }

    func energySettingsDidChange() {
        guard !activeTargets.isEmpty else { return }
        if !energySettings.hidesOtherApplications { restoreHiddenApplications() }
        quietOtherApplications()
        onStateChange?()
    }

    func applicationDidTerminate(bundleIdentifier: String, applicationPath: String = "", processIdentifier: Int32? = nil) {
        guard !activeTargets.isEmpty else { return }
        if let processIdentifier {
            hiddenApplications.removeValue(forKey: processIdentifier)
        } else {
            hiddenApplications = hiddenApplications.filter {
                $0.value.bundleIdentifier != bundleIdentifier || $0.value.bundlePath != applicationPath
            }
        }
        throttler.pruneTerminated()
        guard matchesAnyTarget(activeTargets, bundleIdentifier: bundleIdentifier, applicationPath: applicationPath) else {
            onStateChange?(); return
        }
        let targetsSnapshot = activeTargets
        terminationTask?.cancel()
        terminationTask = Task { [weak self, targetsSnapshot] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: UInt64(self.terminationGracePeriod * 1_000_000_000))
            guard !Task.isCancelled, self.activeTargets == targetsSnapshot,
                  !self.hasAnyRunningApplication(matching: targetsSnapshot) else { return }
            self.endSessionAndAllowSleep()
        }
    }

    func applicationDidLaunch(bundleIdentifier: String, applicationPath: String = "") {
        guard !activeTargets.isEmpty else {
            guard pauseReason != .sleepAllowed,
                  matchesAnyTarget(targetStore.selectedTargets, bundleIdentifier: bundleIdentifier, applicationPath: applicationPath) else {
                return
            }
            startSessionIfPossible()
            return
        }
        if matchesAnyTarget(activeTargets, bundleIdentifier: bundleIdentifier, applicationPath: applicationPath) {
            terminationTask?.cancel()
            terminationTask = nil
        }
        let frontmost = workspace.frontmostApplication
        let excludePID: Int32? = (frontmost?.bundleIdentifier == bundleIdentifier
            && !matchesAnyTarget(activeTargets, bundleIdentifier: bundleIdentifier, applicationPath: applicationPath))
            ? frontmost?.processIdentifier
            : nil
        quietOtherApplications(excludingProcessIdentifier: excludePID)
        onStateChange?()
    }

    func applicationDidActivate(
        bundleIdentifier: String,
        applicationPath: String = "",
        processIdentifier: Int32? = nil
    ) {
        guard !activeTargets.isEmpty else { return }
        if matchesAnyTarget(activeTargets, bundleIdentifier: bundleIdentifier, applicationPath: applicationPath) {
            quietOtherApplications()
            onStateChange?()
            return
        }
        if let processIdentifier {
            hiddenApplications.removeValue(forKey: processIdentifier)
            throttler.restore(rootProcessIdentifier: processIdentifier)
            onStateChange?()
        }
    }

    private func startSessionIfPossible() {
        let rawTargets = targetStore.selectedTargets
        guard !rawTargets.isEmpty else { stopSession(reason: .none); return }
        let targets = rawTargets.filter { !$0.isSystemFocusTarget }
        if targets.count != rawTargets.count { targetStore.selectedTargets = targets }
        guard !targets.isEmpty else { stopSession(reason: .none); return }
        guard hasAnyRunningApplication(matching: targets) else {
            stopSession(reason: .appNotRunning)
            return
        }

        activeTargets = targets
        pauseReason = .none
        terminationTask?.cancel()
        terminationTask = nil
        sleepController.setPolicy(.preventSystemSleep) { [weak self] result in
            guard let self else { return }
            guard case .success = result else {
                if case .failure(let error) = result { self.onPowerAssertionFailure?(error) }
                self.stopSession(reason: .none)
                return
            }
            self.isKeepingAwake = true
            guard self.activeTargets == targets, self.hasAnyRunningApplication(matching: targets) else {
                self.stopSession(reason: .appNotRunning)
                return
            }
            self.quietOtherApplications()
            self.beginPowerMonitoringIfNeeded()
            self.startSweepTimerIfNeeded()
            self.refreshSafetyState()
            guard self.activeTargets == targets, self.isKeepingAwake else { return }
            self.broadcastFocusState(active: true, targets: targets)
            self.onStateChange?()
        }
    }

    private func stopSession(reason: FocusSessionPauseReason = .none) {
        terminationTask?.cancel()
        terminationTask = nil
        sweepTimer?.invalidate()
        sweepTimer = nil
        let stoppedTargets = activeTargets
        activeTargets.removeAll()
        pauseReason = reason
        restoreBackgroundApplications()
        broadcastFocusState(active: false, targets: stoppedTargets)
        if isMonitoringPower { powerMonitor.stop(); isMonitoringPower = false }
        onStateChange?()
        guard isKeepingAwake else { return }
        isKeepingAwake = false
        sleepController.setPolicy(.allowSystemSleep) { _ in }
    }

    private func startSweepTimerIfNeeded() {
        guard sweepTimer == nil, !isScreensAsleep else { return }
        let timer = Timer(timeInterval: Self.sweepInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isActive else { return }
                self.throttler.pruneTerminated()
                self.quietOtherApplications()
                self.onStateChange?()
            }
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        sweepTimer = timer
    }

    private func hasAnyRunningApplication(matching targets: [FocusApplicationTarget]) -> Bool {
        targets.contains { !workspace.runningApplications(matching: $0).isEmpty }
    }

    private func matchesAnyTarget(
        _ targets: [FocusApplicationTarget],
        bundleIdentifier: String,
        applicationPath: String
    ) -> Bool {
        targets.contains { $0.matches(bundleIdentifier: bundleIdentifier, applicationPath: applicationPath) }
    }

    private func broadcastFocusState(active: Bool, targets: [FocusApplicationTarget]) {
        let isDoppler = targets.contains(where: \.isDopplerFocusTarget)
            || targetStore.selectedTargets.contains(where: \.isDopplerFocusTarget)
        guard isDoppler || !active else { return }
        if let focusStateFileURL {
            if active {
                let marker: [String: Any] = [
                    "active": true, "timestamp": Date().timeIntervalSince1970,
                    "processIdentifier": Int(ProcessInfo.processInfo.processIdentifier),
                    "bundleIdentifier": Bundle.main.bundleIdentifier ?? ""
                ]
                if let data = try? JSONSerialization.data(withJSONObject: marker) {
                    try? data.write(to: focusStateFileURL, options: .atomic)
                }
            } else {
                try? FileManager.default.removeItem(at: focusStateFileURL)
            }
        }
        focusNotificationCenter?.postNotificationName(
            NSNotification.Name("io.github.sadowy0.sleep.focusChanged"),
            object: nil, userInfo: ["active": active], deliverImmediately: true
        )
    }

    private func quietOtherApplications(excludingProcessIdentifier: Int32? = nil) {
        guard !activeTargets.isEmpty else { return }
        var preservedBundleIdentifiers: Set<String> = [
            Bundle.main.bundleIdentifier ?? "", "com.apple.finder",
            "ru.keepcoder.Telegram", "com.tdesktop.Telegram"
        ]
        var protectedPathPrefixes: [String] = []
        let protectDoppler = hasDopplerFocusActive
        if protectDoppler {
            preservedBundleIdentifiers.insert(FocusApplicationTarget.dopplerManagerBundleIdentifier)
            protectedPathPrefixes.append("/Applications/Doppler")
        }
        for target in activeTargets {
            if let rootPath = target.dopplerInstanceApplicationsRootPath { protectedPathPrefixes.append(rootPath) }
            if let paths = target.applicationPaths { protectedPathPrefixes.append(contentsOf: paths) }
        }
        var candidatesByPID: [Int32: (app: FocusRunningApplication, allowHide: Bool)] = [:]
        for app in workspace.regularApplications() { candidatesByPID[app.processIdentifier] = (app, true) }
        if !protectDoppler {
            let rootPath = DopplerFocusApplicationProvider.instancesURL.standardizedFileURL.path
            for app in workspace.dopplerSystemApplications(under: rootPath) where candidatesByPID[app.processIdentifier] == nil {
                candidatesByPID[app.processIdentifier] = (app, false)
            }
        }

        let assertions = throttler.powerAssertionSnapshot()
        throttler.restoreAssertingRoots(assertions: assertions)
        for (pid, candidate) in candidatesByPID
        where pid != excludingProcessIdentifier
            && !preservedBundleIdentifiers.contains(candidate.app.bundleIdentifier)
            && !matchesAnyTarget(activeTargets, bundleIdentifier: candidate.app.bundleIdentifier, applicationPath: candidate.app.bundlePath) {
            if energySettings.hidesOtherApplications,
               candidate.allowHide,
               !candidate.app.isHidden,
               hiddenApplications[pid] == nil,
               !assertions.displayAssertionPIDs.contains(pid),
               workspace.hide(candidate.app) {
                hiddenApplications[pid] = candidate.app
            }
            _ = throttler.throttle(
                rootApplication: candidate.app,
                protectedPathPrefixes: protectedPathPrefixes,
                assertions: assertions
            )
        }
    }

    private func restoreHiddenApplications() {
        for application in hiddenApplications.values { _ = workspace.unhide(application) }
        hiddenApplications.removeAll()
    }

    private func restoreBackgroundApplications() {
        restoreHiddenApplications()
        throttler.restoreAll()
    }

    private func beginPowerMonitoringIfNeeded() {
        guard !isMonitoringPower else { return }
        isMonitoringPower = true
        powerMonitor.start { [weak self] in
            self?.refreshSafetyState()
        }
    }

    private func refreshSafetyState() {
        guard !activeTargets.isEmpty else { return }
        let thermalState = processInfo.thermalState
        if thermalState == .critical || thermalState == .serious {
            stopSession(reason: .thermalPressure)
            return
        }

        let powerStatus = powerMonitor.currentStatus()
        let hasReachedBatteryFloor = powerStatus.source == .battery
            && (powerStatus.batteryPercentage ?? 100) <= minimumBatteryPercentage
        if hasReachedBatteryFloor || powerStatus.isLowBatteryWarning {
            stopSession(reason: .lowBattery)
            return
        }
        onStateChange?()
    }

    private func endSessionAndAllowSleep() {
        stopSession(reason: .appNotRunning)
    }
}
