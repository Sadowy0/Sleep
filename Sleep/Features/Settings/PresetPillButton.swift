import Cocoa

@MainActor
final class PresetPillButton: NSControl {
    private var isHovered = false
    private var isPressed = false
    private var trackingArea: NSTrackingArea?

    var title: String {
        didSet {
            needsDisplay = true
            setAccessibilityTitle(title)
        }
    }

    init(title: String, target: AnyObject?, action: Selector) {
        self.title = title
        super.init(frame: .zero)
        self.target = target
        self.action = action
        wantsLayer = true
        setAccessibilityRole(.button)
        setAccessibilityTitle(title)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        self.trackingArea = area
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isPressed = true
        needsDisplay = true
        window?.trackEvents(
            matching: [.leftMouseUp, .leftMouseDragged],
            timeout: NSEvent.foreverDuration,
            mode: .eventTracking
        ) { [weak self] event, stop in
            guard let self, let event else { return }
            let location = self.convert(event.locationInWindow, from: nil)
            let inside = self.bounds.contains(location)
            if event.type == .leftMouseDragged {
                if self.isPressed != inside {
                    self.isPressed = inside
                    self.needsDisplay = true
                }
            } else if event.type == .leftMouseUp {
                self.isPressed = false
                self.needsDisplay = true
                stop.pointee = true
                if inside {
                    self.performAction()
                }
            }
        }
    }

    override func keyDown(with event: NSEvent) {
        guard isEnabled else {
            super.keyDown(with: event)
            return
        }
        if event.keyCode == 49 /* Space */ || event.keyCode == 36 /* Return */ {
            performAction()
        } else {
            super.keyDown(with: event)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        performAction()
        return true
    }

    private func performAction() {
        if let action {
            NSApp.sendAction(action, to: target, from: self)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let baseColor = isDark ? NSColor.white : NSColor.labelColor
        let textColor: NSColor
        if isPressed {
            textColor = baseColor.withAlphaComponent(0.6)
        } else if isHovered {
            textColor = isDark ? NSColor(white: 0.85, alpha: 1.0) : baseColor.withAlphaComponent(0.8)
        } else {
            textColor = baseColor
        }

        let pStyle = NSMutableParagraphStyle()
        pStyle.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: textColor,
            .paragraphStyle: pStyle
        ]
        let attrStr = NSAttributedString(string: title, attributes: attrs)
        let strSize = attrStr.size()
        let textRect = NSRect(
            x: bounds.minX,
            y: bounds.midY - (strSize.height / 2.0),
            width: bounds.width,
            height: strSize.height
        )
        attrStr.draw(in: textRect)
    }
}
