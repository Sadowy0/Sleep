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
    private var downwardDistance: CGFloat = 0

    init(activationDistance: CGFloat = 12) {
        self.activationDistance = activationDistance
    }

    mutating func handle(verticalDelta: CGFloat) -> Bool {
        guard verticalDelta > 0 else {
            reset()
            return false
        }
        downwardDistance += verticalDelta
        guard downwardDistance >= activationDistance else { return false }
        reset()
        return true
    }

    mutating func reset() {
        downwardDistance = 0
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
    private var localMonitor: Any?
    private var globalScrollMonitor: Any?
    private var isTrackingPress = false
    private var hasPendingSettingsGesture = false
    private var isSettingsPresentationPending = false
    private var scrollRecognizer = SleepStatusItemScrollRecognizer()

    init(
        button: NSStatusBarButton,
        minimumDownwardDistance: CGFloat = 8,
        showSettings: @escaping @MainActor () -> Void
    ) {
        self.button = button
        recognizer = SleepStatusItemGestureRecognizer(
            minimumDownwardDistance: minimumDownwardDistance
        )
        self.showSettings = showSettings
        localMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseUp, .scrollWheel]
        ) { [weak self] event in
            self?.handle(event)
            return event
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

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            guard !event.modifierFlags.contains(.control),
                  containsScreenPoint(NSEvent.mouseLocation) else {
                return
            }
            isTrackingPress = true
            _ = recognizer.handle(.leftMouseDown, y: NSEvent.mouseLocation.y)
        case .leftMouseUp:
            guard isTrackingPress else { return }
            isTrackingPress = false
            guard recognizer.handle(.leftMouseUp, y: NSEvent.mouseLocation.y) == .showSettings else {
                return
            }
            hasPendingSettingsGesture = true
            DispatchQueue.main.async { [weak self] in
                guard let self, self.consumeSettingsGesture() else { return }
                self.showSettings()
            }
        case .scrollWheel:
            handleScroll(event)
        default:
            break
        }
    }

    private func handleScroll(_ event: NSEvent) {
        guard containsScreenPoint(NSEvent.mouseLocation) else {
            scrollRecognizer.reset()
            return
        }
        guard abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX),
              scrollRecognizer.handle(verticalDelta: event.scrollingDeltaY) else {
            return
        }
        requestSettingsPresentation()
    }

    private func requestSettingsPresentation() {
        guard !isSettingsPresentationPending else { return }
        isSettingsPresentationPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isSettingsPresentationPending = false
            self.showSettings()
        }
    }

    private func containsScreenPoint(_ point: NSPoint) -> Bool {
        guard let button, let window = button.window else { return false }
        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        return window.convertToScreen(buttonRectInWindow).contains(point)
    }
}
