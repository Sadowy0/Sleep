import Cocoa
import Darwin

struct FocusApplicationResourceCost: Comparable, Sendable {
    let averageWatts: Double
    let residentBytes: UInt64

    static let zero = FocusApplicationResourceCost(averageWatts: 0, residentBytes: 0)

    static func < (lhs: FocusApplicationResourceCost, rhs: FocusApplicationResourceCost) -> Bool {
        let delta = abs(lhs.averageWatts - rhs.averageWatts)
        // Treat sub-millijoule/s differences as ties and break them by resident memory.
        if delta > 0.0005 { return lhs.averageWatts < rhs.averageWatts }
        return lhs.residentBytes < rhs.residentBytes
    }

    static func + (lhs: FocusApplicationResourceCost, rhs: FocusApplicationResourceCost) -> FocusApplicationResourceCost {
        FocusApplicationResourceCost(
            averageWatts: lhs.averageWatts + rhs.averageWatts,
            residentBytes: lhs.residentBytes &+ rhs.residentBytes
        )
    }
}

enum FocusApplicationResourceSampler {
    private typealias RUsageFn = @convention(c) (pid_t, Int32, UnsafeMutableRawPointer) -> Int32
    private static let cacheTTL: TimeInterval = 5.0
    private static let lock = NSLock()
    private static let samplerQueue = DispatchQueue(label: "io.github.sadowy0.sleep.resource-sampler", qos: .background)
    nonisolated(unsafe) private static var cache: [Int32: (timestamp: TimeInterval, cost: FocusApplicationResourceCost)] = [:]
    nonisolated(unsafe) private static var inFlight: Set<Int32> = []
    private static let readRUsage: RUsageFn? = {
        guard let handle = dlopen("/usr/lib/libproc.dylib", RTLD_LAZY),
              let symbol = dlsym(handle, "proc_pid_rusage") else { return nil }
        return unsafeBitCast(symbol, to: RUsageFn.self)
    }()

    /// Non-blocking cache lookup so opening the menu never stalls on kernel syscalls.
    static func measure(rootProcessIdentifier: Int32) -> FocusApplicationResourceCost {
        guard rootProcessIdentifier > 1, readRUsage != nil else { return .zero }
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        let entry = cache[rootProcessIdentifier]
        let isFresh = entry.map { now - $0.timestamp < cacheTTL } ?? false
        let shouldRefresh = !isFresh && inFlight.insert(rootProcessIdentifier).inserted
        lock.unlock()
        if shouldRefresh {
            samplerQueue.async {
                let measured = compute(rootProcessIdentifier: rootProcessIdentifier)
                let finishedAt = ProcessInfo.processInfo.systemUptime
                lock.lock()
                inFlight.remove(rootProcessIdentifier)
                if cache.count > 64 { cache = cache.filter { finishedAt - $0.value.timestamp < cacheTTL * 6 } }
                cache[rootProcessIdentifier] = (finishedAt, measured)
                lock.unlock()
            }
        }
        return entry?.cost ?? .zero
    }

    static func warm(_ rootProcessIdentifiers: [Int32]) {
        for pid in rootProcessIdentifiers { _ = measure(rootProcessIdentifier: pid) }
    }

    private static func compute(rootProcessIdentifier: Int32) -> FocusApplicationResourceCost {
        guard let readRUsage else { return .zero }
        let uptimeSeconds = processUptimeSeconds(pid: rootProcessIdentifier)
        var visited: Set<Int32> = [rootProcessIdentifier]
        var queue: [(pid: Int32, depth: Int)] = [(rootProcessIdentifier, 0)]
        var energyNJ: UInt64 = 0
        var residentBytes: UInt64 = 0
        var count = 0

        while let current = queue.first, count < 256 {
            queue.removeFirst()
            count += 1
            var usage = rusage_info_v6()
            if withUnsafeMutableBytes(of: &usage, { raw -> Int32 in
                guard let base = raw.baseAddress else { return -1 }
                return readRUsage(current.pid, RUSAGE_INFO_V6, base)
            }) == 0 {
                energyNJ &+= usage.ri_energy_nj
                residentBytes &+= usage.ri_resident_size
            }
            guard current.depth < 6 else { continue }
            for child in childPIDs(of: current.pid) where visited.insert(child).inserted {
                queue.append((child, current.depth + 1))
            }
        }
        let averageWatts = (Double(energyNJ) / 1_000_000_000.0) / uptimeSeconds
        return FocusApplicationResourceCost(averageWatts: averageWatts, residentBytes: residentBytes)
    }

    private static func processUptimeSeconds(pid: Int32) -> Double {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return 1 }
        let start = Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1_000_000.0
        return max(1, Date().timeIntervalSince1970 - start)
    }

    private static func childPIDs(of pid: Int32) -> [Int32] {
        let capacity = 256
        var buffer = [pid_t](repeating: 0, count: capacity)
        let count = buffer.withUnsafeMutableBytes { raw in
            proc_listchildpids(pid, raw.baseAddress, Int32(raw.count))
        }
        guard count > 0 else { return [] }
        return Array(buffer.prefix(min(Int(count), capacity))).filter { $0 > 1 }
    }
}

/// Borderless horizontal scroll view that also translates vertical wheel deltas
/// into horizontal movement for mice without a horizontal tilt wheel.
@MainActor
final class FocusHorizontalScrollView: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        let deltaX = event.scrollingDeltaX
        let deltaY = event.scrollingDeltaY
        guard abs(deltaY) > abs(deltaX), let documentView else {
            super.scrollWheel(with: event)
            return
        }
        let maxOffset = max(0, documentView.frame.width - contentView.bounds.width)
        guard maxOffset > 0 else {
            super.scrollWheel(with: event)
            return
        }
        let currentX = contentView.bounds.origin.x
        let step = event.hasPreciseScrollingDeltas ? deltaY : deltaY * 14
        let nextX = min(max(0, currentX - step), maxOffset)
        contentView.scroll(to: NSPoint(x: nextX, y: 0))
        reflectScrolledClipView(contentView)
    }
}
