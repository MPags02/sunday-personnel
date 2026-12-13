import SwiftUI

/// The game a Game day screen shows (#492): the game the club just played with every snap, an archived game
/// with its key plays and saved box score, or a saved box score alone.
enum GameSource {
    case live(GameRecord)
    case film(FilmEntry)
    case book(any GameBookFixture, ArchivedGameBook)
}

struct GameSheetRequest: Equatable {
    let career: UUID
    let year, week, key, plays: Int

    init(career: Career, source: GameSource) {
        self.career = career.id
        year = career.year
        week = career.week
        switch source {
        case .live(let game):
            key = game.homeID * 1_000 + game.awayID
            plays = game.events.count
        case .film(let entry):
            key = entry.id
            plays = -1
        case .book(let entry, _):
            key = entry.year * 1_000 + entry.fixture
            plays = -2
        }
    }
}

private extension GameScoringSummary {
    var quarterLabels: [String] {
        let overtime = (finalQuarter ?? 4) > 4 || plays.contains { $0.quarter > 4 }
        return ["1", "2", "3", "4"] + (overtime ? ["OT"] : [])
    }

    func quarterPoints(for club: Int) -> [Int] {
        var points = Array(repeating: 0, count: quarterLabels.count)
        for play in plays where play.quarter > 0 {
            let quarter = min(play.quarter, 5) - 1
            points[quarter] += play.points(for: club)
        }
        return points
    }
}

struct LastGamePreview {
    let quarterLabels: [String]
    let awayQuarters, homeQuarters: [Int]
    let leaders: [BroadcastPerson]
}

/// Everything the Game day screens read for one game, prepared off the main thread.
struct GameSheet {
    struct Player: Identifiable {
        let id: Int
        let name: String
        let position: Position?
        let line: PlayerLine
        let club: Int
        let away: Bool
        /// The GM's club's overall: exact for his own players, the staff's range for anyone else.
        let range: String?
        let athlete: Athlete?

        fileprivate func person(in career: Career) -> BroadcastPerson {
            BroadcastPerson(id: id, career: career.id, name: name, position: position?.rawValue,
                            affiliation: career.clubs.indices.contains(club) ? career.clubs[club].name : "Free agent",
                            away: away, range: range, line: line.broadcastLine)
        }
    }

    struct Total: Identifiable {
        let stat: BoxStat?
        let label: String
        let away, home: Int
        /// The plays behind the figure, both clubs'. Empty for a saved box score.
        let plays: [PlayEvent]
        var id: String { label }
    }

    let year: Int
    let heading: String
    let awayID, homeID, awayPoints, homePoints: Int
    let summary: GameScoringSummary?
    /// The plays the Film report lists: every snap of a live game, the key plays of an archived one.
    let plays: [PlayEvent]
    /// Every saved play, for finding the film of a scoring play.
    let clips: [PlayEvent]
    let completeFilm: Bool
    let totals: [Total]
    let away, home: [Player]
    let people: [Int: Player]
    let names: (Int) -> String
    let finalChance, reviewPlay: Int?
    let reviewNote: String?
    /// The live game, for a player's snaps.
    let record: GameRecord?
    let sackPlays: [PlayEvent]?

    var finalLabel: String { summary?.finalLabel ?? "Final" }

    var quarterLabels: [String] { summary?.quarterLabels ?? [] }

    func quarterPoints(for club: Int) -> [Int] {
        summary?.quarterPoints(for: club) ?? []
    }

    /// "W 27–24 at Granite City" from one club's side.
    func result(for club: Int, in career: Career) -> String {
        let hosting = club == homeID
        let own = hosting ? homePoints : awayPoints, other = hosting ? awayPoints : homePoints
        let outcome = own > other ? "W" : (own < other ? "L" : "T")
        return "\(outcome) \(own)–\(other) \(hosting ? "vs." : "at") \(career.clubs[hosting ? awayID : homeID].name)"
    }

    /// The leading passer, rusher and receiver of the game.
    var topPerformers: [Player] { Self.topPerformers(in: away + home, line: \.line) }

