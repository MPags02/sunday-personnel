import Foundation

public struct FilmEntry: Codable, Equatable, Identifiable {
    public var id: Int { year * 1_000 + fixture }
    public let year, week, fixture: Int
    public let home, away, homePoints, awayPoints: Int
    @FilmPlays public internal(set) var plays: [PlayEvent]
    public var finalChancePlayID: Int?
    public var reviewPlayID: Int?
    public var reviewNote: String?
    public var scoringSummary: GameScoringSummary?
    public var gameBook: ArchivedGameBook?
    var playoffParticipants: Set<Int>?

    public var keyPlays: [PlayEvent] { keyPlays(from: plays) }

    internal func keyPlays(from clips: [PlayEvent]) -> [PlayEvent] {
        guard let id = finalChancePlayID, let finish = clips.first(where: { $0.id == id }) else { return clips }
        return [finish] + clips.filter { $0.id != id }
    }

    var hasFiledPlays: Bool { _plays.page != nil }

    struct Filed: Codable, Equatable {
        private let header: FilmEntry
        private let keyPlays: FilmPlays.Page?

        init(_ entry: FilmEntry) throws {
            keyPlays = try entry._plays.archive()
            var header = entry
            header.plays = []
            self.header = header
        }

        func reopen() throws -> FilmEntry {
            guard header.plays.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            var result = header
            if let keyPlays {
                try keyPlays.validate()
                result._plays = FilmPlays(page: keyPlays)
            }
            return result
        }
    }

    fileprivate mutating func fileFinalChance(_ play: PlayEvent) {
        if !plays.contains(where: { $0.id == play.id }) {
            plays.append(play)
            plays.sort { $0.id < $1.id }
        }
        finalChancePlayID = play.id
    }

    public func result(for club: Int, in game: Career) -> String {
        game.gameResult(for: club, home: home, away: away, homePoints: homePoints, awayPoints: awayPoints)
    }
}

/// Past film stays encoded until a game room asks for its key plays.
@propertyWrapper public struct FilmPlays: Codable, Equatable {
    fileprivate struct Page: Codable, Equatable {
        let bytes: Data
        let checksum: UInt64

        init(_ values: [PlayEvent]) throws {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            bytes = try encoder.encode(values)
            checksum = CareerArchivePage.checksum(of: bytes)
        }

        func validate() throws {
            guard CareerArchivePage.checksum(of: bytes) == checksum else { throw CocoaError(.fileReadCorruptFile) }
        }

        func read() -> [PlayEvent]? {
            try? PropertyListDecoder().decode([PlayEvent].self, from: bytes)
        }
    }

    private var values: [PlayEvent]?
    fileprivate var page: Page?

    public var wrappedValue: [PlayEvent] {
        get { values ?? page?.read() ?? [] }
        set {
            values = newValue
            page = nil
        }
    }

    public init(wrappedValue: [PlayEvent]) {
        values = wrappedValue
    }

    fileprivate init(page: Page) {
        self.page = page
    }

    fileprivate func archive() throws -> Page? {
        if let page { return page }
        guard let values, !values.isEmpty else { return nil }
        return try Page(values)
    }

    public init(from decoder: Decoder) throws {
        values = try [PlayEvent](from: decoder)
    }

    public func encode(to encoder: Encoder) throws {
        try wrappedValue.encode(to: encoder)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        if let page = lhs.page, page == rhs.page { return true }
        return lhs.wrappedValue == rhs.wrappedValue
    }
}

extension GameRecord {
    /// The trailing offense's last nonscoring chance before the winner kept the ball or time expired.
    var finalChance: PlayEvent? {
        let margin = abs(homePoints - awayPoints)
        guard (1...8).contains(margin) else { return nil }
        let trailing = homePoints < awayPoints ? homeID : awayID
        guard let index = events.lastIndex(where: { $0.offenseID == trailing }) else { return nil }
        let play = events[index]
        guard play.spike != true, play.quarter > 4 || (play.quarter == 4 && play.seconds <= 120),
              events[index...].allSatisfy({ $0.points == 0 && $0.defensiveTryReturn == nil }) else { return nil }
        if play.contactFumble?.lost == true { return play }
        switch play.kind {
        case .missedKick:
            return margin <= 3 ? play : nil
        case .interception, .fumble:
            return play
        case .run, .scramble, .sack, .completion, .incompletion:
            let onDowns = play.down == 4 && !play.firstDown && play.yards < play.toGo
            return onDowns || index == events.indices.last ? play : nil
        default:
            return nil
        }
    }
}

private enum Matchup: Hashable {
    case pressure(Int, Int), pickup(Int, Int), coverage(Int, Int), secondTarget(Int, Int), shortRun(Int), puntStop(Int)

