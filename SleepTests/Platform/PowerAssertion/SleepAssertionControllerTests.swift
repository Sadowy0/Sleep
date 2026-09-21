import XCTest
@testable import Sleep

@MainActor
final class SleepAssertionControllerTests: XCTestCase {
    func testStartingAndStoppingSessionCreatesAndReleasesOneAssertion() {
        let assertions = AssertionManagerSpy()
        let controller = SleepAssertionController(assertions: assertions)

        controller.setPolicy(.preventSystemSleep) { _ in }
        controller.setPolicy(.preventSystemSleep) { _ in }
        controller.setPolicy(.allowSystemSleep) { _ in }

        XCTAssertEqual(assertions.createdNames, ["Sleep Focus Session"])
        XCTAssertEqual(assertions.releasedIdentifiers, [42])
    }

    func testFailedStartDoesNotReportAnActiveSession() {
        let assertions = AssertionManagerSpy(error: AssertionTestError.failed)
        let controller = SleepAssertionController(assertions: assertions)
        var result: Result<SleepPolicy, Error>?

        controller.setPolicy(.preventSystemSleep) { result = $0 }

        XCTAssertNotNil(result)
        XCTAssertThrowsError(try result?.get())
        controller.currentPolicy {
            XCTAssertEqual(try? $0.get(), .allowSystemSleep)
        }
    }

    func testSelectedFocusApplicationNamesTheNextAssertion() {
        let assertions = AssertionManagerSpy()
        let controller = SleepAssertionController(assertions: assertions)
        controller.setFocusApplication(
            FocusApplicationTarget(bundleIdentifier: "com.example.editor", displayName: "Editor")
        )

        controller.setPolicy(.preventSystemSleep) { _ in }

        XCTAssertEqual(assertions.createdNames, ["Sleep Focus: Editor"])
    }
}

private final class AssertionManagerSpy: SleepAssertionManaging {
    let error: Error?
    private(set) var createdNames: [String] = []
    private(set) var releasedIdentifiers: [IOPMAssertionID] = []

    init(error: Error? = nil) { self.error = error }

    func createIdleSleepAssertion(named name: String) throws -> IOPMAssertionID {
        if let error { throw error }
        createdNames.append(name)
        return 42
    }

    func releaseAssertion(_ identifier: IOPMAssertionID) {
        releasedIdentifiers.append(identifier)
    }
}

private enum AssertionTestError: Error { case failed }
