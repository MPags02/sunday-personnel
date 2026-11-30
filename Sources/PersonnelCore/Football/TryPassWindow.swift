import Foundation

/// The untimed attempt has its own chart. A sack or a throwaway has no receiver or target depth.
public struct TryPassRecord: Codable, Equatable {
    public enum Route: String, Codable {
        case flat = "Flat", cross = "Goal-line cross", backLine = "Back of end zone"
    }
    public enum Result: String, Codable {
        case caught = "Caught for two", stopped = "Caught short", incomplete = "Incomplete"
        case intercepted = "Intercepted", sacked = "Sacked", discarded = "Thrown away"
    }
    public let primaryID: Int
    public let nextRead: Bool
    public let route: Route?
    public let airYards, defenderID, rusherID, blockerID: Int?
    public let result: Result
}

/// Geometry and assignments for a called pass from the two. Actual outcomes use an independent draw.
struct TryPassWindow {
    typealias Route = TryPassRecord.Route
    typealias Result = TryPassRecord.Result
    struct Read {
        let receiver, defender: Athlete
        let route: Route
        let air: Int
        let completion, crossesPlane: Double

    }
    struct Resolution {
        let result: Result
        let read: Read?
        let hurried, checkedDown: Bool
    }
    let quarterback: Athlete
    let primary: Read
    let outlet: Read?
    let rush: ProtectionDuel
    let pressure, sackedWhenHurried, discardsWhenHurried: Double
    let cleanOutlet, hurriedOutlet: Double

    init(formation original: Formation, offense: StaffPlan, defense: StaffPlan, draw: inout RandomSource) {
        var formation = original
        // A released back can be the design or the quarterback's later answer. Extra protection retains the back.
        if draw.unit() < 0.42 { formation.callBackfieldRoute(for: offense.offense, draw: &draw) }
        let qb = formation.passer
        quarterback = qb
        let jobs = formation.coverageDuties(shell: defense.defense, safetyDown: false, draw: &draw)
        let selected: Route
        if formation.target.id == formation.back.id && formation.backReadAlignment == .backfield {
            selected = .flat
        } else {
            let backLine = 0.24 + (offense.offense == .spread ? 0.09 : 0) + (qb.style.vertical - 0.5) * 0.12
            // The receiver can take the front pylon underneath the crossing routes. A tight end generally works through the plane.
            let frontPylon = formation.target.position == .te ? 0.07 : 0.24
            let landmark = draw.unit()
            selected = landmark < backLine ? .backLine : landmark < backLine + frontPylon ? .flat : .cross
        }
        let depth: Int
        switch selected {
        case .flat: depth = draw.integer(-1...5)
        case .cross: depth = draw.integer(2...7)
        case .backLine: depth = draw.integer(8...12)
        }
        let primaryDefender = selected == .backLine ? jobs.deep : jobs.short
        primary = Self.read(receiver: formation.target, defender: primaryDefender, route: selected, air: depth,
                            group: formation)
        let backStayed = formation.target.id != formation.back.id && draw.unit() < (offense.extraProtection ?? 0.38)
        if formation.target.id != formation.back.id && !backStayed {
            outlet = Self.read(receiver: formation.back, defender: jobs.outlet, route: .flat,
                               air: draw.integer(-1...5), group: formation)
        } else { outlet = nil }
        let edge = formation.edgeMatchup, inside = formation.interiorMatchup(overCenter: draw.unit() < 0.36)
        let edgeShare = min(0.82, max(0.26, 0.57 + (edge.advantage - inside.advantage) / 90))
        rush = draw.unit() < edgeShare ? edge : inside
        let blockingHelp = backStayed ? 0.035 : 0
        pressure = min(0.56, max(0.09, 0.245 + rush.advantage * 0.0065 + (selected == .backLine ? 0.065 : 0) - blockingHelp))
        let patience = qb.style.patience - 0.5
        sackedWhenHurried = min(0.36, max(0.055, 0.16 + patience * 0.11 + (75 - qb.skills.speed) * 0.0018
                                               + (75 - qb.skills.awareness) * 0.002 + (selected == .backLine ? 0.035 : 0)))
        discardsWhenHurried = min(0.20, max(0.025, 0.074 + (0.5 - qb.style.risk) * 0.09
                                                  + (primaryDefender.skills.awareness - formation.target.skills.technique) * 0.001))
        let readTime = (qb.skills.awareness - 70) * 0.0015 + (0.5 - qb.style.risk) * 0.05
        let leverage = (primaryDefender.skills.technique - formation.target.skills.technique) * 0.002
        cleanOutlet = outlet == nil ? 0 : min(0.22, max(0.035, 0.078 + readTime + leverage))
        hurriedOutlet = outlet == nil ? 0 : min(0.45, max(0.12, 0.25 + readTime + leverage))
    }

