import XCTest
@testable import Sleep

@MainActor
final class FocusLowPowerModeCoordinatorTests: XCTestCase {
    func testLowPowerModeRequiresSunDopplerFocusAndBatteryThenRestoresBaseline() {
        let defaults = temporaryDefaults()
        let setting = BatteryLowPowerModeSettingSpy()
        var lowPowerModeIsEnabled = false
        setting.onSet = { lowPowerModeIsEnabled = $0 }
        let coordinator = FocusLowPowerModeCoordinator(
            setting: setting,
            defaults: defaults,
            lowPowerModeIsEnabled: { lowPowerModeIsEnabled }
        )

        coordinator.update(sleepIsPrevented: false, dopplerFocusIsActive: true, onBattery: true)
        coordinator.update(sleepIsPrevented: true, dopplerFocusIsActive: false, onBattery: true)
        coordinator.update(sleepIsPrevented: true, dopplerFocusIsActive: true, onBattery: false)
        XCTAssertTrue(setting.values.isEmpty)

        coordinator.update(sleepIsPrevented: true, dopplerFocusIsActive: true, onBattery: true)
        XCTAssertEqual(setting.values, [true])
        XCTAssertTrue(lowPowerModeIsEnabled)

        coordinator.update(sleepIsPrevented: false, dopplerFocusIsActive: true, onBattery: true)
        XCTAssertEqual(setting.values, [true, false])
        XCTAssertFalse(lowPowerModeIsEnabled)
        XCTAssertNil(defaults.object(forKey: "sleep.focus.batteryLowPowerModeOriginal"))
    }

    func testExistingLowPowerModePreferenceIsPreserved() {
        let defaults = temporaryDefaults()
        let setting = BatteryLowPowerModeSettingSpy()
        let coordinator = FocusLowPowerModeCoordinator(
            setting: setting,
            defaults: defaults,
            lowPowerModeIsEnabled: { true }
        )

        coordinator.update(sleepIsPrevented: true, dopplerFocusIsActive: true, onBattery: true)
        coordinator.update(sleepIsPrevented: false, dopplerFocusIsActive: true, onBattery: true)

        XCTAssertTrue(setting.values.isEmpty)
        XCTAssertNil(defaults.object(forKey: "sleep.focus.batteryLowPowerModeOriginal"))
    }

    func testStopDuringEnableRestoresBaseline() {
        let setting = BatteryLowPowerModeSettingSpy()
        let coordinator = FocusLowPowerModeCoordinator(
            setting: setting, defaults: temporaryDefaults(), lowPowerModeIsEnabled: { false }
        )
        setting.onSet = { enabled in
            if enabled {
                coordinator.update(sleepIsPrevented: false, dopplerFocusIsActive: false, onBattery: true)
            }
        }
        coordinator.update(sleepIsPrevented: true, dopplerFocusIsActive: true, onBattery: true)
        XCTAssertEqual(setting.values, [true, false])
    }

    func testRestoresBatteryLowPowerModeWhenFocusStopsOnExternalPower() {
        let defaults = temporaryDefaults()
        let setting = BatteryLowPowerModeSettingSpy()
        var lowPowerModeIsEnabled = false
        setting.onSet = { lowPowerModeIsEnabled = $0 }
        let coordinator = FocusLowPowerModeCoordinator(
            setting: setting,
            defaults: defaults,
            lowPowerModeIsEnabled: { lowPowerModeIsEnabled }
        )

        coordinator.update(sleepIsPrevented: true, dopplerFocusIsActive: true, onBattery: true)
        XCTAssertEqual(setting.values, [true])

        coordinator.update(sleepIsPrevented: true, dopplerFocusIsActive: true, onBattery: false)
        XCTAssertEqual(setting.values, [true, false])
        XCTAssertNil(defaults.object(forKey: "sleep.focus.batteryLowPowerModeOriginal"))

        coordinator.update(sleepIsPrevented: false, dopplerFocusIsActive: true, onBattery: false)
        XCTAssertEqual(setting.values, [true, false])
        XCTAssertNil(defaults.object(forKey: "sleep.focus.batteryLowPowerModeOriginal"))
    }

    private func temporaryDefaults() -> UserDefaults {
        let suite = "SleepFocusLowPowerMode-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }
}

@MainActor
private final class BatteryLowPowerModeSettingSpy: BatteryLowPowerModeSetting {
    private(set) var values: [Bool] = []
    var onSet: ((Bool) -> Void)?

    func setBatteryLowPowerMode(
        _ enabled: Bool,
        completion: @escaping @MainActor (Result<Void, Error>) -> Void
    ) {
        values.append(enabled)
        onSet?(enabled)
        completion(.success(()))
    }

    func restoreBatteryLowPowerModeWithoutPrompt(_ enabled: Bool, completion: @escaping @MainActor (Result<Void, Error>) -> Void) {
        values.append(enabled)
        onSet?(enabled)
        completion(.success(()))
    }
}
