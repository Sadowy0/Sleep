import AppKit
import ApplicationServices
import Foundation
import OSLog
import QuartzCore

/// Docks Sleep's interaction onto the macOS system Focus menu-bar icon:
/// scrolling on Focus toggles sleep policy; when system sleep is disabled
/// (`.preventSystemSleep`), a compact lightning bolt badge (or clock badge
/// when Daily Schedule is on) appears in the top-right hollow of the Focus moon.
@MainActor
final class FocusMenuBarDockController {
    var onDockStateChanged: (@MainActor (Bool) -> Void)?
    var onTogglePolicy: (@MainActor () -> Void)?
    var onOpenMenu: (@MainActor (FocusMenuBarBadgeView.ClickPresentation, NSView) -> Void)?
    var isMenuOpen: @MainActor () -> Bool = { false }

    private(set) var isDocked = false
    private(set) var isFocusDatabaseAccessDenied = false
    private(set) var currentPlacement: SleepMenuBarBadgePlacement = SleepMenuBarBadgePlacement.load()
    private(set) var isIndicatorEnabled: Bool = SleepMenuBarBadgePlacement.loadEnabled()
    private(set) var currentIndicatorColor: SleepMenuBarBadgeColor = SleepMenuBarBadgeColor.load()
    var anchorView: NSView? { badgeView }
    private var didReportStandaloneFallback = false
    private var lastGlyphLogKey: String?
    private var hasEverDocked = false
    private var currentPolicy: SleepPolicy?
    private var isScheduleEnabled = false
    private var isPollingPaused = false
    private var isStopped = false
    private var currentFocusAXRect: CGRect?
    private var currentFocusAppKitRect: CGRect?
    private var currentFocusGlyph: FocusMenuBarGlyph = .unknown
    private var currentFocusSymbolName: String?
    private var panelOffSpaceSince: Date?
    private var lastPanelRecreateAt: Date = .distantPast
    private var pendingSlotRect: CGRect?
    private var pendingSince: Date = .distantPast
    private var pendingConfirmTicks = 0
    private var revealGeneration = 0
    private var isHidingBadge = false
    private var panel: FocusMenuBarDockPanel?
    private var badgeView: FocusMenuBarBadgeView?
    private var cachedMenuBarAppearance: NSAppearance?
    private let powerMonitor = SystemFocusPowerMonitor()
    private let batteryWatcher = BatteryPercentageWatcher()
    private var batteryIsPluggedIn = true
    private var batteryShowsPercentage = FocusMenuBarDockLayout.showsBatteryPercentage()
    private var lastAppliedBatteryPlacement: BatteryBoltPlacement?
    nonisolated(unsafe) private var pollTimer: Timer?
    private let probeQueue = DispatchQueue(label: "io.github.sadowy0.sleep.focus-dock-probe", qos: .background)
    nonisolated(unsafe) private var globalScrollMonitor: Any?
    nonisolated(unsafe) private var workspaceObservers: [NSObjectProtocol] = []
    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?
    nonisolated(unsafe) private var appearanceObserver: NSObjectProtocol?
    nonisolated(unsafe) private var focusObservers: [NSObjectProtocol] = []
    private var scrollRecognizer = SleepStatusItemScrollRecognizer(activationDistance: 10)
    private var probeInFlight = false
    private var missingAnchorTicks = 0
    private var didPromptForAccessibility = false
    private var lastLoggedState: String?
    private let logger = Logger(subsystem: "io.github.sadowy0.sleep", category: "FocusDock")

    private static let settlePollInterval: TimeInterval = 0.18
    private static let idleDockedPollInterval: TimeInterval = 1.5
    private static let missingPollInterval: TimeInterval = 0.6
    private static let revealSettleDelay: TimeInterval = 0.26
    private static let revealConfirmTicks = 2
    private static let restoreAfterMissingTicks = 17

    var isAccessibilityTrusted: Bool { AXIsProcessTrusted() }

