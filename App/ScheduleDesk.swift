import SwiftUI

private struct SeasonScheduleArchive {
    var films: [Int: FilmEntry] = [:]
    var boxes: [Int: PlayoffGameBook] = [:]
}

private extension LeagueHistoryReader {
    func scheduleArchive(in career: Career) -> SeasonScheduleArchive? {
        var archive = SeasonScheduleArchive()
        for film in career.filmArchive ?? [] {
            guard !Task.isCancelled else { return nil }
            if film.year == career.year { archive.films[film.fixture] = film }
        }
        for box in career.otherPlayoffBooks ?? [] {
            guard !Task.isCancelled else { return nil }
            if box.year == career.year { archive.boxes[box.fixture] = box }
        }
        return archive
    }
}

/// The season schedule (#495): the GM's club week by week, or the whole league one week at a time.
struct ScheduleDesk: View {
    enum Scope: String, CaseIterable { case mine = "My club", league = "League" }

    private struct Request: Equatable {
        let career: UUID
        let year, week, films, boxes: Int
    }

    let career: Career
    @State private var scope = Scope.mine
    @State private var selected = 1
    @State private var loaded: (request: Request, archive: SeasonScheduleArchive)?

    var body: some View {
        let request = Request(career: career.id, year: career.year, week: career.week,
                              films: career.filmArchive?.count ?? 0, boxes: career.otherPlayoffBooks?.count ?? 0)
        let archive = loaded.flatMap { $0.request == request ? $0.archive : nil }
        let table = Standings.table(career.schedule)
        ScrollView {
            VStack(spacing: 10) {
                if career.userClub != nil {
                    Picker("Schedule", selection: $scope) {
                        ForEach(Scope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("schedule-scope")
                }
                if let club = career.userClub, scope == .mine {
                    mine(club, table: table, archive: archive)
                } else {
                    league(table: table, archive: archive)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Season schedule").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { selected = min(22, career.week) }
        .task(id: request) {
            guard loaded?.request != request,
                  let archive = await LeagueHistoryReader.shared.scheduleArchive(in: career),
                  !Task.isCancelled else { return }
            loaded = (request, archive)
        }
    }

    // MARK: My club

    @ViewBuilder private func mine(_ club: Int, table: [TeamStanding], archive: SeasonScheduleArchive?) -> some View {
        let splits = career.scheduleSplits(of: club)
        let bye = career.byeWeek(of: club)
        let games = career.schedule.filter { $0.includes(club) }.sorted { ($0.week, $0.id) < ($1.week, $1.id) }
        HStack(spacing: 8) {
            OfficeTile(value: splits.overall.label, label: "Record")
            OfficeTile(value: splits.home.label, label: "Home")
            OfficeTile(value: splits.division.label, label: "Division")
            OfficeTile(value: splits.remainingOpponentShare.map { String(format: "%.3f", $0).replacingOccurrences(of: "0.", with: ".") } ?? "\(splits.gamesLeft) left",
                       label: splits.remainingOpponentShare == nil ? "To play" : "Opponents left")
        }
        let firstAfterBye = bye.flatMap { week in games.first { $0.week > week }?.id }
        VStack(spacing: 0) {
            DeskColumns(leading: "Wk   Opponent", trailing: [("Rec", 44), ("Roof", 38), ("Result", 70)])
            ForEach(games) { fixture in
                if let bye, fixture.id == firstAfterBye { byeRow(bye) }
                gameRow(fixture, club: club, table: table, archive: archive)
                Divider()
            }
            if let bye, firstAfterBye == nil { byeRow(bye) }
        }
        DeskFootnote(text: "DIV is a division game. A final opens its film. A game ahead opens the matchup brief.")
    }

    @ViewBuilder private func gameRow(_ fixture: Fixture, club: Int, table: [TeamStanding],
                                      archive: SeasonScheduleArchive?) -> some View {
        let rival = fixture.home == club ? fixture.away : fixture.home
        let row = FixtureLine(career: career, fixture: fixture, club: club, rivalRecord: table[rival].label,
                              roof: true, next: !fixture.played && fixture.week == career.week)
        Group {
            if let film = archive?.films[fixture.id] {
                NavigationLink { ArchivedGameRoom(game: career, entry: film) } label: { row }
            } else if !fixture.played {
                NavigationLink { MatchupDesk(game: career, club: club, opponent: rival) } label: { row }
            } else {
                row
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("schedule-game-\(fixture.week)")
    }

    private func byeRow(_ week: Int) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(verbatim: String(week)).font(.footnote).monospacedDigit().frame(width: 22, alignment: .leading)
                Text("Bye week").font(.subheadline.weight(.semibold))
                Spacer()
            }
            .foregroundStyle(Color.secondary)
            .padding(.horizontal, 6).frame(minHeight: 36)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "Week \(week), bye"))
            Divider()
        }
    }

    // MARK: League

    private static func chip(_ week: Int) -> String {
        switch week {
        case 19: return "WC"
        case 20: return "DIV"
        case 21: return "CONF"
        case 22: return "FINAL"
        default: return String(week)
        }
    }

    @ViewBuilder private func league(table: [TeamStanding], archive: SeasonScheduleArchive?) -> some View {
        let weeks = Set(career.schedule.map(\.week)).union([min(22, career.week)]).sorted()
        let fields = selected >= 19 ? (0..<2).map { PlayoffPicture(schedule: career.schedule, conference: $0) } : []
        let fixtures = career.schedule.filter { $0.week == selected }.sorted { $0.id < $1.id }
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(weeks, id: \.self) { week in
                        Button { selected = week } label: {
                            Text(verbatim: Self.chip(week)).font(.footnote.weight(.bold)).monospacedDigit()
                                .foregroundStyle(week == selected ? Palette.prominentLabel : Color.primary)
                                .padding(.horizontal, 8).frame(minWidth: 44, minHeight: 44)
                                .background(week == selected ? Palette.primaryFill : Color(uiColor: .tertiarySystemFill),
                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .id(week)
                        .accessibilityLabel(Text(verbatim: Career.weekName(week)))
                        .accessibilityAddTraits(week == selected ? .isSelected : [])
                    }
                }
            }
            .onAppear { proxy.scrollTo(min(22, career.week), anchor: .center) }
        }
        DeskHeading(title: "\(Career.weekName(selected)) · \(fixtures.count) \(fixtures.count == 1 ? "game" : "games")")
        if let id = career.userClub, !fixtures.contains(where: { $0.includes(id) }) {
            DeskCard {
                Text(verbatim: selected <= 18 ? "\(career.clubs[id].name) · Bye week"
                     : fields[id / 16].status(for: id, entering: selected, name: { career.clubs[$0].name }))
                    .font(.subheadline).foregroundStyle(Color.primary)
            }
        }
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(fixtures) { fixture in
                // A tile that opens its game carries an arrow (#520).
                let opens = archive?.films[fixture.id] != nil
                    || (fixture.week > 18 && fixture.played && archive?.boxes[fixture.id] != nil)
                    || (!fixture.played && (career.userClub.map(fixture.includes) ?? false))
                let tile = ScoreTile(career: career, fixture: fixture, table: table,
                                     awayName: name(fixture.away, fields), homeName: name(fixture.home, fields),
                                     highlighted: career.userClub.map(fixture.includes) ?? false, linked: opens)
                Group {
                    if let film = archive?.films[fixture.id] {
                        NavigationLink { ArchivedGameRoom(game: career, entry: film) } label: { tile }
                            .accessibilityIdentifier("schedule-film-\(fixture.id)")
                    } else if fixture.week > 18, fixture.played, let saved = archive?.boxes[fixture.id] {
                        NavigationLink { ArchivedBoxDestination(game: career, entry: saved, saved: saved.book) } label: { tile }
                            .accessibilityIdentifier("schedule-box-\(fixture.id)")
                    } else if !fixture.played, let user = career.userClub, fixture.includes(user) {
                        NavigationLink {
                            MatchupDesk(game: career, club: user, opponent: fixture.home == user ? fixture.away : fixture.home)
                        } label: { tile }
                    } else {
                        tile
                    }
                }
                .buttonStyle(.plain)
            }
        }
        DeskFootnote(text: "The away club is on top. Before a game each club shows its record. A tile with an arrow opens that game.")
    }

