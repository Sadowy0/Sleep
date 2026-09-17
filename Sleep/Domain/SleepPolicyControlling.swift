import Foundation

@MainActor
protocol SleepPolicyControlling: AnyObject {
    func currentPolicy(
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    )

    func setPolicy(
        _ policy: SleepPolicy,
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    )
}

extension Notification.Name {
    static let sleepPolicyDidChange = Notification.Name("io.github.sadowy0.sleep.policyDidChange")
}
