import AppKit
import QuartzCore

/// Tiny sun indicator rendered inside the top-right hollow of the system Focus
/// crescent moon when system sleep is disabled (`.preventSystemSleep`).
@MainActor
final class FocusMenuBarBadgeView: NSView {
    enum ClickPresentation {
        case settings
        case context
    }

    var onClick: (@MainActor (ClickPresentation) -> Void)?
    var onScroll: (@MainActor (NSEvent) -> Void)?

    var isMenuHighlighted = false {
        didSet {
            if oldValue != isMenuHighlighted {
                updateChrome()
            }
        }
    }

    private let iconView = NSImageView(frame: .zero)
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isDarkAppearance = true
    private var currentFrameIndex = 0
    private var animationGeneration = 0
    nonisolated(unsafe) private var animationTimer: Timer?

    static let animationFrameCount = 25
    private static let showAnimationDuration: TimeInterval = 0.40
    private static let hideAnimationDuration: TimeInterval = 0.22
    static let badgeAnimationFrames: [NSImage] = (0..<animationFrameCount).map { index in
        let progress = CGFloat(index) / CGFloat(animationFrameCount - 1)
        return makeSunBadgeFrame(progress: progress)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 4
        layer?.masksToBounds = true
        layer?.borderWidth = 0
        iconView.image = Self.badgeAnimationFrames[0]
        iconView.imageScaling = .scaleProportionallyDown
        iconView.imageAlignment = .alignCenter
        iconView.isEditable = false
        iconView.focusRingType = .none
        addSubview(iconView)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Sleep")
        toolTip = SleepModeStrings.tooltipSleepOff
        updateChrome()
    }

    deinit {
        animationTimer?.invalidate()
    }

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
        startFrameAnimation(
            from: startIndex,
            to: lastIndex,
            duration: max(Self.showAnimationDuration * fraction, 1.0 / 60.0),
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

    private func invalidateTimer() {
        animationTimer?.invalidate()
        animationTimer = nil
    }

    private func applyFrame(_ index: Int) {
        let clamped = min(max(index, 0), Self.animationFrameCount - 1)
        currentFrameIndex = clamped
        iconView.image = Self.badgeAnimationFrames[clamped]
    }

    override func layout() {
        super.layout()
        iconView.frame = bounds
    }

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

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateChrome()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateChrome()
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            onClick?(.context)
        } else {
            onClick?(.settings)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onClick?(.context)
    }

    override func scrollWheel(with event: NSEvent) {
        onScroll?(event)
    }

    private func updateChrome() {
        let active = isHovered || isMenuHighlighted
        iconView.contentTintColor = isDarkAppearance
            ? NSColor.white.withAlphaComponent(active ? 1.0 : 0.92)
            : NSColor.black.withAlphaComponent(active ? 0.96 : 0.84)

        let backgroundColor: NSColor
        if isMenuHighlighted {
            backgroundColor = isDarkAppearance
                ? NSColor.white.withAlphaComponent(0.20)
                : NSColor.black.withAlphaComponent(0.12)
        } else {
            backgroundColor = .clear
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = backgroundColor.cgColor
        CATransaction.commit()
    }

    static func makeSunBadgeImage() -> NSImage {
        badgeAnimationFrames[animationFrameCount - 1]
    }

    static func makeSunBadgeFrame(progress: CGFloat) -> NSImage {
        let size = FocusMenuBarDockLayout.badgePanelSize
        let image = NSImage(size: size, flipped: true) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let discRadius: CGFloat = 1.6
            let rayInner: CGFloat = 2.4
            let rayOuter: CGFloat = 3.3
            let discProgress = smoothPhase(progress, from: 0.0, to: 0.42)
            if discProgress > 0.01 {
                let radius = discRadius * discProgress
                NSColor.black.setFill()
                NSBezierPath(
                    ovalIn: NSRect(
                        x: center.x - radius,
                        y: center.y - radius,
                        width: radius * 2,
                        height: radius * 2
                    )
                ).fill()
            }
            NSColor.black.setStroke()
            for index in 0..<8 {
                let start = 0.24 + CGFloat(index) * 0.08
                let rayProgress = smoothPhase(progress, from: start, to: min(start + 0.20, 1.0))
                guard rayProgress > 0.01 else { continue }
                let angle = CGFloat(index) * (.pi / 4.0) - (.pi / 2.0)
                let outer = rayInner + (rayOuter - rayInner) * rayProgress
                let path = NSBezierPath()
                path.lineWidth = 0.78 * (0.45 + 0.55 * rayProgress)
                path.lineCapStyle = .round
                path.move(to: NSPoint(
                    x: center.x + cos(angle) * rayInner,
                    y: center.y + sin(angle) * rayInner
                ))
                path.line(to: NSPoint(
                    x: center.x + cos(angle) * outer,
                    y: center.y + sin(angle) * outer
                ))
                path.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func smoothPhase(_ progress: CGFloat, from start: CGFloat, to end: CGFloat) -> CGFloat {
        guard progress > start else { return 0 }
        guard progress < end else { return 1 }
        let t = (progress - start) / (end - start)
        return t * t * (3 - 2 * t)
    }
}

final class FocusMenuBarDockPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    @MainActor
    static func make(contentView: FocusMenuBarBadgeView) -> FocusMenuBarDockPanel {
        let panel = FocusMenuBarDockPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.canHide = false
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary
        ]
        panel.ignoresMouseEvents = false
        panel.contentView = contentView
        return panel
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
