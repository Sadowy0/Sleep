import Foundation

@MainActor
protocol SleepScheduleManaging: AnyObject {
    var schedule: SleepSchedule { get }

    func start()
    func updateSchedule(_ schedule: SleepSchedule) throws
}

enum SleepScheduleError: Error, Equatable, Sendable {
    case invalidTimes
}
