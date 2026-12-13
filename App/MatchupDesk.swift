import Combine
import SwiftUI

// The matchup brief (#495): both clubs side by side, in the look of the office desk (#481).
// The GM's players carry their true ratings. The opponent's carry our staff's read, as a range (#237).
// Every figure comes from the engine (League/OpponentDesk.swift in the engine).

// MARK: Shared pieces

/// A club's color, darkened where needed so white text reads on it.
func clubCardColor(_ club: Int) -> Color {
    guard ClubIdentity.all.indices.contains(club), let hex = UInt32(ClubIdentity.all[club].ground, radix: 16) else { return Palette.clubGreen }
    var red = Double((hex >> 16) & 255) / 255, green = Double((hex >> 8) & 255) / 255, blue = Double(hex & 255) / 255
    let light = 0.2126 * red + 0.7152 * green + 0.0722 * blue
    if light > 0.2 {
        let scale = 0.2 / light
        red *= scale
        green *= scale
        blue *= scale
    }
    return Color(red: red, green: green, blue: blue)
}

/// The last five regular-season results of a club, oldest first.
func recentMarks(_ career: Career, club: Int) -> [SeasonStrip.Mark] {
    career.regularSeason(of: club).filter(\.played).suffix(5).map { game in
        game.winner == club ? .win : (game.winner == nil ? .tie : .loss)
    }
}

/// A club's 18 weeks: results so far, the current week and the bye.
func clubSeasonMarks(_ career: Career, club: Int) -> [SeasonStrip.Mark] {
    (1...18).map { week in
        guard let game = career.schedule.first(where: { $0.week == week && $0.includes(club) }) else { return .bye }
        if game.played { return game.winner == club ? .win : (game.winner == nil ? .tie : .loss) }
        return week == career.week ? .now : .ahead
    }
}

func ordinalPlace(_ n: Int) -> String {
    let tens = n % 100
    if (11...13).contains(tens) { return "\(n)th" }
    switch n % 10 {
    case 1: return "\(n)st"
    case 2: return "\(n)nd"
    case 3: return "\(n)rd"
    default: return "\(n)th"
    }
}

/// A club's record and its place in the conference, such as "4–1 · 2nd seed". Empty before a game.
func recordAndSeed(_ career: Career, club: Int, table: [TeamStanding]) -> String {
    let row = table[club]
    guard row.wins + row.losses + row.ties > 0 else { return "" }
    guard career.week <= 18,
          let seat = PlayoffPicture(schedule: career.schedule, conference: club / 16).order.firstIndex(of: club) else { return row.label }
    return "\(row.label) · \(ordinalPlace(seat + 1)) seed"
}

/// Small result squares, for a club's recent form.
struct FormDots: View {
    let marks: [SeasonStrip.Mark]
    var trailing = false

    var body: some View {
        HStack(spacing: 3) {
            if trailing { Spacer(minLength: 0) }
            ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                Text(verbatim: mark == .win ? "W" : (mark == .loss ? "L" : "T"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(mark == .win ? Palette.clubGreen : Color.black)
                    .frame(width: 20, height: 20)
                    .background(mark == .win ? Palette.lime : (mark == .loss ? Palette.alertOnGreen : Color.gray),
                                in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            if !trailing { Spacer(minLength: 0) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last five")
        .accessibilityValue(Text(verbatim: marks.map { $0 == .win ? "win" : ($0 == .loss ? "loss" : "tie") }.joined(separator: ", ")))
    }
}

/// A player's portrait at row size.
struct DeskFace: View {
    let career: Career
    let player: Athlete
    let club: Int
    var size: CGFloat = 36

    var body: some View {
        PlayerPortraitView(portrait: PlayerPortrait(career: career.id, player: player.id, affiliation: career.clubs[club].name))
            .frame(width: size, height: size * 1.1)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Column titles above a table of desk rows.
struct DeskColumns: View {
    let leading: String
    var trailing: [(title: String, width: CGFloat)] = []

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: leading.uppercased()).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(trailing.enumerated()), id: \.offset) { _, column in
                Text(verbatim: column.title.uppercased()).frame(width: column.width, alignment: .trailing)
            }
        }
        .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
        .padding(.top, 6)
        .accessibilityHidden(true)
    }
}

/// A line of small print under a table.
struct DeskFootnote: View {
    let text: String
    var body: some View {
        Text(verbatim: text).font(.caption2).foregroundStyle(Color.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One label and its figures on a card: the club's value, and the league's beside it when given.
struct DeskFigureLine: View {
    let label, value: String
    var league: String? = nil
    var marked = false

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: label).font(.subheadline).foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: value).font(.subheadline.weight(.bold)).monospacedDigit()
                .foregroundStyle(marked ? RatingTier.elite.ink : Color.primary)
                .multilineTextAlignment(.trailing)
            if let league {
                Text(verbatim: league).font(.subheadline).monospacedDigit().foregroundStyle(Color.secondary)
                    .frame(width: 64, alignment: .trailing)
            }
        }
        .frame(minHeight: 34)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: league.map { $0.isEmpty ? value : "\(value), league \($0)" } ?? value))
    }
}

