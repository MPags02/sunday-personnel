import Foundation

struct FixedWrapCounts: Encodable {
    var carries = 0, controlYards = 0, trialYards = 0, moreYards = 0, fewerYards = 0
    var controlLong = 0, trialLong = 0, controlEscapes = 0, trialEscapes = 0
    var gainedEscapes = 0, lostEscapes = 0
    var laneChanges = 0, contactChanges = 0, contactDepthChanges = 0, randomStateChanges = 0

    mutating func record(control: PlayEvent, trial: PlayEvent, spot: Int, sameRandomState: Bool) {
        let controlContact = control.firstRunContact
        let trialContact = trial.firstRunContact
        let old = min(100 - spot, max(-spot, control.yards))
        let new = min(100 - spot, max(-spot, trial.yards))
        carries += 1
        controlYards += old
        trialYards += new
        if new > old { moreYards += 1 }
        if new < old { fewerYards += 1 }
        if old >= 20 { controlLong += 1 }
        if new >= 20 { trialLong += 1 }
        let oldEscape = controlContact?.escaped == true
        let newEscape = trialContact?.escaped == true
        if oldEscape { controlEscapes += 1 }
        if newEscape { trialEscapes += 1 }
        if newEscape && !oldEscape { gainedEscapes += 1 }
        if oldEscape && !newEscape { lostEscapes += 1 }
        if control.runRead?.lane != trial.runRead?.lane { laneChanges += 1 }
        if controlContact?.defenderID != trialContact?.defenderID { contactChanges += 1 }
        if controlContact?.yardsFromLine != trialContact?.yardsFromLine { contactDepthChanges += 1 }
        if !sameRandomState { randomStateChanges += 1 }
    }
}

enum FixedWrapAudit {
    struct Snapshot: Encodable {
        let seed: UInt64, age: Int
        let powerBands: [String: FixedWrapCounts]
    }

    static var enabled = false
    private(set) static var age = 0
    private static var powerBands: [String: FixedWrapCounts] = [:]

    static func begin(age: Int) {
        self.age = age
        powerBands = [:]
    }

    static func record(control: PlayEvent, trial: PlayEvent, spot: Int, power: Double, sameRandomState: Bool) {
        let band = power < 65 ? "under 65" : (power < 80 ? "65 to under 80" : "80 and higher")
        powerBands[band, default: FixedWrapCounts()].record(control: control, trial: trial, spot: spot,
                                                           sameRandomState: sameRandomState)
    }

    static func emit(seed: UInt64, encoder: JSONEncoder) throws {
        guard age == 1 || age == 6 else { return }
        precondition(powerBands.count == 3 && powerBands.values.reduce(0) { $0 + $1.carries } > 5_000)
        let snapshot = Snapshot(seed: seed, age: age, powerBands: powerBands)
        fputs("fixed-wrap " + String(decoding: try encoder.encode(snapshot), as: UTF8.self) + "\n", stderr)
    }
}
