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

@MainActor
private final class ColorSwatchButton: NSButton {
    let swatch: SleepMenuBarBadgeColor
    var isSelectedSwatch = false { didSet { needsDisplay = true } }
    private static let swatchSize: CGFloat = 18

    override var intrinsicContentSize: NSSize { NSSize(width: Self.swatchSize, height: Self.swatchSize) }

    init(swatch: SleepMenuBarBadgeColor, target: AnyObject?, action: Selector) {
        self.swatch = swatch
        super.init(frame: NSRect(origin: .zero, size: NSSize(width: Self.swatchSize, height: Self.swatchSize)))
        self.target = target; self.action = action
        title = ""; isBordered = false; setButtonType(.momentaryChange); focusRingType = .none
        setAccessibilityLabel(swatch.accessibilityName); toolTip = swatch.accessibilityName
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

    override func draw(_ dirtyRect: NSRect) {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if isSelectedSwatch {
            let ringPath = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.0, dy: 1.0))
            ringPath.lineWidth = 1.5
            (isDark ? NSColor.white.withAlphaComponent(0.92) : NSColor.black.withAlphaComponent(0.75)).setStroke()
            ringPath.stroke()
        }
        let dotRect = bounds.insetBy(dx: 3.5, dy: 3.5)
        let dotPath = NSBezierPath(ovalIn: dotRect)
        swatch.color.setFill(); dotPath.fill()
        dotPath.lineWidth = swatch == .white ? 0.75 : 0.5
        (isDark ? NSColor.white.withAlphaComponent(swatch == .white ? 0.45 : 0.22) : NSColor.black.withAlphaComponent(0.24)).setStroke()
        dotPath.stroke()
    }
}

@MainActor
final class SleepIndicatorPlacementSection: NSStackView {
    private let currentEnabled: @MainActor () -> Bool
    private let currentPlacement: @MainActor () -> SleepMenuBarBadgePlacement
    private let currentColor: @MainActor () -> SleepMenuBarBadgeColor
    private let onEnabledChange: (@MainActor (Bool) -> Void)?
    private let onSelectionChange: (@MainActor (SleepMenuBarBadgePlacement) -> Void)?
    private let onColorChange: (@MainActor (SleepMenuBarBadgeColor) -> Void)?
    var onLayoutChange: (@MainActor () -> Void)?

    let toggleSwitch = CompactToggleSwitch()
    let headerRow = NSStackView()
    let optionsRow = NSStackView()
    let segmentedControl = NSSegmentedControl(
        labels: [SleepSettingsStrings.indicatorFocus, SleepSettingsStrings.indicatorBattery],
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )
    private var swatchButtons: [ColorSwatchButton] = []
    var isIndicatorEnabled: Bool { toggleSwitch.state == .on }
    let embedsOptionsRow: Bool

    init(
        currentEnabled: @escaping @MainActor () -> Bool = { SleepMenuBarBadgePlacement.loadEnabled() },
        currentPlacement: @escaping @MainActor () -> SleepMenuBarBadgePlacement,
        currentColor: @escaping @MainActor () -> SleepMenuBarBadgeColor = { .load() },
        embedsOptionsRow: Bool = true,
        onEnabledChange: (@MainActor (Bool) -> Void)? = nil,
        onSelectionChange: (@MainActor (SleepMenuBarBadgePlacement) -> Void)? = nil,
        onColorChange: (@MainActor (SleepMenuBarBadgeColor) -> Void)? = nil
    ) {
        self.currentEnabled = currentEnabled
        self.currentPlacement = currentPlacement
        self.currentColor = currentColor
        self.embedsOptionsRow = embedsOptionsRow
        self.onEnabledChange = onEnabledChange
        self.onSelectionChange = onSelectionChange
        self.onColorChange = onColorChange
        super.init(frame: .zero)
        configure()
        reload()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func reload() {
        let enabled = currentEnabled()
        toggleSwitch.state = enabled ? .on : .off
        optionsRow.isHidden = !enabled
        segmentedControl.selectedSegment = currentPlacement() == .battery ? 1 : 0
        let activeColor = currentColor()
        for button in swatchButtons { button.isSelectedSwatch = button.swatch == activeColor }
    }

    private func configure() {
        orientation = .vertical; alignment = .leading; spacing = 8

        headerRow.orientation = .horizontal; headerRow.alignment = .centerY; headerRow.distribution = .fill
        let titleLabel = NSTextField(labelWithString: SleepSettingsStrings.indicatorTitle)
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        toggleSwitch.target = self; toggleSwitch.action = #selector(toggleChanged)
        toggleSwitch.setAccessibilityLabel(SleepSettingsStrings.indicatorTitle)
        headerRow.addArrangedSubview(titleLabel); headerRow.addArrangedSubview(toggleSwitch)

        optionsRow.orientation = .horizontal; optionsRow.alignment = .centerY; optionsRow.distribution = .fill
        optionsRow.spacing = 8
        segmentedControl.controlSize = .small; segmentedControl.segmentStyle = .rounded
        segmentedControl.target = self; segmentedControl.action = #selector(selectionChanged)
        segmentedControl.setAccessibilityLabel(SleepSettingsStrings.indicatorTitle)
        segmentedControl.setContentHuggingPriority(.required, for: .horizontal)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        let swatchesRow = NSStackView()
        swatchesRow.orientation = .horizontal; swatchesRow.alignment = .centerY; swatchesRow.spacing = 4
        swatchButtons = SleepMenuBarBadgeColor.allCases.map { swatch in
            let button = ColorSwatchButton(swatch: swatch, target: self, action: #selector(colorPicked(_:)))
            swatchesRow.addArrangedSubview(button)
            return button
        }
        optionsRow.addArrangedSubview(segmentedControl)
        optionsRow.addArrangedSubview(spacer)
        optionsRow.addArrangedSubview(swatchesRow)
        headerRow.heightAnchor.constraint(greaterThanOrEqualToConstant: 20).isActive = true
        optionsRow.heightAnchor.constraint(greaterThanOrEqualToConstant: 20).isActive = true

        addArrangedSubview(headerRow)
        headerRow.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        if embedsOptionsRow {
            addArrangedSubview(optionsRow)
            optionsRow.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        }
    }

    @objc private func toggleChanged() {
        let enabled = toggleSwitch.state == .on
        UserDefaults.standard.set(enabled, forKey: SleepMenuBarBadgePlacement.enabledDefaultsKey)
        optionsRow.isHidden = !enabled
        onEnabledChange?(enabled)
        onLayoutChange?()
    }

    @objc private func selectionChanged() {
        let placement: SleepMenuBarBadgePlacement = segmentedControl.selectedSegment == 1 ? .battery : .focus
        UserDefaults.standard.set(placement.rawValue, forKey: SleepMenuBarBadgePlacement.defaultsKey)
        onSelectionChange?(placement)
    }

    @objc private func colorPicked(_ sender: ColorSwatchButton) {
        UserDefaults.standard.set(sender.swatch.rawValue, forKey: SleepMenuBarBadgeColor.defaultsKey)
        for button in swatchButtons { button.isSelectedSwatch = button.swatch == sender.swatch }
        onColorChange?(sender.swatch)
    }
}