/// The player's season line for his club, as one short figure line. Empty before he has played.
func seasonHeadline(_ career: Career, player: Athlete, club: Int) -> String {
    guard let line = career.teamStatistics?[club]?[player.id] ?? career.statistics[player.id], line.snaps > 0 else { return "" }
    return line.headline(at: player.position)
}

// MARK: The brief

private struct MatchupPlanFigures {
    let ours, theirs, league: ClubTendencies
}

private actor MatchupPlanReader {
    func plan(in career: Career, club: Int, opponent: Int) -> MatchupPlanFigures? {
        guard !Task.isCancelled else { return nil }
        let figures = career.clubSeasonFigures()
        let theirs = career.tendencies(of: career.clubs[opponent].plan, season: figures[opponent])
        let league = career.leagueTendencies()
        guard !Task.isCancelled else { return nil }
        let plan = career.weeklyPlan(for: club, against: opponent).team.plan
        let ours = career.tendencies(of: plan, season: figures[club])
        return MatchupPlanFigures(ours: ours, theirs: theirs, league: league)
    }
}

struct MatchupDesk: View {
    enum Tab: String, CaseIterable { case teams = "Teams", players = "Players", plan = "Plan", out = "Out" }

    private struct PlanRequest: Equatable {
        let career, revision: UUID
        let club, opponent, year, week: Int
    }

    @EnvironmentObject private var store: FrontOffice
    let game: Career
    let club, opponent: Int
    /// False when the brief was opened from the opponent's report, so the two screens do not loop.
    var linksToReport = true
    @State private var tab = Tab.teams
    @State private var revision = UUID()
    @State private var planReader = MatchupPlanReader()
    @State private var loadedPlan: (request: PlanRequest, figures: MatchupPlanFigures)?

