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
    /// The number the headline is about and what it counts, for a table row: "$24.50M" and "4 yr · $58.00M gtd",
    /// or "5,212" and "Season passing yards". Nil when the headline has no single figure.
    public var figure: String? = nil
    public var caption: String? = nil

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


/// The identity and figures used by the News retirement, record and milestone headlines.
private struct LeagueFeedSeason: Decodable {
    private enum CodingKeys: String, CodingKey { case year, club, name, line }
    private enum LineKeys: String, CodingKey {
        case snaps, passYards, rushYards, receivingYards, defensiveSacks, interceptionsMade
    }

    let season: PlayerSeason

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let figures = try values.nestedContainer(keyedBy: LineKeys.self, forKey: .line)
        var line = PlayerLine()
        line.snaps = try figures.decode(Int.self, forKey: .snaps)
        line.passYards = try figures.decode(Int.self, forKey: .passYards)
        line.rushYards = try figures.decode(Int.self, forKey: .rushYards)
        line.receivingYards = try figures.decode(Int.self, forKey: .receivingYards)
        line.defensiveSacks = try figures.decode(Double.self, forKey: .defensiveSacks)
        line.interceptionsMade = try figures.decodeIfPresent(Int.self, forKey: .interceptionsMade)
        season = try PlayerSeason(year: values.decode(Int.self, forKey: .year),
                                  club: values.decode(Int.self, forKey: .club), line: line,
                                  name: values.decodeIfPresent(String.self, forKey: .name))
    }

    static func read(_ file: FiledPlayerSeasons) -> [PlayerSeason]? {
        file.read([Self].self)?.map(\.season) ?? file.read()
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
        let names = clubs.map(\.name)
        for season in market?.transactionYears ?? [] where season >= fromYear {
            try checkingCancellation()
            for (index, entry) in (market?.transactions(in: season) ?? []).enumerated() {
                try checkingCancellation()
                guard let kind = entry.headline else { continue }
                var headline = LeagueHeadline(id: "wire-\(season)-\(index)", kind: kind, summary: wireLine(entry),
                                              year: season, phase: entry.phase, week: entry.week,
                                              playerID: entry.playerIDs?.first, clubID: entry.clubIDs?.first)
                let read = WireSentence.read(entry.summary, names: names, clubs: entry.clubIDs ?? [])
                let terms = Career.wireTerms(years: entry.figures?.years ?? read.years,
                                             guaranteed: entry.figures?.guaranteed ?? read.guaranteed)
                if let annual = entry.figures?.annual ?? read.annual {
                    headline.figure = Career.wireMoney(annual)
                    headline.caption = terms
                } else if kind == .holdout {
                    headline.figure = entry.summary.contains(" is holding out ") ? "Out" : "Back"
                    headline.caption = entry.summary.contains(" is holding out ") ? "Holdout began" : (terms ?? "Holdout ended")
                } else if let terms {
                    headline.figure = terms
                }
                headlines.append(headline)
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
                    year: season, phase: .review, week: 0, playerID: nil, clubID: nil,
                    figure: String(season), caption: "\(roll.firstTeam.count) first team"))
            }
        }
        for player in retirees ?? [] where player.year + 1 >= fromYear {
            try checkingCancellation()
            let history = historyArchive.history(for: player.id, readingFiled: LeagueFeedSeason.read)
            let seasons = history?.lazy.filter { $0.line.snaps > 0 }.count ?? 0
            guard seasons >= 8 || decorated.contains(player.id) else { continue }
            let name = player.athlete.name
            let summary = seasons > 0 ? "\(name) retired after \(seasons) recorded \(seasons == 1 ? "season" : "seasons")." : "\(name) retired."
            headlines.append(LeagueHeadline(id: "retired-\(player.id)", kind: .retirement,
                summary: summary,
                year: player.year + 1, phase: .retention, week: 0, playerID: player.id, clubID: player.clubID,
                figure: seasons > 0 ? String(seasons) : nil, caption: seasons == 1 ? "Season" : "Seasons"))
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
        }, readingFiled: LeagueFeedSeason.read) { player, history in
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
                            year: season.year, phase: .review, week: 0, playerID: player, clubID: season.club,
                            figure: Int(milestone).formatted(.number.locale(Locale(identifier: "en_US"))),
                            caption: "Career \(category.rawValue.lowercased())"))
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
                        year: season, phase: .review, week: 0, playerID: pick.player, clubID: pick.club,
                        figure: category.format(pick.value), caption: "Season \(category.rawValue.lowercased()) record"))
                }
                previousRecord = pick.value
            }
        }
        return headlines
    }
}

public extension Career {
    /// Whole thousands of dollars as the wire prints money: "$12.50M".
    static func wireMoney(_ thousands: Int) -> String {
        String(format: "$%.2fM", Double(thousands) / 1_000)
    }

    /// "4 yr · $58.00M gtd", or the part that is on file.
    static func wireTerms(years: Int?, guaranteed: Int?) -> String? {
        var parts: [String] = []
        if let years { parts.append("\(years) yr") }
        if let guaranteed { parts.append("\(wireMoney(guaranteed)) gtd") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
