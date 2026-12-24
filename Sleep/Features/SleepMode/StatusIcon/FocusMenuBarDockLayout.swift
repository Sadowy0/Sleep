import AppKit
import Foundation

/// Pure geometry and visibility rules for docking Sleep's compact badge
/// (lightning bolt for manual keep-awake, clock for Daily Schedule) as an
/// upper-right superscript clear of every macOS Focus mode icon.
enum FocusMenuBarBadgeStyle: Equatable, Sendable {
    case bolt
    case clock
}

enum SleepMenuBarBadgeColor: String, CaseIterable, Sendable {
    case green
    case blue
    case yellow
    case red
    case white

    static let defaultsKey = "sleepMenuBarBadgeColor"

    static func load(from defaults: UserDefaults = .standard) -> Self {
        guard let raw = defaults.string(forKey: defaultsKey) else { return .green }
        if raw == "orange" { return .red }
        return Self(rawValue: raw) ?? .green
    }

    var color: NSColor {
        switch self {
        case .green: return NSColor(displayP3Red: 0.0, green: 1.0, blue: 0.25, alpha: 1.0)
        case .blue: return NSColor(displayP3Red: 0.0, green: 0.48, blue: 1.0, alpha: 1.0)
        case .yellow: return NSColor(displayP3Red: 1.0, green: 0.96, blue: 0.0, alpha: 1.0)
        case .red: return NSColor(displayP3Red: 1.0, green: 0.06, blue: 0.06, alpha: 1.0)
        case .white: return NSColor(displayP3Red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
        }
    }

    var accessibilityName: String { rawValue.capitalized }

    func focusTint(isDarkAppearance: Bool, active: Bool) -> NSColor {
        guard self == .white else { return color }
        return isDarkAppearance ? color : NSColor.black.withAlphaComponent(active ? 1.0 : 0.95)
    }
}

enum SleepMenuBarBadgePlacement: String, CaseIterable, Sendable {
    case focus
    case battery

    static let defaultsKey = "sleepMenuBarBadgePlacement"
    static let enabledDefaultsKey = "sleepMenuBarBadgeEnabled"

    static func load(from defaults: UserDefaults = .standard) -> Self {
        guard let raw = defaults.string(forKey: defaultsKey),
              let value = Self(rawValue: raw) else { return .focus }
        return value
    }

    static func loadEnabled(from defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledDefaultsKey) as? Bool ?? true
    }
}

struct BatteryBoltPlacement: Equatable, Sendable {
    let panelFrame: CGRect
    let localCenter: CGPoint
    let boltSize: CGSize
    let strokeWidth: CGFloat
    let outlineExtraWidth: CGFloat
    let usesLargeShape: Bool
}

enum FocusMenuBarDockLayout {
    enum MissingAnchorAction: Equatable, Sendable {
        case hideOverlay
        case restoreStandalone
    }

    static let badgePanelSize = CGSize(width: 10, height: 10)
    static let batteryBadgePanelSize = CGSize(width: 14, height: 18)
    static let batteryBigBadgePanelSize = CGSize(width: 18, height: 18)
    // Keep an unidentified symbol clear while staying slightly above its center.
    static let badgeOffsetFromFocusCenter = CGPoint(x: 15.0, y: 6.5)
    // Percentage shown: nudged left to completely seal macOS 27's native cutout while clearing '0'.
    static let batteryBoltOffsetFromPillCenter = CGPoint(x: 5.30, y: -0.15)
    static let batteryUnpluggedBoltOffsetFromPillCenter = CGPoint(x: 7.40, y: -0.15)
    static let batteryChargingBoltSize = CGSize(width: 4.90, height: 7.92)
    static let batteryUnpluggedBoltSize = CGSize(width: 4.25, height: 6.75)
    static let batteryBoltStrokeWidth: CGFloat = 0.68
    static let batteryBoltOutlineExtraWidth: CGFloat = 0.70
    // Percentage hidden: fills the large centered charging bolt (or centers cleanly when unplugged).
    static let batteryBigChargingBoltOffsetFromPillCenter = CGPoint(x: -1.15, y: 0.05)
    static let batteryBigUnpluggedBoltOffsetFromPillCenter = CGPoint(x: -1.25, y: 0.0)
    static let batteryBigChargingBoltSize = CGSize(width: 8.60, height: 12.80)
    static let batteryBigUnpluggedBoltSize = CGSize(width: 6.20, height: 9.60)
    static let batteryBigBoltStrokeWidth: CGFloat = 1.20
    static let batteryBigBoltOutlineExtraWidth: CGFloat = 0.75
    static let batteryBigUnpluggedStrokeWidth: CGFloat = 0.90

