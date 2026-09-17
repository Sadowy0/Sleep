import Cocoa

// MARK: - Settings Item View

/// A self-contained row that fills one NSMenuItem slot.
/// Intrinsic width drives the menu's column width (280 pt min).
@MainActor
private final class SettingsItemView: NSView {
    private static let menuItemWidth: CGFloat = 280
    private static let hPad: CGFloat = 16
    private static let vPad: CGFloat = 10

    private let contentView: NSView

    init(contentView: NSView) {
        self.contentView = contentView
        super.init(frame: .zero)
        wantsLayer = true
        addSubview(contentView)
        contentView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            contentView.leadingAnchor.constraint(
                equalTo: leadingAnchor, constant: Self.hPad),
            contentView.trailingAnchor.constraint(
                equalTo: trailingAnchor, constant: -Self.hPad),
            contentView.topAnchor.constraint(
                equalTo: topAnchor, constant: Self.vPad),
            contentView.bottomAnchor.constraint(
                equalTo: bottomAnchor, constant: -Self.vPad),
            widthAnchor.constraint(greaterThanOrEqualToConstant: Self.menuItemWidth)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }
}

// MARK: - Settings NSMenu builder

/// Builds a standalone NSMenu whose items carry custom NSView content
/// (NSSwitch, HourTimelineView). The menu is presented via
/// `popUp(positioning:at:in:)` anchored directly below the status bar button,
/// matching exactly where NSMenu positions its own menus.
@MainActor
final class SleepSettingsWindowController: NSObject {
    private let scheduleSection: SleepScheduleSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection
    private let errorPresenter = SleepSettingsErrorPresenter()

    // The NSMenu shown when the user opens settings
    private let settingsMenu = NSMenu()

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
        buildMenu()
    }

    /// Shows the settings menu anchored under `button`, exactly where
    /// NSMenu places its standard menus.
    /// Called from within a menu action, so we defer to the next runloop
    /// cycle to let the main menu fully close before we popUp.
    func showSettings(anchoredTo button: NSButton) {
        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()

        // Defer until the main NSMenu has finished its close tracking
        DispatchQueue.main.async { [weak self, weak button] in
            guard let self, let button else { return }
            // Position: top-left of the button window, directly under it
            let pt = NSPoint(x: 0, y: button.bounds.height + 4)
            self.settingsMenu.popUp(positioning: nil, at: pt, in: button)
        }
    }

    // MARK: - Private

    private func buildMenu() {
        settingsMenu.autoenablesItems = false

        // --- Daily Schedule row ---
        let scheduleItem = NSMenuItem()
        scheduleItem.view = SettingsItemView(contentView: scheduleSection)
        scheduleItem.isEnabled = true
        settingsMenu.addItem(scheduleItem)

        // --- separator ---
        settingsMenu.addItem(.separator())

        // --- Start at login row ---
        let loginItem = NSMenuItem()
        loginItem.view = SettingsItemView(contentView: loginItemSection)
        loginItem.isEnabled = true
        settingsMenu.addItem(loginItem)

        // --- Permission row (hidden when not needed) ---
        let permSeparator = NSMenuItem.separator()
        let permItem = NSMenuItem()
        permItem.view = SettingsItemView(contentView: permissionSection)
        permItem.isEnabled = true

        settingsMenu.addItem(permSeparator)
        settingsMenu.addItem(permItem)

        // Observe permission status to show/hide items
        permissionSection.onStatusChange = { [weak self, weak permSeparator, weak permItem] status in
            guard let self else { return }
            let isReady = (status == .ready)
            permSeparator?.isHidden = isReady
            permItem?.isHidden = isReady
            self.updatePermissionVisibility(animated: false)
        }

        // Start with permission section hidden
        permSeparator.isHidden = true
        permItem.isHidden = true
    }

    private func updatePermissionVisibility(animated: Bool) {
        // nothing extra needed — isHidden on NSMenuItem controls visibility
        _ = animated
    }
}
