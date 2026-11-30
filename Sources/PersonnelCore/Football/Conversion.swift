import Foundation

/// A conversion has its own personnel and scoring. It does not count as an ordinary rush, target or interception.
public struct ScrimmageTry: Codable, Equatable {
    public let offense, defense: [Int]
    let personnel: ScrimmagePersonnel
    public let passerID: Int?
    public let finisherID: Int
    public let interceptedBy: Int?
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

enum Conversion {
    static func kick(_ event: inout PlayEvent, scoring: AvailableRoster, defending: AvailableRoster,
                     result: Double, draw: inout RandomSource) {
        let kicker = scoring.specialist(.k)
        let protection = scoring.specialTeams(.kickProtection, specialist: kicker)
        let rush = defending.specialTeams(.kickRush)
        event.extraPointKickerID = kicker.id
        event.extraPointPersonnel = ExtraPointPersonnel(kicking: protection.map(\.id), rushing: rush.map(\.id))
        guard result >= kickChance(kicker) else {
            event.points += 1
            event.detail += " Touchdown and extra point."
            return
        }

        // The edge can race the wing or the interior can penetrate the guard. Most missed kicks are never blocked.
        let lane: ClosedRange<Int>
        switch draw.unit() {
        case ..<0.24: lane = 0...1 // Interior linemen
        case ..<0.68: lane = 2...3 // Defensive ends
        case ..<0.76: lane = 4...6 // Linebacker through the wing
        case ..<0.90: lane = 9...10 // Corner off the edge
        default: lane = 7...8 // Safety joining the rush
        }
        let outside = lane.lowerBound >= 2
        let attacker = rush[draw.integer(lane)]
        let protector = protection[outside ? draw.integer(9...10) : draw.integer(3...4)]
        let rushSkill = outside ? attacker.skills.speed : attacker.skills.power
        let leverage = 0.55 * rushSkill + 0.45 * attacker.skills.technique - protector.skills.technique
        guard draw.unit() < min(0.24, max(0.07, 0.15 + leverage / 400)) else {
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

    static func kickChance(_ kicker: Athlete) -> Double { chance(0.94 + (kicker.skills.technique - 65) * 0.002) }

    struct GoalLineMatchup {
        let formation: Formation
        let passShare, passChance, rushChance: Double

        var successChance: Double { passShare * passChance + (1 - passShare) * rushChance }

        init(scoring: AvailableRoster, defending: AvailableRoster, quarter: Int, seconds: Int,
             margin: Int, wear: [Int: Double], draw: inout RandomSource) {
            let plan = scoring.club.plan
            let heavy = draw.unit() < (plan.offense == .protected ? 0.66 : 0.19)
            let offense = scoring.offensiveUnit(twoEnds: heavy, wear: wear)
            let nickel = draw.unit() < defending.club.plan.nickelRate(against: offense, quarter: quarter,
                seconds: seconds, margin: margin, down: 1, distance: 2, spot: 98)
            let group = Formation(attackers: scoring, defenders: defending, nickel: nickel, heavy: heavy,
                                  targetDraw: draw.unit(), leftEdge: draw.unit() < 0.5, offensiveWear: wear,
                                  defensiveWear: wear, selectedOffense: offense)
            formation = group
            passShare = plan.offense == .spread ? 0.80 : plan.offense == .zone ? 0.67 : 0.74
            let placement = 0.60 * group.passer.skills.technique + 0.40 * group.passer.skills.awareness
            let catchWindow = 0.55 * group.target.skills.hands + 0.45 * group.target.skills.technique
            let coverage = 0.50 * group.corner.skills.technique + 0.50 * group.corner.skills.awareness
            passChance = min(0.69, max(0.25, 0.445 + 0.003 * (placement - 72)
                + 0.0035 * (catchWindow - coverage) + 0.0025 * (group.protection - group.rush)))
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
        let finisher = isPass ? formation.target : formation.back
        let made = result < (isPass ? matchup.passChance : matchup.rushChance)
        var interceptor: Athlete?
        if isPass && !made {
            let coverage = formation.coverageDuties(shell: defending.club.plan.defense, safetyDown: false, draw: &draw)
            let coverageEdge = coverage.short.skills.awareness - formation.passer.skills.awareness
            if draw.unit() < min(0.09, max(0.02, 0.052 + coverageEdge / 700)) { interceptor = coverage.short }
        }
        event.scrimmageTry = ScrimmageTry(offense: formation.offense.map(\.id), defense: formation.defense.map(\.id),
                                         personnel: formation.personnel,
                                         passerID: isPass ? formation.passer.id : nil, finisherID: finisher.id,
                                         interceptedBy: interceptor?.id)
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
