import Foundation

enum SleepPolicyError: LocalizedError, Equatable, Sendable {
    case commandFailed
    case policyUnreadable
    case policyStateIndeterminate
    case authorizationCancelled
    case authorizationFailed(Int32)
    case powerSourceChanged

    var isAuthorizationCancelled: Bool {
        self == .authorizationCancelled
    }

    var errorDescription: String? {
        switch self {
        case .commandFailed:
            return "Failed to execute pmset command."
        case .policyUnreadable:
            return "Unable to read current system sleep policy."
        case .policyStateIndeterminate:
            return "System sleep policy state could not be verified."
        case .authorizationCancelled:
            return "Administrator authorization was cancelled."
        case .authorizationFailed(let status):
            return "Administrator authorization failed with status \(status)."
        case .powerSourceChanged:
            return "Power source changed before Low Power Mode could be updated."
        }
    }
}
