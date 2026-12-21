import AppKit
import Foundation

/// Keeps a saved daily schedule aligned with the verified persistent policy.
/// It never launches a command itself; every policy operation goes through the
/// existing domain protocol and is therefore independently verified.
@MainActor
final class SleepScheduleCoordinator: SleepScheduleManaging {
    private static let retryDelay: TimeInterval = 30

    private let store: any SleepScheduleStoring
    private let sleepController: any SleepPolicyControlling
    private let notificationCenter: NotificationCenter
    private let workspaceNotificationCenter: NotificationCenter
    private let now: () -> Date
    private var calendar: Calendar
    private let observesSystemEvents: Bool
    private var transitionTimer: Timer?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var didStart = false
    private var evaluationInFlight = false
    private var evaluationRequestedAgain = false
    private var needsManualPolicySnapshot = false

    private(set) var schedule: SleepSchedule

    init(
        store: any SleepScheduleStoring,
        sleepController: any SleepPolicyControlling,
        notificationCenter: NotificationCenter = .default,
        workspaceNotificationCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .autoupdatingCurrent,
        observesSystemEvents: Bool = true
    ) {
        self.store = store
        self.sleepController = sleepController
        self.notificationCenter = notificationCenter
        self.workspaceNotificationCenter = workspaceNotificationCenter
        self.now = now
        self.calendar = calendar
        self.observesSystemEvents = observesSystemEvents
        schedule = store.loadSchedule()
    }

    isolated deinit {
        transitionTimer?.invalidate()
        for (center, observer) in observers {
            center.removeObserver(observer)
        }
    }

    func start() {
        guard !didStart else { return }
        didStart = true
        if observesSystemEvents {
            observeSystemEvents()
        }
        if schedule.isEnabled && store.loadManualPolicy() == nil {
            needsManualPolicySnapshot = true
        }
        rescheduleAndEvaluate()
    }

    func updateSchedule(_ schedule: SleepSchedule) throws {
        guard schedule.isValid else {
            throw SleepScheduleError.invalidTimes
        }

        let wasEnabled = self.schedule.isEnabled
        self.schedule = schedule
        store.saveSchedule(schedule)

        if wasEnabled && !schedule.isEnabled {
            restoreManualPolicy()
            return
        }

        if !wasEnabled && schedule.isEnabled {
            needsManualPolicySnapshot = true
        }

        rescheduleAndEvaluate()
    }

    private func observeSystemEvents() {
        observe(.NSSystemClockDidChange, in: notificationCenter)
        observe(.NSSystemTimeZoneDidChange, in: notificationCenter) { [weak self] in
            guard let self else { return }
            self.calendar = .autoupdatingCurrent
            self.rescheduleAndEvaluate()
        }
        observe(.NSCalendarDayChanged, in: notificationCenter)
        observe(NSWorkspace.didWakeNotification, in: workspaceNotificationCenter)
        observe(NSWorkspace.screensDidWakeNotification, in: workspaceNotificationCenter)
        observe(NSWorkspace.willSleepNotification, in: workspaceNotificationCenter) { [weak self] in
            self?.transitionTimer?.invalidate()
            self?.transitionTimer = nil
        }
    }

    private func observe(
        _ name: Notification.Name,
        in center: NotificationCenter,
        handler: (@MainActor () -> Void)? = nil
    ) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let handler {
                    handler()
                } else {
                    self?.rescheduleAndEvaluate()
                }
            }
        }
        observers.append((center, observer))
    }

    private func rescheduleAndEvaluate() {
        transitionTimer?.invalidate()
        transitionTimer = nil

        if let transitionDate = schedule.nextTransition(after: now(), calendar: calendar) {
            let timer = Timer(fire: transitionDate, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.rescheduleAndEvaluate()
                }
            }
            transitionTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }

        evaluateCurrentSchedule()
    }

    func evaluateCurrentSchedule() {
        guard let desiredPolicy = schedule.policy(at: now(), calendar: calendar) else {
            return
        }

        guard !evaluationInFlight else {
            evaluationRequestedAgain = true
            return
        }
        evaluationInFlight = true

        sleepController.currentPolicy { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let currentPolicy):
                if self.needsManualPolicySnapshot {
                    self.needsManualPolicySnapshot = false
                    self.store.saveManualPolicy(currentPolicy)
                }

                guard self.schedule.isEnabled, !self.evaluationRequestedAgain else {
                    self.finishEvaluation()
                    return
                }

                if currentPolicy == desiredPolicy {
                    self.finishEvaluation()
                } else {
                    self.sleepController.setPolicy(desiredPolicy) { [weak self] result in
                        switch result {
                        case .success:
                            self?.finishEvaluation()
                        case .failure:
                            self?.finishEvaluation(scheduleRetry: true)
                        }
                    }
                }
            case .failure:
                self.finishEvaluation(scheduleRetry: true)
            }
        }
    }

    private func restoreManualPolicy() {
        transitionTimer?.invalidate()
        transitionTimer = nil
        needsManualPolicySnapshot = false

        guard !evaluationInFlight else {
            evaluationRequestedAgain = true
            return
        }
        evaluationInFlight = true

        let targetPolicy = store.loadManualPolicy() ?? .allowSystemSleep

        sleepController.currentPolicy { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let currentPolicy):
                if self.evaluationRequestedAgain || self.schedule.isEnabled || currentPolicy == targetPolicy {
                    self.finishEvaluation()
                } else {
                    self.sleepController.setPolicy(targetPolicy) { [weak self] result in
                        switch result {
                        case .success:
                            self?.finishEvaluation()
                        case .failure:
                            self?.finishEvaluation(scheduleRetry: false)
                        }
                    }
                }
            case .failure:
                self.finishEvaluation(scheduleRetry: false)
            }
        }
    }

    private func finishEvaluation(scheduleRetry: Bool = false) {
        evaluationInFlight = false

        if evaluationRequestedAgain {
            evaluationRequestedAgain = false
            if schedule.isEnabled {
                evaluateCurrentSchedule()
            } else {
                restoreManualPolicy()
            }
            return
        }

        guard scheduleRetry, schedule.isEnabled else { return }
        transitionTimer?.invalidate()
        let retryTimer = Timer(timeInterval: Self.retryDelay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.rescheduleAndEvaluate()
            }
        }
        transitionTimer = retryTimer
        RunLoop.main.add(retryTimer, forMode: .common)
    }
}
