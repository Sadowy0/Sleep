import Foundation

/// The two fixed persistent system-sleep policies exposed by Sleep.
enum SleepPolicy: Int, CaseIterable, Sendable {
    /// `pmset disablesleep 0`: macOS may sleep automatically.
    case allowSystemSleep = 0

    /// `pmset disablesleep 1`: automatic system sleep is disabled.
    case preventSystemSleep = 1

    var toggled: SleepPolicy {
        switch self {
        case .allowSystemSleep:
            .preventSystemSleep
        case .preventSystemSleep:
            .allowSystemSleep
        }
    }

    var isSystemSleepEnabled: Bool {
        self == .allowSystemSleep
    }
}
