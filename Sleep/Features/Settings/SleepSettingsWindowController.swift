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
        focusEnergySettings: any FocusEnergySettingsStoring,
        onFocusApplicationChange: @escaping @MainActor (FocusApplicationTarget?) -> Void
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
            energySettings: focusEnergySettings
        )

        super.init()

        scheduleSection.onToggleChanged = { [weak self] in
            guard let self else { return }
            self.updateScheduleWrapperFrame()
            self.scheduleItem.menu?.update()
        }

        permissionSection.onStatusChange = { [weak self] status in
            guard let self else { return }
            let needsRepair = (status == .needsRepair)
            self.permissionSeparatorItem.isHidden = !needsRepair
            self.permissionItem.isHidden = !needsRepair
            self.updatePermissionWrapperFrame()
            self.scheduleItem.menu?.update()
        }
        focusApplicationSection.onSelectionChange = onFocusApplicationChange
    }

    var onFocusEnergySettingsChange: (@MainActor () -> Void)? {
        didSet {
            focusApplicationSection.onEnergySettingsChange = onFocusEnergySettingsChange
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

    private func updateScheduleWrapperFrame() {
        scheduleWrapper.layoutSubtreeIfNeeded()
        scheduleWrapper.frame = NSRect(origin: .zero, size: scheduleWrapper.fittingSize)
    }

    private func updatePermissionWrapperFrame() {
        permissionWrapper.layoutSubtreeIfNeeded()
        permissionWrapper.frame = NSRect(origin: .zero, size: permissionWrapper.fittingSize)
    }

    private func updateFocusApplicationWrapperFrame() {
        focusApplicationWrapper.layoutSubtreeIfNeeded()
        focusApplicationWrapper.frame = NSRect(origin: .zero, size: focusApplicationWrapper.fittingSize)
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
