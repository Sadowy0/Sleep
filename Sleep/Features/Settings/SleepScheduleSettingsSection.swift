import Cocoa

@MainActor
final class TimelineClippingContainer: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
final class SleepScheduleSettingsSection: NSStackView {
    // 44pt timeline + 8pt top padding + 8pt gap + 15pt label + 5pt gap + 22pt quick hours + 5pt gap + 22pt named presets
    static let timelineTotalHeight: CGFloat = 129.0

    private let scheduleManager: any SleepScheduleManaging

    private let scheduleToggle = CompactToggleSwitch()
    let timelineView = HourTimelineView()
    private let timelineContainer = TimelineClippingContainer()
    private let presetsTitleLabel = NSTextField(labelWithString: SleepSettingsStrings.quickPresetsTitle)
    private let quickHoursStackView = NSStackView()
    private let namedPresetsStackView = NSStackView()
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
        presetsTitleLabel.alphaValue = isEnabled ? 1.0 : 0.0
        quickHoursStackView.alphaValue = isEnabled ? 1.0 : 0.0
        namedPresetsStackView.alphaValue = isEnabled ? 1.0 : 0.0
    }

    private func configureControls() {
        scheduleToggle.target = self
        scheduleToggle.action = #selector(scheduleToggleChanged)
        scheduleToggle.setAccessibilityLabel(SleepSettingsStrings.scheduleTitle)

        presetsTitleLabel.font = .systemFont(ofSize: 11.5, weight: .semibold)
        presetsTitleLabel.textColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .white : .labelColor
        }

        timelineView.onScheduleChange = { [weak self] updatedHours in
            guard let self else { return }
            if self.scheduleToggle.state == .off {
                self.scheduleToggle.state = .on
                self.timelineContainer.isHidden = false
                self.timelineHeightConstraint.constant = Self.timelineTotalHeight
                self.timelineView.alphaValue = 1.0
                self.presetsTitleLabel.alphaValue = 1.0
                self.quickHoursStackView.alphaValue = 1.0
                self.namedPresetsStackView.alphaValue = 1.0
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

        // Masked clipping container for timeline & presets
        timelineContainer.wantsLayer = true
        timelineContainer.layer?.masksToBounds = true
        timelineContainer.translatesAutoresizingMaskIntoConstraints = false
        addArrangedSubview(timelineContainer)
        timelineContainer.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        timelineView.translatesAutoresizingMaskIntoConstraints = false
        timelineContainer.addSubview(timelineView)

        // Presets header label ("Quick presets (disable sleep):")
        presetsTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        timelineContainer.addSubview(presetsTitleLabel)

        // Quick hours row below timeline (1h, 2h, 3h, 6h, 8h)
        buildQuickHoursRow()
        quickHoursStackView.translatesAutoresizingMaskIntoConstraints = false
        timelineContainer.addSubview(quickHoursStackView)

        // Named presets row below quick hours (Night, Day, Work, Home, Clear)
        buildNamedPresetsRow()
        namedPresetsStackView.translatesAutoresizingMaskIntoConstraints = false
        timelineContainer.addSubview(namedPresetsStackView)

        let topPadding: CGFloat = 8.0
        let timelineHeight: CGFloat = 44.0
        let presetsTitleHeight: CGFloat = 15.0
        let quickHoursHeight: CGFloat = 22.0
        let namedPresetsHeight: CGFloat = 22.0

        NSLayoutConstraint.activate([
            timelineView.topAnchor.constraint(equalTo: timelineContainer.topAnchor, constant: topPadding),
            timelineView.leadingAnchor.constraint(equalTo: timelineContainer.leadingAnchor),
            timelineView.trailingAnchor.constraint(equalTo: timelineContainer.trailingAnchor),
            timelineView.heightAnchor.constraint(equalToConstant: timelineHeight),

            presetsTitleLabel.topAnchor.constraint(equalTo: timelineView.bottomAnchor, constant: 8.0),
            presetsTitleLabel.leadingAnchor.constraint(equalTo: timelineContainer.leadingAnchor),
            presetsTitleLabel.trailingAnchor.constraint(equalTo: timelineContainer.trailingAnchor),
            presetsTitleLabel.heightAnchor.constraint(equalToConstant: presetsTitleHeight),

            quickHoursStackView.topAnchor.constraint(equalTo: presetsTitleLabel.bottomAnchor, constant: 5.0),
            quickHoursStackView.leadingAnchor.constraint(equalTo: timelineContainer.leadingAnchor),
            quickHoursStackView.trailingAnchor.constraint(equalTo: timelineContainer.trailingAnchor),
            quickHoursStackView.heightAnchor.constraint(equalToConstant: quickHoursHeight),

            namedPresetsStackView.topAnchor.constraint(equalTo: quickHoursStackView.bottomAnchor, constant: 5.0),
            namedPresetsStackView.leadingAnchor.constraint(equalTo: timelineContainer.leadingAnchor),
            namedPresetsStackView.trailingAnchor.constraint(equalTo: timelineContainer.trailingAnchor),
            namedPresetsStackView.heightAnchor.constraint(equalToConstant: namedPresetsHeight)
        ])

        let isEnabled = scheduleManager.schedule.isEnabled
        timelineContainer.isHidden = !isEnabled
        timelineHeightConstraint = timelineContainer.heightAnchor.constraint(
            equalToConstant: isEnabled ? Self.timelineTotalHeight : 0.0
        )
        timelineHeightConstraint.isActive = true

        timelineView.alphaValue = isEnabled ? 1.0 : 0.0
        presetsTitleLabel.alphaValue = isEnabled ? 1.0 : 0.0
        quickHoursStackView.alphaValue = isEnabled ? 1.0 : 0.0
        namedPresetsStackView.alphaValue = isEnabled ? 1.0 : 0.0
    }

    private func buildQuickHoursRow() {
        quickHoursStackView.orientation = .horizontal
        quickHoursStackView.alignment = .centerY
        quickHoursStackView.distribution = .fillEqually
        quickHoursStackView.spacing = 4.0

        let quickHourCounts = [1, 2, 3, 6, 8]
        for count in quickHourCounts {
            let button = makePresetButton(
                title: "\(count)h",
                action: #selector(quickHourButtonClicked(_:))
            )
            button.tag = count
            quickHoursStackView.addArrangedSubview(button)
        }
    }

    private func buildNamedPresetsRow() {
        namedPresetsStackView.orientation = .horizontal
        namedPresetsStackView.alignment = .centerY
        namedPresetsStackView.distribution = .fillEqually
        namedPresetsStackView.spacing = 4.0

        let nightBtn = makePresetButton(title: SleepSettingsStrings.presetNight, action: #selector(applyNightPreset))
        let dayBtn = makePresetButton(title: SleepSettingsStrings.presetDay, action: #selector(applyDayPreset))
        let workBtn = makePresetButton(title: SleepSettingsStrings.presetWork, action: #selector(applyWorkPreset))
        let homeBtn = makePresetButton(title: SleepSettingsStrings.presetHome, action: #selector(applyHomePreset))
        let clearBtn = makePresetButton(title: SleepSettingsStrings.presetClear, action: #selector(applyClearPreset))

        namedPresetsStackView.addArrangedSubview(nightBtn)
        namedPresetsStackView.addArrangedSubview(dayBtn)
        namedPresetsStackView.addArrangedSubview(workBtn)
        namedPresetsStackView.addArrangedSubview(homeBtn)
        namedPresetsStackView.addArrangedSubview(clearBtn)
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
        let offHours = Set((0..<count).map { (now + $0) % 24 })
        // Blue hours (sleep ON) are all hours EXCEPT the upcoming N hours (where sleep is OFF)
        let blueHours = Set(0..<24).subtracting(offHours)
        applyPresetHours(blueHours)
    }

    // MARK: - Preset Handlers

    @objc func applyNightPreset() {
        // Night sleep OFF: 23:00 to 07:00 (Mac awake overnight)
        let nightOffHours: Set<Int> = [23, 0, 1, 2, 3, 4, 5, 6]
        applyPresetHours(Set(0..<24).subtracting(nightOffHours))
    }

    @objc func applyDayPreset() {
        // Day sleep OFF: 08:00 to 20:00 (Mac awake in daytime)
        let dayOffHours = Set(8..<20)
        applyPresetHours(Set(0..<24).subtracting(dayOffHours))
    }

    @objc func applyWorkPreset() {
        // Work sleep OFF: 09:00 to 17:00 (Mac awake during work)
        let workOffHours = Set(9..<17)
        applyPresetHours(Set(0..<24).subtracting(workOffHours))
    }

    @objc func applyHomePreset() {
        // Home sleep OFF: 17:00 to 23:00 (Mac awake at home)
        let homeOffHours = Set(17..<23)
        applyPresetHours(Set(0..<24).subtracting(homeOffHours))
    }

    @objc func applyClearPreset() {
        // Clear turns ON sleep for all 24 hours (all blue)
        applyPresetHours(Set(0..<24))
    }

    private func applyPresetHours(_ hours: Set<Int>) {
        timelineView.activeHours = hours
        if scheduleToggle.state == .off {
            scheduleToggle.state = .on
            timelineContainer.isHidden = false
            timelineHeightConstraint.constant = Self.timelineTotalHeight
            timelineView.alphaValue = 1.0
            presetsTitleLabel.alphaValue = 1.0
            quickHoursStackView.alphaValue = 1.0
            namedPresetsStackView.alphaValue = 1.0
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
        saveSchedule(hours)
        timelineContainer.isHidden = !isEnabled
        timelineHeightConstraint.constant = isEnabled ? Self.timelineTotalHeight : 0.0
        timelineView.alphaValue = isEnabled ? 1.0 : 0.0
        presetsTitleLabel.alphaValue = isEnabled ? 1.0 : 0.0
        quickHoursStackView.alphaValue = isEnabled ? 1.0 : 0.0
        namedPresetsStackView.alphaValue = isEnabled ? 1.0 : 0.0
        onToggleChanged?()
    }

    private func saveSchedule(_ hours: Set<Int>) {
        let schedule = SleepSchedule(
            isEnabled: scheduleToggle.state == .on,
            activeHours: hours
        )
        try? scheduleManager.updateSchedule(schedule)
    }
}
