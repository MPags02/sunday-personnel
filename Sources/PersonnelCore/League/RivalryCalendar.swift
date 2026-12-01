import Foundation

/// Place the two legs of a division rivalry around each club's existing bye.
private struct CalendarDates {
    let games: [Fixture]
    let bye: [Int]
    // A fixture ID is shared by the two clubs appearing on that date.
    var slots = Array(repeating: -1, count: 18 * 32)

    init(_ fixtures: [Fixture]) {
        games = fixtures.sorted { $0.id < $1.id }
        var bye = Array(repeating: 0, count: 32)
        for game in games {
            let start = (game.week - 1) * 32
            slots[start + game.home] = game.id
            slots[start + game.away] = game.id
        }
        for date in 0..<18 {
            for team in 0..<32 where slots[date * 32 + team] == -1 { bye[team] = date }
        }
        self.bye = bye
    }

    // The six initial division rounds each have a game for all four members.
    // Each division can independently close with either leg against any rival.
    mutating func pickFinales(random: inout RandomSource) {
        let dates = [0, 1, 2, 15, 16, 17]
        for division in 0..<8 {
            let date = dates[random.integer(0...5)]
            if date == 17 { continue }
            for club in division * 4..<(division + 1) * 4 {
                slots.swapAt(date * 32 + club, 17 * 32 + club)
            }
        }
    }

    // Swap a closed alternating cycle of games. A path ending at a bye cannot
    // move without changing rest dates; leave those fixtures in place.
    func cycle(from first: Int, to second: Int, club: Int) -> [Int] {
        var teams = [Int]()
        var team = club
        repeat {
            let firstGame = slots[first * 32 + team]
            guard firstGame >= 0 else { return [] }
            let opener = games[firstGame]
            teams.append(team)
            let opponent = opener.home == team ? opener.away : opener.home
            teams.append(opponent)
            let secondGame = slots[second * 32 + opponent]
            guard secondGame >= 0 else { return [] }
            let closer = games[secondGame]
            team = closer.home == opponent ? closer.away : closer.home
        } while team != club
        return teams
    }

    mutating func exchange(_ teams: [Int], first: Int, second: Int) {
        for club in teams { slots.swapAt(first * 32 + club, second * 32 + club) }
    }

    func cost(shortSeriesBudget: Int) -> Int {
        var penalty = 0
        var shortSeries = 0
        var divisionalGames = Array(repeating: 0, count: 18)
        for club in 0..<32 {
            var stand = 0, restDisadvantages = 0
            var previousOpponent = -1, previousDate = -1
            for date in 0..<18 {
                let id = slots[date * 32 + club]
                if id < 0 { continue }
                let game = games[id]
                let home = game.home == club
                let opponent = home ? game.away : game.home
                stand = home ? max(0, stand) + 1 : min(0, stand) - 1
                if abs(stand) == 3 { penalty += 1 }
                if abs(stand) == 4 { penalty += 5 }
                if abs(stand) >= 5 { penalty += 100 }
                if bye[opponent] + 1 == date && bye[club] + 1 != date { restDisadvantages += 1 }
                if home && club / 4 == opponent / 4 {
                    divisionalGames[date] += 1
                }
                if opponent == previousOpponent { penalty += date == previousDate + 1 ? 45 : 4 }
                if club < opponent && club / 4 == opponent / 4 && date >= 2 {
                    for offset in 2...min(3, date) {
                        let earlier = slots[(date - offset) * 32 + club]
                        if earlier >= 0 && games[earlier].includes(opponent) { shortSeries += 1 }
                    }
                }
                previousOpponent = opponent
                previousDate = date
            }
            if restDisadvantages > 3 { penalty += 35 * (restDisadvantages - 3) }
        }
        for count in divisionalGames.prefix(17) {
            if count == 0 { penalty += 20 }
            if count > 8 { penalty += (count - 8) * (count - 8) * 5 }
        }
        penalty += max(0, shortSeries - shortSeriesBudget) * 6
        return penalty
    }

    var fixtures: [Fixture] {
        var dated = [Fixture]()
        for date in 0..<18 {
            var week = [Fixture]()
            for club in 0..<32 {
                let id = slots[date * 32 + club]
                guard id >= 0, games[id].home == club else { continue }
                let game = games[id]
                week.append(Fixture(id: id, week: date + 1, home: club, away: game.away))
            }
            dated += week.sorted { $0.id < $1.id }
        }
        return dated
    }
}

enum RivalryCalendar {
    static func arrange(_ fixtures: [Fixture], year: Int, divisionFinish: [Int]) -> [Fixture] {
        let seed = divisionFinish.reduce(UInt64(year) ^ 0x716f6f7462616c6c) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        var random = RandomSource(seed: seed)
        var calendar = CalendarDates(fixtures)
        calendar.pickFinales(random: &random)
        // Leave room for a handful of quick return legs each season. The published
        // 2021–26 slates had four to eight pairs meet again within three weeks.
        let shortSeriesBudget = random.integer(4...9)
        var cost = calendar.cost(shortSeriesBudget: shortSeriesBudget)
        for _ in 0..<3600 {
            let first = random.integer(0...16)
            let second = (first + random.integer(1...16)) % 17
            let teams = calendar.cycle(from: first, to: second, club: random.integer(0...31))
            guard !teams.isEmpty else { continue }
            calendar.exchange(teams, first: first, second: second)
            let candidate = calendar.cost(shortSeriesBudget: shortSeriesBudget)
            if candidate <= cost {
                cost = candidate
            } else {
                calendar.exchange(teams, first: first, second: second)
            }
        }
        return calendar.fixtures
    }
}
