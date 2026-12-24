import Cocoa

// MARK: - Native Settings Menu Controller

@MainActor
final class SleepSettingsWindowController: NSObject {
    private let scheduleSection: SleepScheduleSettingsSection
    private let focusApplicationSection: FocusApplicationSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection
    private let errorPresenter = SleepSettingsErrorPresenter()

    private lazy var scheduleWrapper: NSView = wrapSection(scheduleSection, width: 280)
    private lazy var focusApplicationWrapper: NSView = wrapSection(focusApplicationSection, width: 280)
    private lazy var loginWrapper: NSView = wrapSection(loginItemSection, width: 280)
    private lazy var permissionWrapper: NSView = wrapSection(permissionSection, width: 280)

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
    private let permissionSeparatorItem = NSMenuItem.separator()

    init(
        scheduleManager: any SleepScheduleManaging,
        loginItemManager: any LoginItemManaging,
        permissionManager: any SystemSleepPermissionManaging,
        focusApplicationStore: any FocusApplicationTargetStoring,
        focusStatusDetail: (@MainActor ([FocusApplicationTarget]) -> String)? = nil,
        focusStatusTooltip: (@MainActor ([FocusApplicationTarget]) -> String)? = nil,
        onScheduleEnabledChange: (@MainActor (Bool) -> Void)? = nil,
        onFocusApplicationChange: @escaping @MainActor ([FocusApplicationTarget]) -> Void
    ) {
        scheduleSection = SleepScheduleSettingsSection(scheduleManager: scheduleManager)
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
    }

    // MARK: - Public

    func reload() {
        scheduleSection.reload()
        focusApplicationSection.reload()
        loginItemSection.reload()
        permissionSection.reload()
        updateScheduleWrapperFrame()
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
        targetMenu.addItem(permissionSeparatorItem)
        targetMenu.addItem(permissionItem)
        let needsRepair = !permissionSection.isHidden
        permissionSeparatorItem.isHidden = !needsRepair
        permissionItem.isHidden = !needsRepair
    }

    // MARK: - Layout Helper

    private func wrapSection(_ section: NSView, width: CGFloat) -> NSView {
        let wrapper = NSView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        section.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(section)

        let hPad: CGFloat = 16
        let vPad: CGFloat = 8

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
