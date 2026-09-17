import Cocoa

@MainActor
final class SleepMenuController: NSObject, NSMenuDelegate {
    private enum State: Equatable {
        case loading
        case policy(SleepPolicy)
        case changing(SleepPolicy)
        case unavailable
    }

    private enum MenuScreen {
        case main
        case settings
        case timeSelect(isTurnOff: Bool)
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

    // For unit tests
    let menu = NSMenu()
    let primaryItem = NSMenuItem()
    let settingsItem = NSMenuItem()

    // Runtime native panel & views
    private let panel = NativeMenuPanel()
    private let containerView = NSView()
    private var currentScreen: MenuScreen = .main

    // Main screen views
    private let mainStack = NSStackView()
    private let primaryRow = NativeMenuRowView()
    private let settingsRow = NativeMenuRowView()

    // Settings screen views
    private let settingsStack = NSStackView()
    private let backRow = NativeMenuRowView()
    private let scheduleToggleRow = NativeMenuRowView()
    private let turnOffRow = NativeMenuRowView()
    private let turnOnRow = NativeMenuRowView()
    private let loginToggleRow = NativeMenuRowView()
    private let loginApprovalRow = NativeMenuRowView()
    private let permissionRow = NativeMenuRowView()
    private let quitRow = NativeMenuRowView()

    // Time select screen views
    private let timeSelectStack = NSStackView()
    private let timeBackRow = NativeMenuRowView()
    private let timeListStack = NSStackView()
    private let timeScrollView = NSScrollView()
    private var isSelectingTurnOff = true

    private var state: State = .loading
    private var lastVerifiedPolicy: SleepPolicy?
    private var requestGeneration = 0
    private var lastPermissionStatus: SystemSleepPermissionStatus = .ready
    private var lastCloseTime: TimeInterval = 0
    private var localEventMonitor: Any?
    private var globalEventMonitor: Any?

    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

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

        buildTestMenu()
        setupPanel()
        render()
        refreshPolicy()
    }

