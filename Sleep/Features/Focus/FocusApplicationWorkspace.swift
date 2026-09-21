import Cocoa

@MainActor
struct FocusRunningApplication: Equatable, Sendable {
    let processIdentifier: Int32
    let bundleIdentifier: String
    let isHidden: Bool
}

@MainActor
protocol FocusApplicationWorkspaceManaging: AnyObject {
    func runningApplication(withBundleIdentifier bundleIdentifier: String) -> FocusRunningApplication?
    func regularApplications(excludingBundleIdentifiers: Set<String>) -> [FocusRunningApplication]
    func activate(_ application: FocusRunningApplication)
    func hide(_ application: FocusRunningApplication) -> Bool
    func unhide(_ application: FocusRunningApplication) -> Bool
}

@MainActor
final class NSWorkspaceFocusApplicationWorkspace: FocusApplicationWorkspaceManaging {
    private let workspace: NSWorkspace

    init(workspace: NSWorkspace = .shared) {
        self.workspace = workspace
    }

    func runningApplication(withBundleIdentifier bundleIdentifier: String) -> FocusRunningApplication? {
        workspace.runningApplications
            .first(where: {
                $0.bundleIdentifier == bundleIdentifier && !$0.isTerminated
            })
            .map(snapshot(for:))
    }

    func regularApplications(excludingBundleIdentifiers: Set<String>) -> [FocusRunningApplication] {
        workspace.runningApplications.compactMap { application in
            guard application.activationPolicy == .regular,
                  let bundleIdentifier = application.bundleIdentifier,
                  !excludingBundleIdentifiers.contains(bundleIdentifier),
                  !application.isTerminated else {
                return nil
            }
            return snapshot(for: application)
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
            isHidden: application.isHidden
        )
    }
}
