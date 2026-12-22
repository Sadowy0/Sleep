import Cocoa

@MainActor
final class TimelineClippingContainer: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
final class SleepScheduleSettingsSection: NSStackView {
    // 8 + 44 timeline + 9 + 1 divider + 7 + 14 label + 6 + 26 hours + 6 + 26 presets + 2 bottom
    static let timelineTotalHeight: CGFloat = 149.0

    private static let allHours = Set(0..<24)
    private static let nightHours = allHours.subtracting([23, 0, 1, 2, 3, 4, 5, 6])
    private static let dayHours = allHours.subtracting(8..<20)
    private static let workHours = allHours.subtracting(9..<17)
    private static let homeHours = allHours.subtracting(17..<23)

    private let scheduleManager: any SleepScheduleManaging

    private let scheduleToggle = CompactToggleSwitch()
    let timelineView = HourTimelineView()
    private let timelineContainer = TimelineClippingContainer()
    private let presetsDivider = NSBox()
    private let presetsTitleLabel = NSTextField(labelWithString: SleepSettingsStrings.quickPresetsTitle)
    private let quickHoursTrack = PresetSegmentTrackView()
    private let namedPresetsTrack = PresetSegmentTrackView()
    private var quickHourButtons: [(count: Int, button: PresetPillButton)] = []
    private var namedPresetButtons: [(hours: Set<Int>, isClear: Bool, button: PresetPillButton)] = []
    private(set) var timelineHeightConstraint: NSLayoutConstraint!

