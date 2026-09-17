import Cocoa

@MainActor
final class SleepSettingsWindowController: NSObject, NSPopoverDelegate {
    private let scheduleSection: SleepScheduleSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection
    private let popover = NSPopover()
    private weak var currentPositioningView: NSView?

    init(
        scheduleManager: any SleepScheduleManaging,
        loginItemManager: any LoginItemManaging,
        permissionManager: any SystemSleepPermissionManaging,
        calendar: Calendar = .autoupdatingCurrent
    ) {
        let errorPresenter = SleepSettingsErrorPresenter()
        scheduleSection = SleepScheduleSettingsSection(
            scheduleManager: scheduleManager,
            calendar: calendar
        )
        loginItemSection = SleepLoginItemSettingsSection(
            loginItemManager: loginItemManager,
            errorPresenter: errorPresenter
        )
        permissionSection = SleepPermissionSettingsSection(
            permissionManager: permissionManager,
            errorPresenter: errorPresenter
        )

        super.init()
        buildPopoverContents()
    }

    func showSettings(anchoredTo positioningView: NSView) {
        currentPositioningView = positioningView
        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()

        if popover.isShown {
            popover.performClose(nil)
            return
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.popover.show(
                relativeTo: positioningView.bounds,
                of: positioningView,
                preferredEdge: .minY
            )
            self.popover.contentViewController?.view.window?.makeKey()
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func showSettings() {
        if let currentPositioningView {
            showSettings(anchoredTo: currentPositioningView)
        }
    }

    @objc private func closePopover() {
        popover.performClose(nil)
    }

    private func buildPopoverContents() {
        let contentViewController = NSViewController()
        let contentView = NSView()
        contentViewController.view = contentView

        let titleLabel = NSTextField(labelWithString: SleepSettingsStrings.title)
        titleLabel.font = .systemFont(ofSize: 15, weight: .bold)
        titleLabel.textColor = .labelColor

        let closeButton = NSButton()
        closeButton.image = NSImage(
            systemSymbolName: "xmark.circle.fill",
            accessibilityDescription: "Close"
        )?.withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        closeButton.isBordered = false
        closeButton.bezelStyle = .regularSquare
        closeButton.contentTintColor = .secondaryLabelColor
        closeButton.target = self
        closeButton.action = #selector(closePopover)

        let headerRow = NSStackView(views: [titleLabel, closeButton])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.distribution = .fill
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        closeButton.setContentHuggingPriority(.required, for: .horizontal)

        let contentStack = NSStackView()
        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 16
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(contentStack)

        contentStack.addArrangedSubview(headerRow)
        headerRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        let titleSeparator = SleepSettingsSectionLayout.separator()
        contentStack.addArrangedSubview(titleSeparator)
        titleSeparator.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        let sections: [NSStackView] = [scheduleSection, loginItemSection, permissionSection]
        for (index, section) in sections.enumerated() {
            contentStack.addArrangedSubview(section)
            section.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
            if index + 1 < sections.count {
                let separator = SleepSettingsSectionLayout.separator()
                contentStack.addArrangedSubview(separator)
                separator.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
            }
        }

        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            contentStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 18),
            contentStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -18),
            contentView.widthAnchor.constraint(equalToConstant: 380)
        ])

        popover.contentViewController = contentViewController
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }
}
