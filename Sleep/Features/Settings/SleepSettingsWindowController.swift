import Cocoa

// MARK: - Settings NSMenu builder

/// Builds a fresh NSMenu on each opening whose items embed custom AppKit
/// controls (NSSwitch, HourTimelineView).
///
/// NSMenu cannot resize while tracking, so the schedule item always
/// reserves room for the HourTimelineView.  Toggling Daily Schedule only
/// animates the timeline's alphaValue (fade in / fade out) — no height
/// change needed, no menu resize.
@MainActor
final class SleepSettingsWindowController: NSObject {

    private let scheduleSection:   SleepScheduleSettingsSection
    private let loginItemSection:  SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection
    private let errorPresenter = SleepSettingsErrorPresenter()

    private static let menuWidth: CGFloat = 312
    private static let hPad:      CGFloat = 16
    private static let vPad:      CGFloat = 11

    init(
        scheduleManager:   any SleepScheduleManaging,
        loginItemManager:  any LoginItemManaging,
        permissionManager: any SystemSleepPermissionManaging
    ) {
        scheduleSection   = SleepScheduleSettingsSection(scheduleManager: scheduleManager)
        loginItemSection  = SleepLoginItemSettingsSection(
            loginItemManager: loginItemManager,
            errorPresenter:   errorPresenter)
        permissionSection = SleepPermissionSettingsSection(
            permissionManager: permissionManager,
            errorPresenter:    errorPresenter)
        super.init()
    }

    // MARK: Public

    /// Deferred one runloop turn so the main NSMenu fully closes its
    /// tracking loop before we call popUp.
    func showSettings(anchoredTo button: NSButton) {
        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()

        // Always un-hide the timeline before building so the wrapper gets
        // the full height.  Visibility is controlled by alphaValue only.
        prepareTimelineForMenu()

        DispatchQueue.main.async { [weak self, weak button] in
            guard let self, let button else { return }

            // Wire the toggle callback: alpha animation only, no hide/show.
            self.scheduleSection.onRequestAnimatedToggle = { [weak self] isEnabled in
                self?.animateTimeline(visible: isEnabled)
            }

            let menu = self.buildMenu()
            menu.popUp(
                positioning: nil,
                at: NSPoint(x: 0, y: button.bounds.height + 4),
                in: button
            )

            // popUp returns when the menu is dismissed; restore default behaviour.
            self.scheduleSection.onRequestAnimatedToggle = nil
        }
    }

    // MARK: - Private helpers

    /// Make the timeline physically present (not hidden) so the item wrapper
    /// has the correct height.  If the schedule is disabled, alpha = 0.
    private func prepareTimelineForMenu() {
        let timeline = scheduleSection.timelineView
        // Keep the alpha from reload() but ensure isHidden=false so the wrapper
        // is sized to include the timeline slot regardless of schedule state.
        timeline.isHidden = false
        // alphaValue was already set by reload(): 1.0 if enabled, 0.0 if not.
    }

    private func animateTimeline(visible: Bool) {
        let timeline = scheduleSection.timelineView
        timeline.isHidden = false          // keep it unhidden throughout
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration                = visible ? 0.22 : 0.18
            ctx.timingFunction          = CAMediaTimingFunction(
                name: visible ? .easeOut : .easeInEaseOut)
            ctx.allowsImplicitAnimation = true
            timeline.animator().alphaValue = visible ? 1.0 : 0.0
        }
    }

    // MARK: - Menu construction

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

    /// Wraps `section` in a concrete-frame view so NSMenu reads the right
    /// item height.  Only leading / trailing / top are pinned to the wrapper;
    /// the section's NSStackView determines its own height, which we then read
    /// after `layoutSubtreeIfNeeded()`.
    private func makeItem(for section: NSView) -> NSMenuItem {
        let hPad  = Self.hPad
        let vPad  = Self.vPad
        let width = Self.menuWidth

        // Wrapper: frame-based (TAMR=true), explicit width — NSMenu reads frame.
        let wrapper = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 0))

        // Section: Auto Layout inside the wrapper (TAMR=false).
        section.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(section)
        NSLayoutConstraint.activate([
            section.leadingAnchor.constraint(
                equalTo: wrapper.leadingAnchor, constant: hPad),
            section.trailingAnchor.constraint(
                equalTo: wrapper.trailingAnchor, constant: -hPad),
            section.topAnchor.constraint(
                equalTo: wrapper.topAnchor, constant: vPad),
            // No bottom anchor — NSStackView determines its own height.
        ])

        // Force layout with the concrete wrapper width so NSStackView can
        // resolve its arranged-subview heights correctly.
        wrapper.layoutSubtreeIfNeeded()

        let sectionH  = section.frame.height
        let wrapperH  = max(sectionH + vPad * 2, vPad * 2 + 24)
        wrapper.frame = NSRect(x: 0, y: 0, width: width, height: wrapperH)

        let item       = NSMenuItem()
        item.view      = wrapper
        item.isEnabled = true
        return item
    }
}
