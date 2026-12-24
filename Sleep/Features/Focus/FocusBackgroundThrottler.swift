import CoreAudio
import Darwin
import Foundation
import IOKit.pwr_mgt

struct FocusProcessIdentity: Codable, Equatable, Sendable {
    let processIdentifier: Int32
    let startSeconds: UInt64
    let startMicroseconds: UInt64
    let userIdentifier: UInt32
    let isExternallyBackgrounded: Bool
    let executablePath: String
    let threadCount: Int

    init(
        processIdentifier: Int32, startSeconds: UInt64, startMicroseconds: UInt64,
        userIdentifier: UInt32, isExternallyBackgrounded: Bool, executablePath: String,
        threadCount: Int = 0
    ) {
        self.processIdentifier = processIdentifier
        self.startSeconds = startSeconds
        self.startMicroseconds = startMicroseconds
        self.userIdentifier = userIdentifier
        self.isExternallyBackgrounded = isExternallyBackgrounded
        self.executablePath = executablePath
        self.threadCount = threadCount
    }
}

struct FocusThrottledProcess: Codable, Equatable, Sendable {
    let rootProcessIdentifier: Int32
    let processIdentifier: Int32
    let startSeconds: UInt64
    let startMicroseconds: UInt64
    let bundleIdentifier: String
    let threadCount: Int?
}

struct FocusPowerAssertionSnapshot: Equatable, Sendable {
    let displayAssertionPIDs: Set<Int32>
    let activeWorkAssertionPIDs: Set<Int32>

    static let empty = FocusPowerAssertionSnapshot(
        displayAssertionPIDs: [],
        activeWorkAssertionPIDs: []
    )
}

@MainActor
protocol FocusProcessControlling: AnyObject {
    var currentProcessIdentifier: Int32 { get }
    var currentUserIdentifier: UInt32 { get }
    func identity(for processIdentifier: Int32) -> FocusProcessIdentity?
    func childProcessIdentifiers(of processIdentifier: Int32) -> [Int32]
    func setBackgroundPriority(for processIdentifier: Int32, enabled: Bool) -> Bool
    func powerAssertionSnapshot() -> FocusPowerAssertionSnapshot
}

@MainActor
protocol FocusProcessThrottling: AnyObject {
    var throttledRootProcessIdentifiers: Set<Int32> { get }
    var throttledApplicationCount: Int { get }
    var throttledProcessCount: Int { get }
    var throttledThreadCount: Int { get }
    func powerAssertionSnapshot() -> FocusPowerAssertionSnapshot
    func throttle(
        rootApplication: FocusRunningApplication,
        protectedPathPrefixes: [String],
        assertions: FocusPowerAssertionSnapshot
    ) -> Bool
    func isThrottled(rootProcessIdentifier: Int32) -> Bool
    func restoreAssertingRoots(assertions: FocusPowerAssertionSnapshot)
    func restore(rootProcessIdentifier: Int32)
    func restoreAll()
    func restoreOrphanedProcesses()
    func pruneTerminated()
}

@MainActor
final class DarwinFocusProcessController: FocusProcessControlling {
    var currentProcessIdentifier: Int32 { Darwin.getpid() }
    var currentUserIdentifier: UInt32 { Darwin.getuid() }

    func identity(for processIdentifier: Int32) -> FocusProcessIdentity? {
        guard processIdentifier > 1 else { return nil }
        var info = proc_bsdinfo()
        let expectedSize = Int32(MemoryLayout<proc_bsdinfo>.stride)
        guard proc_pidinfo(processIdentifier, PROC_PIDTBSDINFO, 0, &info, expectedSize) == expectedSize else { return nil }
        let executablePath = readExecutablePath(for: processIdentifier)
        let isExternalBG = (info.pbi_flags & UInt32(PROC_FLAG_EXT_DARWINBG)) != 0
        var taskInfo = proc_taskinfo()
        let taskSize = Int32(MemoryLayout<proc_taskinfo>.stride)
        let threads = proc_pidinfo(processIdentifier, PROC_PIDTASKINFO, 0, &taskInfo, taskSize) == taskSize
            ? max(0, Int(taskInfo.pti_threadnum)) : 0
        return FocusProcessIdentity(processIdentifier: processIdentifier, startSeconds: info.pbi_start_tvsec,
            startMicroseconds: info.pbi_start_tvusec, userIdentifier: info.pbi_uid,
            isExternallyBackgrounded: isExternalBG, executablePath: executablePath, threadCount: threads)
    }