    fileprivate static func topPerformers<Row: Identifiable>(in players: [Row], line: (Row) -> PlayerLine) -> [Row]
    where Row.ID == Int {
        func top(_ value: (PlayerLine) -> Int, _ played: (PlayerLine) -> Bool) -> Row? {
            players.filter { played(line($0)) }.max { a, b in
                let first = value(line(a)), second = value(line(b))
                return first == second ? a.id > b.id : first < second
            }
        }
        var seen = Set<Int>()
        return [top(\.passYards) { $0.attempts > 0 }, top(\.rushYards) { $0.rushes > 0 },
                top(\.receivingYards) { $0.catches > 0 }]
            .compactMap { $0 }.filter { seen.insert($0.id).inserted }
    }

    func person(_ id: Int, in career: Career) -> BroadcastPerson {
        people[id]?.person(in: career) ?? BroadcastPerson(id: id, career: career.id, name: names(id), position: nil,
                                                         affiliation: "Free agent", away: false, range: nil, line: "")
    }

    func film(_ play: PlayEvent, focus: BoxStat? = nil, in career: Career) -> PlayFilm {
        play.film(name: names, focus: focus, staffReview: reviewPlay == play.id ? reviewNote : nil,
                  clubName: { career.clubs[$0].name }, finalChance: finalChance == play.id)
    }
}

extension PlayEvent {
    /// The players a play's row shows, the one who made it first.
    var featuredIDs: [Int] {
        var ids: [Int?]
        switch kind {
        case .completion: ids = [targetID, passerID]
        case .incompletion: ids = [passerID, targetID]
        case .interception: ids = [returnerID ?? defenderID, passerID]
        case .sack: ids = [defenderID ?? rusherID, passerID]
        case .run, .scramble, .fumble, .kneel: ids = [carrierID ?? passerID, tackle?.playerID]
        case .kickoff, .punt: ids = [returnerID]
        case .fieldGoal, .missedKick, .offensivePenalty, .defensivePenalty: ids = []
        }
        var seen = Set<Int>()
        return ids.compactMap { $0 }.filter { seen.insert($0).inserted }
    }
}

