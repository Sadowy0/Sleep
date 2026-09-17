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

        SleepSettingsSectionLayout.configureSection(
            self,
            title: SleepSettingsStrings.scheduleTitle,
            views: [
                SleepSettingsSectionLayout.makeToggleRow(
                    toggle: scheduleToggle,
                    title: SleepSettingsStrings.enableSchedule
                ),
                timesSeparator,
                turnOffRow,
                turnOnRow,
                errorLabel
            ]
        )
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
        if !scheduleEnabled {
            errorLabel.isHidden = true
        }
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

    private var selectedTurnOffSleepMinute: Int {
        minute(from: turnOffSleepPicker.dateValue)
    }

    private var selectedTurnOnSleepMinute: Int {
        minute(from: turnOnSleepPicker.dateValue)
    }

    private func minute(from date: Date) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private func date(forMinute minute: Int) -> Date {
        calendar.date(
            bySettingHour: minute / 60,
            minute: minute % 60,
            second: 0,
            of: Date()
        ) ?? Date()
    }
}