    func childProcessIdentifiers(of processIdentifier: Int32) -> [Int32] {
        guard processIdentifier > 1 else { return [] }
        let capacity = 256
        var buffer = [pid_t](repeating: 0, count: capacity)
        let count = buffer.withUnsafeMutableBytes { proc_listchildpids(processIdentifier, $0.baseAddress, Int32($0.count)) }
        guard count > 0 else { return [] }
        return Array(buffer.prefix(min(Int(count), capacity))).filter { $0 > 1 }
    }

    func setBackgroundPriority(for processIdentifier: Int32, enabled: Bool) -> Bool {
        guard processIdentifier > 1, processIdentifier != currentProcessIdentifier else {
            return false
        }
        let priority: Int32 = enabled ? PRIO_DARWIN_BG : 0
        return Darwin.setpriority(PRIO_DARWIN_PROCESS, id_t(processIdentifier), priority) == 0
    }

    private static let snapshotTTL: TimeInterval = 2.5
    private static let snapshotLock = NSLock()
    private static let ipcQueue = DispatchQueue(label: "io.github.sadowy0.sleep.power-ipc", qos: .background)
    nonisolated(unsafe) private static var cachedSnapshot: FocusPowerAssertionSnapshot = .empty
    nonisolated(unsafe) private static var lastSnapshotTime: TimeInterval = 0
    nonisolated(unsafe) private static var snapshotRefreshInFlight = false

    /// Non-blocking snapshot so @MainActor never waits on `powerd` or `coreaudiod` XPC IPC.
    func powerAssertionSnapshot() -> FocusPowerAssertionSnapshot {
        let now = ProcessInfo.processInfo.systemUptime
        Self.snapshotLock.lock()
        let snapshot = Self.cachedSnapshot
        let isStale = Self.lastSnapshotTime == 0 || now - Self.lastSnapshotTime >= Self.snapshotTTL
        let shouldRefresh = isStale && !Self.snapshotRefreshInFlight
        if shouldRefresh { Self.snapshotRefreshInFlight = true }
        Self.snapshotLock.unlock()
        if shouldRefresh {
            Self.ipcQueue.async {
                let fresh = Self.fetchPowerAssertionSnapshot()
                let completedAt = ProcessInfo.processInfo.systemUptime
                Self.snapshotLock.lock()
                Self.cachedSnapshot = fresh
                Self.lastSnapshotTime = completedAt
                Self.snapshotRefreshInFlight = false
                Self.snapshotLock.unlock()
            }
        }
        return snapshot
    }

    private static func fetchPowerAssertionSnapshot() -> FocusPowerAssertionSnapshot {
        var rawAssertions: Unmanaged<CFDictionary>?
        var displayPIDs: Set<Int32> = [], workPIDs: Set<Int32> = []
        if IOPMCopyAssertionsByProcess(&rawAssertions) == kIOReturnSuccess,
           let dictionary = rawAssertions?.takeRetainedValue() as? [Int32: [[String: Any]]] {
            let displayTypes: Set<String> = [kIOPMAssertionTypePreventUserIdleDisplaySleep, kIOPMAssertionTypeNoDisplaySleep]
            let workTypes = displayTypes.union([kIOPMAssertionTypePreventUserIdleSystemSleep, kIOPMAssertionTypeNoIdleSleep])
            for (pid, assertions) in dictionary {
                for assertion in assertions {
                    guard let level = assertion[kIOPMAssertionLevelKey as String] as? Int, level > 0,
                          let type = assertion[kIOPMAssertionTypeKey as String] as? String else { continue }
                    if displayTypes.contains(type) { displayPIDs.insert(pid) }
                    if workTypes.contains(type) { workPIDs.insert(pid) }
                }
            }
        }
        return FocusPowerAssertionSnapshot(displayAssertionPIDs: displayPIDs,
            activeWorkAssertionPIDs: workPIDs.union(activeAudioOutputPIDs()))
    }

