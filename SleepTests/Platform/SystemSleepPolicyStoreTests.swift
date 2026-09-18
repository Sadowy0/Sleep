import XCTest

@testable import Sleep

final class SystemSleepPolicyStoreTests: XCTestCase {
    func testCurrentPolicyParsesThePersistentSleepDisabledSetting() throws {
        let executor = PMSetExecutorSpy(results: [
            .success(.init(output: " SleepDisabled\t\t1", exitCode: 0))
        ])
        let store = SystemSleepPolicyStore(executor: executor)

        XCTAssertEqual(try store.currentPolicy(), .preventSystemSleep)
        XCTAssertEqual(executor.commands, [.readPolicy])
    }

    func testSetPolicyUsesOnlyTheFixedArgumentsThenVerifiesIt() throws {
        let executor = PMSetExecutorSpy(results: [
            .success(.init(output: "SleepDisabled\t\t0", exitCode: 0)),
            .success(.init(output: "", exitCode: 0)),
            .success(.init(output: "SleepDisabled\t\t1", exitCode: 0))
        ])
        let store = SystemSleepPolicyStore(
            executor: executor,
            verificationAttempts: 1,
            verificationDelay: 0
        )

        XCTAssertEqual(try store.setPolicy(.preventSystemSleep), .preventSystemSleep)
        XCTAssertEqual(
            executor.commands,
            [.readPolicy, .setPolicy(.preventSystemSleep), .readPolicy]
        )
        XCTAssertEqual(PMSetCommand.readPolicy.arguments, ["-g"])
        XCTAssertEqual(
            PMSetCommand.setPolicy(.preventSystemSleep).arguments,
            ["-a", "disablesleep", "1"]
        )
    }

    func testSetPolicyRejectsAMismatchedPostWriteRead() {
        let executor = PMSetExecutorSpy(results: [
            .success(.init(output: "SleepDisabled\t\t0", exitCode: 0)),
            .success(.init(output: "", exitCode: 0)),
            .success(.init(output: "SleepDisabled\t\t0", exitCode: 0))
        ])
        let store = SystemSleepPolicyStore(
            executor: executor,
            verificationAttempts: 1,
            verificationDelay: 0
        )

        XCTAssertThrowsError(try store.setPolicy(.preventSystemSleep)) { error in
            XCTAssertEqual(error as? SleepPolicyError, .policyStateIndeterminate)
        }
    }

    func testSetPolicyDoesNotWriteWhenThePolicyAlreadyMatches() throws {
        let executor = PMSetExecutorSpy(results: [
            .success(.init(output: "disablesleep\t\t1", exitCode: 0))
        ])
        let store = SystemSleepPolicyStore(executor: executor)

        XCTAssertEqual(try store.setPolicy(.preventSystemSleep), .preventSystemSleep)
        XCTAssertEqual(executor.commands, [.readPolicy])
    }

    func testMalformedOutputFailsClosed() {
        let executor = PMSetExecutorSpy(results: [
            .success(.init(output: "SleepDisabled 2", exitCode: 0))
        ])
        let store = SystemSleepPolicyStore(executor: executor)

        XCTAssertThrowsError(try store.currentPolicy()) { error in
            XCTAssertEqual(error as? SleepPolicyError, .policyUnreadable)
        }
    }

    func testCommandFailureOnReadPolicyThrowsCommandFailed() {
        let executor = PMSetExecutorSpy(results: [
            .failure(TestError.exhausted)
        ])
        let store = SystemSleepPolicyStore(executor: executor)

        XCTAssertThrowsError(try store.currentPolicy())
    }

    func testCommandFailureOnSetPolicyThrowsCommandFailed() {
        let executor = PMSetExecutorSpy(results: [
            .success(.init(output: "SleepDisabled 0", exitCode: 0)),
            .failure(TestError.exhausted)
        ])
        let store = SystemSleepPolicyStore(executor: executor)

        XCTAssertThrowsError(try store.setPolicy(.preventSystemSleep))
    }

    func testNonZeroExitCodeOnReadThrowsCommandFailed() {
        let executor = PMSetExecutorSpy(results: [
            .success(.init(output: "SleepDisabled 0", exitCode: 1))
        ])
        let store = SystemSleepPolicyStore(executor: executor)

        XCTAssertThrowsError(try store.currentPolicy()) { error in
            XCTAssertEqual(error as? SleepPolicyError, .commandFailed)
        }
    }

    func testNonZeroExitCodeOnWriteThrowsCommandFailed() {
        let executor = PMSetExecutorSpy(results: [
            .success(.init(output: "SleepDisabled 0", exitCode: 0)),
            .success(.init(output: "", exitCode: 1))
        ])
        let store = SystemSleepPolicyStore(executor: executor)

        XCTAssertThrowsError(try store.setPolicy(.preventSystemSleep)) { error in
            XCTAssertEqual(error as? SleepPolicyError, .commandFailed)
        }
    }

    func testOutputParserHandlesColonsAndTrailingText() throws {
        let executor = PMSetExecutorSpy(results: [
            .success(.init(output: "SleepDisabled: 1 (sleep prevented by assertion)", exitCode: 0))
        ])
        let store = SystemSleepPolicyStore(executor: executor)

        XCTAssertEqual(try store.currentPolicy(), .preventSystemSleep)
    }

    func testOutputParserHandlesCaseInsensitiveKeys() throws {
        let executor = PMSetExecutorSpy(results: [
            .success(.init(output: "DISABLESLEEP 0", exitCode: 0))
        ])
        let store = SystemSleepPolicyStore(executor: executor)

        XCTAssertEqual(try store.currentPolicy(), .allowSystemSleep)
    }

    func testRetryVerificationSucceedsOnSecondAttempt() throws {
        let executor = PMSetExecutorSpy(results: [
            .success(.init(output: "SleepDisabled 0", exitCode: 0)),
            .success(.init(output: "", exitCode: 0)),
            .success(.init(output: "SleepDisabled 0", exitCode: 0)),
            .success(.init(output: "SleepDisabled 1", exitCode: 0))
        ])
        let store = SystemSleepPolicyStore(
            executor: executor,
            verificationAttempts: 2,
            verificationDelay: 0.01
        )

        XCTAssertEqual(try store.setPolicy(.preventSystemSleep), .preventSystemSleep)
        XCTAssertEqual(executor.commands.count, 4)
    }

    func testSleepPolicyErrorLocalizedDescriptions() {
        XCTAssertNotNil(SleepPolicyError.commandFailed.errorDescription)
        XCTAssertNotNil(SleepPolicyError.policyUnreadable.errorDescription)
        XCTAssertNotNil(SleepPolicyError.policyStateIndeterminate.errorDescription)
        XCTAssertNotNil(SleepPolicyError.authorizationCancelled.errorDescription)
        XCTAssertNotNil(SleepPolicyError.authorizationFailed(1).errorDescription)
        XCTAssertTrue(SleepPolicyError.authorizationCancelled.isAuthorizationCancelled)
        XCTAssertFalse(SleepPolicyError.commandFailed.isAuthorizationCancelled)
    }
}

private final class PMSetExecutorSpy: PMSetCommandExecuting, @unchecked Sendable {
    private var results: [Result<PMSetCommandResult, Error>]
    private(set) var commands: [PMSetCommand] = []

    init(results: [Result<PMSetCommandResult, Error>]) {
        self.results = results
    }

    func execute(_ command: PMSetCommand) throws -> PMSetCommandResult {
        commands.append(command)
        guard !results.isEmpty else {
            throw TestError.exhausted
        }
        return try results.removeFirst().get()
    }
}

private enum TestError: Error {
    case exhausted
}
