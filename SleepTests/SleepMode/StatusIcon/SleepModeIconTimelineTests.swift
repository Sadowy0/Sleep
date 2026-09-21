import XCTest

@testable import Sleep

final class SleepModeIconTimelineTests: XCTestCase {
    func testTimelineMovesBetweenSunAndMoonInSequence() {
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
        XCTAssertEqual(SleepModeIconTimeline.transitionFrameCount, 169)

        for appearance in activation {
            if appearance.firstStarProgress > 0 {
                XCTAssertEqual(appearance.moonFillProgress, 1)
            }
            if appearance.moonFillProgress > 0 {
                XCTAssertEqual(appearance.sunProgress, 0)
            }
        }

        for appearance in deactivation {
            if appearance.moonScale < 1 {
                XCTAssertEqual(appearance.firstStarProgress, 0)
                XCTAssertEqual(appearance.secondStarProgress, 0)
            }
            if appearance.sunProgress > 0 {
                XCTAssertEqual(appearance.moonFillProgress, 0)
            }
        }

        XCTAssertTrue(deactivation.allSatisfy { $0.sunVerticalOffset == 0 })
        XCTAssertTrue(deactivation.contains { $0.moonVerticalOffset < 0 })
        XCTAssertTrue(deactivation.contains { $0.moonScale > 0 && $0.moonScale < 1 })
        XCTAssertTrue(deactivation.contains { $0.sunProgress > 0 && $0.sunProgress < 1 })

        for appearance in deactivation where appearance.sunDiscProgress > 0 {
            XCTAssertEqual(appearance.moonFillProgress, 0)
            XCTAssertEqual(appearance.moonOpacity, 0)
        }
        for appearance in deactivation where appearance.moonVerticalOffset < 0 {
            XCTAssertEqual(appearance.moonFillProgress, 0)
            XCTAssertEqual(appearance.firstStarProgress, 0)
            XCTAssertEqual(appearance.secondStarProgress, 0)
        }
        for appearance in deactivation {
            for index in 1..<appearance.sunRayProgresses.count where appearance.sunRayProgresses[index] > 0 {
                XCTAssertEqual(appearance.sunRayProgresses[index - 1], 1)
            }
        }
    }
}
