import Cocoa
import XCTest

@testable import Sleep

@MainActor
final class SleepModeIconFactoryTests: XCTestCase {
    func testFactoryCreatesNonTemplateImagesForExactlyTwoPolicies() {
        let allowed = SleepModeIconFactory.image(for: .allowSystemSleep)
        let prevented = SleepModeIconFactory.image(for: .preventSystemSleep)
        let pending = SleepModeIconFactory.pendingImage()
        let activationFrames = SleepModeIconFactory.transitionFrames(
            from: .preventSystemSleep,
            to: .allowSystemSleep
        )
        let deactivationFrames = SleepModeIconFactory.transitionFrames(
            from: .allowSystemSleep,
            to: .preventSystemSleep
        )

        XCTAssertNotNil(allowed)
        XCTAssertNotNil(prevented)
        XCTAssertNotNil(pending)
        XCTAssertEqual(allowed?.size, NSSize(width: 22, height: 22))
        XCTAssertEqual(prevented?.size, NSSize(width: 22, height: 22))
        XCTAssertFalse(allowed?.isTemplate ?? true)
        XCTAssertFalse(prevented?.isTemplate ?? true)
        XCTAssertFalse(pending?.isTemplate ?? true)
        XCTAssertNotEqual(allowed?.tiffRepresentation, prevented?.tiffRepresentation)
        XCTAssertEqual(
            activationFrames.count,
            SleepModeIconTimeline.transitionFrameCount
        )
        XCTAssertEqual(
            deactivationFrames.count,
            SleepModeIconTimeline.transitionFrameCount
        )
        XCTAssertTrue(activationFrames.allSatisfy { !$0.isTemplate })
        XCTAssertTrue(deactivationFrames.allSatisfy { !$0.isTemplate })
        XCTAssertGreaterThan(
            distinctTransitionImageCount(in: activationFrames),
            activationFrames.count / 2
        )
        XCTAssertGreaterThan(
            distinctTransitionImageCount(in: deactivationFrames),
            deactivationFrames.count / 2
        )
        XCTAssertEqual(
            activationFrames.last?.tiffRepresentation,
            allowed?.tiffRepresentation
        )
        XCTAssertEqual(
            activationFrames.first?.tiffRepresentation,
            prevented?.tiffRepresentation
        )
        XCTAssertEqual(
            deactivationFrames.first?.tiffRepresentation,
            allowed?.tiffRepresentation
        )
        XCTAssertEqual(
            deactivationFrames.last?.tiffRepresentation,
            prevented?.tiffRepresentation
        )
    }

    private func distinctTransitionImageCount(in images: [NSImage]) -> Int {
        Set(images.compactMap(\.tiffRepresentation)).count
    }
}
