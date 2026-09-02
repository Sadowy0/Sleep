import Foundation
import XCTest

@testable import Sleep

final class SleepScheduleTests: XCTestCase {
    func testDisabledScheduleDoesNotRequestAPolicy() {
        let schedule = SleepSchedule(
            isEnabled: false,
            turnOffSleepMinute: 22 * 60,
            turnOnSleepMinute: 7 * 60
        )

        XCTAssertNil(schedule.policy(atMinute: 23 * 60))
    }

    func testDaytimeSchedulePreventsSleepOnlyInsideTheConfiguredInterval() {
        let schedule = SleepSchedule(
            isEnabled: true,
            turnOffSleepMinute: 9 * 60,
            turnOnSleepMinute: 17 * 60
        )

        XCTAssertEqual(schedule.policy(atMinute: 8 * 60 + 59), .allowSystemSleep)
        XCTAssertEqual(schedule.policy(atMinute: 9 * 60), .preventSystemSleep)
        XCTAssertEqual(schedule.policy(atMinute: 16 * 60 + 59), .preventSystemSleep)
        XCTAssertEqual(schedule.policy(atMinute: 17 * 60), .allowSystemSleep)
    }

    func testOvernightSchedulePreventsSleepAcrossMidnight() {
        let schedule = SleepSchedule(
            isEnabled: true,
            turnOffSleepMinute: 22 * 60,
            turnOnSleepMinute: 7 * 60
        )

        XCTAssertEqual(schedule.policy(atMinute: 21 * 60 + 59), .allowSystemSleep)
        XCTAssertEqual(schedule.policy(atMinute: 22 * 60), .preventSystemSleep)
        XCTAssertEqual(schedule.policy(atMinute: 2 * 60), .preventSystemSleep)
        XCTAssertEqual(schedule.policy(atMinute: 7 * 60), .allowSystemSleep)
    }

    func testMatchingTimesAreRejected() {
        let schedule = SleepSchedule(
            isEnabled: true,
            turnOffSleepMinute: 12 * 60,
            turnOnSleepMinute: 12 * 60
        )

        XCTAssertFalse(schedule.isValid)
        XCTAssertNil(schedule.policy(atMinute: 12 * 60))
    }

    func testNextTransitionReturnsTheNextDailyBoundary() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let schedule = SleepSchedule(
            isEnabled: true,
            turnOffSleepMinute: 22 * 60,
            turnOnSleepMinute: 7 * 60
        )
        let date = makeDate(hour: 20, minute: 30, calendar: calendar)

        let next = schedule.nextTransition(after: date, calendar: calendar)

        XCTAssertEqual(next, makeDate(hour: 22, minute: 0, calendar: calendar))
    }

    private func makeDate(hour: Int, minute: Int, calendar: Calendar) -> Date {
        calendar.date(
            from: DateComponents(
                calendar: calendar,
                timeZone: calendar.timeZone,
                year: 2026,
                month: 9,
                day: 2,
                hour: hour,
                minute: minute
            )
        ) ?? Date.distantPast
    }
}
