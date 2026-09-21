import Foundation

struct SleepModeIconAppearance: Equatable {
    let moonFillProgress: CGFloat
    let firstStarProgress: CGFloat
    let secondStarProgress: CGFloat
    let moonOpacity: CGFloat
    let moonScale: CGFloat
    let sunDiscProgress: CGFloat
    let sunRayProgresses: [CGFloat]
    let moonVerticalOffset: CGFloat
    let sunVerticalOffset: CGFloat

    var sunProgress: CGFloat { sunDiscProgress }
}

enum SleepModeIconTimeline {
    static let animationDuration: TimeInterval = 1.4
    /// 120 Hz samples across the full 1.4-second transition, including endpoints.
    static let transitionFrameCount = 169
    static let sunRayCount = 8

    static let enabled = SleepModeIconAppearance(
        moonFillProgress: 1,
        firstStarProgress: 1,
        secondStarProgress: 1,
        moonOpacity: 1,
        moonScale: 1,
        sunDiscProgress: 0,
        sunRayProgresses: Array(repeating: 0, count: sunRayCount),
        moonVerticalOffset: 0,
        sunVerticalOffset: 0
    )
    static let disabled = SleepModeIconAppearance(
        moonFillProgress: 0,
        firstStarProgress: 0,
        secondStarProgress: 0,
        moonOpacity: 0,
        moonScale: 0,
        sunDiscProgress: 1,
        sunRayProgresses: Array(repeating: 1, count: sunRayCount),
        moonVerticalOffset: -7,
        sunVerticalOffset: 0
    )

    static func appearances(
        from previousPolicy: SleepPolicy,
        to policy: SleepPolicy
    ) -> [SleepModeIconAppearance] {
        switch (previousPolicy, policy) {
        case (.preventSystemSleep, .allowSystemSleep):
            sunToMoonAppearances
        case (.allowSystemSleep, .preventSystemSleep):
            moonToSunAppearances
        default:
            []
        }
    }

    /// Stars disappear first, then the gray moon outline descends and fades away.
    /// The sun grows from the fixed center and its eight rays build one after another.
    private static let moonToSunAppearances: [SleepModeIconAppearance] = (0..<transitionFrameCount).map {
        index in
        let progress = CGFloat(index) / CGFloat(transitionFrameCount - 1)
        let moonExit = phase(progress, from: 0.48, to: 0.64)
        let sunDisc = phase(progress, from: 0.67, to: 0.82)
        return SleepModeIconAppearance(
            moonFillProgress: 1 - phase(progress, from: 0.26, to: 0.44),
            firstStarProgress: 1 - phase(progress, from: 0.08, to: 0.24),
            secondStarProgress: 1 - phase(progress, from: 0, to: 0.16),
            moonOpacity: 1 - moonExit,
            moonScale: 1 - moonExit,
            sunDiscProgress: sunDisc,
            sunRayProgresses: sunRayProgresses(at: progress),
            moonVerticalOffset: -7 * moonExit,
            sunVerticalOffset: 0
        )
    }

    private static let sunToMoonAppearances = Array(
        moonToSunAppearances.reversed()
    )

    private static func phase(
        _ progress: CGFloat,
        from start: CGFloat,
        to end: CGFloat
    ) -> CGFloat {
        guard progress > start else {
            return 0
        }
        guard progress < end else {
            return 1
        }
        return (progress - start) / (end - start)
    }

    private static func sunRayProgresses(at progress: CGFloat) -> [CGFloat] {
        (0..<sunRayCount).map { index in
            let start = 0.80 + CGFloat(index) * 0.025
            return phase(progress, from: start, to: min(start + 0.025, 1))
        }
    }
}
