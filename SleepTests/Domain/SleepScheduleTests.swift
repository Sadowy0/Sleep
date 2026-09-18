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

    func testActiveHoursAllowSleepWhileOtherHoursPreventSleep() {
        let activeHours: Set<Int> = [22, 23, 0, 1, 2, 3, 4, 5, 6]
        let schedule = SleepSchedule(
            isEnabled: true,
            activeHours: activeHours
        )

        // Hour 21: not in activeHours -> sleep off (prevent sleep / Mac awake)
        XCTAssertEqual(schedule.policy(atHour: 21), .preventSystemSleep)
        // Hour 22: in activeHours (blue) -> sleep on (allow sleep)
        XCTAssertEqual(schedule.policy(atHour: 22), .allowSystemSleep)
        // Hour 2: in activeHours (blue) -> sleep on (allow sleep)
        XCTAssertEqual(schedule.policy(atHour: 2), .allowSystemSleep)
        // Hour 7: not in activeHours -> sleep off (prevent sleep / Mac awake)
        XCTAssertEqual(schedule.policy(atHour: 7), .preventSystemSleep)
    }

    func testInvalidHoursAreRejected() {
        let schedule = SleepSchedule(
            isEnabled: true,
            activeHours: [10, 25, -1]
        )

        XCTAssertFalse(schedule.isValid)
        XCTAssertNil(schedule.policy(atHour: 10))
    }

    func testNextTransitionReturnsTheNextHourBoundaryWherePolicyChanges() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let schedule = SleepSchedule(
            isEnabled: true,
            activeHours: [22, 23, 0, 1, 2, 3, 4, 5, 6]
        )

        let eveningDate = makeDate(hour: 20, minute: 30, calendar: calendar)
        let nextStart = schedule.nextTransition(after: eveningDate, calendar: calendar)
        XCTAssertEqual(nextStart, makeDate(hour: 22, minute: 0, calendar: calendar))

        let nightDate = makeDate(hour: 22, minute: 15, calendar: calendar)
        let nextEnd = schedule.nextTransition(after: nightDate, calendar: calendar)
        XCTAssertEqual(nextEnd, makeDate(hour: 7, minute: 0, day: 3, calendar: calendar))
    }

    func testActiveHoursPropertyMatchesSleepHours() {
        let schedule = SleepSchedule(isEnabled: true, activeHours: [1, 2, 3])
        XCTAssertEqual(schedule.activeHours, [1, 2, 3])
        XCTAssertEqual(schedule.sleepHours, [1, 2, 3])
    }

    func testInitWithActiveHoursConvenience() {
        let schedule = SleepSchedule(isEnabled: false, activeHours: [4, 5, 6])
        XCTAssertFalse(schedule.isEnabled)
        XCTAssertEqual(schedule.sleepHours, [4, 5, 6])
    }

    func testDefaultScheduleConfigurationAndHours() {
        let def = SleepSchedule.defaultSchedule
        XCTAssertFalse(def.isEnabled)
        XCTAssertTrue(def.isValid)
        XCTAssertEqual(def.sleepHours, SleepSchedule.defaultSleepHours)
    }

    func testPolicyAtDateWithCalendar() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let schedule = SleepSchedule(isEnabled: true, activeHours: [10, 11])

        let tenAM = makeDate(hour: 10, minute: 30, calendar: calendar)
        XCTAssertEqual(schedule.policy(at: tenAM, calendar: calendar), .allowSystemSleep)

        let twoPM = makeDate(hour: 14, minute: 0, calendar: calendar)
        XCTAssertEqual(schedule.policy(at: twoPM, calendar: calendar), .preventSystemSleep)
    }

    func testNextTransitionWhenAllHoursAreInactiveReturnsNil() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let schedule = SleepSchedule(isEnabled: true, sleepHours: [])

        let date = makeDate(hour: 12, minute: 0, calendar: calendar)
        XCTAssertNil(schedule.nextTransition(after: date, calendar: calendar))
    }

    func testScheduleCodableRoundtrip() throws {
        let original = SleepSchedule(isEnabled: true, activeHours: [0, 8, 12, 16, 23])
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(SleepSchedule.self, from: data)
        XCTAssertEqual(original, decoded)
    }

    func testSleepPolicyCustomStringConvertible() {
        XCTAssertEqual(SleepPolicy.allowSystemSleep.description, "allowSystemSleep")
        XCTAssertEqual(SleepPolicy.preventSystemSleep.description, "preventSystemSleep")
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
