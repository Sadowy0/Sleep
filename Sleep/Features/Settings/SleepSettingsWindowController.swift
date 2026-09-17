import Cocoa

@MainActor
final class SleepSettingsWindowController: NSWindowController, NSWindowDelegate {
    private let scheduleSection: SleepScheduleSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection
    private let loginSeparator = SleepSettingsSectionLayout.separator()
    private let permissionSeparator = SleepSettingsSectionLayout.separator()

    init(
        scheduleManager: any SleepScheduleManaging,
        loginItemManager: any LoginItemManaging,
        permissionManager: any SystemSleepPermissionManaging
    ) {
        let settingsWindow = Self.makeWindow()
        let errorPresenter = SleepSettingsErrorPresenter(window: settingsWindow)

        scheduleSection = SleepScheduleSettingsSection(
            scheduleManager: scheduleManager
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
        setupCallbacks()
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

        if let window, let glass = window.contentView, let buttonWindow = button.window {
            glass.layoutSubtreeIfNeeded()
            let fitting = glass.fittingSize
            let width = max(fitting.width, 280)
            let height = max(fitting.height, 60)
            window.setContentSize(NSSize(width: width, height: height))

            let buttonScreenFrame = buttonWindow.convertToScreen(button.frame)
            let screen = buttonWindow.screen ?? NSScreen.main
            let screenFrame = screen?.visibleFrame ?? buttonScreenFrame
            let rawX = buttonScreenFrame.maxX - width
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
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 180),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        return window
    }

    private func buildWindowContents() {
        guard let window else { return }

        let glass = NSVisualEffectView()
        glass.material = .popover
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 12
        glass.layer?.masksToBounds = true
        window.contentView = glass

        let contentStack = NSStackView()
        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 16
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        glass.addSubview(contentStack)

        contentStack.addArrangedSubview(scheduleSection)
        scheduleSection.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        contentStack.addArrangedSubview(loginSeparator)
        loginSeparator.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        contentStack.addArrangedSubview(loginItemSection)
        loginItemSection.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        contentStack.addArrangedSubview(permissionSeparator)
        permissionSeparator.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        contentStack.addArrangedSubview(permissionSection)
        permissionSection.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        // Permission starts hidden if ready
        permissionSection.isHidden = true
        permissionSeparator.isHidden = true

        let hPad: CGFloat = 18
        let vPad: CGFloat = 18
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: glass.leadingAnchor, constant: hPad),
            contentStack.trailingAnchor.constraint(equalTo: glass.trailingAnchor, constant: -hPad),
            contentStack.topAnchor.constraint(equalTo: glass.topAnchor, constant: vPad),
            contentStack.bottomAnchor.constraint(equalTo: glass.bottomAnchor, constant: -vPad)
        ])

        glass.layoutSubtreeIfNeeded()
        window.setContentSize(glass.fittingSize)
    }

    private func setupCallbacks() {
        scheduleSection.onLayoutChange = { [weak self] in
            self?.resizeWindowToFit(animated: true)
        }

        permissionSection.onStatusChange = { [weak self] status in
            guard let self else { return }
            let isReady = (status == .ready)
            self.permissionSection.isHidden = isReady
            self.permissionSeparator.isHidden = isReady
            self.resizeWindowToFit(animated: false)
        }
    }

    private func resizeWindowToFit(animated: Bool) {
        guard let window, let glass = window.contentView else { return }
        glass.layoutSubtreeIfNeeded()
        let targetSize = glass.fittingSize
        var frame = window.frame
        let oldHeight = frame.height
        let heightDiff = targetSize.height - oldHeight
        frame.origin.y -= heightDiff
        frame.size.height = targetSize.height
        frame.size.width = max(targetSize.width, 280)
        window.setFrame(frame, display: true, animate: animated)
    }
}