    private static func read(receiver: Athlete, defender: Athlete, route: Route, air: Int, group: Formation) -> Read {
        let qb = group.passer
        let placement = 0.60 * qb.skills.technique + 0.40 * qb.skills.awareness
        let receiving = 0.55 * receiver.skills.hands + 0.45 * receiver.skills.technique
        let covering = 0.50 * defender.skills.technique + 0.50 * defender.skills.awareness
        let accuracy = (placement - 72) * 0.003 + (receiving - covering) * 0.0035
        let finish: Double, ball: Double
        if air < 2 {
            // A completed pass short of the plane still has to beat a real defender to the goal line.
            ball = min(0.94, max(0.43, 0.77 + accuracy))
            let runner = 0.50 * receiver.skills.speed + 0.25 * receiver.skills.power + 0.25 * receiver.skills.technique
            let pursuit = 0.50 * defender.skills.speed + 0.30 * defender.skills.awareness + 0.20 * defender.skills.power
            finish = min(0.85, max(0.24, 0.61 - 0.045 * Double(2 - air) + (runner - pursuit) * 0.006))
        } else {
            // A crossing route can separate laterally. At the end line the passer has less space for placement.
            let boundary = max(0, Double(air - 7)) * (0.005 + max(0, 75 - placement) * 0.00015)
            ball = min(0.72, max(0.24, 0.458 + accuracy - boundary))
            finish = 1
        }
        return Read(receiver: receiver, defender: defender, route: route, air: air, completion: ball, crossesPlane: finish)
    }

    private func targetChance(outletShare: Double, hurried: Bool) -> Double {
        let hurryCost = hurried ? 0.035 : 0
        func score(_ read: Read) -> Double { (read.completion - hurryCost) * read.crossesPlane }
        return (1 - outletShare) * score(primary) + outletShare * score(outlet ?? primary)
    }

    var successChance: Double {
        let clean = targetChance(outletShare: cleanOutlet, hurried: false)
        let released = (1 - sackedWhenHurried) * (1 - discardsWhenHurried)
        return (1 - pressure) * clean + pressure * released * targetChance(outletShare: hurriedOutlet, hurried: true)
    }

    func resolve(ball: Double, draw: inout RandomSource) -> Resolution {
        let hurried = draw.unit() < pressure
        if hurried && draw.unit() < sackedWhenHurried {
            return Resolution(result: .sacked, read: nil, hurried: true, checkedDown: false)
        }
        if hurried && draw.unit() < discardsWhenHurried {
            return Resolution(result: .discarded, read: nil, hurried: true, checkedDown: false)
        }
        let checkedDown = outlet != nil && draw.unit() < (hurried ? hurriedOutlet : cleanOutlet)
        let read = checkedDown ? (outlet ?? primary) : primary
        if ball < read.completion - (hurried ? 0.035 : 0) {
            let scored = read.crossesPlane == 1 || draw.unit() < read.crossesPlane
            return Resolution(result: scored ? .caught : .stopped, read: read, hurried: hurried, checkedDown: checkedDown)
        }
        let edge = read.defender.skills.awareness - quarterback.skills.awareness
        let picked = draw.unit() < min(0.09, max(0.02, 0.052 + edge / 700))
        return Resolution(result: picked ? .intercepted : .incomplete, read: read, hurried: hurried, checkedDown: checkedDown)
    }
}