    static func shouldShowBadge(for policy: SleepPolicy?) -> Bool {
        policy == .preventSystemSleep
    }

    static func badgeStyle(for policy: SleepPolicy?, scheduleEnabled: Bool) -> FocusMenuBarBadgeStyle? {
        badgeStyle(for: policy, scheduleEnabled: scheduleEnabled, placement: .focus)
    }

    static func badgeStyle(
        for policy: SleepPolicy?,
        scheduleEnabled: Bool,
        placement: SleepMenuBarBadgePlacement,
        indicatorEnabled: Bool = true
    ) -> FocusMenuBarBadgeStyle? {
        guard indicatorEnabled else { return nil }
        switch placement {
        case .focus:
            if scheduleEnabled { return .clock }
            return shouldShowBadge(for: policy) ? .bolt : nil
        case .battery:
            return shouldShowBadge(for: policy) ? .bolt : nil
        }
    }

    /// Once docked to the system Focus icon, a missing AX slot means Focus was
    /// collapsed behind the menu-bar expander (`>>`), tucked under the notch,
    /// or hidden in fullscreen. Never pop a ghost standalone Sleep icon back
    /// onto the bar while the menu-bar host runs and AX trust holds.
    static func missingAnchorAction(
        hostRunning: Bool,
        accessibilityTrusted: Bool,
        hasEverDocked: Bool,
        missingAnchorTicks: Int,
        restoreAfterMissingTicks: Int
    ) -> MissingAnchorAction {
        if !hostRunning || !accessibilityTrusted { return .restoreStandalone }
        if hasEverDocked { return .hideOverlay }
        return missingAnchorTicks >= restoreAfterMissingTicks ? .restoreStandalone : .hideOverlay
    }

