import Foundation
import XCTest

@testable import Sleep

final class SleepScheduleTests: XCTestCase {
    func testDisabledScheduleDoesNotRequestAPolicy() {
        let schedule = SleepSchedule(
            isEnabled: false,
            sleepHours: [22, 23]
        )

        XCTAssertNil(schedule.policy(atHour: 22))
    }

    func testSleepHoursAllowSleepWhileOtherHoursKeepMacAwake() {
        let sleepHours: Set<Int> = [22, 23, 0, 1, 2, 3, 4, 5, 6]
        let schedule = SleepSchedule(
            isEnabled: true,
            sleepHours: sleepHours
        )

        // Hour 21: not in sleepHours -> sleep off (prevent sleep)
        XCTAssertEqual(schedule.policy(atHour: 21), .preventSystemSleep)
        // Hour 22: in sleepHours -> sleep on (allow sleep)
        XCTAssertEqual(schedule.policy(atHour: 22), .allowSystemSleep)
        // Hour 2: in sleepHours -> sleep on (allow sleep)
        XCTAssertEqual(schedule.policy(atHour: 2), .allowSystemSleep)
        // Hour 7: not in sleepHours -> sleep off (prevent sleep)
        XCTAssertEqual(schedule.policy(atHour: 7), .preventSystemSleep)
    }

    func testInvalidHoursAreRejected() {
        let schedule = SleepSchedule(
            isEnabled: true,
            sleepHours: [10, 25, -1]
        )

        XCTAssertFalse(schedule.isValid)
        XCTAssertNil(schedule.policy(atHour: 10))
    }

    func testNextTransitionReturnsTheNextHourBoundaryWherePolicyChanges() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let schedule = SleepSchedule(
            isEnabled: true,
            sleepHours: [22, 23, 0, 1, 2, 3, 4, 5, 6]
        )

        let eveningDate = makeDate(hour: 20, minute: 30, calendar: calendar)
        let nextStart = schedule.nextTransition(after: eveningDate, calendar: calendar)
        XCTAssertEqual(nextStart, makeDate(hour: 22, minute: 0, calendar: calendar))

        let nightDate = makeDate(hour: 22, minute: 15, calendar: calendar)
        let nextEnd = schedule.nextTransition(after: nightDate, calendar: calendar)
        XCTAssertEqual(nextEnd, makeDate(hour: 7, minute: 0, day: 3, calendar: calendar))
    }

    private func makeDate(hour: Int, minute: Int, day: Int = 2, calendar: Calendar) -> Date {
        calendar.date(
            from: DateComponents(
                calendar: calendar,
                timeZone: calendar.timeZone,
                year: 2026,
                month: 9,
                day: day,
                hour: hour,
                minute: minute
            )
        ) ?? Date.distantPast
    }
}
