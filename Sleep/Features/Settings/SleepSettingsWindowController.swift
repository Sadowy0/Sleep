import Cocoa

// MARK: - Native Settings Menu Controller

@MainActor
final class SleepSettingsWindowController: NSObject {
    private let scheduleSection: SleepScheduleSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection
    private let errorPresenter = SleepSettingsErrorPresenter()

    private lazy var scheduleWrapper: NSView = wrapSection(scheduleSection, width: 280)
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
        permissionManager: any SystemSleepPermissionManaging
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

        super.init()

        scheduleSection.onLayoutChange = { [weak self] in
            guard let self else { return }
            self.updateScheduleWrapperFrame()
            if let menu = self.scheduleItem.menu {
                menu.itemChanged(self.scheduleItem)
                menu.update()
            }
        }
    }

    // MARK: - Public

    func reload() {
        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()
        updateScheduleWrapperFrame()
    }

    private func updateScheduleWrapperFrame() {
        let oldHeight = scheduleWrapper.frame.height
        scheduleWrapper.layoutSubtreeIfNeeded()
        let newSize = scheduleWrapper.fittingSize
        scheduleWrapper.frame = NSRect(origin: .zero, size: newSize)
        let diffHeight = newSize.height - oldHeight
        if diffHeight != 0, let window = scheduleWrapper.window {
            var windowFrame = window.frame
            windowFrame.origin.y -= diffHeight
            windowFrame.size.height += diffHeight
            window.setFrame(windowFrame, display: true, animate: false)
        }
    }

    /// Populates the status item's menu with the settings items.
    func populateMenu(_ targetMenu: NSMenu) {
        reload()
        targetMenu.removeAllItems()
        targetMenu.addItem(scheduleItem)
        targetMenu.addItem(separatorItem)
        targetMenu.addItem(loginItem)
        if !permissionSection.isHidden {
            targetMenu.addItem(permissionSeparatorItem)
            targetMenu.addItem(permissionItem)
        }
    }

    /// Kept for API compatibility
    func showSettings(anchoredTo button: NSButton) {
        reload()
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
