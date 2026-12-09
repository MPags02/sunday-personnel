import Foundation

/// A personal foul at or after the end of a live play (#338): a tackler's hand on the face mask or
/// inside the collar, a late or needless hit, or words and gestures after the whistle. The play stands
/// and the fifteen yards are marked off from where it ended. A defensive foul also gives the offense a
/// first down. Older plays have none.
public struct PersonalFoul: Codable, Equatable {
    public enum Kind: String, Codable {
        case faceMask = "Face mask"
        case horseCollar = "Horse collar tackle"
        case unnecessaryRoughness = "Unnecessary roughness"
        case unsportsmanlike = "Unsportsmanlike conduct"
        case taunting = "Taunting"
    }

    public let kind: Kind
    public let playerID: Int
    /// The ball carrier he fouled, when the foul was on the tackle.
    public let opponentID: Int?
    /// The defense committed it.
    public let onDefense: Bool
    /// Yards marked off from the end of the play, after the half-the-distance limit.
    public internal(set) var yards = 0
    /// The foul gave the offense a first down the play had not reached. Nil when the play earned it.
    public internal(set) var gaveFirstDown: Bool?

    /// Fifteen yards from `end`, or half the distance to the goal line the foul is marked off toward.
    static func enforced(from end: Int, onDefense: Bool) -> Int {
        min(15, (onDefense ? 100 - end : end) / 2)
    }

    private static func discipline(_ player: Athlete) -> Double {
        exp((DefensiveFoul.typicalAwareness(player.position) - player.skills.awareness) / 25) / 1.17
    }

    /// Reads a finished run, catch, scramble or sack that left the ball with the offense in the field of
    /// play. The draws come from their own stream, so a play without a foul is exactly as it was.
    static func resolve(on event: PlayEvent, offense: [Athlete], defense: [Athlete], seed: UInt64) -> PersonalFoul? {
        guard [.run, .completion, .scramble, .sack].contains(event.kind), event.contactFumble == nil,
              event.sneak == nil else { return nil }
        var draw = RandomSource(seed: seed ^ UInt64(event.id) ^ 0x1f83d9abfb41bd6b)
        func athlete(_ id: Int?, in unit: [Athlete]) -> Athlete? { id.flatMap { id in unit.first { $0.id == id } } }
        let carrierID = event.kind == .completion ? event.targetID : (event.kind == .sack ? event.passerID : event.carrierID)
        let carrier = athlete(carrierID, in: offense)

        // The tackle chart is closed after the ball is spotted, so read the finisher the way it will.
        let finisher: Int?
        switch event.kind {
        case .run: finisher = event.receiverMotion?.finisherID ?? event.runRead?.openStop?.defenderID
            ?? event.firstRunTacklerID ?? event.tackle?.playerID
        case .scramble: finisher = event.pass?.scrambleTacklerID ?? event.tackle?.playerID
        case .sack: finisher = event.pass?.sackFinish?.firstID ?? event.rusherID
        default: finisher = event.tackle?.playerID
        }
        if let tackler = athlete(finisher, in: defense) {
            let care = discipline(tackler)
            // A poor tackler reaches and grabs. A sure one gets his head across and wraps.
            let reach = exp((65 - tackler.skills.technique) / 40)
            if draw.unit() < 0.0014 * care * reach {
                return PersonalFoul(kind: .faceMask, playerID: tackler.id, opponentID: carrierID, onDefense: true)
            }
            // A tackler running a play down from behind has only the back of the jersey to grab.
            if event.kind != .sack, event.yards >= 6, let carrier {
                let trailing = exp((carrier.skills.speed - tackler.skills.speed) / 20)
                if draw.unit() < 0.0003 * care * min(3, trailing) {
                    return PersonalFoul(kind: .horseCollar, playerID: tackler.id, opponentID: carrierID, onDefense: true)
                }
            }
            // Late and high hits: on a receiver finishing a catch, on a sliding quarterback, on a runner who is down.
            let exposure = event.kind == .completion ? 0.0037 : event.kind == .scramble ? 0.0070 : event.kind == .sack ? 0.0020 : 0.0022
            let hitter = exp((tackler.skills.power - 65) / 40)
            if draw.unit() < exposure * care * hitter {
                return PersonalFoul(kind: .unnecessaryRoughness, playerID: tackler.id, opponentID: carrierID, onDefense: true)
            }
            // Words after a stop.
            let stop = event.yards <= 0 || (event.down >= 3 && event.yards < event.toGo)
            if draw.unit() < (stop ? 0.0010 : 0.0002) * care {
                return PersonalFoul(kind: draw.unit() < 0.3 ? .taunting : .unsportsmanlike, playerID: tackler.id,
                                    opponentID: nil, onDefense: true)
            }
        }
        // After the whistle on the other side: a blocker who keeps going, and a ball carrier who lets the defense hear it.
        let blockers = offense.filter { [.ot, .og, .c, .te].contains($0.position) }
        if !blockers.isEmpty {
            let blocker = blockers[min(blockers.count - 1, Int(draw.unit() * Double(blockers.count)))]
            if draw.unit() < 0.0006 * discipline(blocker) * exp((blocker.skills.power - 65) / 40) {
                return PersonalFoul(kind: .unnecessaryRoughness, playerID: blocker.id, opponentID: nil, onDefense: false)
            }
        }
        if let carrier, event.kind != .sack {
            let bigPlay = event.yards >= 10 || event.yards >= event.toGo
            if draw.unit() < (bigPlay ? 0.0018 : 0.0003) * discipline(carrier) {
                return PersonalFoul(kind: draw.unit() < 0.5 ? .taunting : .unsportsmanlike, playerID: carrier.id,
                                    opponentID: nil, onDefense: false)
            }
            // A stiff arm that ends up on the tackler's mask.
            if finisher != nil, draw.unit() < 0.00017 * discipline(carrier) {
                return PersonalFoul(kind: .faceMask, playerID: carrier.id, opponentID: finisher, onDefense: false)
            }
        }
        return nil
    }
}