    var onToggleChanged: (@MainActor () -> Void)?
    var onError: (@MainActor (String) -> Void)?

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
        updateActivePresetHighlights()
        applyExpandedState(schedule.isEnabled)
    }

    private func applyExpandedState(_ isEnabled: Bool) {
        timelineContainer.isHidden = !isEnabled
        timelineHeightConstraint.constant = isEnabled ? Self.timelineTotalHeight : 0.0
        let alpha: CGFloat = isEnabled ? 1.0 : 0.0
        timelineView.alphaValue = alpha
        presetsDivider.alphaValue = alpha
        presetsTitleLabel.alphaValue = alpha
        quickHoursTrack.alphaValue = alpha
        namedPresetsTrack.alphaValue = alpha
    }

    private func configureControls() {
        scheduleToggle.target = self
        scheduleToggle.action = #selector(scheduleToggleChanged)
        scheduleToggle.setAccessibilityLabel(SleepSettingsStrings.scheduleTitle)

        presetsDivider.boxType = .separator
        presetsTitleLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        presetsTitleLabel.textColor = .secondaryLabelColor

        timelineView.onScheduleChange = { [weak self] updatedHours in
            guard let self else { return }
            let wasOff = (self.scheduleToggle.state == .off)
            if wasOff {
                self.scheduleToggle.state = .on
                self.applyExpandedState(true)
            }
            guard self.saveSchedule(updatedHours) else {
                self.reload()
                self.onToggleChanged?()
                return
            }
            self.updateActivePresetHighlights()
            if wasOff { self.onToggleChanged?() }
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

        // Masked clipping container for timeline & presets
        timelineContainer.wantsLayer = true
        timelineContainer.layer?.masksToBounds = true
        timelineContainer.translatesAutoresizingMaskIntoConstraints = false
        addArrangedSubview(timelineContainer)
        timelineContainer.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        timelineView.translatesAutoresizingMaskIntoConstraints = false
        timelineContainer.addSubview(timelineView)

        presetsDivider.translatesAutoresizingMaskIntoConstraints = false
        timelineContainer.addSubview(presetsDivider)

        presetsTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        timelineContainer.addSubview(presetsTitleLabel)

        buildQuickHoursRow()
        quickHoursTrack.translatesAutoresizingMaskIntoConstraints = false
        timelineContainer.addSubview(quickHoursTrack)

        buildNamedPresetsRow()
        namedPresetsTrack.translatesAutoresizingMaskIntoConstraints = false
        timelineContainer.addSubview(namedPresetsTrack)

        NSLayoutConstraint.activate([
            timelineView.topAnchor.constraint(equalTo: timelineContainer.topAnchor, constant: 8.0),
            timelineView.leadingAnchor.constraint(equalTo: timelineContainer.leadingAnchor),
            timelineView.trailingAnchor.constraint(equalTo: timelineContainer.trailingAnchor),
            timelineView.heightAnchor.constraint(equalToConstant: 44.0),

            presetsDivider.topAnchor.constraint(equalTo: timelineView.bottomAnchor, constant: 9.0),
            presetsDivider.leadingAnchor.constraint(equalTo: timelineContainer.leadingAnchor),
            presetsDivider.trailingAnchor.constraint(equalTo: timelineContainer.trailingAnchor),

            presetsTitleLabel.topAnchor.constraint(equalTo: presetsDivider.bottomAnchor, constant: 7.0),
            presetsTitleLabel.leadingAnchor.constraint(equalTo: timelineContainer.leadingAnchor),
            presetsTitleLabel.trailingAnchor.constraint(equalTo: timelineContainer.trailingAnchor),
            presetsTitleLabel.heightAnchor.constraint(equalToConstant: 14.0),

            quickHoursTrack.topAnchor.constraint(equalTo: presetsTitleLabel.bottomAnchor, constant: 6.0),
            quickHoursTrack.leadingAnchor.constraint(equalTo: timelineContainer.leadingAnchor),
            quickHoursTrack.trailingAnchor.constraint(equalTo: timelineContainer.trailingAnchor),
            quickHoursTrack.heightAnchor.constraint(equalToConstant: 26.0),

            namedPresetsTrack.topAnchor.constraint(equalTo: quickHoursTrack.bottomAnchor, constant: 6.0),
            namedPresetsTrack.leadingAnchor.constraint(equalTo: timelineContainer.leadingAnchor),
            namedPresetsTrack.trailingAnchor.constraint(equalTo: timelineContainer.trailingAnchor),
            namedPresetsTrack.heightAnchor.constraint(equalToConstant: 26.0)
        ])

        let isEnabled = scheduleManager.schedule.isEnabled
        timelineHeightConstraint = timelineContainer.heightAnchor.constraint(
            equalToConstant: isEnabled ? Self.timelineTotalHeight : 0.0
        )
        timelineHeightConstraint.isActive = true
        applyExpandedState(isEnabled)
    }

    private func buildQuickHoursRow() {
        for count in [1, 2, 3, 6, 8] {
            let button = makePresetButton(
                title: "\(count)h",
                action: #selector(quickHourButtonClicked(_:))
            )
            button.tag = count
            quickHourButtons.append((count, button))
            quickHoursTrack.stackView.addArrangedSubview(button)
        }
    }

    private func buildNamedPresetsRow() {
        let items: [(String, Set<Int>, Selector, Bool)] = [
            (SleepSettingsStrings.presetNight, Self.nightHours, #selector(applyNightPreset), false),
            (SleepSettingsStrings.presetDay, Self.dayHours, #selector(applyDayPreset), false),
            (SleepSettingsStrings.presetWork, Self.workHours, #selector(applyWorkPreset), false),
            (SleepSettingsStrings.presetHome, Self.homeHours, #selector(applyHomePreset), false),
            (SleepSettingsStrings.presetClear, Self.allHours, #selector(applyClearPreset), true)
        ]
        for (title, hours, action, isClear) in items {
            let button = makePresetButton(title: title, action: action)
            namedPresetButtons.append((hours, isClear, button))
            namedPresetsTrack.stackView.addArrangedSubview(button)
        }
    }

    private func updateActivePresetHighlights() {
        let activeHours = timelineView.activeHours
        let now = timelineView.currentHourProvider()
        for entry in quickHourButtons {
            entry.button.isSelected = activeHours == Self.hoursDisablingNext(entry.count, from: now)
        }
        for entry in namedPresetButtons {
            if entry.isClear {
                entry.button.isSelected = false
                entry.button.isMuted = activeHours == Self.allHours
            } else {
                entry.button.isSelected = activeHours == entry.hours
            }
        }
    }

    private static func hoursDisablingNext(_ count: Int, from now: Int) -> Set<Int> {
        allHours.subtracting((0..<count).map { (now + $0) % 24 })
    }

    private func makePresetButton(title: String, action: Selector) -> PresetPillButton {
        PresetPillButton(title: title, target: self, action: action)
    }

    // MARK: - Quick Hours Handlers

    @objc private func quickHourButtonClicked(_ sender: NSControl) {
        applyHoursFromNow(sender.tag)
    }

    @objc func apply1HourFromNow() { applyHoursFromNow(1) }
    @objc func apply2HoursFromNow() { applyHoursFromNow(2) }
    @objc func apply3HoursFromNow() { applyHoursFromNow(3) }
    @objc func apply6HoursFromNow() { applyHoursFromNow(6) }
    @objc func apply8HoursFromNow() { applyHoursFromNow(8) }

    func applyHoursFromNow(_ count: Int) {
        let now = timelineView.currentHourProvider()
        applyPresetHours(Self.hoursDisablingNext(count, from: now))
    }

    // MARK: - Preset Handlers

    @objc func applyNightPreset() { applyPresetHours(Self.nightHours) }
    @objc func applyDayPreset() { applyPresetHours(Self.dayHours) }
    @objc func applyWorkPreset() { applyPresetHours(Self.workHours) }
    @objc func applyHomePreset() { applyPresetHours(Self.homeHours) }
    @objc func applyClearPreset() { applyPresetHours(Self.allHours) }

    private func applyPresetHours(_ hours: Set<Int>) {
        timelineView.activeHours = hours
        updateActivePresetHighlights()
        if scheduleToggle.state == .off {
            scheduleToggle.state = .on
            applyExpandedState(true)
            onToggleChanged?()
        }
        saveSchedule(hours)
        NSAccessibility.post(element: timelineView, notification: .valueChanged)
    }

    @objc private func scheduleToggleChanged() {
        let isEnabled = scheduleToggle.state == .on
        var hours = timelineView.activeHours
        if isEnabled && hours.isEmpty {
            hours = SleepSchedule.defaultSleepHours
            timelineView.activeHours = hours
        }
        guard saveSchedule(hours) else {
            reload()
            onToggleChanged?()
            return
        }
        applyExpandedState(isEnabled)
        onToggleChanged?()
    }

    @discardableResult
    private func saveSchedule(_ hours: Set<Int>) -> Bool {
        let schedule = SleepSchedule(
            isEnabled: scheduleToggle.state == .on,
            activeHours: hours
        )
        do {
            try scheduleManager.updateSchedule(schedule)
            return true
        } catch {
            onError?(error.localizedDescription)
            return false
        }
    }
}
