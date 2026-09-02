import Foundation

struct SleepModeIconAppearance: Equatable {
    let moonFillProgress: CGFloat
    let firstStarProgress: CGFloat
    let secondStarProgress: CGFloat
}

enum SleepModeIconTimeline {
    /// Samples enough visual states for one distinct image per ProMotion frame
    /// during the 0.48-second transition, with extra interpolation headroom.
    static let transitionFrameCount = 121

    static let enabled = SleepModeIconAppearance(
        moonFillProgress: 1,
        firstStarProgress: 1,
        secondStarProgress: 1
    )
    static let disabled = SleepModeIconAppearance(
        moonFillProgress: 0,
        firstStarProgress: 0,
        secondStarProgress: 0
    )

    static func appearance(for policy: SleepPolicy) -> SleepModeIconAppearance {
        switch policy {
        case .allowSystemSleep:
            enabled
        case .preventSystemSleep:
            disabled
        }
    }

    static func appearances(
        from previousPolicy: SleepPolicy,
        to policy: SleepPolicy
    ) -> [SleepModeIconAppearance] {
        switch (previousPolicy, policy) {
        case (.preventSystemSleep, .allowSystemSleep):
            activationAppearances
        case (.allowSystemSleep, .preventSystemSleep):
            deactivationAppearances
        default:
            []
        }
    }

    private static let activationAppearances: [SleepModeIconAppearance] = (0..<transitionFrameCount).map {
        index in
        let progress = CGFloat(index) / CGFloat(transitionFrameCount - 1)
        return SleepModeIconAppearance(
            moonFillProgress: phase(progress, from: 0, to: 0.50),
            firstStarProgress: phase(progress, from: 0.50, to: 0.74),
            secondStarProgress: phase(progress, from: 0.74, to: 1)
        )
    }

    private static let deactivationAppearances = Array(
        activationAppearances.reversed()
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
}
