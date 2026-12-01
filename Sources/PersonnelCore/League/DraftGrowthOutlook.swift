/// Whole rating-point changes over the first two pro seasons of comparable prospects.
/// Scouting can limit headroom but never supplies the underlying player value.
struct DraftGrowthOutlook {
    let changes: [ClosedRange<Int>?]

    init?(position: Position, age: Int, publicRank: Int?) {
        guard let publicRank, publicRank > 0, (20...24).contains(age) else { return nil }
        let family: String
        switch position {
        case .c, .og, .ot: family = "OL"
        case .dt, .edge: family = "DL"
        case .cb, .s: family = "DB"
        case .k, .p:
            // 103 prospects across nine classes, including undrafted players. Public
            // rank forecasts opportunity; actual draft slot and career work are unknown.
            let leg = Self.specialistRange(at: publicRank, early: 1.957...3.315,
                                           middle: 0.316...2.139, late: 0.108...0.499)
            let placement = Self.specialistRange(at: publicRank, early: 3.994...9.221,
                                                 middle: 1.074...5.355, late: 0.270...1.259)
            changes = [leg, nil, placement, nil, nil, nil]
            return
        default: family = position.rawValue
        }
        let rank = publicRank <= 64 ? "top64" : "later"
        let ageGroup = age <= 22 ? "young" : "older"
        guard let sample = Self.samples["\(family)/\(rank)/\(ageGroup)"]
                ?? Self.samples["\(family)/\(rank)"] ?? Self.samples[family] else { return nil }
        changes = sample
    }

    /// Interpolate the observed 20th–80th percentiles at the three groups' median
    /// public ranks, keeping the nearest estimate beyond the observed landmarks.
    private static func specialistRange(at rank: Int, early: ClosedRange<Double>,
                                        middle: ClosedRange<Double>, late: ClosedRange<Double>) -> ClosedRange<Int> {
        let (first, second) = rank <= 226 ? (early, middle) : (middle, late)
        let ranks = rank <= 226 ? 164...226 : 226...258
        let fraction = Double(min(ranks.upperBound, max(ranks.lowerBound, rank)) - ranks.lowerBound)
            / Double(ranks.upperBound - ranks.lowerBound)
        func blend(_ a: Double, _ b: Double) -> Int {
            Int((a + (b - a) * fraction).rounded())
        }
        return blend(first.lowerBound, second.lowerBound)...blend(first.upperBound, second.upperBound)
    }

    func estimate(for rating: ScoutedRating) -> String? {
        guard let low = rating.low, let high = rating.high, changes.indices.contains(rating.id),
              let usual = changes[rating.id] else { return nil }
        let lower = min(usual.lowerBound, 99 - high)
        let upper = min(usual.upperBound, 99 - low)
        func signed(_ number: Int) -> String { number > 0 ? "+\(number)" : String(number) }
        if lower == upper { return lower == 0 ? "Usually steady" : "Around \(signed(lower))" }
        return "\(signed(lower)) to \(signed(upper))"
    }

    // 20th–80th percentiles in three independent 224-player draft classes.
    // Each retained group has at least 20 players. PersonnelSkill supplies column order:
    // power, speed, technique, awareness, hands, stamina.
    // Source and holdouts: github.com/MPags02/sunday-personnel/tree/65afabc/Tools/Experiments/DraftGrowthForecast
    private static let samples: [String: [ClosedRange<Int>]] = [
        "DB": [1...2, 1...2, 2...7, 1...6, 0...1, 1...3],
        "DB/later": [1...2, 1...2, 2...7, 1...6, 0...1, 1...3],
        "DB/later/young": [1...2, 1...2, 2...7, 1...5, 0...1, 1...3],
        "DB/later/older": [1...2, 1...2, 2...8, 1...6, 0...1, 1...3],
        "DB/top64": [1...2, 1...2, 3...7, 3...6, 0...1, 2...3],
        "DL": [1...4, 1...2, 2...6, 2...5, 0...1, 1...3],
        "DL/later": [1...3, 1...2, 2...5, 1...4, 0...1, 1...3],
        "DL/later/young": [1...4, 1...2, 2...6, 1...4, 0...1, 1...3],
        "DL/later/older": [1...3, 0...2, 2...5, 1...4, 0...1, 1...2],
        "DL/top64": [2...4, 1...2, 3...6, 4...6, 1...1, 2...3],
        "DL/top64/young": [2...4, 1...2, 4...7, 4...5, 1...1, 2...3],
        "DL/top64/older": [2...4, 1...2, 2...6, 3...6, 0...1, 2...3],
        "LB": [1...2, 1...2, 2...5, 1...6, 0...1, 1...2],
        "LB/later": [1...2, 0...1, 1...4, 1...5, 0...1, 1...2],
        "LB/later/young": [1...2, 0...1, 1...4, 1...5, 0...1, 1...2],
        "LB/later/older": [1...1, 0...1, 2...4, 1...4, 0...1, 1...2],
        "LB/top64": [1...2, 1...3, 3...6, 3...6, 1...1, 2...3],
        "OL": [1...2, 1...2, 2...7, 1...6, 0...1, 1...3],
        "OL/later": [1...2, 0...2, 2...7, 1...5, 0...1, 1...3],
        "OL/later/young": [1...2, 0...2, 2...6, 1...5, 0...1, 1...2],
        "OL/later/older": [1...2, 0...2, 2...8, 2...6, 0...1, 1...3],
        "OL/top64": [1...3, 1...2, 3...7, 4...6, 1...1, 1...3],
        "OL/top64/young": [1...2, 1...2, 3...7, 4...6, 1...1, 2...3],
        "QB": [1...3, 0...1, 1...6, 1...4, 0...1, 0...2],
        "QB/later": [0...2, 0...1, 1...3, 1...3, 0...1, 0...1],
        "RB": [1...4, 1...2, 2...6, 1...3, 1...4, 1...2],
        "RB/later": [1...3, 0...1, 2...5, 1...3, 1...3, 0...2],
        "TE": [1...2, 0...2, 1...3, 1...3, 1...4, 1...2],
        "TE/later": [1...1, 0...2, 1...3, 1...3, 1...3, 1...2],
        "WR": [1...2, 1...2, 2...5, 1...5, 1...4, 1...2],
        "WR/later": [1...2, 1...2, 2...5, 1...4, 1...4, 1...2],
        "WR/later/young": [1...2, 1...2, 2...4, 1...4, 1...3, 1...2],
        "WR/later/older": [1...2, 1...2, 2...6, 1...4, 1...4, 1...3],
        "WR/top64": [1...2, 1...3, 2...5, 3...5, 3...5, 2...2],
    ]
}
