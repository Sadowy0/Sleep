import Darwin
import Foundation
import Security

/// The only command boundary in the app. The path and every argument are
/// fixed in source; the administrator prompt is rendered by macOS itself.
final class PMSetCommandExecutor: PMSetCommandExecuting, @unchecked Sendable {
    private static let executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
    private static let currentDirectoryURL = URL(fileURLWithPath: "/", isDirectory: true)
    private static let environment = [
        "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
        "LANG": "C",
        "LC_ALL": "C"
    ]
    private static let commandTimeout: DispatchTimeInterval = .seconds(5)
    private static let outputLimit = 64 * 1_024

    func execute(_ command: PMSetCommand) throws -> PMSetCommandResult {
        switch command {
        case .readPolicy:
            return try runRead()
        case .setPolicy(let policy):
            try runSet(policy)
            return PMSetCommandResult(output: "", exitCode: 0)
        }
    }

    private func runRead() throws -> PMSetCommandResult {
        let process = Process()
        process.executableURL = Self.executableURL
        process.arguments = PMSetCommand.readPolicy.arguments
        process.environment = Self.environment
        process.currentDirectoryURL = Self.currentDirectoryURL
        process.standardInput = FileHandle.nullDevice

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = outputPipe

        let collector = BoundedOutputCollector(limit: Self.outputLimit)
        let outputHandle = outputPipe.fileHandleForReading
        outputHandle.readabilityHandler = { handle in
            collector.append(handle.availableData)
        }

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            finished.signal()
        }

        do {
            try process.run()
        } catch {
            outputHandle.readabilityHandler = nil
            outputHandle.closeFile()
            throw SleepPolicyError.commandFailed
        }

        defer {
            outputHandle.readabilityHandler = nil
            outputHandle.closeFile()
        }

        guard finished.wait(timeout: .now() + Self.commandTimeout) == .success else {
            terminate(process: process, finished: finished)
            throw SleepPolicyError.commandFailed
        }

        collector.append(outputHandle.readDataToEndOfFile())
        guard !collector.hasExceededLimit else {
            throw SleepPolicyError.commandFailed
        }

        let output =
            (String(data: collector.output, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
        return PMSetCommandResult(output: output, exitCode: process.terminationStatus)
    }

    private func runSet(_ policy: SleepPolicy) throws {
        let status = SleepExecutePMSetAsAdministrator(policy == .preventSystemSleep)
        switch status {
        case errAuthorizationSuccess:
            return
        case errAuthorizationCanceled:
            throw SleepPolicyError.authorizationCancelled
        default:
            throw SleepPolicyError.authorizationFailed(status)
        }
    }

    private func terminate(process: Process, finished: DispatchSemaphore) {
        if process.isRunning {
            process.terminate()
        }

        if finished.wait(timeout: .now() + .milliseconds(250)) == .timedOut,
            process.isRunning,
            process.processIdentifier > 0
        {
            _ = Darwin.kill(process.processIdentifier, SIGKILL)
            _ = finished.wait(timeout: .now() + .seconds(1))
        }
    }
}

private final class BoundedOutputCollector: @unchecked Sendable {
    private let lock = NSLock()
    private let limit: Int
    private var storage = Data()
    private var exceededLimit = false

    init(limit: Int) {
        self.limit = limit
    }

    var output: Data {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    var hasExceededLimit: Bool {
        lock.lock()
        defer { lock.unlock() }
        return exceededLimit
    }

    func append(_ data: Data) {
        lock.lock()
        defer { lock.unlock() }

        guard !data.isEmpty else { return }
        let remaining = limit - storage.count
        guard remaining > 0 else {
            exceededLimit = true
            return
        }

        if data.count > remaining {
            storage.append(data.prefix(remaining))
            exceededLimit = true
        } else {
            storage.append(data)
        }
    }
}
