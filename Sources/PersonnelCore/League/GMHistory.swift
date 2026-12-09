import Foundation

public struct GMClubTenure: Identifiable {
    public let id, club, firstYear: Int
    public fileprivate(set) var lastYear: Int?
    public fileprivate(set) var events: [String]
    public fileprivate(set) var titles: [Int] = []
    public fileprivate(set) var record: TeamStanding
    /// The tenure's closed seasons with this club, newest first.
    public fileprivate(set) var seasons: [ClubSeasonHistory] = []
    /// The season still being played under this tenure, from the live standings.
    public fileprivate(set) var live: TeamStanding?
    public fileprivate(set) var playoffWins = 0, playoffLosses = 0
    fileprivate var incomplete = false
    fileprivate var departureUnknown = false

    public var years: String {
        guard let lastYear else { return departureUnknown ? "\(firstYear) · exit unrecorded" : "\(firstYear)–present" }
        return lastYear == firstYear ? String(firstYear) : "\(firstYear)–\(lastYear)"
    }
    public var regularSeason: String {
        if record.wins + record.losses + record.ties == 0 { return incomplete ? "No record on file" : "No games played" }
        return record.label + (incomplete ? " on file" : "")
    }
    public var championships: String? {
        guard !titles.isEmpty else { return nil }
        return titles.count == 1 ? "Champion · \(titles[0])" : "\(titles.count) titles · " + titles.map(String.init).joined(separator: ", ")
    }

    fileprivate mutating func add(_ season: TeamStanding) {
        record.wins += season.wins
        record.losses += season.losses
        record.ties += season.ties
    }
}

public struct GMHistory {
    public let tenures: [GMClubTenure]
    public let otherEvents: [String]
    /// Hirings, dismissals, retirement and titles as dated rows, newest first.
    public var log: [GMCareerEvent] = []

    public var wins: Int { tenures.reduce(0) { $0 + $1.record.wins } }
    public var losses: Int { tenures.reduce(0) { $0 + $1.record.losses } }
    public var ties: Int { tenures.reduce(0) { $0 + $1.record.ties } }
    public var playoffWins: Int { tenures.reduce(0) { $0 + $1.playoffWins } }
    public var playoffLosses: Int { tenures.reduce(0) { $0 + $1.playoffLosses } }
    public var titles: Int { tenures.reduce(0) { $0 + $1.titles.count } }
    public var playoffSeasons: Int { tenures.reduce(0) { $0 + $1.seasons.filter { $0.seed != nil }.count } }
    public var seasonCount: Int { tenures.reduce(0) { $0 + $1.seasons.count + ($1.live == nil ? 0 : 1) } }
}

/// One dated line of a GM's career.
public struct GMCareerEvent: Identifiable, Equatable {
    public enum Kind: String { case hired = "Hired", dismissed = "Dismissed", retired = "Retired", champion = "Champion", playoffs = "Playoffs" }
    public let id: String
    public let year: Int
    public let kind: Kind
    public let club: Int
    /// The season's record for a title, a playoff trip or a dismissal; nil when none belongs to the event.
    public let record: String?
}

