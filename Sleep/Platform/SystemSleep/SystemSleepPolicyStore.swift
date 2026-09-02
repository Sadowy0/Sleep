import Foundation

/// Serializes the read/write/read transaction so the interface never claims a
/// policy that the host has not confirmed.
final class SystemSleepPolicyStore: @unchecked Sendable {
    private let executor: any PMSetCommandExecuting
    private let lock = NSLock()
    private let verificationAttempts: Int
    private let verificationDelay: TimeInterval

    init(
        executor: any PMSetCommandExecuting = PMSetCommandExecutor(),
        verificationAttempts: Int = 25,
        verificationDelay: TimeInterval = 0.2
    ) {
        self.executor = executor
        self.verificationAttempts = max(1, verificationAttempts)
        self.verificationDelay = max(0, verificationDelay)
    }

    func currentPolicy() throws -> SleepPolicy {
        try withLock {
            try readCurrentPolicy()
        }
    }

    func setPolicy(_ policy: SleepPolicy) throws -> SleepPolicy {
        try withLock {
            let currentPolicy = try readCurrentPolicy()
            guard currentPolicy != policy else { return currentPolicy }

            let writeResult = try executor.execute(.setPolicy(policy))
            guard writeResult.exitCode == 0 else {
                throw SleepPolicyError.commandFailed
            }

            for attempt in 0..<verificationAttempts {
                if let confirmedPolicy = try? readCurrentPolicy(), confirmedPolicy == policy {
                    return confirmedPolicy
                }

                if attempt + 1 < verificationAttempts, verificationDelay > 0 {
                    Thread.sleep(forTimeInterval: verificationDelay)
                }
            }

            throw SleepPolicyError.policyStateIndeterminate
        }
    }

    private func readCurrentPolicy() throws -> SleepPolicy {
        let result = try executor.execute(.readPolicy)
        guard result.exitCode == 0 else {
            throw SleepPolicyError.commandFailed
        }
        return try PMSetOutputParser.policy(from: result.output)
    }

    private func withLock<Value>(_ operation: () throws -> Value) throws -> Value {
        lock.lock()
        defer { lock.unlock() }
        return try operation()
    }
}
