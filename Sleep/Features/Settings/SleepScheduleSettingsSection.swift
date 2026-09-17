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

    private static let milestones: [Int] = [0, 6, 12, 18, 23]
    private static let textAttrs: [NSAttributedString.Key: Any] = {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        return [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9.0, weight: .medium),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: style
        ]
    }()

    override var isFlipped: Bool {
        // Standard Cocoa coordinates (y=0 at bottom) so bars rest on baseline
        false
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 44)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInActiveApp],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        self.trackingArea = area
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let totalHours = 24
        let hPadding: CGFloat = 4.0
        let availableWidth = bounds.width - (2.0 * hPadding)
        guard availableWidth > 0 else { return }

        let slotWidth = availableWidth / CGFloat(totalHours)
        guard slotWidth > 0 else { return }

        let labelHeight: CGFloat = 12
        let labelSpacing: CGFloat = 4
        let barAreaHeight = max(bounds.height - labelHeight - labelSpacing, 10.0)
        let barBottom = bounds.minY + labelHeight + labelSpacing
        let barWidth = max(slotWidth - 2.5, 3.5)

        // Draw 24 hour step bars
        for hour in 0..<totalHours {
            let slotX = bounds.minX + hPadding + CGFloat(hour) * slotWidth
            let barX = slotX + (slotWidth - barWidth) / 2.0
            let isActive = activeHours.contains(hour)
            let isHovered = (hour == hoveredHour)

            let barHeight: CGFloat
            let fillColor: NSColor

            if isActive {
                // Active hour: full step height with accent color (Sleep on)
                barHeight = barAreaHeight
                if isHovered {
                    fillColor = NSColor.controlAccentColor.highlight(withLevel: 0.15) ?? .controlAccentColor
                } else {
                    fillColor = .controlAccentColor
                }
            } else {
                // Inactive hour: lower step (~35% height) with translucent glass fill (Sleep off)
                barHeight = max(barAreaHeight * 0.35, 7.0)
                if isHovered {
                    fillColor = NSColor(white: 1.0, alpha: 0.24)
                } else {
                    fillColor = NSColor(white: 1.0, alpha: 0.14)
                }
            }

            let barRect = NSRect(x: barX, y: barBottom, width: barWidth, height: barHeight)
            let path = NSBezierPath(roundedRect: barRect, xRadius: 2.5, yRadius: 2.5)
            fillColor.setFill()
            path.fill()
        }

        // Draw milestone hour labels: 00, 06, 12, 18, 23
        for hour in Self.milestones {
            let str = String(format: "%02d", hour)
            let slotX = bounds.minX + hPadding + CGFloat(hour) * slotWidth
            let barCenterX = slotX + (slotWidth / 2.0)
            let strSize = str.size(withAttributes: Self.textAttrs)
            let labelWidth = ceil(strSize.width) + 2.0
            let idealLabelX = barCenterX - (labelWidth / 2.0)
            let minAllowedX = bounds.minX + 1.0
            let maxAllowedX = bounds.maxX - labelWidth - 1.0
            let labelX = max(minAllowedX, min(idealLabelX, maxAllowedX))
            let labelRect = NSRect(x: labelX, y: bounds.minY, width: labelWidth, height: labelHeight)
            str.draw(in: labelRect, withAttributes: Self.textAttrs)
        }
    }

    // MARK: - Mouse & Drag Handling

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
        applyState(targetState, to: hour)
    }

    override func mouseUp(with event: NSEvent) {
        dragTargetState = nil
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let hour = hourIndex(at: point)
        if hour != hoveredHour {
            hoveredHour = hour
            needsDisplay = true
            updateToolTip(for: hour)
        }
    }

    override func mouseExited(with event: NSEvent) {
        hoveredHour = nil
        needsDisplay = true
        toolTip = nil
    }

    private func hourIndex(at point: NSPoint) -> Int? {
        guard bounds.contains(point) else { return nil }
        let hPadding: CGFloat = 4.0
        let availableWidth = bounds.width - (2.0 * hPadding)
        guard availableWidth > 0 else { return nil }
        let relX = point.x - (bounds.minX + hPadding)
        if relX < 0 { return 0 }
        let slotWidth = availableWidth / 24.0
        let index = Int(relX / slotWidth)
        return min(max(index, 0), 23)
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
        updateToolTip(for: hour)
        onScheduleChange?(activeHours)
    }

    private func updateToolTip(for hour: Int?) {
        guard let hour else {
            toolTip = nil
            return
        }
        let endHour = (hour + 1) % 24
        let status = activeHours.contains(hour) ? "Sleep on" : "Sleep off"
        toolTip = String(format: "%02d:00 – %02d:00 (%@)", hour, endHour, status)
    }
}

