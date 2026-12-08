import SwiftUI

// The League tab (#484): standings, the playoff race, leaders and season stats on one screen, in the look of
// the live game view (#479) and the office desk (#481). Stats pages show names alone, without overalls.

/// Tones for results and the playoff line, readable on a card in either appearance.
extension Palette {
    /// A game result's color in a form strip, on the page or on the club green.
    static func formResult(_ result: ClubForm.Result, onGreen: Bool) -> Color {
        switch result {
        case .win: onGreen ? lime : gain
        case .loss: onGreen ? alertOnGreen : alert
        case .tie: onGreen ? Color.white.opacity(0.7) : Color.secondary
        }
    }
}

/// A rounded card on the grouped background.
struct LeagueCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(.horizontal, 6).padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

extension Career {
    /// The last word of a club's name, for table rows too narrow for the whole of it.
    func clubNickname(_ club: Int) -> String {
        guard clubs.indices.contains(club) else { return "" }
        return clubs[club].name.split(separator: " ").last.map(String.init) ?? clubs[club].name
    }
}

private struct ConferencePicker: View {
    @Binding var conference: Int

    var body: some View {
        Picker("Conference", selection: $conference) {
            Text("Continental").tag(0)
            Text("Federation").tag(1)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("league-conference")
    }
}

struct LeagueRoom: View {
    enum Board: String, CaseIterable, Identifiable {
        case standings = "Standings", playoffs = "Playoffs", leaders = "Leaders", stats = "Stats"
        var id: String { rawValue }
    }

    let career: Career
    private let statYears: [Int]
    @State private var board = Board.standings
    @State private var conference: Int
    @State private var statGroup = StatGroup.passing
    @State private var statSort = StatColumn.passYards
    @State private var statAscending = false

    init(career: Career) {
        self.career = career
        statYears = career.statSeasons
        _conference = State(initialValue: (career.userClub ?? 0) / 16)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("League view", selection: $board) {
                    ForEach(Board.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("league-board")
                switch board {
                case .standings:
                    LeagueStandingsBoard(career: career, conference: $conference)
                case .playoffs:
                    LeaguePlayoffBoard(career: career, conference: $conference)
                case .leaders:
                    LeagueLeadersBoard(game: career, season: statYears.first ?? career.year) { category in
                        statGroup = category.group
                        statSort = category.column
                        statAscending = category.column.lowerIsBetter
                        board = .stats
                    }
                case .stats:
                    LeagueStatsBoard(game: career, years: statYears, group: $statGroup, sort: $statSort,
                                     ascending: $statAscending)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("League").playerFiles()
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                NavigationLink("Schedule") { SeasonScheduleRoom(career: career) }
                    .accessibilityLabel("Season schedule")
                NavigationLink("History") { LeagueHistoryRoom() }
                    .accessibilityLabel("League history")
            }
        }
    }
}

// MARK: - Standings

/// The latest week's results, the GM's game first. Before any result, the coming week's games.
private struct LeagueScoreStrip: View {
    let career: Career

    var body: some View {
        let current = min(22, career.week)
        let played = career.schedule.filter { $0.played && $0.week <= current }.map(\.week).max()
        let week = played ?? current
        let own = career.userClub ?? -1
        let games = career.schedule.filter { $0.week == week }
            .sorted { ($0.includes(own) ? 0 : 1, $0.id) < ($1.includes(own) ? 0 : 1, $1.id) }
        if !games.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "\(Career.weekName(week)) \(played == nil ? "games" : "scores")".uppercased())
                    .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                    .accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(games) { game in
                            chip(game, own: game.includes(own))
                        }
                    }
                }
            }
        }
    }

    private func chip(_ game: Fixture, own: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(spacing: 3) {
            side(game.away, points: game.awayScore, won: game.winner == game.away, played: game.played)
            side(game.home, points: game.homeScore, won: game.winner == game.home, played: game.played)
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .frame(width: 132)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
        .overlay { if own { shape.strokeBorder(Color.accentColor, lineWidth: 1.5) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken(game)))
    }

    private func side(_ club: Int, points: Int?, won: Bool, played: Bool) -> some View {
        HStack(spacing: 5) {
            ClubCrest(club: club).frame(width: 16, height: 16)
            Text(verbatim: career.clubNickname(club)).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 2)
            if let points { Text(verbatim: String(points)).monospacedDigit() }
        }
        .font(.caption.weight(won ? .bold : .regular))
        .foregroundStyle(won || !played ? Color.primary : Color.secondary)
    }

    private func spoken(_ game: Fixture) -> String {
        let away = career.clubs[game.away].name, home = career.clubs[game.home].name
        guard let awayPoints = game.awayScore, let homePoints = game.homeScore else { return "\(away) at \(home)" }
        return "\(away) \(awayPoints), \(home) \(homePoints)"
    }
}

/// One club's line in a standings table. On the GM's club the row turns club green.
private struct LeagueStandingRow: View {
    struct Cell {
        let text: String
        let width: CGFloat
        var strong = false
        var tone: Color? = nil
    }

