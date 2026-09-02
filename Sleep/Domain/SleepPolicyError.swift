enum SleepPolicyError: Error, Equatable, Sendable {
    case commandFailed
    case policyUnreadable
    case policyStateIndeterminate
    case authorizationCancelled
    case authorizationFailed(Int32)

    var isAuthorizationCancelled: Bool {
        self == .authorizationCancelled
    }
}
