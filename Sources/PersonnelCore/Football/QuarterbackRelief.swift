import Foundation

public struct QuarterbackChange: Codable, Equatable {
    public let incomingID, outgoingID: Int
    public let starterReturning: Bool
}

struct QuarterbackRotation {
    let starterID: Int?
    private(set) var reliefID: Int?

    mutating func passer(in roster: AvailableRoster, openingDrive: Bool, quarter: Int, seconds: Int, margin: Int,
                         chasingTimeouts: Int, seed: UInt64, event: inout PlayEvent) -> Athlete? {
        guard quarter >= 4, let room = roster.byPosition[.qb], room.count >= 2,
              let starter = room.first, starter.id == starterID else {
            reliefID = nil
            return nil
        }
        if let previous = reliefID {
            guard let reserve = room.first(where: { $0.id == previous }) else {
                reliefID = nil
                return nil
            }
            if openingDrive && (quarter > 4 || abs(margin) <= 16) {
                reliefID = nil
                event.quarterbackChange = .init(incomingID: starter.id, outgoingID: reserve.id, starterReturning: true)
                return starter
            }
            return reserve
        }
        guard openingDrive, quarter == 4, abs(margin) >= 17 else { return nil }
        let reserve = room[1]
        let probability = roster.club.plan.reliefChance(margin: margin, seconds: seconds,
            chasingTimeouts: chasingTimeouts, starter: starter, reserve: reserve)
        var sideline = RandomSource(seed: seed ^ 0x6986be9e2a9cdf2d)
        guard sideline.unit() < probability else { return nil }
        reliefID = reserve.id
        event.quarterbackChange = .init(incomingID: reserve.id, outgoingID: starter.id, starterReturning: false)
        return reserve
    }
}

extension StaffPlan {
    /// Chance that a staff opens a new fourth-quarter drive with its backup.
    /// Based on first substitutions by margin and time in 2021–25 regular-season drives.
    func reliefChance(margin: Int, seconds: Int, chasingTimeouts: Int, starter: Athlete, reserve: Athlete) -> Double {
        guard abs(margin) >= 17 else { return 0 }
        let size = Double(min(40, abs(margin)) - 21) / 7
        let time = Double(seconds - 300 + 8 * (chasingTimeouts - 2)) / 120
        let clock = margin > 0 ? -0.93 + 2.02 * size - 0.58 * time : -1.89 + 0.70 * size - 0.43 * time
        let trust = min(0.4, max(-0.4, (reserve.skills.awareness - starter.skills.awareness) * 0.017))
        let patience = (aggression - 0.5) * (margin > 0 ? -0.55 : -0.90)
        return 1 / (1 + exp(-(clock + trust + patience)))
    }
}
