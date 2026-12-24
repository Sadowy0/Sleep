import Foundation

@MainActor
protocol BatteryLowPowerModeSetting: AnyObject {
    func setBatteryLowPowerMode(
        _ enabled: Bool,
        completion: @escaping @MainActor (Result<Void, Error>) -> Void
    )
    func restoreBatteryLowPowerModeWithoutPrompt(_ enabled: Bool, completion: @escaping @MainActor (Result<Void, Error>) -> Void)
}

@MainActor
final class FocusLowPowerModeCoordinator {
    private static let originalSettingKey = "sleep.focus.batteryLowPowerModeOriginal"

    private let setting: any BatteryLowPowerModeSetting
    private let defaults: UserDefaults
    private let lowPowerModeIsEnabled: () -> Bool
    private var originalBatterySetting: Bool?
    private var isDopplerFocusActive = false
    private var isSleepPrevented = false
    private var isOnBattery = false
    private var isApplying = false
    private var terminating = false
    private var failedValue: Bool?
    private var lastAppliedValue: Bool?

    var onFailure: (@MainActor (Error) -> Void)?

    func update(
        sleepIsPrevented: Bool,
        target: FocusApplicationTarget?,
        focusSession: FocusSessionController?
    ) {
        let isDopplerFocusActive = focusSession?.hasDopplerFocusActive == true
        update(
            sleepIsPrevented: sleepIsPrevented,
            dopplerFocusIsActive: isDopplerFocusActive,
            onBattery: focusSession?.currentPowerStatus.source == .battery
        )
    }

    init(
        setting: any BatteryLowPowerModeSetting = SystemBatteryLowPowerModeSetting(),
        defaults: UserDefaults = .standard,
        lowPowerModeIsEnabled: @escaping () -> Bool = { ProcessInfo.processInfo.isLowPowerModeEnabled }
    ) {
        self.setting = setting
        self.defaults = defaults
        self.lowPowerModeIsEnabled = lowPowerModeIsEnabled
        if defaults.object(forKey: Self.originalSettingKey) != nil {
            originalBatterySetting = defaults.bool(forKey: Self.originalSettingKey)
        }
    }

    func update(sleepIsPrevented: Bool, dopplerFocusIsActive: Bool, onBattery: Bool) {
        guard !terminating else { return }
        let conditionsChanged = isSleepPrevented != sleepIsPrevented
            || isDopplerFocusActive != dopplerFocusIsActive
            || isOnBattery != onBattery
        isSleepPrevented = sleepIsPrevented
        isDopplerFocusActive = dopplerFocusIsActive
        isOnBattery = onBattery
        if conditionsChanged { failedValue = nil }

        if shouldEnable, originalBatterySetting == nil {
            let original = lowPowerModeIsEnabled()
            originalBatterySetting = original
            defaults.set(original, forKey: Self.originalSettingKey)
        }
        applyCurrentPolicy()
    }

    func restoreBeforeTermination(completion: @escaping @MainActor () -> Void) -> Bool {
        terminating = true
        guard originalBatterySetting == false, (isOnBattery || lastAppliedValue == true) else {
            return false
        }
        setting.restoreBatteryLowPowerModeWithoutPrompt(false) { [weak self] result in
            if case .success = result { self?.clearOriginalSetting() }
            completion()
        }
        return true
    }

    private var shouldEnable: Bool {
        isSleepPrevented && isDopplerFocusActive && isOnBattery
    }

