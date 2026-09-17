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

        trackLayer.frame = NSRect(x: 0, y: 0, width: trackWidth, height: trackHeight)
        trackLayer.cornerRadius = trackHeight / 2.0
        trackLayer.masksToBounds = true
        trackLayer.borderWidth = 0.5
        trackLayer.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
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

    override func layout() {
        super.layout()
        trackLayer.frame = NSRect(x: 0, y: 0, width: trackWidth, height: trackHeight)
        updateVisuals(animated: false)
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
        let targetColor = isOn ? NSColor.controlAccentColor.cgColor : NSColor(white: 1.0, alpha: 0.22).cgColor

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

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        state = (state == .on) ? .off : .on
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

    static func makeTimeRow(title: String, picker: NSDatePicker) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        label.alignment = .right
        label.widthAnchor.constraint(equalToConstant: 96).isActive = true

        let row = NSStackView(views: [label, picker])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        return row
    }

    static func makeToggleRow(toggle: CompactToggleSwitch, title: String) -> NSStackView {
        let label = NSTextField(wrappingLabelWithString: title)

        let row = NSStackView(views: [toggle, label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    static func makeSecondaryLabel() -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: "")
        label.textColor = .secondaryLabelColor
        label.maximumNumberOfLines = 0
        return label
    }

    static func separator() -> NSBox {
        let separator = NSBox()
        separator.boxType = .custom
        separator.borderWidth = 0
        separator.fillColor = NSColor(white: 1.0, alpha: 0.12)
        separator.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return separator
    }
}
