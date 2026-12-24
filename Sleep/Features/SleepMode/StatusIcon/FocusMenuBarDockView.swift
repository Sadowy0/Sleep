import AppKit
import QuartzCore

/// Lets the user identify a Focus symbol when macOS exposes only a generic menu item.
@MainActor
final class FocusMenuBarGlyphMenu: NSObject {
    static let shared = FocusMenuBarGlyphMenu()

    func makeMenuItem(focusDatabaseAccessDenied: Bool = false) -> NSMenuItem {
        let title = NSLocalizedString("sleep.focusBadge.placement", value: "Focus icon when undetected", comment: "")
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        if focusDatabaseAccessDenied {
            let fdaTitle = NSLocalizedString("sleep.focusBadge.enableFullDiskAccess",
                value: "Enable automatic detection (Full Disk Access)…", comment: "")
            let fdaItem = NSMenuItem(title: fdaTitle, action: #selector(openFullDiskAccessSettings), keyEquivalent: "")
            fdaItem.target = self
            menu.addItem(fdaItem)
            menu.addItem(.separator())
        }
        let selected = UserDefaults.standard.string(forKey: FocusMenuBarGlyphPreference.key) ?? ""
        for glyph in [FocusMenuBarGlyph.unknown] + FocusMenuBarGlyph.allCases.filter({ $0 != .unknown }) {
            let key = glyph == .unknown ? "sleep.focusBadge.automatic" : "sleep.focusBadge.symbol.\(glyph.rawValue)"
            let name = glyph == .unknown ? "Automatic" : glyph.rawValue
            let option = NSMenuItem(title: NSLocalizedString(key, value: name, comment: ""),
                                    action: #selector(selectGlyph(_:)), keyEquivalent: "")
            option.target = self
            option.representedObject = glyph.rawValue
            option.state = selected == glyph.rawValue ? .on : .off
            if glyph != .unknown { option.image = FocusMenuBarGlyphPlacement.menuImage(for: glyph) }
            menu.addItem(option)
        }
        item.submenu = menu
        return item
    }

    @objc private func openFullDiskAccessSettings() {
        FocusMenuBarAnchorTracker.invalidateDatabaseCache()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func selectGlyph(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String else { return }
        UserDefaults.standard.set(value, forKey: FocusMenuBarGlyphPreference.key)
    }
}

/// Compact lightning bolt or clock indicator rendered inside the top-right
/// hollow of the system Focus crescent moon.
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

    static let animationFrameCount = FocusMenuBarBadgeArtwork.animationFrameCount
    private static let clockShowAnimationDuration: TimeInterval = 0.40
    private static let boltShowAnimationDuration: TimeInterval = 0.66
    private static let hideAnimationDuration: TimeInterval = 0.24
    static var badgeAnimationFrames: [NSImage] { FocusMenuBarBadgeArtwork.boltFrames }

    private(set) var badgeStyle: FocusMenuBarBadgeStyle = .bolt
    private var activeFrames: [NSImage] { FocusMenuBarBadgeArtwork.frames(for: badgeStyle) }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 4
        layer?.masksToBounds = true
        layer?.borderWidth = 0
        iconView.image = FocusMenuBarBadgeArtwork.boltFrames[0]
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

    private func invalidateTimer() {
        animationTimer?.invalidate()
        animationTimer = nil
    }

    private func applyFrame(_ index: Int) {
        let clamped = min(max(index, 0), Self.animationFrameCount - 1)
        currentFrameIndex = clamped
        iconView.image = activeFrames[clamped]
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

    static func makeBoltBadgeImage() -> NSImage {
        FocusMenuBarBadgeArtwork.boltFrames[animationFrameCount - 1]
    }

    static func makeBoltBadgeFrame(progress: CGFloat) -> NSImage {
        FocusMenuBarBadgeArtwork.makeBoltBadgeFrame(progress: progress)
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
            .transient,
            .ignoresCycle,
            .fullScreenAuxiliary
        ]
        panel.ignoresMouseEvents = false
        panel.contentView = contentView
        return panel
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
