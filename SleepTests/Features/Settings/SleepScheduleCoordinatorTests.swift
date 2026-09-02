import AppKit
import XCTest

@testable import Sleep

@MainActor
final class SleepScheduleCoordinatorTests: XCTestCase {
    func testStartingEnabledScheduleAppliesOnlyTheDuePolicy() {
        let store = ScheduleStoreSpy(schedule: enabledOvernightSchedule)
        let controller = SchedulePolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let coordinator = makeCoordinator(
            store: store,
            controller: controller,
            hour: 23
        )

        coordinator.start()

        XCTAssertEqual(controller.currentPolicyRequests, 1)
        XCTAssertEqual(controller.setRequests, [.preventSystemSleep])
        XCTAssertEqual(controller.currentPolicy, .preventSystemSleep)
    }

    func testStartingEnabledScheduleDoesNotWriteWhenPolicyAlreadyMatches() {
        let store = ScheduleStoreSpy(schedule: enabledOvernightSchedule)
        let controller = SchedulePolicyControllerSpy(currentPolicy: .preventSystemSleep)
        let coordinator = makeCoordinator(
            store: store,
            controller: controller,
            hour: 23
        )

        coordinator.start()

        XCTAssertEqual(controller.currentPolicyRequests, 1)
        XCTAssertTrue(controller.setRequests.isEmpty)
    }

    func testDisabledScheduleDoesNotReadOrWriteTheHostPolicy() {
        let store = ScheduleStoreSpy(schedule: .defaultSchedule)
        let controller = SchedulePolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let coordinator = makeCoordinator(
            store: store,
            controller: controller,
            hour: 23
        )

        coordinator.start()

        XCTAssertEqual(controller.currentPolicyRequests, 0)
        XCTAssertTrue(controller.setRequests.isEmpty)
    }

    func testUpdatingTheSchedulePersistsItAndAppliesTheCurrentPolicy() throws {
        let store = ScheduleStoreSpy(schedule: .defaultSchedule)
        let controller = SchedulePolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let coordinator = makeCoordinator(
            store: store,
            controller: controller,
            hour: 23
        )

        try coordinator.updateSchedule(enabledOvernightSchedule)

        XCTAssertEqual(store.savedSchedules, [enabledOvernightSchedule])
        XCTAssertEqual(controller.setRequests, [.preventSystemSleep])
    }

    func testInvalidScheduleIsNotPersistedOrApplied() {
        let store = ScheduleStoreSpy(schedule: .defaultSchedule)
        let controller = SchedulePolicyControllerSpy(currentPolicy: .allowSystemSleep)
        let coordinator = makeCoordinator(
            store: store,
            controller: controller,
            hour: 23
        )
        let invalidSchedule = SleepSchedule(
            isEnabled: true,
            turnOffSleepMinute: 12 * 60,
            turnOnSleepMinute: 12 * 60
        )

        XCTAssertThrowsError(try coordinator.updateSchedule(invalidSchedule)) { error in
            XCTAssertEqual(error as? SleepScheduleError, .invalidTimes)
        }
        XCTAssertTrue(store.savedSchedules.isEmpty)
        XCTAssertTrue(controller.setRequests.isEmpty)
    }

    private var enabledOvernightSchedule: SleepSchedule {
        SleepSchedule(
            isEnabled: true,
            turnOffSleepMinute: 22 * 60,
            turnOnSleepMinute: 7 * 60
        )
    }

    private func makeCoordinator(
        store: ScheduleStoreSpy,
        controller: SchedulePolicyControllerSpy,
        hour: Int
    ) -> SleepScheduleCoordinator {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let date =
            calendar.date(
                from: DateComponents(
                    calendar: calendar,
                    timeZone: calendar.timeZone,
                    year: 2026,
                    month: 9,
                    day: 2,
                    hour: hour,
                    minute: 0
                )
            ) ?? Date.distantPast
        return SleepScheduleCoordinator(
            store: store,
            sleepController: controller,
            notificationCenter: NotificationCenter(),
            workspaceNotificationCenter: NotificationCenter(),
            now: { date },
            calendar: calendar,
            observesSystemEvents: false
        )
    }
}

private final class ScheduleStoreSpy: SleepScheduleStoring {
    private let loadedSchedule: SleepSchedule
    private(set) var savedSchedules: [SleepSchedule] = []

    init(schedule: SleepSchedule) {
        loadedSchedule = schedule
    }

    func loadSchedule() -> SleepSchedule {
        loadedSchedule
    }

    func saveSchedule(_ schedule: SleepSchedule) {
        savedSchedules.append(schedule)
    }
}

@MainActor
private final class SchedulePolicyControllerSpy: SleepPolicyControlling {
    private(set) var currentPolicy: SleepPolicy
    private(set) var currentPolicyRequests = 0
    private(set) var setRequests: [SleepPolicy] = []

    init(currentPolicy: SleepPolicy) {
        self.currentPolicy = currentPolicy
    }

    func currentPolicy(
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    ) {
        currentPolicyRequests += 1
        completion(.success(currentPolicy))
    }

    func setPolicy(
        _ policy: SleepPolicy,
        completion: @escaping @MainActor (Result<SleepPolicy, Error>) -> Void
    ) {
        setRequests.append(policy)
        currentPolicy = policy
        completion(.success(policy))
    }
}
