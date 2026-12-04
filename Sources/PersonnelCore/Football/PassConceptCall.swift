import Foundation

/// The offensive coordinator's pass concept on one dropback (#325). His system is the concept he calls most, but
/// like an NFL staff he mixes in the others by down, distance and clock: play action off the run game on early
/// downs, dropback shots on third and long and in the two-minute drill, the quick game on third and short, max
/// protection shots on early downs. Each club keeps its identity; no club calls one concept all season.
enum PassConceptCall {
    /// How much more often a coordinator calls his own system than each of the other three concepts.
    static let identity = 2.0

    enum Situation: CaseIterable {
        case first, secondShort, secondMid, secondLong, thirdShort, thirdMid, thirdLong, twoMinute
    }

    static func situation(quarter: Int, seconds: Int, margin: Int, down: Int, distance: Int) -> Situation {
        if (quarter == 2 || quarter >= 4) && seconds <= 120 && margin <= 0 { return .twoMinute }
        switch down {
        case 1: return .first
        case 2: return distance <= 3 ? .secondShort : distance >= 8 ? .secondLong : .secondMid
        default: return distance <= 3 ? .thirdShort : distance >= 8 ? .thirdLong : .thirdMid
        }
    }

    /// How often each concept family is called in a situation, relative to all dropbacks. NFL 2022-23 regular-season
    /// dropbacks charted by FTN (40,903): play action for the wide-zone game, non-play-action throws of five air yards
    /// or less for the quick game, 15 or more for the spread dropback game, and two or more backs in the backfield
    /// for max protection. Script: lanes/325/nflmix.py.
    static func lean(_ attack: Attack, in situation: Situation) -> Double {
        switch (attack, situation) {
        case (.zone, .first): return 1.82
        case (.zone, .secondShort): return 1.60
        case (.zone, .secondMid): return 1.55
        case (.zone, .secondLong): return 0.86
        case (.zone, .thirdShort): return 0.75
        case (.zone, .thirdMid): return 0.09
        case (.zone, .thirdLong): return 0.08
        case (.zone, .twoMinute): return 0.17
        case (.quick, .first): return 0.86
        case (.quick, .secondShort): return 1.04
        case (.quick, .secondMid): return 0.97
        case (.quick, .secondLong): return 1.11
        case (.quick, .thirdShort): return 1.34
        case (.quick, .thirdMid): return 1.06
        case (.quick, .thirdLong): return 0.84
        case (.quick, .twoMinute): return 1.18
        case (.spread, .first): return 0.69
        case (.spread, .secondShort): return 0.75
        case (.spread, .secondMid): return 0.63
        case (.spread, .secondLong): return 0.87
        case (.spread, .thirdShort): return 0.95
        case (.spread, .thirdMid): return 1.31
        case (.spread, .thirdLong): return 1.53
        case (.spread, .twoMinute): return 1.61
        case (.protected, .first): return 1.58
        case (.protected, .secondShort): return 1.60
        case (.protected, .secondMid): return 1.53
        case (.protected, .secondLong): return 0.87
        case (.protected, .thirdShort): return 1.01
        case (.protected, .thirdMid): return 0.30
        case (.protected, .thirdLong): return 0.30
        case (.protected, .twoMinute): return 0.28
        }
    }

    static func shares(system: Attack, in situation: Situation) -> [(Attack, Double)] {
        let weights = Attack.allCases.map { ($0, ($0 == system ? identity : 1) * lean($0, in: situation)) }
        let total = weights.reduce(0) { $0 + $1.1 }
        return weights.map { ($0.0, $0.1 / total) }
    }

    static func call(system: Attack, in situation: Situation, draw: Double) -> Attack {
        var left = draw
        for (attack, share) in shares(system: system, in: situation) {
            if left < share { return attack }
            left -= share
        }
        return system
    }
}
