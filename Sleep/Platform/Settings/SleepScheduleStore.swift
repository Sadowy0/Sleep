import Foundation

protocol SleepScheduleStoring: AnyObject {
    func loadSchedule() -> SleepSchedule
    func saveSchedule(_ schedule: SleepSchedule)
    func loadManualPolicy() -> SleepPolicy?
    func saveManualPolicy(_ policy: SleepPolicy)
}

final class UserDefaultsSleepScheduleStore: SleepScheduleStoring {
    private enum Key {
        static let schedule = "io.github.sadowy0.sleep.schedule.v2"
        static let manualPolicy = "io.github.sadowy0.sleep.manualPolicy"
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

    func loadManualPolicy() -> SleepPolicy? {
        guard defaults.object(forKey: Key.manualPolicy) != nil else { return nil }
        return SleepPolicy(rawValue: defaults.integer(forKey: Key.manualPolicy))
    }

    func saveManualPolicy(_ policy: SleepPolicy) {
        defaults.set(policy.rawValue, forKey: Key.manualPolicy)
    }
}
