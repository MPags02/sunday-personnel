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
    /// without two tight ends, scaled by how well his best second back leads a run. The situation leans are the NFL's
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
        return min(0.85, offense.secondBackRate * lean * leadFit)
    }

    /// The run/pass call once a second back is or is not on the field, as `personnelPassRate` weighs a second tight end:
    /// the lead back replaces a receiver and is as much a receiver as his hands, awareness and speed make him beside
    /// his blocking. The situation's pass rate holds across the caller's mix of the two groups.
    func secondBackPassRate(_ rate: Double, twoBacks: Bool, share: Double, end: Athlete, lead: Athlete?) -> Double {
        guard let lead, share > 0, share < 1, rate > 0, rate < 1 else { return rate }
        func receiving(_ player: Athlete) -> Double {
            let catching = player.skills.hands * 0.5 + player.skills.awareness * 0.3 + player.skills.speed * 0.2
            return catching / max(1, catching + player.passProtectionHelp)
        }
        let light = 3 + receiving(end)
        let backs = 2 + receiving(end) + receiving(lead)
        let ratio = 1 - (1 - baseProtectionShare) * (1 - backs / light)
        let mix = share * ratio + (1 - share)
        return min(0.97, max(0.03, rate * (twoBacks ? ratio : 1) / mix))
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