public extension Career {
    var gmHistory: GMHistory {
        var tenures: [GMClubTenure] = [], unmatched: [String] = []
        var active: Int?
        for (index, event) in (staffOffice?.jobs ?? []).enumerated() {
            let parts = event.components(separatedBy: " · ")
            guard parts.count == 2, let date = Int(parts[0]) else { unmatched.append(event); continue }
            let note = parts[1]
            if let team = clubs.first(where: { note == "Hired by \($0.name)." }) {
                if let prior = active {
                    // A missing departure cannot establish which intervening seasons were under this GM.
                    tenures[prior].incomplete = true
                    tenures[prior].departureUnknown = true
                }
                active = tenures.count
                tenures.append(GMClubTenure(id: index, club: team.id, firstYear: date, events: [event], record: TeamStanding(id: team.id)))
            } else if let index = active {
                let team = clubs[tenures[index].club]
                let retired = note == "Retired as GM of \(team.name)."
                guard retired || note.hasPrefix("Dismissed by \(team.name) after finishing ") else { unmatched.append(event); continue }
                tenures[index].events.append(event)
                tenures[index].lastYear = retired && staffOffice?.retired == true && userClub == team.id ? personnelYear : date
                active = nil
            } else { unmatched.append(event) }
        }
        if let active, userClub != tenures[active].club || staffOffice?.retired == true {
            tenures[active].incomplete = true
            tenures[active].departureUnknown = true
        }

        let live = history.last?.year == year ? nil : Standings.table(schedule)
        let playoffs = tenures.contains { !$0.incomplete }
            ? recordedPlayoffGames(in: Set(history.map(\.year))) : [:]
        for index in tenures.indices where !tenures[index].incomplete {
            let first = tenures[index].firstYear, last = tenures[index].lastYear ?? personnelYear
            guard first <= last else { tenures[index].incomplete = true; continue }
            let club = tenures[index].club
            let seasons = history.filter { (first...last).contains($0.year) }
            var counted = 0
            for season in seasons {
                guard let standing = season.standings.first(where: { $0.id == club }) else { continue }
                tenures[index].add(standing)
                if season.champion == club { tenures[index].titles.append(season.year) }
                counted += 1
            }
            if let live, (first...last).contains(year) {
                tenures[index].add(live[club])
                counted += 1
            }
            tenures[index].incomplete = counted < max(0, min(year, last) - first + 1)
            tenures[index].seasons = clubSeasonHistory(club, seasons: seasons, playoffs: playoffs)
            if let live, (first...last).contains(year) { tenures[index].live = live[club] }
            for season in tenures[index].seasons where season.seed != nil {
                for game in (playoffs[season.year] ?? []).lazy.map(\.result) where game.home == club || game.away == club {
                    let own = game.home == club ? game.homePoints : game.awayPoints
                    let other = game.home == club ? game.awayPoints : game.homePoints
                    if own > other { tenures[index].playoffWins += 1 } else if own < other { tenures[index].playoffLosses += 1 }
                }
            }
        }
        var log: [GMCareerEvent] = []
        for tenure in tenures {
            log.append(GMCareerEvent(id: "hired-\(tenure.id)", year: tenure.firstYear, kind: .hired, club: tenure.club, record: nil))
            for season in tenure.seasons where season.seed != nil {
                let title = tenure.titles.contains(season.year)
                log.append(GMCareerEvent(id: "season-\(tenure.id)-\(season.year)", year: season.year,
                                         kind: title ? .champion : .playoffs, club: tenure.club, record: season.standing.label))
            }
            for event in tenure.events.dropFirst() {
                let parts = event.components(separatedBy: " · ")
                guard parts.count == 2, let date = Int(parts[0]) else { continue }
                let dismissed = parts[1].hasPrefix("Dismissed by ")
                let record = dismissed ? parts[1].components(separatedBy: " after finishing ").last.map { String($0.dropLast()) } : nil
                log.append(GMCareerEvent(id: "exit-\(tenure.id)", year: date, kind: dismissed ? .dismissed : .retired,
                                         club: tenure.club, record: record))
            }
        }
        // Newest first; within a year a season's finish reads above the hiring that began it.
        let order: [GMCareerEvent.Kind] = [.hired, .playoffs, .champion, .dismissed, .retired]
        log.sort {
            if $0.year != $1.year { return $0.year > $1.year }
            let a = order.firstIndex(of: $0.kind) ?? 0, b = order.firstIndex(of: $1.kind) ?? 0
            return a != b ? a > b : $0.id > $1.id
        }
        return GMHistory(tenures: tenures.reversed(), otherEvents: unmatched.reversed(), log: log)
    }
}
