import Foundation
import IOKit.ps

enum FocusPowerSource: Equatable {
    case battery
    case external
    case unknown
}

struct FocusPowerStatus: Equatable {
    let source: FocusPowerSource
    let batteryPercentage: Int?
    let isLowBatteryWarning: Bool
}

protocol FocusPowerMonitoring: AnyObject {
    func currentStatus() -> FocusPowerStatus
    func start(handler: @escaping () -> Void)
    func stop()
}

/// Uses macOS power-source notifications rather than a polling timer.
final class SystemFocusPowerMonitor: FocusPowerMonitoring {
    private var handler: (() -> Void)?
    private var notificationSource: CFRunLoopSource?

    deinit {
        stop()
    }

    func currentStatus() -> FocusPowerStatus {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return FocusPowerStatus(
                source: .unknown,
                batteryPercentage: nil,
                isLowBatteryWarning: false
            )
        }

        let source = powerSource(from: snapshot)
        let percentage = batteryPercentage(from: snapshot)
        let warningLevel = IOPSGetBatteryWarningLevel()
        let isLowBattery = warningLevel == kIOPSLowBatteryWarningFinal
            || warningLevel == kIOPSLowBatteryWarningEarly
        return FocusPowerStatus(
            source: source,
            batteryPercentage: percentage,
            isLowBatteryWarning: isLowBattery
        )
    }

    func start(handler: @escaping () -> Void) {
        self.handler = handler
        guard notificationSource == nil,
              let source = IOPSNotificationCreateRunLoopSource(
                Self.powerSourceDidChange,
                Unmanaged.passUnretained(self).toOpaque()
              )?.takeRetainedValue() else {
            return
        }
        notificationSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    func stop() {
        handler = nil
        guard let notificationSource else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), notificationSource, .commonModes)
        self.notificationSource = nil
    }

    private static let powerSourceDidChange: IOPowerSourceCallbackType = { context in
        guard let context else { return }
        let monitor = Unmanaged<SystemFocusPowerMonitor>.fromOpaque(context).takeUnretainedValue()
        // The source is attached to CFRunLoopGetMain(), so this callback is
        // already delivered on the main run loop.
        monitor.handler?()
    }

    private func powerSource(from snapshot: CFTypeRef) -> FocusPowerSource {
        guard let sourceType = IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue()
            as String? else {
            return .unknown
        }
        switch sourceType {
        case kIOPMBatteryPowerKey:
            return .battery
        case kIOPMACPowerKey, kIOPMUPSPowerKey:
            return .external
        default:
            return .unknown
        }
    }

    private func batteryPercentage(from snapshot: CFTypeRef) -> Int? {
        guard let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue()
            as? [CFTypeRef] else {
            return nil
        }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?
                .takeUnretainedValue() as NSDictionary?,
                description[kIOPSIsPresentKey] as? Bool == true,
                let currentCapacity = description[kIOPSCurrentCapacityKey] as? Int,
                let maximumCapacity = description[kIOPSMaxCapacityKey] as? Int,
                maximumCapacity > 0 else {
                continue
            }
            return Int((Double(currentCapacity) / Double(maximumCapacity) * 100).rounded())
        }
        return nil
    }
}
