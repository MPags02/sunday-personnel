import SwiftUI

/// The Game day tab (#492): the club's last game, or one player's part in it.
struct GameRoom: View {
    let game: GameRecord
    let career: Career
    let playerID: Int?

    init(game: GameRecord, career: Career, playerID: Int? = nil) {
        self.game = game
        self.career = career
        self.playerID = playerID
    }

    var body: some View {
        if let playerID {
            // Opened from the live view or a player file, where the result may not be out yet.
            GameSheetLoader(source: .live(game), career: career) { sheet in
                PlayerGameRoom(sheet: sheet, career: career, playerID: playerID, showsResult: false)
            }
            .navigationTitle("Player film").playerFiles()
            .navigationBarTitleDisplayMode(.inline)
        } else {
            GameDayRoom(source: .live(game), career: career, showsArchive: true)
        }
    }
}

/// A finished game: the score by quarter, then the scoring plays, both clubs' figures, the box score and the film.
struct GameDayRoom: View {
    enum Report: String, CaseIterable {
        case scoring = "Scoring", team = "Team", box = "Box score", film = "Film"
    }

    let source: GameSource
    let career: Career
    var showsArchive = false
    @State private var report: Report
    @State private var boxSide: Bool?
    @State private var highlights = true
    @State private var openedPlayer: Int?

    /// `opening` is the report the screen shows first, such as the box score from the Office desk (#500).
    init(source: GameSource, career: Career, showsArchive: Bool = false, opening: Report = .scoring) {
        self.source = source
        self.career = career
        self.showsArchive = showsArchive
        _report = State(initialValue: opening)
    }

    var body: some View {
        GameSheetLoader(source: source, career: career) { sheet in
            let reports = Report.allCases.filter { offered($0, by: sheet) }
            let shown = reports.contains(report) ? report : (reports.first ?? .box)
            List {
                Section {
                    FinalScoreCard(sheet: sheet, career: career)
                        .listRowInsets(EdgeInsets()).listRowBackground(Palette.clubGreen)
                }
                Section {
                    Picker("Game report", selection: Binding(get: { shown }, set: { report = $0 })) {
                        ForEach(reports, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented).accessibilityIdentifier("game-day-report")
                }
                switch shown {
                case .scoring:
                    ScoringRows(sheet: sheet, career: career)
                case .team:
                    TeamRows(sheet: sheet, career: career)
                case .box:
                    BoxRows(sheet: sheet, career: career,
                            away: Binding(get: { boxSide ?? (career.userClub != sheet.homeID) }, set: { boxSide = $0 }),
                            open: { openedPlayer = $0 })
                case .film:
                    FilmRows(sheet: sheet, career: career, highlights: $highlights)
                }
            }
            .navigationDestination(item: $openedPlayer) { id in
                PlayerGameRoom(sheet: sheet, career: career, playerID: id, showsResult: true)
            }
        }
        .navigationTitle("Game film").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsArchive {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("Film archive") { FilmIndex(game: career) }
                        .accessibilityIdentifier("game-day-film-archive")
                }
            }
        }
    }

    private func offered(_ report: Report, by sheet: GameSheet) -> Bool {
        switch report {
        case .scoring: return sheet.summary != nil
        case .team: return !sheet.totals.isEmpty
        case .box: return true
        case .film: return !sheet.plays.isEmpty
        }
    }
}

// MARK: - Final score

/// Both clubs with their points by quarter and the final score.
private struct FinalScoreCard: View {
    let sheet: GameSheet
    let career: Career
    @ScaledMetric(relativeTo: .caption) private var quarterWidth: CGFloat = 20
    @ScaledMetric(relativeTo: .title) private var totalWidth: CGFloat = 44

    var body: some View {
        let labels = sheet.quarterLabels
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Text(verbatim: sheet.heading.uppercased()).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                ForEach(labels, id: \.self) { label in
                    Text(verbatim: label).frame(width: quarterWidth)
                }
                Text(verbatim: "F").frame(width: totalWidth, alignment: .trailing)
            }
            .font(.caption2.weight(.bold)).foregroundStyle(Color.white.opacity(0.8))
            .accessibilityHidden(true)
            line(club: sheet.awayID, points: sheet.awayPoints, won: sheet.awayPoints >= sheet.homePoints)
                .accessibilityIdentifier("game-day-away-score")
            line(club: sheet.homeID, points: sheet.homePoints, won: sheet.homePoints >= sheet.awayPoints)
                .accessibilityIdentifier("game-day-home-score")
            Divider().overlay(Color.white.opacity(0.25))
            HStack {
                Text(verbatim: sheet.finalLabel).font(.subheadline.weight(.bold)).foregroundStyle(Palette.lime)
                Spacer()
                if let club = career.userClub, club == sheet.awayID || club == sheet.homeID {
                    Text(verbatim: outcome(for: club)).font(.subheadline.weight(.semibold)).foregroundStyle(Color.white)
                }
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
    }

