import Cocoa

@MainActor
final class HourCellButton: NSButton {
    let hour: Int
    private(set) var isHourSelected: Bool = false

    init(hour: Int) {
        self.hour = hour
        super.init(frame: .zero)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.masksToBounds = true
        focusRingType = .none
        setButtonType(.momentaryChange)
        title = ""
        updateAppearance()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func setSelected(_ selected: Bool) {
        isHourSelected = selected
        updateAppearance()
    }

    override func updateLayer() {
        super.updateLayer()
        updateAppearance()
    }

    private func updateAppearance() {
        let titleString = String(format: "%02d", hour)
        if isHourSelected {
            layer?.backgroundColor = NSColor.controlAccentColor.cgColor
            attributedTitle = NSAttributedString(
                string: titleString,
                attributes: [
                    .foregroundColor: NSColor.white,
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
                ]
            )
        } else {
            layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
            attributedTitle = NSAttributedString(
                string: titleString,
                attributes: [
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
                ]
            )
        }
    }
}

@MainActor
final class SleepScheduleSettingsSection: NSStackView {
    private let scheduleManager: any SleepScheduleManaging

    private let scheduleToggle = NSSwitch()
    private var timesSeparator: NSBox!
    private var gridContainer: NSStackView!
    private var hourButtons: [HourCellButton] = []
    private var activeHours: Set<Int> = []

    var onLayoutChange: (@MainActor () -> Void)?

    init(scheduleManager: any SleepScheduleManaging) {
        self.scheduleManager = scheduleManager

        super.init(frame: .zero)
        configureControls()
        buildLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func reload() {
        let schedule = scheduleManager.schedule
        scheduleToggle.state = schedule.isEnabled ? .on : .off
        activeHours = schedule.activeHours
        for button in hourButtons {
            button.setSelected(activeHours.contains(button.hour))
        }
        updateVisibility()
    }

    private func configureControls() {
        scheduleToggle.target = self
        scheduleToggle.action = #selector(scheduleToggleChanged)

        for hour in 0..<24 {
            let button = HourCellButton(hour: hour)
            button.target = self
            button.action = #selector(hourCellClicked(_:))
            button.heightAnchor.constraint(equalToConstant: 26).isActive = true
            hourButtons.append(button)
        }

        timesSeparator = SleepSettingsSectionLayout.separator()
        buildHourGrid()
    }

    private func buildHourGrid() {
        gridContainer = NSStackView()
        gridContainer.orientation = .vertical
        gridContainer.alignment = .leading
        gridContainer.distribution = .fillEqually
        gridContainer.spacing = 4

        // 4 rows of 6 hours
        for row in 0..<4 {
            let rowStack = NSStackView()
            rowStack.orientation = .horizontal
            rowStack.alignment = .centerY
            rowStack.distribution = .fillEqually
            rowStack.spacing = 4

            for col in 0..<6 {
                let hourIndex = row * 6 + col
                rowStack.addArrangedSubview(hourButtons[hourIndex])
            }
            gridContainer.addArrangedSubview(rowStack)
            rowStack.widthAnchor.constraint(equalTo: gridContainer.widthAnchor).isActive = true
        }
    }

    private func buildLayout() {
        orientation = .vertical
        alignment = .leading
        spacing = 8

        // Header row: "Daily Schedule" [left, low hugging] ... [switch, right]
        let titleLabel = NSTextField(labelWithString: SleepSettingsStrings.scheduleTitle)
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let headerRow = NSStackView(views: [titleLabel, scheduleToggle])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.distribution = .fill
        addArrangedSubview(headerRow)
        headerRow.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        // Separator between header and 24-hour grid
        addArrangedSubview(timesSeparator)
        timesSeparator.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        // 24-hour grid
        addArrangedSubview(gridContainer)
        gridContainer.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
    }

    private func updateVisibility() {
        let isEnabled = scheduleToggle.state == .on
        timesSeparator.isHidden = !isEnabled
        gridContainer.isHidden = !isEnabled
    }

    @objc private func scheduleToggleChanged() {
        updateVisibility()
        saveSchedule()
        onLayoutChange?()
    }

    @objc private func hourCellClicked(_ sender: HourCellButton) {
        let hour = sender.hour
        if activeHours.contains(hour) {
            activeHours.remove(hour)
        } else {
            activeHours.insert(hour)
        }
        sender.setSelected(activeHours.contains(hour))
        saveSchedule()
    }

    private func saveSchedule() {
        let schedule = SleepSchedule(
            isEnabled: scheduleToggle.state == .on,
            activeHours: activeHours
        )
        try? scheduleManager.updateSchedule(schedule)
    }
}
