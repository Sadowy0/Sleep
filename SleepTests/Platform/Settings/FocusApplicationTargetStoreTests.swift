import XCTest
@testable import Sleep

final class FocusApplicationTargetStoreTests: XCTestCase {
    func testDopplerFocusIdentityDoesNotComeFromNameOrApplicationPaths() {
        let genericApplicationGroup = FocusApplicationTarget(
            bundleIdentifier: "com.example.editor",
            displayName: "Doppler",
            applicationPaths: ["/Applications/Editor.app"]
        )
        let dopplerManager = FocusApplicationTarget(
            bundleIdentifier: FocusApplicationTarget.dopplerManagerBundleIdentifier,
            displayName: "Manager"
        )
        let dopplerInstances = FocusApplicationTarget(
            bundleIdentifier: "com.example.browser",
            displayName: "Applications",
            applicationPaths: ["/Applications/Doppler/Instances/one/Applications/Browser.app"],
            dopplerInstanceApplicationsRootPath: "/Applications/Doppler/Instances"
        )

        XCTAssertFalse(genericApplicationGroup.isDopplerFocusTarget)
        XCTAssertTrue(dopplerManager.isDopplerFocusTarget)
        XCTAssertTrue(dopplerInstances.isDopplerFocusTarget)
    }

    func testFocusGroupIdentityKeepsDopplerGroupSeparateFromItsMemberApps() {
        let doppler = FocusApplicationTarget(
            bundleIdentifier: "com.example.browser",
            displayName: "Doppler",
            bundleIdentifiers: ["com.example.browser"],
            applicationPaths: ["/Applications/Doppler/Instances/one/Applications/slot/Browser.app"],
            dopplerInstanceApplicationsRootPath: "/Applications/Doppler/Instances"
        )
        let member = FocusApplicationTarget(
            bundleIdentifier: "com.example.browser",
            displayName: "Browser"
        )

        XCTAssertTrue(doppler.representsSameFocusGroup(as: doppler))
        XCTAssertFalse(member.representsSameFocusGroup(as: doppler))
        XCTAssertFalse(doppler.representsSameFocusGroup(as: member))
        XCTAssertFalse(doppler.representsSameFocusGroup(as: nil))
    }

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

    func testMultiSelectPersistsMigratesLegacyAndFiltersSystemTargets() {
        let suite = "FocusApplicationTargetStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let legacy = FocusApplicationTarget(bundleIdentifier: "notion.id", displayName: "Notion")
        defaults.set(try? JSONEncoder().encode(legacy), forKey: "sleep.focusApplicationTarget")
        let store = UserDefaultsFocusApplicationTargetStore(defaults: defaults)
        XCTAssertEqual(store.selectedTargets, [legacy])

        let messenger = FocusApplicationTarget(
            bundleIdentifier: "com.apple.Safari.WebApp.77B7954F",
            displayName: "Messenger"
        )
        let finder = FocusApplicationTarget(bundleIdentifier: "com.apple.finder", displayName: "Finder")
        store.selectedTargets = [legacy, finder, messenger, legacy]
        XCTAssertEqual(store.selectedTargets, [legacy, messenger])
        XCTAssertNil(defaults.data(forKey: "sleep.focusApplicationTarget"))
    }
}
