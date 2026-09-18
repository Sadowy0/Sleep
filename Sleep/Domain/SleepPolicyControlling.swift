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

extension SleepPolicyControlling {
    func currentPolicy() async throws -> SleepPolicy {
        try await withCheckedThrowingContinuation { continuation in
            currentPolicy { result in
                continuation.resume(with: result)
            }
        }
    }

    func setPolicy(_ policy: SleepPolicy) async throws -> SleepPolicy {
        try await withCheckedThrowingContinuation { continuation in
            setPolicy(policy) { result in
                continuation.resume(with: result)
            }
        }
    }
}

extension Notification.Name {
    static let sleepPolicyDidChange = Notification.Name("io.github.sadowy0.sleep.policyDidChange")
}
