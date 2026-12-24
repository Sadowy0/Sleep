import Cocoa
import OSLog
@MainActor
final class SleepMenuController: NSObject, NSMenuDelegate, SleepMenuSystemEventObserving {
    private enum State: Equatable {
        case loading
        case policy(SleepPolicy)
        case changing(SleepPolicy)
        case unavailable
    }
    private enum MenuPresentation: Equatable {
        case settings
        case context
    }
    private let statusItem: NSStatusItem
    private let sleepController: any SleepPolicyControlling
    private let iconPresenter: any SleepStatusPresenting
    private let failureAlertPresenter: @MainActor (String, String) -> Void
    private let showSettings: @MainActor () -> Void
    private let populateSettingsMenu: (@MainActor (NSMenu) -> Void)?
    private let onManualPolicyChange: (@MainActor (SleepPolicy) -> Void)?
    private let loginItemController: SleepMenuLoginItemController?
    private let dockController: FocusMenuBarDockController?
    private let menu = NSMenu()
    private let quitItem = NSMenuItem()
    private var state: State = .loading
    private var lastVerifiedPolicy: SleepPolicy?
    private var reading = false
    private var toggleAfterRead = false
    private var requestGeneration = 0
    private var menuPresentation: MenuPresentation = .settings
    private var renderedMenuPresentation: MenuPresentation?
    private var menuIsOpen = false
    private var dockFallbackToStandalone = false
    private var systemEventObserver: SleepMenuSystemEventObserver?
    private lazy var statusItemGestureMonitor: SleepStatusItemGestureMonitor? = {
        guard let button = statusItem.button else { return nil }
        return SleepStatusItemGestureMonitor(
            button: button,
            togglePolicy: { [weak self] in
                guard let self, !self.menuIsOpen else { return }
                self.performPrimaryAction()
            },
            showSettings: { [weak self] in
                self?.openSettingsFromGesture()
            },
            showContextMenu: { [weak self] in
                self?.openMenu(.context)
            }
        )
    }()
    init(
        statusItem: NSStatusItem,
        sleepController: any SleepPolicyControlling,
        populateSettingsMenu: (@MainActor (NSMenu) -> Void)? = nil,
        iconPresenter: (any SleepStatusPresenting)? = nil,
        showSettings: @escaping @MainActor () -> Void = {},
        loginItemManager: (any LoginItemManaging)? = nil,
        dockController: FocusMenuBarDockController? = nil,
        failureAlertPresenter: @escaping @MainActor (String, String) -> Void =
            SleepMenuController.presentFailureAlert,
        onManualPolicyChange: (@MainActor (SleepPolicy) -> Void)? = nil
    ) {
        self.statusItem = statusItem
        self.sleepController = sleepController
        self.populateSettingsMenu = populateSettingsMenu
        self.iconPresenter = iconPresenter ?? SleepStatusIconPresenter(button: statusItem.button)
        self.showSettings = showSettings
        self.failureAlertPresenter = failureAlertPresenter
        self.onManualPolicyChange = onManualPolicyChange
        self.dockController = dockController
        self.loginItemController = loginItemManager.map {
            SleepMenuLoginItemController(
                loginItemManager: $0,
                failureAlertPresenter: failureAlertPresenter
            )
        }
        super.init()
        menu.delegate = self
        statusItem.menu = nil
        configureStatusItemButton()
        configureQuitItem()
        configureDockController()
        self.systemEventObserver = SleepMenuSystemEventObserver(delegate: self)
        render()
        refreshPolicy()
    }
    private func configureStatusItemButton() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(statusItemActivated(_:))
        _ = statusItemGestureMonitor
    }
    private func configureQuitItem() {
        quitItem.title = SleepModeStrings.quit
        quitItem.target = self; quitItem.action = #selector(quitApp); quitItem.keyEquivalent = ""
    }
    private func configureDockController() {
        guard let dockController else { return }
        statusItem.isVisible = false
        dockFallbackToStandalone = false
        dockController.onDockStateChanged = { [weak self] isDocked in
            guard let self else { return }
            self.dockFallbackToStandalone = !isDocked
            self.statusItem.isVisible = !isDocked
            if !isDocked { self.iconPresenter.refresh(animate: false) }
        }
        dockController.onTogglePolicy = { [weak self] in
            guard let self, !self.menuIsOpen else { return }
            self.performPrimaryAction()
        }
        dockController.onOpenMenu = { [weak self] presentation, anchorView in
            guard let self else { return }
            let target: MenuPresentation = (presentation == .context) ? .context : .settings
            if target == .settings { self.showSettings() }
            self.openMenu(target, relativeTo: anchorView)
        }
        dockController.isMenuOpen = { [weak self] in self?.menuIsOpen == true }
        dockController.start()
    }
    // MARK: - NSMenuDelegate
    func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        menuIsOpen = true
        if dockController?.isDocked != true {
            statusItem.button?.highlight(true)
        }
        rebuildMenu(for: menuPresentation)
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        menuIsOpen = false
        statusItem.button?.highlight(false)
        renderedMenuPresentation = nil
        menuPresentation = .settings
        dockController?.handleMenuDidClose()
    }

    // MARK: - Policy & Menu Actions
    private var effectivePolicy: SleepPolicy {
        switch state {
        case .policy(let policy), .changing(let policy): policy
        case .loading, .unavailable: lastVerifiedPolicy ?? .allowSystemSleep
        }
    }

    func performPrimaryAction() {
        if reading { toggleAfterRead = true; return }
        switch state {
        case .policy(let policy): changePolicy(to: policy.toggled)
        case .unavailable, .loading:
            toggleAfterRead = true
            refreshPolicy()
        case .changing: return
        }
    }
    private func rebuildMenu(for presentation: MenuPresentation = .settings) {
        switch presentation {
        case .context:
            guard renderedMenuPresentation != .context else { return }
            menu.removeAllItems()
            loginItemController?.reload()
            if let loginItemController {
                menu.addItem(loginItemController.menuItem)
            }
            menu.addItem(.separator())
            quitItem.title = SleepModeStrings.quit
            quitItem.target = self; quitItem.action = #selector(quitApp); quitItem.keyEquivalent = ""
            menu.addItem(quitItem)
            renderedMenuPresentation = .context

        case .settings:
            guard renderedMenuPresentation != .settings else { return }
            menu.removeAllItems()
            populateSettingsMenu?(menu)
            if let dockController, !dockController.isAccessibilityTrusted {
                if !menu.items.isEmpty { menu.addItem(.separator()) }
                let axItem = NSMenuItem(title: "Enable Focus Dock (Accessibility)…", action: #selector(openAccessibilityForFocusDock), keyEquivalent: "")
                axItem.target = self; menu.addItem(axItem)
            }
            renderedMenuPresentation = .settings
        }
    }

    private func openMenu(_ presentation: MenuPresentation, relativeTo anchorView: NSView? = nil) {
        menuPresentation = presentation
        if menuIsOpen {
            rebuildMenu(for: presentation); menu.update(); return
        }
        guard let targetView = anchorView ?? statusItem.button else { return }
        rebuildMenu(for: presentation); menu.update()
        menu.popUp(positioning: nil, at: NSPoint(x: targetView.bounds.minX, y: targetView.isFlipped ? targetView.bounds.maxY : targetView.bounds.minY), in: targetView)
    }

    @objc func statusItemActivated(_ sender: Any?) {
        let event = NSApp.currentEvent
        let isContextClick = event?.type == .rightMouseUp
            || (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true)
        if isContextClick { openMenu(.context); return }
        if statusItemGestureMonitor?.consumeSettingsGesture() == true { return }
        if menuIsOpen { menu.cancelTracking(); return }
        showSettings()
        openMenu(.settings)
    }

    private func openSettingsFromGesture() {
        showSettings()
        openMenu(.settings)
    }

    var settingsMenuItems: [NSMenuItem] {
        renderedMenuPresentation = nil
        rebuildMenu(for: .settings)
        return menu.items
    }

    var contextMenuItems: [NSMenuItem] {
        rebuildMenu(for: .context)
        return menu.items
    }

    @objc func quitApp() { NSApp.terminate(nil) }

    func updateScheduleEnabled(_ enabled: Bool) { dockController?.updateScheduleEnabled(enabled) }
    func updateBadgePlacement(_ placement: SleepMenuBarBadgePlacement) { dockController?.updatePlacement(placement) }
    func updateIndicatorEnabled(_ enabled: Bool) { dockController?.updateIndicatorEnabled(enabled) }
    func updateIndicatorColor(_ color: SleepMenuBarBadgeColor) { dockController?.updateIndicatorColor(color) }
    @objc private func openAccessibilityForFocusDock() { dockController?.openAccessibilitySettings() }

    // MARK: - SleepMenuSystemEventObserving

    private func restoreStatusItem() {
        if let dockController {
            if dockFallbackToStandalone {
                if !statusItem.isVisible { statusItem.isVisible = true }
                iconPresenter.refresh(animate: false)
            } else {
                statusItem.isVisible = false
                dockController.requestProbe()
            }
        } else {
            if !statusItem.isVisible {
                Logger().notice("Restoring hidden Sleep status item")
                statusItem.isVisible = true
            }
            iconPresenter.refresh(animate: false)
        }
        refreshPolicy(silently: true)
    }

    func systemEventObserverDidWake() { restoreStatusItem() }
    func systemEventObserverScreensDidWake() { restoreStatusItem() }
    func systemEventObserverScreensDidSleep() { iconPresenter.refresh(animate: false) }
    func systemEventObserverSystemWillSleep() { iconPresenter.refresh(animate: false) }
    func systemEventObserverSessionDidResignActive() { iconPresenter.refresh(animate: false) }
    func systemEventObserverSessionDidBecomeActive() { restoreStatusItem() }
    func systemEventObserverScreenParametersDidChange() { restoreStatusItem() }

    func systemEventObserverPolicyDidChange(to policy: SleepPolicy) {
        if case .changing = state { return }
        if case .policy(let current) = state, current == policy { return }
        requestGeneration &+= 1
        reading = false
        state = .policy(policy)
        render(animatePolicyTransition: true)
        announcePolicyChange(policy)
        if toggleAfterRead {
            toggleAfterRead = false
            performPrimaryAction()
        }
    }

    private func announcePolicyChange(_ policy: SleepPolicy) {
        let announcement = (policy == .preventSystemSleep)
            ? SleepModeStrings.tooltipSleepOff
            : SleepModeStrings.tooltipSleepOn
        NSAccessibility.post(
            element: NSApplication.shared,
            notification: .announcementRequested,
            userInfo: [
                .announcement: announcement,
                .priority: NSAccessibilityPriorityLevel.high.rawValue
            ]
        )
    }

    // MARK: - Rendering & State

    private func render(animatePolicyTransition: Bool = false) {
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
        dockController?.updatePolicy(policy)
        guard dockController == nil || dockFallbackToStandalone else { return }
        iconPresenter.display(policy: policy, statusDescription: SleepModeStrings.statusDescription(for: policy), animate: animate)
    }

    private func displayUnverifiedStatus(_ statusDescription: String) {
        guard dockController == nil || dockFallbackToStandalone else { return }
        if let lastVerifiedPolicy {
            iconPresenter.display(policy: lastVerifiedPolicy, statusDescription: statusDescription, animate: false)
        } else {
            iconPresenter.displayPending(statusDescription: statusDescription)
        }
    }

    func refreshPolicy(silently: Bool = false) {
        if case .changing = state { return }
        guard !reading else { return }
        reading = true

        requestGeneration &+= 1
        let generation = requestGeneration
        if !silently && lastVerifiedPolicy == nil {
            state = .loading
            render()
        }

        sleepController.currentPolicy { [weak self] result in
            guard let self, self.requestGeneration == generation else { return }
            self.reading = false
            let toggle = self.toggleAfterRead
            self.toggleAfterRead = false
            switch result {
            case .success(let policy):
                let policyChanged = (self.effectivePolicy != policy)
                self.state = .policy(policy)
                self.render(animatePolicyTransition: policyChanged)
                if toggle { self.performPrimaryAction() }
            case .failure:
                self.state = .unavailable
                self.render()
            }
        }
    }

    private func changePolicy(to requestedPolicy: SleepPolicy) {
        reading = false
        requestGeneration &+= 1
        let generation = requestGeneration
        state = .changing(requestedPolicy)
        render()

        sleepController.setPolicy(requestedPolicy) { [weak self] result in
            guard let self, self.requestGeneration == generation else { return }
            switch result {
            case .success(let verifiedPolicy):
                self.state = .policy(verifiedPolicy)
                self.onManualPolicyChange?(verifiedPolicy)
                self.render(animatePolicyTransition: true)
                self.announcePolicyChange(verifiedPolicy)
            case .failure(let error):
                self.state = .unavailable
                self.render()
                let isAuthorizationCancelled =
                    (error as? SleepPolicyError)?.isAuthorizationCancelled ?? false
                self.refreshPolicy(silently: true)
                guard !isAuthorizationCancelled else { return }
                self.failureAlertPresenter(
                    SleepModeStrings.operationFailedTitle,
                    SleepModeStrings.operationFailedMessage
                )
            }
        }
    }

    private static func presentFailureAlert(title: String, message: String) {
        SleepSettingsErrorPresenter().presentError(title: title, message: message)
    }
}
