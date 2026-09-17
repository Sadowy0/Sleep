import Cocoa

@MainActor
final class SleepPermissionSettingsSection: NSStackView {
    private let permissionManager: any SystemSleepPermissionManaging
    private let errorPresenter: any SleepSettingsErrorPresenting

    private let readyLabel = SleepSettingsSectionLayout.makeSecondaryLabel()
    private let needsRepairLabel = SleepSettingsSectionLayout.makeSecondaryLabel()
    private let repairPermissionButton = NSButton()
    private var requestGeneration = 0

    init(
        permissionManager: any SystemSleepPermissionManaging,
        errorPresenter: any SleepSettingsErrorPresenting
    ) {
        self.permissionManager = permissionManager
        self.errorPresenter = errorPresenter

        super.init(frame: .zero)
        configureControls()
        SleepSettingsSectionLayout.configureSection(
            self,
            title: SleepSettingsStrings.permissionTitle,
            views: [readyLabel, needsRepairLabel, repairPermissionButton]
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func reload() {
        refreshPermissionStatus()
    }

    private func configureControls() {
        readyLabel.stringValue = SleepSettingsStrings.permissionReady
        readyLabel.textColor = .systemGreen
        readyLabel.isHidden = true

        needsRepairLabel.stringValue = SleepSettingsStrings.permissionNeedsRepair
        needsRepairLabel.textColor = .systemOrange
        needsRepairLabel.isHidden = true

        repairPermissionButton.title = SleepSettingsStrings.repairPermission
        repairPermissionButton.bezelStyle = .rounded
        repairPermissionButton.isEnabled = false
        repairPermissionButton.isHidden = true
        repairPermissionButton.target = self
        repairPermissionButton.action = #selector(repairPermission)
    }

    private func refreshPermissionStatus() {
        requestGeneration &+= 1
        let generation = requestGeneration
        displayCheckingState()

        permissionManager.currentStatus { [weak self] status in
            guard let self, self.requestGeneration == generation else { return }
            self.display(status)
        }
    }

    private func displayCheckingState() {
        readyLabel.isHidden = true
        needsRepairLabel.isHidden = true
        repairPermissionButton.isHidden = true
    }

    private func display(_ status: SystemSleepPermissionStatus) {
        switch status {
        case .ready:
            readyLabel.isHidden = false
            needsRepairLabel.isHidden = true
            repairPermissionButton.isHidden = true
        case .needsRepair:
            readyLabel.isHidden = true
            needsRepairLabel.isHidden = false
            repairPermissionButton.isHidden = false
            repairPermissionButton.isEnabled = true
        }
    }

    @objc private func repairPermission() {
        requestGeneration &+= 1
        let generation = requestGeneration
        displayCheckingState()

        permissionManager.repair { [weak self] result in
            guard let self, self.requestGeneration == generation else { return }
            switch result {
            case .success(let status):
                self.display(status)
            case .failure(let error):
                self.display(.needsRepair)
                let wasCancelled =
                    (error as? SleepPolicyError)?.isAuthorizationCancelled == true
                guard !wasCancelled else { return }
                self.errorPresenter.presentError(
                    title: SleepSettingsStrings.permissionErrorTitle,
                    message: SleepSettingsStrings.permissionErrorMessage
                )
            }
        }
    }
}
