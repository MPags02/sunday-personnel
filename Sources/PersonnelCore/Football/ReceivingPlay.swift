import Foundation

public struct CatchPursuit: Codable, Equatable {
    public let beatenDefenderID: Int?
    public let supportTacklerID: Int?
}

enum ReceivingPlay {
    /// A receiver whose route would take him beyond the end line settles in the back of the end zone.
    static func inboundsTarget(_ depth: Int, goal: Int, seed: UInt64) -> Int {
        guard depth >= goal + 10 else { return depth }
        var landmark = RandomSource(seed: seed ^ 0x6ca32ae16fe4fd72)
        return goal + landmark.integer(5...9)
    }

    /// A breaking route at the line to gain has to develop before the quarterback can throw it.
    static func breakAtMarker(receiver: Athlete, distance: Int, goal: Int, attack: Attack,
                              seed: UInt64) -> (depth: Int, ready: Double)? {
        var call = RandomSource(seed: seed ^ 0x8aa879734d53b518)
        let routeShare: Double
        switch attack {
        case .quick: routeShare = 0.53
        case .zone: routeShare = 0.44
        case .spread: routeShare = 0.64
        case .protected: routeShare = 0.60
        }
        let stretch = Double(max(0, distance - 10)) * 0.048
        let split = receiver.position == .wr ? 1.22 : 0.83
        guard call.unit() < max(0, routeShare * split - stretch) else { return nil }
        let push = receiver.position == .wr && call.unit() < 0.24 + receiver.style.vertical * 0.34
        let cushion = push ? 2.5 + call.unit() * 7.5 : call.unit() * 3 + 0.5
        let stem = min(Double(goal + 9), Double(distance) + cushion)
        let turn = (call.unit() - 0.30) * 2.8 - (receiver.skills.technique - 70) * 0.020
        let depth = inboundsTarget(max(1, Int((stem - turn).rounded())), goal: goal, seed: seed)
        let stride = 5.8 + (receiver.skills.speed - 65) * 0.027
        let breakTime = 0.61 + call.unit() * 0.38 - (receiver.skills.technique - 65) * 0.004
        return (depth, breakTime + stem / max(4, stride))
    }

    static func outletDepth(receiver: Athlete, release: Double, draw: Double) -> Int {
        // A back starts behind the QB. An attached end can turn upfield sooner.
        let start = receiver.position == .rb ? -5.0 : -2.0
        let pace = 1.8 + max(0, receiver.skills.speed - 45) * 0.018
        let travelTime = max(0.0, release - 1.25)
        let depthAtRelease = start + travelTime * pace
        let targetDepth = depthAtRelease + draw * 6.0 - 1.5
        return Int(targetDepth.rounded())
    }

    /// Measured from the offense's goal line so a defender catching the ball there has already scored.
    static func interceptionSpot(from line: Int, airYards: Int) -> Int {
        min(100, max(0, line + airYards))
    }

    /// A hitch, slant or quick out off a three-step drop: three to seven yards.
    static func quickRouteDepth(draw: Double) -> Int { 3 + Int(draw * 5) }

    /// Route depths by yard. Routes off the full drop run 1 to 19 air yards. The quick game, sight adjustments,
    /// checkdowns and screens already supply most of the NFL's throws inside eight yards, so these are what is left
    /// of the NFL's first and second reads (FTN charting 2022-24) once those are taken out: fewer hitches, and nearly
    /// two thirds at the intermediate curls, digs, outs and comebacks from 8 to 19. Deep shots run from 20 yards, and
    /// about one in five goes past 35, where the passer's arm decides how far the ball can go.
    static let underneathDepthShares = [0.0405, 0.0529, 0.0404, 0.0575, 0.0672, 0.0517, 0.0344, 0.0750, 0.0695, 0.0655,
                                        0.0659, 0.0612, 0.0553, 0.0525, 0.0529, 0.0444, 0.0411, 0.0376, 0.0345]
    /// How often a quick-game system's own pass call is a route off the full drop (#572). NFL clubs' short share
    /// of read throws runs only from 43% to 56% (10th to 90th percentile, 2022-24), so the quickest offense is a
    /// lean toward the three-step game, not a rule.
    static let quickSystemFullDropShare = 0.5
    /// Pressures in the last five dropbacks before a coordinator answers with the quick game or more protection.
    /// Two in five is an ordinary day (NFL pressure rate about 30%); three in five is twice the usual rate.
    static let pressuresBeforeAnswer = 3
    static let deepDepthShares = [0.1139, 0.0787, 0.0713, 0.0639, 0.0601, 0.0592, 0.0489, 0.0406, 0.0398, 0.0372,
                                  0.0359, 0.0287, 0.0260, 0.0258, 0.0223, 0.0226]

