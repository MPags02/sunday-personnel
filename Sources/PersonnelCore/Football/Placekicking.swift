import Foundation

/// The staff's practiced field-goal range and accuracy from a hold. Kickoffs and punts are different duties.
struct Placekicking {
    enum Experience { case specialist, dualSpecialist, practiced, emergency }
    let experience: Experience
    let range: Int
    let extraPoint: Double
    private let technique: Double
    private let power: Double

    init(_ player: Athlete) {
        technique = player.skills.technique
        power = player.skills.power
        if player.position == .k {
            experience = .specialist
            range = 49 + Int(player.skills.power / 6.5)
            extraPoint = chance(0.94 + (technique - 65) * 0.002)
            return
        }

        // A separate, repeatable player trait keeps a punter's placement work distinct from punt technique.
        // Existing players get the same profile across reloads, trades and age-related changes.
        let identity = player.name.utf8.reduce(UInt64(bitPattern: Int64(player.id)) ^ 0xee5b711e) {
            ($0 ^ UInt64($1)) &* 1_099_511_628_211
        }
        var profile = RandomSource(seed: identity)
        let background = profile.unit(), touch = profile.unit(), leg = (player.skills.power - 65) / 10
        if player.position == .p && background < 0.10 {
            experience = .dualSpecialist
            extraPoint = 0.82 + 0.08 * touch
            range = Int(48 + touch * 5 + leg)
        } else if background < (player.position == .p ? 0.60 : 0.008) {
            experience = .practiced
            extraPoint = 0.56 + 0.18 * touch
            range = Int(35 + touch * 8 + leg)
        } else {
            experience = .emergency
            let punter = player.position == .p
            extraPoint = (punter ? 0.32 : 0.13) + 0.19 * touch
            range = Int((punter ? 29 : 21) + touch * 7 + leg)
        }
    }

    func accuracy(from distance: Int) -> Double {
        if experience == .specialist {
            // Aim and carry are separate. Near this kicker's practiced range, a straight ball can still fall short.
            let yards = Double(distance)
            let aim = 2.76 - 0.125 * (yards - 35) + 0.059 * max(0, yards - 46)
                + 0.055 * max(0, 32 - yards) + (technique - 76) * 0.034
            let carry = (55 + power / 6.5 - yards) / 4.2
            return 1 / (1 + exp(-aim)) / (1 + exp(-carry))
        }
        return chance(extraPoint - Double(distance - 33) * 0.021 - Double(max(0, distance - 40)) * 0.012)
    }

    /// With no workable kick, compare an offensive first down against the field position a punt would buy.
    func keepOffense(spot: Int, toGo: Int, punter: Athlete, staff: StaffPlan, draw: Double) -> Bool {
        guard experience != .specialist, spot >= 50, 117 - spot > range else { return false }
        let toGoal = 100 - spot
        let flight = staff.puntFlight(for: punter)
        let expectedStart = flight.reduce(0.0) { total, yards in
            total + Double(yards >= toGoal ? 20 : toGoal - yards + 3)
        } / Double(flight.count)
        let yardsBought = Double(toGoal) - expectedStart
        if yardsBought <= 0 { return true }

        // First-down field position was worth roughly 0.05 points per yard, and flipping possession
        // about 4.2 points, in the 2021-25 NFL sample. Longer conversions are progressively less likely.
        let convert = max(0.065, 0.68 * exp(-0.11 * Double(max(0, toGo - 1))))
        let valueOfFirst = convert * (4.2 + 0.05 * Double(toGo))
        let staffMargin = (staff.aggression - 0.5) * 0.4 + (draw - 0.5) * 0.2
        return valueOfFirst + staffMargin > 0.052 * yardsBought
    }

    var confidence: Double {
        experience == .specialist ? (technique - 65) * 0.003 : (extraPoint - 0.94) * 1.5
    }

    /// With only one snap left, a specialist can sacrifice carry margin for a longer attempt.
    func attemptRange(quarter: Int, seconds: Int, margin: Int, playoff: Bool) -> Int {
        guard experience == .specialist, (1...4).contains(seconds) else { return range }
        let canTieOrWin = (-3...0).contains(margin) && (quarter == 4 || (quarter == 5 && !playoff))
        guard quarter == 2 || canTieOrWin else { return range }
        return range + Int(max(0, power - 60) / 5)
    }

