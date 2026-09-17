import Cocoa

@MainActor
final class SleepSettingsWindowController: NSWindowController, NSWindowDelegate {
    private let scheduleSection: SleepScheduleSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection

    init(
        scheduleManager: any SleepScheduleManaging,
        loginItemManager: any LoginItemManaging,
        permissionManager: any SystemSleepPermissionManaging,
        calendar: Calendar = .autoupdatingCurrent
    ) {
        let settingsWindow = Self.makeWindow()
        let errorPresenter = SleepSettingsErrorPresenter(window: settingsWindow)

        scheduleSection = SleepScheduleSettingsSection(
            scheduleManager: scheduleManager,
            calendar: calendar
        )
        loginItemSection = SleepLoginItemSettingsSection(
            loginItemManager: loginItemManager,
            errorPresenter: errorPresenter
        )
        permissionSection = SleepPermissionSettingsSection(
            permissionManager: permissionManager,
            errorPresenter: errorPresenter
        )

        super.init(window: settingsWindow)
        settingsWindow.delegate = self
        buildWindowContents()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    /// Opens the settings window positioned near the menu-bar status-item button.
    func showSettings(anchoredTo button: NSButton) {
        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()

        if let window, let buttonWindow = button.window {
            // Convert button frame to screen coordinates
            let buttonScreenFrame = buttonWindow.convertToScreen(button.frame)
            // Fit window on screen: right-align with button, just below the menu bar
            let screen = buttonWindow.screen ?? NSScreen.main
            let screenFrame = screen?.visibleFrame ?? buttonScreenFrame
            let windowWidth = window.frame.width
            let rawX = buttonScreenFrame.maxX - windowWidth
            let x = max(screenFrame.minX, rawX)
            let y = buttonScreenFrame.minY - 6
            window.setFrameTopLeftPoint(NSPoint(x: x, y: y))
        }

        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private static func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 300),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        return window
    }

    // MARK: - NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        window?.close()
    }

    private func buildWindowContents() {
        guard let window else { return }

        let contentView = NSView()
        window.contentView = contentView

        let contentStack = NSStackView()
        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 20
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(contentStack)

        let sections: [NSStackView] = [scheduleSection, loginItemSection, permissionSection]
        for (index, section) in sections.enumerated() {
            contentStack.addArrangedSubview(section)
            section.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
            if index + 1 < sections.count {
                let separator = SleepSettingsSectionLayout.separator()
                contentStack.addArrangedSubview(separator)
                separator.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
            }
        }

        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            contentStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            contentStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 28),
            contentStack.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -20)
        ])
    }
}
