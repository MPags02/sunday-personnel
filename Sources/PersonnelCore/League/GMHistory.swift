import Foundation

public struct GMClubTenure: Identifiable {
    public let id, club, firstYear: Int
    public fileprivate(set) var lastYear: Int?
    public fileprivate(set) var events: [String]
    public fileprivate(set) var titles: [Int] = []
    fileprivate var record: TeamStanding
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
        }
        return GMHistory(tenures: tenures.reversed(), otherEvents: unmatched.reversed())
    }
}
