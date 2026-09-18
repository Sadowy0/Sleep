import Foundation
import XCTest

@testable import Sleep

final class SleepScheduleStoreTests: XCTestCase {
    func testStorePersistsAndRestoresAValidSchedule() {
        let defaults = makeDefaults()
        defer { defaults.removePersistentDomain(forName: defaultsSuiteName) }
        let store = UserDefaultsSleepScheduleStore(defaults: defaults)
        let schedule = SleepSchedule(
            isEnabled: true,
            activeHours: [8, 9, 10, 18, 19]
        )

        store.saveSchedule(schedule)

        XCTAssertEqual(store.loadSchedule(), schedule)
    }

    func testStoreFallsBackToTheDisabledDefaultForMalformedData() {
        let defaults = makeDefaults()
        defer { defaults.removePersistentDomain(forName: defaultsSuiteName) }
        defaults.set(Data("not a schedule".utf8), forKey: "io.github.sadowy0.sleep.schedule.v2")
        let store = UserDefaultsSleepScheduleStore(defaults: defaults)

        XCTAssertEqual(store.loadSchedule(), .defaultSchedule)
    }

    func testStoreFallsBackToDefaultScheduleWhenSleepHoursAreEmpty() {
        let defaults = makeDefaults()
        defer { defaults.removePersistentDomain(forName: defaultsSuiteName) }
        let emptySchedule = SleepSchedule(isEnabled: false, activeHours: [])
        let data = try! JSONEncoder().encode(emptySchedule)
        defaults.set(data, forKey: "io.github.sadowy0.sleep.schedule.v2")
        let store = UserDefaultsSleepScheduleStore(defaults: defaults)

        XCTAssertEqual(store.loadSchedule(), .defaultSchedule)
    }

    func testStorePersistsAndRestoresManualPolicy() {
        let defaults = makeDefaults()
        defer { defaults.removePersistentDomain(forName: defaultsSuiteName) }
        let store = UserDefaultsSleepScheduleStore(defaults: defaults)

        XCTAssertNil(store.loadManualPolicy())

        store.saveManualPolicy(.preventSystemSleep)
        XCTAssertEqual(store.loadManualPolicy(), .preventSystemSleep)

        store.saveManualPolicy(.allowSystemSleep)
        XCTAssertEqual(store.loadManualPolicy(), .allowSystemSleep)
    }

    func testStoreOverwritesExistingSchedule() {
        let defaults = makeDefaults()
        defer { defaults.removePersistentDomain(forName: defaultsSuiteName) }
        let store = UserDefaultsSleepScheduleStore(defaults: defaults)

        let initial = SleepSchedule(isEnabled: false, activeHours: [1, 2, 3])
        store.saveSchedule(initial)
        XCTAssertEqual(store.loadSchedule(), initial)

        let updated = SleepSchedule(isEnabled: true, activeHours: [7, 8, 9, 10])
        store.saveSchedule(updated)
        XCTAssertEqual(store.loadSchedule(), updated)
    }

    func testStoreIgnoresInvalidScheduleWhenSaving() {
        let defaults = makeDefaults()
        defer { defaults.removePersistentDomain(forName: defaultsSuiteName) }
        let store = UserDefaultsSleepScheduleStore(defaults: defaults)

        let valid = SleepSchedule(isEnabled: true, activeHours: [8, 9])
        store.saveSchedule(valid)
        XCTAssertEqual(store.loadSchedule(), valid)

        let invalid = SleepSchedule(isEnabled: false, activeHours: [25, 99])
        store.saveSchedule(invalid)
        // Remains original valid schedule
        XCTAssertEqual(store.loadSchedule(), valid)
    }

    func testStoreHandlesInvalidManualPolicyIntegerGracefully() {
        let defaults = makeDefaults()
        defer { defaults.removePersistentDomain(forName: defaultsSuiteName) }
        let store = UserDefaultsSleepScheduleStore(defaults: defaults)

        defaults.set(999, forKey: "io.github.sadowy0.sleep.manualPolicy")
        XCTAssertNil(store.loadManualPolicy())
    }

    private var defaultsSuiteName: String {
        "io.github.sadowy0.sleep.tests.\(name)"
    }

    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: defaultsSuiteName) ?? .standard
    }
}
