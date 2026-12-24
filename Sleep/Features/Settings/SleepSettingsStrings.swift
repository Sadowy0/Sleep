import Foundation

enum SleepSettingsStrings {
    static var scheduleTitle: String {
        String(localized: "sleep.settings.schedule.title", defaultValue: "Daily Schedule")
    }

    static var loginTitle: String {
        String(localized: "sleep.settings.login.title", defaultValue: "Start at login")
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

    static var permissionNeedsRepair: String {
        String(
            localized: "sleep.settings.permission.needsRepair",
            defaultValue: "Needs repair — tap Repair to grant access once."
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

    static var tooltipSleepOn: String {
        String(localized: "sleep.settings.timeline.sleepOn", defaultValue: "Sleep on")
    }

    static var tooltipSleepOff: String {
        String(localized: "sleep.settings.timeline.sleepOff", defaultValue: "Sleep off")
    }

    static var tooltipNow: String {
        String(localized: "sleep.settings.timeline.now", defaultValue: "Now")
    }

    static var presetNight: String {
        String(localized: "sleep.settings.presets.night", defaultValue: "Night")
    }

    static var presetWork: String {
        String(localized: "sleep.settings.presets.work", defaultValue: "Work")
    }

    static var presetHome: String {
        String(localized: "sleep.settings.presets.home", defaultValue: "Home")
    }

    static var presetDay: String {
        String(localized: "sleep.settings.presets.day", defaultValue: "Day")
    }

    static var presetAllDay: String {
        String(localized: "sleep.settings.presets.allDay", defaultValue: "24h")
    }

    static var presetClear: String {
        String(localized: "sleep.settings.presets.clear", defaultValue: "Clear")
    }

    static var quickPresetsTitle: String {
        String(
            localized: "sleep.settings.presets.quickTitle",
            defaultValue: "Quick presets (disable sleep):"
        )
    }

    static var focusApplicationTitle: String {
        String(localized: "sleep.settings.focusApplication.title", defaultValue: "Focus application")
    }

    static var focusApplicationDescription: String {
        String(
            localized: "sleep.settings.focusApplication.description",
            defaultValue: "Choose a running app to end this focus session when it closes."
        )
    }

    static var focusApplicationSelected: String {
        String(localized: "sleep.settings.focusApplication.selected", defaultValue: "Focus ends when %@ closes.")
    }

    static var focusApplicationsSelected: String {
        String(localized: "sleep.settings.focusApplication.selectedMultiple", defaultValue: "Focus ends when %@ close.")
    }

    static var focusBackgroundSummary: String {
        String(
            localized: "sleep.settings.focusApplication.backgroundSummary",
            defaultValue: "Background apps in low-energy mode: %d."
        )
    }

    static var focusBackgroundThreadsSummary: String {
        String(
            localized: "sleep.settings.focusApplication.backgroundThreadsSummary",
            defaultValue: "Background apps in low-energy mode: %d (%d threads)."
        )
    }

    static var focusWaitingForApp: String {
        String(
            localized: "sleep.settings.focusApplication.waiting",
            defaultValue: "Waiting for %@ to open."
        )
    }

    static var focusPausedSleepOn: String {
        String(
            localized: "sleep.settings.focusApplication.pausedSleepOn",
            defaultValue: "Paused while system sleep is on (%@)."
        )
    }

    static var focusPausedBattery: String {
        String(
            localized: "sleep.settings.focusApplication.pausedBattery",
            defaultValue: "Paused while battery is low (%@)."
        )
    }

    static var focusPausedThermal: String {
        String(
            localized: "sleep.settings.focusApplication.pausedThermal",
            defaultValue: "Paused while Mac cools down (%@)."
        )
    }

    static var focusStatusActive: String {
        String(localized: "sleep.settings.focusApplication.statusActive", defaultValue: "%@ · Active")
    }

    static var focusStatusPausedApps: String {
        String(localized: "sleep.settings.focusApplication.statusPausedApps", defaultValue: "%@ · %d paused")
    }

    static var focusStatusPausedThreads: String {
        String(
            localized: "sleep.settings.focusApplication.statusPausedThreads",
            defaultValue: "%@ · %d paused · %d threads"
        )
    }

    static var focusStatusWaiting: String {
        String(localized: "sleep.settings.focusApplication.statusWaiting", defaultValue: "%@ · Waiting to launch")
    }

    static var focusStatusSleepOn: String {
        String(localized: "sleep.settings.focusApplication.statusSleepOn", defaultValue: "%@ · Paused (sleep on)")
    }

    static var focusStatusLowBattery: String {
        String(localized: "sleep.settings.focusApplication.statusLowBattery", defaultValue: "%@ · Paused (low battery)")
    }

    static var focusStatusThermal: String {
        String(localized: "sleep.settings.focusApplication.statusThermal", defaultValue: "%@ · Paused (cooling down)")
    }

    static var focusHideOtherApplications: String {
        String(localized: "sleep.settings.focusApplication.hideOthers", defaultValue: "Hide other apps")
    }

    static var indicatorTitle: String {
        String(localized: "sleep.settings.indicator.title", defaultValue: "Indicator")
    }

    static var indicatorFocus: String {
        String(localized: "sleep.settings.indicator.focus", defaultValue: "Focus")
    }

    static var indicatorBattery: String {
        String(localized: "sleep.settings.indicator.battery", defaultValue: "Battery")
    }
}
