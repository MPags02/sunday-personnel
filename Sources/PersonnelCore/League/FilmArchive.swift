import Foundation

public struct FilmEntry: Codable, Equatable, Identifiable {
    public var id: Int { year * 1_000 + fixture }
    public let year, week, fixture: Int
    public let home, away, homePoints, awayPoints: Int
    public let plays: [PlayEvent]
}

public extension Career {
    mutating func fileGame(_ game: GameRecord, fixture: Fixture) {
        let featured = fixture.includes(userClub ?? -1) || fixture.week == 22
        guard featured else { return }
        var candidates = game.events.filter {
            $0.points > 0 || $0.kind == .interception || $0.kind == .fumble || $0.yards >= 20
        }
        candidates.sort { first, second in
            func leverage(_ event: PlayEvent) -> Int {
                let late = event.quarter >= 4 && event.seconds <= 180 ? 50 : 0
                return late + event.points * 5 + min(25, max(0, event.yards))
            }
            return leverage(first) == leverage(second) ? first.id > second.id : leverage(first) > leverage(second)
        }
        let limit = fixture.week > 18 ? 5 : 2
        let selected = candidates.prefix(limit).sorted { $0.id < $1.id }
        let moment = FilmEntry(year: year, week: week, fixture: fixture.id, home: fixture.home, away: fixture.away,
                               homePoints: game.homePoints, awayPoints: game.awayPoints, plays: selected)
        if filmArchive == nil { filmArchive = [] }
        filmArchive?.append(moment)
    }
}
