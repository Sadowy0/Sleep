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

    static var retry: String {
        String(localized: "sleep.menu.retry", defaultValue: "Try again")
    }

    static var settings: String {
        String(localized: "sleep.menu.settings", defaultValue: "Sleep Settings…")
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
}
