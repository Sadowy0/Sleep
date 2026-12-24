import Cocoa

@MainActor
final class SleepMenuLoginItemController: NSObject {
    private let loginItemManager: any LoginItemManaging
    private let failureAlertPresenter: @MainActor (String, String) -> Void
    let menuItem = NSMenuItem()

    init(
        loginItemManager: any LoginItemManaging,
        failureAlertPresenter: @escaping @MainActor (String, String) -> Void
    ) {
        self.loginItemManager = loginItemManager
        self.failureAlertPresenter = failureAlertPresenter
        super.init()

        menuItem.target = self
        menuItem.action = #selector(toggleStartAtLogin)
        menuItem.keyEquivalent = ""
    }

    func reload() {
        menuItem.title = SleepSettingsStrings.loginTitle
        switch loginItemManager.currentStatus() {
        case .enabled:
            menuItem.state = .on
            menuItem.toolTip = nil
        case .notRegistered:
            menuItem.state = .off
            menuItem.toolTip = nil
        case .requiresApproval:
            menuItem.state = .mixed
            menuItem.toolTip = SleepSettingsStrings.loginNeedsApproval
        }
    }

    @objc private func toggleStartAtLogin() {
        let shouldEnable = loginItemManager.currentStatus() != .enabled
        do {
            try loginItemManager.setEnabled(shouldEnable)
            reload()
        } catch {
            failureAlertPresenter(
                SleepSettingsStrings.loginErrorTitle,
                SleepSettingsStrings.loginErrorMessage
            )
        }
    }
}
