/// Count measured sacks separately so career totals can include seasons before yardage was filed.
public struct SackLoss: Equatable, Codable {
    public var count = 0
    public var yards = 0

    /// Older gamebooks used a six-yard estimate in the quarterback evaluation.
    func evaluationYards(totalSacks: Int) -> Int {
        yards + 6 * max(0, totalSacks - count)
    }
}
