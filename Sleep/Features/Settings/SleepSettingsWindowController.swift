import Cocoa

// MARK: - Settings NSMenu builder

/// Builds a standalone NSMenu whose items carry custom NSView content
/// (NSSwitch, HourTimelineView). The menu is presented via
/// `popUp(positioning:at:in:)` anchored directly below the status bar button.
@MainActor
final class SleepSettingsWindowController: NSObject {
    private let scheduleSection: SleepScheduleSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection
    private let errorPresenter = SleepSettingsErrorPresenter()

    private static let menuWidth: CGFloat = 280
    private static let hPad: CGFloat = 16
    private static let vPad: CGFloat = 10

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
    }

    /// Shows the settings menu anchored under `button`. Deferred to the next
    /// runloop cycle so the main NSMenu can fully close its tracking loop first.
    func showSettings(anchoredTo button: NSButton) {
        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()

        DispatchQueue.main.async { [weak self, weak button] in
            guard let self, let button else { return }
            let menu = self.buildFreshMenu()
            let pt = NSPoint(x: 0, y: button.bounds.height + 4)
            menu.popUp(positioning: nil, at: pt, in: button)
        }
    }

    // MARK: - Private

    /// Builds a fresh NSMenu every time settings are opened, with properly
    /// sized item views. NSMenuItem reads item.view.frame.size.height directly,
    /// so each wrapper view must have a concrete frame before being added.
    private func buildFreshMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        // Daily Schedule
        menu.addItem(makeItem(for: scheduleSection))

        // Separator
        menu.addItem(.separator())

        // Start at login
        menu.addItem(makeItem(for: loginItemSection))

        // Permission (only when needed)
        if !permissionSection.isHidden {
            menu.addItem(.separator())
            menu.addItem(makeItem(for: permissionSection))
        }

        return menu
    }

    /// Wraps `section` in a padded view whose frame is set to the content's
    /// computed size — required so NSMenu reads the correct item height.
    private func makeItem(for section: NSView) -> NSMenuItem {
        let hPad = Self.hPad
        let vPad = Self.vPad
        let width = Self.menuWidth

        let wrapper = NSView()
        section.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(section)
        NSLayoutConstraint.activate([
            section.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: hPad),
            section.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -hPad),
            section.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: vPad),
            section.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -vPad),
        ])

        // Give the wrapper a concrete width so Auto Layout can compute height
        wrapper.frame = NSRect(x: 0, y: 0, width: width, height: 0)
        let widthConstraint = wrapper.widthAnchor.constraint(equalToConstant: width)
        widthConstraint.isActive = true
        wrapper.layoutSubtreeIfNeeded()
        let fittedHeight = max(wrapper.fittingSize.height, vPad * 2 + 22)
        widthConstraint.isActive = false  // let NSMenu manage width itself
        wrapper.frame = NSRect(x: 0, y: 0, width: width, height: fittedHeight)

        let item = NSMenuItem()
        item.view = wrapper
        item.isEnabled = true
        return item
    }
}