    var body: some View {
        let request = PlanRequest(career: game.id, revision: revision, club: club, opponent: opponent,
                                  year: game.year, week: game.week)
        let table = Standings.table(game.schedule)
        ScrollView {
            VStack(spacing: 10) {
                header(table: table)
                Picker("Brief", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("matchup-tabs")
                VStack(spacing: 6) {
                    switch tab {
                    case .teams: teams
                    case .players: players
                    case .plan:
                        if let loadedPlan, loadedPlan.request == request {
                            plan(loadedPlan.figures)
                        } else {
                            ProgressView("Loading game plan…")
                        }
                    case .out: unavailable
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) { bar }
        .navigationTitle("Matchup brief").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(store.$career.dropFirst()) { _ in
            revision = UUID()
            loadedPlan = nil
        }
        .task(id: tab == .plan ? request : nil) {
            guard tab == .plan, loadedPlan?.request != request,
                  let current = store.career, current.id == request.career,
                  let figures = await planReader.plan(in: current, club: club, opponent: opponent),
                  !Task.isCancelled, revision == request.revision else { return }
            loadedPlan = (request, figures)
        }
    }

    // MARK: Header

    /// The game the brief is about: this week's when the two clubs meet, otherwise their next meeting.
    private var fixture: Fixture? {
        game.schedule.filter { !$0.played && $0.includes(club) && $0.includes(opponent) }.min { ($0.week, $0.id) < ($1.week, $1.id) }
    }

    private func header(table: [TeamStanding]) -> some View {
        DeskCard {
            VStack(spacing: 8) {
                if let fixture {
                    Text(verbatim: "\(Career.weekName(fixture.week)) · \(fixture.home == club ? "Home" : "Away") · \(StadiumRoof.of(club: fixture.home).label)".uppercased())
                        .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                HStack(alignment: .top, spacing: 8) {
                    side(club, table: table, trailing: false)
                    Text("vs").font(.caption).foregroundStyle(Color.secondary).padding(.top, 10)
                    side(opponent, table: table, trailing: true)
                }
            }
        }
    }

    private func side(_ id: Int, table: [TeamStanding], trailing: Bool) -> some View {
        let marks = recentMarks(game, club: id)
        return VStack(alignment: trailing ? .trailing : .leading, spacing: 6) {
            HStack(spacing: 8) {
                if !trailing { ClubCrest(club: id).frame(width: 36, height: 36) }
                VStack(alignment: trailing ? .trailing : .leading, spacing: 1) {
                    Text(verbatim: game.clubs[id].name).font(.system(.subheadline, design: .serif).bold())
                        .foregroundStyle(Color.primary).lineLimit(2).minimumScaleFactor(0.7)
                        .multilineTextAlignment(trailing ? .trailing : .leading)
                    Text(verbatim: recordAndSeed(game, club: id, table: table)).font(.caption).monospacedDigit()
                        .foregroundStyle(Color.secondary)
                }
                if trailing { ClubCrest(club: id).frame(width: 36, height: 36) }
            }
            if !marks.isEmpty { FormDots(marks: marks, trailing: trailing) }
        }
        .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Teams

    @ViewBuilder private var teams: some View {
        let rows = game.teamComparison(club, against: opponent)
        if rows.isEmpty {
            DeskCard { Text("No games played yet").font(.subheadline).foregroundStyle(Color.secondary) }
        } else {
            HStack {
                Text("YOURS · RANK").frame(maxWidth: .infinity, alignment: .leading)
                Text("PER GAME")
                Text("RANK · THEIRS").frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary).padding(.top, 6)
            .accessibilityHidden(true)
            ForEach(rows) { TeamFigureLine(row: $0) }
            DeskFootnote(text: "Rank among all 32 clubs. The better side is in bold green.")
        }
    }

    // MARK: Players

    @ViewBuilder private var players: some View {
        let duels = game.keyDuels(for: club, against: opponent)
        HStack {
            Text("YOURS · TRUE RATING").frame(maxWidth: .infinity, alignment: .leading)
            Text("THEIRS · STAFF READ").frame(maxWidth: .infinity, alignment: .trailing)
        }
        .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary).padding(.top, 6)
        .accessibilityHidden(true)
        ForEach(duels) { duel in
            HStack(alignment: .top, spacing: 6) {
                duelSide(duel.ours, of: club, trailing: false)
                Text("vs").font(.caption2).foregroundStyle(Color.secondary).padding(.top, 12)
                duelSide(duel.theirs, of: opponent, trailing: true)
            }
            Divider()
        }
        DeskColumns(leading: "Their best five", trailing: [("Age", 32), ("Read", 64)])
        ForEach(game.bestPlayers(of: opponent, observer: club)) { player in
            NavigationLink {
                AthleteCard(athlete: player, line: game.statistics[player.id])
            } label: {
                DeskPlayerRow(career: game, player: player, club: opponent, observer: club,
                              detail: seasonHeadline(game, player: player, club: opponent),
                              figures: [(String(player.age), 32)])
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("matchup-best-\(player.id)")
            Divider()
        }
    }

    private func duelSide(_ player: Athlete, of team: Int, trailing: Bool) -> some View {
        let stat = seasonHeadline(game, player: player, club: team)
        return NavigationLink {
            AthleteCard(athlete: player, line: game.statistics[player.id], depthClub: team == club ? club : nil)
        } label: {
            HStack(alignment: .top, spacing: 6) {
                if !trailing { DeskFace(career: game, player: player, club: team, size: 32) }
                VStack(alignment: trailing ? .trailing : .leading, spacing: 3) {
                    Text(verbatim: player.name).font(.footnote.weight(.semibold)).foregroundStyle(Color.primary)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    HStack(spacing: 5) {
                        if trailing { Text(verbatim: player.position.rawValue).font(.caption2.weight(.bold)).foregroundStyle(Color.secondary) }
                        RatingChip(range: game.marketLine(for: player, observer: club).range)
                        if !trailing { Text(verbatim: player.position.rawValue).font(.caption2.weight(.bold)).foregroundStyle(Color.secondary) }
                    }
                    if !stat.isEmpty {
                        Text(verbatim: stat).font(.caption2).monospacedDigit().foregroundStyle(Color.secondary)
                            .lineLimit(2).multilineTextAlignment(trailing ? .trailing : .leading)
                    }
                }
                if trailing { DeskFace(career: game, player: player, club: team, size: 32) }
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: trailing ? .topTrailing : .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(player.position.rawValue) \(player.name)"))
        .accessibilityValue(Text(verbatim: "\(game.marketLine(for: player, observer: club).range) overall. \(stat)"))
    }

    // MARK: Plan

    private func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

    /// A figure eight points or more from the league's is worth a second look.
    private func far(_ value: Double, _ league: Double) -> Bool { abs(value - league) >= 0.08 }

    @ViewBuilder private func plan(_ figures: MatchupPlanFigures) -> some View {
        let theirs = figures.theirs
        let league = figures.league
        let ours = figures.ours
        DeskCard {
            VStack(spacing: 0) {
                DeskColumns(leading: "When they have the ball", trailing: [("Theirs", 110), ("League", 64)])
                DeskFigureLine(label: "Attack", value: theirs.attack.rawValue, league: "")
                Divider()
                if let share = theirs.passShare, let usual = league.passShare {
                    DeskFigureLine(label: "Pass plays", value: percent(share), league: percent(usual), marked: far(share, usual))
                    Divider()
                }
                DeskFigureLine(label: "Extra protection", value: percent(theirs.extraProtection),
                               league: percent(league.extraProtection), marked: far(theirs.extraProtection, league.extraProtection))
            }
        }
        DeskCard {
            VStack(spacing: 0) {
                DeskColumns(leading: "When we have the ball", trailing: [("Theirs", 110), ("League", 64)])
                DeskFigureLine(label: "Coverage", value: theirs.coverage.rawValue, league: "")
                Divider()
                DeskFigureLine(label: "Pressure calls", value: percent(theirs.pressureCalls),
                               league: percent(league.pressureCalls), marked: far(theirs.pressureCalls, league.pressureCalls))
                    .accessibilityIdentifier("matchup-opponent-pressure")
                Divider()
                DeskFigureLine(label: "Five defensive backs", value: percent(theirs.nickel),
                               league: percent(league.nickel), marked: far(theirs.nickel, league.nickel))
            }
        }
        DeskCard {
            VStack(spacing: 0) {
                DeskColumns(leading: "Our coaches' plan", trailing: [("This week", 130)])
                DeskFigureLine(label: "Attack", value: ours.attack.rawValue)
                Divider()
                DeskFigureLine(label: "Extra protection", value: percent(ours.extraProtection))
                Divider()
                DeskFigureLine(label: "Coverage", value: ours.coverage.rawValue)
                Divider()
                DeskFigureLine(label: "Pressure calls", value: percent(ours.pressureCalls))
            }
        }
        DeskFootnote(text: "Gold marks a figure eight points or more from the league. Coaches call the plays.")
    }

    // MARK: Out

    @ViewBuilder private var unavailable: some View {
        ForEach([club, opponent], id: \.self) { team in
            let out = game.unavailablePlayers(of: team)
            DeskColumns(leading: "\(game.clubs[team].name) out", trailing: [("Out", 44), ("Ovr", 64)])
            if out.isEmpty {
                Text("Everyone available").font(.subheadline).foregroundStyle(Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                Divider()
            }
            ForEach(out) { entry in
                NavigationLink {
                    AthleteCard(athlete: entry.player, line: game.statistics[entry.player.id], depthClub: team == club ? club : nil)
                } label: {
                    DeskPlayerRow(career: game, player: entry.player, club: team, observer: club,
                                  detail: entry.next.map { "Next up \($0.position.rawValue) \($0.name) · \(game.marketLine(for: $0, observer: club).range)" }
                                      ?? "No healthy player at the position",
                                  figures: [(entry.player.weeksOut == 0 ? "IR" : "\(entry.player.weeksOut) wk", 44)], alert: true)
                }
                .buttonStyle(.plain)
                Divider()
            }
        }
    }

    // MARK: Bar

    private var bar: some View {
        HStack(spacing: 6) {
            NavigationLink { DepthChart(career: game, club: club, editable: true) } label: { DeskBarLabel(title: "Set depth chart") }
                .buttonStyle(.plain)
            if linksToReport {
                NavigationLink { ClubReportRoom(career: game, club: opponent, linksToBrief: false) } label: {
                    DeskBarLabel(title: "Club report", prominent: false)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("matchup-club-report")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

/// One team figure for both clubs: value and league rank each side, with a bar each.
struct TeamFigureLine: View {
    let row: TeamFigureRow

    private func text(_ value: Double) -> String { String(format: "%.1f", value) }

    var body: some View {
        let top = max(row.ours, row.theirs, 0.0001)
        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 5) {
                    value(text(row.ours), better: row.oursBetter == true)
                    Text(verbatim: ordinalPlace(row.ourRank)).font(.caption2).foregroundStyle(Color.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: row.figure.rawValue).font(.caption).foregroundStyle(Color.secondary).lineLimit(1)
                    .layoutPriority(1)
                HStack(spacing: 5) {
                    Text(verbatim: ordinalPlace(row.theirRank)).font(.caption2).foregroundStyle(Color.secondary)
                    value(text(row.theirs), better: row.oursBetter == false)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            HStack(spacing: 3) {
                bar(row.ours / top, alignment: .trailing, color: Color.accentColor)
                bar(row.theirs / top, alignment: .leading, color: Color.secondary)
            }
            .frame(height: 5)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(row.figure.rawValue) per game"))
        .accessibilityValue(Text(verbatim: "Yours \(text(row.ours)), \(ordinalPlace(row.ourRank)). Theirs \(text(row.theirs)), \(ordinalPlace(row.theirRank))."))
    }

    private func value(_ text: String, better: Bool) -> some View {
        Text(verbatim: text).font(.subheadline.weight(better ? .heavy : .semibold)).monospacedDigit()
            .foregroundStyle(better ? Color.accentColor : Color.primary)
    }

    private func bar(_ share: Double, alignment: Alignment, color: Color) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: alignment) {
                Capsule().fill(Color(uiColor: .tertiarySystemFill))
                Capsule().fill(color).frame(width: geometry.size.width * CGFloat(min(1, max(0, share))))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        }
    }
}

/// A player as a table row: face, position and name, a figure line, small figure columns and the observer's overall.
struct DeskPlayerRow: View {
    let career: Career
    let player: Athlete
    let club, observer: Int
    var detail = ""
    var figures: [(text: String, width: CGFloat)] = []
    var alert = false
    var flag: String? = nil

    var body: some View {
        let range = career.marketLine(for: player, observer: observer).range
        HStack(spacing: 8) {
            DeskFace(career: career, player: player, club: club)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(verbatim: "\(player.position.rawValue) \(player.name)").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.75)
                    if let flag {
                        Text(verbatim: flag).font(.caption2.weight(.bold)).foregroundStyle(Palette.alertOnGreen).lineLimit(1)
                    }
                }
                if !detail.isEmpty {
                    Text(verbatim: detail).font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(figures.enumerated()), id: \.offset) { _, figure in
                Text(verbatim: figure.text).font(.subheadline.weight(alert ? .bold : .regular)).monospacedDigit()
                    .foregroundStyle(alert ? Palette.alertOnGreen : Color.secondary)
                    .frame(width: figure.width, alignment: .trailing)
            }
            RatingChip(range: range).frame(width: 64, alignment: .trailing)
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(player.position.rawValue) \(player.name), \(range) overall"))
        .accessibilityValue(Text(verbatim: ([flag ?? ""] + figures.map { $0.text } + [detail]).filter { !$0.isEmpty }.joined(separator: ", ")))
    }
}
