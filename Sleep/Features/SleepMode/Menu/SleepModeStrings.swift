import Foundation

enum SleepModeStrings {
    static var turnOffSleep: String {
        String(localized: "sleep.menu.turnOff", defaultValue: "Turn off sleep")
    }

    static var turnOnSleep: String {
        String(localized: "sleep.menu.turnOn", defaultValue: "Turn on sleep")
    }

    static var checking: String {
        String(localized: "sleep.menu.checking", defaultValue: "Checking system sleep…")
    }

    static var settings: String {
        String(localized: "sleep.menu.settings", defaultValue: "Sleep Settings…")
    }

    static var focusApplication: String {
        String(localized: "sleep.focus.menu.title", defaultValue: "Focus Application")
    }

    static var focusDopplerApplications: String {
        String(localized: "sleep.focus.menu.doppler", defaultValue: "All Doppler applications")
    }

    static var chooseFocusApplication: String {
        String(localized: "sleep.focus.menu.choose", defaultValue: "Choose running application…")
    }

    static var stopFocus: String {
        String(localized: "sleep.focus.menu.stop", defaultValue: "Stop focus")
    }

    static var focusErrorTitle: String {
        String(localized: "sleep.focus.error.title", defaultValue: "Cannot start application focus")
    }

    static var lowPowerModeErrorTitle: String {
        String(localized: "sleep.focus.error.lowPowerTitle", defaultValue: "Cannot enable Low Power Mode")
    }

    static var lowPowerModeErrorMessage: String {
        String(
            localized: "sleep.focus.error.lowPowerMessage",
            defaultValue: "Sleep could not change the battery Low Power Mode setting. Check administrator authorization and try again."
        )
    }

    static var focusDopplerUnavailable: String {
        String(localized: "sleep.focus.error.unavailable", defaultValue: "Doppler is not installed in /Applications.")
    }

    static var focusDopplerNoApplications: String {
        String(localized: "sleep.focus.error.noApplications", defaultValue: "No Doppler applications are assigned to instances.")
    }

    static var focusDopplerNotRunning: String {
        String(localized: "sleep.focus.error.notRunning", defaultValue: "No Doppler instance application is currently running.")
    }

    static var quit: String {
        String(localized: "sleep.menu.quit", defaultValue: "Quit Sleep")
    }

    static var tooltipSleepOn: String {
        String(localized: "sleep.tooltip.enabled", defaultValue: "System sleep is on")
    }

    static var tooltipSleepOff: String {
        String(localized: "sleep.tooltip.disabled", defaultValue: "System sleep is off")
    }

    static var operationFailedTitle: String {
        String(localized: "sleep.error.title", defaultValue: "Cannot change system sleep")
    }

    static var operationFailedMessage: String {
        String(
            localized: "sleep.error.message",
            defaultValue: "Sleep could not verify or update the system sleep setting."
        )
    }

    static func title(for policy: SleepPolicy) -> String {
        switch policy {
        case .allowSystemSleep: turnOffSleep
        case .preventSystemSleep: turnOnSleep
        }
    }

    static func statusDescription(for policy: SleepPolicy) -> String {
        switch policy {
        case .allowSystemSleep: tooltipSleepOn
        case .preventSystemSleep: tooltipSleepOff
        }
    }
}
