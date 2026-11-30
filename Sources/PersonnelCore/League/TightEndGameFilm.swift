import Foundation

/// On-field team dropbacks include snaps spent in protection.
struct TightEndReceivingUse: Codable, Equatable {
    var targets = 0, dropbacks = 0
}

struct TightEndGameFilm: Codable, Equatable {
    let year, week: Int
    let playCaller: Int?
    let players: [Int: TightEndReceivingUse]

    func age(in season: Int, week currentWeek: Int) -> Int {
        (season - year) * 22 + currentWeek - week
    }
}

extension Career {
    mutating func recordTightEndFilm(_ game: GameRecord) {
        let home = game.homeID, away = game.awayID
        let ends = Set((clubs[home].depth(at: .te) + clubs[away].depth(at: .te)).map(\.id))
        var byClub = [Int: [Int: TightEndReceivingUse]]()
        for play in game.events where play.spike != true && play.pass != nil && play.offensiveUnit.count == 11 {
            for id in play.offensiveUnit where ends.contains(id) {
                byClub[play.offenseID, default: [:]][id, default: TightEndReceivingUse()].dropbacks += 1
                if play.targetID == id {
                    byClub[play.offenseID]?[id]?.targets += 1
                }
            }
        }
        if tightEndFilmByClub == nil { tightEndFilmByClub = [:] }
        for club in [home, away] {
            var recent = tightEndFilmByClub?[club] ?? []
            recent.removeAll { !(1..<8).contains($0.age(in: year, week: week)) }
            let caller = staffOffice?.offensiveCaller(at: club)?.id
            recent.append(TightEndGameFilm(year: year, week: week, playCaller: caller, players: byClub[club] ?? [:]))
            tightEndFilmByClub?[club] = recent
        }
    }

    func scoutedTightEndRates(for club: Int) -> [Int: Double]? {
        guard let tape = tightEndFilmByClub?[club] else { return nil }
        let caller = staffOffice?.offensiveCaller(at: club)?.id
        var opportunities = [Int: Double](), targets = [Int: Double]()
        for game in tape where (1...8).contains(game.age(in: year, week: week)) {
            // A new season and a different play caller each reduce the weight of the old assignments.
            let weight = (game.year == year ? 1.0 : 0.5) * (game.playCaller == caller ? 1.0 : 0.5)
            for (id, work) in game.players {
                opportunities[id, default: 0] += weight * Double(work.dropbacks)
                targets[id, default: 0] += weight * Double(work.targets)
            }
        }
        var rates = [Int: Double]()
        for (id, count) in opportunities where count >= 40 {
            // Shrink the estimate so a handful of targets cannot change the entire plan.
            rates[id] = (targets[id, default: 0] + 24 * 0.12) / (count + 24)
        }
        return rates.isEmpty ? nil : rates
    }
}