    private func outcome(for club: Int) -> String {
        let own = club == sheet.homeID ? sheet.homePoints : sheet.awayPoints
        let other = club == sheet.homeID ? sheet.awayPoints : sheet.homePoints
        return own > other ? "Won" : (own < other ? "Lost" : "Tied")
    }

    private func line(club: Int, points: Int, won: Bool) -> some View {
        let quarters = sheet.quarterPoints(for: club)
        let name = career.clubs[club].name
        return HStack(spacing: 6) {
            ClubCrest(club: club).frame(width: 28, height: 28)
            Text(verbatim: name).font(.system(.headline, design: .serif).bold()).foregroundStyle(Color.white)
                .lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            ForEach(Array(quarters.enumerated()), id: \.offset) { _, value in
                Text(verbatim: String(value)).font(.footnote).monospacedDigit()
                    .foregroundStyle(Color.white.opacity(0.85)).frame(width: quarterWidth)
            }
            Text(verbatim: String(points)).font(.system(.title, design: .serif).bold()).monospacedDigit()
                .foregroundStyle(Color.white.opacity(won ? 1 : 0.75)).frame(width: totalWidth, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: quarters.isEmpty ? String(points)
            : "\(points), by quarter " + quarters.map { String($0) }.joined(separator: ", ")))
    }
}

// MARK: - Scoring

private struct ScoringRows: View {
    let sheet: GameSheet
    let career: Career

    var body: some View {
        let stars = sheet.topPerformers
        if !stars.isEmpty {
            Section("Top performers") {
                ForEach(stars) { player in
                    NavigationLink {
                        PlayerGameRoom(sheet: sheet, career: career, playerID: player.id, showsResult: true)
                    } label: {
                        PersonRow(person: sheet.person(player.id, in: career), portrait: 36, file: .player(player.id))
                    }
                    .accessibilityIdentifier("game-star-\(player.id)")
                }
            }
        }
        if let summary = sheet.summary {
            Section {
                if summary.plays.isEmpty { Text("No scoring plays").foregroundStyle(.secondary) }
                ForEach(summary.plays) { row in
                    let deciding = summary.decidingScore(for: row, home: sheet.homeID)
                    NavigationLink {
                        ScoringPlayRoom(sheet: sheet, career: career, row: row, deciding: deciding)
                    } label: {
                        ScoringRow(sheet: sheet, career: career, row: row, deciding: deciding)
                    }
                    .accessibilityIdentifier("scoring-play-\(row.id)")
                    .listRowBackground(deciding == nil ? nil : Color(uiColor: .tertiarySystemFill))
                }
            } header: {
                HStack {
                    Text("Scoring plays")
                    Spacer()
                    Text("Away–home")
                }
            }
        }
    }
}

/// One score: who scored and how, when, and the score after it.
private struct ScoringRow: View {
    let sheet: GameSheet
    let career: Career
    let row: ScoringPlay
    let deciding: DecisiveScore?

    var body: some View {
        let headline = row.headline(decision: deciding, name: sheet.names)
        let club = deciding == .defensiveTry ? row.defensiveTryReturn?.clubID ?? row.clubID : row.clubID
        let when = "\(row.clock) · \(career.clubs[club].name)"
        let tag = row.action == .fieldGoal ? "FG" : (row.action == .safety ? "SAFETY" : "TD")
        HStack(spacing: 10) {
            Group {
                if let scorer = row.scorer {
                    PlayerPortraitView(portrait: sheet.person(scorer, in: career).portrait)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                } else {
                    ClubCrest(club: club)
                }
            }
            .frame(width: 36, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: headline).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary).lineLimit(2)
                Text(verbatim: when).font(.caption).monospacedDigit().foregroundStyle(Color.secondary).lineLimit(1)
                if let deciding {
                    Text(verbatim: deciding.rawValue.uppercased()).font(.caption2.weight(.bold))
                        .foregroundStyle(Palette.goldInk)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(verbatim: row.score).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(Color.primary)
                Text(verbatim: tag).font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [when, headline, deciding?.rawValue].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityValue(Text(verbatim: "\(row.score) away–home"))
    }
}

/// A scoring play in full: the score change, the try, the drive and the film of the play.
private struct ScoringPlayRoom: View {
    let sheet: GameSheet
    let career: Career
    let row: ScoringPlay
    let deciding: DecisiveScore?