    static func appKitRect(fromAXRect axRect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: axRect.origin.x, y: primaryScreenHeight - axRect.maxY, width: axRect.width, height: axRect.height)
    }

    static func activeMenuBarRegion(
        focusSlotRect: CGRect,
        screenFrame: CGRect,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?
    ) -> CGRect {
        if let left = auxiliaryTopLeftArea, auxiliaryTopRightArea != nil, focusSlotRect.midX <= left.maxX {
            return left
        }
        return auxiliaryTopRightArea ?? screenFrame
    }

    static func isInsideNotch(
        focusSlotRect: CGRect,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?
    ) -> Bool {
        guard let left = auxiliaryTopLeftArea, let right = auxiliaryTopRightArea else { return false }
        return focusSlotRect.midX > left.maxX && focusSlotRect.midX < right.minX
    }

    /// Returns true only when the Focus slot sits visibly inside the active
    /// menu-bar band (never off-screen, below the menu bar, or in the notch).
    static func isSlotVisible(
        focusSlotRect: CGRect,
        axSlotRect: CGRect,
        screenFrame: CGRect,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?
    ) -> Bool {
        guard focusSlotRect.width > 4, focusSlotRect.height > 4, axSlotRect.minY >= -2 else { return false }
        guard screenFrame.contains(CGPoint(x: focusSlotRect.midX, y: focusSlotRect.midY)) else { return false }
        guard focusSlotRect.midY >= screenFrame.maxY - 48, focusSlotRect.maxY <= screenFrame.maxY + 6 else { return false }
        guard !isInsideNotch(
            focusSlotRect: focusSlotRect,
            auxiliaryTopLeftArea: auxiliaryTopLeftArea,
            auxiliaryTopRightArea: auxiliaryTopRightArea
        ) else { return false }
        let region = activeMenuBarRegion(
            focusSlotRect: focusSlotRect,
            screenFrame: screenFrame,
            auxiliaryTopLeftArea: auxiliaryTopLeftArea,
            auxiliaryTopRightArea: auxiliaryTopRightArea
        )
        return focusSlotRect.minX >= region.minX - 2 && focusSlotRect.maxX <= region.maxX + 2
    }

    static func isMenuBarVisible(
        on screenFrame: CGRect,
        menuBarAXRects: [CGRect]?,
        primaryScreenHeight: CGFloat
    ) -> Bool {
        guard let menuBarAXRects, primaryScreenHeight > 0 else { return true }
        let minWidth = min(screenFrame.width * 0.5, 200)
        return menuBarAXRects.contains { axRect in
            let rect = appKitRect(fromAXRect: axRect, primaryScreenHeight: primaryScreenHeight)
            return rect.width >= minWidth
                && rect.maxY >= screenFrame.maxY - 6
                && rect.minY < screenFrame.maxY - 2
                && rect.maxX > screenFrame.minX
                && rect.minX < screenFrame.maxX
        }
    }

    /// Places a compact `10×10` clickable superscript badge immediately to the
    /// top-right of the Focus icon slot so it never overlaps any Focus mode glyph
    /// while staying clear of the neighboring menu-bar item.
    static func badgePanelFrame(for focusSlotRect: CGRect, offset: CGPoint = badgeOffsetFromFocusCenter) -> CGRect {
        let centerX = focusSlotRect.midX + offset.x
        let centerY = focusSlotRect.midY + offset.y
        return CGRect(
            x: (centerX - badgePanelSize.width / 2).rounded(),
            y: (centerY - badgePanelSize.height / 2).rounded(),
            width: badgePanelSize.width,
            height: badgePanelSize.height
        )
    }

    static func showsBatteryPercentage() -> Bool {
        _ = CFPreferencesAppSynchronize("com.apple.controlcenter" as CFString)
        guard let value = CFPreferencesCopyValue(
            "BatteryShowPercentage" as CFString,
            "com.apple.controlcenter" as CFString,
            kCFPreferencesCurrentUser,
            kCFPreferencesCurrentHost
        ) else { return true }
        if let flag = value as? Bool { return flag }
        return (value as? NSNumber)?.boolValue ?? true
    }

    /// Uses an integer-aligned panel frame plus exact fractional `localCenter`
    /// so WindowServer never truncates sub-point coordinates by a Retina pixel.
    static func batteryBoltPlacement(
        for batterySlotRect: CGRect,
        isPluggedIn: Bool,
        showsPercentage: Bool = true
    ) -> BatteryBoltPlacement {
        let pillCenterX = batterySlotRect.width > 30 ? batterySlotRect.maxX - 13.0 : batterySlotRect.midX
        let panelSize = showsPercentage ? batteryBadgePanelSize : batteryBigBadgePanelSize
        let offset: CGPoint
        let boltSize: CGSize
        let strokeWidth: CGFloat
        let outlineExtraWidth: CGFloat
        if showsPercentage {
            offset = isPluggedIn ? batteryBoltOffsetFromPillCenter : batteryUnpluggedBoltOffsetFromPillCenter
            boltSize = isPluggedIn ? batteryChargingBoltSize : batteryUnpluggedBoltSize
            strokeWidth = batteryBoltStrokeWidth
            outlineExtraWidth = batteryBoltOutlineExtraWidth
        } else if isPluggedIn {
            offset = batteryBigChargingBoltOffsetFromPillCenter
            boltSize = batteryBigChargingBoltSize
            strokeWidth = batteryBigBoltStrokeWidth
            outlineExtraWidth = batteryBigBoltOutlineExtraWidth
        } else {
            offset = batteryBigUnpluggedBoltOffsetFromPillCenter
            boltSize = batteryBigUnpluggedBoltSize
            strokeWidth = batteryBigUnpluggedStrokeWidth
            outlineExtraWidth = batteryBoltOutlineExtraWidth
        }
        let centerX = pillCenterX + offset.x
        let centerY = batterySlotRect.midY + offset.y
        let originX = floor(centerX - panelSize.width / 2)
        let originY = floor(centerY - panelSize.height / 2)
        return BatteryBoltPlacement(
            panelFrame: CGRect(origin: CGPoint(x: originX, y: originY), size: panelSize),
            localCenter: CGPoint(x: centerX - originX, y: centerY - originY),
            boltSize: boltSize,
            strokeWidth: strokeWidth,
            outlineExtraWidth: outlineExtraWidth,
            usesLargeShape: !showsPercentage
        )
    }

    static func batteryBoltPanelFrame(
        for batterySlotRect: CGRect,
        isPluggedIn: Bool = true,
        showsPercentage: Bool = true
    ) -> CGRect {
        batteryBoltPlacement(for: batterySlotRect, isPluggedIn: isPluggedIn, showsPercentage: showsPercentage).panelFrame
    }

    /// Full menu-bar band scroll/swipe hit zone over the Focus icon and docked badge.
    static func scrollHitRect(for focusSlotRect: CGRect, offset: CGPoint = badgeOffsetFromFocusCenter) -> CGRect {
        focusSlotRect.insetBy(dx: -3, dy: -8).union(badgePanelFrame(for: focusSlotRect, offset: offset))
    }

    /// Full menu-bar band scroll/swipe hit zone spanning the entire system battery icon.
    static func batteryScrollHitRect(for batterySlotRect: CGRect) -> CGRect {
        batterySlotRect.insetBy(dx: -4, dy: -9).union(batteryBoltPanelFrame(for: batterySlotRect))
    }
}

