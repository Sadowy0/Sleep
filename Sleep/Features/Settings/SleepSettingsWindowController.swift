import Cocoa

// MARK: - Settings NSMenu builder

/// Builds a fresh NSMenu on each opening, with items whose views carry
/// interactive AppKit controls (NSSwitch, HourTimelineView).
///
/// Key sizing rule: NSMenuItem reads `item.view.frame.size` directly.
/// The wrapper view uses a concrete frame (TAMR=true) while the section
/// inside uses Auto Layout (TAMR=false). We pin only leading/trailing/top
/// of the section to the wrapper — **no bottom pin** — then let NSStackView's
/// internal layout determine the section height before reading `frame.height`.
@MainActor
final class SleepSettingsWindowController: NSObject {
    private let scheduleSection: SleepScheduleSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection
    private let errorPresenter = SleepSettingsErrorPresenter()

    private static let menuWidth: CGFloat = 312
    private static let hPad:      CGFloat = 16
    private static let vPad:      CGFloat = 11

    init(
        scheduleManager: any SleepScheduleManaging,
        loginItemManager: any LoginItemManaging,
        permissionManager: any SystemSleepPermissionManaging
    ) {
        scheduleSection   = SleepScheduleSettingsSection(scheduleManager: scheduleManager)
        loginItemSection  = SleepLoginItemSettingsSection(
            loginItemManager: loginItemManager,
            errorPresenter: errorPresenter
        )
        permissionSection = SleepPermissionSettingsSection(
            permissionManager: permissionManager,
            errorPresenter: errorPresenter
        )
        super.init()
    }

    /// Shows the settings menu anchored under `button`. Deferred one runloop
    /// turn so the main NSMenu can finish its close tracking first.
    func showSettings(anchoredTo button: NSButton) {
        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()

        DispatchQueue.main.async { [weak self, weak button] in
            guard let self, let button else { return }
            let menu = self.buildMenu()
            let pt   = NSPoint(x: 0, y: button.bounds.height + 4)
            menu.popUp(positioning: nil, at: pt, in: button)
        }
    }

    // MARK: - Private

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        menu.addItem(makeItem(for: scheduleSection))
        menu.addItem(.separator())
        menu.addItem(makeItem(for: loginItemSection))

        if !permissionSection.isHidden {
            menu.addItem(.separator())
            menu.addItem(makeItem(for: permissionSection))
        }

        return menu
    }

    /// Wraps `section` in a concrete-frame view sized to fit its content.
    ///
    /// Layout contract:
    ///  - wrapper: TAMR=true, frame width = menuWidth, height computed below
    ///  - section: TAMR=false, pinned leading/trailing/top to wrapper + padding
    ///    (no bottom pin — height is resolved from NSStackView's own AL)
    ///  - After `layoutSubtreeIfNeeded()` the section's frame.height reflects
    ///    all arranged subviews (including HourTimelineView when visible).
    private func makeItem(for section: NSView) -> NSMenuItem {
        let hPad  = Self.hPad
        let vPad  = Self.vPad
        let width = Self.menuWidth

        // Wrapper: frame-based (TAMR=true), authoritative width for NSMenu
        let wrapper = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 0))

        // Section: pure Auto Layout inside the wrapper
        section.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(section)
        NSLayoutConstraint.activate([
            section.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: hPad),
            section.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -hPad),
            section.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: vPad),
            // NO bottom anchor — section determines its own height via NSStackView
        ])

        // Run layout. NSStackView resolves arranged-subview heights here.
        wrapper.layoutSubtreeIfNeeded()

        // Read section's computed height and size the wrapper accordingly.
        let sectionH  = section.frame.height
        let wrapperH  = max(sectionH + vPad * 2, vPad * 2 + 24)
        wrapper.frame = NSRect(x: 0, y: 0, width: width, height: wrapperH)

        let item = NSMenuItem()
        item.view  = wrapper
        item.isEnabled = true
        return item
    }
}
