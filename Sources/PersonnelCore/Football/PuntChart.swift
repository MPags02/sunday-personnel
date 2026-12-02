import Foundation

public struct PuntChart: Codable, Equatable {
    public enum Ending: String, Codable {
        case half = "Halftime", overtime = "End of regulation", game = "Final"
    }
    public struct Bounce: Codable, Equatable {
        /// The first bounce, measured from the receiving team's goal line.
        public let landingSpot: Int
        public let downedBy: Int?
    }

    public let receivingClub, kickingScore, receivingScore: Int
    public var bounce: Bounce?
    public var targetFromGoal: Int?
    public var placement: PuntPlacement?
    public var release: PuntRelease?
    /// Only on a return where the runner got around the first gunner.
    public var pursuit: PuntPursuit?
    /// The coverage player who finished a return of ten or more yards. Shorter stops are the play's puntStopID.
    public var returnTacklerID: Int?
    public var muff: PuntMuff?
    public var ending: Ending?

    /// A returner may leave a difficult kick alone, especially near his goal line.
    static func unfielded(at landing: Int, space: Double, pursuit: Double, blocking: Double,
                          risk: Double, directional: Bool, seed: UInt64) -> (spot: Int, covered: Bool)? {
        var draw = RandomSource(seed: seed ^ 0x2d9ec5b46a7f3811)
        let nearGoal = max(0, Double(14 - landing) / 13)
        let difficult = max(0, min(0.16, -space / 65))
        let leave = 0.015 + 0.61 * nearGoal + difficult + (0.5 - risk) * 0.09 + (directional ? 0.035 : 0)
        guard draw.unit() < chance(leave) else { return nil }

        let roll = draw.integer(-2...10)
        let reaches = draw.unit() < chance(0.65 + (pursuit - blocking) * 0.012 - space * 0.012 + (directional ? 0.08 : 0))
        let yardsToGunner = max(0, 4 + Int((space * 0.15 - (pursuit - blocking) * 0.05).rounded()) + draw.integer(-4...4))
        let dead = max(0, landing - (reaches ? min(roll, yardsToGunner) : roll))
        return (dead, dead > 0 && reaches)
    }
}
