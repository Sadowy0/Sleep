import Cocoa

@MainActor
final class SleepMenuController: NSObject, NSMenuDelegate {
    private enum State: Equatable {
        case loading
        case policy(SleepPolicy)
        case changing(SleepPolicy)
        case unavailable
    }

    private let statusItem: NSStatusItem
    private let sleepController: any SleepPolicyControlling
    private let iconPresenter: any SleepStatusPresenting
    private let scheduleManager: (any SleepScheduleManaging)?
    private let loginItemManager: (any LoginItemManaging)?
    private let permissionManager: (any SystemSleepPermissionManaging)?
    private let settingsController: SleepSettingsWindowController?
    private let showSettings: @MainActor () -> Void
    private let failureAlertPresenter: @MainActor (String, String) -> Void

    let menu = NSMenu()
    let primaryItem = NSMenuItem()
    let settingsItem = NSMenuItem()
    private let settingsMenu = NSMenu(title: SleepModeStrings.settings)

    // Settings submenu items
    private let scheduleToggleItem = NSMenuItem()
    private let turnOffAtItem = NSMenuItem()
    private let turnOnAtItem = NSMenuItem()
    private let turnOffSubmenu = NSMenu()
    private let turnOnSubmenu = NSMenu()

    private let loginToggleItem = NSMenuItem()
    private let loginApprovalItem = NSMenuItem()

    private let permissionStatusItem = NSMenuItem()

    private let quitItem = NSMenuItem()

    private var state: State = .loading
    private var lastVerifiedPolicy: SleepPolicy?
    private var requestGeneration = 0
    private var lastPermissionStatus: SystemSleepPermissionStatus = .ready

    init(
        statusItem: NSStatusItem,
        sleepController: any SleepPolicyControlling,
        iconPresenter: (any SleepStatusPresenting)? = nil,
        scheduleManager: (any SleepScheduleManaging)? = nil,
        loginItemManager: (any LoginItemManaging)? = nil,
        permissionManager: (any SystemSleepPermissionManaging)? = nil,
        settingsController: SleepSettingsWindowController? = nil,
        showSettings: @escaping @MainActor () -> Void = {},
        failureAlertPresenter: @escaping @MainActor (String, String) -> Void =
            SleepMenuController.presentFailureAlert
    ) {
        self.statusItem = statusItem
        self.sleepController = sleepController
        self.iconPresenter = iconPresenter ?? SleepStatusIconPresenter(button: statusItem.button)
        self.scheduleManager = scheduleManager
        self.loginItemManager = loginItemManager
        self.permissionManager = permissionManager
        self.settingsController = settingsController
        self.showSettings = showSettings
        self.failureAlertPresenter = failureAlertPresenter
        super.init()

        buildMenu()
        render()
        refreshPolicy()
    }

    func menuWillOpen(_ menu: NSMenu) {
        if menu == self.menu {
            refreshPolicy()
        }
        refreshPermission()
        updateSettingsMenu()
    }

    private var effectivePolicy: SleepPolicy {
        switch state {
        case .policy(let policy):
            policy
        case .changing(let policy):
            policy
        case .loading, .unavailable:
            lastVerifiedPolicy ?? .allowSystemSleep
        }
    }

    func performPrimaryAction() {
        switch state {
        case .policy(let policy):
            changePolicy(to: policy.toggled)
        case .unavailable:
            changePolicy(to: effectivePolicy.toggled)
        case .loading, .changing:
            return
        }
    }

    private func buildMenu() {
        menu.delegate = self
        menu.autoenablesItems = false

        primaryItem.target = self
        primaryItem.action = #selector(primaryAction)
        menu.addItem(primaryItem)

        menu.addItem(.separator())

        settingsItem.title = SleepModeStrings.settings
        settingsItem.target = self
        settingsItem.action = #selector(settingsItemClicked)
        settingsItem.submenu = settingsMenu
        menu.addItem(settingsItem)

        buildSettingsSubmenu()

        statusItem.menu = menu
    }

