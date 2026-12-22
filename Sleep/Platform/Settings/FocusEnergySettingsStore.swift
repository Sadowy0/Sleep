import Foundation

protocol FocusEnergySettingsStoring: AnyObject {
    var hidesOtherApplications: Bool { get set }
}

/// Stores the workspace energy preference for Focus.
/// Power policy itself remains process-scoped and is never persisted.
final class UserDefaultsFocusEnergySettingsStore: FocusEnergySettingsStoring {
    private enum Key {
        static let hidesOtherApplications = "sleep.focusEnergy.hidesOtherApplications"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var hidesOtherApplications: Bool {
        get { defaults.object(forKey: Key.hidesOtherApplications) as? Bool ?? false }
        set { defaults.set(newValue, forKey: Key.hidesOtherApplications) }
    }
}