    private func name(_ club: Int, _ fields: [PlayoffPicture]) -> String {
        fields.isEmpty ? career.clubs[club].name : fields[club / 16].seededName(club) { career.clubs[$0].name }
    }
}

/// A game's score as the door to that game (#520): the film and box score once it is played, the matchup brief
/// for the GM's own coming game. Any other game stays plain, so only what opens looks like a link.
struct FixtureLink<Content: View>: View {
    let career: Career
    let fixture: Fixture
    @ViewBuilder let content: () -> Content

    /// Whether a tap on this game goes anywhere, for the arrow a linked score carries.
    static func opens(_ fixture: Fixture, in career: Career) -> Bool {
        if career.archivedGame(for: fixture) != nil { return true }
        if fixture.week > 18, fixture.played, career.opposingPlayoffBook(year: career.year, fixture: fixture.id) != nil { return true }
        if !fixture.played, let user = career.userClub, fixture.includes(user) { return true }
        return false
    }

    var body: some View {
        Group {
            if let film = career.archivedGame(for: fixture) {
                NavigationLink { ArchivedGameRoom(game: career, entry: film) } label: { content() }
            } else if fixture.week > 18, fixture.played,
                      let saved = career.opposingPlayoffBook(year: career.year, fixture: fixture.id) {
                NavigationLink { ArchivedBoxDestination(game: career, entry: saved, saved: saved.book) } label: { content() }
            } else if !fixture.played, let user = career.userClub, fixture.includes(user) {
                NavigationLink {
                    MatchupDesk(game: career, club: user, opponent: fixture.home == user ? fixture.away : fixture.home)
                } label: { content() }
            } else {
                content()
            }
        }
        .buttonStyle(.plain)
    }
}

