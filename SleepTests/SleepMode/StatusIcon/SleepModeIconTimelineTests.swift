import XCTest

@testable import Sleep

final class SleepModeIconTimelineTests: XCTestCase {
    func testTimelineAnimatesTheMoonAndEachStarInSequence() {
        let activation = SleepModeIconTimeline.appearances(
            from: .preventSystemSleep,
            to: .allowSystemSleep
        )
        let deactivation = SleepModeIconTimeline.appearances(
            from: .allowSystemSleep,
            to: .preventSystemSleep
        )

        XCTAssertEqual(activation.first, SleepModeIconTimeline.disabled)
        XCTAssertEqual(activation.last, SleepModeIconTimeline.enabled)
        XCTAssertEqual(deactivation.first, SleepModeIconTimeline.enabled)
        XCTAssertEqual(deactivation.last, SleepModeIconTimeline.disabled)

        for appearance in activation {
            if appearance.firstStarProgress > 0 {
                XCTAssertEqual(appearance.moonFillProgress, 1)
            }
            if appearance.secondStarProgress > 0 {
                XCTAssertEqual(appearance.firstStarProgress, 1)
            }
        }

        for appearance in deactivation {
            if appearance.moonFillProgress < 1 {
                XCTAssertEqual(appearance.firstStarProgress, 0)
                XCTAssertEqual(appearance.secondStarProgress, 0)
            }
            if appearance.firstStarProgress < 1 {
                XCTAssertEqual(appearance.secondStarProgress, 0)
            }
        }
    }
}
