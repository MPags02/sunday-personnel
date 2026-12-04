import Foundation

/// A foul before the snap, charged to the player on the field who commits it (#339). Each player carries
/// his own chance by position, scaled by awareness as the stand-in for discipline. The down, the field
/// and the crowd shape it: third and fourth downs bring more false starts, jumps and play-clock trouble,
/// tight red-zone splits bring more formation fouls, and short-yardage substitutions bring a twelfth man.
/// Base rates (first and second down) and situation shapes come from NFL 2022-24 play-by-play. Older plays have none.
public struct PreSnapFoul: Codable, Equatable {
    public enum Kind: String, Codable {
        case falseStart = "False start"
        case offside = "Offside"
        case delayOfGame = "Delay of game"
        case illegalFormation = "Illegal formation"
        case tooManyMen = "Too many men on the field"
    }

    public let kind: Kind
    /// Nobody is charged with a twelfth defender.
    public let playerID: Int?

    var offensive: Bool { [.falseStart, .delayOfGame, .illegalFormation].contains(kind) }

    /// The situation the huddle breaks into.
    struct Snap {
        let down, toGo, yardsToGoal: Int
        let twoMinute, road: Bool
    }

    /// Share of each position's false starts per player on the field (NFL 2022-24 by position over usual alignment).
    private static func falseStartShare(_ position: Position) -> Double {
        switch position {
        case .ot: return 0.19
        case .og: return 0.10
        case .c: return 0.094
        case .te: return 0.095
        case .wr: return 0.033
        case .rb: return 0.032
        case .qb: return 0.013
        default: return 0.01
        }
    }

    private static func jumpShare(_ position: Position) -> Double {
        switch position {
        case .edge: return 0.185
        case .dt: return 0.10
        case .lb: return 0.09
        case .cb: return 0.016
        case .s: return 0.01
        default: return 0.05
        }
    }

    private static func formationShare(_ position: Position) -> Double {
        switch position {
        case .wr: return 0.16
        case .ot: return 0.16
        case .te: return 0.06
        case .rb, .og: return 0.02
        default: return 0
        }
    }

    /// Typical awareness of a player on the field at each position, across seasoned careers (Dec 2026 engine).
    private static func typicalAwareness(_ position: Position) -> Double {
        switch position {
        case .qb: return 84
        case .rb: return 85
        case .ot: return 82
        case .og: return 79
        case .c: return 83
        case .wr: return 81
        case .te: return 77
        case .edge: return 81
        case .dt: return 79
        case .lb: return 82
        case .cb: return 79
        case .s: return 83
        case .k, .p: return 75
        }
    }

    /// Awareness stands in for discipline, against a typical player at his position. The divisor keeps the
    /// average over the league's on-field players at one, so the base rates are those of a typical unit.
    private static func discipline(_ player: Athlete, spread: Double = 25, mean: Double = 1.17) -> Double {
        exp((typicalAwareness(player.position) - player.skills.awareness) / spread) / mean
    }

    /// The chance of each foul on this snap, by the player who would commit it.
    static func chances(offense: [Athlete], defense: [Athlete], snap: Snap) -> [(kind: Kind, playerID: Int?, chance: Double)] {
        let passingDown = snap.down >= 3
        let shortYardage = passingDown && snap.toGo <= 2
        var options = [(kind: Kind, playerID: Int?, chance: Double)]()
        let falseStart = 0.0137 / 0.914 * (passingDown ? 1.8 : 1)
        let jump = 0.00555 / 0.90 * (passingDown ? 1.9 : 1)
        let formation = 0.00273 / 0.92 * (snap.yardsToGoal <= 10 ? 1.6 : 1)
        for player in offense {
            options.append((.falseStart, player.id, falseStart * falseStartShare(player.position) * discipline(player)))
            let illegal = formationShare(player.position)
            if illegal > 0 { options.append((.illegalFormation, player.id, formation * illegal * discipline(player))) }
        }
        // The play clock belongs to the quarterback: a heady one gets the call in, a road crowd slows it.
        if let passer = offense.first(where: { $0.position == .qb }) {
            let clock = 0.0015 * (passingDown ? 3.5 : 1) * (snap.twoMinute ? 1.4 : 1) * (snap.road ? 1.15 : 0.87)
            options.append((.delayOfGame, passer.id, clock * discipline(passer, spread: 20, mean: 1.25)))
        }
        for player in defense {
            options.append((.offside, player.id, jump * jumpShare(player.position) * discipline(player)))
        }
        options.append((.tooManyMen, nil, 0.0007 * (shortYardage || snap.yardsToGoal <= 10 ? 3.5 : 1)))
        return options
    }

    /// One draw on the snap's own stream decides whether anyone moves early and who.
    static func resolve(offense: [Athlete], defense: [Athlete], snap: Snap, seed: UInt64) -> PreSnapFoul? {
        var whistle = RandomSource(seed: seed ^ 0x7d2d7144a12eb909)
        var pick = whistle.unit()
        for option in chances(offense: offense, defense: defense, snap: snap) {
            pick -= option.chance
            if pick < 0 { return PreSnapFoul(kind: option.kind, playerID: option.playerID) }
        }
        return nil
    }
}