    private static func activeAudioOutputPIDs() -> Set<Int32> {
        var listAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &listAddr, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioObjectID>.stride
        var ids = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &listAddr, 0, nil, &size, &ids) == noErr else { return [] }
        var active: Set<Int32> = []
        var runAddr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunningOutput,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
        )
        var pidAddr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
        )
        for id in ids {
            var running: UInt32 = 0; var rsz = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectGetPropertyData(id, &runAddr, 0, nil, &rsz, &running) == noErr, running != 0 else { continue }
            var pid: pid_t = 0; var psz = UInt32(MemoryLayout<pid_t>.size)
            if AudioObjectGetPropertyData(id, &pidAddr, 0, nil, &psz, &pid) == noErr, pid > 1 { active.insert(pid) }
        }
        return active
    }

    private func readExecutablePath(for processIdentifier: Int32) -> String {
        let bufferSize = Int(MAXPATHLEN) * 4
        var buffer = [CChar](repeating: 0, count: bufferSize)
        let length = proc_pidpath(processIdentifier, &buffer, UInt32(bufferSize))
        guard length > 0 else { return "" }
        let bytes = buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}

/// Applies reversible Darwin background priority (`PRIO_DARWIN_BG` / `PROC_FLAG_EXT_DARWINBG`)
/// to inactive non-target app process trees so Apple Silicon schedules them on E-cores with
/// throttled disk and new network I/O, without terminating or freezing IPC with `SIGSTOP`.
@MainActor
final class FocusBackgroundThrottler: FocusProcessThrottling {
    private static let persistedKey = "sleep.focus.throttledProcesses"
    private static let maxTreeDepth = 6
    private static let maxDescendantsPerRoot = 256
    private static let coreServicePrefixes = [
        "/System/Library/CoreServices/",
        "/usr/"
    ]

    private let control: any FocusProcessControlling
    private let defaults: UserDefaults?
    private let sleepAppPath: String
    private var entriesByPID: [Int32: FocusThrottledProcess] = [:]

    var throttledRootProcessIdentifiers: Set<Int32> { Set(entriesByPID.values.map(\.rootProcessIdentifier)) }
    var throttledApplicationCount: Int { throttledRootProcessIdentifiers.count }
    var throttledProcessCount: Int { entriesByPID.count }
    var throttledThreadCount: Int { entriesByPID.values.reduce(0) { $0 + ($1.threadCount ?? 0) } }

    init(
        control: any FocusProcessControlling = DarwinFocusProcessController(),
        defaults: UserDefaults? = .standard,
        sleepAppPath: String = Bundle.main.bundleURL.resolvingSymlinksInPath().standardizedFileURL.path
    ) {
        self.control = control
        self.defaults = defaults
        self.sleepAppPath = sleepAppPath
    }

    func powerAssertionSnapshot() -> FocusPowerAssertionSnapshot {
        control.powerAssertionSnapshot()
    }

    func isThrottled(rootProcessIdentifier: Int32) -> Bool {
        entriesByPID.values.contains { $0.rootProcessIdentifier == rootProcessIdentifier }
    }

    func throttle(
        rootApplication: FocusRunningApplication,
        protectedPathPrefixes: [String],
        assertions: FocusPowerAssertionSnapshot
    ) -> Bool {
        let rootPID = rootApplication.processIdentifier
        guard rootPID > 1, rootPID != control.currentProcessIdentifier else { return false }

        let tree = collectProcessTree(rootPID: rootPID)
        guard !tree.isEmpty else { return false }
        if tree.contains(where: { assertions.activeWorkAssertionPIDs.contains($0) }) {
            restore(rootProcessIdentifier: rootPID)
            return false
        }

        let currentUID = control.currentUserIdentifier
        let normalizedProtected = (Self.coreServicePrefixes + [sleepAppPath] + protectedPathPrefixes)
            .filter { !$0.isEmpty }
            .map { $0.hasSuffix("/") ? $0 : $0 + "/" }

        var newlyThrottled = false
        for pid in tree {
            if let existing = entriesByPID[pid], existing.rootProcessIdentifier == rootPID {
                continue
            }
            guard pid != control.currentProcessIdentifier,
                  let identity = control.identity(for: pid),
                  identity.userIdentifier == currentUID,
                  !identity.isExternallyBackgrounded,
                  !isProtectedPath(identity.executablePath, prefixes: normalizedProtected) else {
                continue
            }
            if control.setBackgroundPriority(for: pid, enabled: true) {
                entriesByPID[pid] = FocusThrottledProcess(
                    rootProcessIdentifier: rootPID,
                    processIdentifier: pid,
                    startSeconds: identity.startSeconds,
                    startMicroseconds: identity.startMicroseconds,
                    bundleIdentifier: rootApplication.bundleIdentifier,
                    threadCount: identity.threadCount
                )
                newlyThrottled = true
            }
        }
        if newlyThrottled { persist() }
        return newlyThrottled || isThrottled(rootProcessIdentifier: rootPID)
    }