    func promptForAccessibilityIfNeeded(force: Bool = false) {
        guard !AXIsProcessTrusted(), force || !didPromptForAccessibility else { return }
        didPromptForAccessibility = true
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }
    func openAccessibilitySettings() {
        promptForAccessibilityIfNeeded(force: true)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
    func start() {
        isStopped = false; isPollingPaused = false
        batteryIsPluggedIn = powerMonitor.currentStatus().source != .battery
        powerMonitor.start { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let nextPlugged = self.powerMonitor.currentStatus().source != .battery
                guard nextPlugged != self.batteryIsPluggedIn else { return }
                self.batteryIsPluggedIn = nextPlugged
                if self.currentPlacement == .battery, let slot = self.currentFocusAppKitRect, let style = self.activeBadgeStyle() {
                    self.showOrPositionBadge(for: slot, style: style, revealFadeIn: false)
                }
            }
        }
        installObservers(); installScrollMonitor(); promptForAccessibilityIfNeeded()
        batteryShowsPercentage = FocusMenuBarDockLayout.showsBatteryPercentage()
        requestProbe(); scheduleNextProbe(); syncBatteryWatcher()
    }
    private func scheduleNextProbe() {
        pollTimer?.invalidate()
        guard !isStopped, !isPollingPaused else { pollTimer = nil; return }
        let interval = pendingSlotRect != nil ? Self.settlePollInterval : (currentFocusAXRect != nil ? Self.idleDockedPollInterval : Self.missingPollInterval)
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in Task { @MainActor in self?.requestProbe() } }
        timer.tolerance = interval * 0.25; RunLoop.main.add(timer, forMode: .common); pollTimer = timer
    }
    func stop() {
        isStopped = true; pollTimer?.invalidate(); pollTimer = nil; powerMonitor.stop(); batteryWatcher.stop()
        if let globalScrollMonitor { NSEvent.removeMonitor(globalScrollMonitor); self.globalScrollMonitor = nil }
        revealGeneration += 1; hasEverDocked = false; currentFocusAXRect = nil; currentFocusAppKitRect = nil
        lastAppliedBatteryPlacement = nil; hideBadgePanel(reason: "stopped"); setDocked(false)
    }
    deinit {
        pollTimer?.invalidate()
        if let globalScrollMonitor { NSEvent.removeMonitor(globalScrollMonitor) }
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        if let appearanceObserver { DistributedNotificationCenter.default().removeObserver(appearanceObserver) }
        focusObservers.forEach(DistributedNotificationCenter.default().removeObserver)
    }

    func updatePolicy(_ policy: SleepPolicy?) { let previous = currentPolicy; currentPolicy = policy; syncBadge(animated: previous != policy) }
    func updateScheduleEnabled(_ enabled: Bool) { guard isScheduleEnabled != enabled else { return }; isScheduleEnabled = enabled; syncBadge(animated: true) }
    func updatePlacement(_ newPlacement: SleepMenuBarBadgePlacement) {
        guard currentPlacement != newPlacement else { return }
        currentPlacement = newPlacement; UserDefaults.standard.set(newPlacement.rawValue, forKey: SleepMenuBarBadgePlacement.defaultsKey)
        FocusMenuBarAnchorTracker.invalidateAnchorCache(); resetAnchorState(); badgeView?.setPlacement(newPlacement); syncBatteryWatcher(); requestProbe()
    }
    func updateIndicatorEnabled(_ enabled: Bool) {
        guard isIndicatorEnabled != enabled else { return }
        isIndicatorEnabled = enabled; UserDefaults.standard.set(enabled, forKey: SleepMenuBarBadgePlacement.enabledDefaultsKey)
        syncBadge(animated: true)
    }
    func updateIndicatorColor(_ color: SleepMenuBarBadgeColor) {
        guard currentIndicatorColor != color else { return }
        currentIndicatorColor = color; UserDefaults.standard.set(color.rawValue, forKey: SleepMenuBarBadgeColor.defaultsKey)
        badgeView?.setIndicatorColor(color); lastAppliedBatteryPlacement = nil; syncBadge(animated: false)
    }
    private func activeBadgeStyle() -> FocusMenuBarBadgeStyle? {
        FocusMenuBarDockLayout.badgeStyle(for: currentPolicy, scheduleEnabled: isScheduleEnabled, placement: currentPlacement, indicatorEnabled: isIndicatorEnabled)
    }
    private func syncBatteryWatcher() {
        guard !isStopped, !isPollingPaused, isDocked, currentPlacement == .battery, activeBadgeStyle() != nil else { batteryWatcher.stop(); return }
        batteryWatcher.start { [weak self] shows in
            Task { @MainActor in
                guard let self, shows != self.batteryShowsPercentage else { return }
                self.batteryShowsPercentage = shows
                if self.currentPlacement == .battery, let slot = self.currentFocusAppKitRect, let style = self.activeBadgeStyle() {
                    self.showOrPositionBadge(for: slot, style: style, revealFadeIn: false)
                }
                self.requestProbe()
            }
        }
    }
    private func syncBadge(animated: Bool) {
        if let desiredStyle = activeBadgeStyle() {
            if isDocked, let slot = currentFocusAppKitRect { showOrPositionBadge(for: slot, style: desiredStyle, revealFadeIn: animated && panel?.isVisible != true) }
            else { badgeView?.setPlacement(currentPlacement); badgeView?.setStyle(desiredStyle, policy: currentPolicy, animated: false) }
        } else if isDocked, let slot = currentFocusAppKitRect {
            showHitTargetPanel(for: slot)
        } else if !isMenuOpen() { hideBadgePanel(reason: "policyAllowSleep", animated: animated) }
        syncBatteryWatcher()
    }
    func handleMenuDidClose() {
        badgeView?.isMenuHighlighted = false
        if activeBadgeStyle() == nil, isDocked, let slot = currentFocusAppKitRect { showHitTargetPanel(for: slot) }
        else if activeBadgeStyle() == nil { hideBadgePanel(reason: "menuClosedAllowSleep", animated: true) }
    }
    func requestProbe() {
        guard !probeInFlight, !isStopped, !isPollingPaused else { return }
        probeInFlight = true; let placement = currentPlacement
        probeQueue.async { [weak self] in
            let snapshot = FocusMenuBarAnchorTracker.probe(placement: placement)
            DispatchQueue.main.async {
                guard let self, !self.isStopped else { return }
                self.probeInFlight = false; self.apply(snapshot); self.scheduleNextProbe()
            }
        }
    }

    private func installObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let wakeNames: [Notification.Name] = [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification]
        workspaceObservers = wakeNames.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in FocusMenuBarAnchorTracker.invalidateDatabaseCache(); self?.isPollingPaused = false; self?.syncBatteryWatcher(); self?.requestProbe() }
            }
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in guard let self else { return }; self.isPollingPaused = true; self.pollTimer?.invalidate(); self.pollTimer = nil; self.batteryWatcher.stop(); self.hideBadgePanel(reason: "systemInactive") }
            })
        }
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.requestProbe() } }
        let distributed = DistributedNotificationCenter.default()
        appearanceObserver = distributed.addObserver(forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in guard let self else { return }; self.cachedMenuBarAppearance = FocusMenuBarDockPanel.currentMenuBarAppearance(); self.badgeView?.applyMenuBarAppearance(self.cachedMenuBarAppearance) }
        }
        focusObservers = ["_NSDoNotDisturbEnabledNotification", "_NSDoNotDisturbDisabledNotification"].map { raw in
            distributed.addObserver(forName: Notification.Name(raw), object: nil, queue: .main) { [weak self] _ in Task { @MainActor in FocusMenuBarAnchorTracker.invalidateDatabaseCache(); self?.requestProbe() } }
        }
    }

    private func installScrollMonitor() {
        guard globalScrollMonitor == nil else { return }
        globalScrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            MainActor.assumeIsolated { self?.handleScroll(event) }
        }
    }
    private func handleScroll(_ event: NSEvent) {
        guard !isMenuOpen(), let anchorSlot = currentFocusAppKitRect, isDocked else {
            scrollRecognizer.reset(); return
        }
        let hitRect: CGRect
        if currentPlacement == .battery {
            hitRect = FocusMenuBarDockLayout.batteryScrollHitRect(for: anchorSlot)
        } else {
            let offset = FocusMenuBarGlyphPlacement.offset(for: currentFocusSymbolName, fallbackGlyph: currentFocusGlyph)
            hitRect = FocusMenuBarDockLayout.scrollHitRect(for: anchorSlot, offset: offset)
        }
        guard hitRect.contains(NSEvent.mouseLocation) else {
            scrollRecognizer.reset(); return
        }
        let dominantDelta = abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX) ? event.scrollingDeltaY : event.scrollingDeltaX
        guard scrollRecognizer.handle(verticalDelta: dominantDelta, time: event.timestamp, phase: event.phase,
            precise: event.hasPreciseScrollingDeltas, momentum: !event.momentumPhase.isEmpty) else { return }
        onTogglePolicy?()
    }
    private func apply(_ snapshot: FocusMenuBarAnchorSnapshot) {
        guard snapshot.placement == currentPlacement else { return }
        if currentPlacement == .focus {
            isFocusDatabaseAccessDenied = snapshot.focusDatabaseAccessDenied
            let fallback = UserDefaults.standard.string(forKey: FocusMenuBarGlyphPreference.key)
            currentFocusGlyph = FocusMenuBarGlyphPreference.resolve(snapshot.glyph, fallback: fallback)
            currentFocusSymbolName = (snapshot.glyph == .unknown && snapshot.detectedSymbolName != nil) ? snapshot.detectedSymbolName : (snapshot.glyph != .unknown ? snapshot.glyph.rawValue : nil)
            let offset = FocusMenuBarGlyphPlacement.offset(for: currentFocusSymbolName, fallbackGlyph: currentFocusGlyph)
            let glyphKey = "\(currentFocusSymbolName ?? "unknown")|\(snapshot.focusDatabaseStatus)|\(offset.x),\(offset.y)"
            if lastGlyphLogKey != glyphKey {
                lastGlyphLogKey = glyphKey
                logger.notice("focusGlyph symbol=\(self.currentFocusSymbolName ?? "unknown", privacy: .public) offset=(\(offset.x, privacy: .public),\(offset.y, privacy: .public)) db=\(snapshot.focusDatabaseStatus, privacy: .public) denied=\(snapshot.focusDatabaseAccessDenied, privacy: .public)")
            }
        }
        guard snapshot.hostRunning, snapshot.accessibilityTrusted else {
            hasEverDocked = false; resetAnchorState(); reportStandaloneFallback()
            logState("standalone host=\(snapshot.hostRunning) axTrusted=\(snapshot.accessibilityTrusted)")
            return
        }
        guard let resolved = selectVisibleSlot(from: snapshot.focusSlotAXRects) else {
            handleMissingAnchor(hostRunning: snapshot.hostRunning, accessibilityTrusted: snapshot.accessibilityTrusted); return
        }
        let primaryHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height ?? NSScreen.main?.frame.height ?? 0
        guard FocusMenuBarDockLayout.isMenuBarVisible(on: resolved.screen.frame, menuBarAXRects: snapshot.onScreenMenuBarAXRects, primaryScreenHeight: primaryHeight) else {
            missingAnchorTicks = 0; pendingSlotRect = nil; pendingConfirmTicks = 0
            currentFocusAXRect = nil; currentFocusAppKitRect = nil
            if !isMenuOpen() { hideBadgePanel(reason: "menuBarHidden") }
            return
        }
        missingAnchorTicks = 0
        let newAXRect = resolved.axRect, newAppKitSlot = resolved.slot, now = Date()
        if let existingAX = currentFocusAXRect {
            if abs(newAXRect.minX - existingAX.minX) > 4 || abs(newAXRect.minY - existingAX.minY) > 2 {
                if !isMenuOpen() { hideBadgePanel(reason: "anchorJump") }
                currentFocusAXRect = nil; currentFocusAppKitRect = nil; beginPendingSettle(newAXRect, now: now); return
            }
            pendingSlotRect = nil; pendingConfirmTicks = 0
            currentFocusAXRect = newAXRect; currentFocusAppKitRect = newAppKitSlot; hasEverDocked = true; setDocked(true)
            if let style = activeBadgeStyle() { showOrPositionBadge(for: newAppKitSlot, style: style, revealFadeIn: false) }
            else { showHitTargetPanel(for: newAppKitSlot) }
            return
        }
        if let pending = pendingSlotRect, abs(newAXRect.minX - pending.minX) <= 2, abs(newAXRect.minY - pending.minY) <= 2 {
            pendingConfirmTicks += 1
        } else { beginPendingSettle(newAXRect, now: now); return }
        guard pendingConfirmTicks >= Self.revealConfirmTicks, now.timeIntervalSince(pendingSince) >= Self.revealSettleDelay else { return }
        pendingSlotRect = nil; pendingConfirmTicks = 0
        currentFocusAXRect = newAXRect; currentFocusAppKitRect = newAppKitSlot; hasEverDocked = true; setDocked(true)
        if let style = activeBadgeStyle() { showOrPositionBadge(for: newAppKitSlot, style: style, revealFadeIn: true) }
        else { showHitTargetPanel(for: newAppKitSlot) }
        logState("docked placement=\(currentPlacement.rawValue) slot=\(newAppKitSlot) badge=\(activeBadgeStyle() != nil)")
    }

    private func selectVisibleSlot(from axRects: [CGRect]) -> (axRect: CGRect, slot: CGRect, screen: NSScreen)? {
        let visible = axRects.compactMap { axRect -> (axRect: CGRect, slot: CGRect, screen: NSScreen)? in
            guard let resolved = FocusMenuBarDockPanel.screenContaining(axRect: axRect),
                  FocusMenuBarDockLayout.isSlotVisible(focusSlotRect: resolved.slot, axSlotRect: axRect,
                      screenFrame: resolved.screen.frame, auxiliaryTopLeftArea: resolved.screen.auxiliaryTopLeftArea,
                      auxiliaryTopRightArea: resolved.screen.auxiliaryTopRightArea) else { return nil }
            return (axRect, resolved.slot, resolved.screen)
        }
        return visible.first(where: { $0.screen == NSScreen.main }) ?? visible.first
    }
    private func beginPendingSettle(_ axRect: CGRect, now: Date) {
        pendingSlotRect = axRect; pendingSince = now; pendingConfirmTicks = 1
    }
    private func handleMissingAnchor(hostRunning: Bool, accessibilityTrusted: Bool) {
        pendingSlotRect = nil; pendingConfirmTicks = 0; currentFocusAXRect = nil; currentFocusAppKitRect = nil
        missingAnchorTicks += 1
        if !isMenuOpen() { hideBadgePanel(reason: "missingAnchor") }
        if FocusMenuBarDockLayout.missingAnchorAction(hostRunning: hostRunning, accessibilityTrusted: accessibilityTrusted,
            hasEverDocked: hasEverDocked, missingAnchorTicks: missingAnchorTicks, restoreAfterMissingTicks: Self.restoreAfterMissingTicks
        ) == .restoreStandalone {
            resetAnchorState(); reportStandaloneFallback(); logState("standalone missingAnchorRestored")
        }
    }
    private func resetAnchorState() {
        missingAnchorTicks = 0; currentFocusAXRect = nil; currentFocusAppKitRect = nil
        pendingSlotRect = nil; pendingConfirmTicks = 0; hideBadgePanel(reason: "reset")
    }
    private func reportStandaloneFallback() {
        isDocked = false; syncBatteryWatcher()
        if !didReportStandaloneFallback { didReportStandaloneFallback = true; onDockStateChanged?(false) }
    }
    private func setDocked(_ value: Bool) {
        if value { didReportStandaloneFallback = false }
        guard isDocked != value else { return }; isDocked = value; syncBatteryWatcher(); onDockStateChanged?(value)
    }
    private func hideBadgePanel(reason: String, animated: Bool = false) {
        lastAppliedBatteryPlacement = nil; revealGeneration += 1; isHidingBadge = false
        if currentPlacement == .battery { badgeView?.stopBatteryPulse() } else { badgeView?.stopAnimation(resetToFull: false) }
        let wasVisible = panel?.isVisible == true; panel?.alphaValue = 0; panel?.orderOut(nil)
        if wasVisible { logState("badgeHidden \(reason)") }
    }
    private func showHitTargetPanel(for anchorSlot: CGRect) {
        let panel = self.panel ?? ensurePanel(); guard let badgeView else { return }
        lastAppliedBatteryPlacement = nil; revealGeneration += 1; isHidingBadge = false
        badgeView.setPlacement(currentPlacement); badgeView.setHitTargetOnly(true)
        let frame = currentPlacement == .battery
            ? FocusMenuBarDockLayout.batteryBoltPlacement(for: anchorSlot, isPluggedIn: powerMonitor.currentStatus().source != .battery, showsPercentage: FocusMenuBarDockLayout.showsBatteryPercentage()).panelFrame
            : FocusMenuBarDockLayout.badgePanelFrame(for: anchorSlot, offset: FocusMenuBarGlyphPlacement.offset(for: currentFocusSymbolName, fallbackGlyph: currentFocusGlyph))
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if panel.frame != frame { panel.setFrame(frame, display: false) }
        if panel.alphaValue < 1 { panel.alphaValue = 1 }
        if !panel.isVisible || !panel.isOnActiveSpace { panel.orderFrontRegardless() }
        CATransaction.commit(); CATransaction.flush()
    }
    private func showOrPositionBadge(for anchorSlot: CGRect, style: FocusMenuBarBadgeStyle, revealFadeIn: Bool) {
        var existing = panel
        if let current = existing, current.isVisible, !current.isOnActiveSpace {
            if let next = FocusMenuBarDockPanel.recreateIfStuck(current, offSpaceSince: &panelOffSpaceSince, lastRecreateAt: &lastPanelRecreateAt) { existing = next }
        } else { panelOffSpaceSince = nil }
        let panel = existing ?? ensurePanel(); guard let badgeView else { return }
        badgeView.setPlacement(currentPlacement); badgeView.setIndicatorColor(currentIndicatorColor); badgeView.setHitTargetOnly(false)
        if cachedMenuBarAppearance == nil { cachedMenuBarAppearance = FocusMenuBarDockPanel.currentMenuBarAppearance() }
        badgeView.applyMenuBarAppearance(cachedMenuBarAppearance)
        if currentPlacement == .battery {
            batteryIsPluggedIn = powerMonitor.currentStatus().source != .battery
            batteryShowsPercentage = FocusMenuBarDockLayout.showsBatteryPercentage()
            let placement = FocusMenuBarDockLayout.batteryBoltPlacement(for: anchorSlot, isPluggedIn: batteryIsPluggedIn, showsPercentage: batteryShowsPercentage)
            if lastAppliedBatteryPlacement == placement, panel.isVisible, panel.alphaValue >= 1, panel.isOnActiveSpace { return }
            CATransaction.begin(); CATransaction.setDisableActions(true)
            if panel.frame != placement.panelFrame { panel.setFrame(placement.panelFrame, display: false) }
            badgeView.configureBatteryBolt(localCenter: placement.localCenter, size: placement.boltSize, strokeWidth: placement.strokeWidth, outlineExtraWidth: placement.outlineExtraWidth, usesLargeShape: placement.usesLargeShape)
            revealGeneration += 1; isHidingBadge = false
            if panel.alphaValue < 1 { panel.alphaValue = 1 }
            if !panel.isVisible || !panel.isOnActiveSpace {
                if panel.isVisible && !panel.isOnActiveSpace { panel.orderOut(nil) }
                panel.orderFrontRegardless()
            }
            badgeView.startBatteryPulse()
            CATransaction.commit(); CATransaction.flush()
            lastAppliedBatteryPlacement = placement; return
        }
        let frame = FocusMenuBarDockLayout.badgePanelFrame(for: anchorSlot, offset: FocusMenuBarGlyphPlacement.offset(for: currentFocusSymbolName, fallbackGlyph: currentFocusGlyph))
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if revealFadeIn || isHidingBadge || !panel.isVisible {
            badgeView.setStyle(style, policy: currentPolicy, animated: false); revealGeneration += 1
            let wasVisible = panel.isVisible; isHidingBadge = false
            if !wasVisible { badgeView.stopAnimation(resetToFull: false) }
            panel.alphaValue = 1; panel.orderFrontRegardless(); badgeView.animateIn()
        } else {
            badgeView.setStyle(style, policy: currentPolicy, animated: true)
            if panel.alphaValue < 1 { panel.alphaValue = 1 }
            if !panel.isOnActiveSpace { panel.orderOut(nil); panel.orderFrontRegardless() }
        }
    }
    private func ensurePanel() -> FocusMenuBarDockPanel {
        if let panel { return panel }
        let view = FocusMenuBarBadgeView(frame: NSRect(origin: .zero, size: FocusMenuBarDockLayout.badgePanelSize))
        view.onClick = { [weak self] presentation in
            guard let self, let view = self.badgeView else { return }
            view.isMenuHighlighted = true
            self.onOpenMenu?(presentation, view)
        }
        view.onScroll = { [weak self] event in self?.handleScroll(event) }
        let created = FocusMenuBarDockPanel.make(contentView: view)
        panel = created; badgeView = view
        return created
    }
    private func logState(_ message: String) {
        guard lastLoggedState != message else { return }
        lastLoggedState = message
        logger.notice("\(message, privacy: .public)")
    }
}
