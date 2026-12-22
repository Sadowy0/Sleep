import Cocoa

@MainActor
final class PresetSegmentTrackView: NSView {
    let stackView = NSStackView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 7.0
        layer?.borderWidth = 0.5
        stackView.orientation = .horizontal
        stackView.alignment = .centerY
        stackView.distribution = .fillEqually
        stackView.spacing = 2.0
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor, constant: 2.0),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2.0),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2.0),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2.0)
        ])
        updateSurface()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateSurface()
    }

    private func updateSurface() {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (
                isDark ? NSColor.white.withAlphaComponent(0.065) : NSColor.black.withAlphaComponent(0.045)
            ).cgColor
            layer?.borderColor = (
                isDark ? NSColor.white.withAlphaComponent(0.11) : NSColor.black.withAlphaComponent(0.09)
            ).cgColor
        }
    }
}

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

    var isSelected = false {
        didSet {
            if oldValue != isSelected { needsDisplay = true }
        }
    }

    var isMuted = false {
        didSet {
            if oldValue != isMuted { needsDisplay = true }
        }
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 22)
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
        let pillRect = bounds
        let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 5.5, yRadius: 5.5)

        if isSelected {
            let alpha: CGFloat = isPressed ? 0.72 : (isHovered ? 1.0 : 0.90)
            NSColor.controlAccentColor.withAlphaComponent(alpha).setFill()
            pillPath.fill()
        } else if isPressed {
            (isDark ? NSColor.white.withAlphaComponent(0.18) : NSColor.black.withAlphaComponent(0.11)).setFill()
            pillPath.fill()
        } else if isHovered {
            (isDark ? NSColor.white.withAlphaComponent(0.12) : NSColor.black.withAlphaComponent(0.065)).setFill()
            pillPath.fill()
        }

        let baseColor = isDark ? NSColor.white : NSColor.labelColor
        let textColor: NSColor
        if isSelected {
            textColor = .white
        } else if isMuted && !isHovered && !isPressed {
            textColor = NSColor.secondaryLabelColor.withAlphaComponent(0.62)
        } else {
            textColor = baseColor.withAlphaComponent(isDark ? 0.90 : 0.88)
        }

        let pStyle = NSMutableParagraphStyle()
        pStyle.alignment = .center
        pStyle.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: isSelected ? .semibold : .medium),
            .foregroundColor: textColor,
            .paragraphStyle: pStyle
        ]
        let attrStr = NSAttributedString(string: title, attributes: attrs)
        let strSize = attrStr.size()
        let textRect = NSRect(
            x: bounds.minX + 1,
            y: bounds.midY - (strSize.height / 2.0),
            width: max(0, bounds.width - 2),
            height: strSize.height
        )
        attrStr.draw(in: textRect)
    }
}
