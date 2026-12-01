import Foundation

extension LeagueMarket {
    func comparablePay(for player: Athlete, value: Valuation, durability: Double) -> (pay: Int, deals: Int)? {
        guard let comparables else { return nil }
        let lowerBand = Int(floor((value.projectedGrade - 3.5) / 8))
        func reference(_ band: Int) -> SalaryComparable? {
            guard let sample = comparables["\(player.position.rawValue)-\(band)"], sample.count >= 3, sample.cap > 0 else { return nil }
            return sample
        }
        let left = reference(lowerBand), right = reference(lowerBand + 1)
        guard left != nil || right != nil else { return nil }

        func salary(_ grade: Double) -> Int {
            Evaluation.annualEstimate(for: player, grade: grade, opportunity: value.expectedRole, cap: cap)
        }
        func adjusted(_ salary: Int) -> Int { max(750, Int(Double(salary) * durability / 50) * 50) }
        func anchor(_ grade: Double, _ sample: SalaryComparable?) -> (base: Int, quoted: Double) {
            let annual = salary(grade), base = adjusted(annual)
            guard let sample else { return (base, Double(base)) }
            let median = Double(sample.median) * Double(cap) / Double(sample.cap)
            let neighborhood = min(Double(annual) * 1.5, max(Double(annual) * 0.62, median))
            let quoted = 0.79 * Double(base) + 0.21 * neighborhood
            // An eight-grade band describes a group of players. Its median cannot outweigh
            // the club's estimates at the group's boundaries and reverse their order.
            return (base, min(Double(adjusted(salary(grade + 4))), max(Double(adjusted(salary(grade - 4))), quoted)))
        }

        let midpoint = Double(lowerBand * 8) + 3.5
        let low = anchor(midpoint, left), high = anchor(midpoint + 8, right)
        let base = adjusted(value.estimate)
        guard high.base > low.base else { return nil }
        let share = min(1, max(0, Double(base - low.base) / Double(high.base - low.base)))
        let deals = (share < 1 ? left?.count ?? 0 : 0) + (share > 0 ? right?.count ?? 0 : 0)
        guard deals > 0 else { return nil }
        // Interpolating final salaries also preserves a curved positional pay scale when
        // one neighboring band has too few signed contracts to supply a reference.
        let pay = low.quoted + share * (high.quoted - low.quoted)
        return (max(750, Int(pay / 50) * 50), deals)
    }
}
