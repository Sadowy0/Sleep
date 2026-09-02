import Foundation
import Security

/// Reads and repairs only the fixed, per-account sudoers rule. The password is
/// never read or stored by Sleep; macOS renders any required prompt itself.
@MainActor
final class SystemSleepPermissionController: SystemSleepPermissionManaging {
    private let workerQueue = DispatchQueue(label: "io.github.sadowy0.sleep.permission")

    func currentStatus(
        completion: @escaping @MainActor (SystemSleepPermissionStatus) -> Void
    ) {
        let receiver = PermissionStatusReceiver(completion)
        workerQueue.async {
            receiver.receive(SleepCanExecutePMSetWithoutPassword() ? .ready : .needsRepair)
        }
    }

    func repair(
        completion: @escaping @MainActor (Result<SystemSleepPermissionStatus, Error>) -> Void
    ) {
        let receiver = PermissionRepairReceiver(completion)
        workerQueue.async {
            let authorizationStatus = SleepRepairPMSetAuthorization()
            let result: Result<SystemSleepPermissionStatus, Error>
            switch authorizationStatus {
            case errAuthorizationSuccess where SleepCanExecutePMSetWithoutPassword():
                result = .success(.ready)
            case errAuthorizationSuccess:
                result = .failure(SleepPolicyError.authorizationFailed(errAuthorizationDenied))
            case errAuthorizationCanceled:
                result = .failure(SleepPolicyError.authorizationCancelled)
            default:
                result = .failure(SleepPolicyError.authorizationFailed(authorizationStatus))
            }
            receiver.receive(result)
        }
    }
}

private final class PermissionStatusReceiver: @unchecked Sendable {
    private let completion: @MainActor (SystemSleepPermissionStatus) -> Void

    init(_ completion: @escaping @MainActor (SystemSleepPermissionStatus) -> Void) {
        self.completion = completion
    }

    func receive(_ status: SystemSleepPermissionStatus) {
        DispatchQueue.main.async { @MainActor [completion] in
            completion(status)
        }
    }
}

private final class PermissionRepairReceiver: @unchecked Sendable {
    private let completion: @MainActor (Result<SystemSleepPermissionStatus, Error>) -> Void

    init(
        _ completion: @escaping @MainActor (Result<SystemSleepPermissionStatus, Error>) -> Void
    ) {
        self.completion = completion
    }

    func receive(_ result: Result<SystemSleepPermissionStatus, Error>) {
        let transfer = PermissionRepairResultTransfer(result)
        DispatchQueue.main.async { @MainActor [completion, transfer] in
            completion(transfer.result)
        }
    }
}

private final class PermissionRepairResultTransfer: @unchecked Sendable {
    let result: Result<SystemSleepPermissionStatus, Error>

    init(_ result: Result<SystemSleepPermissionStatus, Error>) {
        self.result = result
    }
}
