import Foundation

/// A dead-ball flag before a placekick. The spots use the kicking team's goal line.
public struct KickSnapFoul: Codable, Equatable {
    public enum Kind: String, Codable {
        case falseStart, neutralZoneInfraction

        var calledOnKickingTeam: Bool { self == .falseStart }
        var call: String { calledOnKickingTeam ? "False start" : "Neutral zone infraction" }
    }

    public let kind: Kind
    public let offenderID, previousSpot, enforcedSpot: Int

    init(kind: Kind, offenderID: Int, spot: Int) {
        self.kind = kind
        self.offenderID = offenderID
        previousSpot = spot
        let distance = kind.calledOnKickingTeam ? spot : 100 - spot
        let yards = min(5, max(1, distance / 2))
        enforcedSpot = min(99, max(1, spot + (kind.calledOnKickingTeam ? -yards : yards)))
    }

    static func beforeKick(protection: [Athlete], rush: [Athlete], at spot: Int, seed: UInt64) -> Self? {
        var draw = RandomSource(seed: seed ^ 0xd49258145e88e367)
        let result = draw.unit()
        guard result < 0.028 else { return nil }
        let contest = KickRush(protection: protection, rush: rush, draw: &draw)
        let falseStart = min(0.014, max(0.004, 0.010 + (65 - contest.protector.skills.technique) * 0.00015))
        if result < falseStart {
            return Self(kind: .falseStart, offenderID: contest.protector.id, spot: spot)
        }
        let earlyRush = min(0.013, max(0.004, 0.009 + contest.leverage * 0.00015))
        if result > 0.028 - earlyRush {
            return Self(kind: .neutralZoneInfraction, offenderID: contest.attacker.id, spot: spot)
        }
        return nil
    }
}
