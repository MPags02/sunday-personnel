/// A pass charted after the QB clears the first rusher and resets behind scrimmage.
public struct ExtendedThrow: Codable, Equatable {
    public let lane: RushLane
    public let yardsBehindLine: Double
    public let receiverOpen: Bool
}

struct ScrambleDrill {
    let receiver, defender: Athlete
    let secondary, deep: Bool
    let air: Int
    let release, lead, expectedOpen, placementCost: Double
    let chart: ExtendedThrow

    static func read(_ matchup: PassMatchup, path: QuarterbackEscape, pressure: Double, window: Double,
                     primaryDeep: Bool, depthDraw: Double, runsOnSight: Bool, seed: UInt64) -> Self? {
        guard let side = matchup.escapeAssignments, let duties = matchup.duties, matchup.screen == nil, path.isOpen else { return nil }
        let quarterback = matchup.quarterback
        var feet = RandomSource(seed: seed ^ 0xad32b069fc497b1d)
        let support = path.lane == .edge ? matchup.scrambleSupport?.edge : matchup.scrambleSupport?.middle
        let space = min(1.8, max(0, path.room - path.crossing))
        let firstDownWithinReach = Double(side.toGo) < 3 + space * 1.5 + (quarterback.skills.speed - 66) * 0.05
        let runPreference = (quarterback.skills.speed - 70) * 0.006 + (runsOnSight ? 0.35 : 0) + (firstDownWithinReach ? 0.28 : 0)
        let eyesUp = 0.53 + (quarterback.skills.awareness - 68) * 0.010 + (quarterback.style.patience - 0.5) * 0.28
        guard feet.unit() < chance(eyesUp - runPreference) else { return nil }

        let pursuit = support.map { ($0.skills.speed + $0.skills.awareness) / 2 } ?? path.firstPursuit
        let reset = (path.lane == .edge ? 0.48 : 0.32) + (73 - quarterback.skills.technique) * 0.005
        let freeTime = 0.40 + space * 0.88 + (quarterback.skills.speed - pursuit) * 0.017 + 0.30 * feet.unit()
        let scan = reset + 0.22 + feet.unit() * min(1.65, max(0, freeTime))
        guard scan <= freeTime else { return nil }
        let drop = min(8, max(3.5, 1.9 + 1.37 * window))
        let upfield = path.lane == .edge ? path.crossing * 1.2 + scan * 0.4 : path.crossing * 3.6 + scan * 1.6
        let behind = drop - upfield
        guard behind > 0 else { return nil }

        func workBackOrGo(_ receiver: Athlete, coveredBy defender: Athlete,
                          nearSide: Bool, secondary: Bool, depth: Int, seed: UInt64) -> Self? {
            var draw = RandomSource(seed: seed)
            let across = path.lane == .edge && !nearSide
            let distance = max(1, Int(scan * (2 + draw.unit() * 4)))
            let releaseVertical = 0.30 + quarterback.style.vertical * 0.26 + receiver.style.vertical * 0.18
            let goesLong = depth >= 16 && !across && draw.unit() < releaseVertical
            let air = min(matchup.yardsToGoal, goesLong ? depth + distance : max(1, depth - distance))
            let skills = goesLong ? receiver.skills.speed - defender.skills.speed : receiver.skills.technique - defender.skills.technique
            let focus = (receiver.skills.awareness - defender.skills.awareness) * 0.004
            let takesQuarterback = defender.id == support?.id && draw.unit() < chance(0.34 + (quarterback.skills.speed - 68) * 0.009 + (defender.style.risk - 0.5) * 0.22)
            let space = skills * 0.006 + focus + (takesQuarterback ? 0.25 : 0) - (across ? 0.13 : 0)
            let expected = chance(0.49 + space + (matchup.shell == .quarters && !goesLong ? 0.045 : 0))
            let lead = expected - draw.unit()
            let perceived = lead + (draw.unit() - 0.5) * (0.44 - (quarterback.skills.awareness - 65) * 0.006)
            guard perceived > 0.09 - (quarterback.style.risk - 0.5) * 0.28 else { return nil }
            let platform = 0.085 + (across ? 0.075 : 0) + (goesLong ? 0.025 : 0)
            return Self(receiver: receiver, defender: defender, secondary: secondary, deep: goesLong || air >= 20,
                        air: air, release: pressure + path.crossing + scan, lead: lead, expectedOpen: expected,
                        placementCost: max(0.03, platform - (quarterback.skills.technique - 69) * 0.0017),
                        chart: ExtendedThrow(lane: path.lane, yardsBehindLine: behind, receiverOpen: lead > 0))
        }

        let firstDepth = ReceivingPlay.targetDepth(qb: quarterback, deep: primaryDeep,
                                                 backRelease: matchup.backReadAlignment == .backfield && !primaryDeep, draw: depthDraw)
        let first = workBackOrGo(matchup.receiver, coveredBy: primaryDeep ? duties.deep : duties.short,
                                 nearSide: side.primary, secondary: false,
                                 depth: firstDepth, seed: seed ^ 0x6fdd645822c80589)
        guard let route = matchup.secondRoute else { return first }
        let secondDeep = route.deep && matchup.yardsToGoal >= 12
        let secondDepth = ReceivingPlay.targetDepth(qb: quarterback, deep: secondDeep, backRelease: false, draw: depthDraw)
        let second = workBackOrGo(route.receiver, coveredBy: route.defender, nearSide: side.secondary,
                                  secondary: true, depth: secondDepth, seed: seed ^ 0x307513c178de5cbd)
        guard let first, let second else { return first ?? second }
        let preference = (quarterback.style.vertical - 0.45) * Double(second.air - first.air) * 0.012
        return second.lead + preference > first.lead ? second : first
    }
}
