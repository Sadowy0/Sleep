import Cocoa
import AppIntents

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) static weak var shared: AppDelegate?

    private var statusItem: NSStatusItem?
    private var menuController: SleepMenuController?
    private var settingsWindowController: SleepSettingsWindowController?
    private var scheduleCoordinator: SleepScheduleCoordinator?
    private var focusSessionController: FocusSessionController?
    let sleepPolicyController = SleepAssertionController()
    let scheduleStore = UserDefaultsSleepScheduleStore()
    let focusApplicationStore = UserDefaultsFocusApplicationTargetStore()
    let focusEnergySettings = UserDefaultsFocusEnergySettingsStore()
    let loginItemController = LoginItemController()
    private var focusApplicationTerminationObserver: NSObjectProtocol?
    private var focusApplicationLaunchObserver: NSObjectProtocol?
    private var sleepPolicyObserver: NSObjectProtocol?

    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        Self.shared = self
        ProcessInfo.processInfo.disableAutomaticTermination("Sleep")
        ProcessInfo.processInfo.disableSuddenTermination()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.isVisible = true
        let initialImage = NSImage(
            systemSymbolName: "moon",
            accessibilityDescription: "Sleep"
        )
        initialImage?.isTemplate = true
        item.button?.image = initialImage
        item.button?.imagePosition = .imageOnly
        item.button?.setAccessibilityLabel("Sleep")
        statusItem = item

        let scheduleStore = self.scheduleStore
        let scheduleCoordinator = SleepScheduleCoordinator(
            store: scheduleStore,
            sleepController: sleepPolicyController
        )
        self.scheduleCoordinator = scheduleCoordinator
        let focusSessionController = FocusSessionController(
            sleepController: sleepPolicyController,
            targetStore: focusApplicationStore,
            energySettings: focusEnergySettings
        )
        self.focusSessionController = focusSessionController
        menuController = SleepMenuController(
            statusItem: item,
            sleepController: sleepPolicyController,
            populateSettingsMenu: { [weak self] menu in
                self?.settingsWindowController?.populateMenu(menu)
            },
            // The menu population below reloads settings exactly once, after
            // the context menu has closed. Doing it here as well caused a
            // duplicate NSWorkspace scan before the settings menu appeared.
            showSettings: {},
            loginItemManager: loginItemController,
            onManualPolicyChange: { policy in
                scheduleStore.saveManualPolicy(policy)
            }
        )
        settingsWindowController = SleepSettingsWindowController(
            scheduleManager: scheduleCoordinator,
            loginItemManager: loginItemController,
            permissionManager: PowerAssertionPermissionController(),
            focusApplicationStore: focusApplicationStore,
            focusEnergySettings: focusEnergySettings,
            onFocusApplicationChange: { [weak self] target in
                self?.sleepPolicyController.setFocusApplication(target)
                self?.focusSessionController?.selectedTargetDidChange(target)
            }
        )
        settingsWindowController?.onFocusEnergySettingsChange = { [weak self] in
            self?.focusSessionController?.energySettingsDidChange()
        }
        sleepPolicyController.setFocusApplication(focusApplicationStore.selectedTarget)
        observeFocusSessionEvents()
        sleepPolicyController.currentPolicy { [weak self] result in
            guard let self, case .success(let policy) = result else { return }
            focusSessionController.synchronize(with: policy)
            if scheduleStore.loadManualPolicy() == nil {
                scheduleStore.saveManualPolicy(policy)
            }
        }
        if !Self.isRunningUnitTests {
            scheduleCoordinator.start()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func observeFocusSessionEvents() {
        sleepPolicyObserver = NotificationCenter.default.addObserver(
            forName: .sleepPolicyDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let policy = notification.object as? SleepPolicy else { return }
            Task { @MainActor [weak self] in
                self?.focusSessionController?.synchronize(with: policy)
            }
        }

        focusApplicationTerminationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let bundleIdentifier = (notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication)?.bundleIdentifier
            guard let bundleIdentifier else { return }
            Task { @MainActor [weak self, bundleIdentifier] in
                self?.focusSessionController?.applicationDidTerminate(
                    bundleIdentifier: bundleIdentifier
                )
            }
        }

        focusApplicationLaunchObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let bundleIdentifier = (notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication)?.bundleIdentifier
            guard let bundleIdentifier else { return }
            Task { @MainActor [weak self, bundleIdentifier] in
                self?.focusSessionController?.applicationDidLaunch(
                    bundleIdentifier: bundleIdentifier
                )
            }
        }
    }
}

// MARK: - App Intents & Shortcuts

@MainActor
enum SleepIntentOperations {
    static var controllerOverride: (any SleepPolicyControlling)?
    static var storeOverride: (any SleepScheduleStoring)?

    static var activeController: any SleepPolicyControlling {
        controllerOverride ?? AppDelegate.shared?.sleepPolicyController ?? SystemSleepPolicyController()
    }

