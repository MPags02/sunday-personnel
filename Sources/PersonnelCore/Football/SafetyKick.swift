import Foundation

/// Newly charted free kicks after a safety. Older books have no restart record.
public struct SafetyKick: Codable, Equatable {
    public let kickingClub, kickerID: Int
    public var distance: Int?
    public var shortOfZone: Bool?

    static func specialist(on roster: AvailableRoster) -> Athlete {
        let kicker = roster.specialist(.k), punter = roster.specialist(.p)
        guard punter.position == .p && kicker.id != punter.id else { return kicker }
        guard kicker.position == .k else { return punter }
        func leg(_ player: Athlete) -> Double { player.skills.power * 0.72 + player.skills.technique * 0.28 }
        return leg(punter) > leg(kicker) + 4 ? punter : kicker
    }

    static func flight(with kicker: Athlete, random: inout RandomSource) -> Int {
        // A safety kick starts 15 yards farther from the receiving goal than a regular kickoff.
        let specialist = kicker.position == .k || kicker.position == .p
        let carry = (specialist ? 71.0 : 53.0) + (kicker.skills.power - 70) * 0.24
        let scatter = max(5, 17 - (kicker.skills.technique - 70) * 0.13)
        return max(20, Int((carry + (random.unit() + random.unit() - 1) * scatter).rounded()))
    }
}
