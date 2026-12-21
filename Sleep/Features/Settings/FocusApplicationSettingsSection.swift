import Cocoa

@MainActor
private final class FocusApplicationButton: NSButton {
    let focusIndex: Int
    var onMove: (@MainActor (Int) -> Void)?

    init(index: Int, image: NSImage, target: AnyObject, action: Selector) {
        focusIndex = index
        super.init(frame: .zero)
        self.image = image
        self.target = target
        self.action = action
        focusRingType = .none
        refusesFirstResponder = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 49:
            performClick(nil)
        case 123, 126:
            onMove?(-1)
        case 124, 125:
            onMove?(1)
        default:
            super.keyDown(with: event)
        }
    }

    override func becomeFirstResponder() -> Bool {
        let becameFirstResponder = super.becomeFirstResponder()
        needsDisplay = true
        return becameFirstResponder
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        needsDisplay = true
        return resigned
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard window?.firstResponder === self else { return }
        let focusRect = bounds.insetBy(dx: 1.0, dy: 1.0)
        let path = NSBezierPath(roundedRect: focusRect, xRadius: 6.0, yRadius: 6.0)
        NSColor.white.withAlphaComponent(0.92).setStroke()
        path.lineWidth = 1.5
        path.stroke()
    }
}

@MainActor
struct FocusApplicationOption {
    let target: FocusApplicationTarget
    let icon: NSImage
}

@MainActor
protocol FocusApplicationProviding {
    func availableApplications() -> [FocusApplicationOption]
}

@MainActor
final class RunningFocusApplicationProvider: FocusApplicationProviding {
    private let workspace: NSWorkspace
    private let maximumApplicationCount: Int

    init(workspace: NSWorkspace = .shared, maximumApplicationCount: Int = 6) {
        self.workspace = workspace
        self.maximumApplicationCount = maximumApplicationCount
    }

    func availableApplications() -> [FocusApplicationOption] {
        let dopplerURL = URL(fileURLWithPath: "/Applications/Doppler/Doppler.app")
        let instancesPath = DopplerFocusApplicationProvider.instancesURL.standardizedFileURL.path
        let running = workspace.runningApplications
        var options: [FocusApplicationOption] = []
        if let instance = running.first(where: { app in
            guard let path = app.bundleURL?.path, app.bundleIdentifier != nil else { return false }
            return FocusApplicationTarget.isDopplerInstanceApplication(path, under: instancesPath)
        }), let id = instance.bundleIdentifier, let path = instance.bundleURL?.path {
            let target = FocusApplicationTarget(
                bundleIdentifier: id, displayName: "Doppler", applicationPaths: [path],
                dopplerInstanceApplicationsRootPath: instancesPath
            )
            options.append(FocusApplicationOption(target: target, icon: workspace.icon(forFile: dopplerURL.path)))
        }

        let frontmost = workspace.frontmostApplication
        let remainingLimit = max(0, maximumApplicationCount - options.count)
        let otherOptions: [FocusApplicationOption] = running
            .filter { application in
                guard application.activationPolicy == .regular,
                      let bundleIdentifier = application.bundleIdentifier,
                      bundleIdentifier != Bundle.main.bundleIdentifier,
                      bundleIdentifier != "ai.dopler.menubar" else {
                    return false
                }
                return application.bundleURL?.path.hasPrefix(instancesPath + "/") != true
            }
            .sorted { first, second in
                if first != second {
                    if first == frontmost { return true }
                    if second == frontmost { return false }
                }
                return first.localizedName ?? "" < second.localizedName ?? ""
            }
            .prefix(remainingLimit)
            .compactMap { (application: NSRunningApplication) -> FocusApplicationOption? in
                guard let bundleIdentifier = application.bundleIdentifier else { return nil }
                return FocusApplicationOption(
                    target: FocusApplicationTarget(
                        bundleIdentifier: bundleIdentifier,
                        displayName: application.localizedName ?? bundleIdentifier
                    ),
                    icon: application.icon
                        ?? NSImage(systemSymbolName: "app", accessibilityDescription: application.localizedName)
                        ?? NSImage()
                )
            }
        options.append(contentsOf: otherOptions)
        return options
    }
}

@MainActor
final class FocusApplicationSettingsSection: NSStackView {
    private let store: any FocusApplicationTargetStoring
    private let energySettings: any FocusEnergySettingsStoring
    private let provider: any FocusApplicationProviding
    private let applicationButtons = NSStackView()
    private let detailLabel = SleepSettingsSectionLayout.makeSecondaryLabel()
    private let hideOtherApplicationsToggle = CompactToggleSwitch()
    private var targetsByButton: [ObjectIdentifier: FocusApplicationTarget] = [:]
    private var applicationButtonList: [FocusApplicationButton] = []
    private var hasInstalledInitialFocus = false

    var onSelectionChange: (@MainActor (FocusApplicationTarget?) -> Void)?
    var onEnergySettingsChange: (@MainActor () -> Void)?

