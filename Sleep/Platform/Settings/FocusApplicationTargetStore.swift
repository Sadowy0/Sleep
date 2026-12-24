import Foundation

enum FocusSessionPauseReason: Equatable, Sendable {
    case none
    case sleepAllowed
    case appNotRunning
    case lowBattery
    case thermalPressure
}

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

    var isSystemFocusTarget: Bool {
        !isDopplerFocusTarget
            && Self.isSystemApplication(
                bundleIdentifier: bundleIdentifier,
                bundlePath: applicationPaths?.first ?? ""
            )
    }

    static func isSystemApplication(bundleIdentifier: String, bundlePath: String) -> Bool {
        let resolvedPath = bundlePath.isEmpty
            ? ""
            : URL(fileURLWithPath: bundlePath).resolvingSymlinksInPath().standardizedFileURL.path
        let isSystemPath = resolvedPath == "/System"
            || resolvedPath.hasPrefix("/System/")
            || resolvedPath == "/usr"
            || resolvedPath.hasPrefix("/usr/")
        if isSystemPath {
            return true
        }
        // Safari Web Apps (e.g. Messenger in ~/Applications) are user apps, not native macOS apps.
        if bundleIdentifier.hasPrefix("com.apple.Safari.WebApp.") {
            return false
        }
        return bundleIdentifier.hasPrefix("com.apple.")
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
        if let rootPath = dopplerInstanceApplicationsRootPath {
            if bundleIdentifier == Self.dopplerManagerBundleIdentifier
                || applicationPath == "/Applications/Doppler/Doppler.app"
                || applicationPath.hasPrefix("/Applications/Doppler/Doppler.app/")
                || Self.isDopplerInstanceApplication(applicationPath, under: rootPath) {
                return true
            }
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
    var selectedTargets: [FocusApplicationTarget] { get set }
}

extension FocusApplicationTargetStoring {
    var selectedTargets: [FocusApplicationTarget] {
        get { selectedTarget.map { [$0] } ?? [] }
        set { selectedTarget = newValue.first }
    }
}

final class UserDefaultsFocusApplicationTargetStore: FocusApplicationTargetStoring {
    private enum Key {
        static let selectedTarget = "sleep.focusApplicationTarget"
        static let selectedTargets = "sleep.focusApplicationTargets"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var selectedTarget: FocusApplicationTarget? {
        get { selectedTargets.first }
        set { selectedTargets = newValue.map { [$0] } ?? [] }
    }

    var selectedTargets: [FocusApplicationTarget] {
        get {
            if let data = defaults.data(forKey: Key.selectedTargets),
               let decoded = try? JSONDecoder().decode([FocusApplicationTarget].self, from: data) {
                return Self.sanitized(decoded)
            }
            if let data = defaults.data(forKey: Key.selectedTarget),
               let legacy = try? JSONDecoder().decode(FocusApplicationTarget.self, from: data) {
                return Self.sanitized([legacy])
            }
            return []
        }
        set {
            let cleaned = Self.sanitized(newValue)
            defaults.removeObject(forKey: Key.selectedTarget)
            guard !cleaned.isEmpty else {
                defaults.removeObject(forKey: Key.selectedTargets)
                return
            }
            defaults.set(try? JSONEncoder().encode(cleaned), forKey: Key.selectedTargets)
        }
    }

    private static func sanitized(_ targets: [FocusApplicationTarget]) -> [FocusApplicationTarget] {
        var result: [FocusApplicationTarget] = []
        for target in targets where !target.isSystemFocusTarget {
            if !result.contains(where: { $0.representsSameFocusGroup(as: target) }) {
                result.append(target)
            }
        }
        return result
    }
}
