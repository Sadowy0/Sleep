import Foundation
import IOKit.pwr_mgt

enum SleepAssertionError: LocalizedError {
    case creationFailed(IOReturn)

    var errorDescription: String? {
        switch self {
        case .creationFailed(let status):
            "macOS could not start the temporary keep-awake session (\(status))."
        }
    }
}

protocol SleepAssertionManaging: AnyObject {
    func createIdleSleepAssertion(named name: String) throws -> IOPMAssertionID
    func releaseAssertion(_ identifier: IOPMAssertionID)
}

final class IOKitSleepAssertionManager: SleepAssertionManaging {
    func createIdleSleepAssertion(named name: String) throws -> IOPMAssertionID {
        var identifier: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            name as CFString,
            &identifier
        )
        guard result == kIOReturnSuccess else {
            throw SleepAssertionError.creationFailed(result)
        }
        return identifier
    }

    func releaseAssertion(_ identifier: IOPMAssertionID) {
        IOPMAssertionRelease(identifier)
    }
}

/// Owns one temporary, process-scoped assertion. It never alters global power settings.
@MainActor
final class SleepAssertionController: SleepPolicyControlling {
    private let assertions: any SleepAssertionManaging
    private var identifier: IOPMAssertionID?
    private var assertionName = "Sleep Focus Session"

    init(assertions: any SleepAssertionManaging = IOKitSleepAssertionManager()) {
        self.assertions = assertions
    }

    func currentPolicy(
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    ) {
        completion(.success(identifier == nil ? .allowSystemSleep : .preventSystemSleep))
    }

    func setPolicy(
        _ policy: SleepPolicy,
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    ) {
        do {
            switch policy {
            case .preventSystemSleep:
                if identifier == nil {
                    identifier = try assertions.createIdleSleepAssertion(named: assertionName)
                }
            case .allowSystemSleep:
                if let identifier {
                    assertions.releaseAssertion(identifier)
                    self.identifier = nil
                }
            }
            NotificationCenter.default.post(name: .sleepPolicyDidChange, object: policy)
            completion(.success(policy))
        } catch {
            completion(.failure(error))
        }
    }

    func setFocusApplication(_ target: FocusApplicationTarget?) {
        assertionName = target.map { "Sleep Focus: \($0.displayName)" } ?? "Sleep Focus Session"
    }

    isolated deinit {
        if let identifier {
            assertions.releaseAssertion(identifier)
        }
    }
}

@MainActor
final class PowerAssertionPermissionController: SystemSleepPermissionManaging {
    func currentStatus(
        completion: @escaping @MainActor (SystemSleepPermissionStatus) -> Void
    ) {
        completion(.ready)
    }

    func repair(
        completion: @escaping @MainActor (Result<SystemSleepPermissionStatus, Error>) -> Void
    ) {
        completion(.success(.ready))
    }
}
