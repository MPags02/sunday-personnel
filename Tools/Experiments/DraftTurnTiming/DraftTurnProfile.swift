import Foundation

enum DraftTurnProfile {
    struct Measurement: Encodable {
        var calls = 0
        var nanoseconds: UInt64 = 0
    }

    private struct Frame {
        let phase: String
        let started: UInt64
        var nested: UInt64 = 0
    }

    private static var active = false
    private static var frames: [Frame] = []
    private static var phases: [String: Measurement] = [:]

    static func beginTurn() {
        precondition(frames.isEmpty && !active)
        phases.removeAll(keepingCapacity: true)
        active = true
    }

    static func endTurn() -> [String: Measurement] {
        precondition(frames.isEmpty && active)
        active = false
        return phases
    }

    static func start(_ phase: String, within parents: [String] = []) -> Bool {
        guard active else { return false }
        guard parents.isEmpty || frames.last.map({ parents.contains($0.phase) }) == true else { return false }
        frames.append(Frame(phase: phase, started: DispatchTime.now().uptimeNanoseconds))
        return true
    }

    static func finish(_ started: Bool) {
        guard started else { return }
        let ended = DispatchTime.now().uptimeNanoseconds
        let frame = frames.removeLast()
        let span = ended - frame.started
        precondition(frame.nested <= span)
        phases[frame.phase, default: Measurement()].calls += 1
        phases[frame.phase, default: Measurement()].nanoseconds += span - frame.nested
        if !frames.isEmpty { frames[frames.count - 1].nested += span }
    }
}
