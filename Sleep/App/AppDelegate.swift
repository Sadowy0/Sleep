import Cocoa
import OSLog
import AppIntents

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) static weak var shared: AppDelegate?

    private var statusItem: NSStatusItem?
    private var menuController: SleepMenuController?
    private var settingsWindowController: SleepSettingsWindowController?
    private var scheduleCoordinator: SleepScheduleCoordinator?
    private var focusSessionController: FocusSessionController?
    private var focusLowPowerModeCoordinator: FocusLowPowerModeCoordinator?
    private var currentSystemSleepPolicy: SleepPolicy?
    let sleepPolicyController = SystemSleepPolicyController()
    private let focusSleepAssertionController = SleepAssertionController()
    let scheduleStore = UserDefaultsSleepScheduleStore()
    let focusApplicationStore = UserDefaultsFocusApplicationTargetStore()
    let focusEnergySettings = UserDefaultsFocusEnergySettingsStore()
    let loginItemController = LoginItemController()
    private var workspaceObservers: [NSObjectProtocol] = []
    private var sleepPolicyObserver: NSObjectProtocol?
    private let dopplerFocusProvider = DopplerFocusApplicationProvider()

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
        Logger().notice("Sleep launched and created status item")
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
            sleepController: focusSleepAssertionController,
            targetStore: focusApplicationStore,
            energySettings: focusEnergySettings
        )
        let focusLowPowerModeCoordinator = FocusLowPowerModeCoordinator()
        focusLowPowerModeCoordinator.onFailure = { [weak self] error in
            NSLog("Sleep could not update battery Low Power Mode: %@", error.localizedDescription)
            self?.presentFocusError(SleepModeStrings.lowPowerModeErrorMessage, title: SleepModeStrings.lowPowerModeErrorTitle)
        }
        self.focusLowPowerModeCoordinator = focusLowPowerModeCoordinator
        focusSleepAssertionController.setFocusApplication(focusApplicationStore.selectedTarget)
        focusSessionController.onPowerAssertionFailure = { [weak self] error in
            self?.presentFocusError(error.localizedDescription)
        }
        focusSessionController.onStateChange = { [weak self] in
            self?.updateFocusLowPowerMode()
        }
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
            onStartDopplerFocus: { [weak self] in self?.startDopplerFocus() },
            onStopFocus: { [weak self] in self?.stopFocus() },
            isDopplerFocusSelected: { [weak self] in
                guard self?.focusSessionController?.isActive == true else { return false }
                return self?.focusApplicationStore.selectedTarget?.isDopplerFocusTarget == true
            },
            hasFocusTarget: { [weak self] in self?.focusApplicationStore.selectedTarget != nil },
            onManualPolicyChange: { policy in
                scheduleStore.saveManualPolicy(policy)
            }
        )
        settingsWindowController = SleepSettingsWindowController(
            scheduleManager: scheduleCoordinator,
            loginItemManager: loginItemController,
            permissionManager: SystemSleepPermissionController(),
            focusApplicationStore: focusApplicationStore,
            focusEnergySettings: focusEnergySettings,
            onFocusApplicationChange: { [weak self] target in
                self?.focusSleepAssertionController.setFocusApplication(target)
                self?.focusSessionController?.selectedTargetDidChange(target)
            }
        )
        settingsWindowController?.onFocusEnergySettingsChange = { [weak self] in
            self?.focusSessionController?.energySettingsDidChange()
        }
        observeFocusSessionEvents()
        if !Self.isRunningUnitTests {
            sleepPolicyController.currentPolicy { result in
                guard case .success(let policy) = result else {
                    self.currentSystemSleepPolicy = .allowSystemSleep
                    self.updateFocusLowPowerMode()
                    return
                }
                self.currentSystemSleepPolicy = policy
                focusSessionController.synchronize(with: policy)
                if scheduleStore.loadManualPolicy() == nil {
                    scheduleStore.saveManualPolicy(policy)
                }
            }
            scheduleCoordinator.start()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private var awaitingRestore = false

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !Self.isRunningUnitTests else { return .terminateNow }
        if awaitingRestore { return .terminateLater }
        guard focusLowPowerModeCoordinator?.restoreBeforeTermination(completion: { [weak self] in
            self?.finishTermination()
        }) == true else { return .terminateNow }
        awaitingRestore = true
        // Preserve the saved baseline for the next launch if authorization is still pending.
        let timeout = Timer(timeInterval: 6, repeats: false) { _ in
            MainActor.assumeIsolated { AppDelegate.shared?.finishTermination() }
        }
        RunLoop.main.add(timeout, forMode: .common)
        return .terminateLater
    }

    private func finishTermination() {
        guard awaitingRestore else { return }
        awaitingRestore = false
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard !Self.isRunningUnitTests else { return }
        Logger().notice("Sleep terminating")
        focusSessionController?.synchronize(with: .allowSystemSleep)
    }

    private func observeFocusSessionEvents() {
        sleepPolicyObserver = NotificationCenter.default.addObserver(
            forName: .sleepPolicyDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let policy = notification.object as? SleepPolicy else { return }
            Task { @MainActor [weak self] in
                self?.currentSystemSleepPolicy = policy
                self?.focusSessionController?.synchronize(with: policy)
            }
        }

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didActivateApplicationNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      let id = app.bundleIdentifier else { return }
                let path = app.bundleURL?.standardizedFileURL.path ?? ""
                MainActor.assumeIsolated {
                    guard let focus = self?.focusSessionController else { return }
                    switch name {
                    case NSWorkspace.didTerminateApplicationNotification:
                        focus.applicationDidTerminate(bundleIdentifier: id, applicationPath: path)
                    case NSWorkspace.didLaunchApplicationNotification:
                        focus.applicationDidLaunch(bundleIdentifier: id, applicationPath: path)
                    default:
                        focus.applicationDidActivate(bundleIdentifier: id, applicationPath: path)
                    }
                }
            })
        }
    }

    private func startDopplerFocus() {
        dopplerFocusProvider.loadTarget { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(.unavailable):
                presentFocusError(SleepModeStrings.focusDopplerUnavailable)
            case .failure(.noApplications):
                presentFocusError(SleepModeStrings.focusDopplerNoApplications)
            case .success(let target):
                guard focusSessionController?.hasRunningApplication(matching: target) == true else {
                    presentFocusError(SleepModeStrings.focusDopplerNotRunning)
                    return
                }

                focusApplicationStore.selectedTarget = target
                focusSleepAssertionController.setFocusApplication(target)
                focusSessionController?.selectedTargetDidChange(target)
            }
        }
    }

    private func stopFocus() {
        focusApplicationStore.selectedTarget = nil
        focusSleepAssertionController.setFocusApplication(nil)
        focusSessionController?.synchronize(with: .allowSystemSleep)
    }

    private func updateFocusLowPowerMode() {
        focusLowPowerModeCoordinator?.update(
            sleepIsPrevented: currentSystemSleepPolicy == .preventSystemSleep,
            target: focusApplicationStore.selectedTarget,
            focusSession: focusSessionController
        )
    }

    private func presentFocusError(_ message: String, title: String = SleepModeStrings.focusErrorTitle) {
        SleepSettingsErrorPresenter().presentError(title: title, message: message)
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
