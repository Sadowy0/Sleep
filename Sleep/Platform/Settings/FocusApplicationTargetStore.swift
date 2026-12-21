import Foundation

struct FocusApplicationTarget: Codable, Equatable, Sendable {
    static let dopplerManagerBundleIdentifier = "ai.dopler.menubar"

    let bundleIdentifier: String
    let displayName: String
    let bundleIdentifiers: [String]?
    let applicationPaths: [String]?
    let dopplerInstanceApplicationsRootPath: String?

    init(
        bundleIdentifier: String,
        displayName: String,
        bundleIdentifiers: [String]? = nil,
        applicationPaths: [String]? = nil,
        dopplerInstanceApplicationsRootPath: String? = nil
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.bundleIdentifiers = bundleIdentifiers
        self.applicationPaths = applicationPaths
        self.dopplerInstanceApplicationsRootPath = dopplerInstanceApplicationsRootPath
    }

    var matchingBundleIdentifiers: Set<String> {
        Set(bundleIdentifiers ?? [bundleIdentifier])
    }

    var isDopplerFocusTarget: Bool {
        dopplerInstanceApplicationsRootPath != nil
            || matchingBundleIdentifiers.contains(Self.dopplerManagerBundleIdentifier)
    }

    func representsSameFocusGroup(as other: FocusApplicationTarget?) -> Bool {
        guard let other else { return false }
        if let rootPath = dopplerInstanceApplicationsRootPath {
            return other.dopplerInstanceApplicationsRootPath == rootPath
        }
        return other.dopplerInstanceApplicationsRootPath == nil
            && applicationPaths == nil
            && other.applicationPaths == nil
            && bundleIdentifier == other.bundleIdentifier
    }

    func matches(bundleIdentifier: String, applicationPath: String) -> Bool {
        if let rootPath = dopplerInstanceApplicationsRootPath,
           Self.isDopplerInstanceApplication(applicationPath, under: rootPath) {
            return true
        }
        if let applicationPaths, !applicationPaths.isEmpty {
            return applicationPaths.contains(applicationPath)
        }
        return matchingBundleIdentifiers.contains(bundleIdentifier)
    }

    static func isDopplerInstanceApplication(_ path: String, under rootPath: String) -> Bool {
        let root = URL(fileURLWithPath: rootPath, isDirectory: true).standardizedFileURL.pathComponents
        let application = URL(fileURLWithPath: path).standardizedFileURL
        let components = application.pathComponents
        let relativePath = components.dropFirst(root.count)
        guard components.starts(with: root),
              relativePath.count >= 3,
              !relativePath[relativePath.startIndex].isEmpty,
              application.pathExtension == "app" else {
            return false
        }
        switch relativePath[relativePath.index(after: relativePath.startIndex)] {
        case "Applications", "terminal-app":
            return true
        case "Browser":
            let applicationFolder = relativePath.index(relativePath.startIndex, offsetBy: 2)
            return relativePath.count >= 4 && relativePath[applicationFolder] == "Application"
        default:
            return false
        }
    }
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
