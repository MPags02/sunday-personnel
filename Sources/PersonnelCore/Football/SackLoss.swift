/// Yards lost on the sacks a passer took, from the official spot. Older gamebooks did not
/// file this, so the count says how many of his sacks were measured.
public struct SackLoss: Codable, Equatable {
    public var count = 0
    public var yards = 0

    mutating func add(_ other: Self) {
        count += other.count
        yards += other.yards
    }

    /// Club evaluations assumed six yards per sack before losses were filed.
    static let unmeasuredYards = 6

    func evaluationYards(sacks: Double) -> Double {
        Double(yards) + Double(Self.unmeasuredYards) * max(0, sacks - Double(count))
    }
}
