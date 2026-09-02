import Foundation

enum LoginItemStatus: Equatable, Sendable {
    case enabled
    case notRegistered
    case requiresApproval
}

@MainActor
protocol LoginItemManaging: AnyObject {
    func currentStatus() -> LoginItemStatus
    func setEnabled(_ enabled: Bool) throws
    func openLoginItemsSettings()
}

enum SystemSleepPermissionStatus: Equatable, Sendable {
    case ready
    case needsRepair
}

@MainActor
protocol SystemSleepPermissionManaging: AnyObject {
    func currentStatus(
        completion: @escaping @MainActor (SystemSleepPermissionStatus) -> Void
    )

    func repair(
        completion: @escaping @MainActor (Result<SystemSleepPermissionStatus, Error>) -> Void
    )
}
