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
    private let minimumBatteryPercentage = 15

    private var activeTarget: FocusApplicationTarget?
    private var hiddenApplications: [FocusRunningApplication] = []
    private var terminationTask: Task<Void, Never>?
    private var thermalObserver: NSObjectProtocol?
    private var isMonitoringPower = false

    var isActive: Bool { activeTarget != nil }

    init(
        sleepController: any SleepPolicyControlling,
        targetStore: any FocusApplicationTargetStoring,
        energySettings: any FocusEnergySettingsStoring,
        workspace: any FocusApplicationWorkspaceManaging = NSWorkspaceFocusApplicationWorkspace(),
        powerMonitor: any FocusPowerMonitoring = SystemFocusPowerMonitor(),
        processInfo: ProcessInfo = .processInfo,
        terminationGracePeriod: TimeInterval = 30
    ) {
        self.sleepController = sleepController
        self.targetStore = targetStore
        self.energySettings = energySettings
        self.workspace = workspace
        self.powerMonitor = powerMonitor
        self.processInfo = processInfo
        self.terminationGracePeriod = terminationGracePeriod
        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: processInfo,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshSafetyState()
            }
        }
    }

    isolated deinit {
        terminationTask?.cancel()
        if let thermalObserver {
            NotificationCenter.default.removeObserver(thermalObserver)
        }
        powerMonitor.stop()
    }

    func synchronize(with policy: SleepPolicy) {
        switch policy {
        case .preventSystemSleep:
            startSessionIfPossible()
        case .allowSystemSleep:
            stopSession()
        }
    }

    func selectedTargetDidChange(_ target: FocusApplicationTarget?) {
        guard activeTarget != nil else { return }
        stopSession()
        guard target != nil else { return }
        startSessionIfPossible()
    }

    func energySettingsDidChange() {
        guard activeTarget != nil else { return }
        if energySettings.hidesOtherApplications {
            quietOtherApplications()
        } else {
            restoreHiddenApplications()
        }
    }

    func applicationDidTerminate(bundleIdentifier: String) {
        guard bundleIdentifier == activeTarget?.bundleIdentifier,
              let target = activeTarget else {
            return
        }
        terminationTask?.cancel()
        terminationTask = Task { [weak self, target] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: UInt64(self.terminationGracePeriod * 1_000_000_000))
            guard !Task.isCancelled,
                  self.activeTarget == target,
                  self.workspace.runningApplication(withBundleIdentifier: target.bundleIdentifier) == nil else {
                return
            }
            self.endSessionAndAllowSleep()
        }
    }

    func applicationDidLaunch(bundleIdentifier: String) {
        guard bundleIdentifier == activeTarget?.bundleIdentifier else { return }
        terminationTask?.cancel()
        terminationTask = nil
        startSessionIfPossible()
    }

    private func startSessionIfPossible() {
        guard let target = targetStore.selectedTarget,
              let application = workspace.runningApplication(withBundleIdentifier: target.bundleIdentifier) else {
            stopSession()
            return
        }

        activeTarget = target
        terminationTask?.cancel()
        terminationTask = nil
        workspace.activate(application)
        if energySettings.hidesOtherApplications {
            quietOtherApplications()
        }
        beginPowerMonitoringIfNeeded()
        refreshSafetyState()
    }

    private func stopSession() {
        terminationTask?.cancel()
        terminationTask = nil
        activeTarget = nil
        restoreHiddenApplications()
        if isMonitoringPower {
            powerMonitor.stop()
            isMonitoringPower = false
        }
    }

    private func quietOtherApplications() {
        guard let activeTarget else { return }
        let excludedBundleIdentifiers = Set([
            activeTarget.bundleIdentifier,
            Bundle.main.bundleIdentifier ?? ""
        ])
        for application in workspace.regularApplications(
            excludingBundleIdentifiers: excludedBundleIdentifiers
        ) where !application.isHidden && !hiddenApplications.contains(application) {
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
            Task { @MainActor [weak self] in
                self?.refreshSafetyState()
            }
        }
    }

    private func refreshSafetyState() {
        guard activeTarget != nil else { return }
        if processInfo.thermalState == .critical {
            endSessionAndAllowSleep()
            return
        }

        let powerStatus = powerMonitor.currentStatus()
        let hasReachedBatteryFloor = powerStatus.source == .battery
            && (powerStatus.batteryPercentage ?? 100) <= minimumBatteryPercentage
        if hasReachedBatteryFloor || powerStatus.isFinalBatteryWarning {
            endSessionAndAllowSleep()
        }
    }

    private func endSessionAndAllowSleep() {
        stopSession()
        sleepController.setPolicy(.allowSystemSleep) { _ in }
    }
}
