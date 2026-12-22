import AppKit
import ApplicationServices
import Foundation
import OSLog

/// Docks Sleep's interaction onto the macOS system Focus menu-bar icon:
/// scrolling on Focus toggles sleep policy; when system sleep is disabled
/// (`.preventSystemSleep`), a tiny sun badge appears in the top-right hollow
/// of the Focus moon and opens Sleep's settings menu directly.
@MainActor
final class FocusMenuBarDockController {
    var onDockStateChanged: (@MainActor (Bool) -> Void)?
    var onTogglePolicy: (@MainActor () -> Void)?
    var onOpenMenu: (@MainActor (FocusMenuBarBadgeView.ClickPresentation, NSView) -> Void)?
    var isMenuOpen: @MainActor () -> Bool = { false }

    private(set) var isDocked = false
    private var hasEverDocked = false
    private var currentPolicy: SleepPolicy?
    private var currentFocusAXRect: CGRect?
    private var currentFocusAppKitRect: CGRect?
    private var pendingSlotRect: CGRect?
    private var pendingSince: Date = .distantPast
    private var pendingConfirmTicks = 0
    private var revealGeneration = 0
    private var isHidingBadge = false
    private var panel: FocusMenuBarDockPanel?
    private var badgeView: FocusMenuBarBadgeView?
    nonisolated(unsafe) private var pollTimer: Timer?
    nonisolated(unsafe) private var globalScrollMonitor: Any?
    nonisolated(unsafe) private var workspaceObservers: [NSObjectProtocol] = []
    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?
    nonisolated(unsafe) private var appearanceObserver: NSObjectProtocol?
    private var scrollRecognizer = SleepStatusItemScrollRecognizer(activationDistance: 10)
    private var probeInFlight = false
    private var missingAnchorTicks = 0
    private var didPromptForAccessibility = false
    private var lastLoggedState: String?
    private let logger = Logger(subsystem: "io.github.sadowy0.sleep", category: "FocusDock")

    private static let pollInterval: TimeInterval = 0.18
    private static let revealSettleDelay: TimeInterval = 0.26
    private static let revealConfirmTicks = 2
    private static let restoreAfterMissingTicks = 55

    var isAccessibilityTrusted: Bool { AXIsProcessTrusted() }