    func menuWillOpen(_ menu: NSMenu) {
        refreshPolicy()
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

    private func buildTestMenu() {
        menu.delegate = self
        menu.autoenablesItems = false

        primaryItem.target = self
        primaryItem.action = #selector(primaryAction)
        menu.addItem(primaryItem)
        menu.addItem(.separator())

        settingsItem.title = SleepModeStrings.settings
        settingsItem.target = self
        settingsItem.action = #selector(settingsItemClicked)
        menu.addItem(settingsItem)

        if Self.isRunningUnitTests {
            statusItem.menu = menu
        } else {
            statusItem.menu = nil
            statusItem.button?.target = self
            statusItem.button?.action = #selector(statusItemClicked)
            statusItem.button?.sendAction(on: [.leftMouseUp])
        }
    }

    private func setupPanel() {
        let visualEffect = NSVisualEffectView()
        visualEffect.material = .popover
        visualEffect.state = .active
        visualEffect.blendingMode = .behindWindow
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 10
        visualEffect.layer?.masksToBounds = true
        visualEffect.layer?.borderWidth = 0.5
        visualEffect.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.3).cgColor
        panel.contentView = visualEffect

        containerView.translatesAutoresizingMaskIntoConstraints = false
        visualEffect.addSubview(containerView)
        NSLayoutConstraint.activate([
            containerView.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 5),
            containerView.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -5),
            containerView.topAnchor.constraint(equalTo: visualEffect.topAnchor, constant: 5),
            containerView.bottomAnchor.constraint(equalTo: visualEffect.bottomAnchor, constant: -5),
            containerView.widthAnchor.constraint(equalToConstant: 220)
        ])

        buildMainScreen()
        buildSettingsScreen()
        buildTimeSelectScreen()
    }

    private func buildMainScreen() {
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 3
        mainStack.translatesAutoresizingMaskIntoConstraints = false

        primaryRow.target = self
        primaryRow.action = #selector(primaryRowClicked)
        mainStack.addArrangedSubview(primaryRow)
        primaryRow.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

        let sep = makeSeparator()
        mainStack.addArrangedSubview(sep)
        sep.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

        settingsRow.title = SleepModeStrings.settings
        settingsRow.trailingStyle = .chevron
        settingsRow.target = self
        settingsRow.action = #selector(navigateToSettings)
        mainStack.addArrangedSubview(settingsRow)
        settingsRow.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
    }

    private func buildSettingsScreen() {
        settingsStack.orientation = .vertical
        settingsStack.alignment = .leading
        settingsStack.spacing = 3
        settingsStack.translatesAutoresizingMaskIntoConstraints = false

        // Back row
        backRow.title = SleepModeStrings.settings
        backRow.isHeader = true
        backRow.leadingIcon = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Back")?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .bold))
        backRow.target = self
        backRow.action = #selector(navigateToMain)
        settingsStack.addArrangedSubview(backRow)
        backRow.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        let sep1 = makeSeparator()
        settingsStack.addArrangedSubview(sep1)
        sep1.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        // Schedule
        scheduleToggleRow.title = SleepSettingsStrings.enableSchedule
        scheduleToggleRow.hasCheckmarkColumn = true
        scheduleToggleRow.target = self
        scheduleToggleRow.action = #selector(toggleScheduleAction)
        settingsStack.addArrangedSubview(scheduleToggleRow)
        scheduleToggleRow.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        turnOffRow.hasCheckmarkColumn = true
        turnOffRow.trailingStyle = .chevron
        turnOffRow.target = self
        turnOffRow.action = #selector(navigateToTurnOffTime)
        settingsStack.addArrangedSubview(turnOffRow)
        turnOffRow.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        turnOnRow.hasCheckmarkColumn = true
        turnOnRow.trailingStyle = .chevron
        turnOnRow.target = self
        turnOnRow.action = #selector(navigateToTurnOnTime)
        settingsStack.addArrangedSubview(turnOnRow)
        turnOnRow.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        let sep2 = makeSeparator()
        settingsStack.addArrangedSubview(sep2)
        sep2.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        // Start at login
        loginToggleRow.title = SleepSettingsStrings.loginTitle
        loginToggleRow.hasCheckmarkColumn = true
        loginToggleRow.target = self
        loginToggleRow.action = #selector(toggleLoginItemAction)
        settingsStack.addArrangedSubview(loginToggleRow)
        loginToggleRow.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        loginApprovalRow.title = SleepSettingsStrings.openLoginItems
        loginApprovalRow.hasCheckmarkColumn = true
        loginApprovalRow.target = self
        loginApprovalRow.action = #selector(openLoginItemsAction)
        loginApprovalRow.isHidden = true
        settingsStack.addArrangedSubview(loginApprovalRow)
        loginApprovalRow.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        let sep3 = makeSeparator()
        settingsStack.addArrangedSubview(sep3)
        sep3.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        // Permission
        permissionRow.title = SleepSettingsStrings.permissionTitle
        permissionRow.hasCheckmarkColumn = true
        permissionRow.target = self
        permissionRow.action = #selector(permissionRowClicked)
        settingsStack.addArrangedSubview(permissionRow)
        permissionRow.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        let sep4 = makeSeparator()
        settingsStack.addArrangedSubview(sep4)
        sep4.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        // Quit
        quitRow.title = "Quit Sleep"
        quitRow.hasCheckmarkColumn = true
        quitRow.trailingStyle = .shortcut("⌘Q")
        quitRow.target = self
        quitRow.action = #selector(quitAction)
        settingsStack.addArrangedSubview(quitRow)
        quitRow.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true
    }

    private func buildTimeSelectScreen() {
        timeSelectStack.orientation = .vertical
        timeSelectStack.alignment = .leading
        timeSelectStack.spacing = 3
        timeSelectStack.translatesAutoresizingMaskIntoConstraints = false

        timeBackRow.isHeader = true
        timeBackRow.leadingIcon = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Back")?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .bold))
        timeBackRow.target = self
        timeBackRow.action = #selector(navigateToSettings)
        timeSelectStack.addArrangedSubview(timeBackRow)
        timeBackRow.widthAnchor.constraint(equalTo: timeSelectStack.widthAnchor).isActive = true

        let sep = makeSeparator()
        timeSelectStack.addArrangedSubview(sep)
        sep.widthAnchor.constraint(equalTo: timeSelectStack.widthAnchor).isActive = true

        timeListStack.orientation = .vertical
        timeListStack.alignment = .leading
        timeListStack.spacing = 2
        timeListStack.translatesAutoresizingMaskIntoConstraints = false

        let docView = NSView()
        docView.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(timeListStack)
        NSLayoutConstraint.activate([
            timeListStack.leadingAnchor.constraint(equalTo: docView.leadingAnchor),
            timeListStack.trailingAnchor.constraint(equalTo: docView.trailingAnchor),
            timeListStack.topAnchor.constraint(equalTo: docView.topAnchor),
            timeListStack.bottomAnchor.constraint(equalTo: docView.bottomAnchor)
        ])

        timeScrollView.borderType = .noBorder
        timeScrollView.drawsBackground = false
        timeScrollView.hasVerticalScroller = true
        timeScrollView.autohidesScrollers = true
        timeScrollView.documentView = docView
        timeScrollView.translatesAutoresizingMaskIntoConstraints = false
        timeScrollView.heightAnchor.constraint(equalToConstant: 220).isActive = true

        timeSelectStack.addArrangedSubview(timeScrollView)
        timeScrollView.widthAnchor.constraint(equalTo: timeSelectStack.widthAnchor).isActive = true
        timeListStack.widthAnchor.constraint(equalTo: timeScrollView.widthAnchor, constant: -10).isActive = true
    }

    private func showScreen(_ screen: MenuScreen, animated: Bool = true) {
        currentScreen = screen
        updateData()

        containerView.subviews.forEach { $0.removeFromSuperview() }

        let targetView: NSView
        switch screen {
        case .main:
            targetView = mainStack
        case .settings:
            targetView = settingsStack
        case .timeSelect(let isTurnOff):
            rebuildTimeList(isTurnOff: isTurnOff)
            targetView = timeSelectStack
        }

        containerView.addSubview(targetView)
        NSLayoutConstraint.activate([
            targetView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            targetView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            targetView.topAnchor.constraint(equalTo: containerView.topAnchor),
            targetView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])

        containerView.layoutSubtreeIfNeeded()
        let targetWidth: CGFloat = 230
        let targetHeight = targetView.fittingSize.height + 10
        let currentOrigin = panel.frame.origin
        let currentHeight = panel.frame.height
        let newY = currentOrigin.y + (currentHeight - targetHeight)
        let newFrame = NSRect(x: currentOrigin.x, y: newY, width: targetWidth, height: targetHeight)

        if animated && panel.isVisible {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                context.allowsImplicitAnimation = true
                panel.animator().setFrame(newFrame, display: true)
            }
        } else {
            panel.setFrame(newFrame, display: true)
        }
    }

    private func updateData() {
        // Schedule
        if let schedule = scheduleManager?.schedule {
            scheduleToggleRow.isChecked = schedule.isEnabled
            scheduleToggleRow.isEnabled = true
            turnOffRow.title = "\(SleepSettingsStrings.turnOffSleepAt): \(formatMinute(schedule.turnOffSleepMinute))"
            turnOnRow.title = "\(SleepSettingsStrings.turnOnSleepAt): \(formatMinute(schedule.turnOnSleepMinute))"
            turnOffRow.isEnabled = true
            turnOnRow.isEnabled = true
        } else {
            scheduleToggleRow.isEnabled = false
            turnOffRow.isEnabled = false
            turnOnRow.isEnabled = false
        }

        // Login item
        if let loginManager = loginItemManager {
            let status = loginManager.currentStatus()
            loginToggleRow.isEnabled = true
            switch status {
            case .enabled:
                loginToggleRow.isChecked = true
                loginApprovalRow.isHidden = true
            case .notRegistered:
                loginToggleRow.isChecked = false
                loginApprovalRow.isHidden = true
            case .requiresApproval:
                loginToggleRow.isChecked = false
                loginApprovalRow.isHidden = false
            }
        } else {
            loginToggleRow.isEnabled = false
            loginApprovalRow.isHidden = true
        }

        // Permission
        switch lastPermissionStatus {
        case .ready:
            permissionRow.title = "Sleep Permission: Ready"
            permissionRow.isChecked = true
            permissionRow.isEnabled = false
        case .needsRepair:
            permissionRow.title = SleepSettingsStrings.repairPermission
            permissionRow.isChecked = false
            permissionRow.isEnabled = true
        }
    }

    private func rebuildTimeList(isTurnOff: Bool) {
        isSelectingTurnOff = isTurnOff
        timeBackRow.title = isTurnOff ? SleepSettingsStrings.turnOffSleepAt : SleepSettingsStrings.turnOnSleepAt

        timeListStack.arrangedSubviews.forEach {
            timeListStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let schedule = scheduleManager?.schedule ?? SleepSchedule.defaultSchedule
        let currentMinute = isTurnOff ? schedule.turnOffSleepMinute : schedule.turnOnSleepMinute

        var candidateHours = Array(0..<24).map { $0 * 60 }
        if !candidateHours.contains(currentMinute) {
            candidateHours.append(currentMinute)
            candidateHours.sort()
        }

        for minute in candidateHours {
            let row = NativeMenuRowView()
            row.title = formatMinute(minute)
            row.hasCheckmarkColumn = true
            row.isChecked = (minute == currentMinute)
            row.target = self
            row.action = #selector(timeRowSelected(_:))
            row.tag = minute
            timeListStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: timeListStack.widthAnchor).isActive = true
        }
    }

    @objc private func timeRowSelected(_ sender: NativeMenuRowView) {
        let minute = sender.tag
        guard let scheduleManager else { return }
        let current = scheduleManager.schedule
        let otherMinute = isSelectingTurnOff ? current.turnOnSleepMinute : current.turnOffSleepMinute
        guard minute != otherMinute else {
            failureAlertPresenter(
                SleepSettingsStrings.scheduleTitle,
                SleepSettingsStrings.scheduleTimesMustDiffer
            )
            return
        }

        let newSchedule = SleepSchedule(
            isEnabled: current.isEnabled,
            turnOffSleepMinute: isSelectingTurnOff ? minute : current.turnOffSleepMinute,
            turnOnSleepMinute: isSelectingTurnOff ? current.turnOnSleepMinute : minute
        )
        do {
            try scheduleManager.updateSchedule(newSchedule)
            showScreen(.settings)
        } catch {
            failureAlertPresenter(
                SleepSettingsStrings.scheduleTitle,
                SleepSettingsStrings.scheduleTimesMustDiffer
            )
        }
    }

    @objc private func statusItemClicked() {
        let timeSinceClose = ProcessInfo.processInfo.systemUptime - lastCloseTime
        if panel.isVisible {
            hidePanel()
        } else if timeSinceClose < 0.25 {
            return
        } else {
            showPanel()
        }
    }

    private func showPanel() {
        guard let button = statusItem.button else { return }
        refreshPolicy()
        refreshPermission()
        updateData()
        showScreen(.main, animated: false)

        positionPanel(relativeTo: button)
        panel.orderFrontRegardless()
        button.isHighlighted = true

        setupEventMonitors()
    }

    private func hidePanel() {
        lastCloseTime = ProcessInfo.processInfo.systemUptime
        panel.orderOut(nil)
        statusItem.button?.isHighlighted = false
        removeEventMonitors()
        currentScreen = .main
    }

    private func positionPanel(relativeTo button: NSStatusBarButton) {
        guard let window = button.window else { return }
        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        let buttonRectOnScreen = window.convertToScreen(buttonRectInWindow)

        let panelWidth = panel.frame.width
        let panelHeight = panel.frame.height

        var originX = buttonRectOnScreen.maxX - panelWidth + 6
        if let screen = button.window?.screen ?? NSScreen.main {
            let screenMaxX = screen.visibleFrame.maxX
            if originX + panelWidth > screenMaxX {
                originX = screenMaxX - panelWidth - 4
            }
            let screenMinX = screen.visibleFrame.minX
            if originX < screenMinX {
                originX = screenMinX + 4
            }
        }

        let originY = buttonRectOnScreen.minY - panelHeight - 4
        panel.setFrameOrigin(NSPoint(x: originX, y: originY))
    }

    private func setupEventMonitors() {
        removeEventMonitors()

        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown && event.keyCode == 53 { // Escape
                self.hidePanel()
                return nil
            }
            if event.type == .leftMouseDown || event.type == .rightMouseDown {
                if let eventWindow = event.window, eventWindow != self.panel {
                    self.hidePanel()
                    if eventWindow == self.statusItem.button?.window {
                        let loc = self.statusItem.button?.convert(event.locationInWindow, from: nil) ?? .zero
                        if self.statusItem.button?.bounds.contains(loc) == true {
                            return nil
                        }
                    }
                }
            }
            return event
        }

        globalEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.hidePanel()
        }
    }

    private func removeEventMonitors() {
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
            self.localEventMonitor = nil
        }
        if let globalEventMonitor {
            NSEvent.removeMonitor(globalEventMonitor)
            self.globalEventMonitor = nil
        }
    }

    private func makeSeparator() -> NSBox {
        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return separator
    }

    private func formatMinute(_ minute: Int) -> String {
        let hour = (minute / 60) % 24
        let min = minute % 60
        return String(format: "%02d:%02d", hour, min)
    }

    @objc private func primaryAction() {
        performPrimaryAction()
    }

    @objc private func primaryRowClicked() {
        performPrimaryAction()
    }

    @objc private func settingsItemClicked() {
        showSettings()
    }

    @objc private func navigateToSettings() {
        showScreen(.settings)
    }

    @objc private func navigateToMain() {
        showScreen(.main)
    }

    @objc private func navigateToTurnOffTime() {
        showScreen(.timeSelect(isTurnOff: true))
    }

    @objc private func navigateToTurnOnTime() {
        showScreen(.timeSelect(isTurnOff: false))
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
            scheduleToggleRow.isChecked = newSchedule.isEnabled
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
            loginToggleRow.isChecked = !isCurrentlyEnabled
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

    @objc private func permissionRowClicked() {
        guard lastPermissionStatus == .needsRepair, let permissionManager else { return }
        permissionManager.repair { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let status):
                self.lastPermissionStatus = status
                self.updateData()
            case .failure(let error):
                self.lastPermissionStatus = .needsRepair
                self.updateData()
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

    @objc private func quitAction() {
        hidePanel()
        NSApp.terminate(nil)
    }

    private func refreshPermission() {
        permissionManager?.currentStatus { [weak self] status in
            self?.lastPermissionStatus = status
            self?.updateData()
        }
    }

    private func render(animatePolicyTransition: Bool = false) {
        let currentTitle = title(for: effectivePolicy)
        primaryItem.title = currentTitle
        primaryItem.state = .off
        primaryItem.isEnabled = true

        primaryRow.title = currentTitle
        primaryRow.isEnabled = true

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

@MainActor
final class NativeMenuPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 230, height: 68),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        hasShadow = true
        isOpaque = false
        backgroundColor = .clear
        isMovable = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }
}

