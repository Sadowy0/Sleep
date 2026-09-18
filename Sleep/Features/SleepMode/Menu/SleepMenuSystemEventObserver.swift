import Cocoa

@MainActor
protocol SleepMenuSystemEventObserving: AnyObject {
    func systemEventObserverDidWake()
    func systemEventObserverScreensDidWake()
    func systemEventObserverScreensDidSleep()
    func systemEventObserverSystemWillSleep()
    func systemEventObserverSessionDidResignActive()
    func systemEventObserverSessionDidBecomeActive()
    func systemEventObserverScreenParametersDidChange()
    func systemEventObserverPolicyDidChange(to policy: SleepPolicy)
}

@MainActor
final class SleepMenuSystemEventObserver {
    private weak var delegate: (any SleepMenuSystemEventObserving)?
    private(set) var isScreenAsleep = false

    init(delegate: any SleepMenuSystemEventObserving) {
        self.delegate = delegate
        setupNotifications()
    }

    isolated deinit {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePolicyDidChangeNotification(_:)),
            name: .sleepPolicyDidChange,
            object: nil
        )
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleSystemWakeNotification(_:)),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleScreensDidWakeNotification(_:)),
            name: NSWorkspace.screensDidWakeNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleScreensDidSleepNotification(_:)),
            name: NSWorkspace.screensDidSleepNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleSystemWillSleepNotification(_:)),
            name: NSWorkspace.willSleepNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleSessionDidResignActiveNotification(_:)),
            name: NSWorkspace.sessionDidResignActiveNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleSessionDidBecomeActiveNotification(_:)),
            name: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChangedNotification(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    @objc private func handleSystemWakeNotification(_ notification: Notification) {
        isScreenAsleep = false
        delegate?.systemEventObserverDidWake()
    }

    @objc private func handleScreensDidWakeNotification(_ notification: Notification) {
        isScreenAsleep = false
        delegate?.systemEventObserverScreensDidWake()
    }

    @objc private func handleScreensDidSleepNotification(_ notification: Notification) {
        isScreenAsleep = true
        delegate?.systemEventObserverScreensDidSleep()
    }

    @objc private func handleSystemWillSleepNotification(_ notification: Notification) {
        isScreenAsleep = true
        delegate?.systemEventObserverSystemWillSleep()
    }

    @objc private func handleSessionDidResignActiveNotification(_ notification: Notification) {
        isScreenAsleep = true
        delegate?.systemEventObserverSessionDidResignActive()
    }

    @objc private func handleSessionDidBecomeActiveNotification(_ notification: Notification) {
        isScreenAsleep = false
        delegate?.systemEventObserverSessionDidBecomeActive()
    }

    @objc private func handleScreenParametersChangedNotification(_ notification: Notification) {
        delegate?.systemEventObserverScreenParametersDidChange()
    }

    @objc private func handlePolicyDidChangeNotification(_ notification: Notification) {
        guard let policy = notification.object as? SleepPolicy else { return }
        delegate?.systemEventObserverPolicyDidChange(to: policy)
    }
}