actor GameSheetReader {
    static let shared = GameSheetReader()

    private struct CardPlayer: Identifiable {
        let id: Int
        let line: PlayerLine
        let club: Int
        let away: Bool
        let saved: GameBook.Player?
    }

    /// The Office card needs scoring by period and the leaders. The box score is read after the link opens.
    func lastGame(for source: GameSource, in career: Career) -> LastGamePreview? {
        guard !Task.isCancelled else { return nil }
        let summary: GameScoringSummary?
        let away, home: Int
        let players: [CardPlayer]

        func savedPlayers(_ book: GameBook?, away: Int, home: Int) -> [CardPlayer] {
            guard let book else { return [] }
            return book.away.map { CardPlayer(id: $0.id, line: $0.line, club: away, away: true, saved: $0) }
                + book.home.map { CardPlayer(id: $0.id, line: $0.line, club: home, away: false, saved: $0) }
        }

        switch source {
        case .live(let game):
            away = game.awayID
            home = game.homeID
            summary = game.scoringSummary
            func participants(for club: Int) -> [CardPlayer] {
                game.participants(for: club).compactMap { id in
                    game.players[id].map { CardPlayer(id: id, line: $0, club: club, away: club == away, saved: nil) }
                }
            }
            players = participants(for: away) + participants(for: home)
        case .film(let entry):
            away = entry.away
            home = entry.home
            // Restoring play details from clips does not affect the stored quarter or points.
            summary = entry.scoringSummary ?? entry.recordedScoringSummary
            players = savedPlayers(entry.gameBook?.read(), away: away, home: home)
        case .book(let entry, let archived):
            away = entry.away
            home = entry.home
            summary = nil
            players = savedPlayers(archived.read(), away: away, home: home)
        }

        guard !Task.isCancelled else { return nil }
        var fallbackNames: ((Int) -> String)?
        var leaders: [BroadcastPerson] = []
        for leader in GameSheet.topPerformers(in: players, line: \.line) {
            guard !Task.isCancelled else { return nil }
            // The game sheet uses the first recorded side when an ID appears twice.
            let row = players.first { $0.id == leader.id } ?? leader
            let known = career.currentPersonnel(for: row.id)?.player
            let prepared = player(row.id, name: row.saved?.name, position: row.saved?.position, line: row.line,
                                  club: row.club, away: row.away, known: known, in: career) { id in
                let names = fallbackNames ?? career.filmNameLookup()
                fallbackNames = names
                return names(id)
            }
            leaders.append(prepared.person(in: career))
        }
        guard !Task.isCancelled else { return nil }
        return LastGamePreview(quarterLabels: summary?.quarterLabels ?? [], awayQuarters: summary?.quarterPoints(for: away) ?? [],
                               homeQuarters: summary?.quarterPoints(for: home) ?? [], leaders: leaders)
    }

    private func player(_ id: Int, name: String?, position: Position?, line: PlayerLine,
                        club: Int, away: Bool, known: Athlete?, in career: Career, names: (Int) -> String) -> GameSheet.Player {
        let last = known == nil && (name == nil || position == nil) ? career.priorSeasons(id).last : nil
        let range = known.flatMap { athlete in career.userClub.map { career.marketLine(for: athlete, observer: $0).range } }
        return GameSheet.Player(id: id, name: name ?? known?.name ?? last?.name ?? names(id),
                                position: position ?? known?.position ?? last?.position, line: line,
                                club: club, away: away, range: range, athlete: known)
    }

    func sheet(for source: GameSource, in career: Career) -> GameSheet? {
        guard !Task.isCancelled else { return nil }
        let names = career.filmNameLookup()
        let cast = career.currentPersonnel()
        func player(_ id: Int, name: String?, position: Position?, line: PlayerLine, club: Int, away: Bool) -> GameSheet.Player {
            self.player(id, name: name, position: position, line: line, club: club, away: away,
                        known: cast[id]?.player, in: career, names: names)
        }
        func index(_ away: [GameSheet.Player], _ home: [GameSheet.Player]) -> [Int: GameSheet.Player] {
            Dictionary((away + home).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
        func saved(_ book: GameBook?, away: Int, home: Int) -> (away: [GameSheet.Player], home: [GameSheet.Player], totals: [GameSheet.Total]) {
            guard let book else { return ([], [], []) }
            let visitors = book.away.map { player($0.id, name: $0.name, position: $0.position, line: $0.line, club: away, away: true) }
            let hosts = book.home.map { player($0.id, name: $0.name, position: $0.position, line: $0.line, club: home, away: false) }
            let totals = book.totals.map {
                GameSheet.Total(stat: BoxStat(rawValue: $0.label), label: $0.label, away: $0.away, home: $0.home, plays: [])
            }
            return (visitors, hosts, totals)
        }

        switch source {
        case .live(let game):
            func roster(_ club: Int, away: Bool) -> [GameSheet.Player] {
                game.participants(for: club).compactMap { id in
                    game.players[id].map { player(id, name: nil, position: nil, line: $0, club: club, away: away) }
                }
            }
            let visitors = roster(game.awayID, away: true), hosts = roster(game.homeID, away: false)
            guard !Task.isCancelled else { return nil }
            let totals: [GameSheet.Total] = BoxStat.allCases.compactMap { stat in
                if stat == .passesDefended && game.chartsPassBreakups != true { return nil }
                var away = 0, home = 0
                var plays: [PlayEvent] = []
                for play in game.events {
                    let visiting = stat.contribution(play, for: game.awayID), hosting = stat.contribution(play, for: game.homeID)
                    if visiting == nil && hosting == nil { continue }
                    away += visiting ?? 0
                    home += hosting ?? 0
                    plays.append(play)
                }
                if (stat == .onside || stat == .progressions) && plays.isEmpty { return nil }
                return GameSheet.Total(stat: stat, label: stat.rawValue, away: away, home: home, plays: plays)
            }
            return GameSheet(year: career.year, heading: game.periodLabel, awayID: game.awayID, homeID: game.homeID,
                             awayPoints: game.awayPoints, homePoints: game.homePoints, summary: game.scoringSummary,
                             plays: game.events, clips: game.events, completeFilm: true, totals: totals,
                             away: visitors, home: hosts, people: index(visitors, hosts), names: names,
                             finalChance: nil, reviewPlay: nil, reviewNote: nil, record: game, sackPlays: nil)
        case .film(let entry):
            let playback = entry.loadPlayback()
            guard !Task.isCancelled else { return nil }
            let book = entry.gameBook?.read()
            let box = saved(book, away: entry.away, home: entry.home)
            return GameSheet(year: entry.year, heading: "\(entry.year) · \(Career.weekName(entry.week))",
                             awayID: entry.away, homeID: entry.home, awayPoints: entry.awayPoints,
                             homePoints: entry.homePoints, summary: playback.summary, plays: playback.keyPlays,
                             clips: playback.clips, completeFilm: false, totals: box.totals, away: box.away,
                             home: box.home, people: index(box.away, box.home), names: names,
                             finalChance: entry.finalChancePlayID, reviewPlay: entry.reviewPlayID,
                             reviewNote: entry.reviewNote, record: nil, sackPlays: book?.sackPlays)
        case .book(let entry, let archived):
            let book = archived.read()
            let box = saved(book, away: entry.away, home: entry.home)
            return GameSheet(year: entry.year, heading: "\(entry.year) · \(Career.weekName(entry.week))",
                             awayID: entry.away, homeID: entry.home, awayPoints: entry.awayPoints,
                             homePoints: entry.homePoints, summary: nil, plays: [], clips: [], completeFilm: false,
                             totals: box.totals, away: box.away, home: box.home, people: index(box.away, box.home),
                             names: names, finalChance: nil, reviewPlay: nil, reviewNote: nil, record: nil,
                             sackPlays: book?.sackPlays)
        }
    }
}

extension GameSheetReader {
    /// One club's players in a game as it stands, for the live box score (#529): the same rows the finished
    /// game's box score shows, with the GM's club's overall for each.
    func players(in game: GameRecord, club: Int, away: Bool, career: Career) -> [GameSheet.Player]? {
        guard !Task.isCancelled else { return nil }
        let names = career.filmNameLookup()
        let cast = career.currentPersonnel()
        let observer = career.userClub
        var rows: [GameSheet.Player] = []
        for id in game.participants(for: club) {
            guard !Task.isCancelled else { return nil }
            guard let line = game.players[id] else { continue }
            let known = cast[id]?.player
            let last = known == nil ? career.priorSeasons(id).last : nil
            let range = known.flatMap { athlete in observer.map { career.marketLine(for: athlete, observer: $0).range } }
            rows.append(GameSheet.Player(id: id, name: known?.name ?? last?.name ?? names(id),
                                         position: known?.position ?? last?.position, line: line,
                                         club: club, away: away, range: range, athlete: known))
        }
        return rows
    }
}

/// Loads a game's sheet, then shows the screen built from it.
struct GameSheetLoader<Content: View>: View {
    let source: GameSource
    let career: Career
    @ViewBuilder let content: (GameSheet) -> Content
    @State private var loaded: (request: GameSheetRequest, sheet: GameSheet)?

    var body: some View {
        let request = GameSheetRequest(career: career, source: source)
        Group {
            if let loaded, loaded.request == request {
                content(loaded.sheet)
            } else {
                ProgressView("Loading game film…")
            }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let sheet = await GameSheetReader.shared.sheet(for: source, in: career),
                  !Task.isCancelled else { return }
            loaded = (request, sheet)
        }
    }
}

/// One figure of a stat line as a table column: a filed statistic, or two of them joined, such as 24/35.
struct LineColumn: Identifiable {
    /// The column heading, short enough for a narrow column.
    let id: String
    let title: String
    /// Interceptions thrown and the passer rating read as unrecorded for a game that did not file them.
    let needsInterceptions: Bool
    let text: (PlayerLine) -> String

    init(_ column: StatColumn) {
        id = column.short
        title = column.title
        needsInterceptions = column == .interceptions || column == .passerRating
        text = { column.text($0) }
    }

    init(short: String, title: String, text: @escaping (PlayerLine) -> String) {
        id = short
        self.title = title
        needsInterceptions = false
        self.text = text
    }

    static let completionsAttempts = LineColumn(short: "C/A", title: "Completions and attempts") {
        "\($0.completions)/\($0.attempts)"
    }
    static let fieldGoalsMade = LineColumn(short: "FG", title: "Field goals made and tried") {
        "\($0.fieldGoals)/\($0.fieldGoalAttempts)"
    }
    static let extraPointsMade = LineColumn(short: "XP", title: "Extra points made and tried") { line in
        line.kickScoring.map { "\($0.extraPoints)/\($0.extraPointAttempts)" } ?? StatColumn.unrecorded
    }
    static let snaps = LineColumn(short: "Snaps", title: "Snaps") { String($0.snaps) }
    static let passSnaps = LineColumn(short: "Snaps", title: "Pass-blocking snaps") {
        line in line.linePassSnaps.map { String($0) } ?? StatColumn.unrecorded
    }
    static let passBlocks = LineColumn(short: "Blk", title: "Charted pass blocks") { line in
        (line.film?.sackProtection?.sets).map { String($0) } ?? StatColumn.unrecorded
    }
    static let sacksAllowed = LineColumn(short: "Sck", title: "Sacks allowed") { line in
        line.sacksAllowed.map { String($0) } ?? StatColumn.unrecorded
    }

    static func columns(_ list: [StatColumn]) -> [LineColumn] { list.map { LineColumn($0) } }

    /// The columns of a box score table: four at most, so a face and a rating fit beside them.
    static func box(_ group: StatGroup) -> [LineColumn] {
        switch group {
        case .passing: return [completionsAttempts] + columns([.passYards, .passTouchdowns, .interceptions])
        case .rushing: return columns([.rushes, .rushYards, .yardsPerCarry, .rushTouchdowns])
        case .receiving: return columns([.targets, .receptions, .receivingYards, .receivingTouchdowns])
        case .defense: return columns([.tackles, .sacks, .defensiveInterceptions, .passesDefended])
        case .kicking: return [fieldGoalsMade] + columns([.longestFieldGoal]) + [extraPointsMade]
        case .punting, .returns: return columns(group.tableColumns)
        }
    }

    /// The columns of a game log table.
    static func log(_ group: StatGroup) -> [LineColumn] {
        switch group {
        case .passing: return [completionsAttempts] + columns([.passYards, .passTouchdowns, .interceptions, .passerRating])
        case .rushing: return columns([.rushes, .rushYards, .yardsPerCarry, .rushTouchdowns])
        case .receiving: return columns([.targets, .receptions, .receivingYards, .receivingTouchdowns])
        case .defense: return columns([.tackles, .tacklesForLoss, .sacks, .defensiveInterceptions, .passesDefended])
        case .kicking: return [fieldGoalsMade] + columns([.fieldGoalPercentage])
        case .punting: return columns([.punts, .puntsInsideTwenty])
        case .returns: return columns(group.tableColumns)
        }
    }
}

/// A club's overall beside a name in a table row: the same marks as `RatingChip`, a size smaller.
struct SmallRatingChip: View {
    let range: String

    var body: some View {
        let tier = Int(range).map(RatingTier.init(overall:))
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Text(verbatim: range.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}"))
            .font(.caption.weight(.bold)).monospacedDigit().lineLimit(1)
            .foregroundStyle(tier?.ink ?? Color.primary)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .frame(minWidth: 28)
            .background {
                if let tier { shape.fill(tier.fill) }
                else { shape.strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1.2, dash: [3, 2])) }
            }
            .fixedSize()
    }
}

