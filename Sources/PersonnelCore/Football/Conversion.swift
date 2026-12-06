import Foundation

/// A conversion has its own personnel and scoring. It does not count as an ordinary rush, target or interception.
public struct ScrimmageTry: Codable, Equatable {
    public let offense, defense: [Int]
    let personnel: ScrimmagePersonnel
    /// The quarterback on a called pass. A sack and a throwaway leave the target empty.
    public let passerID: Int?
    /// The runner or actual target. Historical passes retain their recorded receiver.
    public let finisherID: Int?
    public let interceptedBy: Int?
    public var passWindow: TryPassRecord?
}

public struct DefensiveTryReturn: Codable, Equatable {
    public enum Source: String, Codable { case blockedKick, interceptedPass }
    public let source: Source
    public let clubID, returnerID: Int
}

extension PlayEvent {
    /// A single touchdown entry can record points for both clubs.
    public func points(for club: Int) -> Int {
        (scoringTeam == club ? points : 0) + (defensiveTryReturn?.clubID == club ? 2 : 0)
    }
}

/// The rusher who attacks a placekick and the protector he works against. Extra points and field goals use
/// the same rush. The edge can race the wing or the interior can penetrate the guard.
struct KickRush {
    let attacker, protector: Athlete
    let outside: Bool
    let leverage: Double

    init(protection: [Athlete], rush: [Athlete], draw: inout RandomSource) {
        let lane: ClosedRange<Int>
        switch draw.unit() {
        case ..<0.24: lane = 0...1 // Interior linemen
        case ..<0.68: lane = 2...3 // Defensive ends
        case ..<0.76: lane = 4...6 // Linebacker through the wing
        case ..<0.90: lane = 9...10 // Corner off the edge
        default: lane = 7...8 // Safety joining the rush
        }
        outside = lane.lowerBound >= 2
        attacker = rush[draw.integer(lane)]
        protector = protection[outside ? draw.integer(9...10) : draw.integer(3...4)]
        let rushSkill = outside ? attacker.skills.speed : attacker.skills.power
        leverage = 0.55 * rushSkill + 0.45 * attacker.skills.technique - protector.skills.technique
    }
}

enum Conversion {
    static func kick(_ event: inout PlayEvent, scoring: AvailableRoster, defending: AvailableRoster,
                     result: Double, wear: [Int: Double] = [:], roof: StadiumRoof? = nil, draw: inout RandomSource) {
        let kicker = scoring.placekicker
        let protection = scoring.specialTeams(.kickProtection, specialist: kicker)
        let rush = defending.specialTeams(.kickRush, wear: wear)
        event.extraPointKickerID = kicker.id
        event.extraPointPersonnel = ExtraPointPersonnel(kicking: protection.map(\.id), rushing: rush.map(\.id))
        let placekick = Placekicking(kicker, roof: roof)
        var successChance = placekick.extraPoint
        if let flag = KickSnapFoul.beforeKick(protection: protection, rush: rush, at: 85, seed: draw.state) {
            event.kickSnapFoul = flag
            let distance = 118 - flag.enforcedSpot
            successChance = chance(successChance + placekick.accuracy(from: distance) - placekick.accuracy(from: 33))
            let offender = (protection + rush).first { $0.id == flag.offenderID }
            let name = offender.map { " on \($0.name)" } ?? ""
            event.detail += " \(flag.kind.call)\(name) before the try. The extra point is from \(distance) yards."
        }
        guard result >= successChance else {
            event.points += 1
            event.detail += " Touchdown and extra point."
            return
        }

        // Most missed kicks are never blocked.
        let matchup = KickRush(protection: protection, rush: rush, draw: &draw)
        let attacker = matchup.attacker, leverage = matchup.leverage
        // An unfamiliar swing creates extra misses wide or short. It offers no extra rusher a free block.
        let lostAccuracy = kicker.position == .k ? 1 : min(1, 0.07 / (1 - successChance))
        guard draw.unit() < min(0.24, max(0.07, 0.15 + leverage / 400)) * lostAccuracy else {
            event.detail += " Touchdown. The extra point missed."
            return
        }

        event.tryBlockerID = attacker.id
        event.detail += " Touchdown. The extra point was blocked."
        // The blocker may collect it himself; other rushers are also on the field to recover the loose ball.
        let recovery = draw.unit() < 0.30 ? attacker : rush[draw.integer(0...10)]
        let pursuit = protection.reduce(0.0) { $0 + $1.skills.speed } / Double(protection.count)
        let breakaway = min(0.14, max(0.035, 0.08 + (recovery.skills.speed - pursuit) / 650))
        if draw.unit() < breakaway {
            event.defensiveTryReturn = DefensiveTryReturn(source: .blockedKick, clubID: defending.club.id, returnerID: recovery.id)
            event.detail += " \(recovery.name) returned it for two."
        }
    }

