import Cocoa

@MainActor
final class SleepSettingsWindowController: NSWindowController {
    private let scheduleSection: SleepScheduleSettingsSection
    private let loginItemSection: SleepLoginItemSettingsSection
    private let permissionSection: SleepPermissionSettingsSection

    init(
        scheduleManager: any SleepScheduleManaging,
        loginItemManager: any LoginItemManaging,
        permissionManager: any SystemSleepPermissionManaging,
        calendar: Calendar = .autoupdatingCurrent
    ) {
        let settingsWindow = Self.makeWindow()
        let errorPresenter = SleepSettingsErrorPresenter(window: settingsWindow)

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

        super.init(window: settingsWindow)
        buildWindowContents()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func showSettings() {
        scheduleSection.reload()
        loginItemSection.reload()
        permissionSection.reload()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private static func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 300),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.center()
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        return window
    }

    private func buildWindowContents() {
        guard let window else { return }

        let contentView = NSView()
        window.contentView = contentView

        let contentStack = NSStackView()
        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 20
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(contentStack)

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
            contentStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            contentStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            contentStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 28),
            contentStack.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -20)
        ])
    }
}
