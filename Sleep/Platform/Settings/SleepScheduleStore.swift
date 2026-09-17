import Foundation

protocol SleepScheduleStoring: AnyObject {
    func loadSchedule() -> SleepSchedule
    func saveSchedule(_ schedule: SleepSchedule)
}

final class UserDefaultsSleepScheduleStore: SleepScheduleStoring {
    private enum Key {
        static let schedule = "io.github.sadowy0.sleep.schedule.v2"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadSchedule() -> SleepSchedule {
        guard
            let data = defaults.data(forKey: Key.schedule),
            let schedule = try? JSONDecoder().decode(SleepSchedule.self, from: data),
            schedule.isValid,
            !schedule.sleepHours.isEmpty
        else {
            return .defaultSchedule
        }
        return schedule
    }

    func saveSchedule(_ schedule: SleepSchedule) {
        guard schedule.isValid, let data = try? JSONEncoder().encode(schedule) else {
            return
        }
        defaults.set(data, forKey: Key.schedule)
    }
}
