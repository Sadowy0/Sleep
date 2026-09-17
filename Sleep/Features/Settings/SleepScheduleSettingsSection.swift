import Cocoa

@MainActor
final class SleepScheduleSettingsSection: NSStackView {
    private let scheduleManager: any SleepScheduleManaging
    private let calendar: Calendar

    private let scheduleToggle = NSSwitch()
    private let turnOffSleepPicker = NSDatePicker()
    private let turnOnSleepPicker = NSDatePicker()
    private let errorLabel = SleepSettingsSectionLayout.makeSecondaryLabel()

    private var timesSeparator: NSBox!
    private var turnOffRow: NSStackView!
    private var turnOnRow: NSStackView!

    init(
        scheduleManager: any SleepScheduleManaging,
        calendar: Calendar = .autoupdatingCurrent
    ) {
        self.scheduleManager = scheduleManager
        self.calendar = calendar

        super.init(frame: .zero)
        configureControls()

        timesSeparator = SleepSettingsSectionLayout.separator()
        turnOffRow = SleepSettingsSectionLayout.makeTimeRow(
            title: SleepSettingsStrings.turnOffSleepAt,
            picker: turnOffSleepPicker
        )
        turnOnRow = SleepSettingsSectionLayout.makeTimeRow(
            title: SleepSettingsStrings.turnOnSleepAt,
            picker: turnOnSleepPicker
        )

        errorLabel.textColor = .systemRed
        errorLabel.isHidden = true

        buildLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func reload() {
        let schedule = scheduleManager.schedule
        scheduleToggle.state = schedule.isEnabled ? .on : .off
        turnOffSleepPicker.dateValue = date(forMinute: schedule.turnOffSleepMinute)
        turnOnSleepPicker.dateValue = date(forMinute: schedule.turnOnSleepMinute)
        updateVisibility()
        errorLabel.isHidden = true
    }

    private func buildLayout() {
        orientation = .vertical
        alignment = .leading
        spacing = 8

        // Header row: "Daily Schedule" [title left, stretched] [switch right]
        let titleLabel = NSTextField(labelWithString: SleepSettingsStrings.scheduleTitle)
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let headerRow = NSStackView(views: [titleLabel, scheduleToggle])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.distribution = .fill
        addArrangedSubview(headerRow)
        headerRow.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        // Time-picker controls (hidden when schedule off)
        addArrangedSubview(timesSeparator)
        timesSeparator.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        addArrangedSubview(turnOffRow)
        turnOffRow.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        addArrangedSubview(turnOnRow)
        turnOnRow.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        addArrangedSubview(errorLabel)
        errorLabel.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
    }

    private func configureControls() {
        scheduleToggle.target = self
        scheduleToggle.action = #selector(scheduleFieldsChanged)

        for picker in [turnOffSleepPicker, turnOnSleepPicker] {
            picker.datePickerStyle = .textFieldAndStepper
            picker.datePickerElements = [.hourMinute]
            picker.target = self
            picker.action = #selector(scheduleFieldsChanged)
            picker.widthAnchor.constraint(greaterThanOrEqualToConstant: 112).isActive = true
        }
    }

    private func updateVisibility() {
        let scheduleEnabled = scheduleToggle.state == .on
        timesSeparator.isHidden = !scheduleEnabled
        turnOffRow.isHidden = !scheduleEnabled
        turnOnRow.isHidden = !scheduleEnabled
        if !scheduleEnabled { errorLabel.isHidden = true }
    }

    @objc private func scheduleFieldsChanged() {
        updateVisibility()
        saveIfValid()
    }

    private func saveIfValid() {
        let timesMatch = selectedTurnOffSleepMinute == selectedTurnOnSleepMinute
        if timesMatch && scheduleToggle.state == .on {
            errorLabel.stringValue = SleepSettingsStrings.scheduleTimesMustDiffer
            errorLabel.isHidden = false
            return
        }
        errorLabel.isHidden = true
        let schedule = SleepSchedule(
            isEnabled: scheduleToggle.state == .on,
            turnOffSleepMinute: selectedTurnOffSleepMinute,
            turnOnSleepMinute: selectedTurnOnSleepMinute
        )
        try? scheduleManager.updateSchedule(schedule)
    }

    private var selectedTurnOffSleepMinute: Int { minute(from: turnOffSleepPicker.dateValue) }
    private var selectedTurnOnSleepMinute: Int { minute(from: turnOnSleepPicker.dateValue) }

    private func minute(from date: Date) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private func date(forMinute minute: Int) -> Date {
        calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
    }
}
