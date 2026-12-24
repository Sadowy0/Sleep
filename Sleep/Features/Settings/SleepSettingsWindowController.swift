import Cocoa

// MARK: - Native Settings Menu Controller

@MainActor
final class SleepSettingsWindowController: NSObject {
    private let scheduleSection: SleepScheduleSettingsSection
    private let indicatorSection: SleepIndicatorPlacementSection
    private let focusApplicationSection: FocusApplicationSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection
    private let errorPresenter = SleepSettingsErrorPresenter()

    private lazy var scheduleWrapper: NSView = wrapSection(scheduleSection, width: 280)
    private lazy var indicatorWrapper: NSView = wrapSection(indicatorSection, width: 280, vPad: 6)
    private lazy var indicatorOptionsWrapper: NSView = wrapSection(indicatorSection.optionsRow, width: 280, vPad: 4)
    private lazy var focusApplicationWrapper: NSView = wrapSection(focusApplicationSection, width: 280)
    private lazy var loginWrapper: NSView = wrapSection(loginItemSection, width: 280)
    private lazy var permissionWrapper: NSView = wrapSection(permissionSection, width: 280)

    private lazy var indicatorItem: NSMenuItem = {
        let item = NSMenuItem(); item.view = indicatorWrapper; item.isEnabled = true; return item
    }()

    private lazy var indicatorOptionsItem: NSMenuItem = {
        let item = NSMenuItem(); item.view = indicatorOptionsWrapper; item.isEnabled = true; return item
    }()

    private lazy var scheduleItem: NSMenuItem = {
        let item = NSMenuItem()
        item.view = scheduleWrapper
        item.isEnabled = true
        return item
    }()

    private lazy var loginItem: NSMenuItem = {
        let item = NSMenuItem()
        item.view = loginWrapper
        item.isEnabled = true
        return item
    }()

    private lazy var focusApplicationItem: NSMenuItem = {
        let item = NSMenuItem()
        item.view = focusApplicationWrapper
        item.isEnabled = true
        return item
    }()

    private lazy var permissionItem: NSMenuItem = {
        let item = NSMenuItem()
        item.view = permissionWrapper
        item.isEnabled = true
        return item
    }()

    private let separatorItem = NSMenuItem.separator()
    private let indicatorSeparatorItem = NSMenuItem.separator()
    private let permissionSeparatorItem = NSMenuItem.separator()

    init(
        scheduleManager: any SleepScheduleManaging,
        loginItemManager: any LoginItemManaging,
        permissionManager: any SystemSleepPermissionManaging,
        focusApplicationStore: any FocusApplicationTargetStoring,
        focusStatusDetail: (@MainActor ([FocusApplicationTarget]) -> String)? = nil,
        focusStatusTooltip: (@MainActor ([FocusApplicationTarget]) -> String)? = nil,
        onScheduleEnabledChange: (@MainActor (Bool) -> Void)? = nil,
        badgePlacementProvider: @escaping @MainActor () -> SleepMenuBarBadgePlacement = { .load() },
        onBadgePlacementChange: (@MainActor (SleepMenuBarBadgePlacement) -> Void)? = nil,
        indicatorEnabledProvider: @escaping @MainActor () -> Bool = { SleepMenuBarBadgePlacement.loadEnabled() },
        onIndicatorEnabledChange: (@MainActor (Bool) -> Void)? = nil,
        indicatorColorProvider: @escaping @MainActor () -> SleepMenuBarBadgeColor = { .load() },
        onIndicatorColorChange: (@MainActor (SleepMenuBarBadgeColor) -> Void)? = nil,
        onFocusApplicationChange: @escaping @MainActor ([FocusApplicationTarget]) -> Void
    ) {
        scheduleSection = SleepScheduleSettingsSection(scheduleManager: scheduleManager)
        indicatorSection = SleepIndicatorPlacementSection(
            currentEnabled: indicatorEnabledProvider,
            currentPlacement: badgePlacementProvider,
            currentColor: indicatorColorProvider,
            embedsOptionsRow: false,
            onEnabledChange: onIndicatorEnabledChange,
            onSelectionChange: onBadgePlacementChange,
            onColorChange: onIndicatorColorChange
        )
        loginItemSection = SleepLoginItemSettingsSection(
            loginItemManager: loginItemManager,
            errorPresenter: errorPresenter
        )
        permissionSection = SleepPermissionSettingsSection(
            permissionManager: permissionManager,
            errorPresenter: errorPresenter
        )
        focusApplicationSection = FocusApplicationSettingsSection(
            store: focusApplicationStore,
            statusDetail: focusStatusDetail,
            statusTooltip: focusStatusTooltip
        )

        super.init()

        scheduleSection.onToggleChanged = { [weak self] in
            guard let self else { return }
            self.updateScheduleWrapperFrame()
            self.scheduleItem.menu?.update()
            onScheduleEnabledChange?(scheduleManager.schedule.isEnabled)
        }
        scheduleSection.onError = { [weak self] message in
            self?.errorPresenter.presentError(
                title: SleepModeStrings.operationFailedTitle,
                message: message
            )
        }

        permissionSection.onStatusChange = { [weak self] status in
            guard let self else { return }
            let needsRepair = (status == .needsRepair)
            self.permissionSeparatorItem.isHidden = !needsRepair
            self.permissionItem.isHidden = !needsRepair
            self.updatePermissionWrapperFrame()
            self.scheduleItem.menu?.update()
        }
        focusApplicationSection.onSelectionChange = { [weak self] target in
            onFocusApplicationChange(target)
            self?.updateFocusApplicationWrapperFrame()
            self?.focusApplicationItem.menu?.update()
        }
        indicatorSection.onLayoutChange = { [weak self] in
            guard let self else { return }
            self.updateIndicatorWrapperFrame()
            self.indicatorItem.menu?.update()
        }
    }

