import Cocoa

// MARK: - Glass background panel

@MainActor
final class LiquidGlassPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

// MARK: - Authentic Apple Liquid Glass view

@MainActor
final class LiquidGlassView: NSVisualEffectView {
    override var isFlipped: Bool { true }

    private let specularBorder = CAGradientLayer()
    private let borderMask = CAShapeLayer()
    private let sheenLayer = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupGlass()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private func setupGlass() {
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true

        guard let layer else { return }
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        layer.masksToBounds = true

        // 1. Subtle inner sheen: delicate specular light falloff at the top
        sheenLayer.colors = [
            NSColor(white: 1.0, alpha: 0.08).cgColor,
            NSColor(white: 1.0, alpha: 0.02).cgColor,
            NSColor.clear.cgColor
        ]
        sheenLayer.locations = [0.0, 0.30, 1.0]
        sheenLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        sheenLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        sheenLayer.cornerRadius = 16
        sheenLayer.cornerCurve = .continuous
        layer.insertSublayer(sheenLayer, at: 0)

        // 2. Specular rim highlight: bright illuminated top edge and corners
        specularBorder.colors = [
            NSColor(white: 1.0, alpha: 0.42).cgColor,
            NSColor(white: 1.0, alpha: 0.24).cgColor,
            NSColor(white: 1.0, alpha: 0.12).cgColor,
            NSColor(white: 1.0, alpha: 0.07).cgColor
        ]
        specularBorder.locations = [0.0, 0.12, 0.5, 1.0]
        specularBorder.startPoint = CGPoint(x: 0.5, y: 0.0)
        specularBorder.endPoint = CGPoint(x: 0.5, y: 1.0)

        borderMask.fillColor = nil
        borderMask.strokeColor = NSColor.white.cgColor
        borderMask.lineWidth = 1.0
        specularBorder.mask = borderMask

        layer.addSublayer(specularBorder)
    }

    override func layout() {
        super.layout()
        guard let layer else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        sheenLayer.frame = bounds
        specularBorder.frame = bounds

        let pathBounds = bounds.insetBy(dx: 0.5, dy: 0.5)
        borderMask.frame = bounds
        borderMask.path = CGPath(
            roundedRect: pathBounds,
            cornerWidth: 16,
            cornerHeight: 16,
            transform: nil
        )

        CATransaction.commit()
    }
}

// MARK: - Settings window controller

@MainActor
final class SleepSettingsWindowController: NSWindowController, NSWindowDelegate {

    private let scheduleSection: SleepScheduleSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection
    private let loginSeparator = SleepSettingsSectionLayout.separator()
    private let permissionSeparator = SleepSettingsSectionLayout.separator()
    private weak var anchorButton: NSButton?

