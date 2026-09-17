import Cocoa

// MARK: - Glass background panel

@MainActor
final class LiquidGlassPanel: NSPanel {
    override var canBecomeKey: Bool  { true }
    override var canBecomeMain: Bool { true }
}

// MARK: - Glass background view

@MainActor
final class LiquidGlassView: NSVisualEffectView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupGlass()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private func setupGlass() {
        material      = .menu
        blendingMode  = .behindWindow
        state         = .active
        wantsLayer    = true
        guard let layer else { return }
        layer.cornerRadius  = 14
        layer.cornerCurve   = .continuous
        layer.masksToBounds = true
        layer.borderWidth   = 0.5
        layer.borderColor   = NSColor(white: 1.0, alpha: 0.16).cgColor
    }
}

// MARK: - Settings window controller

@MainActor
final class SleepSettingsWindowController: NSWindowController, NSWindowDelegate {

    private let scheduleSection:     SleepScheduleSettingsSection
    private let loginItemSection:    SleepLoginItemSettingsSection
    private let permissionSection:   SleepPermissionSettingsSection
    private let loginSeparator      = SleepSettingsSectionLayout.separator()
    private let permissionSeparator = SleepSettingsSectionLayout.separator()
    private weak var anchorButton: NSButton?

    init(
        scheduleManager:   any SleepScheduleManaging,
        loginItemManager:  any LoginItemManaging,
        permissionManager: any SystemSleepPermissionManaging
    ) {
        let settingsWindow = Self.makeWindow()
        let errorPresenter = SleepSettingsErrorPresenter(window: settingsWindow)

        scheduleSection   = SleepScheduleSettingsSection(scheduleManager: scheduleManager)
        loginItemSection  = SleepLoginItemSettingsSection(
            loginItemManager: loginItemManager, errorPresenter: errorPresenter)
        permissionSection = SleepPermissionSettingsSection(
            permissionManager: permissionManager, errorPresenter: errorPresenter)

        super.init(window: settingsWindow)
        settingsWindow.delegate = self
        buildWindowContents()
        setupCallbacks()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    // MARK: Public

    func showSettings(anchoredTo button: NSButton) {
        anchorButton = button
        button.isHighlighted = true

        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()

        positionWindow(relativeTo: button)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        anchorButton?.isHighlighted = false
        anchorButton = nil
        window?.close()
    }

    // MARK: - Private factory

    private static func makeWindow() -> NSWindow {
        let panel = LiquidGlassPanel(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
            styleMask:   [.borderless, .nonactivatingPanel],
            backing:     .buffered,
            defer:       false
        )
        panel.isReleasedWhenClosed = false
        panel.backgroundColor     = .clear
        panel.isOpaque            = false
        panel.hasShadow           = true
        panel.level               = .popUpMenu          // above notifications
        panel.collectionBehavior  = [.transient, .ignoresCycle, .moveToActiveSpace]
        return panel
    }

    // MARK: - Layout

    private func buildWindowContents() {
        guard let window else { return }

        let glass = LiquidGlassView()
        window.contentView = glass

        let contentStack = NSStackView()
        contentStack.orientation  = .vertical
        contentStack.alignment    = .leading
        contentStack.spacing      = 12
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

        permissionSection.isHidden    = true
        permissionSeparator.isHidden  = true

        let hPad: CGFloat = 16
        let vPad: CGFloat = 14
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
            self.permissionSection.isHidden  = isReady
            self.permissionSeparator.isHidden = isReady
            self.resizeWindowToFit(animated: false)
        }
    }

    private func positionWindow(relativeTo button: NSButton) {
        guard let window, let buttonWindow = button.window else { return }

        window.contentView?.layoutSubtreeIfNeeded()
        let size   = window.contentView?.fittingSize ?? window.frame.size
        let width  = max(size.width, 300)
        let height = max(size.height, 60)
        window.setContentSize(NSSize(width: width, height: height))

        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        let buttonScreenFrame  = buttonWindow.convertToScreen(buttonRectInWindow)
        let screen             = buttonWindow.screen ?? NSScreen.main
        let screenFrame        = screen?.visibleFrame ?? buttonScreenFrame

        let preferredX = buttonScreenFrame.midX - (width / 2.0)
        let x = min(max(screenFrame.minX + 8, preferredX), screenFrame.maxX - width - 8)
        let y = buttonScreenFrame.minY

        window.setFrameTopLeftPoint(NSPoint(x: x, y: y))
        window.invalidateShadow()
    }

    // MARK: - Animation

    /// Smoothly expands / collapses the window when Daily Schedule is toggled.
    private func animateScheduleVisibility(to isEnabled: Bool) {
        guard let window, let glass = window.contentView else { return }

        let timeline   = scheduleSection.timelineView
        let oldHeight  = window.frame.height

        if isEnabled {
            // Reveal timeline: fade-in alpha while expanding frame downward
            timeline.alphaValue = 0.0
            timeline.isHidden   = false
            glass.layoutSubtreeIfNeeded()

            let targetSize   = glass.fittingSize
            let heightDiff   = targetSize.height - oldHeight
            var targetFrame  = window.frame
            targetFrame.origin.y    -= heightDiff
            targetFrame.size.height  = targetSize.height
            targetFrame.size.width   = max(targetSize.width, 300)

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration                = 0.22
                ctx.timingFunction          = CAMediaTimingFunction(name: .easeOut)
                ctx.allowsImplicitAnimation = true
                window.animator().setFrame(targetFrame, display: true)
                timeline.animator().alphaValue = 1.0
            } completionHandler: {
                DispatchQueue.main.async { window.invalidateShadow() }
            }
        } else {
            // Collapse: fade-out alpha while shrinking frame upward
            timeline.isHidden = true
            glass.layoutSubtreeIfNeeded()
            let targetSize  = glass.fittingSize
            timeline.isHidden = false

            let heightDiff   = targetSize.height - oldHeight
            var targetFrame  = window.frame
            targetFrame.origin.y    -= heightDiff
            targetFrame.size.height  = targetSize.height
            targetFrame.size.width   = max(targetSize.width, 300)

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration                = 0.18
                ctx.timingFunction          = CAMediaTimingFunction(name: .easeInEaseOut)
                ctx.allowsImplicitAnimation = true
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
        var frame      = window.frame
        let heightDiff = targetSize.height - frame.height
        frame.origin.y    -= heightDiff
        frame.size.height  = targetSize.height
        frame.size.width   = max(targetSize.width, 300)
        window.setFrame(frame, display: true, animate: animated)
        window.invalidateShadow()
    }
}
