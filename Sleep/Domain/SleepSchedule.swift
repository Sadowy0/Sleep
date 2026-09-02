import Foundation

/// A daily interval during which automatic system sleep is prevented.
///
/// The schedule intentionally maps to the same two persistent policies that
/// the rest of the app exposes. It contains no system or UI dependencies.
struct SleepSchedule: Codable, Equatable, Sendable {
    static let minutesPerDay = 24 * 60
    static let defaultSchedule = SleepSchedule(
        isEnabled: false,
        turnOffSleepMinute: 22 * 60,
        turnOnSleepMinute: 7 * 60
    )

    let isEnabled: Bool
    let turnOffSleepMinute: Int
    let turnOnSleepMinute: Int

    var isValid: Bool {
        Self.isValidMinute(turnOffSleepMinute)
            && Self.isValidMinute(turnOnSleepMinute)
            && turnOffSleepMinute != turnOnSleepMinute
    }

    /// Returns the policy that should apply at a local minute of the day.
    /// A schedule can span midnight, for example 22:00 to 07:00.
    func policy(atMinute minute: Int) -> SleepPolicy? {
        guard isEnabled, isValid, Self.isValidMinute(minute) else {
            return nil
        }

        let shouldPreventSleep: Bool
        if turnOffSleepMinute < turnOnSleepMinute {
            shouldPreventSleep = minute >= turnOffSleepMinute && minute < turnOnSleepMinute
        } else {
            shouldPreventSleep = minute >= turnOffSleepMinute || minute < turnOnSleepMinute
        }

        return shouldPreventSleep ? .preventSystemSleep : .allowSystemSleep
    }

    func policy(at date: Date, calendar: Calendar) -> SleepPolicy? {
        let minute =
            calendar.component(.hour, from: date) * 60
            + calendar.component(.minute, from: date)
        return policy(atMinute: minute)
    }

    /// Finds the first configured boundary strictly after `date` in the
    /// current local calendar. The caller enforces the current policy first,
    /// so an exact boundary is intentionally considered already due.
    func nextTransition(after date: Date, calendar: Calendar) -> Date? {
        guard isEnabled, isValid else { return nil }

        let today = calendar.startOfDay(for: date)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)
        let days = [today, tomorrow].compactMap { $0 }
        let candidateMinutes = [turnOffSleepMinute, turnOnSleepMinute]

        return
            days
            .flatMap { day in
                candidateMinutes.compactMap { minute in
                    calendar.date(
                        bySettingHour: minute / 60,
                        minute: minute % 60,
                        second: 0,
                        of: day
                    )
                }
            }
            .filter { $0 > date }
            .min()
    }

    private static func isValidMinute(_ minute: Int) -> Bool {
        (0..<minutesPerDay).contains(minute)
    }
}