    let club: Int
    let name: String
    let seed: Int?
    let own: Bool
    let cells: [Cell]
    /// The last five results, on the record columns.
    var form: [ClubForm.Result]? = nil
    /// Point difference as a share of the league's largest, from -1 to 1, on the points columns.
    var difference: Double? = nil
    let scale: CGFloat

    var body: some View {
        HStack(spacing: 5) {
            Text(verbatim: seed.map(String.init) ?? "")
                .font(.caption2.weight(.bold))
                .foregroundStyle(own ? Palette.lime : Color.accentColor)
                .frame(width: 14 * scale)
            ClubCrest(club: club).frame(width: 22, height: 22)
            Text(verbatim: name).font(.subheadline.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                Text(verbatim: cell.text)
                    .fontWeight(cell.strong ? .bold : .regular)
                    .foregroundStyle(cell.tone ?? (own ? Color.white : Color.primary))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: cell.width * scale, alignment: .trailing)
            }
            if let form {
                HStack(spacing: 2) {
                    ForEach(Array(form.enumerated()), id: \.offset) { _, result in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(Palette.formResult(result, onGreen: own))
                            .frame(width: 5, height: 14)
                    }
                }
                .frame(width: 34 * scale, alignment: .trailing)
            }
            if let difference {
                LeagueDifferenceBar(share: difference, onGreen: own).frame(width: 36 * scale, height: 8)
            }
        }
        .font(.caption).monospacedDigit()
        .foregroundStyle(own ? Color.white : Color.primary)
        .padding(.horizontal, 6)
        .frame(minHeight: 44)
        .background(own ? Palette.clubGreen : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// A bar that grows right from the middle for a positive difference and left for a negative one.
private struct LeagueDifferenceBar: View {
    let share: Double
    let onGreen: Bool

    var body: some View {
        GeometryReader { geometry in
            let half = geometry.size.width / 2
            let track = onGreen ? Color.white.opacity(0.18) : Color(uiColor: .tertiarySystemFill)
            let length = half * CGFloat(min(1, abs(share)))
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule()
                    .fill(share < 0 ? Palette.formResult(.loss, onGreen: onGreen) : Palette.formResult(.win, onGreen: onGreen))
                    .frame(width: max(0, length))
                    .offset(x: share < 0 ? half - length : half)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct LeaguePlayoffLine: View {
    var body: some View {
        HStack(spacing: 6) {
            Rectangle().fill(Palette.marker).frame(height: 1.5)
            Text("PLAYOFF LINE").font(.caption2.weight(.bold)).foregroundStyle(Palette.marker).fixedSize()
            Rectangle().fill(Palette.marker).frame(height: 1.5)
        }
        .padding(.horizontal, 6).padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Playoff line")
    }
}

struct LeagueStandingsBoard: View {
    let career: Career
    @Binding var conference: Int
    @AppStorage("leagueStandingsByConference") private var byConference = false
    @AppStorage("leagueStandingsPoints") private var showsPoints = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1

    init(career: Career, conference: Binding<Int>) {
        self.career = career
        _conference = conference
    }

    private var showsTable: Bool { typeSize < .xxLarge }

    var body: some View {
        let table = Standings.table(career.schedule)
        let forms = Standings.forms(career.schedule)
        let field = PlayoffPicture(schedule: career.schedule, conference: conference)
        let seeds = field.hasResults ? field.seeds : []
        let largest = max(1, table.map { abs($0.pointsFor - $0.pointsAgainst) }.max() ?? 1)
        VStack(alignment: .leading, spacing: 12) {
            LeagueScoreStrip(career: career)
            ConferencePicker(conference: $conference)
            HStack(spacing: 8) {
                Picker("Group by", selection: $byConference) {
                    Text("Division").tag(false)
                    Text("Conference").tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("league-standings-grouping")
                if showsTable {
                    Picker("Columns", selection: $showsPoints) {
                        Text("Record").tag(false)
                        Text("Points").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("league-standings-columns")
                }
            }
            if byConference {
                LeagueCard {
                    header(field.conferenceName)
                    ForEach(Array(field.order.enumerated()), id: \.element) { index, club in
                        if index == 7, field.hasResults { LeaguePlayoffLine() }
                        row(table[club], form: forms[club], seeds: seeds, largest: largest)
                    }
                }
            } else {
                ForEach(0..<4, id: \.self) { division in
                    let clubs = Standings.ranked(table.filter { $0.id / 4 == conference * 4 + division }, table: table)
                    LeagueCard {
                        header(["North", "East", "South", "West"][division])
                        ForEach(clubs) { standing in
                            row(standing, form: forms[standing.id], seeds: seeds, largest: largest)
                        }
                    }
                }
            }
            Text("The number before a club is its playoff seed today. Tap a club for its report.")
                .font(.caption).foregroundStyle(Color.secondary)
        }
    }

    @ViewBuilder private func header(_ title: String) -> some View {
        HStack(spacing: 5) {
            Text(verbatim: title.uppercased()).foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if showsTable {
                let labels: [(String, CGFloat)] = showsPoints
                    ? [("W-L", 40), ("PF", 30), ("PA", 30), ("DIFF", 36), ("", 36)]
                    : [("W-L", 40), ("DIV", 30), ("CONF", 34), ("STRK", 30), ("L5", 34)]
                ForEach(Array(labels.enumerated()), id: \.offset) { _, label in
                    Text(verbatim: label.0).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: label.1 * scale, alignment: .trailing)
                        .accessibilityHidden(true)
                }
            }
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(Color.secondary)
        .padding(.horizontal, 6).padding(.bottom, 4)
    }

    private func row(_ standing: TeamStanding, form: ClubForm, seeds: [Int], largest: Int) -> some View {
        let club = standing.id
        let own = club == career.userClub
        let seed = seeds.firstIndex(of: club).map { $0 + 1 }
        let difference = standing.pointsFor - standing.pointsAgainst
        let streak = form.streak
        return NavigationLink {
            ClubReportRoom(career: career, club: club)
        } label: {
            Group {
            if showsTable {
                if showsPoints {
                    LeagueStandingRow(club: club, name: career.clubNickname(club), seed: seed, own: own, cells: [
                        .init(text: standing.label, width: 40, strong: true),
                        .init(text: String(standing.pointsFor), width: 30),
                        .init(text: String(standing.pointsAgainst), width: 30),
                        .init(text: difference > 0 ? "+\(difference)" : String(difference), width: 36, strong: true,
                              tone: Palette.formResult(difference < 0 ? .loss : .win, onGreen: own)),
                    ], difference: Double(difference) / Double(largest), scale: scale)
                } else {
                    LeagueStandingRow(club: club, name: career.clubNickname(club), seed: seed, own: own, cells: [
                        .init(text: standing.label, width: 40, strong: true),
                        .init(text: form.division.label, width: 30),
                        .init(text: form.conference.label, width: 34),
                        .init(text: form.streakLabel ?? SeasonStatLabels.none, width: 30,
                              tone: streak.map { Palette.formResult($0.result, onGreen: own) }),
                    ], form: form.lastFive, scale: scale)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        ClubCrest(club: club).frame(width: 24, height: 24)
                        Text(verbatim: (seed.map { "\($0). " } ?? "") + career.clubs[club].name)
                            .font(.subheadline.weight(.semibold))
                    }
                    Text(verbatim: "Record \(standing.label) · Division \(form.division.label) · Conference \(form.conference.label)")
                    Text(verbatim: "\(standing.pointsFor) points for · \(standing.pointsAgainst) against · Streak \(form.streakLabel ?? "none")")
                }
                .font(.caption)
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 6).padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken(standing, form: form, seed: seed)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("standings-club-\(club)")
    }

    private func spoken(_ standing: TeamStanding, form: ClubForm, seed: Int?) -> String {
        var parts = [career.clubs[standing.id].name]
        if let seed { parts.append("Seed \(seed)") }
        parts.append("Wins \(standing.wins), losses \(standing.losses), ties \(standing.ties)")
        parts.append("Division \(form.division.wins) and \(form.division.losses), conference \(form.conference.wins) and \(form.conference.losses)")
        parts.append("\(standing.pointsFor) points for, \(standing.pointsAgainst) points against")
        if let streak = form.streak {
            let word = streak.result == .win ? "Won" : (streak.result == .loss ? "Lost" : "Tied")
            parts.append("\(word) \(streak.count) in a row")
        } else {
            parts.append("No games played")
        }
        return parts.joined(separator: ". ") + "."
    }
}

enum SeasonStatLabels {
    /// What an empty figure shows, as the stat tables do.
    static let none = "\u{2013}"
}

// MARK: - Playoffs

/// A club's wins, the games it has left and where the seventh seed stands, on one bar.
private struct LeagueReachBar: View {
    let have, reach: Double
    let line: Double?
    let tone: Color
    let onGreen: Bool

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(onGreen ? Color.white.opacity(0.15) : Color(uiColor: .tertiarySystemFill))
                    .frame(height: 8)
                Capsule().fill(onGreen ? Color.white.opacity(0.4) : Color.secondary.opacity(0.45))
                    .frame(width: width * CGFloat(min(1, max(0, reach))), height: 8)
                Capsule().fill(tone)
                    .frame(width: width * CGFloat(min(1, max(0, have))), height: 8)
                if let line {
                    Rectangle().fill(onGreen ? Color.white : Palette.marker)
                        .frame(width: 2, height: 14)
                        .offset(x: width * CGFloat(min(1, max(0, line))) - 1)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

struct LeaguePlayoffBoard: View {
    let career: Career
    @Binding var conference: Int
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1

    init(career: Career, conference: Binding<Int>) {
        self.career = career
        _conference = conference
    }

    private var showsTable: Bool { typeSize < .xxLarge }

    var body: some View {
        let field = PlayoffPicture(schedule: career.schedule, conference: conference)
        VStack(alignment: .leading, spacing: 12) {
            ConferencePicker(conference: $conference)
            if !field.hasResults {
                Text("The race opens after the first regular-season results.")
                    .font(.subheadline).foregroundStyle(Color.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                let games = career.schedule.filter { $0.week > 18 && ($0.home / 16 == conference || $0.away / 16 == conference) }
                    .sorted { ($0.week, $0.id) < ($1.week, $1.id) }
                // Once a playoff game is played the card follows the rounds (#513). Before that it is the field.
                if field.isFinal, games.contains(where: \.played) { rounds(field, games: games) } else { bracket(field) }
                raceCard(field)
                if let club = career.userClub, club / 16 == conference,
                   let tie = field.tieNote(for: club, name: { career.clubs[$0].name }) {
                    Text(verbatim: tie).font(.caption).foregroundStyle(Color.secondary)
                }
            }
        }
    }

    // The field as it would be seeded now: the first seed's bye and the three wild-card games.
    @ViewBuilder private func bracket(_ field: PlayoffPicture) -> some View {
        let seeds = field.seeds
        if seeds.count == 7 {
            VStack(alignment: .leading, spacing: 6) {
                Text(field.isFinal ? "PLAYOFF FIELD" : "IF THE SEASON ENDED TODAY")
                    .font(.caption2.weight(.bold)).foregroundStyle(Color.white.opacity(0.78))
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 8) {
                    seedNumber(1)
                    ClubCrest(club: seeds[0]).frame(width: 26, height: 26)
                    Text(verbatim: career.clubs[seeds[0]].name).font(.system(.headline, design: .serif))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    Text(verbatim: field.record(for: seeds[0])).font(.subheadline.weight(.bold)).monospacedDigit()
                    Text("BYE").font(.caption2.weight(.bold)).foregroundStyle(Palette.clubGreen)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Palette.lime, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "Seed 1, \(career.clubs[seeds[0]].name), \(field.record(for: seeds[0])), bye"))
                ForEach([1, 2, 3], id: \.self) { high in
                    let pair = (high: high, low: 7 - high)
                    Rectangle().fill(Color.white.opacity(0.2)).frame(height: 1)
                    HStack(spacing: 6) {
                        HStack(spacing: 5) {
                            seedNumber(pair.high + 1)
                            ClubCrest(club: seeds[pair.high]).frame(width: 20, height: 20)
                            Text(verbatim: career.clubNickname(seeds[pair.high])).fontWeight(.semibold)
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Spacer(minLength: 2)
                            Text(verbatim: field.record(for: seeds[pair.high])).foregroundStyle(Color.white.opacity(0.78))
                        }
                        .frame(maxWidth: .infinity)
                        Text("v").font(.caption2).foregroundStyle(Color.white.opacity(0.78))
                        HStack(spacing: 5) {
                            Text(verbatim: field.record(for: seeds[pair.low])).foregroundStyle(Color.white.opacity(0.78))
                            Spacer(minLength: 2)
                            Text(verbatim: career.clubNickname(seeds[pair.low])).fontWeight(.semibold)
                                .lineLimit(1).minimumScaleFactor(0.7)
                            ClubCrest(club: seeds[pair.low]).frame(width: 20, height: 20)
                            seedNumber(pair.low + 1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .font(.footnote).monospacedDigit()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "Seed \(pair.high + 1) \(career.clubs[seeds[pair.high]].name) hosts seed \(pair.low + 1) \(career.clubs[seeds[pair.low]].name)"))
                }
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.clubGreen, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    /// The playoffs round by round: each game with its seeds, the score once played, and the winner in lime.
    /// The championship shows under both conferences.
    private func rounds(_ field: PlayoffPicture, games: [Fixture]) -> some View {
        let other = PlayoffPicture(schedule: career.schedule, conference: 1 - conference)
        let seeds = Dictionary((field.seeds.enumerated().map { ($0.element, $0.offset + 1) }
                                + other.seeds.enumerated().map { ($0.element, $0.offset + 1) }), uniquingKeysWith: { first, _ in first })
        let weeks = Array(Set(games.map(\.week))).sorted()
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(weeks, id: \.self) { week in
                if week != weeks.first { Rectangle().fill(Color.white.opacity(0.2)).frame(height: 1) }
                Text(verbatim: Career.weekName(week).uppercased())
                    .font(.caption2.weight(.bold)).foregroundStyle(Color.white.opacity(0.78))
                    .accessibilityAddTraits(.isHeader)
                if week == 19, let top = field.seeds.first {
                    HStack(spacing: 5) {
                        seedNumber(1)
                        ClubCrest(club: top).frame(width: 20, height: 20)
                        Text(verbatim: career.clubNickname(top)).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 2)
                        Text("BYE").font(.caption2.weight(.bold)).foregroundStyle(Palette.lime)
                    }
                    .font(.footnote)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "Seed 1, \(career.clubs[top].name), bye"))
                }
                ForEach(games.filter { $0.week == week }) { game in
                    roundGame(game, seeds: seeds)
                }
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.clubGreen, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func roundSide(_ club: Int, points: Int?, game: Fixture, seeds: [Int: Int]) -> some View {
        let won = game.winner == club
        return HStack(spacing: 5) {
            if let seed = seeds[club] { seedNumber(seed) }
            ClubCrest(club: club).frame(width: 20, height: 20)
            Text(verbatim: career.clubNickname(club)).fontWeight(won ? .bold : .semibold)
                .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            if let points {
                Text(verbatim: String(points)).fontWeight(won ? .bold : .regular)
                    .foregroundStyle(won ? Palette.lime : Color.white)
            }
        }
        .opacity(game.played && !won ? 0.72 : 1)
        .frame(maxWidth: .infinity)
    }

    private func roundGame(_ game: Fixture, seeds: [Int: Int]) -> some View {
        let away = career.clubs[game.away].name, home = career.clubs[game.home].name
        let spoken = game.winner.map { winner -> String in
            let high = max(game.homeScore ?? 0, game.awayScore ?? 0), low = min(game.homeScore ?? 0, game.awayScore ?? 0)
            return "\(career.clubs[winner].name) beat \(winner == game.home ? away : home) \(high) to \(low)"
        } ?? "\(away) at \(home)"
        return HStack(spacing: 6) {
            roundSide(game.away, points: game.awayScore, game: game, seeds: seeds)
            Text("at").font(.caption2).foregroundStyle(Color.white.opacity(0.78))
            roundSide(game.home, points: game.homeScore, game: game, seeds: seeds)
        }
        .font(.footnote).monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    private func seedNumber(_ seed: Int) -> some View {
        Text(verbatim: String(seed)).font(.caption2.weight(.bold)).monospacedDigit().foregroundStyle(Palette.lime)
            .frame(minWidth: 10)
    }

    private func raceCard(_ field: PlayoffPicture) -> some View {
        let race = field.race
        let left = race.map(\.gamesLeft).max() ?? 0
        return LeagueCard {
            HStack(spacing: 5) {
                Text(verbatim: field.isFinal ? "FINAL ORDER" : "THE RACE · UP TO \(left) \(left == 1 ? "GAME" : "GAMES") LEFT")
                    .foregroundStyle(Color.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                if showsTable {
                    Text("W-L").frame(width: 40 * scale, alignment: .trailing).accessibilityHidden(true)
                    if !field.isFinal {
                        Text("REACH").frame(width: 76 * scale, alignment: .leading).accessibilityHidden(true)
                        Text("STATUS").frame(width: 62 * scale, alignment: .trailing).accessibilityHidden(true)
                    }
                }
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.secondary)
            .padding(.horizontal, 6).padding(.bottom, 4)
            ForEach(race, id: \.club) { entry in
                if entry.place == 8 { LeaguePlayoffLine() }
                raceRow(entry, field: field)
            }
            if !field.isFinal, showsTable {
                HStack(spacing: 10) {
                    legend(Palette.gain, "Wins")
                    legend(Color.secondary.opacity(0.45), "Games left")
                    HStack(spacing: 4) {
                        Rectangle().fill(Palette.marker).frame(width: 2, height: 12)
                        Text("7th seed today")
                    }
                }
                .font(.caption2).foregroundStyle(Color.secondary)
                .padding(.horizontal, 6).padding(.top, 6)
                .accessibilityHidden(true)
            }
        }
    }

    private func legend(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            Capsule().fill(color).frame(width: 12, height: 8)
            Text(verbatim: label)
        }
    }

    private func raceRow(_ entry: PlayoffPicture.RaceLine, field: PlayoffPicture) -> some View {
        let club = entry.club
        let own = club == career.userClub
        let inField = entry.place <= 7
        let record = field.record(for: club)
        let status = Self.statusText(entry.status)
        let detail = field.status(for: club, entering: career.week, name: { career.clubs[$0].name })
        let ink = own ? Color.white : Color.primary
        return NavigationLink {
            ClubReportRoom(career: career, club: club)
        } label: {
            HStack(spacing: 5) {
                Text(verbatim: String(entry.place)).font(.caption2.weight(.bold))
                    .foregroundStyle(own ? Palette.lime : (inField ? Color.accentColor : Color.secondary))
                    .frame(width: 16 * scale)
                ClubCrest(club: club).frame(width: 22, height: 22)
                if field.isFinal || !showsTable {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: showsTable ? career.clubNickname(club) : career.clubs[club].name)
                            .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                        Text(verbatim: detail).font(.caption2)
                            .foregroundStyle(own ? Color.white.opacity(0.78) : Color.secondary)
                            .lineLimit(2).multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: record).fontWeight(.bold).frame(width: 40 * scale, alignment: .trailing)
                } else {
                    Text(verbatim: career.clubNickname(club)).font(.subheadline.weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: record).fontWeight(.bold).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: 40 * scale, alignment: .trailing)
                    LeagueReachBar(have: (Double(entry.wins) + Double(entry.ties) / 2) / 17,
                                   reach: (Double(entry.wins) + Double(entry.ties) / 2 + Double(entry.gamesLeft)) / 17,
                                   line: field.lineWins.map { $0 / 17 },
                                   tone: barTone(entry, own: own), onGreen: own)
                        .frame(width: 76 * scale, height: 14)
                    statusChip(entry.status, text: status, own: own)
                        .frame(width: 62 * scale, alignment: .trailing)
                }
            }
            .font(.caption).monospacedDigit()
            .foregroundStyle(ink)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .frame(minHeight: 44)
            .background(own ? Palette.clubGreen : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(entry.place). \(career.clubs[club].name), \(record). \(detail). \(entry.gamesLeft) games left."))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("playoff-race-\(club)")
    }

    private func barTone(_ entry: PlayoffPicture.RaceLine, own: Bool) -> Color {
        if entry.status == .eliminated { return Palette.formResult(.loss, onGreen: own) }
        if entry.place <= 7 { return Palette.formResult(.win, onGreen: own) }
        return own ? Color.white : Color.accentColor.opacity(0.55)
    }

    @ViewBuilder private func statusChip(_ status: PlayoffPicture.RaceStatus, text: String, own: Bool) -> some View {
        let label = Text(verbatim: text).font(.caption2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        switch status {
        case .clinchedBye, .clinchedDivision:
            label.foregroundStyle(Palette.goldInk).padding(.horizontal, 5).padding(.vertical, 2)
                .background(Palette.goldFill, in: shape)
        case .clinchedBerth:
            label.foregroundStyle(Palette.greenInk).padding(.horizontal, 5).padding(.vertical, 2)
                .background(Palette.greenFill, in: shape)
        case .eliminated:
            label.foregroundStyle(Palette.formResult(.loss, onGreen: own))
        default:
            label.foregroundStyle(own ? Color.white : Color.secondary)
        }
    }

    static func statusText(_ status: PlayoffPicture.RaceStatus) -> String {
        func games(_ halves: Int) -> String {
            halves.isMultiple(of: 2) ? String(halves / 2) : (halves == 1 ? "\u{00BD}" : "\(halves / 2)\u{00BD}")
        }
        switch status {
        case .clinchedBye: return "Bye"
        case .clinchedDivision: return "Division"
        case .clinchedBerth: return "Clinched"
        case .eliminated: return "Out"
        case .inField: return "In"
        case .missed: return "Out"
        case let .ahead(halfGames): return "Up \(games(halfGames))"
        case let .behind(halfGames): return "\(games(halfGames)) back"
        case .level: return "Level"
        case .notStarted: return ""
        }
    }
}

// MARK: - Leaders

struct LeagueLeadersBoard: View {
    enum Side: String, CaseIterable, Identifiable {
        case offense = "Offense", defense = "Defense", special = "Special teams"
        var id: String { rawValue }

        func includes(_ group: StatGroup) -> Bool {
            switch group {
            case .passing, .rushing, .receiving: self == .offense
            case .defense: self == .defense
            case .kicking, .punting, .returns: self == .special
            }
        }
    }

    let game: Career
    let season: Int
    let open: (StatLeaderCategory) -> Void
    @State private var side = Side.offense
    @State private var loaded: (request: SeasonStatsRequest, rows: [StatLeaderList])?
    @Environment(\.dynamicTypeSize) private var typeSize

    init(game: Career, season: Int, open: @escaping (StatLeaderCategory) -> Void) {
        self.game = game
        self.season = season
        self.open = open
    }

    var body: some View {
        let request = SeasonStatsRequest(game, season: season, club: nil)
        let leaders = loaded.flatMap { $0.request == request ? $0.rows : nil }
        let shown = (leaders ?? []).filter { side.includes($0.category.group) }
        let columns = typeSize < .xxLarge
            ? [GridItem(.flexible(), spacing: 8, alignment: .top), GridItem(.flexible(), spacing: 8, alignment: .top)]
            : [GridItem(.flexible(), alignment: .top)]
        VStack(alignment: .leading, spacing: 12) {
            Picker("Leaders", selection: $side) {
                ForEach(Side.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("league-leaders-side")
            if leaders == nil {
                ProgressView("Loading leaders…").frame(maxWidth: .infinity)
            } else if shown.isEmpty {
                Text("No statistics recorded yet.").font(.subheadline).foregroundStyle(Color.secondary)
            } else {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(shown) { entry in card(entry) }
                }
                Text(verbatim: "\(String(season)) regular season. Tap a card for the full table.")
                    .font(.caption).foregroundStyle(Color.secondary)
            }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let rows = await LeagueHistoryReader.shared.seasonLeaders(in: game, season: season, club: nil, count: 4),
                  !Task.isCancelled else { return }
            loaded = (request, rows)
        }
    }

    private func detail(_ row: SeasonStatRow) -> String {
        let club = row.clubs.last.flatMap { game.clubs.indices.contains($0) ? game.clubNickname($0) : nil }
        return [row.position?.rawValue, club].compactMap { $0 }.joined(separator: " · ")
    }

    private func own(_ row: SeasonStatRow) -> Bool {
        guard let club = game.userClub else { return false }
        return row.clubs.last == club
    }

    @ViewBuilder private func card(_ entry: StatLeaderList) -> some View {
        if let top = entry.rows.first {
            let column = entry.category.column
            Button { open(entry.category) } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Text(verbatim: entry.category.title.uppercased())
                            .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 2)
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                            .foregroundStyle(Color(uiColor: .tertiaryLabel))
                    }
                    HStack(spacing: 8) {
                        game.face(for: top)
                        Text(verbatim: column.text(top.line))
                            .font(.system(.title, design: .serif).bold()).monospacedDigit()
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: top.name).font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.8)
                            .opensPlayerFile(.player(top.id))
                        Text(verbatim: detail(top)).font(.caption2).foregroundStyle(Color.secondary).lineLimit(1)
                    }
                    if entry.rows.count > 1 {
                        Divider()
                        ForEach(Array(entry.rows.enumerated().dropFirst()), id: \.element.id) { index, row in
                            HStack(spacing: 5) {
                                Text(verbatim: String(index + 1)).foregroundStyle(Color.secondary)
                                    .frame(width: 12, alignment: .leading)
                                Text(verbatim: row.name)
                                    .foregroundStyle(own(row) ? Color.accentColor : Color.primary)
                                    .lineLimit(1).minimumScaleFactor(0.8)
                                    .opensPlayerFile(.player(row.id))
                                Spacer(minLength: 2)
                                Text(verbatim: column.text(row.line)).fontWeight(.bold).foregroundStyle(Color.primary)
                            }
                            .font(.caption).monospacedDigit()
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: entry.category.title))
                .accessibilityValue(Text(verbatim: entry.rows.enumerated().map { "\($0.offset + 1). \($0.element.name), \(column.text($0.element.line))" }.joined(separator: ". ")))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the full table")
            .accessibilityIdentifier("league-leader-card-\(entry.category.id)")
        }
    }
}

// MARK: - Stats

/// The season tables inside the League tab: the player column stays put and the figures scroll sideways.
struct LeagueStatsBoard: View {
    let game: Career
    let years: [Int]
    @Binding var group: StatGroup
    @Binding var sort: StatColumn
    @Binding var ascending: Bool
    @State private var season: Int?
    @State private var ownClub = false
    @State private var shown = 50
    @State private var loaded: (request: SeasonStatsRequest, table: SeasonStatTable)?
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var columnWidth: CGFloat = 46
    @ScaledMetric(relativeTo: .caption) private var nameWidth: CGFloat = 172
    @ScaledMetric(relativeTo: .caption) private var rowHeight: CGFloat = 48
    @ScaledMetric(relativeTo: .caption) private var rankWidth: CGFloat = 20

    init(game: Career, years: [Int], group: Binding<StatGroup>, sort: Binding<StatColumn>, ascending: Binding<Bool>) {
        self.game = game
        self.years = years
        _group = group
        _sort = sort
        _ascending = ascending
        _season = State(initialValue: years.first ?? game.year)
    }

    private var showsTable: Bool { typeSize < .xxLarge }

    /// The columns that tell most first, then the rest of the group's line.
    private static func columns(for group: StatGroup) -> [StatColumn] {
        group.tableColumns + group.columns.filter { !group.tableColumns.contains($0) }
    }

    var body: some View {
        let club = ownClub ? game.userClub : nil
        let request = SeasonStatsRequest(game, season: season, club: club, group: group)
        let table = loaded.flatMap { $0.request == request ? $0.table : nil }
        let ranked = table?.sorted(by: sort, ascending: ascending) ?? []
        let rows = Array(ranked.prefix(shown))
        let columns = Self.columns(for: group)
        VStack(alignment: .leading, spacing: 10) {
            StatGroupBar(selection: Binding(get: { group }, set: { next in
                group = next
                sort = next.defaultSort
                ascending = next.defaultSort.lowerIsBetter
                shown = 50
            }))
            HStack(spacing: 8) {
                Picker("Season", selection: $season) {
                    ForEach(years, id: \.self) { year in Text(verbatim: String(year)).tag(Optional(year)) }
                    Text("Career totals").tag(Optional<Int>.none)
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("season-stats-season")
                Spacer(minLength: 4)
                if game.userClub != nil {
                    Picker("Clubs", selection: $ownClub) {
                        Text("League").tag(false)
                        Text("My club").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 190)
                    .accessibilityIdentifier("season-stats-club")
                }
            }
            if table == nil {
                ProgressView("Loading season stats…").frame(maxWidth: .infinity)
            } else if ranked.isEmpty {
                Text(verbatim: "No \(group.label.lowercased()) statistics recorded yet.")
                    .font(.subheadline).foregroundStyle(Color.secondary)
            } else if showsTable {
                grid(rows, columns: columns, table: table, club: club)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        link(row, club: club) {
                            StatTableRow(rank: ranks(row, in: table) ? String(index + 1) : "", title: row.name,
                                         subtitle: subtitle(for: row), line: row.line, columns: group.tableColumns,
                                         sort: sort, showsTable: false, face: game.face(for: row), file: .player(row.id))
                                .foregroundStyle(Color.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            if ranked.count > shown {
                Button("Show 50 more") { shown += 50 }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("season-stats-more")
            }
            if let table, !ranked.isEmpty { footer(table) }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let table = await LeagueHistoryReader.shared.seasonTable(in: game, group: group, season: season, club: club),
                  !Task.isCancelled else { return }
            loaded = (request, table)
        }
    }

    private func ranks(_ row: SeasonStatRow, in table: SeasonStatTable?) -> Bool {
        !sort.isRate || table?.qualifies(row) == true
    }

    private func own(_ row: SeasonStatRow) -> Bool {
        guard let club = game.userClub else { return false }
        return row.clubs.last == club
    }

    private func subtitle(for row: SeasonStatRow) -> String {
        let clubs = row.clubs.filter { game.clubs.indices.contains($0) }.map { game.clubNickname($0) }
        return ([row.position?.rawValue] + [clubs.isEmpty ? nil : clubs.joined(separator: ", ")]).compactMap { $0 }.joined(separator: " · ")
    }

    private func link<Content: View>(_ row: SeasonStatRow, club: Int?, @ViewBuilder label: () -> Content) -> some View {
        NavigationLink {
            SeasonStatLineRoom(game: game, row: row, season: season, club: club, lead: group)
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("season-stats-row-\(row.id)")
    }

    private func spokenName(_ row: SeasonStatRow, rank: Int?) -> String {
        let parts: [String?] = [rank.map { "\($0)." }, row.name, subtitle(for: row)]
        return parts.compactMap { $0 }.joined(separator: " ")
    }

    private func spokenLine(_ row: SeasonStatRow, columns: [StatColumn]) -> String {
        columns.map { column in
            let value = column.value(row.line) == nil ? "not recorded" : column.text(row.line)
            return "\(column.title) \(value)"
        }.joined(separator: ", ")
    }

    private func rowTint(_ row: SeasonStatRow) -> Color {
        own(row) ? Color.accentColor.opacity(0.14) : Color.clear
    }

    private func grid(_ rows: [SeasonStatRow], columns: [StatColumn], table: SeasonStatTable?, club: Int?) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("PLAYER").font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                    .accessibilityHidden(true)
                Divider()
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    link(row, club: club) {
                        HStack(spacing: 5) {
                            Text(verbatim: ranks(row, in: table) ? String(index + 1) : "")
                                .font(.caption2).monospacedDigit().foregroundStyle(Color.secondary)
                                .frame(width: rankWidth, alignment: .leading)
                            game.face(for: row)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: row.name).font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.75)
                                    .opensPlayerFile(.player(row.id))
                                Text(verbatim: subtitle(for: row)).font(.caption2)
                                    .foregroundStyle(Color.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(width: nameWidth, height: rowHeight, alignment: .leading)
                        .background(rowTint(row))
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: spokenName(row, rank: ranks(row, in: table) ? index + 1 : nil)))
                        .accessibilityValue(Text(verbatim: spokenLine(row, columns: columns)))
                    }
                    Divider()
                }
            }
            .frame(width: nameWidth)
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        ForEach(columns) { column in header(column) }
                    }
                    .frame(height: 36)
                    Divider()
                    ForEach(rows) { row in
                        HStack(spacing: 0) {
                            ForEach(columns) { column in
                                Text(verbatim: column.text(row.line))
                                    .font(.footnote.weight(column == sort ? .bold : .regular)).monospacedDigit()
                                    .foregroundStyle(column == sort ? Color.accentColor : Color.primary)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                    .frame(width: columnWidth, alignment: .trailing)
                            }
                        }
                        .frame(height: rowHeight)
                        .padding(.trailing, 8)
                        .background(rowTint(row))
                        .accessibilityHidden(true)
                        Divider()
                    }
                }
            }
        }
    }

    private func header(_ column: StatColumn) -> some View {
        let sorted = column == sort
        return Button {
            if sorted { ascending.toggle() }
            else {
                ascending = column.lowerIsBetter
                sort = column
            }
        } label: {
            HStack(spacing: 1) {
                Text(verbatim: column.short).lineLimit(1).minimumScaleFactor(0.7)
                if sorted {
                    Image(systemName: ascending ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .bold))
                }
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(sorted ? Color.accentColor : Color.secondary)
            .frame(width: columnWidth, height: 36, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Sort by \(column.title)"))
        .accessibilityValue(Text(sorted ? (ascending ? "Sorted lowest first" : "Sorted highest first") : ""))
        .accessibilityAddTraits(sorted ? .isSelected : [])
        .accessibilityIdentifier("stat-sort-\(column.rawValue)")
    }

    @ViewBuilder private func footer(_ table: SeasonStatTable) -> some View {
        let scope = season.map { "\(String($0)) regular season" } ?? "Regular seasons on file"
        let count = "\(table.rows.count) \(table.rows.count == 1 ? "player" : "players")"
        Group {
            if sort.isRate, let qualifier = table.qualifier {
                Text(verbatim: "\(scope) · \(count). \(sort.title) ranks players with at least \(qualifier.minimum) \(qualifier.column.title.lowercased()) first; the rest follow unranked.")
            } else {
                Text(verbatim: "\(scope) · \(count). Tap a column to sort and swipe the figures sideways for the rest.")
            }
        }
        .font(.caption).foregroundStyle(Color.secondary)
    }
}
