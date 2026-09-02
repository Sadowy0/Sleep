import ServiceManagement

@MainActor
final class LoginItemController: LoginItemManaging {
    private let service: SMAppService

    init(service: SMAppService = .mainApp) {
        self.service = service
    }

    func currentStatus() -> LoginItemStatus {
        switch service.status {
        case .enabled:
            .enabled
        case .requiresApproval:
            .requiresApproval
        case .notRegistered, .notFound:
            .notRegistered
        @unknown default:
            .notRegistered
        }
    }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            switch currentStatus() {
            case .enabled:
                return
            case .requiresApproval:
                openLoginItemsSettings()
            case .notRegistered:
                try service.register()
            }
        } else if currentStatus() != .notRegistered {
            try service.unregister()
        }
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