    func restoreAssertingRoots(assertions: FocusPowerAssertionSnapshot) {
        guard !assertions.activeWorkAssertionPIDs.isEmpty, !entriesByPID.isEmpty else { return }
        let assertingRoots = Set(entriesByPID.values.compactMap { entry in
            assertions.activeWorkAssertionPIDs.contains(entry.processIdentifier)
                ? entry.rootProcessIdentifier
                : nil
        })
        assertingRoots.forEach { restore(rootProcessIdentifier: $0) }
    }

    func restore(rootProcessIdentifier: Int32) {
        let matching = entriesByPID.values.filter {
            $0.rootProcessIdentifier == rootProcessIdentifier
        }
        guard !matching.isEmpty else { return }
        for entry in matching {
            restoreEntry(entry)
            entriesByPID.removeValue(forKey: entry.processIdentifier)
        }
        persist()
    }

    func restoreAll() {
        guard !entriesByPID.isEmpty else {
            clearPersisted()
            return
        }
        let entries = Array(entriesByPID.values)
        entriesByPID.removeAll()
        for entry in entries {
            restoreEntry(entry)
        }
        clearPersisted()
    }

    func restoreOrphanedProcesses() {
        guard let entries = loadPersisted(), !entries.isEmpty else { return }
        for entry in entries {
            restoreEntry(entry)
        }
        clearPersisted()
    }

    func pruneTerminated() {
        let beforeCount = entriesByPID.count
        entriesByPID = entriesByPID.filter { matchesRunningIdentity($0.value) }
        if entriesByPID.count != beforeCount { persist() }
    }

    private func collectProcessTree(rootPID: Int32) -> [Int32] {
        var result: [Int32] = []
        var visited: Set<Int32> = [rootPID]
        var queue: [(pid: Int32, depth: Int)] = [(rootPID, 0)]
        while let current = queue.first, result.count < Self.maxDescendantsPerRoot {
            queue.removeFirst()
            result.append(current.pid)
            guard current.depth < Self.maxTreeDepth else { continue }
            for child in control.childProcessIdentifiers(of: current.pid)
            where visited.insert(child).inserted {
                queue.append((child, current.depth + 1))
            }
        }
        return result
    }

    private func isProtectedPath(_ path: String, prefixes: [String]) -> Bool {
        guard !path.isEmpty else { return false }
        return prefixes.contains { path.hasPrefix($0) || path + "/" == $0 }
    }

    private func matchesRunningIdentity(_ entry: FocusThrottledProcess) -> Bool {
        guard let identity = control.identity(for: entry.processIdentifier) else { return false }
        return identity.userIdentifier == control.currentUserIdentifier
            && identity.startSeconds == entry.startSeconds
            && identity.startMicroseconds == entry.startMicroseconds
    }

    private func restoreEntry(_ entry: FocusThrottledProcess) {
        guard matchesRunningIdentity(entry) else { return }
        _ = control.setBackgroundPriority(for: entry.processIdentifier, enabled: false)
    }

    private func persist() {
        guard let defaults else { return }
        if entriesByPID.isEmpty {
            defaults.removeObject(forKey: Self.persistedKey)
            return
        }
        let entries = Array(entriesByPID.values).sorted { $0.processIdentifier < $1.processIdentifier }
        defaults.set(try? JSONEncoder().encode(entries), forKey: Self.persistedKey)
    }

    private func loadPersisted() -> [FocusThrottledProcess]? {
        guard let defaults,
              let data = defaults.data(forKey: Self.persistedKey) else {
            return nil
        }
        return try? JSONDecoder().decode([FocusThrottledProcess].self, from: data)
    }

    private func clearPersisted() {
        defaults?.removeObject(forKey: Self.persistedKey)
    }
}
