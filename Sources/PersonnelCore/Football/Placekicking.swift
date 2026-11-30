import Foundation

/// The staff's practiced field-goal range and accuracy from a hold. Kickoffs and punts are different duties.
struct Placekicking {
    enum Experience { case specialist, dualSpecialist, practiced, emergency }
    let experience: Experience
    let range: Int
    let extraPoint: Double
    private let technique: Double

    init(_ player: Athlete) {
        technique = player.skills.technique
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
            return chance(1.04 - max(0, Double(distance - 28)) * 0.013 + (technique - 65) * 0.006)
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
