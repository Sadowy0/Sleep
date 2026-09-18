import Cocoa

@MainActor
protocol SleepMenuClickMonitoringDelegate: AnyObject {
    var isMenuOpen: Bool { get }
    var isQuitMenuShowing: Bool { get }
    func clickMonitorDidRequestQuitMenu()
    func clickMonitorDidRequestMainMenu()
}

@MainActor
final class SleepMenuClickMonitor {
    private weak var statusItem: NSStatusItem?
    private weak var delegate: (any SleepMenuClickMonitoringDelegate)?
    private let monitorHolder = MonitorHolder()

    init(statusItem: NSStatusItem, delegate: any SleepMenuClickMonitoringDelegate) {
        self.statusItem = statusItem
        self.delegate = delegate
        setupClickMonitor()
    }

    isolated deinit {
        if let monitor = monitorHolder.monitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    func isCurrentEventLeftClickOnStatusItem() -> Bool {
        guard let event = NSApp.currentEvent,
              event.type == .leftMouseDown || event.type == .leftMouseUp else {
            return false
        }
        return isEventInsideStatusItem(event)
    }

    func isEventInsideStatusItem(_ event: NSEvent) -> Bool {
        guard let statusItem, let button = statusItem.button, let host = button.window else {
            return false
        }
        let screenPoint: NSPoint
        if let eventWindow = event.window {
            screenPoint = eventWindow.convertPoint(toScreen: event.locationInWindow)
        } else {
            screenPoint = NSEvent.mouseLocation
        }
        let buttonFrame = host.convertToScreen(button.convert(button.bounds, to: nil))
        return buttonFrame.contains(screenPoint)
    }

    private func setupClickMonitor() {
        monitorHolder.monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.rightMouseDown, .leftMouseDown]
        ) { [weak self] event in
            guard let self, let delegate = self.delegate else { return event }
            let isControlClick = event.modifierFlags.contains(.control)
            let isRightClick = (event.type == .rightMouseDown) || (event.type == .leftMouseDown && isControlClick)

            if isRightClick {
                guard self.isEventInsideStatusItem(event) else { return event }
                delegate.clickMonitorDidRequestQuitMenu()
                return nil
            } else if event.type == .leftMouseDown && !isControlClick {
                guard delegate.isMenuOpen,
                      delegate.isQuitMenuShowing,
                      self.isEventInsideStatusItem(event) else {
                    return event
                }
                delegate.clickMonitorDidRequestMainMenu()
                return nil
            }
            return event
        }
    }
}

private final class MonitorHolder: @unchecked Sendable {
    var monitor: Any?
}
