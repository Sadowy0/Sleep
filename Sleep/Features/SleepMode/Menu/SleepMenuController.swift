import Cocoa

@MainActor
final class SleepMenuController: NSObject, NSMenuDelegate, NSPopoverDelegate {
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
    private let settingsController: SleepSettingsWindowController?

    let menu = NSMenu()
    let primaryItem = NSMenuItem()
    let settingsItem = NSMenuItem()

    private let popover = NSPopover()
    private let primaryRow = MenuRowView(title: SleepModeStrings.turnOffSleep, showsChevron: false)
    private let settingsRow = MenuRowView(title: SleepModeStrings.settings, showsChevron: true)
    private let topSeparator = SleepSettingsSectionLayout.separator()
    private let settingsSeparator = SleepSettingsSectionLayout.separator()
    private let settingsContainer = NSView()
    private var widthConstraint: NSLayoutConstraint?
    private(set) var isExpanded = false

    private var state: State = .loading
    private var lastVerifiedPolicy: SleepPolicy?
    private var requestGeneration = 0

    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    init(
        statusItem: NSStatusItem,
        sleepController: any SleepPolicyControlling,
        iconPresenter: (any SleepStatusPresenting)? = nil,
        settingsController: SleepSettingsWindowController? = nil,
        showSettings: @escaping @MainActor () -> Void = {},
        failureAlertPresenter: @escaping @MainActor (String, String) -> Void =
            SleepMenuController.presentFailureAlert
    ) {
        self.statusItem = statusItem
        self.sleepController = sleepController
        self.iconPresenter = iconPresenter ?? SleepStatusIconPresenter(button: statusItem.button)
        self.settingsController = settingsController
        self.showSettings = showSettings
        self.failureAlertPresenter = failureAlertPresenter
        super.init()

        primaryRow.target = self
        primaryRow.action = #selector(primaryRowClicked)
        settingsRow.target = self
        settingsRow.action = #selector(settingsRowClicked)

        buildMenu()
        buildPopover()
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

    func toggleExpansion() {
        isExpanded.toggle()
        settingsRow.isExpanded = isExpanded
        if isExpanded {
            settingsController?.reload()
        }
        showSettings()

        let targetSize = isExpanded ? NSSize(width: 360, height: 490) : NSSize(width: 220, height: 68)
        let targetWidth: CGFloat = isExpanded ? 360 : 220

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.allowsImplicitAnimation = true

            settingsSeparator.isHidden = !isExpanded
            settingsContainer.isHidden = !isExpanded
            widthConstraint?.constant = targetWidth

            popover.contentSize = targetSize
            popover.contentViewController?.view.layoutSubtreeIfNeeded()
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

        if Self.isRunningUnitTests {
            statusItem.menu = menu
        } else {
            statusItem.menu = nil
            statusItem.button?.target = self
            statusItem.button?.action = #selector(statusItemClicked)
            statusItem.button?.sendAction(on: [.leftMouseUp])
        }
    }

    private func buildPopover() {
        let contentViewController = NSViewController()
        let contentView = NSView()
        contentViewController.view = contentView

        let rootStack = NSStackView()
        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 3
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(rootStack)

        rootStack.addArrangedSubview(primaryRow)
        primaryRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

        rootStack.addArrangedSubview(topSeparator)
        topSeparator.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

        rootStack.addArrangedSubview(settingsRow)
        settingsRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

        settingsSeparator.isHidden = true
        rootStack.addArrangedSubview(settingsSeparator)
        settingsSeparator.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

        settingsContainer.translatesAutoresizingMaskIntoConstraints = false
        settingsContainer.isHidden = true
        rootStack.addArrangedSubview(settingsContainer)
        settingsContainer.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

        if let settingsView = settingsController?.makeSettingsView() {
            settingsContainer.addSubview(settingsView)
            NSLayoutConstraint.activate([
                settingsView.leadingAnchor.constraint(equalTo: settingsContainer.leadingAnchor, constant: 10),
                settingsView.trailingAnchor.constraint(equalTo: settingsContainer.trailingAnchor, constant: -10),
                settingsView.topAnchor.constraint(equalTo: settingsContainer.topAnchor, constant: 8),
                settingsView.bottomAnchor.constraint(equalTo: settingsContainer.bottomAnchor, constant: -8)
            ])
        }

        let width = contentView.widthAnchor.constraint(equalToConstant: 220)
        self.widthConstraint = width
        let bottom = rootStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -5)
        bottom.priority = .defaultLow

        NSLayoutConstraint.activate([
            width,
            bottom,
            rootStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 5),
            rootStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -5),
            rootStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 5)
        ])

        popover.contentViewController = contentViewController
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentSize = NSSize(width: 220, height: 68)
    }

    private var lastCloseTime: TimeInterval = 0

    @objc private func statusItemClicked() {
        let timeSinceClose = ProcessInfo.processInfo.systemUptime - lastCloseTime
        if popover.isShown {
            popover.performClose(nil)
        } else if timeSinceClose < 0.25 {
            return
        } else if let button = statusItem.button {
            refreshPolicy()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func popoverWillShow(_ notification: Notification) {
        statusItem.button?.isHighlighted = true
    }

    func popoverDidClose(_ notification: Notification) {
        lastCloseTime = ProcessInfo.processInfo.systemUptime
        statusItem.button?.isHighlighted = false
        if isExpanded {
            isExpanded = false
            settingsRow.isExpanded = false
            settingsSeparator.isHidden = true
            settingsContainer.isHidden = true
            widthConstraint?.constant = 220
            popover.contentSize = NSSize(width: 220, height: 68)
        }
    }

    @objc private func primaryAction() {
        performPrimaryAction()
    }

    @objc private func primaryRowClicked() {
        performPrimaryAction()
    }

    @objc private func showSettingsView() {
        toggleExpansion()
    }

    @objc private func settingsRowClicked() {
        toggleExpansion()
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
final class MenuRowView: NSControl {
    private let titleLabel = NSTextField(labelWithString: "")
    private let chevronImageView = NSImageView()
    private var trackingArea: NSTrackingArea?
    private var isHovered = false {
        didSet { updateAppearance() }
    }

    var title: String {
        get { titleLabel.stringValue }
        set { titleLabel.stringValue = newValue }
    }

    var showsChevron: Bool = false {
        didSet { chevronImageView.isHidden = !showsChevron }
    }

    var isExpanded: Bool = false {
        didSet {
            let symbolName = isExpanded ? "chevron.up" : "chevron.down"
            chevronImageView.image = NSImage(
                systemSymbolName: symbolName,
                accessibilityDescription: nil
            )?.withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
        }
    }

    init(title: String, showsChevron: Bool = false) {
        super.init(frame: .zero)
        self.titleLabel.stringValue = title
        self.showsChevron = showsChevron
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

        titleLabel.font = .systemFont(ofSize: 13, weight: .regular)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.isSelectable = false
        titleLabel.isEditable = false
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        chevronImageView.image = NSImage(
            systemSymbolName: "chevron.down",
            accessibilityDescription: nil
        )?.withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
        chevronImageView.contentTintColor = .secondaryLabelColor
        chevronImageView.isHidden = !showsChevron
        chevronImageView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(titleLabel)
        addSubview(chevronImageView)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevronImageView.leadingAnchor, constant: -8),
            chevronImageView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            chevronImageView.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    private func updateAppearance() {
        if isHovered {
            layer?.backgroundColor = NSColor.selectedContentBackgroundColor.cgColor
            titleLabel.textColor = .selectedMenuItemTextColor
            chevronImageView.contentTintColor = .selectedMenuItemTextColor
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            titleLabel.textColor = .labelColor
            chevronImageView.contentTintColor = .secondaryLabelColor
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
        isHovered = true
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
