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
    private let failureAlertPresenter: @MainActor (String, String) -> Void
    private let showSettings: @MainActor () -> Void
    private let menu = NSMenu()
    private let contextMenu = NSMenu()
    private let primaryItem = NSMenuItem()
    private let settingsItem = NSMenuItem()
    private let quitItem = NSMenuItem()
    private var state: State = .loading
    private var lastVerifiedPolicy: SleepPolicy?
    private var requestGeneration = 0
    private let monitorHolder = EventMonitorHolder()

    init(
        statusItem: NSStatusItem,
        sleepController: any SleepPolicyControlling,
        iconPresenter: (any SleepStatusPresenting)? = nil,
        showSettings: @escaping @MainActor () -> Void = {},
        failureAlertPresenter: @escaping @MainActor (String, String) -> Void =
            SleepMenuController.presentFailureAlert
    ) {
        self.statusItem = statusItem
        self.sleepController = sleepController
        self.iconPresenter = iconPresenter ?? SleepStatusIconPresenter(button: statusItem.button)
        self.showSettings = showSettings
        self.failureAlertPresenter = failureAlertPresenter
        super.init()

        buildMenu()
        buildContextMenu()
        setupRightClickMonitor()
        render()
        refreshPolicy()
    }

    deinit {
        if let monitor = monitorHolder.monitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        if menu == self.menu {
            refreshPolicy()
        }
        statusItem.button?.isHighlighted = true
    }

    func menuDidClose(_ menu: NSMenu) {
        statusItem.button?.isHighlighted = false
        statusItem.button?.needsDisplay = true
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

        primaryItem.target = self
        primaryItem.action = #selector(primaryAction)
        menu.addItem(primaryItem)
        menu.addItem(.separator())

        settingsItem.title = SleepModeStrings.settings
        settingsItem.target = self
        settingsItem.action = #selector(showSettingsView)
        menu.addItem(settingsItem)

        statusItem.menu = menu
    }

    private func buildContextMenu() {
        contextMenu.delegate = self

        quitItem.title = SleepModeStrings.quit
        quitItem.target = self
        quitItem.action = #selector(quitApp)
        quitItem.keyEquivalent = "q"
        contextMenu.addItem(quitItem)
    }

    private func setupRightClickMonitor() {
        monitorHolder.monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
            guard let self, let button = self.statusItem.button, event.window == button.window else {
                return event
            }
            let isRightClick = (event.type == .rightMouseDown)
                || (event.modifierFlags.contains(.control))
            if isRightClick {
                self.contextMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
                return nil
            }
            return event
        }
    }

    @objc private func primaryAction() {
        performPrimaryAction()
    }

    @objc private func showSettingsView() {
        showSettings()
    }

    var contextMenuItems: [NSMenuItem] {
        contextMenu.items
    }

    @objc func quitApp() {
        NSApp.terminate(nil)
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

private final class EventMonitorHolder: @unchecked Sendable {
    var monitor: Any?
}