/// Event-driven + ultra-light `cfprefsd` shm watcher for `BatteryShowPercentage`.
/// Combines a `ByHost` directory `DispatchSource` (zero idle CPU, <1 ms on atomic plist write)
/// with a 30 ms (~0.005% CPU, 1.6 us/read) shared-memory check so toggles reflect before disk flush.
final class BatteryPercentageWatcher {
    private let reader: @Sendable () -> Bool
    private let pollInterval: TimeInterval
    private let queue = DispatchQueue(label: "io.github.sadowy0.sleep.battery-pct-watch", qos: .userInteractive)
    nonisolated(unsafe) private var lastValue: Bool
    nonisolated(unsafe) private var timer: DispatchSourceTimer?
    nonisolated(unsafe) private var dirSource: DispatchSourceFileSystemObject?
    nonisolated(unsafe) private var callback: (@Sendable (Bool) -> Void)?
    private let lock = NSLock()

    init(pollInterval: TimeInterval = 0.03, reader: @escaping @Sendable () -> Bool = { FocusMenuBarDockLayout.showsBatteryPercentage() }) {
        self.pollInterval = pollInterval; self.reader = reader; self.lastValue = reader()
    }
    deinit { stop() }

    func start(onChange: @escaping @Sendable (Bool) -> Void) {
        lock.lock()
        callback = onChange
        let alreadyRunning = timer != nil
        lastValue = reader()
        lock.unlock()
        guard !alreadyRunning else { return }
        let path = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences/ByHost").path
        let fd = open(path, O_EVTONLY)
        if fd >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: queue)
            source.setEventHandler { [weak self] in self?.check() }
            source.setCancelHandler { close(fd) }
            dirSource = source; source.resume()
        }
        let poll = DispatchSource.makeTimerSource(queue: queue)
        poll.schedule(deadline: .now() + pollInterval, repeating: pollInterval, leeway: .milliseconds(5))
        poll.setEventHandler { [weak self] in self?.check() }
        timer = poll; poll.resume()
    }

    func stop() {
        lock.lock(); callback = nil; let t = timer; timer = nil; let d = dirSource; dirSource = nil; lock.unlock()
        t?.cancel(); d?.cancel()
    }

    private func check() {
        let current = reader()
        lock.lock()
        guard let handler = callback, current != lastValue else { lock.unlock(); return }
        lastValue = current
        lock.unlock()
        handler(current)
    }
}