    var body: some View {
        let description = row.description(name: sheet.names)
        List {
            Section {
                ScoringRow(sheet: sheet, career: career, row: row, deciding: deciding)
                if row.headline(decision: deciding, name: sheet.names) != description {
                    LabeledContent("Score", value: description)
                }
                LabeledContent("Change", value: "\(row.change(home: sheet.homeID)) · \(row.scoreChange(home: sheet.homeID))")
                    .monospacedDigit()
                if let conversion = row.conversionDetail(name: sheet.names, clubName: { career.clubs[$0].name }) {
                    LabeledContent("Try", value: conversion)
                }
                if let drive = row.drive { LabeledContent("Drive", value: drive.label) }
            }
            if let clip = sheet.clips.first(where: { $0.id == row.id }) {
                Section("Film") {
                    SnapRow(play: clip, club: career.clubs[clip.filmClubID].name, film: sheet.film(clip, in: career),
                            face: clip.featuredIDs.first.map { sheet.person($0, in: career) })
                }
            }
        }
        .navigationTitle("Scoring play").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Team

private struct TeamRows: View {
    let sheet: GameSheet
    let career: Career
    private static let lead: [BoxStat] = [.points, .passing, .rushing, .firstDowns, .sacks, .turnovers, .penalties]

    var body: some View {
        let main = Self.lead.compactMap { stat in sheet.totals.first { $0.stat == stat } }
        let charting = sheet.totals.filter { total in !main.contains { $0.id == total.id } }
        Section {
            // Net yards and the money downs come from the plays, so they show when the whole game is on film (#503).
            if sheet.completeFilm, !sheet.plays.isEmpty {
                let away = TeamDownFigures(sheet.plays, club: sheet.awayID), home = TeamDownFigures(sheet.plays, club: sheet.homeID)
                GameTeamFigureRow(title: "Total yards", away: away.totalYards, home: home.totalYards,
                                  awayID: sheet.awayID, homeID: sheet.homeID)
                    .accessibilityIdentifier("box-stat-Total yards")
                GameTeamFigureRow(title: "Third downs", away: away.thirdMade, home: home.thirdMade,
                                  awayID: sheet.awayID, homeID: sheet.homeID, awayText: away.thirdDowns, homeText: home.thirdDowns)
                    .accessibilityIdentifier("box-stat-Third downs")
                if away.fourthTries + home.fourthTries > 0 {
                    GameTeamFigureRow(title: "Fourth downs", away: away.fourthMade, home: home.fourthMade,
                                      awayID: sheet.awayID, homeID: sheet.homeID, awayText: away.fourthDowns, homeText: home.fourthDowns)
                        .accessibilityIdentifier("box-stat-Fourth downs")
                }
            }
            ForEach(main) { row($0) }
        } header: {
            HStack {
                ClubCrest(club: sheet.awayID).frame(width: 22, height: 22)
                Text(verbatim: career.clubs[sheet.awayID].name).lineLimit(1)
                Spacer()
                Text(verbatim: career.clubs[sheet.homeID].name).lineLimit(1)
                ClubCrest(club: sheet.homeID).frame(width: 22, height: 22)
            }
        }
        if !charting.isEmpty {
            Section("Charting") {
                ForEach(charting) { row($0) }
            }
        }
    }

    @ViewBuilder
    private func row(_ total: GameSheet.Total) -> some View {
        let figures = GameTeamFigureRow(title: total.stat.map(teamTotalTitle) ?? total.label, away: total.away, home: total.home,
                                    awayID: sheet.awayID, homeID: sheet.homeID)
        if let stat = total.stat, !total.plays.isEmpty {
            NavigationLink {
                GameStatFilmRoom(sheet: sheet, career: career, stat: stat, plays: total.plays)
            } label: { figures }
            .accessibilityIdentifier("box-stat-\(total.label)")
        } else {
            figures.accessibilityIdentifier("box-stat-\(total.label)")
        }
    }
}

/// One figure for both clubs, with a bar from the middle for each.
private struct GameTeamFigureRow: View {
    let title: String
    let away, home: Int
    let awayID, homeID: Int
    /// What to print in place of the bare number, such as "5 of 12".
    var awayText: String? = nil
    var homeText: String? = nil

    var body: some View {
        let top = CGFloat(max(away, home, 1))
        VStack(spacing: 4) {
            HStack {
                Text(verbatim: awayText ?? String(away)).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(Color.primary)
                Spacer()
                Text(verbatim: title).font(.caption).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                Text(verbatim: homeText ?? String(home)).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(Color.primary)
            }
            GeometryReader { geo in
                let half = max(0, (geo.size.width - 4) / 2)
                HStack(spacing: 4) {
                    Capsule().fill(clubColor(awayID, away: true))
                        .frame(width: max(2, half * CGFloat(max(away, 0)) / top))
                        .frame(width: half, alignment: .trailing)
                    Capsule().fill(clubColor(homeID, away: false))
                        .frame(width: max(2, half * CGFloat(max(home, 0)) / top))
                        .frame(width: half, alignment: .leading)
                }
            }
            .frame(height: 6)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: "Away \(awayText ?? String(away)), home \(homeText ?? String(home))"))
    }
}

/// The plays behind one team figure, for either club.
struct GameStatFilmRoom: View {
    let sheet: GameSheet
    let career: Career
    let stat: BoxStat
    let plays: [PlayEvent]
    @State private var away: Bool

