import Cocoa

@MainActor
final class SleepSettingsWindowController: NSObject {
    let scheduleSection: SleepScheduleSettingsSection
    let loginItemSection: SleepLoginItemSettingsSection
    let permissionSection: SleepPermissionSettingsSection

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
    }

    func reload() {
        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()
    }

    func makeSettingsView() -> NSView {
        let contentStack = NSStackView()
        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 16
        contentStack.translatesAutoresizingMaskIntoConstraints = false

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

        return contentStack
    }
}