    init?(_ play: PlayEvent) {
        if let duel = play.chartedPressureDuel, let blocker = duel.blockerID {
            self = .pressure(blocker, duel.rusherID)
        } else if let pickup = play.pass?.pickup, pickup.boughtRelease, let edge = play.pickupOpponentID {
            self = .pickup(pickup.playerID, edge)
        } else if let read = play.pass?.secondRead, read.targeted {
            self = .secondTarget(read.receiverID, read.defenderID)
        } else if let pass = play.pass, !pass.separated, let receiver = play.firstReadID, let defender = play.coverID {
            self = .coverage(receiver, defender)
        } else if play.kind == .run, play.yards <= 1, let runner = play.carrierID {
            self = .shortRun(runner)
        } else if let gunner = play.puntStopID { self = .puntStop(gunner) }
        else { return nil }
    }

    func note(_ count: Int, name: (Int) -> String) -> String {
        switch self {
        case let .pressure(blocker, rusher):
            return "\(name(blocker)) faced \(name(rusher)). Pressure reached the passer on \(count) charted \(count == 1 ? "snap" : "snaps") in this matchup."
        case let .pickup(helper, rusher):
            return "\(name(helper)) bought time for the planned release against \(name(rusher)) on \(count) \(count == 1 ? "pickup" : "pickups")."
        case let .secondTarget(receiver, defender):
            return "The QB came back to \(name(receiver)) against \(name(defender)) on \(count) second-read \(count == 1 ? "throw" : "throws")."
        case let .coverage(receiver, defender):
            return "\(name(defender)) stayed with first read \(name(receiver)) on \(count) unpressured \(count == 1 ? "snap" : "snaps")."
        case let .shortRun(runner): return "\(name(runner)) had \(count) \(count == 1 ? "carry" : "carries") of one yard or less."
        case let .puntStop(gunner): return "\(name(gunner)) recorded \(count) punt coverage \(count == 1 ? "stop" : "stops") under ten return yards."
        }
    }
}

struct SeasonArchiveLinks {
    var films: [Int: FilmEntry] = [:]
    var boxes: [Int: PlayoffGameBook] = [:]
}

public extension Career {
    /// Read the same last entries as the individual fixture lookups without opening the archived pages.
    internal func seasonArchiveLinks(for fixtures: Set<Int>? = nil, while needsMore: () -> Bool) -> SeasonArchiveLinks? {
        var links = SeasonArchiveLinks()
        for film in filmArchive ?? [] {
            guard needsMore() else { return nil }
            if film.year == year, fixtures?.contains(film.fixture) != false { links.films[film.fixture] = film }
        }
        for box in otherPlayoffBooks ?? [] {
            guard needsMore() else { return nil }
            if box.year == year, fixtures?.contains(box.fixture) != false { links.boxes[box.fixture] = box }
        }
        return needsMore() ? links : nil
    }

    /// The film room starts with the hiring club's games. Other inherited boxes remain available from player logs.
    var clubFilmArchive: [FilmEntry] {
        let beforeHiring = Set(history.filter { $0.beforeFirstAppointment == true }.map(\.year))
        return (filmArchive ?? []).filter { entry in
            !beforeHiring.contains(entry.year) || entry.week == 22 || entry.home == userClub || entry.away == userClub
        }
    }

    internal func gameResult(for club: Int, home: Int, away: Int, homePoints: Int, awayPoints: Int) -> String {
        let hosting = club == home
        let own = hosting ? homePoints : awayPoints, other = hosting ? awayPoints : homePoints
        let result = own > other ? "W" : (own < other ? "L" : "T")
        return "\(result) \(own)–\(other) \(hosting ? "vs." : "at") \(clubs[hosting ? away : home].name)"
    }

    func previousClubGame(_ club: Int) -> FilmEntry? {
        filmArchive?.last { $0.year == year && $0.week < week && ($0.home == club || $0.away == club) }
    }

    func archivedGame(for fixture: Fixture) -> FilmEntry? {
        filmArchive?.last { $0.year == year && $0.fixture == fixture.id }
    }

    /// Read the latest current-season film header for each requested fixture in one traversal.
    func archivedGames(for fixtures: [Fixture]) -> [Int: FilmEntry] {
        guard let filmArchive, !fixtures.isEmpty else { return [:] }
        var remaining = Set(fixtures.lazy.map(\.id))
        var selected: [Int: FilmEntry] = [:]
        for index in filmArchive.indices.reversed() where filmArchive[index].year == year {
            let fixture = filmArchive[index].fixture
            guard remaining.remove(fixture) != nil else { continue }
            selected[fixture] = filmArchive[index]
            if remaining.isEmpty { break }
        }
        return selected
    }

