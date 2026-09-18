import Cocoa

@MainActor
final class HourTimelineView: NSView {
    var activeHours: Set<Int> = [] {
        didSet {
            needsDisplay = true
        }
    }

    var onScheduleChange: (@MainActor (Set<Int>) -> Void)?

    private var hoveredHour: Int?
    private var trackingArea: NSTrackingArea?
    private var dragTargetState: Bool?
    private var hasPendingAccessibilitySync = false

    private static let activeColor = NSColor.controlAccentColor
    private static let activeHoverColor: NSColor = {
        NSColor.controlAccentColor.highlight(withLevel: 0.25) ?? .controlAccentColor
    }()
    private static let inactiveColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1.0, alpha: 0.14)
            : NSColor(white: 0.0, alpha: 0.12)
    }
    private static let inactiveHoverColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1.0, alpha: 0.40)
            : NSColor(white: 0.0, alpha: 0.30)
    }

    override var isFlipped: Bool { false }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 44)
    }

    var isRTL: Bool {
        userInterfaceLayoutDirection == .rightToLeft
    }

    private(set) var hourAccessibilityElements: [HourAccessibilityElement] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        self.hourAccessibilityElements = (0..<24).map { HourAccessibilityElement(timelineView: self, hour: $0) }
        wantsLayer = true
        setAccessibilityRole(.group)
        setAccessibilityLabel(SleepSettingsStrings.scheduleTitle)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    // MARK: - Tracking Areas & Lifecycle

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        self.trackingArea = area
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            if let trackingArea {
                removeTrackingArea(trackingArea)
                self.trackingArea = nil
            }
            hoveredHour = nil
            dragTargetState = nil
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    var currentHourProvider: @MainActor () -> Int = {
        Calendar.autoupdatingCurrent.component(.hour, from: Date())
    }

    func slotXForHour(_ hour: Int, slotWidth: CGFloat) -> CGFloat {
        HourTimelineGeometry.slotXForHour(hour, bounds: bounds, isRTL: isRTL)
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let totalHours = 24
        let availableWidth = HourTimelineGeometry.availableBarsWidth(bounds: bounds)
        guard availableWidth > 0 else { return }

        let slotWidth = availableWidth / CGFloat(totalHours)
        guard slotWidth > 0 else { return }

        let labelHeight = HourTimelineGeometry.labelHeight
        let labelSpacing = HourTimelineGeometry.labelSpacing
        let barAreaHeight = max(bounds.height - labelHeight - labelSpacing, 10.0)
        let barBottom = bounds.minY + labelHeight + labelSpacing
        let barWidth = max(slotWidth - 2.5, 3.5)
        let nowHour = currentHourProvider()

        // Draw micro legend on the left: ON at top, OFF at bottom
        HourTimelineGeometry.drawMicroLegend(
            bounds: bounds,
            barBottom: barBottom,
            barAreaHeight: barAreaHeight
        )

        // Draw 24 hour step bars
        for hour in 0..<totalHours {
            let slotX = HourTimelineGeometry.slotXForHour(hour, bounds: bounds, isRTL: isRTL)
            let barX = slotX + (slotWidth - barWidth) / 2.0
            let barCenterX = slotX + (slotWidth / 2.0)
            let isActive = activeHours.contains(hour)
            let isHovered = (hour == hoveredHour)
            let isCurrent = (hour == nowHour)

            let barHeight: CGFloat = isActive
                ? barAreaHeight
                : (isHovered ? max(barAreaHeight * 0.65, 14.0) : max(barAreaHeight * 0.35, 7.0))
            let fillColor = isActive
                ? (isHovered ? Self.activeHoverColor : Self.activeColor)
                : (isHovered ? Self.inactiveHoverColor : Self.inactiveColor)

            let barRect = NSRect(x: barX, y: barBottom, width: barWidth, height: barHeight)
            let path = NSBezierPath(roundedRect: barRect, xRadius: 2.5, yRadius: 2.5)
            fillColor.setFill()
            path.fill()

            if isHovered {
                let strokeColor = isActive
                    ? NSColor.white.withAlphaComponent(0.7)
                    : NSColor.labelColor.withAlphaComponent(0.4)
                strokeColor.setStroke()
                path.lineWidth = 1.0
                path.stroke()
            }

            if isCurrent {
                let dotSize: CGFloat = 3.0
                let dotY = bounds.minY + labelHeight + ((labelSpacing - dotSize) / 2.0)
                let dotRect = NSRect(x: barCenterX - (dotSize / 2.0), y: dotY, width: dotSize, height: dotSize)
                let dotPath = NSBezierPath(ovalIn: dotRect)
                NSColor.controlAccentColor.setFill()
                dotPath.fill()
            }
        }

        var activeBadgeRect: NSRect?
        if let hovered = hoveredHour {
            let slotX = HourTimelineGeometry.slotXForHour(hovered, bounds: bounds, isRTL: isRTL)
            let barCenterX = slotX + (slotWidth / 2.0)
            let badgeWidth: CGFloat = 36.0
            let badgeHeight: CGFloat = 13.0
            let minBadgeX = bounds.minX + HourTimelineGeometry.hPadding
            let maxBadgeX = bounds.maxX - badgeWidth - HourTimelineGeometry.hPadding
            let badgeX = max(minBadgeX, min(barCenterX - (badgeWidth / 2.0), maxBadgeX))
            let badgeY = bounds.minY + 1.0
            activeBadgeRect = NSRect(x: badgeX, y: badgeY, width: badgeWidth, height: badgeHeight)
        }

        // Draw milestone labels
        HourTimelineGeometry.drawMilestones(
            bounds: bounds,
            slotWidth: slotWidth,
            isRTL: isRTL,
            activeBadgeRect: activeBadgeRect
        )

        // Draw hover badge
        if let hovered = hoveredHour, let badgeRect = activeBadgeRect {
            HourTimelineGeometry.drawHoverBadge(
                hovered: hovered,
                badgeRect: badgeRect,
                isActive: activeHours.contains(hovered),
                activeColor: Self.activeColor
            )
        }
    }

    // MARK: - Mouse & Drag Handling

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        let current = hoveredHour ?? currentHourProvider()
        let stepForward = isRTL ? -1 : 1
        let stepBackward = isRTL ? 1 : -1

        switch event.keyCode {
        case 123: // Left arrow
            let next = min(max(current + stepBackward, 0), 23)
            handleArrowNavigation(from: current, to: next, isShiftPressed: event.modifierFlags.contains(.shift))
        case 124: // Right arrow
            let next = min(max(current + stepForward, 0), 23)
            handleArrowNavigation(from: current, to: next, isShiftPressed: event.modifierFlags.contains(.shift))
        case 49, 36: // Space or Return
            let state = !activeHours.contains(current)
            applyState(state, to: current)
        default:
            super.keyDown(with: event)
        }
    }

    private func handleArrowNavigation(from current: Int, to next: Int, isShiftPressed: Bool) {
        hoveredHour = next
        needsDisplay = true

        if isShiftPressed {
            let range = min(current, next)...max(current, next)
            let targetState = !activeHours.contains(next)
            for h in range {
                if targetState {
                    activeHours.insert(h)
                } else {
                    activeHours.remove(h)
                }
            }
            needsDisplay = true
            NSAccessibility.post(element: self, notification: .valueChanged)
            onScheduleChange?(activeHours)
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let hour = hourIndex(at: point) else { return }

        let newState = !activeHours.contains(hour)
        dragTargetState = newState
        applyState(newState, to: hour)
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let hour = hourIndex(at: point), let targetState = dragTargetState else { return }
        if hour != hoveredHour {
            hoveredHour = hour
            needsDisplay = true
        }
        applyStateCoalesced(targetState, to: hour)
    }

    override func mouseUp(with event: NSEvent) {
        dragTargetState = nil
        let point = convert(event.locationInWindow, from: nil)
        let hour = hoveredHourIndex(at: point)
        if hour != hoveredHour {
            hoveredHour = hour
            needsDisplay = true
        }
        if hasPendingAccessibilitySync {
            hasPendingAccessibilitySync = false
            NSAccessibility.post(element: self, notification: .valueChanged)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let hour = hoveredHourIndex(at: point)
        if hour != hoveredHour {
            hoveredHour = hour
            needsDisplay = true
        }
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let hour = hoveredHourIndex(at: point)
        if hour != hoveredHour {
            hoveredHour = hour
            needsDisplay = true
        }
    }

    override func mouseExited(with event: NSEvent) {
        if hoveredHour != nil {
            hoveredHour = nil
            needsDisplay = true
        }
    }

    func pillRect(for hour: Int) -> NSRect {
        HourTimelineGeometry.pillRect(
            for: hour,
            bounds: bounds,
            isRTL: isRTL,
            isActive: activeHours.contains(hour),
            isHovered: (hour == hoveredHour)
        )
    }

    func hoveredHourIndex(at point: NSPoint) -> Int? {
        // Use the full slot rect for hit detection so hover activates anywhere within
        // a slot column, regardless of how tall the pill is (inactive bars are short).
        guard let hour = hourIndex(at: point) else { return nil }
        return hour
    }

    func hourIndex(at point: NSPoint) -> Int? {
        HourTimelineGeometry.hourIndex(at: point, bounds: bounds, isRTL: isRTL)
    }

    func rectForHour(_ hour: Int) -> NSRect {
        HourTimelineGeometry.rectForHour(hour, bounds: bounds, isRTL: isRTL)
    }

    func toggleHour(_ hour: Int, to state: Bool) {
        applyState(state, to: hour)
    }

    private func applyState(_ isActive: Bool, to hour: Int) {
        let wasActive = activeHours.contains(hour)
        guard wasActive != isActive else { return }
        if isActive {
            activeHours.insert(hour)
        } else {
            activeHours.remove(hour)
        }
        needsDisplay = true
        NSAccessibility.post(element: self, notification: .valueChanged)
        if hour >= 0, hour < hourAccessibilityElements.count {
            NSAccessibility.post(element: hourAccessibilityElements[hour], notification: .valueChanged)
        }
        onScheduleChange?(activeHours)
    }

    private func applyStateCoalesced(_ isActive: Bool, to hour: Int) {
        let wasActive = activeHours.contains(hour)
        guard wasActive != isActive else { return }
        if isActive {
            activeHours.insert(hour)
        } else {
            activeHours.remove(hour)
        }
        needsDisplay = true
        hasPendingAccessibilitySync = true
        onScheduleChange?(activeHours)
    }

    // MARK: - Accessibility

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    override func accessibilityLabel() -> String? { SleepSettingsStrings.scheduleTitle }
    override func accessibilityValue() -> Any? { "\(activeHours.count) / 24" }
    override func accessibilityChildren() -> [Any]? { hourAccessibilityElements }
}
