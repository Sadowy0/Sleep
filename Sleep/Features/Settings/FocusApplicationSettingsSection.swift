import Cocoa

@MainActor
private final class FocusApplicationButton: NSButton {
    let focusIndex: Int
    var onMove: (@MainActor (Int) -> Void)?

    var isSelectedApp = false {
        didSet {
            state = isSelectedApp ? .on : .off
            needsDisplay = true
        }
    }

    init(index: Int, image: NSImage, target: AnyObject, action: Selector) {
        focusIndex = index
        super.init(frame: .zero)
        self.image = image
        self.target = target
        self.action = action
        isBordered = false
        imagePosition = .imageOnly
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
        let cardRect = bounds.insetBy(dx: 0.75, dy: 0.75)
        let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: 7.0, yRadius: 7.0)
        if isSelectedApp {
            NSColor.controlAccentColor.withAlphaComponent(0.24).setFill()
            cardPath.fill()
            NSColor.controlAccentColor.setStroke()
            cardPath.lineWidth = 1.75
            cardPath.stroke()
        } else {
            NSColor.white.withAlphaComponent(0.06).setFill()
            cardPath.fill()
            NSColor.white.withAlphaComponent(0.10).setStroke()
            cardPath.lineWidth = 0.75
            cardPath.stroke()
        }
        if let image {
            let iconRect = bounds.insetBy(dx: 4.5, dy: 4.5)
            image.draw(
                in: iconRect,
                from: .zero,
                operation: .sourceOver,
                fraction: 1.0,
                respectFlipped: true,
                hints: nil
            )
        }
    }
}

@MainActor
struct FocusApplicationOption {
    let target: FocusApplicationTarget
    let icon: NSImage
    let resourceCost: FocusApplicationResourceCost

    init(
        target: FocusApplicationTarget,
        icon: NSImage,
        resourceCost: FocusApplicationResourceCost = .zero
    ) {
        self.target = target
        self.icon = icon
        self.resourceCost = resourceCost
    }
}

@MainActor
protocol FocusApplicationProviding {
    func availableApplications() -> [FocusApplicationOption]
    func availableApplications(selectedTargets: [FocusApplicationTarget]) -> [FocusApplicationOption]
}

extension FocusApplicationProviding {
    func availableApplications(selectedTargets: [FocusApplicationTarget]) -> [FocusApplicationOption] {
        availableApplications()
    }
}

@MainActor
final class RunningFocusApplicationProvider: FocusApplicationProviding {
    private let workspace: NSWorkspace
    private lazy var cachedDopplerIcon: NSImage = workspace.icon(forFile: "/Applications/Doppler/Doppler.app")

    init(workspace: NSWorkspace = .shared) {
        self.workspace = workspace
    }

    func availableApplications() -> [FocusApplicationOption] {
        availableApplications(selectedTargets: [])
    }