    static var activeStore: any SleepScheduleStoring {
        storeOverride ?? AppDelegate.shared?.scheduleStore ?? UserDefaultsSleepScheduleStore()
    }

    static func fetchCurrentPolicy() async throws -> SleepPolicy {
        try await activeController.currentPolicy()
    }

    static func applyPolicy(_ policy: SleepPolicy) async throws -> SleepPolicy {
        let verified = try await activeController.setPolicy(policy)
        let store = activeStore
        store.saveManualPolicy(verified)
        return verified
    }
}

struct ToggleSleepModeIntent: AppIntent {
    static let title: LocalizedStringResource = "shortcuts.toggle.title"
    static let description = IntentDescription("shortcuts.toggle.description")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        let current = try await SleepIntentOperations.fetchCurrentPolicy()
        let target = current.toggled
        let verified = try await SleepIntentOperations.applyPolicy(target)
        let isSleepAllowed = (verified == .allowSystemSleep)
        let dialogMessage: LocalizedStringResource = isSleepAllowed
            ? "shortcuts.dialog.sleepNowEnabled"
            : "shortcuts.dialog.sleepNowDisabled"
        return .result(value: isSleepAllowed, dialog: IntentDialog(dialogMessage))
    }
}

struct SetSleepModeIntent: AppIntent {
    static let title: LocalizedStringResource = "shortcuts.set.title"
    static let description = IntentDescription("shortcuts.set.description")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "shortcuts.param.allowSleep", default: true)
    var allowSleep: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Set sleep mode to \(\.$allowSleep)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        let target: SleepPolicy = allowSleep ? .allowSystemSleep : .preventSystemSleep
        let verified = try await SleepIntentOperations.applyPolicy(target)
        let isSleepAllowed = (verified == .allowSystemSleep)
        let dialogMessage: LocalizedStringResource = isSleepAllowed
            ? "shortcuts.dialog.sleepNowEnabled"
            : "shortcuts.dialog.sleepNowDisabled"
        return .result(value: isSleepAllowed, dialog: IntentDialog(dialogMessage))
    }
}

struct GetSleepStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "shortcuts.get.title"
    static let description = IntentDescription("shortcuts.get.description")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        let current = try await SleepIntentOperations.fetchCurrentPolicy()
        let isSleepAllowed = (current == .allowSystemSleep)
        let dialogMessage: LocalizedStringResource = isSleepAllowed
            ? "shortcuts.dialog.sleepEnabled"
            : "shortcuts.dialog.sleepDisabled"
        return .result(value: isSleepAllowed, dialog: IntentDialog(dialogMessage))
    }
}

struct SleepShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor {
        .navy
    }

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ToggleSleepModeIntent(),
            phrases: [
                "Toggle \(.applicationName)",
                "Toggle sleep mode in \(.applicationName)",
                "Przełącz \(.applicationName)",
                "Przełącz tryb uśpienia w \(.applicationName)",
                "Ruhezustand umschalten in \(.applicationName)",
                "Alternar reposo en \(.applicationName)",
                "Basculer la veille dans \(.applicationName)",
                "Alterna lo stop in \(.applicationName)",
                "Alternar repouso no \(.applicationName)",
                "Перемкнути режим сну в \(.applicationName)",
                "\(.applicationName) でスリープモードを切り替える"
            ],
            shortTitle: "shortcuts.toggle.shortTitle",
            systemImageName: "moon.zzz"
        )
        AppShortcut(
            intent: SetSleepModeIntent(),
            phrases: [
                "Set sleep mode in \(.applicationName)",
                "Change sleep mode in \(.applicationName)",
                "Ustaw uśpienie w \(.applicationName)",
                "Ruhezustand festlegen in \(.applicationName)",
                "Establecer reposo en \(.applicationName)",
                "Définir la veille dans \(.applicationName)",
                "Imposta lo stop in \(.applicationName)",
                "Definir modo repouso no \(.applicationName)",
                "Встановити режим сну в \(.applicationName)",
                "\(.applicationName) でスリープモードを設定"
            ],
            shortTitle: "shortcuts.set.shortTitle",
            systemImageName: "moon.stars"
        )
        AppShortcut(
            intent: GetSleepStatusIntent(),
            phrases: [
                "Get sleep status in \(.applicationName)",
                "Check \(.applicationName)",
                "Sprawdź stan uśpienia w \(.applicationName)",
                "Sprawdź \(.applicationName)",
                "Ruhezustand prüfen in \(.applicationName)",
                "Comprobar reposo en \(.applicationName)",
                "Vérifier la veille dans \(.applicationName)",
                "Controlla lo stato di stop in \(.applicationName)",
                "Verificar status de repouso no \(.applicationName)",
                "Перевірити стан сну в \(.applicationName)",
                "\(.applicationName) のスリープ状態を確認"
            ],
            shortTitle: "shortcuts.get.shortTitle",
            systemImageName: "moon"
        )
    }
}
