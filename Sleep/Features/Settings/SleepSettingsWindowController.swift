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
            let buttonScreenFrame = buttonWindow.convertToScreen(button.frame)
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

    // MARK: - NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        window?.close()
    }

    // MARK: - Private

    private static func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 270, height: 200),
            // No .closable / .miniaturizable → no traffic-light buttons
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        // Transparent backing so NSVisualEffectView shows through
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        return window
    }

    private func buildWindowContents() {
        guard let window else { return }

        // Liquid-glass background: blurred, frosted material
        let glass = NSVisualEffectView()
        glass.material = .popover          // frosted translucent glass
        glass.blendingMode = .behindWindow // blurs whatever is behind the window
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 12
        glass.layer?.masksToBounds = true
        window.contentView = glass

        let contentStack = NSStackView()
        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 20
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        glass.addSubview(contentStack)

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

        let hPad: CGFloat = 20
        let vPad: CGFloat = 20
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: glass.leadingAnchor, constant: hPad),
            contentStack.trailingAnchor.constraint(equalTo: glass.trailingAnchor, constant: -hPad),
            contentStack.topAnchor.constraint(equalTo: glass.topAnchor, constant: vPad),
            contentStack.bottomAnchor.constraint(equalTo: glass.bottomAnchor, constant: -vPad)
        ])

        // Size window precisely to content
        glass.layoutSubtreeIfNeeded()
        window.setContentSize(glass.fittingSize)
    }
}