@MainActor
final class NativeMenuRowView: NSControl {
    enum TrailingStyle {
        case none
        case chevron
        case shortcut(String)
    }

    private let checkmarkImageView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let trailingImageView = NSImageView()
    private let shortcutLabel = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?

    private var checkmarkWidthConstraint: NSLayoutConstraint?
    private var checkmarkTrailingConstraint: NSLayoutConstraint?

    var isHovered: Bool = false {
        didSet { updateAppearance() }
    }

    var title: String {
        get { titleLabel.stringValue }
        set { titleLabel.stringValue = newValue }
    }

    var isHeader: Bool = false {
        didSet {
            titleLabel.font = .systemFont(ofSize: 13, weight: isHeader ? .semibold : .regular)
        }
    }

    var isChecked: Bool = false {
        didSet {
            if leadingIcon == nil {
                checkmarkImageView.isHidden = !isChecked
            }
        }
    }

    var leadingIcon: NSImage? {
        didSet {
            if let leadingIcon {
                checkmarkImageView.image = leadingIcon
                checkmarkImageView.isHidden = false
                hasCheckmarkColumn = true
            } else {
                checkmarkImageView.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: 11, weight: .bold))
                checkmarkImageView.isHidden = !isChecked
            }
        }
    }

    var hasCheckmarkColumn: Bool = false {
        didSet {
            checkmarkWidthConstraint?.constant = hasCheckmarkColumn ? 16 : 0
            checkmarkTrailingConstraint?.constant = hasCheckmarkColumn ? 6 : 0
        }
    }

    var trailingStyle: TrailingStyle = .none {
        didSet {
            switch trailingStyle {
            case .none:
                trailingImageView.isHidden = true
                shortcutLabel.isHidden = true
            case .chevron:
                trailingImageView.isHidden = false
                shortcutLabel.isHidden = true
            case .shortcut(let text):
                trailingImageView.isHidden = true
                shortcutLabel.stringValue = text
                shortcutLabel.isHidden = false
            }
        }
    }

    init(title: String = "") {
        super.init(frame: .zero)
        self.titleLabel.stringValue = title
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.cornerCurve = .continuous

        checkmarkImageView.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .bold))
        checkmarkImageView.contentTintColor = .labelColor
        checkmarkImageView.isHidden = true
        checkmarkImageView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 13, weight: .regular)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.isSelectable = false
        titleLabel.isEditable = false
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        trailingImageView.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        trailingImageView.contentTintColor = .secondaryLabelColor
        trailingImageView.isHidden = true
        trailingImageView.translatesAutoresizingMaskIntoConstraints = false

        shortcutLabel.font = .systemFont(ofSize: 12, weight: .regular)
        shortcutLabel.textColor = .tertiaryLabelColor
        shortcutLabel.isSelectable = false
        shortcutLabel.isEditable = false
        shortcutLabel.isHidden = true
        shortcutLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(checkmarkImageView)
        addSubview(titleLabel)
        addSubview(trailingImageView)
        addSubview(shortcutLabel)

        let widthConstraint = checkmarkImageView.widthAnchor.constraint(equalToConstant: 0)
        let trailingConstraint = titleLabel.leadingAnchor.constraint(equalTo: checkmarkImageView.trailingAnchor, constant: 0)
        self.checkmarkWidthConstraint = widthConstraint
        self.checkmarkTrailingConstraint = trailingConstraint

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),

            checkmarkImageView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            checkmarkImageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            checkmarkImageView.heightAnchor.constraint(equalToConstant: 16),
            widthConstraint,

            trailingConstraint,
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingImageView.leadingAnchor, constant: -8),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: shortcutLabel.leadingAnchor, constant: -8),

            trailingImageView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            trailingImageView.centerYAnchor.constraint(equalTo: centerYAnchor),

            shortcutLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            shortcutLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    private func updateAppearance() {
        if isHovered && isEnabled {
            layer?.backgroundColor = NSColor.selectedContentBackgroundColor.cgColor
            titleLabel.textColor = .selectedMenuItemTextColor
            checkmarkImageView.contentTintColor = .selectedMenuItemTextColor
            trailingImageView.contentTintColor = .selectedMenuItemTextColor
            shortcutLabel.textColor = .selectedMenuItemTextColor.withAlphaComponent(0.8)
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            titleLabel.textColor = isEnabled ? .labelColor : .secondaryLabelColor
            checkmarkImageView.contentTintColor = isEnabled ? .labelColor : .secondaryLabelColor
            trailingImageView.contentTintColor = .secondaryLabelColor
            shortcutLabel.textColor = .tertiaryLabelColor
        }
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .arrow)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        self.trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        if isEnabled { isHovered = true }
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
    }

    override func mouseUp(with event: NSEvent) {
        guard isEnabled else { return }
        let location = convert(event.locationInWindow, from: nil)
        if bounds.contains(location) {
            sendAction(action, to: target)
        }
    }
}


