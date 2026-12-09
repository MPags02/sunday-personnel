import Foundation

enum SavePhase: String, Encodable {
    case entry, retiredHistory, vaultSplit, archivePages, livePlist, envelopePlist, backup, primaryWrite, metadata
}

struct PhaseTrace: Encodable {
    let phase: SavePhase
    let seconds: Double
    let firstBytes, lastBytes, peakBytes: UInt64
    let samples: Int
}

final class SaveWindowSamples: @unchecked Sendable {
    private let lock = NSLock()
    private var trace: [PhaseTrace] = []
    private var active = SavePhase.entry
    private var started = ProcessInfo.processInfo.systemUptime
    private var first = footprint()
    private var peak: UInt64 = 0
    private var count = 1

    func sample() {
        lock.withLock {
            peak = max(peak, footprint())
            count += 1
        }
    }

    func enter(_ phase: SavePhase) {
        lock.withLock {
            let now = ProcessInfo.processInfo.systemUptime
            let bytes = footprint()
            finishPhase(at: now, bytes: bytes)
            active = phase
            started = now
            first = bytes
            peak = bytes
            count = 1
        }
    }

    func finish() -> [PhaseTrace] {
        lock.withLock {
            finishPhase(at: ProcessInfo.processInfo.systemUptime, bytes: footprint())
            return trace
        }
    }

    private func finishPhase(at now: Double, bytes: UInt64) {
        trace.append(PhaseTrace(phase: active, seconds: now - started,
                                firstBytes: first, lastBytes: bytes, peakBytes: max(first, peak, bytes),
                                samples: count + 1))
    }
}

enum SaveWindowProbe {
    static var observer: SaveWindowSamples?
    static var poolEncodes = false

    static func encode<T: Encodable>(_ value: T, with encoder: PropertyListEncoder) throws -> Data {
        if poolEncodes {
            return try autoreleasepool { try encoder.encode(value) }
        }
        return try encoder.encode(value)
    }

    static func enter(_ phase: SavePhase) {
        observer?.enter(phase)
    }
}
