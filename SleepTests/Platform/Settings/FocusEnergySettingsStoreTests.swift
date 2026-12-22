import XCTest
@testable import Sleep

final class FocusEnergySettingsStoreTests: XCTestCase {
    func testDefaultsToNotHidingAndPersistsTheWorkspaceEnergyPreference() {
        let suite = "FocusEnergySettingsStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsFocusEnergySettingsStore(defaults: defaults)

        XCTAssertFalse(store.hidesOtherApplications)

        store.hidesOtherApplications = true

        XCTAssertTrue(store.hidesOtherApplications)

        store.hidesOtherApplications = false

        XCTAssertFalse(store.hidesOtherApplications)
    }
}
