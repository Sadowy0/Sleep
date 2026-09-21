import AppKit
import QuartzCore

@MainActor
private final class SleepStatusIconDisplayLinkTarget: NSObject {
    private weak var driver: SleepStatusIconAnimationDriver?

    init(driver: SleepStatusIconAnimationDriver) {
        self.driver = driver
    }

    @objc func displayLinkDidFire(_ displayLink: CADisplayLink) {
        driver?.displayLinkDidFire(displayLink)
    }
}

@MainActor
final class SleepStatusIconAnimationDriver {
    typealias ProgressHandler = @MainActor (Double) -> Void
    typealias CompletionHandler = @MainActor () -> Void

    private static let displayLinkFallbackInterval: TimeInterval = 1.0 / 60.0
    private static let maximumDisplayLinkFrameGap: TimeInterval = 0.05

    private let duration: TimeInterval
    private var displayLink: CADisplayLink?
    private var fallbackTimer: Timer?
    private var progressHandler: ProgressHandler?
    private var completionHandler: CompletionHandler?
    private var activeGeneration: Int?
    private var generation = 0
    private var displayLinkStartTimestamp: CFTimeInterval?
    private var displayLinkStartUptime: TimeInterval?
    private var lastDisplayLinkTickUptime: TimeInterval?
    private var initialRawProgress = 0.0
    private var usesFallback = false
    private lazy var displayLinkTarget = SleepStatusIconDisplayLinkTarget(
        driver: self
    )

    init(duration: TimeInterval) {
        precondition(duration > 0)
        self.duration = duration
    }

    isolated deinit {
        displayLink?.invalidate()
        fallbackTimer?.invalidate()
    }

    func start(
        on button: NSStatusBarButton,
        initialProgress: Double = 0,
        progress: @escaping ProgressHandler,
        completion: @escaping CompletionHandler
    ) {
        stop()
        generation &+= 1
        let generation = generation

        activeGeneration = generation
        progressHandler = progress
        completionHandler = completion
        displayLinkStartTimestamp = nil
        displayLinkStartUptime = nil
        lastDisplayLinkTickUptime = nil
        initialRawProgress = Self.inverseTimingProgress(initialProgress)
        usesFallback = false

        progress(Self.timingProgress(initialRawProgress))
        let displayLink = button.displayLink(
            target: displayLinkTarget,
            selector: #selector(SleepStatusIconDisplayLinkTarget.displayLinkDidFire(_:))
        )
        self.displayLink = displayLink
        displayLink.add(to: .main, forMode: .common)
        startFallbackWatchdog(for: generation)
    }

    func stop() {
        activeGeneration = nil
        clearAnimationResources()
    }

    fileprivate func displayLinkDidFire(_ displayLink: CADisplayLink) {
        guard
            self.displayLink === displayLink,
            !usesFallback,
            let generation = activeGeneration
        else {
            displayLink.invalidate()
            return
        }

        let tickUptime = ProcessInfo.processInfo.systemUptime
        lastDisplayLinkTickUptime = tickUptime
        let startTimestamp: CFTimeInterval
        if let displayLinkStartTimestamp {
            startTimestamp = displayLinkStartTimestamp
        } else {
            startTimestamp = displayLink.timestamp
            displayLinkStartTimestamp = startTimestamp
            displayLinkStartUptime = tickUptime
        }

        advance(
            elapsed: max(0, displayLink.timestamp - startTimestamp),
            generation: generation
        )
    }

    private func startFallbackWatchdog(for generation: Int) {
        fallbackTimer?.invalidate()
        let timer = Timer(timeInterval: Self.displayLinkFallbackInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.activeGeneration == generation else { return }
                if !self.usesFallback {
                    guard self.shouldUseFallback() else { return }
                    self.usesFallback = true
                    self.displayLink?.invalidate()
                    self.displayLink = nil
                    if self.displayLinkStartUptime == nil {
                        self.displayLinkStartUptime = ProcessInfo.processInfo.systemUptime
                    }
                }

                let startTime = self.displayLinkStartUptime ?? ProcessInfo.processInfo.systemUptime
                let elapsed = ProcessInfo.processInfo.systemUptime - startTime
                self.advance(elapsed: elapsed, generation: generation)
            }
        }
        fallbackTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func shouldUseFallback() -> Bool {
        guard let lastDisplayLinkTickUptime else {
            return true
        }

        return ProcessInfo.processInfo.systemUptime - lastDisplayLinkTickUptime
            >= Self.maximumDisplayLinkFrameGap
    }

    private func advance(elapsed: TimeInterval, generation: Int) {
        guard
            activeGeneration == generation,
            let progressHandler
        else {
            return
        }

        let rawProgress = min(max(initialRawProgress + elapsed / duration, 0), 1)
        progressHandler(Self.timingProgress(rawProgress))
        if rawProgress == 1 {
            finish(generation: generation)
        }
    }

    private func finish(generation: Int) {
        guard activeGeneration == generation else {
            return
        }

        let completionHandler = completionHandler
        activeGeneration = nil
        clearAnimationResources()
        completionHandler?()
    }

    private func clearAnimationResources() {
        displayLink?.invalidate()
        displayLink = nil
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        progressHandler = nil
        completionHandler = nil
        displayLinkStartTimestamp = nil
        displayLinkStartUptime = nil
        lastDisplayLinkTickUptime = nil
        initialRawProgress = 0
        usesFallback = false
    }

    /// Holds longer at both ends and is fastest at the midpoint.
    static func timingProgress(_ rawProgress: Double) -> Double {
        let progress = min(max(rawProgress, 0), 1)
        return progress * progress * progress
            * (progress * (progress * 6 - 15) + 10)
    }

    private static func inverseTimingProgress(_ visualProgress: Double) -> Double {
        let target = min(max(visualProgress, 0), 1)
        var lower = 0.0
        var upper = 1.0
        for _ in 0..<32 {
            let midpoint = (lower + upper) / 2
            if timingProgress(midpoint) < target {
                lower = midpoint
            } else {
                upper = midpoint
            }
        }
        return (lower + upper) / 2
    }
}
