import Cocoa

@MainActor
final class SleepLoginItemSettingsSection: NSStackView {
    private let loginItemManager: any LoginItemManaging
    private let errorPresenter: any SleepSettingsErrorPresenting

    let loginToggle = CompactToggleSwitch()
    let approvalLabel = SleepSettingsSectionLayout.makeSecondaryLabel()
    let openLoginItemsButton = NSButton()

    init(
        loginItemManager: any LoginItemManaging,
        errorPresenter: any SleepSettingsErrorPresenting
    ) {
        self.loginItemManager = loginItemManager
        self.errorPresenter = errorPresenter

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
        switch loginItemManager.currentStatus() {
        case .enabled:
            loginToggle.state = .on
            approvalLabel.isHidden = true
            openLoginItemsButton.isHidden = true
        case .notRegistered:
            loginToggle.state = .off
            approvalLabel.isHidden = true
            openLoginItemsButton.isHidden = true
        case .requiresApproval:
            loginToggle.state = .on
            approvalLabel.stringValue = SleepSettingsStrings.loginNeedsApproval
            approvalLabel.textColor = .systemOrange
            approvalLabel.isHidden = false
            openLoginItemsButton.isHidden = false
        }
    }

    private func configureControls() {
        loginToggle.target = self
        loginToggle.action = #selector(loginItemChanged)
        loginToggle.setAccessibilityLabel(SleepSettingsStrings.loginTitle)

        approvalLabel.isHidden = true

        openLoginItemsButton.title = SleepSettingsStrings.openLoginItems
        openLoginItemsButton.bezelStyle = .rounded
        openLoginItemsButton.isHidden = true
        openLoginItemsButton.target = self
        openLoginItemsButton.action = #selector(openLoginItems)
    }

    private func buildLayout() {
        orientation = .vertical
        alignment = .leading
        spacing = 8

        // Header row: "Start at login" [left, low hugging] ... [switch, right]
        let titleLabel = NSTextField(labelWithString: SleepSettingsStrings.loginTitle)
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let headerRow = NSStackView(views: [titleLabel, loginToggle])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.distribution = .fill
        addArrangedSubview(headerRow)
        headerRow.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        addArrangedSubview(approvalLabel)
        approvalLabel.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        addArrangedSubview(openLoginItemsButton)
    }

    @objc func loginItemChanged() {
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

    @objc func openLoginItems() {
        loginItemManager.openLoginItemsSettings()
    }
}
