import AppKit
import XCTest
@testable import Sleep

@MainActor
final class SleepScheduleCoordinatorPresetTests: XCTestCase {
    private func makeKeyEvent(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifierFlags,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "",
            charactersIgnoringModifiers: "",
            isARepeat: false,
            keyCode: keyCode
        )!
    }

    func testHourTimelineViewActiveHoursAndInAppBadge() {
        let timeline = HourTimelineView(frame: NSRect(x: 0, y: 0, width: 240, height: 44))
        timeline.currentHourProvider = { 10 }
        XCTAssertTrue(timeline.activeHours.isEmpty)

        timeline.activeHours = [10, 11]
        XCTAssertNil(timeline.toolTip)
        XCTAssertEqual(timeline.activeHours, [10, 11])

        let pill10 = timeline.pillRect(for: 10)
        let center10 = NSPoint(x: pill10.midX, y: pill10.midY)
        XCTAssertEqual(timeline.hoveredHourIndex(at: center10), 10)

        // Point below the bar area (in the label row) should return nil
        let pointBelow = NSPoint(x: pill10.midX, y: 5)
        XCTAssertNil(timeline.hoveredHourIndex(at: pointBelow))

        // Point above an inactive pill but still in the bar area should return the
        // slot's hour — hover now activates over the full slot column.
        let pill5 = timeline.pillRect(for: 5)
        let pointAboveInactive = NSPoint(x: pill5.midX, y: 38)
        XCTAssertEqual(timeline.hoveredHourIndex(at: pointAboveInactive), 5)
    }

    func testHourTimelineViewKeyboardNavigationAndToggle() {
        let timeline = HourTimelineView(frame: NSRect(x: 0, y: 0, width: 240, height: 44))
        timeline.currentHourProvider = { 10 }
        XCTAssertTrue(timeline.acceptsFirstResponder)

        timeline.keyDown(with: makeKeyEvent(keyCode: 124))
        timeline.keyDown(with: makeKeyEvent(keyCode: 49))
        XCTAssertTrue(timeline.activeHours.contains(11))

        timeline.keyDown(with: makeKeyEvent(keyCode: 49))
        XCTAssertFalse(timeline.activeHours.contains(11))
    }

    func testLoginItemSettingsSectionSyncsWithStatusChanges() {
        let spy = PresetLoginItemManagerSpy()
        spy.status = .notRegistered
        let errSpy = PresetSettingsErrorPresenterSpy()
        let section = SleepLoginItemSettingsSection(loginItemManager: spy, errorPresenter: errSpy)

        XCTAssertEqual(section.loginToggle.state, .off)
        XCTAssertTrue(section.approvalLabel.isHidden)
        XCTAssertTrue(section.openLoginItemsButton.isHidden)

        section.loginToggle.state = .on
        section.loginItemChanged()
        XCTAssertEqual(spy.setEnabledRequests, [true])

        spy.status = .requiresApproval
        section.reload()
        XCTAssertEqual(section.loginToggle.state, .on)
        XCTAssertFalse(section.approvalLabel.isHidden)
        XCTAssertFalse(section.openLoginItemsButton.isHidden)

        section.openLoginItems()
        XCTAssertEqual(spy.openSettingsRequests, 1)
    }

    func testCompactToggleSwitchAccessibilityPerformPress() {
        let toggle = CompactToggleSwitch()
        toggle.state = .off

        var actionFired = false
        class ActionTarget: NSObject {
            var onAction: () -> Void = {}
            @objc func performAction() { onAction() }
        }
        let target = ActionTarget()
        target.onAction = { actionFired = true }
        toggle.target = target
        toggle.action = #selector(ActionTarget.performAction)

        XCTAssertTrue(toggle.accessibilityPerformPress())
        XCTAssertEqual(toggle.state, .on)
        XCTAssertTrue(actionFired)
        XCTAssertTrue(toggle.isAccessibilityElement())
        XCTAssertEqual(toggle.accessibilityRole(), .checkBox)
        XCTAssertEqual(toggle.accessibilityValue() as? Int, 1)
    }

    func testHourTimelineViewFullAccessibilityContract() {
        let timeline = HourTimelineView(frame: NSRect(x: 0, y: 0, width: 240, height: 44))
        timeline.activeHours = [10]
        XCTAssertTrue(timeline.isAccessibilityElement())
        XCTAssertEqual(timeline.accessibilityRole(), .group)
        XCTAssertEqual(timeline.accessibilityLabel(), SleepSettingsStrings.scheduleTitle)
        XCTAssertEqual(timeline.accessibilityValue() as? String, "1 / 24")
    }

    func testFocusRingMasksForControls() {
        let toggle = CompactToggleSwitch()
        toggle.frame = NSRect(x: 0, y: 0, width: 34, height: 20)
        toggle.drawFocusRingMask()

        let timeline = HourTimelineView(frame: NSRect(x: 0, y: 0, width: 240, height: 44))
        timeline.drawFocusRingMask()
    }

    func testHourTimelineViewMouseClickAndDragInteraction() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 100),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let timeline = HourTimelineView(frame: NSRect(x: 10, y: 10, width: 240, height: 44))
        window.contentView?.addSubview(timeline)

        var lastHours: Set<Int>?
        timeline.onScheduleChange = { lastHours = $0 }

        let p10 = timeline.pillRect(for: 10)
        let pt10 = NSPoint(x: p10.midX, y: p10.midY)
        let winPt10 = timeline.convert(pt10, to: nil)
        let downEvent = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: winPt10,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1.0
        )!
        timeline.mouseDown(with: downEvent)
        XCTAssertTrue(timeline.activeHours.contains(10))
        XCTAssertEqual(lastHours, [10])

        let p11 = timeline.pillRect(for: 11)
        let pt11 = NSPoint(x: p11.midX, y: p11.midY)
        let winPt11 = timeline.convert(pt11, to: nil)
        let dragEvent = NSEvent.mouseEvent(
            with: .leftMouseDragged,
            location: winPt11,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 2,
            clickCount: 1,
            pressure: 1.0
        )!
        timeline.mouseDragged(with: dragEvent)
        XCTAssertTrue(timeline.activeHours.contains(11))

        let upEvent = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: winPt11,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 3,
            clickCount: 1,
            pressure: 0.0
        )!
        timeline.mouseUp(with: upEvent)
    }

    func testPermissionSettingsSectionShowsRepairWhenNeededAndHandlesRepair() {
        let spy = PresetPermissionManagerSpy()
        spy.status = .ready
        let errSpy = PresetSettingsErrorPresenterSpy()
        let section = SleepPermissionSettingsSection(permissionManager: spy, errorPresenter: errSpy)

        XCTAssertTrue(section.isHidden)
        spy.status = .needsRepair
        section.reload()
        XCTAssertFalse(section.isHidden)
        XCTAssertFalse(section.needsRepairLabel.isHidden)
        XCTAssertFalse(section.repairPermissionButton.isHidden)

        section.repairPermission()
        XCTAssertEqual(spy.repairRequests, 1)
        XCTAssertTrue(section.isHidden)
    }

    func testAllLocalizationKeysExistAcrossAllNineLanguages() throws {
        let bundle = Bundle(for: AppDelegate.self)
        guard let url = bundle.url(forResource: "Localizable", withExtension: "xcstrings") else {
            return
        }
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let strings = json?["strings"] as? [String: [String: Any]] ?? [:]

        let expectedLanguages = ["en", "pl", "de", "es", "fr", "it", "pt-BR", "uk", "ja"]
        for (key, dict) in strings {
            let localizations = dict["localizations"] as? [String: [String: Any]] ?? [:]
            for lang in expectedLanguages {
                let unit = localizations[lang]?["stringUnit"] as? [String: Any]
                let value = unit?["value"] as? String
                XCTAssertNotNil(value, "Missing translation for key '\(key)' in language '\(lang)'")
            }
        }
    }

    func testHourTimelineViewAccessibilityChildren() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 100),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let timeline = HourTimelineView(frame: NSRect(x: 10, y: 10, width: 240, height: 44))
        window.contentView?.addSubview(timeline)
        timeline.activeHours = [10]

        let children = timeline.hourAccessibilityElements
        XCTAssertEqual(children.count, 24)

        let el10 = children[10]
        XCTAssertEqual(el10.accessibilityRole(), .checkBox)
        XCTAssertEqual(el10.accessibilityValue() as? Int, 1)
        XCTAssertEqual(el10.accessibilityValueDescription(), SleepSettingsStrings.tooltipSleepOn)

        let el11 = children[11]
        XCTAssertEqual(el11.accessibilityValue() as? Int, 0)
        XCTAssertEqual(el11.accessibilityValueDescription(), SleepSettingsStrings.tooltipSleepOff)

        XCTAssertTrue(el10.accessibilityPerformPress())
        XCTAssertFalse(timeline.activeHours.contains(10))

        let hit10 = timeline.accessibilityHitTest(el10.accessibilityFrame().origin)
        XCTAssertNotNil(hit10)
    }

    func testHourTimelineViewRTLLayoutAndShiftSelection() {
        let timeline = HourTimelineView(frame: NSRect(x: 0, y: 0, width: 240, height: 44))
        timeline.currentHourProvider = { 5 }
        timeline.userInterfaceLayoutDirection = .rightToLeft
        XCTAssertTrue(timeline.isRTL)

        timeline.keyDown(with: makeKeyEvent(keyCode: 124, modifierFlags: [.shift]))
        XCTAssertTrue(timeline.activeHours.contains(5))
        XCTAssertTrue(timeline.activeHours.contains(4))
    }

    func testSleepScheduleSettingsSectionPresets() throws {
        let manager = PresetScheduleManagerSpy(schedule: .defaultSchedule)
        let section = SleepScheduleSettingsSection(scheduleManager: manager)

        section.applyNightPreset()
        let expectedNight = Set(0..<24).subtracting([23, 0, 1, 2, 3, 4, 5, 6])
        XCTAssertEqual(section.timelineView.activeHours, expectedNight)
        XCTAssertTrue(manager.updatedSchedules.last?.isEnabled ?? false)
        XCTAssertEqual(manager.updatedSchedules.last?.activeHours, expectedNight)

        section.applyDayPreset()
        let expectedDay = Set(0..<24).subtracting(Set(8..<20))
        XCTAssertEqual(section.timelineView.activeHours, expectedDay)
        XCTAssertEqual(manager.updatedSchedules.last?.activeHours, expectedDay)

        section.applyWorkPreset()
        let expectedWork = Set(0..<24).subtracting(Set(9..<17))
        XCTAssertEqual(section.timelineView.activeHours, expectedWork)
        XCTAssertEqual(manager.updatedSchedules.last?.activeHours, expectedWork)

        section.applyHomePreset()
        let expectedHome = Set(0..<24).subtracting(Set(17..<23))
        XCTAssertEqual(section.timelineView.activeHours, expectedHome)
        XCTAssertEqual(manager.updatedSchedules.last?.activeHours, expectedHome)

        section.applyClearPreset()
        XCTAssertEqual(section.timelineView.activeHours, Set(0..<24))
    }

    func testSleepScheduleSettingsSectionQuickHours() {
        let manager = PresetScheduleManagerSpy(schedule: .defaultSchedule)
        let section = SleepScheduleSettingsSection(scheduleManager: manager)
        section.timelineView.currentHourProvider = { 14 }

        section.apply1HourFromNow()
        XCTAssertEqual(section.timelineView.activeHours, Set(0..<24).subtracting([14]))

        section.apply2HoursFromNow()
        XCTAssertEqual(section.timelineView.activeHours, Set(0..<24).subtracting([14, 15]))

        section.apply3HoursFromNow()
        XCTAssertEqual(section.timelineView.activeHours, Set(0..<24).subtracting([14, 15, 16]))

        section.apply6HoursFromNow()
        XCTAssertEqual(section.timelineView.activeHours, Set(0..<24).subtracting(Set(14..<20)))

        section.apply8HoursFromNow()
        XCTAssertEqual(section.timelineView.activeHours, Set(0..<24).subtracting(Set(14..<22)))

        section.timelineView.currentHourProvider = { 22 }
        section.applyHoursFromNow(4)
        XCTAssertEqual(section.timelineView.activeHours, Set(0..<24).subtracting([22, 23, 0, 1]))
    }

    func testSleepScheduleAllDayAndEmptyScenarios() {
        let allDayHours = Set(0..<24)
        let allDaySchedule = SleepSchedule(isEnabled: true, activeHours: allDayHours)
        XCTAssertTrue(allDaySchedule.isValid)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current

        let noon = calendar.date(from: DateComponents(year: 2026, month: 9, day: 2, hour: 12))!
        XCTAssertEqual(allDaySchedule.policy(at: noon, calendar: calendar), .allowSystemSleep)
        XCTAssertNil(allDaySchedule.nextTransition(after: noon, calendar: calendar))
    }
}

