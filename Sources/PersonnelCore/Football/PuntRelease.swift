import Foundation

/// The two players who can release at the snap and the return-unit players assigned to them.
public struct PuntRelease: Codable, Equatable {
    public struct Matchup: Codable, Equatable {
        public let gunnerID, blockerID: Int
        public let helperID: Int?
        public let beatJam: Bool
        /// Space left to close when the kick arrives. A negative margin means the gunner arrived early.
        public let margin: Double
    }

    public let left, right: Matchup
    public var first: Matchup { left.margin <= right.margin ? left : right }

    private static func threat(_ gunner: Skills, against blocker: Athlete) -> Double {
        (gunner.speed - blocker.skills.speed) * 0.40
            + (gunner.technique - blocker.skills.technique) * 0.40
            + (gunner.power - blocker.skills.power) * 0.20
    }

    /// The receiving staff commits the wings before it sees the kick. From the opponent's
    /// half, a return is less likely and keeping more players inside is often preferable.
    /// The receiving staff weighs the opposing gunners through its read of them.
    /// `filmWeight` is how far the receiving staff's call follows its film read of the gunners (#258).
    static func assignments(coverage: [Athlete], returning: [Athlete], spot: Int, aggression: Double,
                            read: (Athlete) -> Skills = { $0.skills }, filmWeight: Double = 1, seed: UInt64) -> (left: Bool, right: Bool) {
        var draw = RandomSource(seed: seed ^ 0xb1dc09b524d660ef)
        let left = threat(read(coverage[2]), against: returning[1]) * filmWeight
        let right = threat(read(coverage[3]), against: returning[2]) * filmWeight
        let preference = (aggression - 0.5) * 0.15 + (returning[0].style.risk - 0.5) * 0.12
        let field = min(1, max(0, (Double(spot) - 18) / 36))
        let one = 0.70 - 0.66 * field + preference + max(left, right) * 0.003
        guard draw.unit() < min(0.90, max(0.02, one)) else { return (false, false) }
        let both = 0.34 - 0.29 * field + preference + min(left, right) * 0.002
        if draw.unit() < min(0.64, max(0.02, both)) { return (true, true) }
        let leftGetsHelp = draw.unit() < min(0.88, max(0.12, 0.5 + (left - right) * 0.014))
        return (leftGetsHelp, !leftGetsHelp)
    }

    static func resolve(coverage: [Athlete], returning: [Athlete], help: (left: Bool, right: Bool),
                        distance: Int, landingX: Double, hang: Double, seed: UInt64) -> Self {
        func contest(_ gunner: Athlete, _ blocker: Athlete, _ helper: Athlete?, at x: Double) -> Matchup {
            var draw = RandomSource(seed: seed ^ (x < 0 ? 0xd85a6f39cb1340ef : 0x8c52d14139fb9078))
            let balance = (blocker.skills.technique - gunner.skills.technique) * 0.012
                + (blocker.skills.power - gunner.skills.power) * 0.005
            let cleanRelease = draw.unit() < min(0.82, max(0.06, 0.35 - balance * 0.77))
            let handFight = cleanRelease ? 0.10 : max(0.21, 0.78 + balance + (draw.unit() - 0.5) * 0.72)
            var extra = 0.0
            if let helper {
                let leverage = (helper.skills.technique - gunner.skills.technique) * 0.009
                    + (helper.skills.awareness - gunner.skills.awareness) * 0.005
                let held = draw.unit() < min(0.93, max(0.25, 0.76 + leverage * 0.7))
                if held { extra = max(0.21, 0.85 + leverage + (draw.unit() - 0.5) * 0.65) }
            }
            // An NFL punt operation is about two seconds. Both ends may leave at the snap.
            let time = 2.0 + hang - 0.82 - handFight - extra
            let speed = max(5, 8.40 + (gunner.skills.speed - 65) * 0.048)
            let path = hypot(Double(distance), x - landingX)
            let margin = path - max(0, time) * speed
            return Matchup(gunnerID: gunner.id, blockerID: blocker.id, helperID: helper?.id, beatJam: cleanRelease && extra == 0, margin: margin)
        }
        return Self(left: contest(coverage[2], returning[1], help.left ? returning[3] : nil, at: -20),
                    right: contest(coverage[3], returning[2], help.right ? returning[4] : nil, at: 20))
    }

    /// The 2018 to 2020 tracked kicks show a moderate increase in hang time with distance,
    /// alongside considerable variation at the same distance.
    static func hangTime(distance: Int, punter: Athlete, aim: PuntPlacement.Aim, seed: UInt64) -> Double {
        var draw = RandomSource(seed: seed ^ 0xc190ad3cb2e73f45)
        let variation = (draw.unit() + draw.unit() + draw.unit() - 1.5) * 0.79
        return max(2.6, min(5.8, 4.28 + (Double(distance) - 44) * 0.013
            + (punter.skills.technique - 65) * 0.004 + (aim == .distance ? -0.05 : 0.08) + variation))
    }

    /// Yards the first gunner closes while the returner secures the catch and turns upfield.
    /// The return itself starts from the same point: its space is the margin less this distance.
    static let secureAndTurn = 5.0

    /// The space the returner can expect once he has the ball, before any blocking.
    var returnSpace: Double { first.margin - Self.secureAndTurn }

    /// The space a return actually has from a catch `toBoundary` yards from the nearer sideline. With the
    /// first gunner `margin` yards away, the returner can use about that much field to either side; the
    /// sideline takes away whatever lies beyond it, so near the boundary only the field side is open (#264).
    func returnSpace(toBoundary room: Double) -> Double {
        let margin = first.margin
        guard margin > room else { return margin - Self.secureAndTurn }
        return (margin + max(0, room)) / 2 - Self.secureAndTurn
    }

    /// Yards a return gains from the catch before anyone past the first gunner matters: the same opening
    /// run the return itself takes (FootballGame.resolvePunt), from the space the returner thinks he has.
    static func openingRun(space: Double) -> Double { 4 + space * 0.55 }

    /// A fair catch gives up the return to protect the ball. The returner takes the ball and runs whenever
    /// the opening run he expects beats that cost: securing a clean possession, and more of it around his own
    /// 10 to 15, where a hit at the catch can pin his offense. A gunner arriving as the ball comes down still
    /// leaves a short gain, which is why NFL returners take so many 0 to 5 yard returns (#335).
    /// `misread` is how far off his read of the gunner is while he looks the ball in.
    func shouldSignal(at receivingYard: Int, risk: Double, misread: Double = 0) -> Bool {
        let yard = Double(receivingYard)
        let pinned = min(1, max(0, (20 - yard) / 8)) * min(1, max(0, (yard - 4) / 6))
        let cost = Self.securingCost + 2.0 * pinned
        return Self.openingRun(space: returnSpace + misread) + (risk - 0.5) * 6 < cost
    }

    /// Yards of return a returner will give up for a clean, uncontested possession.
    static let securingCost = 2.0

    /// His read of the closing gunner while he tracks the ball: steadier with awareness.
    static func misread(awareness: Double, seed: UInt64) -> Double {
        var draw = RandomSource(seed: seed ^ 0x7f4a1c9e35d20b86)
        let spread = min(5, max(1.5, 3.5 - (awareness - 65) * 0.05))
        return (draw.unit() + draw.unit() + draw.unit() - 1.5) * 2 * spread
    }

    func usedOutside(_ id: Int) -> Bool { left.helperID == id || right.helperID == id }
}
