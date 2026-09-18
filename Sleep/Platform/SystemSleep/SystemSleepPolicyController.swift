import Foundation

@MainActor
final class SystemSleepPolicyController: SleepPolicyControlling {
    private let store: SystemSleepPolicyStore
    private let workerQueue = DispatchQueue(label: "io.github.sadowy0.sleep.policy")

    init(store: SystemSleepPolicyStore = SystemSleepPolicyStore()) {
        self.store = store
    }

    func currentPolicy(
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    ) {
        let store = store
        perform(completion: completion) {
            try store.currentPolicy()
        }
    }

    func setPolicy(
        _ policy: SleepPolicy,
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    ) {
        let store = store
        perform(completion: { result in
            if case .success(let verifiedPolicy) = result {
                NotificationCenter.default.post(name: .sleepPolicyDidChange, object: verifiedPolicy)
            }
            completion(result)
        }) {
            try store.setPolicy(policy)
        }
    }

    private func perform(
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void,
        operation: @escaping @Sendable () throws -> SleepPolicy
    ) {
        let receiver = MainActorResultReceiver(completion)
        workerQueue.async {
            let result = Result(catching: operation)
            receiver.receive(result)
        }
    }
}

private final class MainActorResultReceiver<Value>: @unchecked Sendable {
    private let completion: @MainActor (Result<Value, Error>) -> Void

    init(_ completion: @escaping @MainActor (Result<Value, Error>) -> Void) {
        self.completion = completion
    }

    func receive(_ result: Result<Value, Error>) {
        let transfer = ResultTransfer(result)
        let completion = self.completion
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

private final class ResultTransfer<Value>: @unchecked Sendable {
    let result: Result<Value, Error>

    init(_ result: Result<Value, Error>) {
        self.result = result
    }
}