    init(sheet: GameSheet, career: Career, stat: BoxStat, plays: [PlayEvent]) {
        self.sheet = sheet
        self.career = career
        self.stat = stat
        self.plays = plays
        // Open on the GM's club when it has plays to show, otherwise on the club that does.
        let own = career.userClub != sheet.homeID
        let club = own ? sheet.awayID : sheet.homeID
        let hasOwn = plays.contains { stat.contribution($0, for: club) != nil }
        _away = State(initialValue: hasOwn ? own : !own)
    }

    var body: some View {
        let club = away ? sheet.awayID : sheet.homeID
        let shown = plays.filter { stat.contribution($0, for: club) != nil }
        List {
            Section {
                Picker("Club", selection: $away) {
                    Text(verbatim: career.clubs[sheet.awayID].name).tag(true)
                    Text(verbatim: career.clubs[sheet.homeID].name).tag(false)
                }
                .pickerStyle(.segmented).accessibilityIdentifier("stat-film-club")
            } header: {
                Text(verbatim: stat.title).font(.title2.bold()).foregroundStyle(.primary)
                    .textCase(nil).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            Section {
                if shown.isEmpty { Text("No plays").foregroundStyle(.secondary) }
                ForEach(shown) { play in
                    SnapRow(play: play, club: career.clubs[play.filmClubID].name,
                            film: sheet.film(play, focus: stat, in: career),
                            face: play.featuredIDs.first.map { sheet.person($0, in: career) })
                }
            }
        }
        .navigationTitle("Game film").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Box score

/// One table of a box score: the players who filed a kind of work and its columns.
private struct BoxTable: Identifiable {
    let id: String
    let title: String
    let columns: [LineColumn]
    let rows: [GameSheet.Player]

    static func tables(for players: [GameSheet.Player]) -> [BoxTable] {
        var tables: [BoxTable] = []
        var listed = Set<Int>()
        func add(_ group: StatGroup) {
            let sort = group.defaultSort
            let rows = players.filter { group.includes($0.line) }.sorted { a, b in
                let first = sort.value(a.line) ?? 0, second = sort.value(b.line) ?? 0
                return first == second ? a.id < b.id : first > second
            }
            guard !rows.isEmpty else { return }
            rows.forEach { listed.insert($0.id) }
            tables.append(BoxTable(id: group.rawValue, title: group.label, columns: LineColumn.box(group), rows: rows))
        }
        [StatGroup.passing, .rushing, .receiving].forEach(add)
        let linemen = players.filter { player in
            guard let position = player.position, [Position.ot, .og, .c].contains(position) else { return false }
            return player.line.snaps > 0
        }.sorted { a, b in a.line.snaps == b.line.snaps ? a.id < b.id : a.line.snaps > b.line.snaps }
        if !linemen.isEmpty {
            linemen.forEach { listed.insert($0.id) }
            tables.append(BoxTable(id: "blocking", title: "Pass protection",
                                   columns: [.passSnaps, .passBlocks, .sacksAllowed], rows: linemen))
        }
        [StatGroup.defense, .kicking, .punting, .returns].forEach(add)
        let others = players.filter { !listed.contains($0.id) && $0.line.snaps > 0 }
            .sorted { a, b in a.line.snaps == b.line.snaps ? a.id < b.id : a.line.snaps > b.line.snaps }
        if !others.isEmpty {
            tables.append(BoxTable(id: "others", title: "Also played", columns: [.snaps], rows: others))
        }
        return tables
    }
}

private struct BoxRows: View {
    let sheet: GameSheet
    let career: Career
    @Binding var away: Bool
    let open: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let players = away ? sheet.away : sheet.home
        let showsTable = typeSize < .xxLarge
        Section {
            Picker("Club", selection: $away) {
                Text(verbatim: career.clubs[sheet.awayID].name).tag(true)
                Text(verbatim: career.clubs[sheet.homeID].name).tag(false)
            }
            .pickerStyle(.segmented).accessibilityIdentifier("box-club")
        }
        if players.isEmpty {
            Section {
                ContentUnavailableView("Box score unavailable", systemImage: "list.bullet")
            }
        }
        ForEach(BoxTable.tables(for: players)) { table in
            Section {
                LineTableHeader(title: table.title, columns: table.columns, showsTable: showsTable)
                ForEach(table.rows) { player in
                    Button { open(player.id) } label: {
                        BoxPlayerRow(player: player, person: sheet.person(player.id, in: career),
                                     columns: table.columns, showsTable: showsTable)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("box-player-\(player.id)")
                }
            }
        }
        if !players.isEmpty {
            Section {
                HStack(spacing: 6) {
                    SmallRatingChip(range: "84")
                    Text("Your player").font(.caption).foregroundStyle(Color.secondary)
                    Spacer().frame(width: 10)
                    SmallRatingChip(range: "78–82")
                    Text("Staff read").font(.caption).foregroundStyle(Color.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("A filled number is your player's rating. A dashed range is your staff's read.")
            }
        }
    }
}

/// The heading row of a figure table: the table's name, then a short label over each column.
struct LineTableHeader: View {
    let title: String
    let columns: [LineColumn]
    let showsTable: Bool
    @ScaledMetric(relativeTo: .caption) private var columnWidth: CGFloat = 38

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: title.uppercased()).font(.caption.weight(.bold)).foregroundStyle(Color.primary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if showsTable {
                ForEach(columns) { column in
                    Text(verbatim: column.id).font(.caption2.weight(.semibold)).foregroundStyle(Color.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: columnWidth, alignment: .trailing)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}

/// A player's line in a box score table: face, name, the club's overall for him, then the table's columns.
private struct BoxPlayerRow: View {
    let player: GameSheet.Player
    let person: BroadcastPerson
    let columns: [LineColumn]
    let showsTable: Bool
    @ScaledMetric(relativeTo: .caption) private var columnWidth: CGFloat = 38

    private var shortName: String {
        let parts = player.name.split(separator: " ")
        guard parts.count > 1, let initial = parts[0].first else { return player.name }
        return "\(initial). " + parts.dropFirst().joined(separator: " ")
    }

    var body: some View {
        Group {
            if showsTable {
                HStack(spacing: 6) {
                    PlayerPortraitView(portrait: person.portrait).frame(width: 28, height: 31)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    Text(verbatim: shortName).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                        .lineLimit(1).minimumScaleFactor(0.75).opensPlayerFile(.player(player.id))
                    if let range = person.range { SmallRatingChip(range: range) }
                    Spacer(minLength: 0)
                    ForEach(columns) { column in
                        Text(verbatim: column.text(player.line)).font(.footnote).monospacedDigit()
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
                            .frame(width: columnWidth, alignment: .trailing)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(verbatim: player.name).font(.headline).foregroundStyle(Color.primary)
                            .opensPlayerFile(.player(player.id))
                        if let range = person.range { RatingChip(range: range) }
                    }
                    Text(verbatim: columns.map { "\($0.id) \($0.text(player.line))" }.joined(separator: "\u{00A0}· "))
                        .font(.subheadline).foregroundStyle(Color.primary)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [
            [player.position?.rawValue, player.name].compactMap { $0 }.joined(separator: " · "),
            person.range.map { "\($0) overall" },
            player.line.headline(at: player.position)
        ].compactMap { $0 }.joined(separator: ", ")))
    }
}

// MARK: - Film

private struct FilmRows: View {
    let sheet: GameSheet
    let career: Career
    @Binding var highlights: Bool

    var body: some View {
        let shown = sheet.plays.filter { !sheet.completeFilm || !highlights || $0.isHighlight }
        Section {
            if sheet.completeFilm {
                Picker("Film", selection: $highlights) {
                    Text("Highlights").tag(true)
                    Text("All plays").tag(false)
                }
                .pickerStyle(.segmented).accessibilityIdentifier("game-day-film")
            }
            ForEach(shown) { play in
                SnapRow(play: play, club: career.clubs[play.filmClubID].name, film: sheet.film(play, in: career),
                        face: play.featuredIDs.first.map { sheet.person($0, in: career) })
            }
        } header: {
            if !sheet.completeFilm { Text("Key plays") }
        }
    }
}

// MARK: - One player's game

/// One player's game: his line as figures, his game log and file, and his snaps.
struct PlayerGameRoom: View {
    let sheet: GameSheet
    let career: Career
    let playerID: Int
    /// False where the result may not be out yet, such as the live view.
    let showsResult: Bool
    @State private var sacksOnly = false

    var body: some View {
        let player = sheet.people[playerID]
        let person = sheet.person(playerID, in: career)
        List {
            Section {
                HStack(spacing: 12) {
                    PlayerPortraitView(portrait: person.portrait).frame(width: 54, height: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: person.name).font(.system(.title3, design: .serif).bold())
                            .lineLimit(1).minimumScaleFactor(0.7).opensPlayerFile(.player(playerID))
                        Text(verbatim: [person.position, person.affiliation].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                        Text(verbatim: showsResult && player != nil ? sheet.result(for: player?.club ?? sheet.homeID, in: career) : sheet.heading)
                            .font(.caption.weight(.semibold)).monospacedDigit()
                        if let player {
                            Text(verbatim: player.line.headline(at: player.position)).font(.subheadline.weight(.semibold))
                                .accessibilityIdentifier("individual-game-line")
                        }
                    }
                    Spacer(minLength: 0)
                    if let range = person.range { RatingChip(range: range) }
                }
            }
            if let player {
                Section("Game line") {
                    StatLineTables(line: player.line, position: player.position, rowName: "Game")
                    let facts = player.line.supportingFacts(at: player.position)
                    if !facts.isEmpty {
                        DisclosureGroup("Full box score") {
                            ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in Text(fact) }
                        }
                    }
                }
            }
            if let athlete = player?.athlete {
                Section {
                    NavigationLink("Game log") {
                        PlayerGameLogRoom(game: career, source: .athlete(athlete, season: sheet.year))
                    }
                    .accessibilityIdentifier("player-game-log")
                    NavigationLink("Player file") {
                        AthleteCard(athlete: athlete, line: career.statistics[athlete.id])
                    }
                    .accessibilityIdentifier("player-game-file")
                }
            }
            if let game = sheet.record {
                snaps(in: game)
            } else if let recorded = sheet.sackPlays {
                let allowed = recorded.filter { $0.sackAllowedBy == playerID }
                if !allowed.isEmpty {
                    Section("Sacks allowed") {
                        ForEach(allowed) { play in snap(play, focus: .sacks) }
                    }
                }
            }
        }
        .navigationTitle(person.name).playerFiles()
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func snaps(in game: GameRecord) -> some View {
        let line = game.players[playerID]
        let sacksAllowed = (line?.sacksAllowed ?? 0) > 0
        let hasSacks = sacksAllowed || (line?.sacksTaken ?? 0) > 0
        Section("Snaps") {
            if hasSacks {
                Picker("Player film", selection: $sacksOnly) {
                    Text("All snaps").tag(false)
                    Text(sacksAllowed ? "Sacks allowed" : "Sacks taken").tag(true)
                }
                .pickerStyle(.segmented)
            }
            if sacksOnly && hasSacks {
                ForEach(game.events.filter { sacksAllowed ? $0.sackAllowedBy == playerID : $0.isSackTaken(by: playerID) }) { play in
                    snap(play, focus: .sacks)
                }
            } else {
                ForEach(game.snaps(for: playerID)) { item in
                    if let attempt = item.conversion {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: "\(attempt.result) · \(attempt.role)").font(.subheadline.weight(.semibold))
                            Text(verbatim: "\(item.clock) · \(career.clubs[attempt.participantClub].name)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } else {
                        snap(item.play, focus: nil)
                    }
                }
            }
        }
    }

    private func snap(_ play: PlayEvent, focus: BoxStat?) -> some View {
        SnapRow(play: play, club: career.clubs[play.filmClubID].name, film: sheet.film(play, focus: focus, in: career),
                face: play.featuredIDs.first.map { sheet.person($0, in: career) })
    }
}