    internal mutating func restoreLatestFinalChance() {
        guard let game = latestGame, game.final,
              case let .scheduled(year, week, fixture)? = game.playedFixture,
              let index = filmArchive?.lastIndex(where: {
                  $0.year == year && $0.week == week && $0.fixture == fixture &&
                  $0.home == game.homeID && $0.away == game.awayID &&
                  $0.homePoints == game.homePoints && $0.awayPoints == game.awayPoints
              }), filmArchive?[index].finalChancePlayID == nil, let play = game.finalChance else { return }
        filmArchive?[index].fileFinalChance(play)
    }

    mutating func fileGame(_ game: GameRecord, fixture: Fixture) {
        // The season before a first appointment has no managed club. File the league's public gamebooks.
        let featured = (userClub.map(fixture.includes) ?? true) || fixture.week == 22
        guard featured || fixture.week > 18 else { return }
        let book = GameBook(game: game, clubs: clubs)
        let archive = ArchivedGameBook(book)
        let participants = fixture.week > 18 ? Set((book.home + book.away).map(\.id)) : nil
        guard featured else {
            if let archive, let participants {
                if otherPlayoffBooks == nil { otherPlayoffBooks = [] }
                otherPlayoffBooks?.append(PlayoffGameBook(year: year, fixture: fixture, game: game,
                                                         participants: participants, book: archive))
            }
            return
        }
        var homeScore = 0, awayScore = 0
        var moments: [(play: PlayEvent, importance: Int)] = []
        var matchups: [Matchup: [PlayEvent]] = [:]
        for play in game.events {
            if let matchup = Matchup(play) { matchups[matchup, default: []].append(play) }
            let margin = abs(homeScore - awayScore)
            let turnover = play.turnoverLostBy != nil
            let fromScrimmage = [.run,.completion,.scramble].contains(play.kind)
            let gain = fromScrimmage ? play.yards : play.returnYards ?? 0
            if play.points > 0 || turnover || gain >= 20 || play.onside != nil {
                let late = play.quarter >= 4 && (play.quarter > 4 || play.seconds <= 180) && margin <= 8
                let recovery = play.onside.map { $0.recoveringClub == $0.kickingClub ? 36 : 20 } ?? 0
                let impact = play.points * 5 + (turnover ? 24 : 0) + min(25, max(0, gain)) + (late ? 45 : 0) + recovery
                moments.append((play, impact))
            }
            homeScore += play.points(for: game.homeID)
            awayScore += play.points(for: game.awayID)
        }
        let limit = fixture.week > 18 ? 5 : 2
        var selected = moments.sorted { ($0.importance, $0.play.id) > ($1.importance, $1.play.id) }.prefix(limit).map(\.play)
        for (score, kick) in zip(game.events, game.events.dropFirst()) where kick.safetyKick != nil && score.points == 2 {
            if !selected.contains(where: { $0.id == score.id }) { selected.append(score) }
            if !selected.contains(where: { $0.id == kick.id }) { selected.append(kick) }
        }
        if let lastKick = game.events.last(where: { $0.onside != nil }), !selected.contains(where: { $0.id == lastKick.id }) {
            selected.append(lastKick)
        }
        var study: (score: Int, play: PlayEvent, matchup: Matchup, count: Int)?
        for (matchup, plays) in matchups {
            for play in plays where play.points == 0 && play.turnoverLostBy == nil {
                let cost = play.kind == .sack ? 6 : play.pass?.lookedDeep == true ? 3 : 0
                let score = min(6, plays.count) * 2 + cost + (play.down >= 3 ? 3 : 0)
                if let best = study, (score, play.id) <= (best.score, best.play.id) { continue }
                study = (score, play, matchup, plays.count)
            }
        }
        var note: String?
        if let study {
            if !selected.contains(where: { $0.id == study.play.id }) { selected.append(study.play) }
            let people = clubs[game.homeID].players + clubs[game.awayID].players
            note = study.matchup.note(study.count) { id in people.first(where: { $0.id == id })?.name ?? "Player #\(id)" }
        }
        var moment = FilmEntry(year: year, week: week, fixture: fixture.id, home: fixture.home, away: fixture.away,
                               homePoints: game.homePoints, awayPoints: game.awayPoints, plays: selected.sorted { $0.id < $1.id },
                               reviewPlayID: study?.play.id, reviewNote: note,
                               scoringSummary: game.scoringSummary,
                               gameBook: archive, playoffParticipants: participants)
        if let play = game.finalChance { moment.fileFinalChance(play) }
        if filmArchive == nil { filmArchive = [] }
        filmArchive?.append(moment)
    }
}
