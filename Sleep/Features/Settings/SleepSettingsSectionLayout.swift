import Cocoa

@MainActor
final class CompactToggleSwitch: NSControl {
    private let trackLayer = CALayer()
    private let thumbLayer = CALayer()

    private let trackWidth: CGFloat = 30.0
    private let trackHeight: CGFloat = 17.0
    private let thumbSize: CGFloat = 13.0
    private let padding: CGFloat = 2.0

    override var isFlipped: Bool { true }

    override var intrinsicContentSize: NSSize {
        NSSize(width: trackWidth, height: trackHeight)
    }

    var state: NSControl.StateValue = .off {
        didSet {
            setAccessibilityValue(state == .on ? "1" : "0")
            updateVisuals(animated: true)
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: trackWidth, height: trackHeight))
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private func setup() {
        wantsLayer = true
        layer?.masksToBounds = false
        setAccessibilityRole(.checkBox)
        setAccessibilityValue(state == .on ? "1" : "0")

        trackLayer.frame = NSRect(x: 0, y: 0, width: trackWidth, height: trackHeight)
        trackLayer.cornerRadius = trackHeight / 2.0
        trackLayer.masksToBounds = true
        trackLayer.borderWidth = 0.5
        updateBorderColor()
        layer?.addSublayer(trackLayer)

        thumbLayer.bounds = CGRect(x: 0, y: 0, width: thumbSize, height: thumbSize)
        thumbLayer.cornerRadius = thumbSize / 2.0
        thumbLayer.backgroundColor = NSColor.white.cgColor
        thumbLayer.shadowColor = NSColor.black.cgColor
        thumbLayer.shadowOpacity = 0.28
        thumbLayer.shadowRadius = 1.5
        thumbLayer.shadowOffset = CGSize(width: 0, height: 1)
        layer?.addSublayer(thumbLayer)

        updateVisuals(animated: false)
    }

    override func isAccessibilityElement() -> Bool {
        true
    }

    override func accessibilityRole() -> NSAccessibility.Role? {
        .checkBox
    }

    override func accessibilityValue() -> Any? {
        state == .on ? 1 : 0
    }

    override func drawFocusRingMask() {
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: -1, dy: -1),
            xRadius: (trackHeight / 2.0) + 1,
            yRadius: (trackHeight / 2.0) + 1
        )
        path.fill()
    }

    override var focusRingMaskBounds: NSRect {
        bounds.insetBy(dx: -1, dy: -1)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        if isEnabled {
            addCursorRect(bounds, cursor: .pointingHand)
        }
    }

    override func layout() {
        super.layout()
        trackLayer.frame = NSRect(x: 0, y: 0, width: trackWidth, height: trackHeight)
        updateBorderColor()
        updateVisuals(animated: false)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorderColor()
        updateVisuals(animated: false)
    }

    private func updateBorderColor() {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        trackLayer.borderColor = isDark
            ? NSColor(white: 1.0, alpha: 0.16).cgColor
            : NSColor(white: 0.0, alpha: 0.12).cgColor
    }

    private var thumbOnX: CGFloat {
        trackWidth - (thumbSize / 2.0) - padding
    }

    private var thumbOffX: CGFloat {
        padding + (thumbSize / 2.0)
    }

    private var thumbY: CGFloat {
        trackHeight / 2.0
    }

    private func updateVisuals(animated: Bool) {
        let isOn = (state == .on)
        let targetX = isOn ? thumbOnX : thumbOffX
        let targetPos = CGPoint(x: targetX, y: thumbY)
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let offColor = isDark
            ? NSColor(white: 1.0, alpha: 0.22).cgColor
            : NSColor(white: 0.0, alpha: 0.18).cgColor
        let targetColor = isOn ? NSColor.controlAccentColor.cgColor : offColor

        if animated {
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.20)
            CATransaction.setAnimationTimingFunction(
                CAMediaTimingFunction(controlPoints: 0.2, 0.0, 0.0, 1.0))

            thumbLayer.position = targetPos
            trackLayer.backgroundColor = targetColor

            CATransaction.commit()
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            thumbLayer.position = targetPos
            trackLayer.backgroundColor = targetColor
            CATransaction.commit()
        }
    }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        guard isEnabled else {
            super.keyDown(with: event)
            return
        }
        if event.keyCode == 49 /* Space */ || event.keyCode == 36 /* Return */ {
            toggleState()
        } else {
            super.keyDown(with: event)
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        toggleState()
    }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        toggleState()
        return true
    }

    private func toggleState() {
        state = (state == .on) ? .off : .on
        NSAccessibility.post(element: self, notification: .valueChanged)
        if let action {
            NSApp.sendAction(action, to: target, from: self)
        }
    }
}

@MainActor
enum SleepSettingsSectionLayout {
    static func configureSection(
        _ section: NSStackView,
        title: String,
        views: [NSView]
    ) {
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)

        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 8
        section.addArrangedSubview(titleLabel)
        views.forEach(section.addArrangedSubview)
    }

    static func makeSecondaryLabel() -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: "")
        label.textColor = .secondaryLabelColor
        label.maximumNumberOfLines = 0
        return label
    }
}