    static func targetDepth(qb: Athlete, deep: Bool, backRelease: Bool, draw: Double) -> Int {
        if backRelease { return -3 + Int(draw * 10) }
        func depth(from first: Int, shares: [Double], scale: Double) -> Int? {
            var reached = 0.0
            for (index, share) in shares.enumerated() {
                reached += share * scale
                if draw < reached { return first + index }
            }
            return nil
        }
        if !deep {
            let total = underneathDepthShares.reduce(0, +)
            return depth(from: 1, shares: underneathDepthShares, scale: 1 / total) ?? 1 + underneathDepthShares.count - 1
        }
        if let depth = depth(from: 20, shares: deepDepthShares, scale: 1) { return depth }
        let tailStart = deepDepthShares.reduce(0, +)
        let reach = 12 + max(0, qb.skills.power - 40) * 0.40
        return 36 + Int((draw - tailStart) / (1 - tailStart) * reach)
    }

    static func flatGain(receiver: Athlete, defender: Athlete, help: Athlete?, air: Int, room: Int,
                         open: Bool, shell: Coverage, rotating: Bool, seed: UInt64)
                         -> (yards: Int, pursuit: CatchPursuit?, tackler: Int?, missedGap: Int?) {
        var ball = RandomSource(seed: seed ^ 0xc5bd83b1ee6e7903)
        let pace = (receiver.skills.speed - defender.skills.speed) * 0.055
        let diagnose = chance(0.55 + (defender.skills.awareness - receiver.skills.technique) * 0.010)
        let meetsAtCatch = !open && !rotating && ball.unit() < diagnose
        let meeting: Int
        if meetsAtCatch {
            meeting = ball.integer(0...2)
        } else {
            // A defender coming downhill must cross the line to meet a back who catches behind it.
            let cushion = open ? (shell == .press ? 3.3 : 5.0) : 1.5
            let downhill = max(0, cushion + ball.unit() * 4 - Double(air))
            let lateral = (open ? 1.2 : 0.3) + ball.unit() * (open ? 3.5 : 1.8)
            let rotation = rotating ? 1.5 : 0
            // A defender with eyes on the passer can break while the ball travels into the flat.
            let anticipation = max(0, min(1, 0.52 + (defender.skills.awareness - receiver.skills.technique) * 0.009))
            let breaksEarly = !rotating && ball.unit() < anticipation
            let closedBeforeCatch = breaksEarly ? 2.0 + ball.unit() * 5.0 : ball.unit()
            meeting = max(0, Int((downhill * 0.80 + lateral + pace + rotation - closedBeforeCatch).rounded()))
        }
        guard meeting < room else { return (max(0, room), nil, nil, nil) }
        let balance = receiver.skills.power * 0.40 + receiver.skills.technique * 0.35 + receiver.skills.speed * 0.25
        let tackle = defender.skills.technique * 0.50 + defender.skills.power * 0.30 + defender.skills.awareness * 0.20
        let escape = chance((open ? 0.17 : 0.09) + (balance - tackle) * 0.005)
        guard ball.unit() < escape else { return (meeting, nil, defender.id, nil) }
        let next = help ?? defender
        let closing = (receiver.skills.speed - next.skills.speed) * 0.08
        let openField = 3 + 17 * pow(ball.unit(), 1.7) + closing
        let breakaway = ball.unit() < chance(0.095 + (receiver.skills.speed - next.skills.speed) * 0.004)
        let yards = meeting + max(1, Int(openField)) + (breakaway ? ball.integer(10...42) : 0)
        let supportTackler = !breakaway && yards < room ? help?.id : nil
        return (yards, CatchPursuit(beatenDefenderID: defender.id, supportTacklerID: supportTackler), supportTackler,
                yards - meeting)
    }

    static func afterCatch(speed: Double, pursuit: Double, open: Bool, nearLine: Bool, seed: UInt64) -> Int {
        var run = RandomSource(seed: seed ^ 0xaf29cac698d810c1)
        let advantage = speed - pursuit
        let room = open ? (nearLine ? 10.0 : 7.0) : 3.0
        let ordinary = Int(run.unit() * max(1, room + advantage * 0.06))
        let escape = max(0.006, min(0.05, 0.023 + advantage * 0.0008))
        guard open && run.unit() < escape else { return ordinary }
        let stride = run.unit()
        return ordinary + 9 + Int(stride * stride * (27 + speed * 0.38))
    }
}
