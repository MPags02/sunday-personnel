import SwiftUI

/// Another club's report (#495): its card, cap figures, and tabs for the lineup, games, picks and moves.
/// Its players carry the GM's staff read, as a range. The GM's own club shows true ratings (#237).
struct ClubReportRoom: View {
    enum Tab: String, CaseIterable { case lineup = "Lineup", games = "Games", picks = "Picks", moves = "Moves" }

    private struct Request: Equatable {
        let career: UUID
        let club, year, week: Int
        let phase: LeaguePhase?
        let transactions: Int
    }

    let career: Career
    let club: Int
    /// False when the report was opened from the matchup brief, so the two screens do not loop.
    var linksToBrief = true
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var tab = Tab.lineup
    @State private var unit = LineupUnit.offense
    @State private var loaded: (request: Request, moves: [ClubMove])?

    /// The club whose staff reads the players: the GM's, or this club itself when no GM is seated.
    private var observer: Int { career.userClub ?? club }

    var body: some View {
        let request = Request(career: career.id, club: club, year: career.year, week: career.week,
                              phase: career.market?.phase, transactions: career.market?.transactionCount(in: career.personnelYear) ?? 0)
        let table = Standings.table(career.schedule)
        ScrollView {
            VStack(spacing: 10) {
                hero(table: table)
                if let market = career.market {
                    let tiles = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                    tiles {
                        OfficeTile(value: money(market.capRoom(for: career.clubs[club])), label: "Cap room")
                        OfficeTile(value: "\(career.clubs[club].players.count) / 53", label: "Active roster")
                        OfficeTile(value: money(market.committed(career.clubs[club], year: 1)), label: "Next year committed")
                    }
                }
                Picker("Report", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("club-report-tabs")
                VStack(spacing: 6) {
                    switch tab {
                    case .lineup: lineup
                    case .games: games(table: table)
                    case .picks: picks
                    case .moves: moves(loaded.flatMap { $0.request == request ? $0.moves : nil })
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) { bar }
        .navigationTitle(career.clubs[club].name).playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .task(id: request) {
            guard loaded?.request != request,
                  let moves = await LeagueHistoryReader.shared.clubMoves(in: career, club: club),
                  !Task.isCancelled else { return }
            loaded = (request, moves)
        }
    }

    // MARK: Club card

    private func hero(table: [TeamStanding]) -> some View {
        let standing = table[club]
        let games = standing.wins + standing.losses + standing.ties
        let division = Standings.ranked(table.filter { $0.id / 4 == club / 4 })
        let place = division.firstIndex(where: { $0.id == club }).map { "\(ordinalPlace($0 + 1)) in the division" } ?? ""
        let seat = career.week <= 18 ? PlayoffPicture(schedule: career.schedule, conference: club / 16).order.firstIndex(of: club) : nil
        let line = games == 0 ? "" : [place, seat.map { "\(ordinalPlace($0 + 1)) seed" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        let coach = career.staffMember(.head, club: club)?.name ?? career.offices[club].coach
        let figures = [DeskFigure(label: "Head coach", value: coach),
                       DeskFigure(label: "Attack", value: career.clubs[club].plan.offense.rawValue),
                       DeskFigure(label: "Coverage", value: career.clubs[club].plan.defense.rawValue),
                       DeskFigure(label: "Stadium", value: StadiumRoof.of(club: club).label)]
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ClubCrest(club: club).frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: career.clubs[club].name).font(.system(.title3, design: .serif).bold())
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if !line.isEmpty {
                        Text(verbatim: line).font(.caption).monospacedDigit().foregroundStyle(Color.white.opacity(0.8))
                    }
                }
                Spacer(minLength: 4)
                if games > 0 {
                    Text(verbatim: standing.label).font(.system(.title, design: .serif).bold()).monospacedDigit()
                        .accessibilityLabel(Text(verbatim: "Record \(standing.label)"))
                }
            }
            if !career.seasonEnded { SeasonStrip(marks: clubSeasonMarks(career, club: club)) }
            Rectangle().fill(Color.white.opacity(0.2)).frame(height: 1)
            HStack(alignment: .top, spacing: 8) {
                ForEach(figures) { figure in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: figure.label.uppercased()).font(.caption2.weight(.bold))
                            .foregroundStyle(Color.white.opacity(0.8))
                        Text(verbatim: figure.value).font(.footnote.weight(.semibold))
                            .lineLimit(2).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(clubCardColor(club), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Lineup

    @ViewBuilder private var lineup: some View {
        Picker("Unit", selection: $unit) {
            ForEach(LineupUnit.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("club-report-unit")
        DeskColumns(leading: "Starter", trailing: [("Age", 32), ("Deal", 40), (club == observer ? "Ovr" : "Read", 64)])
        ForEach(career.lineup(of: club, unit: unit)) { row in
            NavigationLink {
                AthleteCard(athlete: row.player, line: career.statistics[row.player.id], depthClub: club == career.userClub ? club : nil)
            } label: {
                DeskPlayerRow(career: career, player: row.player, club: club, observer: observer,
                              figures: [(String(row.player.age), 32), (row.yearsLeft.map { "\($0) yr" } ?? "", 40)],
                              flag: row.player.weeksOut > 0 ? "OUT \(row.player.weeksOut)" : nil)
            }
            .buttonStyle(.plain)
            Divider()
        }
        DeskFootnote(text: club == observer ? "Deal is the seasons left on his contract, this one included."
                     : "Read is our staff's range. Deal is the seasons left on his contract, this one included.")
        let columns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]
        LazyVGrid(columns: columns, spacing: 6) {
            NavigationLink { DepthChart(career: career, club: club, editable: club == career.userClub) } label: {
                DeskBarLabel(title: "Full depth chart", prominent: false)
            }
            NavigationLink { SeasonStatsRoom(game: career, club: club) } label: { DeskBarLabel(title: "Club stats", prominent: false) }
                .accessibilityIdentifier("club-report-season-stats")
            NavigationLink { StatLeadersRoom(game: career, club: club, showsTeam: true) } label: {
                DeskBarLabel(title: "Club leaders", prominent: false)
            }
            .accessibilityIdentifier("club-report-leaders")
            if !career.history.isEmpty {
                NavigationLink { ClubHistoryRoom(game: career, club: club) } label: { DeskBarLabel(title: "Club history", prominent: false) }
            }
        }
        .buttonStyle(.plain)
        DeskCard {
            VStack(spacing: 0) {
                DeskFigureLine(label: "Owner target", value: career.offices[club].mandate)
                Divider()
                DeskFigureLine(label: "Wins last season", value: String(career.lastSeasonWins(for: club)))
            }
        }
        let decisions = career.openingDepthHeadlines(for: club)
        if !decisions.isEmpty {
            DeskHeading(title: "Opening depth chart")
            ForEach(Array(decisions.enumerated()), id: \.offset) { _, decision in
                Text(verbatim: career.openingDepthNote(decision)).font(.footnote).foregroundStyle(Color.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Divider()
            }
        }
    }

    // MARK: Games

    @ViewBuilder private func games(table: [TeamStanding]) -> some View {
        let fixtures = career.regularSeason(of: club)
        let films = career.archivedGames(for: fixtures)
        DeskColumns(leading: "Wk   Opponent", trailing: [("Rec", 44), ("Result", 70)])
        ForEach(fixtures) { fixture in
            let rival = fixture.home == club ? fixture.away : fixture.home
            let row = FixtureLine(career: career, fixture: fixture, club: club, rivalRecord: table[rival].label,
                                  highlighted: rival == career.userClub)
            if let film = films[fixture.id] {
                NavigationLink { ArchivedGameRoom(game: career, entry: film) } label: { row }.buttonStyle(.plain)
            } else if !fixture.played, linksToBrief, let user = career.userClub, rival == user {
                NavigationLink { MatchupDesk(game: career, club: user, opponent: club, linksToReport: false) } label: { row }
                    .buttonStyle(.plain)
            } else {
                row
            }
            Divider()
        }
        if let bye = career.byeWeek(of: club) {
            DeskFootnote(text: "Bye in week \(bye). A final with film opens the game.")
        }
    }

    // MARK: Picks

    @ViewBuilder private var picks: some View {
        let years = career.pickYears(of: club)
        DeskCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("DRAFT PICKS").font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                if years.isEmpty { Text("No picks on file").font(.subheadline).foregroundStyle(Color.secondary) }
                ForEach(years) { year in
                    HStack(alignment: .top, spacing: 8) {
                        Text(verbatim: String(year.year)).font(.subheadline.weight(.bold)).monospacedDigit()
                            .frame(width: 44, alignment: .leading).padding(.top, 4)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 42), spacing: 4)], alignment: .leading, spacing: 4) {
                            ForEach(year.held) { PickPill(pick: $0, club: club, tradedAway: false) }
                            ForEach(year.tradedAway) { PickPill(pick: $0, club: club, tradedAway: true) }
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: String(year.year)))
                    .accessibilityValue(Text(verbatim: spoken(year)))
                }
                DeskFootnote(text: "Blue came from another club. Dashed is traded away. C is a compensatory pick.")
            }
        }
        let nearing = career.startersNearingFreeAgency(of: club)
        DeskColumns(leading: "Starters in their last year", trailing: [("Age", 32), (club == observer ? "Ovr" : "Read", 64)])
        if nearing.isEmpty {
            Text("None").font(.subheadline).foregroundStyle(Color.secondary).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        }
        ForEach(nearing) { player in
            NavigationLink {
                AthleteCard(athlete: player, line: career.statistics[player.id], depthClub: club == career.userClub ? club : nil)
            } label: {
                DeskPlayerRow(career: career, player: player, club: club, observer: observer, figures: [(String(player.age), 32)])
            }
            .buttonStyle(.plain)
            Divider()
        }
    }

    private func spoken(_ year: ClubPickYear) -> String {
        func name(_ pick: PickRight) -> String {
            "round \(pick.round)" + (pick.compensatory == nil ? "" : " compensatory")
                + (pick.original == club ? "" : " from \(career.clubs[pick.original].name)")
        }
        let held = year.held.map(name).joined(separator: ", ")
        let away = year.tradedAway.map { "round \($0.round)" }.joined(separator: ", ")
        return away.isEmpty ? held : "\(held). Traded away: \(away)"
    }

    // MARK: Moves

    @ViewBuilder private func moves(_ moves: [ClubMove]?) -> some View {
        if let moves {
            if moves.isEmpty {
                DeskCard { Text("No moves on file").font(.subheadline).foregroundStyle(Color.secondary) }
            }
            ForEach(moves) { move in
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "\(String(move.year)) · \(move.period)".uppercased())
                            .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                        Text(verbatim: move.summary).font(.footnote).foregroundStyle(Color.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Text(verbatim: move.kind.rawValue.uppercased()).font(.caption2.weight(.bold))
                        .foregroundStyle(Color.primary)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                Divider()
            }
        } else {
            ProgressView("Loading moves…").frame(maxWidth: .infinity, minHeight: 80)
        }
    }

    // MARK: Bar

    @ViewBuilder private var bar: some View {
        if let user = career.userClub, user != club, career.staffOffice?.retired != true,
           career.tradeWindowOpen || linksToBrief {
            HStack(spacing: 6) {
                if career.tradeWindowOpen {
                    NavigationLink { TradeDesk(club: user, partner: club) } label: { DeskBarLabel(title: "Open trade table") }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("club-report-trade")
                }
                if linksToBrief {
                    NavigationLink { MatchupDesk(game: career, club: user, opponent: club, linksToReport: false) } label: {
                        DeskBarLabel(title: "Matchup brief", prominent: !career.tradeWindowOpen)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("club-report-brief")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
    }
}

/// One draft pick as a small pill.
private struct PickPill: View {
    let pick: PickRight
    let club: Int
    let tradedAway: Bool

    var body: some View {
        let acquired = !tradedAway && pick.original != club
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Text(verbatim: "R\(pick.round)" + (pick.compensatory == nil ? "" : " C"))
            .font(.caption.weight(.bold)).monospacedDigit().lineLimit(1)
            .foregroundStyle(tradedAway ? Color.secondary : (acquired ? RatingTier.starter.ink : Color.primary))
            .frame(maxWidth: .infinity, minHeight: 26)
            .background {
                if tradedAway { shape.strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
                else { shape.fill(acquired ? RatingTier.starter.fill : Color(uiColor: .tertiarySystemFill)) }
            }
    }
}

/// One game on a club's schedule: week, opponent, the opponent's record, and the result or the stadium.
struct FixtureLine: View {
    let career: Career
    let fixture: Fixture
    let club: Int
    let rivalRecord: String
    var highlighted = false
    var roof = false
    var next = false

    var body: some View {
        let home = fixture.home == club
        let rival = home ? fixture.away : fixture.home
        let result = Self.result(fixture, for: club)
        HStack(spacing: 8) {
            Text(verbatim: Self.weekMark(fixture.week)).font(fixture.week <= 18 ? .footnote : .system(size: 9, weight: .bold))
                .monospacedDigit().foregroundStyle(Color.secondary).lineLimit(1)
                .frame(width: 22, alignment: .leading)
            ClubCrest(club: rival).frame(width: 24, height: 24)
            HStack(spacing: 4) {
                Text(verbatim: home ? "vs" : "at").font(.caption).foregroundStyle(Color.secondary)
                Text(verbatim: career.clubs[rival].name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                if rival / 4 == club / 4 {
                    Text("DIV").font(.system(size: 9, weight: .bold)).foregroundStyle(RatingTier.starter.ink)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: rivalRecord).font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
                .frame(width: 44, alignment: .trailing)
            if roof {
                Text(verbatim: StadiumRoof.of(club: fixture.home) == .dome ? "Dome" : "Open").font(.caption2)
                    .foregroundStyle(Color.secondary).frame(width: 38, alignment: .trailing)
            }
            Text(verbatim: result?.text ?? (next ? "Scout" : ""))
                .font(.footnote.weight(.bold)).monospacedDigit()
                .foregroundStyle(result.map { $0.won == true ? Color.accentColor : ($0.won == false ? Palette.alertOnGreen : Color.primary) } ?? Color.accentColor)
                .frame(width: 70, alignment: .trailing)
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 44)
        .background {
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            if next { shape.strokeBorder(Color.accentColor, lineWidth: 1.5) }
            else if highlighted { shape.fill(Color.accentColor.opacity(0.14)) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(Career.weekName(fixture.week)), \(home ? "home to" : "at") \(career.clubs[rival].name)"))
        .accessibilityValue(Text(verbatim: result.map { $0.spoken } ?? "\(rivalRecord), \(StadiumRoof.of(club: fixture.home).label)"))
    }

    /// The week number, or the round after the regular season.
    static func weekMark(_ week: Int) -> String {
        switch week {
        case 19: return "WC"
        case 20: return "DIV"
        case 21: return "CF"
        case 22: return "FIN"
        default: return String(week)
        }
    }

    /// The result from one club's side: "W 24–17", and whether it won. Nil for an unplayed game.
    static func result(_ fixture: Fixture, for club: Int) -> (text: String, won: Bool?, spoken: String)? {
        guard let home = fixture.homeScore, let away = fixture.awayScore else { return nil }
        let scored = fixture.home == club ? home : away, allowed = fixture.home == club ? away : home
        let won: Bool? = scored == allowed ? nil : scored > allowed
        let letter = won == nil ? "T" : (won == true ? "W" : "L")
        let word = won == nil ? "Tied" : (won == true ? "Won" : "Lost")
        return ("\(letter) \(scored)–\(allowed)", won, "\(word) \(scored) to \(allowed)")
    }
}

private extension LeagueHistoryReader {
    func clubMoves(in career: Career, club: Int) -> [ClubMove]? {
        try? career.clubMoves(club, limit: 12, checkingCancellation: Task.checkCancellation)
    }
}
