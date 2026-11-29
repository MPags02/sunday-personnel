import Foundation

public enum LeaderStat: String, CaseIterable {
    case passing, rushing, receiving, touchdowns, sacksAllowed, sacks, pressures, takeaways
    case defensiveInterceptions, passesDefended, fieldGoals, puntsInside20, kickReturnYards, puntReturnYards

    public var label: String {
        switch self {
        case .passing: return "Passing yards"
        case .rushing: return "Rushing yards"
        case .receiving: return "Receiving yards"
        case .touchdowns: return "Scrimmage TD"
        case .sacksAllowed: return "Most sacks allowed (charted)"
        case .sacks: return "Defensive sacks"
        case .pressures: return "Pressures"
        case .takeaways: return "Takeaways"
        case .defensiveInterceptions: return "Defensive interceptions"
        case .passesDefended: return "Passes defended (charted)"
        case .fieldGoals: return "Field goals made"
        case .puntsInside20: return "Punts inside the 20"
        case .kickReturnYards: return "Kickoff return yards"
        case .puntReturnYards: return "Punt return yards"
        }
    }

    func count(_ line: PlayerLine) -> Int {
        switch self {
        case .passing: return line.passYards
        case .rushing: return line.rushYards
        case .receiving: return line.receivingYards
        case .touchdowns: return line.rushTD + line.receivingTD
        case .sacksAllowed: return line.sacksAllowed ?? 0
        case .sacks: return line.defensiveSacks
        case .pressures: return line.pressures
        case .takeaways: return line.takeaways
        case .defensiveInterceptions: return line.interceptionsMade ?? 0
        case .passesDefended: return (line.passBreakups ?? 0) + (line.interceptionsMade ?? 0)
        case .fieldGoals: return line.fieldGoals
        case .puntsInside20: return line.punting?.insideTwenty ?? 0
        case .kickReturnYards: return line.returnBreakdown?.kickoffs.yards ?? 0
        case .puntReturnYards: return line.returnBreakdown?.punts.yards ?? 0
        }
    }
}

public struct LeaderContribution {
    public let year: Int
    public let club: Int?
    public let total: Int
}

public struct LeagueLeader: Identifiable {
    public let id, rank, total: Int
    public let name: String
    public let athlete: Athlete?
    public let contributions: [LeaderContribution]
}

public extension Career {
    /// A nil season spans every regular season in this universe.
    func leagueLeaders(in season: Int?, for stat: LeaderStat) -> [LeagueLeader] {
        let archive = playerHistory ?? [:]
        var totals: [Int: Int] = [:]
        for (id, rows) in archive {
            for row in rows where season == nil || row.year == season {
                totals[id, default: 0] += stat.count(row.line)
            }
        }
        if season == nil || season == year {
            for (id, line) in statistics where archive[id]?.last?.year != year {
                totals[id, default: 0] += stat.count(line)
            }
        }
        let ordered = totals.filter { $0.value > 0 }.sorted {
            $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
        }.prefix(50)
        let people = currentPersonnel()
        var leaders: [LeagueLeader] = []
        for (id, total) in ordered {
            let seasons = archive[id] ?? []
            let player = people[id]?.player ?? retirees?.last(where: { $0.id == id })?.athlete
            var contributions: [LeaderContribution] = []

            func appendSeason(_ seasonYear: Int, total: Int, club: Int?, splits: [Int: PlayerLine]?) {
                var remainder = total
                if let splits {
                    for team in splits.keys.sorted() {
                        guard let line = splits[team] else { continue }
                        let value = stat.count(line)
                        if value != 0 {
                            contributions.append(LeaderContribution(year: seasonYear, club: team, total: value))
                        }
                        remainder -= value
                    }
                }
                if remainder != 0 {
                    contributions.append(LeaderContribution(year: seasonYear, club: splits == nil ? club : nil, total: remainder))
                }
            }

            if season == nil || season == year, seasons.last?.year != year, let line = statistics[id] {
                let splits = teamStatistics?.compactMapValues { $0[id] }
                appendSeason(year, total: stat.count(line), club: nil, splits: splits)
            }
            for row in seasons.reversed() where season == nil || season == row.year {
                appendSeason(row.year, total: stat.count(row.line), club: row.club, splits: row.splits)
            }
            let rank = leaders.last.flatMap { $0.total == total ? $0.rank : nil } ?? (leaders.count + 1)
            leaders.append(LeagueLeader(id: id, rank: rank, total: total,
                                        name: player?.name ?? seasons.last?.name ?? "Former player",
                                        athlete: player, contributions: contributions))
        }
        return leaders
    }
}