@MainActor
private final class PresetScheduleManagerSpy: SleepScheduleManaging {
    var schedule: SleepSchedule
    private(set) var updatedSchedules: [SleepSchedule] = []

    init(schedule: SleepSchedule = .defaultSchedule) { self.schedule = schedule }
    func start() {}
    func updateSchedule(_ schedule: SleepSchedule) throws {
        self.schedule = schedule
        updatedSchedules.append(schedule)
    }
}

@MainActor
private final class PresetLoginItemManagerSpy: LoginItemManaging {
    var status: LoginItemStatus = .notRegistered
    var setEnabledRequests: [Bool] = []
    var openSettingsRequests = 0

    func currentStatus() -> LoginItemStatus { status }
    func setEnabled(_ enabled: Bool) throws {
        setEnabledRequests.append(enabled)
        status = enabled ? .enabled : .notRegistered
    }
    func openLoginItemsSettings() { openSettingsRequests += 1 }
}

@MainActor
private final class PresetSettingsErrorPresenterSpy: SleepSettingsErrorPresenting {
    private(set) var presentedErrors: [(title: String, message: String)] = []
    func presentError(title: String, message: String) {
        presentedErrors.append((title: title, message: message))
    }
}

@MainActor
private final class PresetPermissionManagerSpy: SystemSleepPermissionManaging {
    var status: SystemSleepPermissionStatus = .ready
    var repairResult: Result<SystemSleepPermissionStatus, Error> = .success(.ready)
    var currentStatusRequests = 0
    var repairRequests = 0

    func currentStatus(completion: @escaping @MainActor (SystemSleepPermissionStatus) -> Void) {
        currentStatusRequests += 1
        completion(status)
    }

    func repair(completion: @escaping @MainActor (Result<SystemSleepPermissionStatus, Error>) -> Void) {
        repairRequests += 1
        completion(repairResult)
    }
}
