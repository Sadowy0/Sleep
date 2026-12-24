import AppKit
import QuartzCore

/// Compact lightning bolt or clock indicator rendered on the system Focus icon
/// or as a static solid green lightning bolt over the system Battery icon.
@MainActor
final class FocusMenuBarBadgeView: NSView {
    enum ClickPresentation {
        case settings
        case context
    }

    var onClick: (@MainActor (ClickPresentation) -> Void)?
    var onScroll: (@MainActor (NSEvent) -> Void)?
    var isMenuHighlighted = false { didSet { if oldValue != isMenuHighlighted { updateChrome() } } }

    private let iconView = NSImageView(frame: .zero)
    private let batteryBoltOutlineLayer = CAShapeLayer()
    private let batteryBoltLayer = CAShapeLayer()
    private var batteryLocalCenter = CGPoint(x: 7, y: 7)
    private var batteryBoltSize = FocusMenuBarDockLayout.batteryChargingBoltSize
    private var batteryStrokeWidth = FocusMenuBarDockLayout.batteryBoltStrokeWidth
    private var batteryOutlineExtraWidth = FocusMenuBarDockLayout.batteryBoltOutlineExtraWidth
    private var batteryUsesLargeShape = false
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isDarkAppearance = true
    private var currentFrameIndex = 0
    private var animationGeneration = 0
    nonisolated(unsafe) private var animationTimer: Timer?

    static let animationFrameCount = FocusMenuBarBadgeArtwork.animationFrameCount
    static let batteryPulseAnimationKey = "batteryBoltPulse"
    static let batteryBoltColor = SleepMenuBarBadgeColor.green.color
    private static let clockShowAnimationDuration: TimeInterval = 0.40
    private static let boltShowAnimationDuration: TimeInterval = 0.66
    private static let hideAnimationDuration: TimeInterval = 0.24
    static var badgeAnimationFrames: [NSImage] { FocusMenuBarBadgeArtwork.boltFrames }

