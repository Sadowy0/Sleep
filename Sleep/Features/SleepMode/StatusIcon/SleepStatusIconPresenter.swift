import Cocoa
import OSLog

@MainActor
protocol SleepStatusPresenting: AnyObject {
    func display(
        policy: SleepPolicy,
        statusDescription: String,
        animate: Bool
    )

    func displayPending(statusDescription: String)
    func refresh(animate: Bool)
}

@MainActor
final class SleepStatusIconPresenter: SleepStatusPresenting {
    private static let frameIndexPrecisionEpsilon = 0.000_001
    private weak var button: NSStatusBarButton?
    private let reduceMotionProvider: @MainActor () -> Bool
    private let animationDriver: SleepStatusIconAnimationDriver
    private var imageCache: [SleepPolicy: NSImage] = [:]
    private var activationFrameCache: [NSImage]?
    private var deactivationFrameCache: [NSImage]?
    private var displayedPolicy: SleepPolicy?
    private var activeTransition: (from: SleepPolicy, to: SleepPolicy, frameIndex: Int)?

    init(
        button: NSStatusBarButton?,
        reduceMotionProvider: @escaping @MainActor () -> Bool = {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        },
        animationDuration: TimeInterval = SleepModeIconTimeline.animationDuration
    ) {
        self.button = button
        self.reduceMotionProvider = reduceMotionProvider
        animationDriver = SleepStatusIconAnimationDriver(
            duration: animationDuration
        )
        button?.imageScaling = .scaleProportionallyDown
        button?.imagePosition = .imageOnly
        button?.title = ""
        button?.setAccessibilityLabel("Sleep")
    }

    func display(
        policy: SleepPolicy,
        statusDescription: String,
        animate: Bool
    ) {
        guard let button else { return }

        button.title = ""
        button.toolTip = statusDescription
        button.setAccessibilityValue(statusDescription)

        let previousPolicy = displayedPolicy
        if previousPolicy == policy, button.image != nil, button.imagePosition == .imageOnly {
            return
        }

        displayedPolicy = policy
        animationDriver.stop()

        guard let finalImage = image(for: policy) else {
            activeTransition = nil
            showFallback(on: button)
            return
        }

        button.imagePosition = .imageOnly
        guard
            animate,
            let previousPolicy,
            !reduceMotionProvider(),
            let frames = transitionFrames(from: previousPolicy, to: policy),
            frames.count > 1
        else {
            button.image = finalImage
            button.needsDisplay = true
            button.displayIfNeeded()
            return
        }

        if let activeTransition,
           policy == activeTransition.from,
           let reverseFrames = transitionFrames(from: activeTransition.to, to: activeTransition.from),
           !reverseFrames.isEmpty {
            let reverseStartIndex = (reverseFrames.count - 1) - activeTransition.frameIndex
            startTransition(
                on: button,
                frames: reverseFrames,
                from: activeTransition.to,
                to: activeTransition.from,
                initialFrameIndex: max(0, reverseStartIndex)
            )
            return
        }

        startTransition(
            on: button,
            frames: frames,
            from: previousPolicy,
            to: policy,
            initialFrameIndex: 0
        )
    }

    private func showFallback(on button: NSStatusBarButton) {
        if let moon = SleepModeIconFactory.pendingImage() {
            button.image = moon
            button.imagePosition = .imageOnly
        } else {
            button.title = "☾"
            button.imagePosition = .noImage
        }
    }

    /// Shows a neutral moon while the actual policy is still being read.
    func displayPending(statusDescription: String) {
        guard let button else { return }

        animationDriver.stop()
        activeTransition = nil
        displayedPolicy = nil
        button.title = ""
        showFallback(on: button)
        button.toolTip = statusDescription
        button.setAccessibilityValue(statusDescription)
    }

    func refresh(animate: Bool = true) {
        guard let button else { return }
        animationDriver.stop()
        activeTransition = nil
        guard let policy = displayedPolicy else {
            showFallback(on: button)
            return
        }
        button.title = ""
        button.imagePosition = .imageOnly
        if animate, !reduceMotionProvider() {
            let otherPolicy = policy.toggled
            if let frames = transitionFrames(from: otherPolicy, to: policy), !frames.isEmpty {
                let lastFrameIndex = frames.count - 1
                let finalFrame = frames[lastFrameIndex]
                imageCache[policy] = finalFrame
                animationDriver.start(
                    on: button,
                    progress: { [weak button] progress in
                        let index = min(
                            Int((progress * Double(lastFrameIndex) + Self.frameIndexPrecisionEpsilon).rounded(.down)),
                            lastFrameIndex
                        )
                        button?.image = frames[index]
                        button?.needsDisplay = true
                        button?.displayIfNeeded()
                    },
                    completion: { [weak button] in
                        button?.image = finalFrame
                        button?.needsDisplay = true
                        button?.displayIfNeeded()
                    }
                )
                return
            }
        }
        guard let image = image(for: policy) else {
            showFallback(on: button)
            return
        }
        button.image = image
        button.needsDisplay = true
        button.displayIfNeeded()
    }

    private func image(for policy: SleepPolicy) -> NSImage? {
        if let image = imageCache[policy] {
            return image
        }

        guard let image = SleepModeIconFactory.image(for: policy) else {
            Logger().error("Sleep icon rendering failed, using fallback")
            return nil
        }
        imageCache[policy] = image
        return image
    }

    private func startTransition(
        on button: NSStatusBarButton,
        frames: [NSImage],
        from: SleepPolicy,
        to: SleepPolicy,
        initialFrameIndex: Int
    ) {
        let lastFrameIndex = frames.count - 1
        let startIndex = min(max(initialFrameIndex, 0), lastFrameIndex)
        let finalFrame = frames[lastFrameIndex]
        imageCache[to] = finalFrame
        activeTransition = (from: from, to: to, frameIndex: startIndex)

        animationDriver.start(
            on: button,
            initialProgress: Double(startIndex) / Double(lastFrameIndex),
            progress: { [weak self, weak button] progress in
                let index = min(
                    Int((progress * Double(lastFrameIndex) + Self.frameIndexPrecisionEpsilon).rounded(.down)),
                    lastFrameIndex
                )
                self?.activeTransition?.frameIndex = index
                button?.image = frames[index]
                button?.needsDisplay = true
                button?.displayIfNeeded()
            },
            completion: { [weak self, weak button] in
                self?.activeTransition = nil
                button?.image = finalFrame
                button?.needsDisplay = true
                button?.displayIfNeeded()
            }
        )
    }

    private func activationFrames() -> [NSImage]? {
        if let activationFrameCache {
            return activationFrameCache
        }

        let frames = SleepModeIconFactory.transitionFrames(
            from: .preventSystemSleep,
            to: .allowSystemSleep
        )
        guard !frames.isEmpty else { return nil }
        activationFrameCache = frames
        return frames
    }

    private func deactivationFrames() -> [NSImage]? {
        if let deactivationFrameCache {
            return deactivationFrameCache
        }

        let frames = SleepModeIconFactory.transitionFrames(
            from: .allowSystemSleep,
            to: .preventSystemSleep
        )
        guard !frames.isEmpty else { return nil }
        deactivationFrameCache = frames
        return frames
    }

    private func transitionFrames(
        from previousPolicy: SleepPolicy,
        to policy: SleepPolicy
    ) -> [NSImage]? {
        switch (previousPolicy, policy) {
        case (.preventSystemSleep, .allowSystemSleep):
            activationFrames()
        case (.allowSystemSleep, .preventSystemSleep):
            deactivationFrames()
        default:
            nil
        }
    }
}
