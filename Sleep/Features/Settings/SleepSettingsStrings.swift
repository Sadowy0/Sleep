import Foundation

enum SleepSettingsStrings {
    static var title: String {
        String(localized: "sleep.settings.title", defaultValue: "Settings")
    }

    static var open: String {
        String(localized: "sleep.settings.open", defaultValue: "Open Settings")
    }

    static var scheduleTitle: String {
        String(localized: "sleep.settings.schedule.title", defaultValue: "Schedule")
    }

    static var enableSchedule: String {
        String(localized: "sleep.settings.schedule.enable", defaultValue: "Enable daily schedule")
    }

    static var turnOffSleepAt: String {
        String(localized: "sleep.settings.schedule.turnOffAt", defaultValue: "Turn off sleep at")
    }

    static var turnOnSleepAt: String {
        String(localized: "sleep.settings.schedule.turnOnAt", defaultValue: "Turn on sleep at")
    }

    static var scheduleDescription: String {
        String(
            localized: "sleep.settings.schedule.description",
            defaultValue: "Sleep stays off between these times while Sleep is running."
        )
    }

    static var saveSchedule: String {
        String(localized: "sleep.settings.schedule.save", defaultValue: "Save schedule")
    }

    static var scheduleTimesMustDiffer: String {
        String(
            localized: "sleep.settings.schedule.invalidTimes",
            defaultValue: "The two times must be different."
        )
    }

    static var scheduleSaved: String {
        String(localized: "sleep.settings.schedule.saved", defaultValue: "Schedule saved.")
    }

    static var scheduleDisabled: String {
        String(localized: "sleep.settings.schedule.disabled", defaultValue: "Schedule is off.")
    }

    static var loginTitle: String {
        String(localized: "sleep.settings.login.title", defaultValue: "Start at login")
    }

    static var loginDescription: String {
        String(
            localized: "sleep.settings.login.description",
            defaultValue: "Sleep starts automatically after you sign in."
        )
    }

    static var loginEnabled: String {
        String(localized: "sleep.settings.login.enabled", defaultValue: "Start at login is on.")
    }

    static var loginDisabled: String {
        String(localized: "sleep.settings.login.disabled", defaultValue: "Start at login is off.")
    }

    static var loginNeedsApproval: String {
        String(
            localized: "sleep.settings.login.needsApproval",
            defaultValue: "macOS needs approval in Login Items."
        )
    }

    static var openLoginItems: String {
        String(localized: "sleep.settings.login.open", defaultValue: "Open Login Items")
    }

    static var loginErrorTitle: String {
        String(localized: "sleep.settings.login.errorTitle", defaultValue: "Cannot update start at login")
    }

    static var loginErrorMessage: String {
        String(
            localized: "sleep.settings.login.errorMessage",
            defaultValue: "Sleep could not update the Login Items setting."
        )
    }

    static var permissionTitle: String {
        String(localized: "sleep.settings.permission.title", defaultValue: "Administrator permission")
    }

    static var permissionChecking: String {
        String(localized: "sleep.settings.permission.checking", defaultValue: "Checking permission…")
    }

    static var permissionReady: String {
        String(
            localized: "sleep.settings.permission.ready",
            defaultValue: "Ready — future changes do not require a password."
        )
    }

    static var permissionNeedsRepair: String {
        String(
            localized: "sleep.settings.permission.needsRepair",
            defaultValue: "Needs repair — authorise once to make future changes password-free."
        )
    }

    static var repairPermission: String {
        String(localized: "sleep.settings.permission.repair", defaultValue: "Repair permission")
    }

    static var permissionErrorTitle: String {
        String(localized: "sleep.settings.permission.errorTitle", defaultValue: "Cannot repair permission")
    }

    static var permissionErrorMessage: String {
        String(
            localized: "sleep.settings.permission.errorMessage",
            defaultValue: "Sleep could not repair administrator permission."
        )
    }
}
