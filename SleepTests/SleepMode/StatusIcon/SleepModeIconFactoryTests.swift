import Cocoa
import XCTest

@testable import Sleep

@MainActor
final class SleepModeIconFactoryTests: XCTestCase {
    func testFactoryCreatesTemplateImagesForExactlyTwoPolicies() {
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
        XCTAssertGreaterThan(allowed?.size.width ?? 0, 0)
        XCTAssertGreaterThan(prevented?.size.width ?? 0, 0)
        XCTAssertTrue(allowed?.isTemplate ?? false)
        XCTAssertTrue(prevented?.isTemplate ?? false)
        XCTAssertTrue(pending?.isTemplate ?? false)
        XCTAssertNotEqual(allowed?.tiffRepresentation, prevented?.tiffRepresentation)
        XCTAssertEqual(
            activationFrames.count,
            SleepModeIconTimeline.transitionFrameCount
        )
        XCTAssertEqual(
            deactivationFrames.count,
            SleepModeIconTimeline.transitionFrameCount
        )
        XCTAssertTrue(activationFrames.allSatisfy(\.isTemplate))
        XCTAssertTrue(deactivationFrames.allSatisfy(\.isTemplate))
        XCTAssertGreaterThanOrEqual(
            distinctTransitionImageCount(in: activationFrames),
            2
        )
        XCTAssertGreaterThanOrEqual(
            distinctTransitionImageCount(in: deactivationFrames),
            2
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
