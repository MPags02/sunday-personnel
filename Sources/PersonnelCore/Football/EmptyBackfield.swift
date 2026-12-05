import Foundation

/// Empty sets (#420): the back flexes out of the backfield before a called pass, leaving five receivers and no back to
/// stay in and protect. NFL 2023 (FTN charting, no player in the backfield): 7.6% of snaps, 89% of them passes; 10% of
/// dropbacks on an ordinary down, 15-17% on third down, 3% with a late lead. Defenses sent five or more rushers less
/// often against it (18% against 26% on an ordinary down, 22% against 30% on third and long).
enum EmptyBackfield {
    /// The defense's extra-rusher rate against an empty set, relative to its usual rate.
    static let blitzLean = 0.72
}

extension Attack {
    /// The system's share of its called passes from an empty set on an ordinary down.
    var emptyRate: Double {
        switch self {
        case .spread: return 0.14
        case .quick: return 0.12
        case .zone: return 0.08
        case .protected: return 0.05
        }
    }
}

extension StaffPlan {
    /// The play caller's share of empty sets among his called passes, by the NFL's situation leans (FTN 2023):
    /// more on third down, almost none while protecting a late lead.
    func emptyRate(quarter: Int, seconds: Int, margin: Int, down: Int, distance: Int, spot: Int) -> Double {
        let hurry = (quarter == 2 || quarter >= 4) && seconds <= 120 && margin <= 0
        let lean: Double
        if hurry || spot >= 95 { lean = 1 }
        else if down >= 3 && distance >= 7 { lean = 1.7 }
        else if down >= 3 && distance >= 4 { lean = 1.5 }
        else if distance <= 2 { lean = 1 }
        else if quarter >= 4 && margin > 0 && seconds <= 300 { lean = 0.27 }
        else { lean = 1 }
        return min(0.6, offense.emptyRate * lean)
    }
}
