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

/// 13 and 22 personnel (#420): within the caller's two-tight-end snaps, a third tight end on the wing or a second back
/// in the last receiver's place. NFL 2023 (FTN charting): of 12, 13 and 22 snaps, 13 took 13% and 22 took 6%, both
/// leaning heavily to short yardage, the goal line and a late lead, and a few clubs living in them.
enum HeavyGroup {
    case twoEnds, threeEnds, twoBacks
}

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
        let twoBacks = offense.secondBackRate * 0.25 * backs * leadFit
        let total = threeEnds + twoBacks
        let scale = total > 0.85 ? 0.85 / total : 1
        return (threeEnds * scale, twoBacks * scale)
    }

    /// The run/pass call across 12, 13 and 22, as `personnelPassRate` weighs 12 against 11: the extra tight end or back
    /// replaces a receiver and is as much a receiver as his hands, awareness and speed make him beside his blocking.
    /// The two-tight-end call's pass rate holds across the caller's mix.
    func heavyGroupPassRate(_ rate: Double, group: HeavyGroup, threeEnds: Double, twoBacks: Double,
                            ends: [Athlete], third: Athlete?, lead: Athlete?) -> Double {
        guard ends.count >= 2, rate > 0, rate < 1, threeEnds + twoBacks > 0 else { return rate }
        let two = 2 + ends[0].receivingShare + ends[1].receivingShare
        func ratio(_ extra: Athlete?) -> Double {
            guard let extra else { return 1 }
            let heavier = 1 + ends[0].receivingShare + ends[1].receivingShare + extra.receivingShare
            return 1 - (1 - baseProtectionShare) * (1 - heavier / two)
        }
        let ends3 = ratio(third), backs2 = ratio(lead)
        let mix = threeEnds * ends3 + twoBacks * backs2 + (1 - threeEnds - twoBacks)
        let own: Double
        switch group {
        case .twoEnds: own = 1
        case .threeEnds: own = ends3
        case .twoBacks: own = backs2
        }
        return min(0.97, max(0.03, rate * own / mix))
    }
}

extension Athlete {
    /// How much of a receiver he is beside his blocking.
    var receivingShare: Double {
        let catching = skills.hands * 0.5 + skills.awareness * 0.3 + skills.speed * 0.2
        return catching / max(1, catching + passProtectionHelp)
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
