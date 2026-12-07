import Foundation

/// The personnel groups whose run/pass call carries the run tell of the men who replace 11's receivers (#420).
enum PersonnelGroupCall: CaseIterable {
    case eleven, twelve, twentyOne, thirteen, twentyTwo

    init(package: OffensivePackage?, twoEnds: Bool) {
        switch package {
        case .thirteen?: self = .thirteen
        case .twentyOne?: self = .twentyOne
        case .twentyTwo?: self = .twentyTwo
        default: self = twoEnds ? .twelve : .eleven
        }
    }
}

extension Athlete {
    /// How well he leads a run as a blocker.
    var leadBlock: Double { skills.power * 0.46 + skills.technique * 0.30 + skills.awareness * 0.24 }
    /// How much more a receiver than a blocker he is, by his own ratings: positive for a pass catcher.
    var routeLean: Double { skills.hands * 0.5 + skills.awareness * 0.3 + skills.speed * 0.2 - leadBlock }
}

extension StaffPlan {
    /// How much a man who replaces a receiver tells the defense run, as a log odds ratio on the pass: a tight end
    /// replacing a receiver -0.30 and a lead back -0.43 at their usual ratings (NFL 2023, FTN: pass odds ratios within
    /// the same situation, 12 vs 11 and 13 vs 12 about 0.70, 21 vs 11 and 22 vs 12 about 0.55). A man who catches more
    /// like the receiver tells less and one who blocks more tells more; never more pass than the receiver himself. A
    /// system that keeps its ends and backs in to protect anyway tells less with any group, though still some.
    func runTell(of extra: Athlete?, role: Double, replacing receiver: Athlete?) -> Double {
        guard let extra else { return 0 }
        let own = receiver.map { 0.03 * (extra.routeLean - $0.routeLean) } ?? 0
        return min(0, max(-1.2, role + own)) * (1 - 0.3 * max(0, baseProtectionShare - 0.2) / 0.8)
    }

    /// The run/pass call for the personnel on the field. Each group's pass odds carry its run tell, and the caller's
    /// mix of groups in this situation keeps the situation's own pass rate.
    func personnelPassRate(_ rate: Double, group: PersonnelGroupCall, shares: [PersonnelGroupCall: Double],
                           tells: [PersonnelGroupCall: Double]) -> Double {
        guard rate > 0, rate < 1 else { return rate }
        func pass(_ odds: Double, _ call: PersonnelGroupCall) -> Double {
            let o = odds * exp(tells[call] ?? 0)
            return o / (1 + o)
        }
        func mixed(_ logOdds: Double) -> Double {
            shares.reduce(0) { $0 + $1.value * pass(exp(logOdds), $1.key) }
        }
        let total = shares.values.reduce(0, +)
        guard total > 0 else { return rate }
        let target = rate * total
        var low = -12.0, high = 12.0
        for _ in 0..<60 {
            let mid = (low + high) / 2
            if mixed(mid) < target { low = mid } else { high = mid }
        }
        return min(0.97, max(0.03, pass(exp((low + high) / 2), group)))
    }
}

extension AvailableRoster {
    /// The back the club would send in as its lead blocker, never the series carrier: the same pick as
    /// `offensiveUnit(for:using:)` makes when fresh.
    func leadBack(besides carrier: Int?, resting: Int? = nil) -> Athlete? {
        let backs = (byPosition[.rb] ?? []).filter { $0.id != carrier && $0.id != resting }.prefix(2)
        func leadGrade(_ back: Athlete) -> Double { back.passProtectionHelp * 0.65 + back.skills.power * 0.35 }
        return backs.max { leadGrade($0) < leadGrade($1) }
    }

    /// The run tell of each group the caller could send in, from the club's own depth chart: the third receiver, the
    /// second and third tight ends and the lead back. The club knows its own players' true ratings.
    func personnelTells(plan: StaffPlan, carrier: Int?, resting: Int? = nil) -> [PersonnelGroupCall: Double] {
        let ends = byPosition[.te] ?? [], receiver = (byPosition[.wr] ?? []).dropFirst(2).first
        let second = plan.runTell(of: ends.dropFirst().first, role: -0.30, replacing: receiver)
        let third = plan.runTell(of: ends.dropFirst(2).first, role: -0.30, replacing: receiver)
        let back = plan.runTell(of: leadBack(besides: carrier, resting: resting), role: -0.43, replacing: receiver)
        return [.eleven: 0, .twelve: second, .twentyOne: back, .thirteen: second + third, .twentyTwo: second + back]
    }
}

extension StaffMember {
    /// A play caller's own lean toward a second back, kept for his career: most use one less than the league's
    /// usual share, a few build around a fullback (NFL 2023 club 21 shares run from none to 42%). Its mean is about 1,
    /// and no caller goes past five times the usual share.
    var backfieldLean: Double { Self.backfieldLean(id: id) }

    static func backfieldLean(id: Int) -> Double {
        var tendency = RandomSource(seed: UInt64(bitPattern: Int64(id)) ^ 0x3f84d5b5b5470917)
        let u = max(1e-9, tendency.unit()), v = tendency.unit()
        let normal = sqrt(-2 * log(u)) * cos(2 * Double.pi * v)
        return min(5, exp(normal - 0.5))
    }
}
