import Cocoa

@MainActor
final class SleepStatusItemGestureRecognizer {
    enum Result: Equatable {
        case ignored
        case primaryAction
        case showSettings
    }

    private let minimumDownwardDistance: CGFloat
    private var pressOriginY: CGFloat?

    init(minimumDownwardDistance: CGFloat = 8) {
        self.minimumDownwardDistance = minimumDownwardDistance
    }

    func handle(_ event: NSEvent?) -> Result {
        guard let event else { return .primaryAction }
        return handle(event.type, y: event.locationInWindow.y)
    }

    func handle(_ eventType: NSEvent.EventType, y: CGFloat) -> Result {
        switch eventType {
        case .leftMouseDown:
            pressOriginY = y
            return .ignored
        case .leftMouseUp:
            defer { pressOriginY = nil }
            guard let pressOriginY else { return .primaryAction }
            return pressOriginY - y >= minimumDownwardDistance
                ? .showSettings
                : .primaryAction
        default:
            return .ignored
        }
    }

    func cancel() {
        pressOriginY = nil
    }
}

struct SleepStatusItemScrollRecognizer {
    private let activationDistance: CGFloat
    private var distance: CGFloat = 0
    private var fired = false
    private var lastTime: TimeInterval?

    init(activationDistance: CGFloat = 12) {
        self.activationDistance = activationDistance
    }

    mutating func handle(verticalDelta: CGFloat, time: TimeInterval, phase: NSEvent.Phase,
                         precise: Bool, momentum: Bool = false) -> Bool {
        guard !momentum else { return false }
        if phase.contains(.began) || (phase.isEmpty && time - (lastTime ?? time) >= 0.25) {
            reset()
        }
        lastTime = time
        if phase.contains(.ended) || phase.contains(.cancelled) {
            reset()
            return false
        }
        guard !fired, verticalDelta != 0 else { return false }
        distance += verticalDelta
        guard !precise || abs(distance) >= activationDistance else { return false }
        fired = true
        return true
    }

    mutating func reset() {
        distance = 0
        fired = false
        lastTime = nil
    }
}

/// Tracks only a press that began over this app's status item. Unlike an
/// NSButton action, it still receives the release when the pointer leaves the
/// tiny menu-bar button during a deliberate downward gesture.
@MainActor
final class SleepStatusItemGestureMonitor {
    private weak var button: NSStatusBarButton?
    private let recognizer: SleepStatusItemGestureRecognizer
    private let showSettings: @MainActor () -> Void
    private let showContextMenu: (@MainActor () -> Void)?
    private var localMonitor: Any?
    private var globalScrollMonitor: Any?
    private var isTrackingPress = false
    private var hasPendingSettingsGesture = false
    private let togglePolicy: @MainActor () -> Void
    private var scrollRecognizer = SleepStatusItemScrollRecognizer()

    init(
        button: NSStatusBarButton,
        minimumDownwardDistance: CGFloat = 8,
        togglePolicy: @escaping @MainActor () -> Void,
        showSettings: @escaping @MainActor () -> Void,
        showContextMenu: (@MainActor () -> Void)? = nil
    ) {
        self.button = button
        recognizer = SleepStatusItemGestureRecognizer(
            minimumDownwardDistance: minimumDownwardDistance
        )
        self.togglePolicy = togglePolicy
        self.showSettings = showSettings
        self.showContextMenu = showContextMenu
        localMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseUp, .rightMouseDown, .scrollWheel]
        ) { [weak self] event in
            self?.handle(event) ?? event
        }
        globalScrollMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.scrollWheel]
        ) { [weak self] event in
            self?.handleScroll(event)
        }
    }

    isolated deinit {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
        if let globalScrollMonitor {
            NSEvent.removeMonitor(globalScrollMonitor)
        }
    }

    func consumeSettingsGesture() -> Bool {
        defer { hasPendingSettingsGesture = false }
        return hasPendingSettingsGesture
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        switch event.type {
        case .rightMouseDown:
            guard containsScreenPoint(NSEvent.mouseLocation) else { return event }
            showContextMenu?()
            return nil
        case .leftMouseDown:
            guard !event.modifierFlags.contains(.control),
                  containsScreenPoint(NSEvent.mouseLocation) else {
                return event
            }
            isTrackingPress = true
            _ = recognizer.handle(.leftMouseDown, y: NSEvent.mouseLocation.y)
            return event
        case .leftMouseUp:
            guard isTrackingPress else { return event }
            isTrackingPress = false
            guard recognizer.handle(.leftMouseUp, y: NSEvent.mouseLocation.y) == .showSettings else {
                return event
            }
            hasPendingSettingsGesture = true
            DispatchQueue.main.async { [weak self] in
                guard let self, self.consumeSettingsGesture() else { return }
                self.showSettings()
            }
            return event
        case .scrollWheel:
            handleScroll(event)
            return event
        default:
            return event
        }
    }

    private func handleScroll(_ event: NSEvent) {
        guard containsScreenPoint(NSEvent.mouseLocation) else {
            scrollRecognizer.reset()
            return
        }
        let vertical = abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX)
        guard scrollRecognizer.handle(
            verticalDelta: vertical ? event.scrollingDeltaY : 0,
            time: event.timestamp, phase: event.phase,
            precise: event.hasPreciseScrollingDeltas, momentum: !event.momentumPhase.isEmpty
        ) else { return }
        togglePolicy()
    }

    private func containsScreenPoint(_ point: NSPoint) -> Bool {
        guard let button, let window = button.window else { return false }
        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        return window.convertToScreen(buttonRectInWindow).contains(point)
    }
}
