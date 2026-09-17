import Cocoa

@MainActor
protocol SleepSettingsErrorPresenting: AnyObject {
    func presentError(title: String, message: String)
}

@MainActor
final class SleepSettingsErrorPresenter: SleepSettingsErrorPresenting {
    private weak var window: NSWindow?

    init(window: NSWindow? = nil) {
        self.window = window
    }

    func presentError(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        if let window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
}