    // MARK: - Public

    func reload() {
        scheduleSection.reload()
        indicatorSection.reload()
        focusApplicationSection.reload()
        loginItemSection.reload()
        permissionSection.reload()
        updateScheduleWrapperFrame()
        updateIndicatorWrapperFrame()
        updateFocusApplicationWrapperFrame()
        updatePermissionWrapperFrame()
    }

    func refreshFocusApplicationStatus() {
        focusApplicationSection.refreshStatus()
        updateFocusApplicationWrapperFrame()
        focusApplicationItem.menu?.update()
    }

    private func updateScheduleWrapperFrame() {
        scheduleWrapper.needsLayout = true
        scheduleWrapper.layoutSubtreeIfNeeded()
        scheduleWrapper.setFrameSize(scheduleWrapper.fittingSize)
        scheduleWrapper.needsDisplay = true
    }

    private func updateIndicatorWrapperFrame() {
        let showOptions = indicatorSection.isIndicatorEnabled
        indicatorSection.optionsRow.isHidden = !showOptions
        indicatorOptionsItem.isHidden = !showOptions
        indicatorWrapper.needsLayout = true
        indicatorWrapper.layoutSubtreeIfNeeded()
        indicatorWrapper.setFrameSize(indicatorWrapper.fittingSize)
        indicatorOptionsWrapper.needsLayout = true
        indicatorOptionsWrapper.layoutSubtreeIfNeeded()
        indicatorOptionsWrapper.setFrameSize(indicatorOptionsWrapper.fittingSize)
        indicatorWrapper.needsDisplay = true
        indicatorOptionsWrapper.needsDisplay = true
    }

    private func updatePermissionWrapperFrame() {
        permissionWrapper.needsLayout = true
        permissionWrapper.layoutSubtreeIfNeeded()
        permissionWrapper.setFrameSize(permissionWrapper.fittingSize)
        permissionWrapper.needsDisplay = true
    }

    private func updateFocusApplicationWrapperFrame() {
        focusApplicationWrapper.needsLayout = true
        focusApplicationWrapper.layoutSubtreeIfNeeded()
        focusApplicationWrapper.setFrameSize(focusApplicationWrapper.fittingSize)
        focusApplicationWrapper.needsDisplay = true
    }

    /// Populates the status item's menu with the settings items.
    func populateMenu(_ targetMenu: NSMenu) {
        reload()
        targetMenu.removeAllItems()
        targetMenu.addItem(focusApplicationItem)
        targetMenu.addItem(separatorItem)
        targetMenu.addItem(scheduleItem)
        targetMenu.addItem(indicatorSeparatorItem)
        targetMenu.addItem(indicatorItem)
        targetMenu.addItem(indicatorOptionsItem)
        indicatorOptionsItem.isHidden = !indicatorSection.isIndicatorEnabled
        targetMenu.addItem(permissionSeparatorItem)
        targetMenu.addItem(permissionItem)
        let needsRepair = !permissionSection.isHidden
        permissionSeparatorItem.isHidden = !needsRepair
        permissionItem.isHidden = !needsRepair
    }

    // MARK: - Layout Helper

    private func wrapSection(_ section: NSView, width: CGFloat, vPad: CGFloat = 8) -> NSView {
        let wrapper = NSView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        section.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(section)

        let hPad: CGFloat = 16

        NSLayoutConstraint.activate([
            section.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: hPad),
            section.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -hPad),
            section.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: vPad),
            section.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -vPad),
            wrapper.widthAnchor.constraint(equalToConstant: width)
        ])

        wrapper.layoutSubtreeIfNeeded()
        wrapper.frame = NSRect(origin: .zero, size: wrapper.fittingSize)
        return wrapper
    }
}