    func availableApplications(selectedTargets: [FocusApplicationTarget]) -> [FocusApplicationOption] {
        let dopplerURL = URL(fileURLWithPath: "/Applications/Doppler/Doppler.app")
        let instancesPath = DopplerFocusApplicationProvider.instancesURL.standardizedFileURL.path
        let running = workspace.runningApplications.filter { !$0.isTerminated }
        var options: [FocusApplicationOption] = []

        var dopplerApplications: [String: String] = [:]
        var dopplerCost: FocusApplicationResourceCost = .zero
        for app in running {
            guard let id = app.bundleIdentifier, let rawPath = app.bundleURL?.standardizedFileURL.path else {
                continue
            }
            let isDopplerManager = id == FocusApplicationTarget.dopplerManagerBundleIdentifier
                || rawPath == dopplerURL.standardizedFileURL.path
            if isDopplerManager
                || FocusApplicationTarget.isDopplerInstanceApplication(rawPath, under: instancesPath) {
                dopplerApplications[rawPath] = id
                dopplerCost = dopplerCost + FocusApplicationResourceSampler.measure(
                    rootProcessIdentifier: app.processIdentifier
                )
            }
        }
        if !dopplerApplications.isEmpty {
            let paths = dopplerApplications.keys.sorted()
            var bundleIDSet = Set(dopplerApplications.values)
            bundleIDSet.insert(FocusApplicationTarget.dopplerManagerBundleIdentifier)
            let bundleIDs = bundleIDSet.sorted()
            let primaryID = bundleIDs.contains(FocusApplicationTarget.dopplerManagerBundleIdentifier)
                ? FocusApplicationTarget.dopplerManagerBundleIdentifier
                : (bundleIDs.first ?? FocusApplicationTarget.dopplerManagerBundleIdentifier)
            let target = FocusApplicationTarget(
                bundleIdentifier: primaryID,
                displayName: "Doppler",
                bundleIdentifiers: bundleIDs,
                applicationPaths: paths,
                dopplerInstanceApplicationsRootPath: instancesPath
            )
            options.append(
                FocusApplicationOption(
                    target: target,
                    icon: cachedDopplerIcon,
                    resourceCost: dopplerCost
                )
            )
        }

        let otherOptions: [FocusApplicationOption] = running
            .filter { application in
                guard application.activationPolicy == .regular,
                      let bundleIdentifier = application.bundleIdentifier,
                      bundleIdentifier != Bundle.main.bundleIdentifier,
                      bundleIdentifier != FocusApplicationTarget.dopplerManagerBundleIdentifier else {
                    return false
                }
                let bundlePath = application.bundleURL?.standardizedFileURL.path ?? ""
                if bundlePath.hasPrefix(instancesPath + "/") { return false }
                return !FocusApplicationTarget.isSystemApplication(
                    bundleIdentifier: bundleIdentifier,
                    bundlePath: bundlePath
                )
            }
            .map { application in
                let bundleIdentifier = application.bundleIdentifier ?? ""
                return FocusApplicationOption(
                    target: FocusApplicationTarget(
                        bundleIdentifier: bundleIdentifier,
                        displayName: application.localizedName ?? bundleIdentifier
                    ),
                    icon: application.icon
                        ?? NSImage(systemSymbolName: "app", accessibilityDescription: application.localizedName)
                        ?? NSImage(),
                    resourceCost: FocusApplicationResourceSampler.measure(
                        rootProcessIdentifier: application.processIdentifier
                    )
                )
            }
        options.append(contentsOf: otherOptions)

        return options.sorted { first, second in
            let firstSelected = selectedTargets.contains { $0.representsSameFocusGroup(as: first.target) }
            let secondSelected = selectedTargets.contains { $0.representsSameFocusGroup(as: second.target) }
            if firstSelected != secondSelected { return firstSelected }
            if first.resourceCost != second.resourceCost {
                return first.resourceCost > second.resourceCost
            }
            return first.target.displayName.localizedStandardCompare(second.target.displayName) == .orderedAscending
        }
    }
}

@MainActor
final class FocusApplicationSettingsSection: NSStackView {
    private let store: any FocusApplicationTargetStoring
    private let provider: any FocusApplicationProviding
    private let statusDetail: (@MainActor ([FocusApplicationTarget]) -> String)?
    private let statusTooltip: (@MainActor ([FocusApplicationTarget]) -> String)?
    private let scrollView = FocusHorizontalScrollView()
    private let applicationButtons = NSStackView()
    private let detailLabel = SleepSettingsSectionLayout.makeSecondaryLabel()
    private var targetsByButton: [ObjectIdentifier: FocusApplicationTarget] = [:]
    private var applicationButtonList: [FocusApplicationButton] = []

    var onSelectionChange: (@MainActor ([FocusApplicationTarget]) -> Void)?

