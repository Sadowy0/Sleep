import Foundation

/// Coordinates a single app-anchored focus session without changing global
/// power settings, process priorities, or the target application's work.
@MainActor
final class FocusSessionController {
    private let sleepController: any SleepPolicyControlling
    private let targetStore: any FocusApplicationTargetStoring
    private let energySettings: any FocusEnergySettingsStoring
    private let workspace: any FocusApplicationWorkspaceManaging
    private let powerMonitor: any FocusPowerMonitoring
    private let processInfo: ProcessInfo
    private let terminationGracePeriod: TimeInterval
    private let focusStateFileURL: URL?
    private let focusNotificationCenter: DistributedNotificationCenter?
    private let minimumBatteryPercentage = 20

    private var activeTarget: FocusApplicationTarget?
    private var hiddenApplications: [FocusRunningApplication] = []
    private var terminationTask: Task<Void, Never>?
    private var thermalObserver: NSObjectProtocol?
    private var powerStateObserver: NSObjectProtocol?
    private var isMonitoringPower = false
    private var isKeepingAwake = false

    var isActive: Bool { activeTarget != nil }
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
        powerMonitor: any FocusPowerMonitoring = SystemFocusPowerMonitor(),
        processInfo: ProcessInfo = .processInfo,
        terminationGracePeriod: TimeInterval = 10,
        focusStateFileURL: URL? = DopplerFocusApplicationProvider.instancesURL
            .appendingPathComponent(".sleep-focus.json"),
        focusNotificationCenter: DistributedNotificationCenter? = .default()
    ) {
        self.sleepController = sleepController
        self.targetStore = targetStore
        self.energySettings = energySettings
        self.workspace = workspace
        self.powerMonitor = powerMonitor
        self.processInfo = processInfo
        self.terminationGracePeriod = terminationGracePeriod
        self.focusStateFileURL = focusStateFileURL
        self.focusNotificationCenter = focusNotificationCenter
        _ = processInfo.thermalState
        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: processInfo,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated { self.refreshSafetyState() }
        }
        powerStateObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated { self.refreshSafetyState() }
        }
    }

    isolated deinit {
        terminationTask?.cancel()
        if let thermalObserver {
            NotificationCenter.default.removeObserver(thermalObserver)
        }
        if let powerStateObserver {
            NotificationCenter.default.removeObserver(powerStateObserver)
        }
        powerMonitor.stop()
    }

    func synchronize(with policy: SleepPolicy) {
        switch policy {
        case .preventSystemSleep:
            guard !isKeepingAwake else { onStateChange?(); return }
            startSessionIfPossible(activateTarget: false)
        case .allowSystemSleep:
            stopSession()
        }
    }

    func selectedTargetDidChange(_ target: FocusApplicationTarget?) {
        stopSession()
        guard target != nil else { return }
        startSessionIfPossible(activateTarget: target?.isDopplerFocusTarget == false)
    }

    func energySettingsDidChange() {
        guard activeTarget != nil else { return }
        if energySettings.hidesOtherApplications {
            quietOtherApplications()
        } else {
            restoreHiddenApplications()
        }
    }

    func applicationDidTerminate(bundleIdentifier: String, applicationPath: String = "") {
        guard let target = activeTarget,
              target.matches(bundleIdentifier: bundleIdentifier, applicationPath: applicationPath) else {
            return
        }
        terminationTask?.cancel()
        terminationTask = Task { [weak self, target] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: UInt64(self.terminationGracePeriod * 1_000_000_000))
            guard !Task.isCancelled,
                  self.activeTarget == target,
                  self.workspace.runningApplications(matching: target).isEmpty else {
                return
            }
            self.endSessionAndAllowSleep()
        }
    }

    func applicationDidLaunch(bundleIdentifier: String, applicationPath: String = "") {
        guard let activeTarget else { return }
        if activeTarget.matches(bundleIdentifier: bundleIdentifier, applicationPath: applicationPath) {
            terminationTask?.cancel()
            terminationTask = nil
        }
        if energySettings.hidesOtherApplications {
            quietOtherApplications()
        }
    }

    func applicationDidActivate(bundleIdentifier: String, applicationPath: String = "") {
        guard let activeTarget,
              activeTarget.matches(bundleIdentifier: bundleIdentifier, applicationPath: applicationPath) else {
            return
        }
        if energySettings.hidesOtherApplications {
            quietOtherApplications()
        }
    }

    private func startSessionIfPossible(activateTarget: Bool) {
        guard let target = targetStore.selectedTarget,
              !workspace.runningApplications(matching: target).isEmpty else {
            stopSession()
            return
        }

        activeTarget = target
        terminationTask?.cancel()
        terminationTask = nil
        sleepController.setPolicy(.preventSystemSleep) { [weak self] result in
            guard let self else { return }
            guard case .success = result else {
                if case .failure(let error) = result {
                    self.onPowerAssertionFailure?(error)
                }
                self.stopSession()
                return
            }
            self.isKeepingAwake = true
            guard self.activeTarget == target,
                  let application = self.workspace.runningApplications(matching: target).first else {
                self.stopSession()
                return
            }

            // A policy refresh or a group selection must never raise an arbitrary Space.
            if activateTarget { self.workspace.activate(application) }
            if self.energySettings.hidesOtherApplications {
                self.quietOtherApplications()
            }
            self.beginPowerMonitoringIfNeeded()
            self.refreshSafetyState()
            guard self.activeTarget == target, self.isKeepingAwake else { return }
            self.broadcastFocusState(active: true, target: target)
            self.onStateChange?()
        }
    }

    private func stopSession() {
        terminationTask?.cancel()
        terminationTask = nil
        let stoppedTarget = activeTarget
        activeTarget = nil
        restoreHiddenApplications()
        broadcastFocusState(active: false, target: stoppedTarget)
        if isMonitoringPower {
            powerMonitor.stop()
            isMonitoringPower = false
        }
        onStateChange?()
        guard isKeepingAwake else { return }
        isKeepingAwake = false
        sleepController.setPolicy(.allowSystemSleep) { _ in }
    }

    private func broadcastFocusState(active: Bool, target: FocusApplicationTarget?) {
        let isDoppler = target?.isDopplerFocusTarget == true
            || targetStore.selectedTarget?.isDopplerFocusTarget == true
        guard isDoppler || !active else { return }
        if let focusStateFileURL {
            if active {
                let marker: [String: Any] = [
                    "active": true,
                    "timestamp": Date().timeIntervalSince1970,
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
            object: nil,
            userInfo: ["active": active],
            deliverImmediately: true
        )
    }

    private func quietOtherApplications() {
        guard let activeTarget else { return }
        let preservedBundleIdentifiers: Set<String> = [
            Bundle.main.bundleIdentifier ?? "",
            "ru.keepcoder.Telegram",
            "com.tdesktop.Telegram"
        ]
        for application in workspace.regularApplications()
        where !preservedBundleIdentifiers.contains(application.bundleIdentifier)
            && !activeTarget.matches(
                bundleIdentifier: application.bundleIdentifier,
                applicationPath: application.bundlePath
            )
            && !application.isHidden && !hiddenApplications.contains(application) {
            if workspace.hide(application) {
                hiddenApplications.append(application)
            }
        }
    }

    private func restoreHiddenApplications() {
        hiddenApplications.forEach { application in
            _ = workspace.unhide(application)
        }
        hiddenApplications.removeAll()
    }

    private func beginPowerMonitoringIfNeeded() {
        guard !isMonitoringPower else { return }
        isMonitoringPower = true
        powerMonitor.start { [weak self] in
            self?.refreshSafetyState()
        }
    }

    private func refreshSafetyState() {
        guard activeTarget != nil else { return }
        let thermalState = processInfo.thermalState
        if thermalState == .critical || thermalState == .serious {
            endSessionAndAllowSleep()
            return
        }

        let powerStatus = powerMonitor.currentStatus()
        let hasReachedBatteryFloor = powerStatus.source == .battery
            && (powerStatus.batteryPercentage ?? 100) <= minimumBatteryPercentage
        if hasReachedBatteryFloor || powerStatus.isLowBatteryWarning {
            endSessionAndAllowSleep()
            return
        }
        onStateChange?()
    }

    private func endSessionAndAllowSleep() {
        stopSession()
    }
}
