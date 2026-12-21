import Cocoa

@MainActor
final class FocusApplicationMenu {
    let menuItem = NSMenuItem()

    private let submenu = NSMenu()
    private let onStart: @MainActor () -> Void
    private let onChoose: @MainActor () -> Void
    private let onStop: @MainActor () -> Void
    private let isDopplerSelected: @MainActor () -> Bool
    private let hasTarget: @MainActor () -> Bool

    init(
        onStart: @escaping @MainActor () -> Void,
        onChoose: @escaping @MainActor () -> Void,
        onStop: @escaping @MainActor () -> Void,
        isDopplerSelected: @escaping @MainActor () -> Bool,
        hasTarget: @escaping @MainActor () -> Bool
    ) {
        self.onStart = onStart
        self.onChoose = onChoose
        self.onStop = onStop
        self.isDopplerSelected = isDopplerSelected
        self.hasTarget = hasTarget
        menuItem.title = SleepModeStrings.focusApplication
        menuItem.submenu = submenu
        reload()
    }

    func reload() {
        submenu.removeAllItems()

        let startItem = NSMenuItem(
            title: SleepModeStrings.focusDopplerApplications,
            action: #selector(startFocus),
            keyEquivalent: ""
        )
        startItem.target = self
        startItem.state = isDopplerSelected() ? .on : .off
        submenu.addItem(startItem)

        let chooseItem = NSMenuItem(
            title: SleepModeStrings.chooseFocusApplication,
            action: #selector(chooseApplication),
            keyEquivalent: ""
        )
        chooseItem.target = self
        submenu.addItem(chooseItem)
        submenu.addItem(.separator())

        let stopItem = NSMenuItem(
            title: SleepModeStrings.stopFocus,
            action: #selector(stopFocus),
            keyEquivalent: ""
        )
        stopItem.target = self
        stopItem.isEnabled = hasTarget()
        submenu.addItem(stopItem)
    }

    @objc private func startFocus() { onStart() }
    @objc private func chooseApplication() { onChoose() }
    @objc private func stopFocus() { onStop() }
}
