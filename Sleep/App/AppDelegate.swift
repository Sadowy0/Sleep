import Cocoa

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var menuController: SleepMenuController?
    private var settingsWindowController: SleepSettingsWindowController?
    private var scheduleCoordinator: SleepScheduleCoordinator?
    private let sleepPolicyController = SystemSleepPolicyController()

    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        ProcessInfo.processInfo.disableAutomaticTermination("Sleep")
        ProcessInfo.processInfo.disableSuddenTermination()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.isVisible = true
        item.button?.title = ""
        item.button?.imagePosition = .imageOnly
        statusItem = item

        let scheduleCoordinator = SleepScheduleCoordinator(
            store: UserDefaultsSleepScheduleStore(),
            sleepController: sleepPolicyController
        )
        self.scheduleCoordinator = scheduleCoordinator
        settingsWindowController = SleepSettingsWindowController(
            scheduleManager: scheduleCoordinator,
            loginItemManager: LoginItemController(),
            permissionManager: SystemSleepPermissionController()
        )
        menuController = SleepMenuController(
            statusItem: item,
            sleepController: sleepPolicyController,
            populateSettingsMenu: { [weak self] menu in
                self?.settingsWindowController?.populateMenu(menu)
            },
            showSettings: { [weak self] in
                self?.settingsWindowController?.reload()
            }
        )
        settingsWindowController?.onScheduleToggleChanged = { [weak self] in
            self?.menuController?.reopenSettingsMenu()
        }
        if !Self.isRunningUnitTests {
            scheduleCoordinator.start()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