    init(
        store: any FocusApplicationTargetStoring,
        provider: any FocusApplicationProviding = RunningFocusApplicationProvider(),
        statusDetail: (@MainActor ([FocusApplicationTarget]) -> String)? = nil,
        statusTooltip: (@MainActor ([FocusApplicationTarget]) -> String)? = nil
    ) {
        self.store = store
        self.provider = provider
        self.statusDetail = statusDetail
        self.statusTooltip = statusTooltip
        super.init(frame: .zero)
        buildLayout()
        reload()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func reload() {
        let selected = store.selectedTargets.filter { !$0.isSystemFocusTarget }
        if selected.count != store.selectedTargets.count {
            store.selectedTargets = selected
        }
        let options = provider.availableApplications(selectedTargets: selected)
        rebuildApplicationButtons(options, selectedTargets: selected)
        refreshStatus()
    }

    func refreshStatus() {
        let selected = store.selectedTargets
        if !selected.isEmpty {
            let names = selected.map(\.displayName).joined(separator: ", ")
            let fallbackFormat = selected.count == 1
                ? SleepSettingsStrings.focusApplicationSelected
                : SleepSettingsStrings.focusApplicationsSelected
            let shortName = selected.count == 1
                ? selected[0].displayName
                : "\(selected[0].displayName) +\(selected.count - 1)"
            detailLabel.stringValue = statusDetail?(selected)
                ?? String(format: SleepSettingsStrings.focusStatusActive, shortName)
            detailLabel.toolTip = statusTooltip?(selected) ?? String(format: fallbackFormat, names)
            detailLabel.isHidden = false
        } else {
            detailLabel.stringValue = ""
            detailLabel.toolTip = nil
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

        detailLabel.font = .systemFont(ofSize: 11.5)
        detailLabel.maximumNumberOfLines = 1
        detailLabel.lineBreakMode = .byTruncatingTail
        detailLabel.usesSingleLineMode = true
        detailLabel.cell?.truncatesLastVisibleLine = true
        addArrangedSubview(detailLabel)
        detailLabel.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

        applicationButtons.orientation = .horizontal
        applicationButtons.alignment = .centerY
        applicationButtons.spacing = 11.2
        applicationButtons.distribution = .gravityAreas
        applicationButtons.translatesAutoresizingMaskIntoConstraints = false

        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.horizontalScrollElasticity = .allowed
        scrollView.verticalScrollElasticity = .none
        scrollView.documentView = applicationButtons
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addArrangedSubview(scrollView)
        scrollView.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        scrollView.heightAnchor.constraint(equalToConstant: 34).isActive = true

        NSLayoutConstraint.activate([
            applicationButtons.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            applicationButtons.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            applicationButtons.heightAnchor.constraint(equalToConstant: 34)
        ])
    }

    private func rebuildApplicationButtons(
        _ options: [FocusApplicationOption],
        selectedTargets: [FocusApplicationTarget]
    ) {
        applicationButtons.arrangedSubviews.forEach {
            applicationButtons.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        targetsByButton.removeAll()
        applicationButtonList.removeAll()
        applicationButtons.spacing = 11.2

        for (index, option) in options.enumerated() {
            let button = FocusApplicationButton(
                index: index,
                image: option.icon,
                target: self,
                action: #selector(applicationSelected(_:))
            )
            button.imageScaling = .scaleProportionallyDown
            button.toolTip = Self.tooltip(for: option)
            button.setAccessibilityLabel(option.target.displayName)
            button.isSelectedApp = selectedTargets.contains {
                $0.representsSameFocusGroup(as: option.target)
            }
            button.widthAnchor.constraint(equalToConstant: 32).isActive = true
            button.heightAnchor.constraint(equalToConstant: 32).isActive = true
            button.onMove = { [weak self] delta in
                self?.moveApplicationFocus(from: index, by: delta)
            }
            targetsByButton[ObjectIdentifier(button)] = option.target
            applicationButtonList.append(button)
            applicationButtons.addArrangedSubview(button)
        }
        applicationButtons.layoutSubtreeIfNeeded()
        applicationButtons.setFrameSize(applicationButtons.fittingSize)
    }

    @objc private func applicationSelected(_ sender: NSButton) {
        guard let target = targetsByButton[ObjectIdentifier(sender)] else { return }
        var updated = store.selectedTargets
        if let existingIndex = updated.firstIndex(where: { $0.representsSameFocusGroup(as: target) }) {
            updated.remove(at: existingIndex)
        } else {
            updated.append(target)
        }
        store.selectedTargets = updated
        reload()
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        onSelectionChange?(store.selectedTargets)
    }

    private static func tooltip(for option: FocusApplicationOption) -> String {
        let watts = option.resourceCost.averageWatts
        guard watts > 0 else { return option.target.displayName }
        let formatted = watts < 0.01 ? "<0.01 W" : String(format: "%.2f W", watts)
        return "\(option.target.displayName) (\(formatted))"
    }

    private func moveApplicationFocus(from index: Int, by delta: Int) {
        guard !applicationButtonList.isEmpty else { return }
        let nextIndex = min(max(index + delta, 0), applicationButtonList.count - 1)
        let button = applicationButtonList[nextIndex]
        applicationButtons.scrollToVisible(button.frame)
        window?.makeFirstResponder(button)
    }
}
