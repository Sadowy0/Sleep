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
            turnOffSleepMinute: 22 * 60,
            turnOnSleepMinute: 7 * 60
        )

        store.saveSchedule(schedule)

        XCTAssertEqual(store.loadSchedule(), schedule)
    }

    func testStoreFallsBackToTheDisabledDefaultForMalformedData() {
        let defaults = makeDefaults()
        defer { defaults.removePersistentDomain(forName: defaultsSuiteName) }
        defaults.set(Data("not a schedule".utf8), forKey: "io.github.sadowy0.sleep.schedule.v1")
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
