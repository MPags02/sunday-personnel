import Foundation

/// A ball the offense loses on its own before any contact (#379, #395). NFL 2021-24: about 0.87% of designed runs
/// end in an unforced fumble, 82% of them by the quarterback (aborted snaps and exchanges); about 0.17% of dropbacks
/// end in a snap fumble away from any rusher. The ball is on the ground in the offense's backfield, so the offense
/// falls on most of them. Drawn from its own stream; a play with none is resolved exactly as before.
enum LooseSnap: Equatable {
    case quarterback, back

    /// Who, if anyone, loses the ball on this snap. A dropback can only lose it on the snap itself.
    static func draw(_ group: Formation, designedRun: Bool, spot: Int, seed: UInt64) -> LooseSnap? {
        guard spot >= 3 else { return nil }
        var draw = RandomSource(seed: seed ^ 0x2545f4914f6cdd1d)
        let quarterback = group.passer.skills.hands
        // Sure hands on both sides of the exchange make it rarer.
        let hands = designedRun ? (quarterback + group.back.skills.hands) / 2 : quarterback
        let base = designedRun ? 0.0087 : 0.0017
        guard draw.unit() < base * min(1.6, max(0.5, 1 + (68 - hands) * 0.025)) else { return nil }
        return !designedRun || draw.unit() < 0.82 ? .quarterback : .back
    }

    static func recovery(_ group: Formation, fumbler: Athlete, lostShare: Double, seed: UInt64) -> (recoverer: Athlete, lost: Bool) {
        var draw = RandomSource(seed: seed ^ 0x9e6c63d0676a9a99)
        if draw.unit() < lostShare {
            // A front defender or linebacker gets to the ball in the backfield.
            let front = Array(group.defense.prefix(min(7, group.defense.count)))
            return (front[min(front.count - 1, Int(draw.unit() * Double(front.count)))], true)
        }
        if draw.unit() < 0.5 { return (fumbler, false) }
        let nearby = ([group.passer, group.back] + group.offense.filter { [.c, .og, .ot].contains($0.position) })
            .filter { $0.id != fumbler.id }
        return (nearby[min(nearby.count - 1, Int(draw.unit() * Double(nearby.count)))], false)
    }

    static func lostYards(spot: Int, seed: UInt64) -> Int {
        var draw = RandomSource(seed: seed ^ 0x3c6ef372fe94f82b)
        return -min(spot - 1, Int(draw.unit() * 4.5))
    }

    /// The quarterback never got the play started: an aborted snap, charted as his rush for the yards lost.
    static func abort(_ event: inout PlayEvent, group: Formation, designedRun: Bool, spot: Int, seed: UInt64) {
        let quarterback = group.passer
        let (recoverer, lost) = recovery(group, fumbler: quarterback, lostShare: designedRun ? 0.27 : 0.18, seed: seed)
        event.kind = .abortedSnap
        event.carrierID = quarterback.id
        event.yards = lostYards(spot: spot, seed: seed)
        event.contactFumble = ContactFumble(carrierID: quarterback.id, forcedBy: nil, recoveredBy: recoverer.id, lost: lost,
                                            travel: 0, advance: lost ? 0 : nil)
        event.detail = "\(quarterback.name) lost the snap. \(recoverer.name) recovered."
    }

    /// The back lost the handoff at the mesh. The called run's blocks, read and lane stand; the carry ends there.
    static func mesh(_ event: inout PlayEvent, group: Formation, spot: Int, seed: UInt64) -> Bool {
        let back = group.back
        guard event.carrierID == back.id, event.sneak == nil, event.receiverMotion?.handoff != true,
              event.chartedHandoff == true || event.readOption?.kept == false else { return false }
        let (recoverer, lost) = recovery(group, fumbler: back, lostShare: 0.27, seed: seed)
        event.kind = .run
        event.yards = lostYards(spot: spot, seed: seed)
        event.tackle = nil
        event.runRead?.firstContact = nil
        event.runRead?.openStop = nil
        event.runRead?.fitTrack = nil
        event.contactFumble = ContactFumble(carrierID: back.id, forcedBy: nil, recoveredBy: recoverer.id, lost: lost,
                                            travel: 0, advance: lost ? 0 : nil)
        event.detail = "\(back.name) lost the handoff from \(group.passer.name) at the mesh. \(recoverer.name) recovered."
        return true
    }
}