    private(set) var badgeStyle: FocusMenuBarBadgeStyle = .bolt
    private(set) var placement: SleepMenuBarBadgePlacement = .focus
    private(set) var indicatorColor: SleepMenuBarBadgeColor = .green
    private(set) var isHitTargetOnly = false
    private var activeFrames: [NSImage] { FocusMenuBarBadgeArtwork.frames(for: badgeStyle) }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true; layer?.cornerRadius = 4; layer?.masksToBounds = true; layer?.borderWidth = 0
        iconView.wantsLayer = true; iconView.image = FocusMenuBarBadgeArtwork.boltFrames[0]
        iconView.imageScaling = .scaleProportionallyDown; iconView.imageAlignment = .alignCenter
        iconView.isEditable = false; iconView.focusRingType = .none; addSubview(iconView)
        batteryBoltOutlineLayer.fillColor = NSColor.black.cgColor
        batteryBoltOutlineLayer.strokeColor = NSColor.black.cgColor
        batteryBoltOutlineLayer.lineJoin = .round
        batteryBoltOutlineLayer.lineWidth = FocusMenuBarDockLayout.batteryBoltStrokeWidth + FocusMenuBarDockLayout.batteryBoltOutlineExtraWidth
        batteryBoltOutlineLayer.isHidden = true
        batteryBoltOutlineLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
        batteryBoltOutlineLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer?.addSublayer(batteryBoltOutlineLayer)
        batteryBoltLayer.fillColor = Self.batteryBoltColor.cgColor
        batteryBoltLayer.strokeColor = Self.batteryBoltColor.cgColor
        batteryBoltLayer.lineJoin = .round
        batteryBoltLayer.lineWidth = FocusMenuBarDockLayout.batteryBoltStrokeWidth
        batteryBoltLayer.isHidden = true
        batteryBoltLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
        batteryBoltLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer?.addSublayer(batteryBoltLayer)
        updateBatteryBoltGeometry()
        setAccessibilityRole(.button); setAccessibilityLabel("Sleep")
        toolTip = SleepModeStrings.tooltipSleepOff; updateChrome()
    }

    func setIndicatorColor(_ newColor: SleepMenuBarBadgeColor) {
        guard indicatorColor != newColor else { return }
        indicatorColor = newColor
        CATransaction.begin(); CATransaction.setDisableActions(true)
        batteryBoltLayer.fillColor = newColor.color.cgColor
        batteryBoltLayer.strokeColor = newColor.color.cgColor
        CATransaction.commit()
        updateChrome()
    }

    func setHitTargetOnly(_ hitOnly: Bool) {
        isHitTargetOnly = hitOnly
        if hitOnly {
            animationGeneration += 1; invalidateTimer(); stopBatteryPulse()
            iconView.isHidden = true; batteryBoltOutlineLayer.isHidden = true; batteryBoltLayer.isHidden = true
        } else {
            let isBat = placement == .battery
            iconView.isHidden = isBat; batteryBoltOutlineLayer.isHidden = !isBat; batteryBoltLayer.isHidden = !isBat
        }
        updateChrome()
    }

    func setPlacement(_ newPlacement: SleepMenuBarBadgePlacement) {
        guard placement != newPlacement else { return }
        placement = newPlacement
        if placement == .battery {
            animationGeneration += 1; invalidateTimer()
            iconView.isHidden = true; batteryBoltOutlineLayer.isHidden = isHitTargetOnly; batteryBoltLayer.isHidden = isHitTargetOnly; layer?.masksToBounds = false
            updateBatteryBoltGeometry()
        } else {
            stopBatteryPulse(); batteryBoltOutlineLayer.isHidden = true; batteryBoltLayer.isHidden = true; iconView.isHidden = isHitTargetOnly
            layer?.masksToBounds = true; applyFrame(currentFrameIndex)
        }
        updateChrome()
    }

    func configureBatteryBolt(
        localCenter: CGPoint,
        size: CGSize,
        strokeWidth: CGFloat = FocusMenuBarDockLayout.batteryBoltStrokeWidth,
        outlineExtraWidth: CGFloat = FocusMenuBarDockLayout.batteryBoltOutlineExtraWidth,
        usesLargeShape: Bool = false
    ) {
        batteryLocalCenter = localCenter; batteryBoltSize = size
        batteryStrokeWidth = strokeWidth; batteryOutlineExtraWidth = outlineExtraWidth
        batteryUsesLargeShape = usesLargeShape
        updateBatteryBoltGeometry()
    }

    private func updateBatteryBoltGeometry() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        let boltBounds = CGRect(origin: .zero, size: batteryBoltSize)
        let path = Self.makeBatteryBoltCGPath(in: batteryBoltSize, large: batteryUsesLargeShape)
        batteryBoltOutlineLayer.lineWidth = batteryStrokeWidth + batteryOutlineExtraWidth
        batteryBoltLayer.lineWidth = batteryStrokeWidth
        for boltLayer in [batteryBoltOutlineLayer, batteryBoltLayer] {
            boltLayer.contentsScale = scale; boltLayer.bounds = boltBounds
            boltLayer.position = batteryLocalCenter; boltLayer.path = path
        }
        CATransaction.commit()
    }

    func startBatteryPulse() {
        guard placement == .battery, !isHitTargetOnly else { return }
        animationGeneration += 1; invalidateTimer()
        iconView.isHidden = true; batteryBoltOutlineLayer.isHidden = false; batteryBoltLayer.isHidden = false
        updateBatteryBoltGeometry(); updateChrome()
        stopBatteryPulse()
    }

    func stopBatteryPulse() {
        batteryBoltLayer.removeAnimation(forKey: Self.batteryPulseAnimationKey)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        batteryBoltLayer.opacity = 1.0; batteryBoltLayer.transform = CATransform3DIdentity; CATransaction.commit()
    }

    func hasActiveBatteryPulse() -> Bool { batteryBoltLayer.animation(forKey: Self.batteryPulseAnimationKey) != nil }

    func setStyle(_ newStyle: FocusMenuBarBadgeStyle, policy: SleepPolicy? = .preventSystemSleep, animated: Bool) {
        let baseTooltip = policy == .allowSystemSleep ? SleepModeStrings.tooltipSleepOn : SleepModeStrings.tooltipSleepOff
        toolTip = (newStyle == .clock) ? "\(baseTooltip) (\(SleepSettingsStrings.scheduleTitle))" : baseTooltip
        guard newStyle != badgeStyle else { return }
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, currentFrameIndex > 0 else {
            badgeStyle = newStyle
            applyFrame(currentFrameIndex)
            return
        }
        animateOut { [weak self] in
            guard let self else { return }
            self.badgeStyle = newStyle
            self.applyFrame(0)
            self.animateIn()
        }
    }

    deinit { animationTimer?.invalidate() }
    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func animateIn() {
        let lastIndex = Self.animationFrameCount - 1
        animationGeneration += 1
        let generation = animationGeneration
        invalidateTimer()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            applyFrame(lastIndex)
            return
        }
        guard currentFrameIndex < lastIndex else {
            applyFrame(lastIndex)
            return
        }
        let startIndex = currentFrameIndex
        let fraction = Double(lastIndex - startIndex) / Double(lastIndex)
        let fullDuration = badgeStyle == .bolt ? Self.boltShowAnimationDuration : Self.clockShowAnimationDuration
        startFrameAnimation(
            from: startIndex,
            to: lastIndex,
            duration: max(fullDuration * fraction, 1.0 / 60.0),
            generation: generation,
            completion: nil
        )
    }

    func animateOut(completion: @escaping @MainActor () -> Void) {
        animationGeneration += 1
        let generation = animationGeneration
        invalidateTimer()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || currentFrameIndex == 0 {
            applyFrame(0)
            completion()
            return
        }
        let startIndex = currentFrameIndex
        let lastIndex = Self.animationFrameCount - 1
        let fraction = Double(startIndex) / Double(lastIndex)
        startFrameAnimation(
            from: startIndex,
            to: 0,
            duration: max(Self.hideAnimationDuration * fraction, 1.0 / 60.0),
            generation: generation,
            completion: completion
        )
    }

    func stopAnimation(resetToFull: Bool) {
        animationGeneration += 1
        invalidateTimer()
        applyFrame(resetToFull ? Self.animationFrameCount - 1 : 0)
    }

    private func startFrameAnimation(
        from startIndex: Int,
        to targetIndex: Int,
        duration: TimeInterval,
        generation: Int,
        completion: (@MainActor () -> Void)?
    ) {
        let startTime = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.animationGeneration == generation else { return }
                let raw = min(max((CACurrentMediaTime() - startTime) / duration, 0), 1)
                let frame = startIndex + Int((Double(targetIndex - startIndex) * raw).rounded())
                self.applyFrame(frame)
                if raw >= 1 {
                    self.invalidateTimer()
                    self.applyFrame(targetIndex)
                    completion?()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        animationTimer = timer
    }

    private func invalidateTimer() { animationTimer?.invalidate(); animationTimer = nil }
    private func applyFrame(_ index: Int) {
        let clamped = min(max(index, 0), Self.animationFrameCount - 1)
        currentFrameIndex = clamped; iconView.image = activeFrames[clamped]
    }
    override func layout() { super.layout(); iconView.frame = bounds; if placement == .battery { updateBatteryBoltGeometry() } }

    func applyMenuBarAppearance(
        _ appearance: NSAppearance? = FocusMenuBarDockPanel.currentMenuBarAppearance()
    ) {
        self.appearance = appearance
        iconView.appearance = appearance
        isDarkAppearance = appearance?.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        updateChrome()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaRef { removeTrackingArea(trackingAreaRef) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { isHovered = true; updateChrome() }
    override func mouseExited(with event: NSEvent) { isHovered = false; updateChrome() }
    override func mouseDown(with event: NSEvent) { onClick?(event.modifierFlags.contains(.control) ? .context : .settings) }
    override func rightMouseDown(with event: NSEvent) { onClick?(.context) }
    override func scrollWheel(with event: NSEvent) { onScroll?(event) }

    private func updateChrome() {
        let active = isHovered || isMenuHighlighted
        iconView.contentTintColor = placement == .battery ? nil : indicatorColor.focusTint(isDarkAppearance: isDarkAppearance, active: active)
        let backgroundColor: NSColor = isHitTargetOnly
            ? NSColor(white: 0.0, alpha: 0.005)
            : (placement != .battery && isMenuHighlighted)
                ? (isDarkAppearance ? NSColor.white.withAlphaComponent(0.20) : NSColor.black.withAlphaComponent(0.12))
                : .clear
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer?.backgroundColor = backgroundColor.cgColor; CATransaction.commit()
    }

    static func makeBoltBadgeImage() -> NSImage { FocusMenuBarBadgeArtwork.boltFrames[animationFrameCount - 1] }
    static func makeBoltBadgeFrame(progress: CGFloat) -> NSImage { FocusMenuBarBadgeArtwork.makeBoltBadgeFrame(progress: progress) }

    /// Exact rounded vector silhouette fitted to macOS 27's battery charging cutout
    /// (compact right-side cutout when percentage is shown; large centered bolt when hidden).
    static func makeBatteryBoltCGPath(in size: CGSize, large: Bool = false) -> CGPath {
        // Non-flipped layer space (origin bottom-left): y increases upward.
        let pts: [(CGFloat, CGFloat)] = large ? [
            (0.7091, 1.0000), (0.0000, 0.4690), (0.4242, 0.4264),
            (0.2848, 0.0000), (1.0000, 0.5349), (0.5576, 0.5620)
        ] : [
            (0.7146, 1.0000), (0.0000, 0.4702), (0.5452, 0.4702),
            (0.2494, 0.0000), (1.0000, 0.5793), (0.4640, 0.5693)
        ]
        let path = CGMutablePath()
        path.move(to: CGPoint(x: pts[0].0 * size.width, y: pts[0].1 * size.height))
        for point in pts.dropFirst() { path.addLine(to: CGPoint(x: point.0 * size.width, y: point.1 * size.height)) }
        path.closeSubpath(); return path
    }

    static func makeBatteryBoltImage() -> NSImage {
        let size = FocusMenuBarDockLayout.batteryBadgePanelSize
        let boltSize = FocusMenuBarDockLayout.batteryChargingBoltSize
        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return true }
            ctx.translateBy(x: (rect.width - boltSize.width) / 2, y: (rect.height - boltSize.height) / 2)
            let path = makeBatteryBoltCGPath(in: boltSize)
            ctx.setLineJoin(.round)
            ctx.setFillColor(NSColor.black.cgColor); ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setLineWidth(FocusMenuBarDockLayout.batteryBoltStrokeWidth + FocusMenuBarDockLayout.batteryBoltOutlineExtraWidth)
            ctx.addPath(path); ctx.drawPath(using: .fillStroke)
            ctx.setFillColor(batteryBoltColor.cgColor); ctx.setStrokeColor(batteryBoltColor.cgColor)
            ctx.setLineWidth(FocusMenuBarDockLayout.batteryBoltStrokeWidth)
            ctx.addPath(path); ctx.drawPath(using: .fillStroke); return true
        }
        image.isTemplate = false; return image
    }
}

