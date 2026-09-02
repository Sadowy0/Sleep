import Cocoa

@MainActor
final class SleepScheduleSettingsSection: NSStackView {
    private let scheduleManager: any SleepScheduleManaging
    private let calendar: Calendar

    private let scheduleToggle = NSSwitch()
    private let turnOffSleepPicker = NSDatePicker()
    private let turnOnSleepPicker = NSDatePicker()
    private let saveScheduleButton = NSButton()
    private let statusLabel = SleepSettingsSectionLayout.makeSecondaryLabel()

    init(
        scheduleManager: any SleepScheduleManaging,
        calendar: Calendar = .autoupdatingCurrent
    ) {
        self.scheduleManager = scheduleManager
        self.calendar = calendar

        super.init(frame: .zero)
        configureControls()
        SleepSettingsSectionLayout.configureSection(
            self,
            title: SleepSettingsStrings.scheduleTitle,
            views: [
                SleepSettingsSectionLayout.makeToggleRow(
                    toggle: scheduleToggle,
                    title: SleepSettingsStrings.enableSchedule
                ),
                SleepSettingsSectionLayout.makeTimeRow(
                    title: SleepSettingsStrings.turnOffSleepAt,
                    picker: turnOffSleepPicker
                ),
                SleepSettingsSectionLayout.makeTimeRow(
                    title: SleepSettingsStrings.turnOnSleepAt,
                    picker: turnOnSleepPicker
                ),
                statusLabel,
                saveScheduleButton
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
        updateControls(showSavedMessage: false)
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

        saveScheduleButton.title = SleepSettingsStrings.saveSchedule
        saveScheduleButton.bezelStyle = .rounded
        saveScheduleButton.target = self
        saveScheduleButton.action = #selector(saveSchedule)
    }

    private func updateControls(showSavedMessage: Bool) {
        let scheduleEnabled = scheduleToggle.state == .on
        let timesMatch = selectedTurnOffSleepMinute == selectedTurnOnSleepMinute
        turnOffSleepPicker.isEnabled = scheduleEnabled
        turnOnSleepPicker.isEnabled = scheduleEnabled
        saveScheduleButton.isEnabled = !timesMatch

        if timesMatch {
            statusLabel.stringValue = SleepSettingsStrings.scheduleTimesMustDiffer
            statusLabel.textColor = .systemRed
        } else if showSavedMessage {
            statusLabel.stringValue =
                scheduleEnabled
                ? SleepSettingsStrings.scheduleSaved
                : SleepSettingsStrings.scheduleDisabled
            statusLabel.textColor = .secondaryLabelColor
        } else {
            statusLabel.stringValue =
                scheduleEnabled
                ? SleepSettingsStrings.scheduleDescription
                : SleepSettingsStrings.scheduleDisabled
            statusLabel.textColor = .secondaryLabelColor
        }
    }

    @objc private func scheduleFieldsChanged() {
        updateControls(showSavedMessage: false)
    }

    @objc private func saveSchedule() {
        let schedule = SleepSchedule(
            isEnabled: scheduleToggle.state == .on,
            turnOffSleepMinute: selectedTurnOffSleepMinute,
            turnOnSleepMinute: selectedTurnOnSleepMinute
        )

        do {
            try scheduleManager.updateSchedule(schedule)
            updateControls(showSavedMessage: true)
        } catch {
            statusLabel.stringValue = SleepSettingsStrings.scheduleTimesMustDiffer
            statusLabel.textColor = .systemRed
        }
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
