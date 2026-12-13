import Foundation

public struct OnsideKick: Codable, Equatable {
    public let kickingClub, kickerID, recovererID, recoveringClub: Int
    public let distance, deficit, timeouts: Int

    /// A trailing coach kicks deep only while a stop still leaves time for the scores he needs. A stop costs
    /// about 39 seconds a down he cannot answer with a timeout. A hurry-up scoring drive takes a minute or more,
    /// a second score also needs the ball back again, and a third needs nearly everything to go right. NFL
    /// 2022-24: one score down, clubs declare 24% of kickoffs with 2-3 minutes left and 85% with 1-2; two scores
    /// down, 22% with 5-8 minutes and 81% with 3-5 (#584). With no time for the scores, he kicks deep and lets it end.
    static func shouldDeclare(quarter: Int, seconds: Int, deficit: Int, timeouts: Int, aggression: Double) -> Bool {
        guard quarter == 4 && seconds > 0 && deficit > 0 else { return false }
        let possessions = min(4, (deficit + 7) / 8)
        guard seconds >= (possessions - 1) * 30 else { return false }
        let timeForAStop = (3 - timeouts) * 39 + 18
        let laterScores = possessions == 1 ? 0 : 190 + (possessions - 2) * 110
        // A field goal drive needs about half the field and half the time of a touchdown drive.
        let drive = deficit <= 3 ? 25 : 50
        let timeToScore = drive + Int(45 * aggression) + laterScores
        return seconds <= timeForAStop + timeToScore
    }

    /// Chance of winning a live, contestable bounce after the ball travels ten yards.
    static func recoveryChance(kicker: Athlete, chaser: Athlete, receiver: Athlete) -> Double {
        let delivery = 0.74 * kicker.skills.technique + 0.26 * kicker.skills.awareness
        let pursuit = 0.45 * chaser.skills.speed + 0.35 * chaser.skills.hands + 0.20 * chaser.skills.awareness
        let security = 0.72 * receiver.skills.hands + 0.28 * receiver.skills.awareness
        return min(0.24, max(0.025, 0.10 + (delivery - 65) * 0.0014 + (pursuit - security) * 0.0023))
    }
}

extension AvailableRoster {
    /// Only a declared kick calls for a hands team. A starting receiver can come off the
    /// bench to secure the ball even when he ordinarily plays no kickoff coverage.
    var handsTeam: [Athlete] {
        func security(_ p: Athlete) -> Double { 0.72 * p.skills.hands + 0.28 * p.skills.awareness }
        let skillPlayers = healthy.filter { ![.qb,.k,.p].contains($0.position) }
        let ranked = skillPlayers.sorted {
            let a = security($0), b = security($1)
            return a == b ? $0.id < $1.id : a > b
        }
        return Array((ranked + healthy.filter { [.qb,.k,.p].contains($0.position) }).prefix(11))
    }
}