    init(
        scheduleManager: any SleepScheduleManaging,
        loginItemManager: any LoginItemManaging,
        permissionManager: any SystemSleepPermissionManaging
    ) {
        let settingsWindow = Self.makeWindow()
        let errorPresenter = SleepSettingsErrorPresenter(window: settingsWindow)

        scheduleSection = SleepScheduleSettingsSection(scheduleManager: scheduleManager)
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
    required init?(coder: NSCoder) { nil }

    // MARK: - Public

    func showSettings(anchoredTo button: NSButton) {
        if window?.isVisible == true {
            window?.close()
            anchorButton?.highlight(false)
            anchorButton = nil
            return
        }

        anchorButton = button
        button.highlight(true)

        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()

        positionWindow(relativeTo: button)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        anchorButton?.highlight(false)
        anchorButton = nil
        window?.close()
    }

    // MARK: - Private factory

    private static func makeWindow() -> NSWindow {
        let panel = LiquidGlassPanel(
            contentRect: NSRect(x: 0, y: 0, width: 290, height: 120),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.transient, .ignoresCycle, .moveToActiveSpace]
        return panel
    }

    // MARK: - Layout

    private func buildWindowContents() {
        guard let window else { return }

        let glass = LiquidGlassView()
        window.contentView = glass

        let contentStack = NSStackView()
        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 13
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

        permissionSection.isHidden = true
        permissionSeparator.isHidden = true

        let hPad: CGFloat = 16
        let vPad: CGFloat = 14

        let bottomConstraint = contentStack.bottomAnchor.constraint(
            equalTo: glass.bottomAnchor, constant: -vPad)
        bottomConstraint.priority = .defaultHigh

        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: glass.leadingAnchor, constant: hPad),
            contentStack.trailingAnchor.constraint(equalTo: glass.trailingAnchor, constant: -hPad),
            contentStack.topAnchor.constraint(equalTo: glass.topAnchor, constant: vPad),
            bottomConstraint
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

    private func positionWindow(relativeTo button: NSButton) {
        guard let window, let buttonWindow = button.window else { return }

        window.contentView?.layoutSubtreeIfNeeded()
        let size = window.contentView?.fittingSize ?? window.frame.size
        let width = max(size.width, 290)
        let height = max(size.height, 60)
        window.setContentSize(NSSize(width: width, height: height))

        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        let buttonScreenFrame = buttonWindow.convertToScreen(buttonRectInWindow)
        let screen = buttonWindow.screen ?? NSScreen.main
        let screenFrame = screen?.visibleFrame ?? buttonScreenFrame

        // Position slightly shifted to the left so the status icon aligns naturally over the content
        let preferredX = buttonScreenFrame.minX - 24
        let x = min(max(screenFrame.minX + 8, preferredX), screenFrame.maxX - width - 8)
        let y = buttonScreenFrame.minY - 5

        window.setFrameTopLeftPoint(NSPoint(x: x, y: y))
        window.invalidateShadow()
    }

    // MARK: - Animation

    /// Smoothly expands or collapses the window and schedule timeline simultaneously.
    private func animateScheduleVisibility(to isEnabled: Bool) {
        guard let window, let glass = window.contentView else { return }

        let targetTimelineHeight: CGFloat = isEnabled ? SleepScheduleSettingsSection.timelineTotalHeight : 0.0
        let targetAlpha: CGFloat = isEnabled ? 1.0 : 0.0

        let oldHeight = window.frame.height

        // Calculate target window size by setting constraint, measuring, and resetting
        scheduleSection.timelineHeightConstraint.constant = targetTimelineHeight
        glass.layoutSubtreeIfNeeded()
        let targetSize = glass.fittingSize
        let targetHeight = max(targetSize.height, 60.0)
        let targetWidth = max(targetSize.width, 290.0)

        // Restore constraint so it animates from previous state
        let currentConstraint: CGFloat = isEnabled ? 0.0 : SleepScheduleSettingsSection.timelineTotalHeight
        scheduleSection.timelineHeightConstraint.constant = currentConstraint
        glass.layoutSubtreeIfNeeded()

        let heightDiff = targetHeight - oldHeight
        var targetFrame = window.frame
        targetFrame.origin.y -= heightDiff
        targetFrame.size.height = targetHeight
        targetFrame.size.width = targetWidth

        let duration: TimeInterval = isEnabled ? 0.28 : 0.24
        let timing = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = timing
            context.allowsImplicitAnimation = true

            scheduleSection.timelineHeightConstraint.animator().constant = targetTimelineHeight
            scheduleSection.timelineView.animator().alphaValue = targetAlpha
            window.animator().setFrame(targetFrame, display: true)
        } completionHandler: { [weak window] in
            DispatchQueue.main.async {
                window?.invalidateShadow()
            }
        }
    }

    private func resizeWindowToFit(animated: Bool) {
        guard let window, let glass = window.contentView else { return }
        glass.layoutSubtreeIfNeeded()
        let targetSize = glass.fittingSize
        var frame = window.frame
        let heightDiff = targetSize.height - frame.height
        frame.origin.y -= heightDiff
        frame.size.height = targetSize.height
        frame.size.width = max(targetSize.width, 290)
        window.setFrame(frame, display: true, animate: animated)
        window.invalidateShadow()
    }
}
