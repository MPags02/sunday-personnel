import Foundation

/// 21 personnel (#420): a second back joins the ball carrier in the backfield, in the place of the third receiver,
/// and leads the way on a handoff. NFL 2023 (FTN charting) used it on 7.4% of snaps, almost all on early downs,
/// with a few clubs building their offense around a fullback and most barely using it.
extension Attack {
    /// The system's usual share of 21 personnel among its snaps without two tight ends on an ordinary early down.
    /// A wide zone offense leans on a lead back; the quick and spread games want the third receiver.
    var secondBackRate: Double {
        switch self {
        case .zone: return 0.21
        case .protected: return 0.13
        case .quick: return 0.06
        case .spread: return 0.035
        }
    }
}

extension StaffPlan {
    /// The play caller's share of 21 personnel for this down, distance, field position, clock and score, among snaps
    /// without two tight ends, scaled by his own lean toward a second back and by how well his best second back leads a
    /// run. The situation leans are the NFL's
    /// own (FTN 2023): a conversion down or a hurry spreads the field; a lead late in the game adds the blocker.
    func secondBackRate(quarter: Int, seconds: Int, margin: Int, down: Int, distance: Int, spot: Int,
                        leadFit: Double) -> Double {
        let hurry = (quarter == 2 || quarter >= 4) && seconds <= 120 && margin <= 0
        let lean: Double
        if hurry { lean = 0.08 }
        else if spot >= 95 { lean = 0.73 }
        else if down >= 3 && distance >= 4 { lean = 0.10 }
        else if distance <= 2 { lean = 0.70 }
        else if quarter >= 4 && margin > 0 && seconds <= 300 { lean = 1.39 }
        else { lean = 1 }
        return min(0.85, offense.secondBackRate * (backfieldLean ?? 1) * lean * leadFit)
    }
}

extension Athlete {
    /// How well a back leads a run: taking on a linebacker in the hole.
    var leadBlock: Double { skills.power * 0.46 + skills.technique * 0.30 + skills.awareness * 0.24 }
}

extension AvailableRoster {
    /// The second back for 21 personnel, never the ball carrier. The human GM's lineup takes the next healthy back on
    /// his depth chart. A rival's staff picks the back who leads a run best, by his true ratings.
    func secondBack(besides carrier: Athlete?) -> Athlete? {
        let backs = (byPosition[.rb] ?? []).filter { $0.id != carrier?.id }
        if club.plan.gmLineup == true { return backs.first }
        return backs.max { ($0.leadBlock, $1.id) < ($1.leadBlock, $0.id) }
    }

    /// How much the staff wants its second back on the field: 1 for an ordinary lead blocker, more for a true one.
    func secondBackFit(besides carrier: Athlete?) -> Double {
        guard let lead = secondBack(besides: carrier) else { return 0 }
        return min(1.8, max(0.3, 1 + (lead.leadBlock - 62) / 22))
    }
}

/// 13 and 22 personnel (#420): within the caller's two-tight-end snaps, a third tight end on the wing or a second back
/// in the last receiver's place. NFL 2023 (FTN charting): of 12, 13 and 22 snaps, 13 took 13% and 22 took 6%, both
/// leaning heavily to short yardage, the goal line and a late lead, and a few clubs living in them.
extension Attack {
    /// The system's usual share of 13 personnel among its two-tight-end snaps on an ordinary early down.
    var thirdEndRate: Double {
        switch self {
        case .protected: return 0.17
        case .zone: return 0.14
        case .quick: return 0.10
        case .spread: return 0.08
        }
    }
}

extension StaffPlan {
    /// The play caller's shares of 13 and 22 personnel among his two-tight-end snaps for this situation, each scaled by
    /// how well the extra man blocks (zero without one). The situation leans are the NFL's own (FTN 2023).
    func heavyGroupRates(quarter: Int, seconds: Int, margin: Int, down: Int, distance: Int, spot: Int,
                         thirdEndFit: Double, leadFit: Double) -> (threeEnds: Double, twoBacks: Double) {
        let hurry = (quarter == 2 || quarter >= 4) && seconds <= 120 && margin <= 0
        let ends: Double, backs: Double
        if hurry { (ends, backs) = (0.57, 0.93) }
        else if spot >= 95 { (ends, backs) = (1.19, 3.0) }
        else if down >= 3 && distance >= 4 { (ends, backs) = (0.55, 1) }
        else if distance <= 2 { (ends, backs) = (1.17, 2.9) }
        else if quarter >= 4 && margin > 0 && seconds <= 300 { (ends, backs) = (1.98, 2.5) }
        else { (ends, backs) = (1, 1) }
        let threeEnds = offense.thirdEndRate * ends * thirdEndFit
        // Clubs that lead with a fullback use him in 22 as well.
        let twoBacks = offense.secondBackRate * (backfieldLean ?? 1) * 0.25 * backs * leadFit
        let total = threeEnds + twoBacks
        let scale = total > 0.85 ? 0.85 / total : 1
        return (threeEnds * scale, twoBacks * scale)
    }
}

extension AvailableRoster {
    /// How much the staff wants a third tight end: zero without one, 1 for an ordinary blocker, more for a good one.
    /// The third end is the depth chart's (the club's own order).
    func thirdEndFit() -> Double {
        guard let ends = byPosition[.te], ends.count >= 3 else { return 0 }
        return min(1.6, max(0.3, 1 + (ends[2].leadBlock - 60) / 22))
    }
}
