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
    private let primaryItem = NSMenuItem()
    private var state: State = .loading
    private var lastVerifiedPolicy: SleepPolicy?
    private var requestGeneration = 0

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
        render()
        refreshPolicy()
    }

    func menuWillOpen(_ menu: NSMenu) {
        refreshPolicy()
    }

    func performPrimaryAction() {
        switch state {
        case .policy(let policy):
            changePolicy(to: policy.toggled)
        case .unavailable:
            refreshPolicy()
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

        let footerItem = NSMenuItem()
        footerItem.view = SleepMenuFooterView(
            onSettings: { [weak self] in
                self?.openSettings()
            },
            onQuit: { [weak self] in
                self?.quitApplication()
            }
        )
        menu.addItem(footerItem)
        statusItem.menu = menu
    }

    @objc private func primaryAction() {
        performPrimaryAction()
    }

    @objc private func quitApplication() {
        NSApp.terminate(nil)
    }

    private func openSettings() {
        menu.cancelTracking()
        showSettings()
    }

    private func render(animatePolicyTransition: Bool = false) {
        switch state {
        case .policy(let policy):
            primaryItem.title = title(for: policy)
            primaryItem.state = policy.isSystemSleepEnabled ? .on : .off
            primaryItem.isEnabled = true
            displayVerifiedPolicy(policy, animate: animatePolicyTransition)
        case .loading, .changing:
            primaryItem.title = SleepModeStrings.checking
            primaryItem.state = .off
            primaryItem.isEnabled = false
            displayUnverifiedStatus(SleepModeStrings.checking)
        case .unavailable:
            primaryItem.title = SleepModeStrings.retry
            primaryItem.state = .off
            primaryItem.isEnabled = true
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
