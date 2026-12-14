import Darwin
import Foundation

enum RetiredSavePhases {
    struct Time: Codable {
        let wall: Double
        let cpu: Double

        static func now() -> Self {
            var cpu = timespec()
            precondition(clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &cpu) == 0)
            return Time(wall: ProcessInfo.processInfo.systemUptime, cpu: Double(cpu.tv_sec) + Double(cpu.tv_nsec) / 1e9)
        }

        func since(_ prior: Self) -> Self {
            Time(wall: wall - prior.wall, cpu: cpu - prior.cpu)
        }
    }

    struct Sample: Codable {
        let arm: String
        let pair: Int
        let whole: Time
        let phases: [String: Time]
        let vaultReused: Bool
        let activePlayerPagesReused: Bool
        let retiredHistoryReused: Bool
    }

    private final class Capture {
        let began = Time.now()
        var prior: Time
        var phases: [String: Time] = [:]
        var vaultReused = false
        var activePlayerPagesReused = false
        var retiredHistoryReused = false

        init() { prior = began }
    }

    private static var current: Capture?

    static func mark(_ phase: String) {
        guard let current else { return }
        let now = Time.now()
        precondition(current.phases[phase] == nil)
        current.phases[phase] = now.since(current.prior)
        current.prior = now
    }

    static func cachedVault() { current?.vaultReused = true }
    static func cachedPlayerPages() { current?.activePlayerPagesReused = true }
    static func cachedRetiredHistory() { current?.retiredHistoryReused = true }

    static func record(arm: String, pair: Int, _ work: () throws -> Void) rethrows -> Sample {
        precondition(current == nil)
        let capture = Capture()
        current = capture
        defer { current = nil }
        try work()
        mark("return from write")
        return Sample(arm: arm, pair: pair, whole: capture.prior.since(capture.began), phases: capture.phases,
                      vaultReused: capture.vaultReused, activePlayerPagesReused: capture.activePlayerPagesReused,
                      retiredHistoryReused: capture.retiredHistoryReused)
    }

    static func run(control: URL, packed: URL, id: UUID) throws {
        let diskA = CareerDisk(directory: control)
        let diskB = CareerDisk(directory: packed)
        let loadedA = try diskA.resume(id)
        let loadedB = try diskB.resume(id)
        precondition(loadedA.notice == nil && loadedB.notice == nil)
        var old = loadedA.career
        var new = loadedB.career
        precondition(old == new && old.week == 1 && old.history.count == 30)
        precondition(old.retiredProfiles.files.isEmpty && !new.retiredProfiles.files.isEmpty)
        try autoreleasepool { try old.advanceWeek() }
        try autoreleasepool { try new.advanceWeek() }
        precondition(old == new && old.week == 2)
        var samples: [Sample] = []
        for pair in 0...12 {
            let arms = pair.isMultiple(of: 2) ? ["control", "packed"] : ["packed", "control"]
            for arm in arms {
                let (disk, career) = arm == "control" ? (diskA, old) : (diskB, new)
                let sample = try record(arm: arm, pair: pair) {
                    try autoreleasepool { try disk.save(career) }
                }
                samples.append(sample)
            }
        }
        let finalOld = try diskA.resume(id)
        let finalNew = try diskB.resume(id)
        precondition(finalOld.notice == nil && finalNew.notice == nil && finalOld.career == finalNew.career)
        precondition(finalOld.career == old)
        precondition(finalOld.career.retiredProfiles.files.isEmpty && !finalNew.career.retiredProfiles.files.isEmpty)
        try output(samples)
    }
}