    enum FourthDownUnit { case kick, offense, punt }

    /// A missed long kick hands over possession at the hold. A punt or a reachable first down can be more attractive.
    func longFourthDown(spot: Int, toGo: Int, quarter: Int, seconds: Int, scoreMargin: Int,
                        offense: AvailableRoster, defense: AvailableRoster, staff: StaffPlan, draw: Double) -> FourthDownUnit? {
        let distance = 117 - spot
        guard experience == .specialist, (48...69).contains(distance), toGo >= 3 else { return nil }
        let toGoal = 100 - spot
        let flights = staff.puntFlight(for: offense.specialist(.p))
        let puntStart = flights.reduce(0.0) { total, flight in
            total + Double(flight >= toGoal ? 20 : max(1, toGoal - flight + 3))
        } / Double(flights.count)
        let missedKickStart = Double(distance - 10)
        let fieldAtRisk = missedKickStart - puntStart
        // Staff can trust a kick well inside the player's normal line while being more selective at its edge.
        let rangeInHand = min(0.11, max(0, Double(range - distance - 2)) * 0.014)
        let minimumMake = 0.549 + 0.0037 * fieldAtRisk - rangeInHand
        var kick = distance <= range ? (accuracy(from: distance) - minimumMake) * 6 : -.infinity

        let qb = offense.byPosition[.qb]?.first
        let passing = qb.map { ($0.skills.technique + $0.skills.awareness) / 2 } ?? 30
        let cover = defense.byPosition[.cb]?.first?.skills.technique ?? 48
        let matchup = (passing - cover) * 0.012
        let convert = 1 / (1 + exp((Double(toGo) - 4.3) * 0.22 - matchup))
        let opportunity = convert * (3.4 + 0.05 * Double(min(toGo, 25)))
        let fieldCost = 0.057 * (Double(toGoal) - puntStart)
        let willingness = (staff.fourthDownWillingness ?? staff.aggression) - 0.6
        var firstDown = opportunity - fieldCost - 0.38 + willingness * 0.72
        if quarter == 4 && scoreMargin < 0 && seconds < 360 {
            let remaining = min(1, Double(360 - seconds) / 240)
            firstDown += remaining * 0.55
            if scoreMargin >= -3 { kick += remaining * 1.1 }
        }
        // A coach with a marginal call can accept the field-position risk of either attacking option.
        let margin = (draw - 0.5) * 0.75
        if kick > max(firstDown, margin) { return .kick }
        return firstDown > margin ? .offense : .punt
    }

    var report: String {
        switch experience {
        case .specialist: return "Field-goal range · \(range) yd"
        case .dualSpecialist: return "Dual specialist · \(range) yd range"
        case .practiced: return "Practiced backup · \(range) yd range"
        case .emergency: return "Emergency only · \(range) yd range"
        }
    }
}

extension Athlete {
    /// Only a listed specialist or a field player with actual placekick preparation needs a card entry.
    public var placekickReport: String? {
        let ability = Placekicking(self)
        return position == .k || position == .p || ability.experience == .practiced ? ability.report : nil
    }
}

extension GameClub {
    /// Shown on the depth chart only when the team has to borrow its placekicker.
    public var emergencyPlacekickDuty: (player: Athlete, report: String)? {
        guard !players.contains(where: { $0.position == .k && $0.weeksOut == 0 }),
              let roster = try? AvailableRoster(self) else { return nil }
        let cover = roster.placekicker
        return (cover, Placekicking(cover).report)
    }
}

extension AvailableRoster {
    var placekicker: Athlete {
        if let kicker = byPosition[.k]?.first { return kicker }
        // A rehearsed field player can kick while the punter holds. Leave healthy quarterbacks in their own role.
        let field = healthy.filter { $0.position != .qb && $0.position != .k }
        return (field.isEmpty ? healthy : field).max { Placekicking($0).extraPoint < Placekicking($1).extraPoint }!
    }
}


extension StaffPlan {
    func puntFlight(for punter: Athlete) -> ClosedRange<Int> {
        let base = Int(32 + punter.skills.power * 0.17) - (directionalPunts == true ? 4 : 0)
        return (base - 7)...(base + 12)
    }
}
