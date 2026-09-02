import Foundation

struct PMSetCommandResult: Equatable, Sendable {
    let output: String
    let exitCode: Int32
}

enum PMSetCommand: Equatable, Sendable {
    case readPolicy
    case setPolicy(SleepPolicy)

    var arguments: [String] {
        switch self {
        case .readPolicy:
            ["-g"]
        case .setPolicy(let policy):
            ["-a", "disablesleep", String(policy.rawValue)]
        }
    }
}

protocol PMSetCommandExecuting: Sendable {
    func execute(_ command: PMSetCommand) throws -> PMSetCommandResult
}
