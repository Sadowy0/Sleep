import XCTest
@testable import Sleep

final class FocusApplicationTargetStoreTests: XCTestCase {
    func testStoresAndClearsOnlyTheChosenApplicationIdentity() {
        let suite = "FocusApplicationTargetStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsFocusApplicationTargetStore(defaults: defaults)
        let expected = FocusApplicationTarget(bundleIdentifier: "com.example.editor", displayName: "Editor")

        store.selectedTarget = expected
        XCTAssertEqual(store.selectedTarget, expected)

        store.selectedTarget = nil
        XCTAssertNil(store.selectedTarget)
    }
}
