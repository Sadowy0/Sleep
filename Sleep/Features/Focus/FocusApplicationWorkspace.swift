import Cocoa

@MainActor
struct FocusRunningApplication: Equatable, Sendable {
    let processIdentifier: Int32
    let bundleIdentifier: String
    let bundlePath: String
    let isHidden: Bool

    init(processIdentifier: Int32, bundleIdentifier: String, bundlePath: String = "", isHidden: Bool) {
        self.processIdentifier = processIdentifier
        self.bundleIdentifier = bundleIdentifier
        self.bundlePath = bundlePath
        self.isHidden = isHidden
    }
}

@MainActor
protocol FocusApplicationWorkspaceManaging: AnyObject {
    var frontmostApplication: FocusRunningApplication? { get }
    func runningApplications(matching target: FocusApplicationTarget) -> [FocusRunningApplication]
    func regularApplications() -> [FocusRunningApplication]
    func dopplerSystemApplications(under instancesRootPath: String) -> [FocusRunningApplication]
    func activate(_ application: FocusRunningApplication)
    func hide(_ application: FocusRunningApplication) -> Bool
    func unhide(_ application: FocusRunningApplication) -> Bool
}

extension FocusApplicationWorkspaceManaging {
    var frontmostApplication: FocusRunningApplication? { nil }
    func dopplerSystemApplications(under instancesRootPath: String) -> [FocusRunningApplication] { [] }
}

@MainActor
final class NSWorkspaceFocusApplicationWorkspace: FocusApplicationWorkspaceManaging {
    private let workspace: NSWorkspace

    init(workspace: NSWorkspace = .shared) {
        self.workspace = workspace
    }

    var frontmostApplication: FocusRunningApplication? {
        guard let application = workspace.frontmostApplication,
              application.bundleIdentifier != nil,
              !application.isTerminated else {
            return nil
        }
        return snapshot(for: application)
    }

    func runningApplications(matching target: FocusApplicationTarget) -> [FocusRunningApplication] {
        workspace.runningApplications
            .filter({ application in
                guard let bundleIdentifier = application.bundleIdentifier,
                      !application.isTerminated else { return false }
                return target.matches(
                    bundleIdentifier: bundleIdentifier,
                    applicationPath: application.bundleURL?.standardizedFileURL.path ?? ""
                )
            })
            .map(snapshot(for:))
    }

    func regularApplications() -> [FocusRunningApplication] {
        workspace.runningApplications.compactMap { application in
            guard application.activationPolicy == .regular,
                  application.bundleIdentifier != nil,
                  !application.isTerminated else {
                return nil
            }
            return snapshot(for: application)
        }
    }

    func dopplerSystemApplications(under instancesRootPath: String) -> [FocusRunningApplication] {
        workspace.runningApplications.compactMap { application in
            guard let bundleIdentifier = application.bundleIdentifier,
                  !application.isTerminated else {
                return nil
            }
            let path = application.bundleURL?.standardizedFileURL.path ?? ""
            let isDoppler = bundleIdentifier == FocusApplicationTarget.dopplerManagerBundleIdentifier
                || path == "/Applications/Doppler/Doppler.app"
                || FocusApplicationTarget.isDopplerInstanceApplication(path, under: instancesRootPath)
            return isDoppler ? snapshot(for: application) : nil
        }
    }

    func activate(_ application: FocusRunningApplication) {
        runningApplication(for: application)?.activate(options: [])
    }

    func hide(_ application: FocusRunningApplication) -> Bool {
        runningApplication(for: application)?.hide() ?? false
    }

    func unhide(_ application: FocusRunningApplication) -> Bool {
        runningApplication(for: application)?.unhide() ?? false
    }

    private func runningApplication(
        for application: FocusRunningApplication
    ) -> NSRunningApplication? {
        NSRunningApplication(processIdentifier: application.processIdentifier)
    }

    private func snapshot(for application: NSRunningApplication) -> FocusRunningApplication {
        FocusRunningApplication(
            processIdentifier: application.processIdentifier,
            bundleIdentifier: application.bundleIdentifier ?? "",
            bundlePath: application.bundleURL?.standardizedFileURL.path ?? "",
            isHidden: application.isHidden
        )
    }
}
