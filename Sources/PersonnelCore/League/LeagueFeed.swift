import Foundation

public struct LeagueHeadline: Identifiable, Equatable {
    public enum Kind: String, Codable {
        case holdout = "Holdout", retirement = "Retirement", milestone = "Milestone"
        case record = "League record", contract = "Contract", honors = "Honors"
    }

    public let id: String
    public let kind: Kind
    public let summary: String
    public let year: Int
    public let phase: LeaguePhase
    public let week: Int
    public let playerID, clubID: Int?

    public var period: String { period(regularSeasonWeeks: LeagueRules.standardSeasonWeeks) }

    public func period(regularSeasonWeeks: Int) -> String {
        phase == .season && week > 0
            ? "\(year) · \(Career.weekName(week, regularSeasonWeeks: regularSeasonWeeks))"
            : "\(year) · \(phase.rawValue)"
    }

    fileprivate var dateOrder: Int {
        switch phase {
        case .retention: return 0
        case .freeAgency: return 1
        case .draft: return 2
        case .camp: return 3
        case .season: return 4 + week
        case .review: return Int.max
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
    var leagueFeed: [LeagueHeadline] { leagueFeed(checkingCancellation: {}) }

    func leagueFeed(checkingCancellation: () throws -> Void) rethrows -> [LeagueHeadline] {
        try checkingCancellation()
        let fromYear = year - 1
        var headlines: [LeagueHeadline] = []
        for season in market?.transactionYears ?? [] where season >= fromYear {
            try checkingCancellation()
            for (index, entry) in (market?.transactions(in: season) ?? []).enumerated() {
                try checkingCancellation()
                guard let kind = entry.headline else { continue }
                headlines.append(LeagueHeadline(id: "wire-\(season)-\(index)", kind: kind, summary: wireLine(entry),
                                                year: season, phase: entry.phase, week: entry.week,
                                                playerID: entry.playerIDs?.first, clubID: entry.clubIDs?.first))
            }
        }

        let closed = Set(history.map(\.year))
        var decorated = Set((honors ?? []).flatMap(\.recipients).map(\.player))
        for roll in honorRolls ?? [] { decorated.formUnion(roll.firstTeam.map(\.player)) }
        for season in closed where season >= fromYear {
            try checkingCancellation()
            if let roll = honorRoll(year: season), !roll.firstTeam.isEmpty {
                decorated.formUnion(roll.firstTeam.map(\.player))
                headlines.append(LeagueHeadline(id: "honors-\(season)", kind: .honors,
                    summary: "The \(season) All-Pro and Pro Bowl teams were named.",
                    year: season, phase: .review, week: 0, playerID: nil, clubID: nil))
            }
        }
        for player in retirees ?? [] where player.year + 1 >= fromYear {
            try checkingCancellation()
            let seasons = priorSeasons(player.id).filter { $0.line.snaps > 0 }.count
            guard seasons >= 8 || decorated.contains(player.id) else { continue }
            let name = player.athlete.name
            let summary = seasons > 0 ? "\(name) retired after \(seasons) recorded \(seasons == 1 ? "season" : "seasons")." : "\(name) retired."
            headlines.append(LeagueHeadline(id: "retired-\(player.id)", kind: .retirement,
                summary: summary,
                year: player.year + 1, phase: .retention, week: 0, playerID: player.id, clubID: player.clubID))
        }

        let production = try productionHeadlines(closed: closed, fromYear: fromYear, checkingCancellation: checkingCancellation)
        headlines.append(contentsOf: production)
        try checkingCancellation()
        return Array(headlines.sorted {
            if $0.year != $1.year { return $0.year > $1.year }
            if $0.dateOrder != $1.dateOrder { return $0.dateOrder > $1.dateOrder }
            return $0.id.compare($1.id, options: .numeric) == .orderedDescending
        }.prefix(30))
    }

    private func productionHeadlines(closed: Set<Int>, fromYear: Int,
                                     checkingCancellation: () throws -> Void) rethrows -> [LeagueHeadline] {
        guard closed.contains(where: { $0 >= fromYear }) else { return [] }
        let categories: [(RecordCategory, Double)] = [(.passYards, 25_000), (.rushYards, 5_000),
            (.receivingYards, 5_000), (.sacks, 50), (.interceptions, 25)]
        typealias Leader = (player: Int, name: String?, club: Int, value: Double)
        var leaders = Array(repeating: [Int: Leader](), count: categories.count)
        var headlines: [LeagueHeadline] = []
        try historyArchive.visit(in: nil, while: {
            try checkingCancellation()
            return true
        }) { player, history in
            var careerTotals = Array(repeating: 0.0, count: categories.count)
            for season in history.sorted(by: { $0.year < $1.year }) where closed.contains(season.year) {
                for index in categories.indices {
                    let (category, milestone) = categories[index]
                    let value = category.value(season.line)
                    if value > 0 {
                        let leads = leaders[index][season.year].map {
                            value > $0.value || (value == $0.value && player < $0.player)
                        } ?? true
                        if leads {
                            leaders[index][season.year] = (player, season.name, season.club, value)
                        }
                    }
                    let crossed = careerTotals[index] < milestone && careerTotals[index] + value >= milestone
                    careerTotals[index] += value
                    if crossed, season.year >= fromYear, let name = season.name {
                        headlines.append(LeagueHeadline(id: "milestone-\(category.rawValue)-\(player)", kind: .milestone,
                            summary: "\(name) reached \(Int(milestone).formatted()) career \(category.rawValue.lowercased()).",
                            year: season.year, phase: .review, week: 0, playerID: player, clubID: season.club))
                    }
                }
            }
        }
        for index in categories.indices {
            try checkingCancellation()
            let category = categories[index].0
            let best = leaders[index]
            var previousRecord: Double?
            for season in best.keys.sorted() {
                guard let pick = best[season], pick.value > (previousRecord ?? 0) else { continue }
                if previousRecord != nil, season >= fromYear, let name = pick.name {
                    headlines.append(LeagueHeadline(id: "record-\(category.rawValue)-\(season)", kind: .record,
                        summary: "\(name) set the season record for \(category.rawValue.lowercased()) with \(category.format(pick.value)).",
                        year: season, phase: .review, week: 0, playerID: pick.player, clubID: pick.club))
                }
                previousRecord = pick.value
            }
        }
        return headlines
    }
}
