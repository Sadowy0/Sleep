import Cocoa

@MainActor
final class SleepMenuController: NSObject, NSMenuDelegate {
    private enum State: Equatable {
        case loading
        case policy(SleepPolicy)
        case changing(SleepPolicy)
        case unavailable
    }

    private enum MenuPresentation: Equatable {
        case main
        case settings
        case quit
    }

    private let statusItem: NSStatusItem
    private let sleepController: any SleepPolicyControlling
    private let iconPresenter: any SleepStatusPresenting
    private let failureAlertPresenter: @MainActor (String, String) -> Void
    private let showSettings: @MainActor () -> Void
    private let populateSettingsMenu: (@MainActor (NSMenu) -> Void)?
    private let menu = NSMenu()
    private let primaryItem = NSMenuItem()
    private let settingsItem = NSMenuItem()
    private let quitItem = NSMenuItem()
    private var state: State = .loading
    private var lastVerifiedPolicy: SleepPolicy?
    private var requestGeneration = 0
    private let monitorHolder = EventMonitorHolder()
    private var menuPresentation: MenuPresentation = .main
    private var renderedMenuPresentation: MenuPresentation?
    private var pendingMainMenuOpen = false
    private var pendingRightClickMenuOpen = false
    private var pendingSettingsMenuOpen = false
    private var menuIsOpen = false
    private var heartbeatTimer: Timer?

    init(
        statusItem: NSStatusItem,
        sleepController: any SleepPolicyControlling,
        populateSettingsMenu: (@MainActor (NSMenu) -> Void)? = nil,
        iconPresenter: (any SleepStatusPresenting)? = nil,
        showSettings: @escaping @MainActor () -> Void = {},
        failureAlertPresenter: @escaping @MainActor (String, String) -> Void =
            SleepMenuController.presentFailureAlert
    ) {
        self.statusItem = statusItem
        self.sleepController = sleepController
        self.populateSettingsMenu = populateSettingsMenu
        self.iconPresenter = iconPresenter ?? SleepStatusIconPresenter(button: statusItem.button)
        self.showSettings = showSettings
        self.failureAlertPresenter = failureAlertPresenter
        super.init()

        menu.delegate = self
        statusItem.menu = menu
        configureQuitItem()
        rebuildMenu(for: .main)
        setupClickMonitors()
        setupSystemObservers()
        startHeartbeat()
        render()
        refreshPolicy()
    }

    private func configureQuitItem() {
        quitItem.title = SleepModeStrings.quit
        quitItem.target = self
        quitItem.action = #selector(quitApp)
        quitItem.keyEquivalent = ""
    }

