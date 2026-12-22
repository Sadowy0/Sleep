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

    private static let cachedBadgeImage: NSImage = makeSunBadgeImage()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 4
        layer?.masksToBounds = true
        layer?.borderWidth = 0
        iconView.image = Self.cachedBadgeImage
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

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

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
        let size = FocusMenuBarDockLayout.badgePanelSize
        let image = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let discRadius: CGFloat = 2.1
            let rayInner: CGFloat = 3.05
            let rayOuter: CGFloat = 4.3
            NSColor.black.setFill()
            NSBezierPath(
                ovalIn: NSRect(
                    x: center.x - discRadius,
                    y: center.y - discRadius,
                    width: discRadius * 2,
                    height: discRadius * 2
                )
            ).fill()
            NSColor.black.setStroke()
            for index in 0..<8 {
                let angle = CGFloat(index) * (.pi / 4.0) - (.pi / 2.0)
                let path = NSBezierPath()
                path.lineWidth = 0.92
                path.lineCapStyle = .round
                path.move(to: NSPoint(
                    x: center.x + cos(angle) * rayInner,
                    y: center.y + sin(angle) * rayInner
                ))
                path.line(to: NSPoint(
                    x: center.x + cos(angle) * rayOuter,
                    y: center.y + sin(angle) * rayOuter
                ))
                path.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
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
