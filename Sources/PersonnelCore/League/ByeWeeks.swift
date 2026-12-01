import Foundation

enum ByeWeeks {
    private static let openWeek = 9

    static func spread(in fixtures: [Fixture], year: Int) -> [Fixture] {
        var random = RandomSource(seed: UInt64(year))
        let firstWeek = random.integer(1...3) == 1 ? 6 : 5
        var byeWeeks = Array(firstWeek...14)
        if firstWeek == 5 || random.integer(0...1) == 1 {
            let holiday = thanksgivingWeek(year)
            byeWeeks.removeAll { $0 == holiday }
        }
        if firstWeek == 5 && random.integer(1...3) == 1 { byeWeeks.removeAll { $0 == 8 } }

        // Each eligible week starts with two resting teams. Distribute the remaining
        // pairs among them, with at most six clubs resting in any week.
        var pairs = Dictionary(uniqueKeysWithValues: byeWeeks.map { ($0, 1) })
        for _ in byeWeeks.count..<16 {
            let available = byeWeeks.filter { pairs[$0, default: 0] < 3 }
            pairs[available[random.integer(0...(available.count - 1))], default: 0] += 1
        }

        var dates = fixtures.map(\.week)
        let order = byeWeeks.filter { $0 != openWeek }.map { (week: $0, key: random.next()) }.sorted { $0.key < $1.key }
        for (week, _) in order {
            let paths = exchangePaths(in: fixtures, dates: dates, week: week)
            // Prefer a direct move. When the teams already playing in Week 9 make that
            // impossible, trade an alternating chain of games between the two dates.
            let ranked = paths.map { (games: $0, tie: random.next()) }.sorted {
                ($0.games.count, $0.tie) < ($1.games.count, $1.tie)
            }
            for path in ranked.prefix(pairs[week, default: 0]) {
                for id in path.games { dates[id] = dates[id] == openWeek ? week : openWeek }
            }
        }
        return fixtures.map { Fixture(id: $0.id, week: dates[$0.id], home: $0.home, away: $0.away) }
            .sorted { ($0.week, $0.id) < ($1.week, $1.id) }
    }

    // This week still contains all 16 games. Starting with any club idle in Week 9,
    // alternate the games on the two dates until another idle club is reached.
    // Swapping that entire path gives just its two ends a bye in the requested week.
    private static func exchangePaths(in fixtures: [Fixture], dates: [Int], week: Int) -> [[Int]] {
        var atWeek = [Int: (game: Int, rival: Int)]()
        var atOpenWeek = [Int: (game: Int, rival: Int)]()
        for game in fixtures where dates[game.id] == week || dates[game.id] == openWeek {
            if dates[game.id] == week {
                atWeek[game.home] = (game.id, game.away)
                atWeek[game.away] = (game.id, game.home)
            } else {
                atOpenWeek[game.home] = (game.id, game.away)
                atOpenWeek[game.away] = (game.id, game.home)
            }
        }
        var paths = [[Int]]()
        var visited = Set<Int>()
        for start in 0..<32 where atOpenWeek[start] == nil && !visited.contains(start) {
            var path = [Int]()
            var team = start
            while let (game, rival) = atWeek[team] {
                path.append(game)
                guard let (nextGame, nextTeam) = atOpenWeek[rival] else {
                    visited.insert(rival)
                    break
                }
                path.append(nextGame)
                team = nextTeam
            }
            paths.append(path)
        }
        return paths
    }

    private static func thanksgivingWeek(_ year: Int) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        // Use the modern equivalent year within the Gregorian 400-year cycle.
        let calendarYear = 2000 + year % 400
        let laborDay = calendar.date(from: DateComponents(year: calendarYear, month: 9, weekday: 2, weekdayOrdinal: 1))!
        let thanksgiving = calendar.date(from: DateComponents(year: calendarYear, month: 11, weekday: 5, weekdayOrdinal: 4))!
        let days = calendar.dateComponents([.day], from: laborDay, to: thanksgiving).day!
        return 1 + (days - 3) / 7 // Opening Thursday follows Labor Day.
    }
}