    func promptForAccessibilityIfNeeded(force: Bool = false) {
        guard !AXIsProcessTrusted() else { return }
        guard force || !didPromptForAccessibility else { return }
        didPromptForAccessibility = true
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func openAccessibilitySettings() {
        promptForAccessibilityIfNeeded(force: true)
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    func start() {
        installObservers()
        installScrollMonitor()
        promptForAccessibilityIfNeeded()
        requestProbe()
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.requestProbe() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        if let globalScrollMonitor {
            NSEvent.removeMonitor(globalScrollMonitor)
            self.globalScrollMonitor = nil
        }
        revealGeneration += 1
        hasEverDocked = false
        currentFocusAXRect = nil
        currentFocusAppKitRect = nil
        hideBadgePanel(reason: "stopped")
        setDocked(false)
    }

    deinit {
        pollTimer?.invalidate()
        if let globalScrollMonitor { NSEvent.removeMonitor(globalScrollMonitor) }
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach(center.removeObserver)
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        if let appearanceObserver {
            DistributedNotificationCenter.default().removeObserver(appearanceObserver)
        }
    }

    func updatePolicy(_ policy: SleepPolicy?) {
        let previous = currentPolicy
        currentPolicy = policy
        if FocusMenuBarDockLayout.shouldShowBadge(for: policy) {
            if isDocked, let slot = currentFocusAppKitRect {
                let fade = previous != policy
                showOrPositionBadge(for: slot, revealFadeIn: fade)
            }
        } else if !isMenuOpen() {
            hideBadgePanel(reason: "policyAllowSleep", animated: previous != policy)
        }
    }

    func handleMenuDidClose() {
        badgeView?.isMenuHighlighted = false
        if !FocusMenuBarDockLayout.shouldShowBadge(for: currentPolicy) {
            hideBadgePanel(reason: "menuClosedAllowSleep", animated: true)
        }
    }

    func requestProbe() {
        guard !probeInFlight else { return }
        probeInFlight = true
        Task { @MainActor [weak self] in
            let snapshot = await Task.detached(priority: .utility) {
                FocusMenuBarAnchorTracker.probe()
            }.value
            guard let self else { return }
            self.probeInFlight = false
            self.apply(snapshot)
        }
    }

    private func installObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification
        ]
        workspaceObservers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.requestProbe() }
            }
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.requestProbe() }
        }
        appearanceObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.badgeView?.applyMenuBarAppearance() }
        }
    }

    private func installScrollMonitor() {
        guard globalScrollMonitor == nil else { return }
        globalScrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            MainActor.assumeIsolated { self?.handleScroll(event) }
        }
    }

    private func handleScroll(_ event: NSEvent) {
        guard isDocked, !isMenuOpen(), let focusSlot = currentFocusAppKitRect else {
            scrollRecognizer.reset()
            return
        }
        guard FocusMenuBarDockLayout.scrollHitRect(for: focusSlot).contains(NSEvent.mouseLocation) else {
            scrollRecognizer.reset()
            return
        }
        let dominantDelta = abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX)
            ? event.scrollingDeltaY
            : event.scrollingDeltaX
        guard scrollRecognizer.handle(
            verticalDelta: dominantDelta,
            time: event.timestamp,
            phase: event.phase,
            precise: event.hasPreciseScrollingDeltas,
            momentum: !event.momentumPhase.isEmpty
        ) else { return }
        onTogglePolicy?()
    }

    private func apply(_ snapshot: FocusMenuBarAnchorSnapshot) {
        guard snapshot.hostRunning, snapshot.accessibilityTrusted else {
            hasEverDocked = false
            resetAnchorState()
            setDocked(false)
            logState("standalone host=\(snapshot.hostRunning) axTrusted=\(snapshot.accessibilityTrusted)")
            return
        }
        guard let resolved = selectVisibleSlot(from: snapshot.focusSlotAXRects) else {
            handleMissingAnchor(hostRunning: snapshot.hostRunning, accessibilityTrusted: snapshot.accessibilityTrusted)
            return
        }

        missingAnchorTicks = 0
        let newAXRect = resolved.axRect
        let newAppKitSlot = resolved.slot
        let now = Date()

        if let existingAX = currentFocusAXRect {
            let dx = abs(newAXRect.minX - existingAX.minX)
            let dy = abs(newAXRect.minY - existingAX.minY)
            if dx > 4 || dy > 2 {
                if !isMenuOpen() {
                    hideBadgePanel(reason: "anchorJump")
                }
                currentFocusAXRect = nil
                currentFocusAppKitRect = nil
                beginPendingSettle(newAXRect, now: now)
                return
            }
            pendingSlotRect = nil
            pendingConfirmTicks = 0
            currentFocusAXRect = newAXRect
            currentFocusAppKitRect = newAppKitSlot
            hasEverDocked = true
            setDocked(true)
            if FocusMenuBarDockLayout.shouldShowBadge(for: currentPolicy) {
                showOrPositionBadge(for: newAppKitSlot, revealFadeIn: false)
            }
            return
        }

        if let pending = pendingSlotRect,
           abs(newAXRect.minX - pending.minX) <= 2,
           abs(newAXRect.minY - pending.minY) <= 2 {
            pendingConfirmTicks += 1
        } else {
            beginPendingSettle(newAXRect, now: now)
            return
        }

        guard pendingConfirmTicks >= Self.revealConfirmTicks,
              now.timeIntervalSince(pendingSince) >= Self.revealSettleDelay else {
            return
        }

        pendingSlotRect = nil
        pendingConfirmTicks = 0
        currentFocusAXRect = newAXRect
        currentFocusAppKitRect = newAppKitSlot
        hasEverDocked = true
        setDocked(true)
        if FocusMenuBarDockLayout.shouldShowBadge(for: currentPolicy) {
            showOrPositionBadge(for: newAppKitSlot, revealFadeIn: true)
        } else {
            hideBadgePanel(reason: "dockedAllowSleep")
        }
        logState("docked slot=\(newAppKitSlot) badge=\(FocusMenuBarDockLayout.shouldShowBadge(for: currentPolicy))")
    }

    private func selectVisibleSlot(from axRects: [CGRect]) -> (axRect: CGRect, slot: CGRect)? {
        let visible = axRects.compactMap { axRect -> (axRect: CGRect, slot: CGRect, screen: NSScreen)? in
            guard let resolved = FocusMenuBarDockPanel.screenContaining(axRect: axRect),
                  FocusMenuBarDockLayout.isSlotVisible(focusSlotRect: resolved.slot, axSlotRect: axRect,
                      screenFrame: resolved.screen.frame, auxiliaryTopLeftArea: resolved.screen.auxiliaryTopLeftArea,
                      auxiliaryTopRightArea: resolved.screen.auxiliaryTopRightArea) else { return nil }
            return (axRect, resolved.slot, resolved.screen)
        }
        if let mainScreen = NSScreen.main,
           let onMain = visible.first(where: { $0.screen == mainScreen }) {
            return (onMain.axRect, onMain.slot)
        }
        return visible.first.map { ($0.axRect, $0.slot) }
    }

    private func beginPendingSettle(_ axRect: CGRect, now: Date) {
        pendingSlotRect = axRect
        pendingSince = now
        pendingConfirmTicks = 1
    }

    private func handleMissingAnchor(hostRunning: Bool, accessibilityTrusted: Bool) {
        pendingSlotRect = nil
        pendingConfirmTicks = 0
        currentFocusAXRect = nil
        currentFocusAppKitRect = nil
        missingAnchorTicks += 1
        if !isMenuOpen() { hideBadgePanel(reason: "missingAnchor") }
        if FocusMenuBarDockLayout.missingAnchorAction(hostRunning: hostRunning,
            accessibilityTrusted: accessibilityTrusted, hasEverDocked: hasEverDocked,
            missingAnchorTicks: missingAnchorTicks, restoreAfterMissingTicks: Self.restoreAfterMissingTicks
        ) == .restoreStandalone {
            resetAnchorState()
            setDocked(false)
            logState("standalone missingAnchorRestored")
        }
    }

    private func resetAnchorState() {
        missingAnchorTicks = 0
        currentFocusAXRect = nil
        currentFocusAppKitRect = nil
        pendingSlotRect = nil
        pendingConfirmTicks = 0
        hideBadgePanel(reason: "reset")
    }

    private func setDocked(_ value: Bool) {
        guard isDocked != value else { return }
        isDocked = value
        onDockStateChanged?(value)
    }

    private func hideBadgePanel(reason: String, animated: Bool = false) {
        if animated {
            guard !isHidingBadge, let panel, panel.isVisible, let badgeView else { return }
            isHidingBadge = true
            let generation = revealGeneration + 1
            revealGeneration = generation
            badgeView.animateOut { [weak self] in
                guard let self, self.revealGeneration == generation else { return }
                self.isHidingBadge = false
                self.panel?.alphaValue = 0
                self.panel?.orderOut(nil)
                self.logState("badgeHidden \(reason)")
            }
            return
        }
        revealGeneration += 1
        isHidingBadge = false
        badgeView?.stopAnimation(resetToFull: false)
        let wasVisible = panel?.isVisible == true
        panel?.alphaValue = 0
        panel?.orderOut(nil)
        if wasVisible { logState("badgeHidden \(reason)") }
    }

    private func showOrPositionBadge(for focusSlot: CGRect, revealFadeIn: Bool) {
        let panel = ensurePanel()
        guard let badgeView else { return }
        let frame = FocusMenuBarDockLayout.badgePanelFrame(for: focusSlot)
        badgeView.applyMenuBarAppearance()
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if revealFadeIn || isHidingBadge || !panel.isVisible {
            revealGeneration += 1
            let wasVisible = panel.isVisible
            isHidingBadge = false
            if !wasVisible { badgeView.stopAnimation(resetToFull: false) }
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            badgeView.animateIn()
        } else {
            if panel.alphaValue < 1 { panel.alphaValue = 1 }
            if !panel.isOnActiveSpace { panel.orderFrontRegardless() }
        }
    }

    private func ensurePanel() -> FocusMenuBarDockPanel {
        if let panel { return panel }
        let view = FocusMenuBarBadgeView(
            frame: NSRect(origin: .zero, size: FocusMenuBarDockLayout.badgePanelSize)
        )
        view.onClick = { [weak self] presentation in
            guard let self, let view = self.badgeView else { return }
            view.isMenuHighlighted = true
            self.onOpenMenu?(presentation, view)
        }
        view.onScroll = { [weak self] event in
            self?.handleScroll(event)
        }
        let created = FocusMenuBarDockPanel.make(contentView: view)
        panel = created
        badgeView = view
        return created
    }

    private func logState(_ message: String) {
        guard lastLoggedState != message else { return }
        lastLoggedState = message
        logger.notice("\(message, privacy: .public)")
    }
}