    isolated deinit {
        heartbeatTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        if let rightClickMonitor = monitorHolder.rightClickMonitor {
            NSEvent.removeMonitor(rightClickMonitor)
        }
        if let leftClickMonitor = monitorHolder.leftClickMonitor {
            NSEvent.removeMonitor(leftClickMonitor)
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        pendingRightClickMenuOpen = false
        pendingSettingsMenuOpen = false
        menuIsOpen = true
        statusItem.button?.highlight(true)
        if menuPresentation == .quit {
            rebuildMenu(for: .quit)
            return
        } else if menuPresentation == .settings {
            rebuildMenu(for: .settings)
            return
        }
        rebuildMenu(for: .main)
        refreshPolicy()
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        let reopenPresentation: MenuPresentation?
        if pendingSettingsMenuOpen {
            reopenPresentation = .settings
        } else if pendingMainMenuOpen {
            reopenPresentation = .main
        } else if pendingRightClickMenuOpen {
            reopenPresentation = .quit
        } else if menuPresentation == .quit, currentEventIsLeftClickOnStatusItem() {
            reopenPresentation = .main
        } else {
            reopenPresentation = nil
        }
        pendingMainMenuOpen = false
        pendingRightClickMenuOpen = false
        pendingSettingsMenuOpen = false
        menuIsOpen = false
        statusItem.button?.highlight(false)
        if let reopenPresentation {
            menuPresentation = reopenPresentation
            rebuildMenu(for: reopenPresentation)
            DispatchQueue.main.async { [weak self] in
                self?.openMenu(reopenPresentation)
            }
        } else {
            menuPresentation = .main
            rebuildMenu(for: .main)
        }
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

    private func rebuildMenu(for presentation: MenuPresentation = .main) {
        switch presentation {
        case .quit:
            guard renderedMenuPresentation != .quit else { return }
            menu.removeAllItems()
            quitItem.title = SleepModeStrings.quit
            quitItem.target = self
            quitItem.action = #selector(quitApp)
            quitItem.keyEquivalent = ""
            menu.addItem(quitItem)
            renderedMenuPresentation = .quit

        case .settings:
            guard renderedMenuPresentation != .settings else { return }
            menu.removeAllItems()
            populateSettingsMenu?(menu)
            renderedMenuPresentation = .settings

        case .main:
            guard renderedMenuPresentation != .main else { return }
            menu.removeAllItems()
            primaryItem.target = self
            primaryItem.action = #selector(primaryAction)
            menu.addItem(primaryItem)
            menu.addItem(.separator())
            settingsItem.title = SleepModeStrings.settings
            settingsItem.target = self
            settingsItem.action = #selector(showSettingsView)
            settingsItem.submenu = nil
            menu.addItem(settingsItem)
            renderedMenuPresentation = .main
            render()
        }
    }

    private func openMenu(_ presentation: MenuPresentation) {
        menuPresentation = presentation
        if menuIsOpen {
            rebuildMenu(for: presentation)
            menu.update()
            return
        }
        statusItem.button?.performClick(nil)
    }

    private func setupClickMonitors() {
        monitorHolder.rightClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
            guard let self else { return event }
            let isRightClick = (event.type == .rightMouseDown)
                || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
            guard isRightClick, self.isEventInsideStatusItem(event), self.statusItem.button != nil else {
                return event
            }
            if self.menuIsOpen {
                self.pendingRightClickMenuOpen = true
                self.menuPresentation = .quit
                self.rebuildMenu(for: .quit)
                self.menu.update()
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.menuIsOpen else { return }
                    self.pendingRightClickMenuOpen = false
                }
            } else {
                self.openMenu(.quit)
            }
            return nil
        }

        monitorHolder.leftClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self,
                  !event.modifierFlags.contains(.control),
                  self.menuIsOpen,
                  self.menuPresentation == .quit,
                  self.isEventInsideStatusItem(event) else { return event }
            self.pendingMainMenuOpen = true
            self.menuPresentation = .main
            self.rebuildMenu(for: .main)
            self.menu.update()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.menuIsOpen else { return }
                self.pendingMainMenuOpen = false
            }
            return nil
        }
    }

    private func currentEventIsLeftClickOnStatusItem() -> Bool {
        guard let event = NSApp.currentEvent,
              event.type == .leftMouseDown || event.type == .leftMouseUp else {
            return false
        }
        return isEventInsideStatusItem(event)
    }

    private func isEventInsideStatusItem(_ event: NSEvent) -> Bool {
        guard let button = statusItem.button, let host = button.window else { return false }
        let screenPoint: NSPoint
        if let eventWindow = event.window {
            screenPoint = eventWindow.convertPoint(toScreen: event.locationInWindow)
        } else {
            screenPoint = NSEvent.mouseLocation
        }
        let buttonFrame = host.convertToScreen(button.convert(button.bounds, to: nil))
        return buttonFrame.contains(screenPoint)
    }

    @objc private func primaryAction() {
        performPrimaryAction()
    }

    @objc private func showSettingsView() {
        showSettings()
        pendingSettingsMenuOpen = true
        menuPresentation = .settings
        rebuildMenu(for: .settings)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.statusItem.button?.performClick(nil)
        }
    }

    func reopenSettingsMenu() {
        guard menuIsOpen, menuPresentation == .settings else { return }
        pendingSettingsMenuOpen = true
        menu.cancelTracking()
    }

    var contextMenuItems: [NSMenuItem] {
        [quitItem]
    }

    @objc func quitApp() {
        NSApp.terminate(nil)
    }

    private func setupSystemObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePolicyDidChangeNotification(_:)),
            name: .sleepPolicyDidChange,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleSystemWakeNotification(_:)),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChangedNotification(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    private func startHeartbeat() {
        heartbeatTimer?.invalidate()
        let timer = Timer(timeInterval: 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshPolicy(silently: true)
            }
        }
        timer.tolerance = 5.0
        heartbeatTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func handleSystemWakeNotification(_ notification: Notification) {
        refreshPolicy(silently: true)
    }

    @objc private func handleScreenParametersChangedNotification(_ notification: Notification) {
        refreshPolicy(silently: true)
    }

    @objc private func handlePolicyDidChangeNotification(_ notification: Notification) {
        guard let policy = notification.object as? SleepPolicy else { return }
        if case .changing = state { return }
        if case .policy(let current) = state, current == policy { return }
        state = .policy(policy)
        render(animatePolicyTransition: true)
    }

    private func render(animatePolicyTransition: Bool = false) {
        primaryItem.title = title(for: effectivePolicy)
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

    func refreshPolicy(silently: Bool = false) {
        if case .changing = state {
            return
        }

        requestGeneration &+= 1
        let generation = requestGeneration
        if !silently || state == .loading || state == .unavailable {
            state = .loading
            render()
        }

        sleepController.currentPolicy { [weak self] result in
            guard let self, self.requestGeneration == generation else { return }
            switch result {
            case .success(let policy):
                let policyChanged = (self.effectivePolicy != policy)
                self.state = .policy(policy)
                if policyChanged || !silently {
                    self.render(animatePolicyTransition: policyChanged)
                }
            case .failure:
                self.state = .unavailable
                self.render()
            }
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

private final class EventMonitorHolder: @unchecked Sendable {
    var rightClickMonitor: Any?
    var leftClickMonitor: Any?
}