    private func applyCurrentPolicy() {
        guard !isApplying, !terminating, let originalBatterySetting else { return }
        let target = shouldEnable || originalBatterySetting

        if !shouldEnable, originalBatterySetting {
            clearOriginalSetting()
            return
        }
        guard isOnBattery else {
            if !shouldEnable, !originalBatterySetting, lastAppliedValue == true {
                isApplying = true
                setting.restoreBatteryLowPowerModeWithoutPrompt(false) { [weak self] result in
                    guard let self else { return }
                    self.isApplying = false
                    guard !self.terminating else { return }
                    if case .success = result {
                        self.clearOriginalSetting()
                    }
                    if self.isOnBattery { self.applyCurrentPolicy() }
                }
            }
            return
        }
        if !shouldEnable, !originalBatterySetting, lastAppliedValue != true, !lowPowerModeIsEnabled() {
            clearOriginalSetting()
            return
        }
        if target, lowPowerModeIsEnabled() {
            lastAppliedValue = true
            failedValue = nil
            return
        }
        if failedValue == target { return }
        guard lastAppliedValue != target else {
            if !shouldEnable { clearOriginalSetting() }
            return
        }

        isApplying = true
        setting.setBatteryLowPowerMode(target) { [weak self] result in
            guard let self else { return }
            self.isApplying = false
            guard !self.terminating else { return }
            switch result {
            case .success:
                guard self.isOnBattery else {
                    self.lastAppliedValue = nil
                    self.failedValue = nil
                    return
                }
                self.lastAppliedValue = target
                self.failedValue = nil
                if !target && !self.shouldEnable { self.clearOriginalSetting() }
            case .failure(let error):
                if (error as? SleepPolicyError) == .powerSourceChanged {
                    self.isOnBattery = false
                    self.lastAppliedValue = nil
                    self.failedValue = nil
                    return
                }
                let currentTarget = self.shouldEnable || (self.originalBatterySetting ?? false)
                if self.isOnBattery, self.lowPowerModeIsEnabled() == currentTarget {
                    self.lastAppliedValue = currentTarget
                    self.failedValue = nil
                } else if currentTarget != target {
                    self.failedValue = nil
                } else {
                    self.failedValue = target
                    if target, self.shouldEnable { self.clearOriginalSetting() }
                    self.onFailure?(error)
                }
            }
            self.applyCurrentPolicy()
        }
    }

    private func clearOriginalSetting() {
        originalBatterySetting = nil
        lastAppliedValue = nil
        defaults.removeObject(forKey: Self.originalSettingKey)
    }
}

@MainActor
final class SystemBatteryLowPowerModeSetting: BatteryLowPowerModeSetting {
    private let workerQueue = DispatchQueue(label: "io.github.sadowy0.sleep.low-power-mode")

    func setBatteryLowPowerMode(
        _ enabled: Bool,
        completion: @escaping @MainActor (Result<Void, Error>) -> Void
    ) {
        let receiver = LowPowerModeResultReceiver(completion)
        workerQueue.async {
            receiver.receive(SleepExecuteLowPowerModeAsAdministrator(enabled))
        }
    }

    func restoreBatteryLowPowerModeWithoutPrompt(_ enabled: Bool, completion: @escaping @MainActor (Result<Void, Error>) -> Void) {
        let receiver = LowPowerModeResultReceiver(completion)
        workerQueue.async {
            receiver.receive(SleepRestoreLowPowerModeWithoutAuthorization(enabled))
        }
    }
}

private final class LowPowerModeResultReceiver: @unchecked Sendable {
    private let completion: @MainActor (Result<Void, Error>) -> Void

    init(_ completion: @escaping @MainActor (Result<Void, Error>) -> Void) {
        self.completion = completion
    }

    func receive(_ status: OSStatus) {
        let result: Result<Void, Error>
        switch status {
        case errAuthorizationSuccess:
            result = .success(())
        case Int32(SleepLowPowerModeSkippedForNonBatteryPower):
            result = .failure(SleepPolicyError.powerSourceChanged)
        case errAuthorizationCanceled:
            result = .failure(SleepPolicyError.authorizationCancelled)
        case errAuthorizationToolExecuteFailure:
            result = .failure(SleepPolicyError.commandFailed)
        default:
            result = .failure(SleepPolicyError.authorizationFailed(status))
        }
        let completion = self.completion
        let transfer = LowPowerModeResultTransfer(result)
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                completion(transfer.result)
            }
        } else {
            CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) {
                MainActor.assumeIsolated {
                    completion(transfer.result)
                }
            }
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
    }
}

private final class LowPowerModeResultTransfer: @unchecked Sendable {
    let result: Result<Void, Error>

    init(_ result: Result<Void, Error>) {
        self.result = result
    }
}
