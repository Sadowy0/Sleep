import Cocoa

// MARK: - Native Settings Menu Controller

@MainActor
final class SleepSettingsWindowController: NSObject, NSMenuDelegate {
    let settingsMenu = NSMenu(title: SleepSettingsStrings.title)

    private let scheduleSection: SleepScheduleSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection
    private let errorPresenter = SleepSettingsErrorPresenter()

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
        settingsMenu.delegate = self
        settingsMenu.autoenablesItems = false
        buildMenu()
        setupCallbacks()
    }

    // MARK: - Public

    func reload() {
        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()
    }

    /// Kept for API compatibility
    func showSettings(anchoredTo button: NSButton) {
        reload()
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        reload()
    }

    // MARK: - Menu Construction

    private func buildMenu() {
        settingsMenu.removeAllItems()

        // 1. Daily Schedule Section
        let scheduleItem = NSMenuItem()
        scheduleItem.view = wrapSection(scheduleSection, width: 280)
        scheduleItem.isEnabled = true
        settingsMenu.addItem(scheduleItem)

        // 2. Separator
        settingsMenu.addItem(.separator())

        // 3. Start at Login Section
        let loginItem = NSMenuItem()
        loginItem.view = wrapSection(loginItemSection, width: 280)
        loginItem.isEnabled = true
        settingsMenu.addItem(loginItem)

        // 4. Permission Section (if needed)
        if !permissionSection.isHidden {
            settingsMenu.addItem(.separator())
            let permItem = NSMenuItem()
            permItem.view = wrapSection(permissionSection, width: 280)
            permItem.isEnabled = true
            settingsMenu.addItem(permItem)
        }
    }

    private func setupCallbacks() {
        permissionSection.onStatusChange = { [weak self] status in
            guard let self else { return }
            let isReady = (status == .ready)
            self.permissionSection.isHidden = isReady
            self.buildMenu()
        }
    }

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