    private func buildSettingsSubmenu() {
        settingsMenu.delegate = self
        settingsMenu.autoenablesItems = false

        // 1. Schedule
        scheduleToggleItem.title = SleepSettingsStrings.enableSchedule
        scheduleToggleItem.target = self
        scheduleToggleItem.action = #selector(toggleScheduleAction)
        settingsMenu.addItem(scheduleToggleItem)

        turnOffAtItem.title = SleepSettingsStrings.turnOffSleepAt
        turnOffAtItem.submenu = turnOffSubmenu
        settingsMenu.addItem(turnOffAtItem)

        turnOnAtItem.title = SleepSettingsStrings.turnOnSleepAt
        turnOnAtItem.submenu = turnOnSubmenu
        settingsMenu.addItem(turnOnAtItem)

        settingsMenu.addItem(.separator())

        // 2. Start at login
        loginToggleItem.title = SleepSettingsStrings.loginTitle
        loginToggleItem.target = self
        loginToggleItem.action = #selector(toggleLoginItemAction)
        settingsMenu.addItem(loginToggleItem)

        loginApprovalItem.title = SleepSettingsStrings.openLoginItems
        loginApprovalItem.target = self
        loginApprovalItem.action = #selector(openLoginItemsAction)
        loginApprovalItem.isHidden = true
        settingsMenu.addItem(loginApprovalItem)

        settingsMenu.addItem(.separator())

        // 3. Permission
        permissionStatusItem.title = SleepSettingsStrings.permissionTitle
        permissionStatusItem.target = self
        permissionStatusItem.action = #selector(permissionItemAction)
        settingsMenu.addItem(permissionStatusItem)

        settingsMenu.addItem(.separator())

        // 4. Quit
        quitItem.title = "Quit Sleep"
        quitItem.target = NSApp
        quitItem.action = #selector(NSApplication.terminate(_:))
        quitItem.keyEquivalent = "q"
        settingsMenu.addItem(quitItem)
    }

    private func updateSettingsMenu() {
        // Schedule
        if let schedule = scheduleManager?.schedule {
            scheduleToggleItem.state = schedule.isEnabled ? .on : .off
            scheduleToggleItem.isEnabled = true

            turnOffAtItem.title = "\(SleepSettingsStrings.turnOffSleepAt): \(formatMinute(schedule.turnOffSleepMinute))"
            turnOnAtItem.title = "\(SleepSettingsStrings.turnOnSleepAt): \(formatMinute(schedule.turnOnSleepMinute))"
            turnOffAtItem.isEnabled = true
            turnOnAtItem.isEnabled = true

            rebuildTimeSubmenu(
                turnOffSubmenu,
                selectedMinute: schedule.turnOffSleepMinute,
                action: #selector(selectTurnOffMinute(_:))
            )
            rebuildTimeSubmenu(
                turnOnSubmenu,
                selectedMinute: schedule.turnOnSleepMinute,
                action: #selector(selectTurnOnMinute(_:))
            )
        } else {
            scheduleToggleItem.isEnabled = false
            turnOffAtItem.isEnabled = false
            turnOnAtItem.isEnabled = false
        }

        // Login Item
        if let loginManager = loginItemManager {
            let status = loginManager.currentStatus()
            loginToggleItem.isEnabled = true
            switch status {
            case .enabled:
                loginToggleItem.state = .on
                loginApprovalItem.isHidden = true
            case .notRegistered:
                loginToggleItem.state = .off
                loginApprovalItem.isHidden = true
            case .requiresApproval:
                loginToggleItem.state = .off
                loginApprovalItem.title = SleepSettingsStrings.openLoginItems
                loginApprovalItem.isHidden = false
            }
        } else {
            loginToggleItem.isEnabled = false
            loginApprovalItem.isHidden = true
        }

        // Permission
        switch lastPermissionStatus {
        case .ready:
            permissionStatusItem.title = "Sleep Permission: Ready"
            permissionStatusItem.state = .on
            permissionStatusItem.isEnabled = false
        case .needsRepair:
            permissionStatusItem.title = SleepSettingsStrings.repairPermission
            permissionStatusItem.state = .off
            permissionStatusItem.isEnabled = true
        }
    }

