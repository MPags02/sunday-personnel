import Foundation

struct PackedOpenTrace {
    struct Sample: Encodable {
        let name: String
        let started, ended: Double
        let bytesBefore, bytesAfter: UInt64
        let peakAfter: Int64
    }

    private final class Log: @unchecked Sendable {
        let lock = NSLock()
        var active = false
        var samples: [Sample] = []
    }

    private static let log = Log()
    private let name: String
    private let started: Double
    private let bytesBefore: UInt64

    static func start() {
        log.lock.withLock {
            precondition(!log.active)
            log.samples.removeAll(keepingCapacity: true)
            log.active = true
        }
    }

    static func begin(_ phase: String) -> PackedOpenTrace? {
        guard log.lock.withLock({ log.active }) else { return nil }
        let memory = footprint()
        return PackedOpenTrace(name: phase, started: ProcessInfo.processInfo.systemUptime, bytesBefore: memory.bytes)
    }

    static func measure<Value>(_ phase: String, _ body: () throws -> Value) rethrows -> Value {
        let sample = begin(phase)
        defer { sample?.finish() }
        return try body()
    }

    func finish() {
        let ended = ProcessInfo.processInfo.systemUptime
        let memory = footprint()
        Self.log.lock.withLock {
            Self.log.samples.append(Sample(name: name, started: started, ended: ended,
                                          bytesBefore: bytesBefore, bytesAfter: memory.bytes, peakAfter: memory.peak))
        }
    }

    static func stop() -> [Sample] {
        log.lock.withLock {
            log.active = false
            return log.samples.sorted { $0.started < $1.started }
        }
    }
}

struct PackedOpenProfile: Encodable {
    struct Layout: Encodable, Equatable {
        let activePlayers, activeRows, activeRowBytes, filedPlayers, books: Int
    }

    let elapsed: Double
    let retained, baseline: UInt64
    let peak: Int64
    let layout: Layout
    let phases: [PackedOpenTrace.Sample]
}

func profilePackedOpen(_ root: String) throws -> PackedOpenProfile {
    let before = footprint()
    let disk = CareerDisk(directory: folder(root))
    PackedOpenTrace.start()
    let (loaded, seconds) = try timed { try autoreleasepool { try disk.resume(id) } }
    let phases = PackedOpenTrace.stop()
    precondition(loaded.notice == nil)
    let opened = withExtendedLifetime((loaded.career, disk)) { footprint() }
    let active = loaded.career.historyArchive.active ?? [:]
    let rows = active.values.reduce(0) { $0 + $1.count }
    let layout = PackedOpenProfile.Layout(activePlayers: active.count, activeRows: rows,
        activeRowBytes: rows * MemoryLayout<PlayerSeason>.stride,
        filedPlayers: loaded.career.historyArchive.filed.count, books: books(loaded.career).count)
    return PackedOpenProfile(elapsed: seconds, retained: opened.bytes, baseline: before.bytes, peak: opened.peak,
                             layout: layout, phases: phases)
}