    init(
        store: any FocusApplicationTargetStoring,
        energySettings: any FocusEnergySettingsStoring,
        provider: any FocusApplicationProviding = RunningFocusApplicationProvider()
    ) {
        self.store = store
        self.energySettings = energySettings
        self.provider = provider
        super.init(frame: .zero)
        buildLayout()
        reload()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else {
            hasInstalledInitialFocus = false
            return
        }
        guard !hasInstalledInitialFocus else { return }
        hasInstalledInitialFocus = true
        DispatchQueue.main.async { [weak self] in
            self?.focusFirstApplication()
        }
    }

    func reload() {
        let options = provider.availableApplications()
        rebuildApplicationButtons(options)
        hideOtherApplicationsToggle.state = energySettings.hidesOtherApplications ? .on : .off
        if let selectedTarget = store.selectedTarget {
            detailLabel.stringValue = String(
                format: SleepSettingsStrings.focusApplicationSelected,
                selectedTarget.displayName
            )
            detailLabel.isHidden = false
        } else {
            // The selected app is represented by its icon. Until one is
            // selected, keep this section compact instead of repeating an
            // instructional sentence below its heading.
            detailLabel.stringValue = ""
            detailLabel.isHidden = true
        }
    }

    private func buildLayout() {
        orientation = .vertical
        alignment = .leading
        spacing = 8

        let title = NSTextField(labelWithString: SleepSettingsStrings.focusApplicationTitle)
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        addArrangedSubview(title)

        detailLabel.maximumNumberOfLines = 2
        addArrangedSubview(detailLabel)
        detailLabel.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        applicationButtons.orientation = .horizontal
        applicationButtons.alignment = .centerY
        applicationButtons.spacing = 8
        addArrangedSubview(applicationButtons)

        hideOtherApplicationsToggle.target = self
        hideOtherApplicationsToggle.action = #selector(hideOtherApplicationsChanged)
        hideOtherApplicationsToggle.setAccessibilityLabel(SleepSettingsStrings.focusHideOtherApplications)
        let hideOtherApplicationsLabel = NSTextField(
            labelWithString: SleepSettingsStrings.focusHideOtherApplications
        )
        hideOtherApplicationsLabel.font = .systemFont(ofSize: 12, weight: .medium)
        hideOtherApplicationsLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let hideOtherApplicationsRow = NSStackView(
            views: [hideOtherApplicationsLabel, hideOtherApplicationsToggle]
        )
        hideOtherApplicationsRow.orientation = .horizontal
        hideOtherApplicationsRow.alignment = .centerY
        hideOtherApplicationsRow.distribution = .fill
        addArrangedSubview(hideOtherApplicationsRow)
        hideOtherApplicationsRow.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
    }

    private func rebuildApplicationButtons(_ options: [FocusApplicationOption]) {
        applicationButtons.arrangedSubviews.forEach {
            applicationButtons.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        targetsByButton.removeAll()
        applicationButtonList.removeAll()

        for (index, option) in options.enumerated() {
            let button = FocusApplicationButton(
                index: index,
                image: option.icon,
                target: self,
                action: #selector(applicationSelected(_:))
            )
            button.bezelStyle = .texturedRounded
            button.imageScaling = .scaleProportionallyUpOrDown
            button.toolTip = option.target.displayName
            button.setAccessibilityLabel(option.target.displayName)
            button.state = option.target.representsSameFocusGroup(as: store.selectedTarget) ? .on : .off
            button.contentTintColor = button.state == .on ? .controlAccentColor : nil
            button.widthAnchor.constraint(equalToConstant: 32).isActive = true
            button.heightAnchor.constraint(equalToConstant: 32).isActive = true
            button.onMove = { [weak self] delta in
                self?.moveApplicationFocus(from: index, by: delta)
            }
            targetsByButton[ObjectIdentifier(button)] = option.target
            applicationButtonList.append(button)
            applicationButtons.addArrangedSubview(button)
        }
    }

    @objc private func applicationSelected(_ sender: NSButton) {
        guard let target = targetsByButton[ObjectIdentifier(sender)] else { return }
        let selectedTarget = store.selectedTarget
        store.selectedTarget = target.representsSameFocusGroup(as: selectedTarget) ? nil : target
        reload()
        focusButton(matching: store.selectedTarget)
        onSelectionChange?(store.selectedTarget)
    }

    private func focusFirstApplication() {
        guard let firstButton = applicationButtonList.first else { return }
        window?.makeFirstResponder(firstButton)
    }

    private func focusButton(matching target: FocusApplicationTarget?) {
        let button = target.flatMap { target in
            applicationButtonList.first {
                targetsByButton[ObjectIdentifier($0)]?.representsSameFocusGroup(as: target) == true
            }
        } ?? applicationButtonList.first
        guard let button else { return }
        DispatchQueue.main.async { [weak self, weak button] in
            guard let self, let button else { return }
            self.window?.makeFirstResponder(button)
        }
    }

    private func moveApplicationFocus(from index: Int, by delta: Int) {
        guard !applicationButtonList.isEmpty else { return }
        let nextIndex = min(max(index + delta, 0), applicationButtonList.count - 1)
        window?.makeFirstResponder(applicationButtonList[nextIndex])
    }

    @objc private func hideOtherApplicationsChanged() {
        energySettings.hidesOtherApplications = hideOtherApplicationsToggle.state == .on
        onEnergySettingsChange?()
    }
}
