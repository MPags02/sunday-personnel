import Foundation

/// A normal free kick. Field positions are measured from the receiving team's goal line.
public struct KickoffPlacement: Codable, Equatable {
    public enum Call: String, Codable { case landingZone, deep, squib }
    public enum Finish: String, Codable { case returned, deepTouchback, bouncedTouchback, shortOfZone, sideline }

    public let kickerID: Int
    public let call: Call
    public let firstLanding: Int
    public let finish: Finish
    public let fieldedAt: Int?

    var awardedSpot: Int? {
        switch finish {
        case .deepTouchback: return 35
        case .bouncedTouchback: return 20
        case .shortOfZone, .sideline: return 40
        case .returned: return nil
        }
    }
}

struct OrdinaryKickoff {
    /// Yards an ordinary return gains against an even coverage unit.
    static let ordinaryReturn = 23.7
    let kicker, returner: Athlete
    let protection, pursuit: Double
    let kickingAggression: Double
    /// The return the kicking staff expects: its read of the returner and his blockers, plus its film on him (#258).
    let expectedByKickingStaff: Double
    let quarter, seconds, kickingLead: Int

    init(kicker: Athlete, returner: Athlete, blockers: [Athlete], coverage: [Athlete],
         staff: StaffPlan, quarter: Int, seconds: Int, kickingLead: Int, read: (Athlete) -> Skills = { $0.skills }) {
        self.kicker = kicker
        self.returner = returner
        let block = blockers.reduce(0.0) { $0 + $1.skills.technique } / Double(max(1, blockers.count))
        let cover = coverage.reduce(0.0) { $0 + $1.skills.technique } / Double(max(1, coverage.count))
        protection = block - cover
        pursuit = coverage.reduce(0.0) { $0 + $1.skills.speed } / Double(max(1, coverage.count))
        kickingAggression = staff.aggression
        let seenBlock = blockers.reduce(0.0) { $0 + read($1).technique } / Double(max(1, blockers.count))
        let film = (staff.opponentKickReturns?[returner.id] ?? 0) * staff.returnFilmWeight
        expectedByKickingStaff = Self.ordinaryReturn + (read(returner).speed - pursuit) * 0.15 + (seenBlock - cover) * 0.12 + film
        self.quarter = quarter
        self.seconds = seconds
        self.kickingLead = kickingLead
    }

    private var ordinaryGain: Double {
        Self.ordinaryReturn + (returner.skills.speed - pursuit) * 0.15 + protection * 0.12
    }

    func play(random: inout RandomSource) -> (chart: KickoffPlacement, yards: Int?) {
        let late = (quarter == 2 || quarter == 4) && seconds <= 25
        let choice = random.unit()
        let precision = kicker.skills.technique - 70
        let specialist = kicker.position == .k || kicker.position == .p
        // A strong returner or vulnerable coverage, as the kicking staff reads and films them, makes conceding the 35
        // more appealing.
        let targetZone = min(0.985, max(0.37, 1.00 + precision * 0.007 + (kickingAggression - 0.5) * 0.30
            - (expectedByKickingStaff - 25) * 0.043 - (late ? 0.25 : 0)))
        let call: KickoffPlacement.Call
        if late && seconds <= 10 && (quarter == 2 || kickingLead > 0) && choice < 0.12 {
            call = .squib
        } else {
            call = choice < targetZone ? .landingZone : .deep
        }
        let aim: Double
        switch call {
        case .landingZone: aim = 3.6
        case .deep: aim = -6 - (kicker.skills.power - 70) * 0.20
        case .squib: aim = 12
        }
        let scatter = max(5, 8.5 - precision * 0.08)
        let mishit = random.unit() < max(0.010, 0.032 - precision * 0.0006)
        let shortfall = specialist ? 0.0 : max(5, 13 - (kicker.skills.power - 65) * 0.2)
        let landing = max(-14, min(39, Int((aim + shortfall + (random.unit() + random.unit() - 1) * scatter
            + (mishit ? Double(random.integer(13...23)) : 0)).rounded())))
        func result(_ outcome: KickoffPlacement.Finish, fielding: Int? = nil, yards: Int? = nil) -> (KickoffPlacement, Int?) {
            (KickoffPlacement(kickerID: kicker.id, call: call, firstLanding: landing, finish: outcome, fieldedAt: fielding), yards)
        }
        if landing > 20 { return result(.shortOfZone) }
        if landing > 0 && random.unit() < max(0.005, 0.021 - precision * 0.00055) {
            return result(.sideline)
        }
        var fielding = landing
        let bounced = (1...20).contains(landing) && random.unit() < max(0, (call == .squib ? 0.64 : 0.24) - Double(landing) * 0.032)
        if bounced {
            fielding = -random.integer(0...13)
        }
        if landing <= 0 || bounced {
            let dead: KickoffPlacement.Finish = bounced ? .bouncedTouchback : .deepTouchback
            let award = bounced ? 20 : 35
            let expectedStart = Double(fielding) + ordinaryGain
            let threshold = 0.65 + (expectedStart - Double(award)) * 0.042 + (returner.style.risk - 0.5) * 0.28
            if fielding <= -10 || random.unit() >= min(0.96, max(0.015, threshold)) { return result(dead) }
        }
        let highCatch = max(0, Double(fielding - 5)) * 0.60
        let fromEndZone = min(2.5, Double(max(0, -fielding)) * 0.35)
        var gain = Int((ordinaryGain - highCatch + fromEndZone + (random.unit() + random.unit() - 1) * 14).rounded())
        let burst = min(0.070, max(0.009, 0.033 + (returner.skills.speed - pursuit) * 0.0011 + protection * 0.001))
        if random.unit() < burst {
            gain += random.integer(11...35)
            if random.unit() < min(0.13, max(0.015, 0.055 + (returner.skills.speed - pursuit) * 0.0035)) {
                gain = 100 - fielding
            }
        }
        return result(.returned, fielding: fielding, yards: min(100 - fielding, max(1 - fielding, gain)))
    }
}