    static func kickChance(_ kicker: Athlete, roof: StadiumRoof? = nil) -> Double { Placekicking(kicker, roof: roof).extraPoint }

    struct GoalLineMatchup {
        let formation: Formation
        let pass: TryPassWindow
        let passShare, rushChance: Double
        var passChance: Double { pass.successChance }

        var successChance: Double { passShare * passChance + (1 - passShare) * rushChance }

        init(scoring: AvailableRoster, defending: AvailableRoster, quarter: Int, seconds: Int,
             margin: Int, wear: [Int: Double], draw: inout RandomSource) {
            let plan = scoring.club.plan
            let heavy = draw.unit() < plan.twoTightEndRate(quarter: quarter, seconds: seconds, margin: margin,
                                                           down: 1, distance: 2, spot: 98)
            let personnel = scoring.offensiveUnit(twoEnds: heavy, wear: wear)
            let offense = heavy ? personnel : scoring.alignReceivers(personnel, against: defending, seed: draw.state)
            let package = defending.club.plan.package(against: offense, quarter: quarter, seconds: seconds,
                margin: margin, down: 1, distance: 2, spot: 98, draw: draw.unit())
            var dimeStream = RandomSource(seed: draw.state ^ 0x3c6ef372fe94f82b)
            let group = Formation(attackers: scoring, defenders: defending, nickel: package != .base, heavy: heavy,
                                  targetDraw: draw.unit(), leftEdge: draw.unit() < 0.5, offensiveWear: wear,
                                  defensiveWear: wear, selectedOffense: offense, requestDime: package == .dime,
                                  dimeDraw: dimeStream.unit(), frontDraw: dimeStream.unit(), nickelDraw: dimeStream.unit())
            formation = group
            passShare = plan.offense == .spread ? 0.80 : plan.offense == .zone ? 0.67 : 0.74
            // Preview the available pass independently of the draw that will choose a run or a pass.
            var routeDraw = RandomSource(seed: draw.state ^ 0x8ad30122c5f79e4b)
            pass = TryPassWindow(formation: group, offense: plan, defense: defending.club.plan, draw: &routeDraw)
            let finish = 0.60 * group.back.skills.power + 0.40 * group.back.skills.technique
            let tackler = 0.55 * group.defense[4].skills.power + 0.45 * group.defense[4].skills.awareness
            rushChance = min(0.76, max(0.32, 0.555 + 0.005 * (group.runBlock - group.pursuit)
                + 0.003 * (finish - tackler)))
        }
    }

    static func twoPoints(_ event: inout PlayEvent, matchup: GoalLineMatchup, defending: AvailableRoster,
                          result: Double, draw: inout RandomSource) {
        let formation = matchup.formation
        let isPass = draw.unit() < matchup.passShare
        let resolution = isPass ? matchup.pass.resolve(ball: result, draw: &draw) : nil
        let made = resolution.map { $0.result == .caught } ?? (result < matchup.rushChance)
        let finisher = isPass ? resolution?.read?.receiver : formation.back
        let interceptor = resolution?.result == .intercepted ? resolution?.read?.defender : nil
        var attempt = ScrimmageTry(offense: formation.offense.map(\.id), defense: formation.defense.map(\.id),
                                   personnel: formation.personnel, passerID: isPass ? formation.passer.id : nil,
                                   finisherID: finisher?.id, interceptedBy: interceptor?.id)
        if let resolution {
            attempt.passWindow = TryPassRecord(primaryID: matchup.pass.primary.receiver.id, nextRead: resolution.checkedDown,
                route: resolution.read?.route, airYards: resolution.read?.air, defenderID: resolution.read?.defender.id,
                rusherID: resolution.hurried ? matchup.pass.rush.rusher.id : nil,
                blockerID: resolution.hurried ? matchup.pass.rush.blocker.id : nil, result: resolution.result)
        }
        event.scrimmageTry = attempt
        if made {
            event.points += 2
            event.detail += " Touchdown and two-point conversion."
        } else {
            event.detail += " Touchdown. Two-point try failed."
            if let interceptor {
                let pursuit = formation.offense.reduce(0.0) { $0 + $1.skills.speed } / Double(formation.offense.count)
                let breakaway = min(0.24, max(0.07, 0.135 + (interceptor.skills.speed - pursuit) / 600))
                if draw.unit() < breakaway {
                    event.defensiveTryReturn = DefensiveTryReturn(source: .interceptedPass, clubID: defending.club.id, returnerID: interceptor.id)
                    event.detail += " \(interceptor.name) returned the interception for two."
                }
            }
        }
    }
}
