import Cocoa

@MainActor
final class LiquidGlassPanel: NSPanel {
    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        true
    }
}

@MainActor
final class LiquidGlassView: NSVisualEffectView {
    private let sheenLayer = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupGlass()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    private func setupGlass() {
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true

        guard let layer else { return }
        layer.cornerRadius = 16
        layer.masksToBounds = true
        layer.borderWidth = 1.0
        layer.borderColor = NSColor(white: 1.0, alpha: 0.22).cgColor

        sheenLayer.colors = [
            NSColor(white: 1.0, alpha: 0.09).cgColor,
            NSColor(white: 1.0, alpha: 0.02).cgColor,
            NSColor.clear.cgColor
        ]
        sheenLayer.locations = [0.0, 0.35, 1.0]
        sheenLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        sheenLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        sheenLayer.cornerRadius = 16
        layer.insertSublayer(sheenLayer, at: 0)
    }

    override func layout() {
        super.layout()
        sheenLayer.frame = bounds
    }
}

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

    /// Opens the settings window positioned directly where the menu opened under the status item.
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

            // Align window with the left of the status icon, matching NSMenu position
            let preferredX = buttonScreenFrame.minX
            let x = min(max(screenFrame.minX + 8, preferredX), screenFrame.maxX - width - 8)
            let y = buttonScreenFrame.minY - 4

            window.setFrameTopLeftPoint(NSPoint(x: x, y: y))
            window.invalidateShadow()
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
        let window = LiquidGlassPanel(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 180),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.level = .popUpMenu
        window.collectionBehavior = [.transient, .ignoresCycle, .moveToActiveSpace]
        return window
    }

    private func buildWindowContents() {
        guard let window else { return }

        let glass = LiquidGlassView()
        window.contentView = glass

        let contentStack = NSStackView()
        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 14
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

        let hPad: CGFloat = 16
        let vPad: CGFloat = 16
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: glass.leadingAnchor, constant: hPad),
            contentStack.trailingAnchor.constraint(equalTo: glass.trailingAnchor, constant: -hPad),
            contentStack.topAnchor.constraint(equalTo: glass.topAnchor, constant: vPad),
            contentStack.bottomAnchor.constraint(equalTo: glass.bottomAnchor, constant: -vPad)
        ])

        glass.layoutSubtreeIfNeeded()
        window.setContentSize(glass.fittingSize)
        window.invalidateShadow()
    }

    private func setupCallbacks() {
        scheduleSection.onRequestAnimatedToggle = { [weak self] isEnabled in
            self?.animateScheduleVisibility(to: isEnabled)
        }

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

    private func animateScheduleVisibility(to isEnabled: Bool) {
        guard let window, let glass = window.contentView else { return }

        let timeline = scheduleSection.timelineView
        let oldHeight = window.frame.height

        if isEnabled {
            // Expand: unhide with alpha 0, compute target, then smoothly animate frame & alpha together
            timeline.alphaValue = 0.0
            timeline.isHidden = false
            glass.layoutSubtreeIfNeeded()

            let targetSize = glass.fittingSize
            let heightDiff = targetSize.height - oldHeight
            var targetFrame = window.frame
            targetFrame.origin.y -= heightDiff
            targetFrame.size.height = targetSize.height
            targetFrame.size.width = max(targetSize.width, 280)

            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                context.allowsImplicitAnimation = true
                window.animator().setFrame(targetFrame, display: true)
                timeline.animator().alphaValue = 1.0
            } completionHandler: {
                DispatchQueue.main.async {
                    window.invalidateShadow()
                }
            }
        } else {
            // Collapse: compute target when hidden, keep visible for fade-out, then animate frame & alpha together
            timeline.isHidden = true
            glass.layoutSubtreeIfNeeded()
            let targetSize = glass.fittingSize
            timeline.isHidden = false

            let heightDiff = targetSize.height - oldHeight
            var targetFrame = window.frame
            targetFrame.origin.y -= heightDiff
            targetFrame.size.height = targetSize.height
            targetFrame.size.width = max(targetSize.width, 280)

            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                context.allowsImplicitAnimation = true
                window.animator().setFrame(targetFrame, display: true)
                timeline.animator().alphaValue = 0.0
            } completionHandler: {
                DispatchQueue.main.async {
                    timeline.isHidden = true
                    window.invalidateShadow()
                }
            }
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
        window.invalidateShadow()
    }
}
