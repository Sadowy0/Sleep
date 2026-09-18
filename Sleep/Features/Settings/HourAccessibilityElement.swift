import Cocoa

@MainActor
final class HourAccessibilityElement: NSObject, @preconcurrency NSAccessibilityElementProtocol {
    private weak var timelineView: HourTimelineView?
    let hour: Int

    init(timelineView: HourTimelineView, hour: Int) {
        self.timelineView = timelineView
        self.hour = hour
        super.init()
    }

    func accessibilityRole() -> NSAccessibility.Role? {
        .checkBox
    }

    func accessibilityLabel() -> String? {
        let endHour = (hour + 1) % 24
        return String(format: "%02d:00 – %02d:00", hour, endHour)
    }

    func accessibilityValue() -> Any? {
        guard let timelineView else { return 0 }
        return timelineView.activeHours.contains(hour) ? 1 : 0
    }

    func accessibilityValueDescription() -> String? {
        guard let timelineView else { return nil }
        return timelineView.activeHours.contains(hour)
            ? SleepSettingsStrings.tooltipSleepOn
            : SleepSettingsStrings.tooltipSleepOff
    }

    func accessibilityFrame() -> NSRect {
        guard let timelineView, let window = timelineView.window else { return .zero }
        let rect = timelineView.rectForHour(hour)
        let windowRect = timelineView.convert(rect, to: nil)
        return window.convertToScreen(windowRect)
    }

    func accessibilityParent() -> Any? {
        timelineView
    }

    func isAccessibilityElement() -> Bool {
        true
    }

    func accessibilityPerformPress() -> Bool {
        guard let timelineView else { return false }
        let current = timelineView.activeHours.contains(hour)
        timelineView.toggleHour(hour, to: !current)
        return true
    }
}
