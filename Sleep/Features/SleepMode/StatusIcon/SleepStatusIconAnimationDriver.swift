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

    private static let displayLinkFallbackDelay: Duration = .milliseconds(50)
    private static let displayLinkFallbackFrameInterval: Duration = .milliseconds(16)
    private static let maximumDisplayLinkFrameGap: TimeInterval = 0.12

    private let duration: TimeInterval
    private var displayLink: CADisplayLink?
    private var fallbackTask: Task<Void, Never>?
    private var progressHandler: ProgressHandler?
    private var completionHandler: CompletionHandler?
    private var activeGeneration: Int?
    private var generation = 0
    private var displayLinkStartTimestamp: CFTimeInterval?
    private var displayLinkStartUptime: TimeInterval?
    private var lastDisplayLinkTickUptime: TimeInterval?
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
        fallbackTask?.cancel()
    }

    func start(
        on button: NSStatusBarButton,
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
        usesFallback = false

        progress(0)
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
        let fallbackDelay = Self.displayLinkFallbackDelay
        let fallbackFrameInterval = Self.displayLinkFallbackFrameInterval
        fallbackTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: fallbackDelay)
                } catch {
                    return
                }

                guard
                    let self,
                    self.activeGeneration == generation,
                    !self.usesFallback
                else {
                    return
                }

                guard self.shouldUseFallback() else {
                    continue
                }

                self.usesFallback = true
                self.displayLink?.invalidate()
                self.displayLink = nil
                let startTime =
                    self.displayLinkStartUptime
                    ?? ProcessInfo.processInfo.systemUptime

                while !Task.isCancelled {
                    let elapsed = ProcessInfo.processInfo.systemUptime - startTime
                    self.advance(elapsed: elapsed, generation: generation)
                    guard
                        self.activeGeneration == generation,
                        elapsed < self.duration
                    else {
                        return
                    }

                    do {
                        try await Task.sleep(for: fallbackFrameInterval)
                    } catch {
                        return
                    }
                }
            }
        }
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

        let progress = min(max(elapsed / duration, 0), 1)
        progressHandler(progress)
        if progress == 1 {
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
        fallbackTask?.cancel()
        fallbackTask = nil
        progressHandler = nil
        completionHandler = nil
        displayLinkStartTimestamp = nil
        displayLinkStartUptime = nil
        lastDisplayLinkTickUptime = nil
        usesFallback = false
    }
}
