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

    private var defaultsSuiteName: String {
        "io.github.sadowy0.sleep.tests.\(name)"
    }

    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: defaultsSuiteName) ?? .standard
    }
}
