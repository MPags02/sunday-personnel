import Foundation

struct BackfieldClubGame {
    var carries = 0, yards = 0, fumbles = 0, longRuns = 0
    var charted = 0, escapes = 0, heldYardsAfterContact = 0, escapedYardsAfterContact = 0

    mutating func add(_ play: PlayEvent) {
        carries += 1
        yards += play.yards
        if play.kind == .fumble || play.contactFumble != nil { fumbles += 1 }
        if play.yards >= 20 { longRuns += 1 }
        if let contact = play.runRead?.firstContact, let before = contact.yardsFromLine {
            charted += 1
            if contact.escaped {
                escapes += 1
                escapedYardsAfterContact += play.yards - before
            } else {
                heldYardsAfterContact += play.yards - before
            }
        }
    }
}

struct BackfieldSummary: Encodable {
    let clubGames, carries, yards, fumbles, longRuns, charted, escapes: Int
    let heldYardsAfterContact, escapedYardsAfterContact: Int
    let rawSpread, uncorrectedSpread, samplingVariance, bottomQuartileYPC, pointsPerClubGame: Double
}

struct BackfieldSeason {
    private var clubGames: [Int: [BackfieldClubGame]] = [:]
    private var points = 0

    mutating func record(home: Int, homeCarries: BackfieldClubGame, away: Int, awayCarries: BackfieldClubGame, points: Int) {
        clubGames[home, default: []].append(homeCarries)
        clubGames[away, default: []].append(awayCarries)
        self.points += points
    }

    func summarize() -> BackfieldSummary {
        let clubs = clubGames.keys.sorted().map { clubGames[$0]! }
        precondition(clubs.count == 32 && clubs.allSatisfy { $0.count == 17 })
        let games = clubs.flatMap { $0 }
        func total(_ field: KeyPath<BackfieldClubGame, Int>) -> Int {
            games.reduce(0) { $0 + $1[keyPath: field] }
        }

        var averages: [Double] = []
        var noise = 0.0
        for schedule in clubs {
            let carries = Double(schedule.reduce(0) { $0 + $1.carries })
            precondition(carries > 0)
            let average = Double(schedule.reduce(0) { $0 + $1.yards }) / carries
            averages.append(average)
            let residuals = schedule.reduce(0.0) { total, game in
                let residual = Double(game.yards) - average * Double(game.carries)
                return total + residual * residual
            }
            noise += (17.0 / 16.0) * residuals / (carries * carries)
        }
        let average = averages.reduce(0, +) / 32
        let variance = averages.reduce(0) { $0 + ($1 - average) * ($1 - average) } / 31
        return BackfieldSummary(clubGames: games.count, carries: total(\.carries), yards: total(\.yards),
                                fumbles: total(\.fumbles), longRuns: total(\.longRuns), charted: total(\.charted),
                                escapes: total(\.escapes), heldYardsAfterContact: total(\.heldYardsAfterContact),
                                escapedYardsAfterContact: total(\.escapedYardsAfterContact),
                                rawSpread: sqrt(max(0, variance - noise / 32)), uncorrectedSpread: sqrt(variance),
                                samplingVariance: noise / 32, bottomQuartileYPC: averages.sorted().prefix(8).reduce(0, +) / 8,
                                pointsPerClubGame: Double(points) / Double(games.count))
    }
}
