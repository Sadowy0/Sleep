import Cocoa

@MainActor
final class SleepLoginItemSettingsSection: NSStackView {
    private let loginItemManager: any LoginItemManaging
    private let errorPresenter: any SleepSettingsErrorPresenting

    private let loginToggle = NSSwitch()
    private let statusLabel = SleepSettingsSectionLayout.makeSecondaryLabel()
    private let openLoginItemsButton = NSButton()

    init(
        loginItemManager: any LoginItemManaging,
        errorPresenter: any SleepSettingsErrorPresenting
    ) {
        self.loginItemManager = loginItemManager
        self.errorPresenter = errorPresenter

        super.init(frame: .zero)
        configureControls()
        SleepSettingsSectionLayout.configureSection(
            self,
            title: SleepSettingsStrings.loginTitle,
            views: [
                SleepSettingsSectionLayout.makeToggleRow(
                    toggle: loginToggle,
                    title: SleepSettingsStrings.loginDescription
                ),
                statusLabel,
                openLoginItemsButton
            ]
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func reload() {
        switch loginItemManager.currentStatus() {
        case .enabled:
            loginToggle.state = .on
            statusLabel.stringValue = SleepSettingsStrings.loginEnabled
            statusLabel.textColor = .secondaryLabelColor
            openLoginItemsButton.isHidden = true
        case .notRegistered:
            loginToggle.state = .off
            statusLabel.stringValue = SleepSettingsStrings.loginDisabled
            statusLabel.textColor = .secondaryLabelColor
            openLoginItemsButton.isHidden = true
        case .requiresApproval:
            loginToggle.state = .on
            statusLabel.stringValue = SleepSettingsStrings.loginNeedsApproval
            statusLabel.textColor = .systemOrange
            openLoginItemsButton.isHidden = false
        }
    }

    private func configureControls() {
        loginToggle.target = self
        loginToggle.action = #selector(loginItemChanged)

        openLoginItemsButton.title = SleepSettingsStrings.openLoginItems
        openLoginItemsButton.bezelStyle = .rounded
        openLoginItemsButton.isHidden = true
        openLoginItemsButton.target = self
        openLoginItemsButton.action = #selector(openLoginItems)
    }

    @objc private func loginItemChanged() {
        do {
            try loginItemManager.setEnabled(loginToggle.state == .on)
            reload()
        } catch {
            reload()
            errorPresenter.presentError(
                title: SleepSettingsStrings.loginErrorTitle,
                message: SleepSettingsStrings.loginErrorMessage
            )
        }
    }

    @objc private func openLoginItems() {
        loginItemManager.openLoginItemsSettings()
    }
}