final class FocusMenuBarDockPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    @MainActor
    static func make(contentView: FocusMenuBarBadgeView) -> FocusMenuBarDockPanel {
        let panel = FocusMenuBarDockPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.isReleasedWhenClosed = false; panel.canHide = false
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        panel.hidesOnDeactivate = false; panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = false; panel.contentView = contentView; return panel
    }

    @MainActor
    static func recreateIfStuck(_ existing: FocusMenuBarDockPanel, offSpaceSince: inout Date?, lastRecreateAt: inout Date) -> FocusMenuBarDockPanel? {
        let now = Date()
        if let since = offSpaceSince, now.timeIntervalSince(since) >= 0.45, now.timeIntervalSince(lastRecreateAt) >= 1.5 {
            lastRecreateAt = now; offSpaceSince = nil
            existing.orderOut(nil); existing.close()
            return nil
        }
        if offSpaceSince == nil { offSpaceSince = now }
        return existing
    }

    static func currentMenuBarAppearance() -> NSAppearance? {
        let style = CFPreferencesCopyAppValue(
            "AppleInterfaceStyle" as CFString,
            kCFPreferencesAnyApplication
        ) as? String
        return NSAppearance(named: style == "Dark" ? .darkAqua : .aqua)
    }

    static func screenContaining(axRect: CGRect) -> (screen: NSScreen, slot: CGRect)? {
        let primaryHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? NSScreen.main?.frame.height ?? 0
        guard primaryHeight > 0 else { return nil }
        let slot = FocusMenuBarDockLayout.appKitRect(
            fromAXRect: axRect,
            primaryScreenHeight: primaryHeight
        )
        let center = CGPoint(x: slot.midX, y: slot.midY)
        // Never fall back to NSScreen.main: an off-screen Focus slot must stay
        // hidden instead of clamping the badge to the visible menu-bar edge.
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) else {
            return nil
        }
        return (screen, slot)
    }
}