@MainActor
final class TimelineClippingContainer: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
final class SleepScheduleSettingsSection: NSStackView {
    static let timelineTotalHeight: CGFloat = 52.0 // 44pt timeline + 8pt top padding

    private let scheduleManager: any SleepScheduleManaging

    private let scheduleToggle = CompactToggleSwitch()
    let timelineView = HourTimelineView()
    private let timelineContainer = TimelineClippingContainer()
    private(set) var timelineHeightConstraint: NSLayoutConstraint!

    var onToggleChanged: (@MainActor () -> Void)?

    init(scheduleManager: any SleepScheduleManaging) {
        self.scheduleManager = scheduleManager

        super.init(frame: .zero)
        configureControls()
        buildLayout()
        reload()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func reload() {
        let schedule = scheduleManager.schedule
        scheduleToggle.state = schedule.isEnabled ? .on : .off
        timelineView.activeHours = schedule.activeHours
        let isEnabled = schedule.isEnabled
        timelineContainer.isHidden = !isEnabled
        timelineHeightConstraint.constant = isEnabled ? Self.timelineTotalHeight : 0.0
        timelineView.alphaValue = isEnabled ? 1.0 : 0.0
    }

    private func configureControls() {
        scheduleToggle.target = self
        scheduleToggle.action = #selector(scheduleToggleChanged)

        timelineView.onScheduleChange = { [weak self] updatedHours in
            guard let self else { return }
            if self.scheduleToggle.state == .off {
                self.scheduleToggle.state = .on
                self.timelineContainer.isHidden = false
                self.timelineHeightConstraint.constant = Self.timelineTotalHeight
                self.timelineView.alphaValue = 1.0
                self.onToggleChanged?()
            }
            self.saveSchedule(updatedHours)
        }
    }

    private func buildLayout() {
        orientation = .vertical
        alignment = .leading
        spacing = 0

        // Header row: "Daily Schedule" [left] ... [switch, right]
        let titleLabel = NSTextField(labelWithString: SleepSettingsStrings.scheduleTitle)
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let headerRow = NSStackView(views: [titleLabel, scheduleToggle])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.distribution = .fill
        addArrangedSubview(headerRow)
        headerRow.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        // Masked clipping container for timeline
        timelineContainer.wantsLayer = true
        timelineContainer.layer?.masksToBounds = true
        timelineContainer.translatesAutoresizingMaskIntoConstraints = false
        addArrangedSubview(timelineContainer)
        timelineContainer.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        timelineView.translatesAutoresizingMaskIntoConstraints = false
        timelineContainer.addSubview(timelineView)

        let topPadding: CGFloat = 8.0
        let timelineHeight: CGFloat = 44.0

        NSLayoutConstraint.activate([
            timelineView.topAnchor.constraint(equalTo: timelineContainer.topAnchor, constant: topPadding),
            timelineView.leadingAnchor.constraint(equalTo: timelineContainer.leadingAnchor),
            timelineView.trailingAnchor.constraint(equalTo: timelineContainer.trailingAnchor),
            timelineView.heightAnchor.constraint(equalToConstant: timelineHeight)
        ])

        let isEnabled = scheduleManager.schedule.isEnabled
        timelineContainer.isHidden = !isEnabled
        timelineHeightConstraint = timelineContainer.heightAnchor.constraint(
            equalToConstant: isEnabled ? Self.timelineTotalHeight : 0.0
        )
        timelineHeightConstraint.isActive = true

        timelineView.alphaValue = isEnabled ? 1.0 : 0.0
    }

    @objc private func scheduleToggleChanged() {
        let isEnabled = scheduleToggle.state == .on
        var hours = timelineView.activeHours
        if isEnabled && hours.isEmpty {
            hours = SleepSchedule.defaultSleepHours
            timelineView.activeHours = hours
        }
        saveSchedule(hours)
        timelineContainer.isHidden = !isEnabled
        timelineHeightConstraint.constant = isEnabled ? Self.timelineTotalHeight : 0.0
        timelineView.alphaValue = isEnabled ? 1.0 : 0.0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.onToggleChanged?()
        }
    }

    private func saveSchedule(_ hours: Set<Int>) {
        let schedule = SleepSchedule(
            isEnabled: scheduleToggle.state == .on,
            activeHours: hours
        )
        try? scheduleManager.updateSchedule(schedule)
    }
}
