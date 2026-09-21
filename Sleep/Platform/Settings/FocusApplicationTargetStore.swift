import Foundation

struct FocusApplicationTarget: Codable, Equatable, Sendable {
    let bundleIdentifier: String
    let displayName: String
}

protocol FocusApplicationTargetStoring: AnyObject {
    var selectedTarget: FocusApplicationTarget? { get set }
}

final class UserDefaultsFocusApplicationTargetStore: FocusApplicationTargetStoring {
    private enum Key {
        static let selectedTarget = "sleep.focusApplicationTarget"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var selectedTarget: FocusApplicationTarget? {
        get {
            guard let data = defaults.data(forKey: Key.selectedTarget) else { return nil }
            return try? JSONDecoder().decode(FocusApplicationTarget.self, from: data)
        }
        set {
            guard let newValue else {
                defaults.removeObject(forKey: Key.selectedTarget)
                return
            }
            defaults.set(try? JSONEncoder().encode(newValue), forKey: Key.selectedTarget)
        }
    }
}