/// A small arrow on a score that opens its game.
struct FixtureArrow: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Color.secondary)
            .accessibilityHidden(true)
    }
}

/// One league game as a tile: the away club over the home club, with the score or each club's record.
private struct ScoreTile: View {
    let career: Career
    let fixture: Fixture
    let table: [TeamStanding]
    let awayName, homeName: String
    let highlighted: Bool
    /// True when the tile opens its game: it then carries an arrow.
    var linked = false

    var body: some View {
        HStack(spacing: 4) {
            VStack(spacing: 4) {
                line(fixture.away, name: awayName, points: fixture.awayScore, won: fixture.winner == fixture.away)
                line(fixture.home, name: homeName, points: fixture.homeScore, won: fixture.winner == fixture.home)
            }
            if linked { FixtureArrow() }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(highlighted ? Color.accentColor.opacity(0.16) : Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(awayName) at \(homeName)"))
        .accessibilityValue(Text(verbatim: spoken))
    }

    private var spoken: String {
        if let away = fixture.awayScore, let home = fixture.homeScore { return "\(away) to \(home)" }
        return fixture.week <= 18 ? "\(table[fixture.away].label), \(table[fixture.home].label)" : "Not played"
    }

    private func line(_ club: Int, name: String, points: Int?, won: Bool) -> some View {
        HStack(spacing: 6) {
            ClubCrest(club: club).frame(width: 18, height: 18)
            Text(verbatim: name).font(.footnote.weight(won ? .bold : .regular)).foregroundStyle(Color.primary)
                .lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 2)
            Text(verbatim: points.map(String.init) ?? (fixture.week <= 18 ? table[club].label : ""))
                .font(.footnote.weight(won ? .bold : .regular)).monospacedDigit()
                .foregroundStyle(points == nil || won ? (points == nil ? Color.secondary : Color.primary) : Color.secondary)
        }
    }
}
