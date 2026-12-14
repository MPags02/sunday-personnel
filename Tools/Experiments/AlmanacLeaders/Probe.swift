import Foundation

enum AlmanacLeaderProbe {
    private static var scans: Int?

    static func scanStarted() {
        if let count = scans { scans = count + 1 }
    }

    private struct Sample: Encodable {
        let age, season, club, pair, leaders: Int
        let originalScans, sharedScans: Int
        let originalSeconds, sharedSeconds: Double
    }

    static func run(_ career: Career, age: Int) throws {
        precondition(career.history.count == age)
        let latest = career.history.last!.year
        let oldest = career.history.first!.year
        let club = career.userClub!
        var current = career
        try current.advanceWeek()
        precondition(current.week == 2)
        var samples: [Sample] = []
        for (game, seasons) in [(career, Array(Set([oldest, latest])).sorted()), (current, [current.year])] {
            for season in seasons {
                for other in game.clubs.indices {
                    let old = game.originalClubStatLeaders(club: other, year: season, checkingCancellation: {})
                    let shared = game.clubStatLeaders(club: other, year: season)
                    precondition(equal(old, shared), "Recap differs for club \(other), year \(season)")
                }
                for pair in 0..<16 {
                    let old: ([ClubStatLeader], Double, Int)
                    let shared: ([ClubStatLeader], Double, Int)
                    if pair.isMultiple(of: 2) {
                        old = trial(game, baseline: true, club: club, season: season)
                        shared = trial(game, baseline: false, club: club, season: season)
                    } else {
                        shared = trial(game, baseline: false, club: club, season: season)
                        old = trial(game, baseline: true, club: club, season: season)
                    }
                    precondition(equal(old.0, shared.0) && !old.0.isEmpty && old.2 == 4 && shared.2 == 1)
                    samples.append(Sample(age: age, season: season, club: club, pair: pair, leaders: shared.0.count,
                                          originalScans: old.2, sharedScans: shared.2,
                                          originalSeconds: old.1, sharedSeconds: shared.1))
                }
            }
        }
        let baseline = career.originalClubStatLeaders(club: club, year: latest, checkingCancellation: {})
        enum Cancelled: Error { case requested }
        var checks = 0
        do {
            _ = try career.clubStatLeaders(club: club, year: latest) {
                checks += 1
                if checks == 20 { throw Cancelled.requested }
            }
            preconditionFailure("An interrupted archive scan finished")
        } catch Cancelled.requested {
            precondition(checks == 20)
        }
        precondition(equal(baseline, career.clubStatLeaders(club: club, year: latest)))
        try output(samples)
    }

    private static func trial(_ career: Career, baseline: Bool, club: Int, season: Int) -> ([ClubStatLeader], Double, Int) {
        scans = 0
        defer { scans = nil }
        let (leaders, seconds) = timed {
            autoreleasepool {
                baseline ? career.originalClubStatLeaders(club: club, year: season, checkingCancellation: {})
                         : career.clubStatLeaders(club: club, year: season)
            }
        }
        return (leaders, seconds, scans!)
    }

    private static func equal(_ old: [ClubStatLeader], _ new: [ClubStatLeader]) -> Bool {
        guard old.count == new.count else { return false }
        return zip(old, new).allSatisfy { before, after in
            let a = before.row, b = after.row
            return before.column == after.column && before.title == after.title && before.rank == after.rank
                && a.id == b.id && a.name == b.name && a.position == b.position && a.clubs == b.clubs
                && a.line == b.line && a.athlete == b.athlete
        }
    }
}
