import Cocoa

@MainActor
final class SleepMenuFooterView: NSView {
    private static let preferredSize = NSSize(width: 224, height: 34)

    let settingsButton = NSButton()
    let quitButton = NSButton()
    private let settingsButtonSurface = MenuFooterButtonSurface()
    private let quitButtonSurface = MenuFooterButtonSurface()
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

        for surface in [settingsButtonSurface, quitButtonSurface] {
            surface.translatesAutoresizingMaskIntoConstraints = false
            addSubview(surface)
        }
        settingsButtonSurface.install(settingsButton)
        quitButtonSurface.install(quitButton)

        NSLayoutConstraint.activate([
            settingsButtonSurface.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            settingsButtonSurface.centerYAnchor.constraint(equalTo: centerYAnchor),
            settingsButtonSurface.widthAnchor.constraint(equalToConstant: 30),
            settingsButtonSurface.heightAnchor.constraint(equalToConstant: 26),
            quitButtonSurface.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            quitButtonSurface.centerYAnchor.constraint(equalTo: centerYAnchor),
            quitButtonSurface.widthAnchor.constraint(greaterThanOrEqualToConstant: 72),
            quitButtonSurface.heightAnchor.constraint(equalToConstant: 26)
        ])
    }

    @objc private func openSettings() {
        onSettings()
    }

    @objc private func quitApplication() {
        onQuit()
    }
}

@MainActor
private final class MenuFooterButtonSurface: NSVisualEffectView {
    init() {
        super.init(frame: .zero)
        material = .popover
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func install(_ button: NSButton) {
        button.translatesAutoresizingMaskIntoConstraints = false
        addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: leadingAnchor),
            button.trailingAnchor.constraint(equalTo: trailingAnchor),
            button.topAnchor.constraint(equalTo: topAnchor),
            button.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }
}
