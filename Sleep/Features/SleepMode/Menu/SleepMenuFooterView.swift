import Cocoa

@MainActor
final class SleepMenuFooterView: NSView {
    private static let preferredSize = NSSize(width: 224, height: 34)

    let settingsButton = NSButton()
    let quitButton = NSButton()
    private let onSettings: @MainActor () -> Void
    private let onQuit: @MainActor () -> Void

    override var intrinsicContentSize: NSSize {
        Self.preferredSize
    }

    init(
        onSettings: @escaping @MainActor () -> Void,
        onQuit: @escaping @MainActor () -> Void
    ) {
        self.onSettings = onSettings
        self.onQuit = onQuit
        super.init(frame: NSRect(origin: .zero, size: Self.preferredSize))
        configureButtons()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    private func configureButtons() {
        let settingsImage = NSImage(
            systemSymbolName: "gearshape",
            accessibilityDescription: SleepSettingsStrings.open
        )?.withSymbolConfiguration(.init(pointSize: 13, weight: .semibold))
        settingsButton.image = settingsImage
        settingsButton.imagePosition = .imageOnly
        settingsButton.imageScaling = .scaleProportionallyDown
        settingsButton.bezelStyle = .regularSquare
        settingsButton.isBordered = false
        settingsButton.controlSize = .small
        settingsButton.contentTintColor = .labelColor
        settingsButton.toolTip = SleepSettingsStrings.open
        settingsButton.setAccessibilityLabel(SleepSettingsStrings.open)
        settingsButton.target = self
        settingsButton.action = #selector(openSettings)

        quitButton.title = SleepModeStrings.quit
        quitButton.bezelStyle = .regularSquare
        quitButton.isBordered = false
        quitButton.controlSize = .small
        quitButton.contentTintColor = .labelColor
        quitButton.setAccessibilityLabel(SleepModeStrings.quit)
        quitButton.target = self
        quitButton.action = #selector(quitApplication)

        for button in [settingsButton, quitButton] {
            button.translatesAutoresizingMaskIntoConstraints = false
            addSubview(button)
        }

        NSLayoutConstraint.activate([
            settingsButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            settingsButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            settingsButton.widthAnchor.constraint(equalToConstant: 30),
            quitButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            quitButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            quitButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 72)
        ])
    }

    @objc private func openSettings() {
        onSettings()
    }

    @objc private func quitApplication() {
        onQuit()
    }
}
