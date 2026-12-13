import Foundation

/// The first gunner's tackle on a punt return (#591). He meets the returner at the end of the opening
/// run and has to finish the play in the open field. A returner met before he has taken a step is
/// stopped where he caught it, or behind it when he gave ground to get around the hit. A missed tackle
/// leaves him running until the next coverage player arrives.
struct PuntFirstTackle: Equatable {
    /// Yards from the catch to the end of the return.
    let yards: Int
    /// The gunner missed, and the next coverage player made the stop.
    let slipped: Bool

    /// An opening run this short means the gunner arrived as the returner turned upfield.
    static let flatFooted = 2

    static func resolve(runner: Athlete, gunner: Athlete, space: Double, openingGain: Int, seed: UInt64) -> Self {
        var draw = RandomSource(seed: seed ^ 0x53e9a1b7c40d2f68)
        let tackle = gunner.skills.technique * 0.55 + gunner.skills.power * 0.25 + gunner.skills.awareness * 0.20
        let balance = runner.skills.technique * 0.45 + runner.skills.power * 0.30 + runner.skills.speed * 0.25
        // More room gives the returner more ways to go, which makes the open-field tackle harder.
        let finishes = 0.80 + (tackle - balance) * 0.006 - max(0, space) * 0.004
        guard draw.unit() >= min(0.95, max(0.40, finishes)) else {
            guard openingGain <= flatFooted else { return Self(yards: openingGain, slipped: false) }
            return Self(yards: draw.unit() < 0.70 ? min(0, openingGain) : min(openingGain, -draw.integer(1...3)), slipped: false)
        }
        let pace = (runner.skills.speed - gunner.skills.speed) * 0.05
        let more = draw.integer(2...9) + Int((max(0, space) * 0.15 + pace).rounded())
        return Self(yards: max(0, openingGain) + max(1, more), slipped: true)
    }
}