    private func rebuildTimeSubmenu(
        _ submenu: NSMenu,
        selectedMinute: Int,
        action: Selector
    ) {
        submenu.removeAllItems()
        submenu.autoenablesItems = false

        var candidateHours = Array(0..<24).map { $0 * 60 }
        if !candidateHours.contains(selectedMinute) {
            candidateHours.append(selectedMinute)
            candidateHours.sort()
        }

        for minute in candidateHours {
            let item = NSMenuItem(
                title: formatMinute(minute),
                action: action,
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = minute
            item.state = (minute == selectedMinute) ? .on : .off
            submenu.addItem(item)
        }
    }

    private func formatMinute(_ minute: Int) -> String {
        let hour = (minute / 60) % 24
        let min = minute % 60
        return String(format: "%02d:%02d", hour, min)
    }

    @objc private func primaryAction() {
        performPrimaryAction()
    }

    @objc private func settingsItemClicked() {
        showSettings()
    }

    @objc private func toggleScheduleAction() {
        guard let scheduleManager else { return }
        let current = scheduleManager.schedule
        let newSchedule = SleepSchedule(
            isEnabled: !current.isEnabled,
            turnOffSleepMinute: current.turnOffSleepMinute,
            turnOnSleepMinute: current.turnOnSleepMinute
        )
        do {
            try scheduleManager.updateSchedule(newSchedule)
            updateSettingsMenu()
        } catch {
            failureAlertPresenter(
                SleepSettingsStrings.scheduleTitle,
                SleepSettingsStrings.scheduleTimesMustDiffer
            )
        }
    }

    @objc private func selectTurnOffMinute(_ sender: NSMenuItem) {
        guard let scheduleManager, let minute = sender.representedObject as? Int else { return }
        let current = scheduleManager.schedule
        guard minute != current.turnOnSleepMinute else {
            failureAlertPresenter(
                SleepSettingsStrings.scheduleTitle,
                SleepSettingsStrings.scheduleTimesMustDiffer
            )
            return
        }
        let newSchedule = SleepSchedule(
            isEnabled: current.isEnabled,
            turnOffSleepMinute: minute,
            turnOnSleepMinute: current.turnOnSleepMinute
        )
        do {
            try scheduleManager.updateSchedule(newSchedule)
            updateSettingsMenu()
        } catch {
            failureAlertPresenter(
                SleepSettingsStrings.scheduleTitle,
                SleepSettingsStrings.scheduleTimesMustDiffer
            )
        }
    }

    @objc private func selectTurnOnMinute(_ sender: NSMenuItem) {
        guard let scheduleManager, let minute = sender.representedObject as? Int else { return }
        let current = scheduleManager.schedule
        guard minute != current.turnOffSleepMinute else {
            failureAlertPresenter(
                SleepSettingsStrings.scheduleTitle,
                SleepSettingsStrings.scheduleTimesMustDiffer
            )
            return
        }
        let newSchedule = SleepSchedule(
            isEnabled: current.isEnabled,
            turnOffSleepMinute: current.turnOffSleepMinute,
            turnOnSleepMinute: minute
        )
        do {
            try scheduleManager.updateSchedule(newSchedule)
            updateSettingsMenu()
        } catch {
            failureAlertPresenter(
                SleepSettingsStrings.scheduleTitle,
                SleepSettingsStrings.scheduleTimesMustDiffer
            )
        }
    }

    @objc private func toggleLoginItemAction() {
        guard let loginItemManager else { return }
        let isCurrentlyEnabled = loginItemManager.currentStatus() == .enabled
        do {
            try loginItemManager.setEnabled(!isCurrentlyEnabled)
            updateSettingsMenu()
        } catch {
            failureAlertPresenter(
                SleepSettingsStrings.loginErrorTitle,
                SleepSettingsStrings.loginErrorMessage
            )
        }
    }

    @objc private func openLoginItemsAction() {
        loginItemManager?.openLoginItemsSettings()
    }

    @objc private func permissionItemAction() {
        guard lastPermissionStatus == .needsRepair, let permissionManager else { return }
        permissionManager.repair { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let status):
                self.lastPermissionStatus = status
                self.updateSettingsMenu()
            case .failure(let error):
                self.lastPermissionStatus = .needsRepair
                self.updateSettingsMenu()
                let wasCancelled = (error as? SleepPolicyError)?.isAuthorizationCancelled == true
                if !wasCancelled {
                    self.failureAlertPresenter(
                        SleepSettingsStrings.permissionErrorTitle,
                        SleepSettingsStrings.permissionErrorMessage
                    )
                }
            }
        }
    }

    private func refreshPermission() {
        permissionManager?.currentStatus { [weak self] status in
            self?.lastPermissionStatus = status
            self?.updateSettingsMenu()
        }
    }

    private func render(animatePolicyTransition: Bool = false) {
        let currentTitle = title(for: effectivePolicy)
        primaryItem.title = currentTitle
        primaryItem.state = .off
        primaryItem.isEnabled = true

        switch state {
        case .policy(let policy):
            displayVerifiedPolicy(policy, animate: animatePolicyTransition)
        case .loading, .changing:
            displayUnverifiedStatus(SleepModeStrings.checking)
        case .unavailable:
            displayUnverifiedStatus(SleepModeStrings.operationFailedTitle)
        }
    }

    private func displayVerifiedPolicy(_ policy: SleepPolicy, animate: Bool) {
        lastVerifiedPolicy = policy
        iconPresenter.display(
            policy: policy,
            statusDescription: statusDescription(for: policy),
            animate: animate
        )
    }

    private func displayUnverifiedStatus(_ statusDescription: String) {
        if let lastVerifiedPolicy {
            iconPresenter.display(
                policy: lastVerifiedPolicy,
                statusDescription: statusDescription,
                animate: false
            )
        } else {
            iconPresenter.displayPending(statusDescription: statusDescription)
        }
    }

    private func refreshPolicy() {
        if case .changing = state {
            return
        }

        requestGeneration &+= 1
        let generation = requestGeneration
        state = .loading
        render()

        sleepController.currentPolicy { [weak self] result in
            guard let self, self.requestGeneration == generation else { return }
            switch result {
            case .success(let policy):
                self.state = .policy(policy)
            case .failure:
                self.state = .unavailable
            }
            self.render()
        }
    }

    private func changePolicy(to requestedPolicy: SleepPolicy) {
        requestGeneration &+= 1
        let generation = requestGeneration
        state = .changing(requestedPolicy)
        render()

        sleepController.setPolicy(requestedPolicy) { [weak self] result in
            guard let self, self.requestGeneration == generation else { return }
            switch result {
            case .success(let verifiedPolicy):
                self.state = .policy(verifiedPolicy)
                self.render(animatePolicyTransition: true)
            case .failure(let error):
                self.state = .unavailable
                self.render()
                let isAuthorizationCancelled =
                    (error as? SleepPolicyError)?.isAuthorizationCancelled ?? false
                guard !isAuthorizationCancelled else { return }
                self.failureAlertPresenter(
                    SleepModeStrings.operationFailedTitle,
                    SleepModeStrings.operationFailedMessage
                )
            }
        }
    }

    private func title(for policy: SleepPolicy) -> String {
        switch policy {
        case .allowSystemSleep:
            SleepModeStrings.turnOffSleep
        case .preventSystemSleep:
            SleepModeStrings.turnOnSleep
        }
    }

    private func statusDescription(for policy: SleepPolicy) -> String {
        switch policy {
        case .allowSystemSleep:
            SleepModeStrings.tooltipSleepOn
        case .preventSystemSleep:
            SleepModeStrings.tooltipSleepOff
        }
    }

    private static func presentFailureAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}


