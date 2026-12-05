import Foundation

public struct LeagueHeadline: Identifiable, Equatable {
    public enum Kind: String, Codable {
        case holdout = "Holdout", retirement = "Retirement", milestone = "Milestone"
        case record = "League record", contract = "Contract", honors = "Honors"
        case coachingChange = "Coaching change"
    }

    public let id: String
    public let kind: Kind
    public let summary: String
    public let year: Int
    public let phase: LeaguePhase
    public let week: Int
    public let playerID, clubID: Int?

    public var period: String {
        phase == .season && week > 0 ? "\(year) · \(Career.weekName(week))" : "\(year) · \(phase.rawValue)"
    }

    fileprivate var dateOrder: Int {
        switch phase {
        case .retention: return 0
        case .freeAgency: return 1
        case .draft: return 2
        case .camp: return 3
        case .season: return 4 + week
        case .review: return 28
        }
    }
}

extension LeagueMarket {
    func contractHeadline(for deal: Deal) -> LeagueHeadline.Kind? {
        // Keep the wire focused on deals with a large annual cap impact or guarantee.
        deal.originalAnnual >= cap / 12 || deal.guaranteed >= cap / 5 ? .contract : nil
    }
}

public extension Career {
    var leagueFeed: [LeagueHeadline] {
        let fromYear = year - 1
        var headlines: [LeagueHeadline] = []
        for (season, transactions) in market?.transactionSeasons ?? [:] where season >= fromYear {
            for (index, entry) in transactions.enumerated() {
                guard let kind = entry.headline else { continue }
                headlines.append(LeagueHeadline(id: "wire-\(season)-\(index)", kind: kind, summary: wireLine(entry),
                                                year: season, phase: entry.phase, week: entry.week,
                                                playerID: entry.playerIDs?.first, clubID: entry.clubIDs?.first))
            }
        }

        for dismissal in staffOffice?.inSeasonDismissals ?? []
            where (fromYear...year).contains(dismissal.year) && clubs.indices.contains(dismissal.club) {
            let club = clubs[dismissal.club].name
            let summary = "The \(club) dismissed head coach \(dismissal.formerName) after a \(dismissal.record) start. "
                + "\(dismissal.interimName) took over as interim head coach."
            headlines.append(LeagueHeadline(id: "coaching-change-\(dismissal.year)-\(dismissal.club)",
                kind: .coachingChange, summary: summary, year: dismissal.year, phase: .season, week: dismissal.week,
                playerID: nil, clubID: dismissal.club))
        }

        let archive = playerHistory ?? [:]
        let closed = Set(history.map(\.year))
        var decorated = Set((honors ?? []).flatMap(\.recipients).map(\.player))
        for roll in honorRolls ?? [] { decorated.formUnion(roll.firstTeam.map(\.player)) }
        for season in closed where season >= fromYear {
            if let roll = honorRoll(year: season), !roll.firstTeam.isEmpty {
                decorated.formUnion(roll.firstTeam.map(\.player))
                headlines.append(LeagueHeadline(id: "honors-\(season)", kind: .honors,
                    summary: "The \(season) All-Pro and Pro Bowl teams were named.",
                    year: season, phase: .review, week: 0, playerID: nil, clubID: nil))
            }
        }
        for player in retirees ?? [] where player.year + 1 >= fromYear {
            let seasons = archive[player.id]?.filter { $0.line.snaps > 0 }.count ?? 0
            guard seasons >= 8 || decorated.contains(player.id) else { continue }
            let name = player.athlete.name
            let summary = seasons > 0 ? "\(name) retired after \(seasons) recorded \(seasons == 1 ? "season" : "seasons")." : "\(name) retired."
            headlines.append(LeagueHeadline(id: "retired-\(player.id)", kind: .retirement,
                summary: summary,
                year: player.year + 1, phase: .retention, week: 0, playerID: player.id, clubID: player.clubID))
        }

        headlines += productionHeadlines(archive: archive, closed: closed, fromYear: fromYear)
        return Array(headlines.sorted {
            if $0.year != $1.year { return $0.year > $1.year }
            if $0.dateOrder != $1.dateOrder { return $0.dateOrder > $1.dateOrder }
            return $0.id.compare($1.id, options: .numeric) == .orderedDescending
        }.prefix(30))
    }

    private func productionHeadlines(archive: [Int: [PlayerSeason]], closed: Set<Int>, fromYear: Int) -> [LeagueHeadline] {
        let categories: [(RecordCategory, Double)] = [(.passYards, 25_000), (.rushYards, 5_000),
            (.receivingYards, 5_000), (.sacks, 50), (.interceptions, 25)]
        let chronologies = archive.mapValues { $0.sorted { $0.year < $1.year } }
        var headlines: [LeagueHeadline] = []
        for (category, milestone) in categories {
            var best: [Int: (player: Int, season: PlayerSeason, value: Double)] = [:]
            for (player, history) in chronologies {
                var careerTotal = 0.0
                for season in history where closed.contains(season.year) {
                    let value = category.value(season.line)
                    if value > 0, let first = best[season.year] {
                        if value > first.value || (value == first.value && player < first.player) {
                            best[season.year] = (player, season, value)
                        }
                    } else if value > 0 {
                        best[season.year] = (player, season, value)
                    }
                    let crossed = careerTotal < milestone && careerTotal + value >= milestone
                    careerTotal += value
                    if crossed, season.year >= fromYear, let name = season.name {
                        headlines.append(LeagueHeadline(id: "milestone-\(category.rawValue)-\(player)", kind: .milestone,
                            summary: "\(name) reached \(Int(milestone).formatted()) career \(category.rawValue.lowercased()).",
                            year: season.year, phase: .review, week: 0, playerID: player, clubID: season.club))
                    }
                }
            }
            var previousRecord: Double?
            for season in best.keys.sorted() {
                guard let pick = best[season], pick.value > (previousRecord ?? 0) else { continue }
                if previousRecord != nil, season >= fromYear, let name = pick.season.name {
                    headlines.append(LeagueHeadline(id: "record-\(category.rawValue)-\(season)", kind: .record,
                        summary: "\(name) set the season record for \(category.rawValue.lowercased()) with \(category.format(pick.value)).",
                        year: season, phase: .review, week: 0, playerID: pick.player, clubID: pick.season.club))
                }
                previousRecord = pick.value
            }
        }
        return headlines
    }
}
