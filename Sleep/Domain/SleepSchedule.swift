import Foundation

/// A daily schedule defining the hours (0...23) during which system sleep
/// is enabled (on). During hours not in `sleepHours`, system sleep is prevented (off/awake).
///
/// The schedule maps to the same two persistent policies that the rest
/// of the app exposes. It contains no system or UI dependencies.
struct SleepSchedule: Codable, Equatable, Sendable {
    static let hoursPerDay = 24
    static let defaultSleepHours: Set<Int> = [23, 0, 1, 2, 3, 4, 5, 6]
    static let defaultSchedule = SleepSchedule(
        isEnabled: false,
        sleepHours: defaultSleepHours
    )

    let isEnabled: Bool
    let sleepHours: Set<Int>

    var activeHours: Set<Int> {
        sleepHours
    }

    init(isEnabled: Bool, sleepHours: Set<Int> = Self.defaultSleepHours) {
        self.isEnabled = isEnabled
        self.sleepHours = sleepHours
    }

    init(isEnabled: Bool, activeHours: Set<Int>) {
        self.isEnabled = isEnabled
        self.sleepHours = activeHours
    }

    var isValid: Bool {
        sleepHours.allSatisfy { (0..<Self.hoursPerDay).contains($0) }
    }

    /// Returns the policy that should apply at a given hour of the day (0...23).
    /// Blue hours (in `sleepHours`) mean system sleep is ON (.allowSystemSleep).
    /// Other hours mean system sleep is OFF (.preventSystemSleep).
    func policy(atHour hour: Int) -> SleepPolicy? {
        guard isEnabled, isValid, (0..<Self.hoursPerDay).contains(hour) else {
            return nil
        }
        return sleepHours.contains(hour) ? .allowSystemSleep : .preventSystemSleep
    }

    func policy(at date: Date, calendar: Calendar) -> SleepPolicy? {
        guard isEnabled, isValid else { return nil }
        let hour = calendar.component(.hour, from: date)
        return policy(atHour: hour)
    }

    /// Finds the first transition date strictly after `date` where the policy changes.
    func nextTransition(after date: Date, calendar: Calendar) -> Date? {
        guard isEnabled, isValid else { return nil }
        guard let currentPolicy = policy(at: date, calendar: calendar) else { return nil }

        let currentHour = calendar.component(.hour, from: date)
        let startOfCurrentHour = calendar.date(
            bySettingHour: currentHour,
            minute: 0,
            second: 0,
            of: date
        ) ?? date

        for offset in 1...25 {
            guard let candidate = calendar.date(byAdding: .hour, value: offset, to: startOfCurrentHour) else {
                continue
            }
            if candidate > date {
                if let candidatePolicy = policy(at: candidate, calendar: calendar), candidatePolicy != currentPolicy {
                    return candidate
                }
            }
        }

        return nil
    }
}
