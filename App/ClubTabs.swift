import Combine
import SwiftUI

/// A step that ends a period of the year or the career. The office asks before taking one (#282).
private enum SeasonStep: Identifiable {
    case freeAgency, draft
    case season(simulatesPreseason: Bool)
    case retirement

    var id: String { title }

    var title: String {
        switch self {
        case .freeAgency: "Open free agency?"
        case .draft: "Start the draft?"
        case .season: "Start the regular season?"
        case .retirement: "Retire from this career?"
        }
    }

    var consequence: String? {
        switch self {
        case .freeAgency: "The retention period ends. Expiring players you have not signed or tagged reach the open market."
        case .draft: "Free agency gives way to the draft. Outstanding bids settle before the first pick."
        case .season(let simulatesPreseason):
            simulatesPreseason ? "The remaining preseason games are played and camp ends. The season opens with this roster."
                : "Camp ends. The season opens with this roster."
        case .retirement: nil
        }
    }

    var isRetirement: Bool { if case .retirement = self { true } else { false } }

    var confirmation: String {
        switch self {
        case .freeAgency: "End retention and open free agency"
        case .draft: "Begin the draft"
        case .season: "Begin the season"
        case .retirement: "Retire and archive career"
        }
    }
}

/// The question, what happens as figures, and both answers within thumb reach (#495).
private struct SeasonStepSheet: View {
    let career: Career
    let club: Int
    let step: SeasonStep
    let confirm: () -> Void, cancel: () -> Void

    /// What starting the season does. Undecided fifth-year options lapse with it (#541).
    private static func seasonFigures(career: Career, team: GameClub, left: Int, holdouts: Int) -> [StepFigure] {
        var figures = [
            StepFigure(label: "Preseason games left", value: left == 0 ? "None" : "\(left), simulated", tone: left == 0 ? .plain : .notice),
            StepFigure(label: "Camp", value: "Ends now", tone: .notice),
            StepFigure(label: "Opening roster", value: "\(team.players.count) / 53", tone: team.players.count == 53 ? .good : .alert),
            StepFigure(label: "Holdouts", value: holdouts == 0 ? "None" : "\(holdouts), report for Week 1", tone: holdouts == 0 ? .plain : .alert),
        ]
        let options = career.fifthYearOptionCount
        if options > 0 {
            figures.append(StepFigure(label: "Fifth-year options", value: "\(options) undecided, lapse now", tone: .alert))
        }
        figures.append(StepFigure(label: "Cap room", value: money(career.market?.capRoom(for: team) ?? 0)))
        return figures
    }

    var body: some View {
        let team = career.clubs[club]
        let kicker = "\(String(career.personnelYear)) · \(career.calendarPeriod)"
        switch step {
        case .freeAgency:
            let review = career.market?.retentionReview(for: team)
            let leaving = review?.players ?? []
            SeasonStepCard(career: career, club: club, kicker: kicker, title: step.title, figures: [
                StepFigure(label: "Retention period", value: "Ends now", tone: .notice),
                StepFigure(label: "Your unsigned expiring players", value: leaving.isEmpty ? "None" : "\(leaving.count) reach the market",
                           tone: leaving.isEmpty ? .good : .alert),
                StepFigure(label: "Franchise tag", value: review?.tagStatus ?? ""),
                StepFigure(label: "Cap room", value: money(career.market?.capRoom(for: team) ?? 0)),
            ], playersTitle: "Best you would lose",
                           players: Array(leaving.sorted { ($0.grade, -$0.id) > ($1.grade, -$1.id) }.prefix(4)),
                           confirmation: step.confirmation, cancellation: "Not yet", confirm: confirm, cancel: cancel)
        case .draft:
            let offers = career.market?.offers.filter { $0.clubID == club }.count ?? 0
            let year = career.draft?.year ?? career.personnelYear
            let picks = career.availablePicks(club).filter { $0.year == year }
            let first = picks.map(\.round).min()
            SeasonStepCard(career: career, club: club, kicker: kicker, title: step.title, figures: [
                StepFigure(label: "Free agency", value: "Bidding closes", tone: .notice),
                StepFigure(label: "Your outstanding offers", value: offers == 0 ? "None" : "\(offers) settle first",
                           tone: offers == 0 ? .plain : .notice),
                StepFigure(label: "Your picks", value: first.map { "\(picks.count) · first in round \($0)" } ?? "None"),
                StepFigure(label: "Active roster", value: String(team.players.count)),
                StepFigure(label: "Cap room", value: money(career.market?.capRoom(for: team) ?? 0)),
            ], confirmation: step.confirmation, cancellation: "Not yet", confirm: confirm, cancel: cancel)
        case .season:
            let left = career.remainingPreseasonGames
            let holdouts = team.players.filter { career.isHoldingOut($0.id) }
            SeasonStepCard(career: career, club: club, kicker: kicker, title: step.title,
                           figures: Self.seasonFigures(career: career, team: team, left: left, holdouts: holdouts.count),
                           playersTitle: "Holding out", players: Array(holdouts.prefix(4)),
                           confirmation: step.confirmation, cancellation: "Not yet", confirm: confirm, cancel: cancel)
        case .retirement:
            SeasonStepCard(career: career, club: club, kicker: "This cannot be undone", title: step.title, figures: [
                StepFigure(label: "Club", value: team.name),
                StepFigure(label: "League seasons on file", value: String(career.history.count)),
                StepFigure(label: "This career", value: "Archived, read only", tone: .alert),
            ], confirmation: step.confirmation, cancellation: "Continue career", destructive: true, confirm: confirm, cancel: cancel)
        }
    }
}

/// The Office desk's three lists (#481).
private enum OfficeDeskTab: String, CaseIterable { case todo = "To do", news = "News", club = "Club" }

struct ClubTabs: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career
    let club: Int
    @State private var openCutdownAfterSim = false
    @State private var showCutdown = false
    /// After a bidding round with the GM's offers in it, the results open on their own (#499).
    @State private var openRoundAfterResolve = false
    @State private var showRound = false
    @State private var watchWeek: Int?
    @State private var showBroadcast = false
    @State private var pendingStep: SeasonStep?
    @State private var showAdvance = false
    @State private var deskTab = OfficeDeskTab.todo
    @State private var tab = ClubTab.office
    @State private var leagueBoard = LeagueRoom.Board.standings
    @State private var showHelp = false
    @State private var helpRoute: HelpRoute?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { helpRoot(office, in: .office) }
                .tabItem { Label("Office", systemImage: "briefcase") }.tag(ClubTab.office)
            NavigationStack { helpRoot(DepthChart(career: career, club: club, editable: true), in: .team) }
                .tabItem { Label("Team", systemImage: "person.3") }.tag(ClubTab.team)
            NavigationStack { helpRoot(PersonnelRoom(career: career, club: club), in: .personnel) }
                .tabItem { Label("Personnel", systemImage: "person.text.rectangle") }.tag(ClubTab.personnel)
            NavigationStack {
                helpRoot(Group {
                    if let game = career.latestGame { GameRoom(game: game, career: career) }
                    else {
                        ContentUnavailableView("First kickoff ahead", systemImage: "football",
                                               description: Text("Advance the week to review your club's game."))
                    }
                }, in: .gameDay)
            }
            .tabItem { Label("Game day", systemImage: "football") }.tag(ClubTab.gameDay)
            NavigationStack { helpRoot(LeagueRoom(career: career, board: $leagueBoard), in: .league) }
                .tabItem { Label("League", systemImage: "list.number") }.tag(ClubTab.league)
        }
        .environment(\.openHelpRoute, openHelp)
        .sheet(isPresented: $showHelp) { HelpDesk(open: openHelp, blocked: helpBlock) }
        .onChange(of: career.week) { previous, current in
            if watchWeek == previous && current != previous {
                watchWeek = nil
                showBroadcast = true
            }
        }
        .sheet(isPresented: $showBroadcast) {
            if let game = career.latestGame { BroadcastRoom(game: game, career: career) }
            else {
                NavigationStack {
                    ContentUnavailableView("No game to watch", systemImage: "football",
                                           description: Text("Your club did not play this week."))
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showBroadcast = false } } }
                }
            }
        }
    }

    /// A tab's first screen with the help question mark (#493). A help row that names a screen inside this tab
    /// pushes it here.
    private func helpRoot<Root: View>(_ root: Root, in place: ClubTab) -> some View {
        root
            .helpDeskButton($showHelp)
            .navigationDestination(item: Binding(get: { helpRoute?.tab == place ? helpRoute : nil },
                                                 set: { helpRoute = $0 })) { helpDestination($0) }
    }

    /// Switches to the tab a help row names, then opens the screen inside it once the tab is showing.
    private func openHelp(_ route: HelpRoute) {
        showHelp = false
        helpRoute = nil
        tab = route.tab
        guard route.screen != nil, helpBlock(route) == nil else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            helpRoute = route
        }
    }

    /// The reason a help row has no screen to open right now; the row shows it instead of doing nothing (#524).
    private func helpBlock(_ route: HelpRoute) -> String? {
        if route == .scout && career.matchup(for: club) == nil { return "No game this week" }
        if route == .cutdown && career.market?.phase != .camp { return "Opens in training camp" }
        return nil
    }

    @ViewBuilder private func helpDestination(_ route: HelpRoute) -> some View {
        switch route {
        case .scout:
            if let fixture = career.matchup(for: club) {
                MatchupBrief(game: career, club: club, opponent: fixture.home == club ? fixture.away : fixture.home)
            }
        case .freeAgents: FreeAgentsRoom(club: club)
        case .extend:
            if career.market?.phase == .retention { ExpiringContractsRoom(club: club) } else { PayrollRoom(club: club) }
        case .trade: TradeDesk(club: club)
        case .prospects: DraftRoom(club: club)
        case .payroll: PayrollRoom(club: club)
        case .cutdown: CutdownRoom(club: club)
        case .staff: StaffRoom(club: club)
        case .security: CareerOptions()
        case .schedule: SeasonScheduleRoom(career: career)
        case .news: LeagueFeedRoom(career: career)
        case .records: LeagueHistoryRoom()
        case .reserve: ReserveRoom(club: club)
        case .starters, .advance, .film, .standings: EmptyView()
        }
    }

    @ViewBuilder private func calendarDestination(_ event: CalendarEvent) -> some View {
        switch event.subject {
        case .deadline, .trade: TradeDesk(club: club)
        case .playoffs: SeasonScheduleRoom(career: career)
        case .injury:
            if let p = career.clubs[club].players.first(where: { $0.id == event.playerID }) {
                DepthChart(career: career, club: club, editable: true, startingAt: p.position)
            } else { DepthChart(career: career, club: club, editable: true) }
        case .scouting:
            if let id = event.playerID { ProspectCard(club: club, prospectID: id) }
            else { DraftRoom(club: club) }
        }
    }

    @ViewBuilder private func injuredStarterDepth(_ injuries: WeeklyStarterInjuries) -> some View {
        if injuries.players.count == 1, let player = injuries.players.first {
            DepthChart(career: career, club: club, editable: true, startingAt: player.position)
        } else {
            List(injuries.players) { player in
                NavigationLink {
                    DepthChart(career: career, club: club, editable: true, startingAt: player.position)
                } label: {
                    LabeledContent(career.marketLine(for: player, observer: club).text, value: WeeklyStarterInjuries.absence(player))
                }
            }.navigationTitle("New starter injuries").playerFiles()
        }
    }

    private static func ordinal(_ n: Int) -> String {
        switch n {
        case 1: return "1st"
        case 2: return "2nd"
        case 3: return "3rd"
        default: return "\(n)th"
        }
    }

    private func portrait(_ player: Athlete, clubID: Int) -> PlayerPortrait {
        PlayerPortrait(career: career.id, player: player.id, affiliation: career.clubs[clubID].name)
    }

    /// A desk row that opens another screen. The row's title is what VoiceOver and the UI tests read.
    private func deskLink<Destination: View>(_ row: DeskRow, id: String = "desk-row",
                                             @ViewBuilder to destination: @escaping () -> Destination) -> some View {
        VStack(spacing: 0) {
            NavigationLink { destination() } label: { row }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: row.spoken ?? row.title))
                .accessibilityValue(Text(verbatim: row.detail ?? ""))
                .accessibilityIdentifier(id)
            Divider()
        }
    }

    /// A desk row that acts in place.
    private func deskButton(_ row: DeskRow, id: String = "desk-row", action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) { row }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: row.spoken ?? row.title))
                .accessibilityValue(Text(verbatim: row.detail ?? ""))
                .accessibilityIdentifier(id)
            Divider()
        }
    }

    private func barButton(_ title: String, prominent: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { DeskBarLabel(title: title, prominent: prominent) }.buttonStyle(.plain)
    }

    // MARK: Club card

    private func hero(table: [TeamStanding]) -> some View {
        let team = career.clubs[club]
        let standing = table[club]
        let games = standing.wins + standing.losses + standing.ties
        let division = Standings.ranked(table.filter { $0.id / 4 == club / 4 })
        let place = division.firstIndex(where: { $0.id == club }).map { $0 + 1 }
        let placeText = games == 0 ? "" : (place.map { "\(Self.ordinal($0)) in the division" } ?? "")
        let phase = career.market?.phase
        let offseason = career.seasonEnded && phase != nil && phase != .season
        var figures = [DeskFigure(label: "Owner target", value: career.offices[club].condition)]
        if offseason {
            figures.append(DeskFigure(label: "Last season", value: standing.label))
            if let place { figures.append(DeskFigure(label: "Division", value: "\(Self.ordinal(place)) of \(division.count)")) }
        } else if career.week <= 18 {
            let pace = games == 0 ? 0 : Int((Double(2 * standing.wins + standing.ties) / Double(2 * games) * 17).rounded())
            figures.append(DeskFigure(label: "On pace", value: games == 0 ? "No games yet" : "\(pace)–\(17 - pace)"))
            let order = PlayoffPicture(schedule: career.schedule, conference: club / 16).order
            if games > 0, let seat = order.firstIndex(of: club) {
                figures.append(DeskFigure(label: "Seed now", value: "\(Self.ordinal(seat + 1)) · \(seat < 7 ? "In" : "Out")", good: seat < 7))
            }
        }
        let kicker = "\(String(career.personnelYear))  /  \(career.calendarPeriod.uppercased())"
        return OfficeHero(club: club, kicker: kicker, name: team.name, record: games == 0 ? "" : standing.label,
                          standing: placeText, figures: figures) {
            if offseason, let phase {
                let order: [LeaguePhase] = [.review, .retention, .freeAgency, .draft, .camp]
                PhaseTrack(steps: ["Review", "Retention", "Free agency", "Draft", "Camp", "Kickoff"],
                           current: order.firstIndex(of: phase) ?? 0)
            } else {
                // The season at a glance opens the schedule (#520).
                NavigationLink { SeasonScheduleRoom(career: career) } label: { SeasonStrip(marks: seasonMarks) }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the season schedule")
                    .accessibilityIdentifier("office-season-strip")
            }
        }
    }

    private var seasonMarks: [SeasonStrip.Mark] {
        (1...18).map { week in
            guard let game = career.schedule.first(where: { $0.week == week && $0.includes(club) }) else { return .bye }
            if game.played { return game.winner == club ? .win : (game.winner == nil ? .tie : .loss) }
            return week == career.week ? .now : .ahead
        }
    }

    // MARK: Next opponent

    private func matchupCard(_ fixture: Fixture, table: [TeamStanding]) -> some View {
        let other = fixture.home == club ? fixture.away : fixture.home
        let rival = career.clubs[other]
        let ours = table[club], theirs = table[other]
        let ourGames = ours.wins + ours.losses + ours.ties, theirGames = theirs.wins + theirs.losses + theirs.ties
        func perGame(_ points: Int, _ games: Int) -> Double { games == 0 ? 0 : Double(points) / Double(games) }
        func figure(_ value: Double) -> String { String(format: "%.1f", value) }
        var rows: [DeskComparison.Row] = []
        if ourGames > 0, theirGames > 0 {
            let scored = (perGame(ours.pointsFor, ourGames), perGame(theirs.pointsFor, theirGames))
            let allowed = (perGame(ours.pointsAgainst, ourGames), perGame(theirs.pointsAgainst, theirGames))
            rows = [
                DeskComparison.Row(label: "Points per game", oursText: figure(scored.0), theirsText: figure(scored.1),
                                   ours: scored.0, theirs: scored.1),
                DeskComparison.Row(label: "Points allowed", oursText: figure(allowed.0), theirsText: figure(allowed.1),
                                   ours: allowed.0, theirs: allowed.1),
                DeskComparison.Row(label: "Wins", oursText: String(ours.wins), theirsText: String(theirs.wins),
                                   ours: Double(ours.wins), theirs: Double(theirs.wins))
            ]
        }
        // The opponent's players are judged by our staff's read, never by their true ratings (#237).
        let reads = rival.players.map { ($0, career.proScoutingReport(for: $0, observer: club)) }
        let top = reads.max { ($0.1.low + $0.1.high, -$0.0.id) < ($1.1.low + $1.1.high, -$1.0.id) }
        let best = top.map { DeskPerson(portrait: portrait($0.0, clubID: other), name: $0.0.name,
                                        position: $0.0.position.rawValue, range: $0.1.range, file: .athlete($0.0)) }
        let record = theirGames == 0 ? "" : theirs.label
        return NavigationLink {
            MatchupBrief(game: career, club: club, opponent: other)
        } label: {
            DeskCard {
                DeskMatchup(kicker: "Next · \(career.weekName) · \(fixture.home == club ? "Home" : "Away")",
                            opponent: other, name: rival.name, line: record, rows: rows, best: best)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("office-matchup")
    }

    // MARK: To do

    private func injuryRow(_ injuries: WeeklyStarterInjuries) -> DeskRow {
        guard injuries.players.count == 1, let player = injuries.players.first else {
            return DeskRow(symbol: "cross.case", title: injuries.title, action: "Set depth", urgent: true)
        }
        let range = career.marketLine(for: player, observer: club).range
        return DeskRow(portrait: portrait(player, clubID: club), title: "\(player.position.rawValue) \(player.name)",
                       range: range, detail: "Starter · \(WeeklyStarterInjuries.absence(player))",
                       action: "Set depth", urgent: true, spoken: injuries.title, file: .athlete(player))
    }

    @ViewBuilder private var weekToDo: some View {
        let cleared = career.clearedFromIR(for: club)
        let events = career.officeCalendarEvents ?? []
        let deadline = career.calendarEvents?.contains(where: { $0.subject == .deadline }) != true ? career.tradeDeadlineNotice : nil
        let injuries = career.weeklyStarterInjuries(for: club)
        let answers = career.latestOfferAnswers
        let stoppedNotice = career.calendarEvents == nil ? career.calendarNotice : nil
        let clear = cleared.isEmpty && events.isEmpty && deadline == nil && injuries == nil && answers.isEmpty && stoppedNotice == nil
        DeskHeading(title: clear ? "All clear" : "Needs you", urgent: !clear)
        if let injuries {
            deskLink(injuryRow(injuries), id: "week-starter-injuries") { injuredStarterDepth(injuries) }
        }
        ForEach(Array(events.enumerated()), id: \.offset) { _, event in
            deskLink(DeskRow(symbol: "calendar.badge.exclamationmark",
                             title: event.subject == .deadline ? career.tradeDeadlineNotice ?? event.detail : event.detail,
                             action: "Open", urgent: true)) { calendarDestination(event) }
        }
        if let stoppedNotice {
            DeskNote(title: stoppedNotice)
            Divider()
        }
        if let first = cleared.first {
            if cleared.count == 1 {
                deskLink(DeskRow(portrait: portrait(first, clubID: club), title: "\(first.position.rawValue) \(first.name)",
                                 range: career.marketLine(for: first, observer: club).range,
                                 detail: "Cleared from injured reserve", action: "Review", urgent: true,
                                 spoken: "\(career.nameWithOverall(first, observer: club)) cleared · Review return",
                                 file: .athlete(first))) {
                    InjuryReturnRoom(playerID: first.id, club: club)
                }
            } else {
                deskLink(DeskRow(symbol: "arrow.uturn.up", title: "\(cleared.count) cleared from IR", action: "Review", urgent: true)) {
                    ReserveRoom(club: club)
                }
            }
        }
        if let deadline {
            deskLink(DeskRow(symbol: "clock", title: deadline, action: "Trade desk"), id: "week-trade-deadline") { TradeDesk(club: club) }
        }
        // Offers settle as the week is played. Their answers wait here (#468).
        if !answers.isEmpty {
            deskLink(DeskRow(symbol: "envelope.open", title: "Offer answers", detail: OfferAnswerTally.summary(answers), action: "Open"),
                     id: "week-offer-answers") { OfferAnswersRoom(club: club) }
        }
        // The last game sits under whatever needs the GM, with its box score one tap away (#500).
        if let last = career.previousClubGame(club) {
            DeskHeading(title: "Last game")
            LastGameCard(career: career, club: club, entry: last)
        }
        DeskHeading(title: "Optional this week")
        if career.week >= 15 {
            let field = PlayoffPicture(schedule: career.schedule, conference: club / 16)
            // The same board the League tab shows all year, not a second copy of it (#518).
            deskButton(DeskRow(symbol: "trophy", title: field.status(for: club, entering: career.week, name: { career.clubs[$0].name }),
                               action: "League"), id: "office-playoff-picture") {
                leagueBoard = .playoffs
                tab = .league
            }
        }
        deskLink(DeskRow(symbol: "list.bullet.rectangle", title: "Waiver wire report", action: "Open")) { WeeklyWaiverRoom(club: club) }
        if let update = career.developmentUpdate, update.club == club, update.year == career.year {
            deskLink(DeskRow(symbol: "chart.line.uptrend.xyaxis", title: "Development update",
                             detail: "After \(Career.weekName(update.week))", action: "Open",
                             spoken: "Development update · after \(Career.weekName(update.week))"),
                     id: "development-update") { DevelopmentUpdateRoom(club: club) }
        }
    }

    @ViewBuilder private func offseasonToDo(_ market: LeagueMarket) -> some View {
        let team = career.clubs[club]
        if market.phase == .retention {
            let review = market.retentionReview(for: team)
            if !review.players.isEmpty {
                DeskCard {
                    VStack(spacing: 6) {
                        HStack {
                            Text(verbatim: "EXPIRING · TOP \(min(4, review.players.count)) OF \(review.players.count)")
                            Spacer()
                            Text("OVR").scaledColumn(48, .trailing)
                            Text("AGE").scaledColumn(32, .trailing)
                        }
                        .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                        // The four best by overall, as the card's heading says (#543). The review lists them by snaps.
                        ForEach(Array(review.players.sorted { ($0.grade, -$0.id) > ($1.grade, -$1.id) }.prefix(4))) { player in
                            HStack(spacing: 8) {
                                PlayerPortraitView(portrait: portrait(player, clubID: club)).frame(width: 30, height: 33)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .accessibilityHidden(true)
                                Text(verbatim: "\(player.position.rawValue) \(player.name)").font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.8)
                                Spacer(minLength: 4)
                                RatingChip(range: career.marketLine(for: player, observer: club).range)
                                    .scaledColumn(48, .trailing)
                                Text(verbatim: String(player.age)).font(.subheadline).monospacedDigit()
                                    .foregroundStyle(Color.secondary).scaledColumn(32, .trailing)
                            }
                            .contentShape(Rectangle())
                            .opensPlayerFile(.athlete(player))
                        }
                    }
                }
            }
            // His own players who retired when the retention period opened (#542).
            let retired = (career.retirees ?? []).filter { $0.clubID == club && $0.year == career.year }
            if !retired.isEmpty {
                DeskHeading(title: retired.count == 1 ? "Retired this spring" : "Retired this spring · \(retired.count)")
                ForEach(retired) { retiree in
                    DeskRow(portrait: portrait(retiree.athlete, clubID: club),
                            title: "\(retiree.athlete.position.rawValue) \(retiree.athlete.name)",
                            range: career.marketLine(for: retiree.athlete, observer: club).range,
                            detail: "Retired at \(retiree.athlete.age)")
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("retired-\(retiree.id)")
                    Divider()
                }
            }
            DeskHeading(title: "Needs you", urgent: true)
            ForEach(career.actingCoordinatorJobs.filter { $0.year == career.year }) { job in
                CoordinatorOpeningLink(game: career, job: job).buttonStyle(.plain)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                Divider()
            }
            deskLink(DeskRow(symbol: "signature", title: "Review expiring contracts", detail: review.deadline,
                             action: "Review", urgent: !review.players.isEmpty)) { ExpiringContractsRoom(club: club) }
            DeskNote(title: "Franchise tag", detail: review.tagStatus)
            Divider()
        } else {
            DeskHeading(title: market.phase.rawValue)
        }
        switch market.phase {
        case .freeAgency:
            deskLink(DeskRow(symbol: "person.badge.plus", title: "Browse free agents", action: "Open", urgent: true)) {
                FreeAgentsRoom(club: club)
            }
            if market.round <= 1 {
                Text("Other clubs settle their opening bids before the first pick, even if you pass.")
                    .font(.footnote).foregroundStyle(Color.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        case .camp:
            if let report = career.campReport, report.club == club, report.year == career.year + 1 {
                let movers = report.movers(atLeast: 3).count
                deskLink(DeskRow(symbol: "chart.line.uptrend.xyaxis", title: "Camp report", detail: "\(movers) big changes",
                                 action: "Open", spoken: "Camp report · \(movers) big changes"), id: "camp-report") {
                    CampReportRoom(club: club)
                }
            }
            // The preseason game just played, and who it cost (#560).
            if let game = career.latestGame, case let .preseason(_, number)? = game.playedFixture, number == career.completedPreseasonGames {
                let home = game.homeID == club
                let ours = home ? game.homePoints : game.awayPoints, theirs = home ? game.awayPoints : game.homePoints
                let outcome = ours > theirs ? "W" : (ours < theirs ? "L" : "T")
                let rival = career.clubs[home ? game.awayID : game.homeID].name
                deskButton(DeskRow(symbol: "football", title: "Preseason game \(number) of 3",
                                   detail: "\(outcome) \(ours)-\(theirs) \(home ? "vs" : "at") \(rival)", action: "Game day"),
                           id: "preseason-result") { tab = .gameDay }
                let hurt = team.players.filter { $0.weeksOut > 0 }
                if !hurt.isEmpty {
                    deskLink(DeskRow(symbol: "cross.case", title: hurt.count == 1 ? "1 player injured" : "\(hurt.count) players injured",
                                     detail: hurt.prefix(3).map { "\($0.position.rawValue) \($0.name) \($0.weeksOut) wk" }.joined(separator: " · "),
                                     action: "Reserve"), id: "camp-injuries") { ReserveRoom(club: club) }
                }
            }
            ForEach(team.players.filter { career.isHoldingOut($0.id) }) { player in
                deskLink(DeskRow(portrait: portrait(player, clubID: club), title: "\(player.name) is holding out",
                                 range: career.marketLine(for: player, observer: club).range,
                                 detail: "Reports for Week 1 if unsigned", action: "Contract", urgent: true,
                                 spoken: "\(player.name) is holding out",
                                 file: .athlete(player)),
                         id: "holdout-\(player.id)") { PlayerContract(club: club, playerID: player.id) }
            }
            if career.remainingPreseasonGames > 0 {
                let resting = career.restPreseasonStarters == true
                deskButton(DeskRow(symbol: resting ? "bed.double" : "figure.run", title: "Preseason starters",
                                   detail: resting ? "Sitting out the preseason" : "Playing a quarter of game 1 and a half of game 2",
                                   action: resting ? "Play them" : "Rest them"), id: "preseason-starters") {
                    store.edit { try $0.setPreseasonRest(!resting) }
                }
                Text(career.preseasonStarterPlan)
                    .font(.footnote).foregroundStyle(Color.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            deskLink(DeskRow(symbol: "checklist", title: "Opening roster", detail: "\(team.players.count) / 53 on the active roster",
                             action: "Review", urgent: team.players.count != 53)) { CutdownRoom(club: club) }
            if !market.offers.isEmpty {
                deskButton(DeskRow(symbol: "checkmark.seal", title: "Resolve camp offers", action: "Resolve")) {
                    store.edit(feedback: .signing) { try $0.resolveMarketRound() }
                }
            }
            if !career.latestOfferAnswers.isEmpty {
                deskLink(DeskRow(symbol: "envelope.open", title: "Offer answers",
                                 detail: OfferAnswerTally.summary(career.latestOfferAnswers), action: "Open"),
                         id: "camp-offer-answers") { OfferAnswersRoom(club: club) }
            }
            deskLink(DeskRow(symbol: "figure.american.football", title: "Training camp", detail: "Position battles and camp movers", action: "Open")) { CampRoom(club: club) }
            deskLink(DeskRow(symbol: "graduationcap", title: "Undrafted rookies", action: "Open")) { DraftRoom(club: club) }
            // Injured reserve, the practice squad and the waiver wire, which camp otherwise hides on Personnel (#564).
            let lists = market.reserves
            deskLink(DeskRow(symbol: "cross.case", title: "Reserve lists",
                             detail: "Injured reserve \(lists?.injured[club]?.count ?? 0) · Practice squad \(lists?.practice[club]?.count ?? 0)",
                             action: "Open", spoken: "Reserve lists"), id: "camp-reserve-lists") { ReserveRoom(club: club) }
            deskLink(DeskRow(symbol: "list.bullet.rectangle", title: "Waiver wire",
                             detail: "\(lists?.waivers.count ?? 0) on waivers", action: "Open", spoken: "Waiver wire"),
                     id: "camp-waiver-wire") { WeeklyWaiverRoom(club: club) }
        // Review and the draft used to leave this list as a bare heading (#523).
        case .review:
            deskLink(DeskRow(symbol: "trophy", title: "Season recap and awards", action: "Open")) { LeagueHistoryRoom() }
        case .draft:
            deskLink(DeskRow(symbol: "list.number", title: "Open the draft board", action: "Open", urgent: true)) { DraftRoom(club: club) }
        default:
            EmptyView()
        }
        let undecided = career.fifthYearOptionCount
        if undecided > 0 {
            deskLink(DeskRow(symbol: "calendar.badge.plus", title: "Review fifth-year options",
                             detail: "\(undecided) undecided · \(undecided == 1 ? "lapses" : "lapse") when the season starts",
                             action: "Review", urgent: market.phase == .camp, spoken: "Review fifth-year options")) { FifthYearOptionsRoom() }
        }
        if [.freeAgency, .draft, .camp].contains(market.phase), let round = market.lastBiddingRound, round.year == career.year + 1 {
            deskLink(DeskRow(symbol: "list.number", title: "Last bidding round", action: "Open")) {
                BiddingRoundRoom(round: round, career: career, club: club)
            }
        }
    }

    // MARK: News

    @ViewBuilder private var news: some View {
        // The latest headlines sit on the desk; the whole wire is one tap further (#518).
        DeskHeading(title: "Latest league news")
        OfficeWireBrief(career: career)
        deskLink(DeskRow(symbol: "newspaper", title: "League wire", detail: "All news, moves, retirements and hires",
                         action: "Open")) { LeagueFeedRoom(career: career) }
        let played = career.schedule.filter(\.played)
        if let week = played.map(\.week).max() {
            // The GM's own game leads; the rest follow in schedule order.
            let games = played.filter { $0.week == week }.sorted { ($0.includes(club) ? 0 : 1, $0.id) < ($1.includes(club) ? 0 : 1, $1.id) }
            DeskHeading(title: "\(Career.weekName(week)) scores")
            SeasonArchiveReader(career: career, fixtures: Set(games.map(\.id))) { archive in
                DeskCard {
                    VStack(spacing: 4) {
                        ForEach(games) { game in
                            // Each score opens that game's box score (#520).
                            FixtureLink(career: career, fixture: game, archive: archive) { opens in
                                HStack(spacing: 8) {
                                    DeskScore(away: game.away, home: game.home, awayName: career.clubs[game.away].name,
                                              homeName: career.clubs[game.home].name, awayPoints: game.awayScore ?? 0,
                                              homePoints: game.homeScore ?? 0)
                                    if opens { FixtureArrow() }
                                }
                                .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("office-score-\(game.id)")
                            if game.id != games.last?.id { Divider() }
                        }
                    }
                }
            }
        } else {
            Text("No games have been played yet.").font(.subheadline).foregroundStyle(Color.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Club

    /// The injured players on the active roster, each a link to the depth chart at his position, then the reserve
    /// lists. Drawn on the Club desk and on the screen the Office's Injured figure opens (#520).
    @ViewBuilder private var medicalReport: some View {
        let injured = career.clubs[club].players.filter { $0.weeksOut > 0 }
        if injured.isEmpty {
            Text("No injuries on your active roster.").font(.subheadline).foregroundStyle(Color.secondary)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        // The row opens the depth chart at his position, where the GM answers the injury; his name opens his file (#520).
        ForEach(injured) { athlete in
            deskLink(DeskRow(portrait: portrait(athlete, clubID: club), title: "\(athlete.position.rawValue) \(athlete.name)",
                             range: career.marketLine(for: athlete, observer: club).range,
                             detail: WeeklyStarterInjuries.absence(athlete), action: "Depth", file: .athlete(athlete)),
                     id: "medical-\(athlete.id)") {
                DepthChart(career: career, club: club, editable: true, startingAt: athlete.position)
            }
        }
        if career.market != nil {
            deskLink(DeskRow(symbol: "cross.case", title: "Reserve lists", detail: "Injured reserve, practice squad, waivers",
                             action: "Open")) { ReserveRoom(club: club) }
        }
    }

    /// The medical report as a screen of its own: where the Office's Injured figure goes (#520).
    private var medicalRoom: some View {
        ScrollView {
            VStack(spacing: 6) { medicalReport }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Medical report")
        .navigationBarTitleDisplayMode(.inline)
        .playerFiles()
    }

    @ViewBuilder private var clubDesk: some View {
        let team = career.clubs[club]
        let owner = career.ownershipReport(for: club)
        DeskHeading(title: "Medical report")
        medicalReport
        DeskHeading(title: "Staff")
        DeskCard { ClubStaffCard(career: career, club: club) }
        deskLink(DeskRow(symbol: "person.2", title: "Manage staff", action: "Open")) { StaffRoom(club: club) }
        DeskHeading(title: "Owner")
        OwnerCard(career: career, club: club)
        if career.seasonEnded, let finish = career.history.last {
            DeskHeading(title: "Season review · \(String(finish.year))")
            SeasonReviewCard(career: career, club: club, champion: finish.champion)
        }
        DeskHeading(title: "Career")
        deskLink(DeskRow(symbol: "gearshape", title: "Settings", action: "Open")) { CareerOptions() }
        deskButton(DeskRow(symbol: "door.left.hand.open", title: "Retire as GM", action: "Retire")) { pendingStep = .retirement }
    }

    // MARK: Pinned bar

    private var barIsNeeded: Bool {
        guard career.seasonEnded else { return true }
        guard let phase = career.market?.phase else { return false }
        switch phase {
        case .review, .retention, .freeAgency, .draft: return true
        case .camp: return career.campFastForward != nil || career.remainingPreseasonGames > 0
        case .season: return false
        }
    }

    private var playingLabel: String { "Playing \(career.weekName.lowercased())" }

    @ViewBuilder private func actionBar(fixture: Fixture?) -> some View {
        if barIsNeeded {
            HStack(spacing: 6) {
                if !career.seasonEnded {
                    barButton("Advance \(career.weekName.lowercased())") { store.edit(label: playingLabel) { try $0.advanceWeek() } }
                    if fixture != nil {
                        Button {
                            watchWeek = career.week
                            store.edit(label: playingLabel) { try $0.advanceWeek() }
                        } label: { DeskBarLabel(title: "Watch", prominent: false, width: 72) }
                            .buttonStyle(.plain).accessibilityLabel("Watch this game")
                    }
                    Button { showAdvance = true } label: {
                        DeskBarLabel(title: "Sim to", prominent: false, width: 72)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Advance several weeks")
                } else if let market = career.market {
                    switch market.phase {
                    case .review:
                        barButton("Open retention period") { store.edit(label: "Opening the retention period") { try $0.openRetention() } }
                    case .retention:
                        barButton("Open free agency") { pendingStep = .freeAgency }
                    case .freeAgency:
                        barButton("Resolve bidding round \(market.round)") {
                            openRoundAfterResolve = market.offers.contains { $0.clubID == club }
                            store.edit(feedback: .offer, label: "Resolving bidding round \(market.round)") { try $0.resolveMarketRound() }
                        }
                        barButton("Start the draft", prominent: false) { pendingStep = .draft }
                    case .draft:
                        NavigationLink { DraftRoom(club: club) } label: { DeskBarLabel(title: "Make your draft pick") }
                            .buttonStyle(.plain)
                    case .camp:
                        if let advance = career.campFastForward {
                            barButton(advance.title) {
                                if advance.reviewRoster {
                                    openCutdownAfterSim = true
                                    store.edit(label: "Playing the rest of the preseason") { try $0.finishPreseason() }
                                } else { pendingStep = .season(simulatesPreseason: career.remainingPreseasonGames > 0) }
                            }
                        }
                        if career.remainingPreseasonGames > 0 {
                            barButton("Play preseason game \(career.completedPreseasonGames + 1) of 3", prominent: career.campFastForward == nil) {
                                store.edit(label: "Playing a preseason game") { try $0.playPreseason() }
                            }
                        }
                    case .season:
                        EmptyView()
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
    }

    // MARK: The office

    private var office: some View {
        let team = career.clubs[club]
        let table = Standings.table(career.schedule)
        let fixture = career.seasonEnded ? nil : career.matchup(for: club)
        return ScrollView {
            VStack(spacing: 10) {
                hero(table: table)
                if let fixture {
                    matchupCard(fixture, table: table)
                } else if !career.seasonEnded, career.week <= 18 {
                    DeskCard { Text("Your club has a bye this week.").font(.subheadline.weight(.semibold)) }
                }
                let tiles = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                tiles {
                    // Each figure opens the screen behind it (#520).
                    if let market = career.market {
                        let room = money(market.capRoom(for: team))
                        NavigationLink { PayrollRoom(club: club) } label: { OfficeTile(value: room, label: "Cap room", linked: true) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Cap room")
                            .accessibilityValue(room)
                            .accessibilityHint("Opens the payroll")
                            .accessibilityIdentifier("office-cap-room")
                    }
                    NavigationLink {
                        DepthChart(career: career, club: club, editable: true, showing: .roster)
                    } label: { OfficeTile(value: "\(team.players.count)", label: "Active roster", linked: true) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens the roster table")
                        .accessibilityIdentifier("office-active-roster")
                    NavigationLink { medicalRoom } label: {
                        OfficeTile(value: "\(team.players.filter { $0.weeksOut > 0 }.count)", label: "Injured", linked: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the medical report")
                    .accessibilityIdentifier("office-injured")
                }
                Picker("Desk", selection: $deskTab) {
                    ForEach(OfficeDeskTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("office-desk")
                VStack(spacing: 6) {
                    switch deskTab {
                    case .todo:
                        if !career.seasonEnded { weekToDo }
                        else if let market = career.market { offseasonToDo(market) }
                    case .news: news
                    case .club: clubDesk
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar(fixture: fixture) }
        .playerFiles()
        .navigationTitle("Office")
        .navigationDestination(isPresented: $showCutdown) { CutdownRoom(club: club) }
        .navigationDestination(isPresented: $showRound) {
            if let round = career.market?.lastBiddingRound { BiddingRoundRoom(round: round, career: career, club: club) }
        }
        .onChange(of: store.busy) { _, busy in
            guard !busy else { return }
            if openRoundAfterResolve {
                openRoundAfterResolve = false
                // Who accepted and who declined, with the GM's own offers first.
                showRound = store.error == nil && store.career?.market?.lastBiddingRound?.entries.contains { $0.bid != nil } == true
            }
            guard openCutdownAfterSim else { return }
            openCutdownAfterSim = false
            showCutdown = store.error == nil && store.career?.market?.phase == .camp && store.career?.remainingPreseasonGames == 0
        }
        .navigationBarTitleDisplayMode(.inline)
        // A sheet, not a confirmation dialog: on iOS 26 a dialog on this list opens as a popover away from the
        // button and hides its cancel action.
        .sheet(isPresented: $showAdvance) { AdvanceSheet(career: career, club: club).environmentObject(store) }
        .sheet(item: $pendingStep) { step in
            SeasonStepSheet(career: career, club: club, step: step, confirm: {
                pendingStep = nil
                switch step {
                case .freeAgency: store.edit(label: "Opening free agency") { try $0.openFreeAgency() }
                case .draft:
                    // Outstanding offers settle before the first pick. Show how they ended.
                    openRoundAfterResolve = career.market?.offers.contains { $0.clubID == club } == true
                    store.edit(label: "Setting up the draft") { try $0.beginDraft(live: true) }
                case .season: store.edit(label: "Starting the new season") { try $0.startNextSeason() }
                case .retirement: store.edit { $0.retireGM() }
                }
            }, cancel: { pendingStep = nil })
        }
        // A gear, not "Careers": leaving the career is one of the settings, and its label says the career is saved (#519).
        .toolbar {
            // The coaching staff is one tap from the first screen (#500).
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink("Staff") { StaffRoom(club: club) }.accessibilityIdentifier("office-staff")
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { CareerOptions() } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
                    .accessibilityIdentifier("career-settings")
            }
        }
    }
}

/// One figure the GM checks every week, on the office's first screen (#281).
struct OfficeTile: View {
    let value, label: String
    /// True when the tile opens a screen: it then carries an arrow.
    var linked = false
    var body: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(Color.primary)
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if linked { FixtureArrow() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The camp battles link on Office opens training camp on the position battles (#494).
private struct CampRoom: View {
    let club: Int

    var body: some View { TrainingCampRoom(club: club, tab: .battles) }
}

/// What a button on the depth chart opens.
private enum TeamRoute: Hashable { case returnDepth, leaders, stats, development }

/// The Team tab (#485): the club's figures, then the depth chart as a rail of position cards over one position's
/// table, or the whole roster as one sortable table.
struct DepthChart: View {
    private struct ScoutingRequest: Hashable {
        let career, revision: UUID
        let club: Int
        let position: Position
        let columns: DepthColumns

        var figures: Self {
            Self(career: career, revision: revision, club: club, position: position, columns: .figures)
        }

        var skills: Self {
            Self(career: career, revision: revision, club: club, position: position, columns: .skills)
        }
    }

    @EnvironmentObject var store: FrontOffice
    let career: Career
    let club: Int
    let editable: Bool
    @State private var position: Position
    @State private var unit: DepthUnit
    @State private var view: TeamView
    @State private var columns = DepthColumns.figures
    @State private var scoutingRevision = UUID()
    @State private var scouting: [ScoutingRequest: DepthChartScouting] = [:]
    @State private var scoutingReader = DepthChartScoutingReader()
    @State private var openPlayer: Int?
    /// The player whose file is open, kept so the file stays up after he leaves the roster (a release from his file).
    @State private var opened: Athlete?
    @State private var route: TeamRoute?
    /// The auto sort waiting for the GM's yes (#586).
    @State private var pendingSort: MoveConfirmation?
    init(career: Career, club: Int, editable: Bool, startingAt position: Position = .qb, showing view: TeamView = .depth) {
        self.career = career
        self.club = club
        self.editable = editable
        _view = State(initialValue: view)
        _position = State(initialValue: position)
        _unit = State(initialValue: DepthUnit(holding: position))
    }
    var body: some View {
        let team = career.clubs[club]
        let request = ScoutingRequest(career: career.id, revision: scoutingRevision, club: club,
                                      position: position, columns: columns)
        let read = scouting[request] ?? scouting[request.figures] ?? scouting[request.skills]
        let duty = view == .depth && position == .k ? team.emergencyPlacekickDuty : nil
        Group {
          if view == .roster {
            RosterTable(career: career, club: club, editable: editable, view: $view)
          } else {
          List {
            Section {
                TeamViewPicker(selection: $view)
                summary(team)
                DepthUnitPicker(selection: $unit)
                PositionRail(career: career, club: club, positions: unit.positions, selection: $position)
                if editable { links }
                if let duty {
                    NavigationLink {
                        AthleteCard(athlete: duty.player, line: career.statistics[duty.player.id], depthClub: editable ? club : nil)
                    } label: {
                        VStack(alignment: .leading) {
                            Text("Emergency kicker · " + (read?.emergencyKicker ?? duty.player.name))
                            Text(duty.report).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            DepthLadderSection(career: career, club: club, position: position, editable: editable,
                               columns: $columns, scouting: read?.players ?? [:],
                               open: { opened = $0; openPlayer = $0.id })
          }
          .task(id: request) {
              guard scouting[request] == nil, (request.columns == .skills || scouting[request.skills] == nil),
                    let result = await scoutingReader.read(in: career, club: request.club, position: request.position,
                                                           includeSkills: request.columns == .skills, emergencyKicker: duty?.player),
                    !Task.isCancelled, scoutingRevision == request.revision,
                    position == request.position, columns == request.columns else { return }
              scouting[request] = result
          }
          .onChange(of: unit) { _, next in
              if !next.positions.contains(position), let first = next.positions.first { position = first }
          }
          }
        }.navigationTitle(view == .depth ? "Depth chart" : "Roster").playerFiles()
            .confirmsMove($pendingSort)
            .navigationDestination(item: $openPlayer) { id in
                if let player = team.players.first(where: { $0.id == id }) ?? (opened?.id == id ? opened : nil) {
                    AthleteCard(athlete: player, line: career.statistics[player.id], depthClub: editable ? club : nil)
                }
            }
            .navigationDestination(item: $route) { route in
                switch route {
                case .returnDepth: ReturnDepthRoom(club: club)
                case .leaders: StatLeadersRoom(game: career, club: club, showsTeam: true)
                case .stats: SeasonStatsRoom(game: career, club: club)
                case .development: DevelopmentUpdateRoom(club: club)
                }
            }
            .onReceive(store.$career.dropFirst()) { _ in
                scoutingRevision = UUID()
                scouting.removeAll()
            }
            .toolbar {
                if editable {
                    // The coaches belong with the team: the staff table is one tap from the depth chart (#500).
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink("Staff") { StaffRoom(club: club) }.accessibilityIdentifier("team-staff")
                    }
                }
            }
    }

    /// The club's roster count, cap room and injuries in one line of figures.
    private func summary(_ team: GameClub) -> some View {
        var items: [(label: String, value: String)] = [(label: "Players", value: String(team.players.count))]
        if let market = career.market { items.append((label: "Cap room", value: money(market.capRoom(for: team)))) }
        items.append((label: "Injured", value: String(team.players.filter { $0.weeksOut > 0 }.count)))
        return FigureStrip(items: items)
            .listRowSeparator(.hidden)
            .accessibilityIdentifier("team-summary")
    }

    /// Return depth, the team's leaders and the club's stats as labelled buttons (#518), with the latest
    /// development update beside them once there is one.
    private var links: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                linkButton("Return depth", symbol: "arrow.uturn.backward", id: "return-depth") { route = .returnDepth }
                linkButton("Team leaders", symbol: "list.number", id: "team-leaders") { route = .leaders }
            }
            HStack(spacing: 8) {
                linkButton("Club stats", symbol: "chart.bar.xaxis", id: "club-season-stats") { route = .stats }
                Menu {
                    Button("Sort \(position.depthPlural)") { askToSort([position]) }
                        .accessibilityIdentifier("auto-sort-position")
                    Button("Sort the whole depth chart") { askToSort(nil) }
                        .accessibilityIdentifier("auto-sort-all")
                } label: {
                    linkLabel("Auto sort", symbol: "arrow.up.arrow.down")
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("auto-sort")
                if let update = career.developmentUpdate, update.club == club {
                    linkButton("Development", symbol: "chart.line.uptrend.xyaxis", id: "team-development") { route = .development }
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 8, trailing: 12))
    }

    private func linkButton(_ title: String, symbol: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { linkLabel(title, symbol: symbol) }
        .buttonStyle(.borderless)
        .accessibilityIdentifier(id)
    }

    private func linkLabel(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
            .labelStyle(.titleAndIcon)
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color(uiColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
    }

    /// Auto sort (#586): the best healthy players first by the GM's own true overalls, at one position or
    /// everywhere. It replaces an order he set by hand, so it shows what changes and asks first.
    private func askToSort(_ positions: [Position]?) {
        let preview = career.depthSortPreview(for: club, positions: positions)
        let place = positions?.first?.depthPlural
        guard !preview.changesNothing else {
            store.toast = ActionToast(text: place.map { "Your \($0) are already in order" } ?? "Your depth chart is already in order")
            return
        }
        var figures: [(label: String, value: String)] = []
        if positions == nil { figures.append((label: "Positions changed", value: String(preview.positions.count))) }
        figures.append((label: "Players moved", value: String(preview.moved)))
        figures.append((label: "Starting jobs changed", value: String(preview.starters.count)))
        pendingSort = MoveConfirmation(
            title: "Auto sort",
            summary: "Healthy players go first, best overall on top, "
                + (place.map { "at \($0)" } ?? "at every position") + ". This replaces the order you set by hand there.",
            figures: figures,
            lists: [(heading: "New starters", lines: career.depthSortLines(preview, club: club))],
            confirm: place.map { "Sort \($0)" } ?? "Sort the whole depth chart", keep: "Keep my order"
        ) {
            store.edit(feedback: .depthChart, done: place.map { "Your \($0) are sorted" } ?? "Depth chart sorted") {
                $0.autoSortDepthChart(for: club, positions: positions)
            }
        }
    }
}

private struct PlayerFileSeasonRequest: Equatable {
    let career: UUID
    let year, week, completedSeasons, player: Int
    let phase: LeaguePhase?
    let position: Position
    let liveLine: PlayerLine?

    init(_ career: Career, athlete: Athlete) {
        self.career = career.id
        year = career.year
        week = career.week
        completedSeasons = career.history.count
        player = athlete.id
        phase = career.market?.phase
        position = athlete.position
        liveLine = career.statistics[athlete.id]
    }
}

private struct PlayerFileChartRequest: Equatable {
    let file: PlayerFileSeasonRequest
    let season: Int
}

private struct PlayerFileSeasonOverview {
    struct RecentSeason {
        let year: Int
        let line: PlayerLine
        let splits: [String]
        /// The season's leading figures with their league rank, for the tiles above the table (#486).
        let tiles: [FileTile]
    }

    let grades: [(year: Int, overall: Int)]
    let development: PlayerSeason?
    let recent: RecentSeason?
}

private extension LeagueHistoryReader {
    func playerSeasonOverview(in career: Career, athlete: Athlete) -> PlayerFileSeasonOverview? {
        guard !Task.isCancelled else { return nil }
        let seasons = career.priorSeasons(athlete.id)
        let grades = seasons.compactMap { season in season.grade.map { (year: season.year, overall: $0) } }
        let development = seasons.last { $0.development != nil }
        guard !Task.isCancelled else { return nil }

        let recent: PlayerFileSeasonOverview.RecentSeason?
        if career.exhibitionWorkIfOnlyGameFilm(for: athlete, history: seasons) == nil,
           let season = career.latestStatSeason(for: athlete.id, history: seasons) {
            let splits = career.statClubSplits(for: athlete.id, year: season.year, at: athlete.position, history: seasons)
            let group = StatGroup.groups(for: athlete.position, lines: [season.line]).first
            let tiles = (group?.tableColumns.prefix(4) ?? []).map { column in
                FileTile(label: column.short, value: column.text(season.line),
                         note: career.seasonStatRank(of: athlete.id, in: column, year: season.year)
                            .map { rankOrdinal($0) + " in league" } ?? "")
            }
            recent = .init(year: season.year, line: season.line, splits: splits, tiles: tiles)
        } else {
            recent = nil
        }
        guard !Task.isCancelled else { return nil }
        return PlayerFileSeasonOverview(grades: Array(grades.suffix(8)), development: development, recent: recent)
    }

    func playerGameChart(in career: Career, athlete: Athlete, year: Int) -> PlayerGameChart? {
        try? career.gameChart(for: athlete, season: year, checkingCancellation: Task.checkCancellation)
    }
}

private struct PlayerCareerDetails {
    let protection: String?
    let years: [CareerYear]
    let medicalReports: [String]
}

private struct PlayerDevelopmentDetails {
    struct Current {
        let read: PlayerDevelopmentRead
        let room: String
        let mentoring: Int
    }

    let prospect: Prospect?
    let current: Current?
}

private extension LeagueHistoryReader {
    func playerDevelopmentDetails(in career: Career, athlete: Athlete, observer: Int?,
                                  onMarket: Bool) -> PlayerDevelopmentDetails? {
        guard !Task.isCancelled else { return nil }
        let prospect = career.collegeFile(for: athlete.id)
        guard !Task.isCancelled else { return nil }
        let current = observer.flatMap { observer -> PlayerDevelopmentDetails.Current? in
            guard let read = career.playerDevelopmentRead(of: athlete, observer: observer) else { return nil }
            let potential = read.potential
            let grade = RatingSpan(career.displayedProGrade(athlete, observer: observer, onMarket: onMarket).grade)
            let room = potential.peaked ? "At peak" : grade.map { "Up to +\(max(0, potential.high - $0.middle))" } ?? potential.text
            return .init(read: read, room: room, mentoring: career.mentoringRating(of: athlete, observer: observer))
        }
        return Task.isCancelled ? nil : PlayerDevelopmentDetails(prospect: prospect, current: current)
    }
}

struct AthleteCard: View {
    private struct DevelopmentRequest: Equatable {
        let career: UUID
        let player: Int
        let observer: Int?
        let revision: UUID
    }

    private typealias Affiliation = (club: Int?, status: String?, retired: Bool)

    private struct HistoryRequest: Equatable {
        let career: UUID
        let year, week, completedSeasons, player, currentTransactions: Int
        let phase: LeaguePhase?

        init(_ career: Career, player: Int) {
            self.career = career.id
            year = career.year
            week = career.week
            completedSeasons = career.history.count
            currentTransactions = career.market?.transactionCount(in: career.personnelYear) ?? 0
            self.player = player
            phase = career.market?.phase
        }
    }

    @EnvironmentObject var store: FrontOffice
    private let subject: Athlete
    private let subjectLine: PlayerLine?
    var depthClub: Int?
    /// The list this file was opened from, in its order, so the GM can step to the next player (#486).
    private let siblings: [Athlete]
    @State private var stepped: Athlete?
    @State private var chosenArea: PlayerFileArea?
    @State private var tradeRevision = UUID()
    @State private var loadedTrade: (request: PlayerFileTradeRequest, quote: PlayerTradeQuote?)?
    @State private var releasing = false
    @State private var loadedOverview: (request: PlayerFileSeasonRequest, overview: PlayerFileSeasonOverview)?
    @State private var loadedChart: (request: PlayerFileChartRequest, chart: PlayerGameChart?)?
    @State private var loadedAlignment: (request: ReceivingAlignmentRequest, periods: [ReceivingAlignmentPeriod])?
    @State private var loadedHonors: (request: HistoryRequest, awards: [String])?
    @State private var loadedMoves: (request: HistoryRequest, moves: [String])?
    @State private var loadedDetails: (request: HistoryRequest, details: PlayerCareerDetails)?
    @State private var developmentRevision = UUID()
    @State private var loadedDevelopment: (request: DevelopmentRequest, details: PlayerDevelopmentDetails)?
    private var receivesRoutes: Bool { [.wr, .te].contains(athlete.position) }
    private var athlete: Athlete { stepped ?? subject }
    private var line: PlayerLine? { stepped == nil ? subjectLine : store.career?.statistics[athlete.id] }

    init(athlete: Athlete, line: PlayerLine?, depthClub: Int? = nil, siblings: [Athlete] = []) {
        subject = athlete
        subjectLine = line
        self.depthClub = depthClub
        self.siblings = siblings
    }

    var body: some View {
        List {
            if let career = store.career {
                let file = career.playerAffiliation(athlete.id)
                // A retired player's file is his record: statistics, then how he developed.
                let areas: [PlayerFileArea] = file.retired ? [.stats, .development] : PlayerFileArea.allCases
                let area = chosenArea.flatMap { areas.contains($0) ? $0 : nil } ?? areas[0]
                // The card's change since last season and the rating arrows read the season reviews too.
                let request = PlayerFileSeasonRequest(career, athlete: athlete)
                let overview = request == loadedOverview?.request ? loadedOverview?.overview : nil
                Section {
                    header(career, file: file, overview: overview)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    PlayerFileAreaStrip(areas: areas, selection: Binding(get: { area }, set: { chosenArea = $0 }))
                }
                .task(id: request) {
                    guard loadedOverview?.request != request,
                          let result = await LeagueHistoryReader.shared.playerSeasonOverview(in: career, athlete: athlete),
                          !Task.isCancelled else { return }
                    loadedOverview = (request, result)
                }
                switch area {
                case .ratings: ratingsArea(career, file: file, overview: overview)
                case .stats: statsArea(career, overview: overview)
                case .development: developmentArea(career, file: file, overview: overview)
                case .contract: contractArea(career, file: file)
                }
            } else { Text(athlete.name).font(.headline) }
        }
        .navigationTitle("Player file")
        .playerFiles()
        .onReceive(store.$career.dropFirst()) { _ in
            developmentRevision = UUID()
            loadedDevelopment = nil
        }
        .sheet(isPresented: $releasing) { ReleaseSheet(playerID: athlete.id).environment(\.openPlayerFile, nil) }
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar }
        .onReceive(store.$career.dropFirst()) { _ in
            tradeRevision = UUID()
            loadedTrade = nil
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if siblings.count > 1, let index = siblings.firstIndex(where: { $0.id == athlete.id }) {
                    Button { stepped = siblings[index - 1] } label: { Image(systemName: "chevron.up") }
                        .disabled(index == 0)
                        .accessibilityLabel("Previous player")
                        .accessibilityIdentifier("player-previous")
                    Button { stepped = siblings[index + 1] } label: { Image(systemName: "chevron.down") }
                        .disabled(index == siblings.count - 1)
                        .accessibilityLabel("Next player")
                        .accessibilityIdentifier("player-next")
                }
            }
        }
    }

    /// The moves for this player, pinned under the file: the GM's own signed player can be extended, shopped
    /// or released, and a rival's player opens a trade for him with his club's price above the button.
    @ViewBuilder private var actionBar: some View {
        if let career = store.career, let club = career.userClub {
            let file = career.playerAffiliation(athlete.id)
            let deal = career.market?.contracts[athlete.id]
            if deal != nil, file.club == club, file.status == nil {
                HStack(spacing: 8) {
                    NavigationLink { PlayerContract(club: club, playerID: athlete.id) } label: { FileBarLabel(title: "Extend") }
                        .accessibilityIdentifier("player-contract-desk")
                    if career.tradeWindowOpen, (deal?.years ?? 0) > 0 {
                        NavigationLink { ShopOffersRoom(club: club, assets: TradeAssets(players: [athlete.id])) } label: {
                            FileBarLabel(title: "Trade", kind: .plain)
                        }
                        .accessibilityIdentifier("player-shop")
                    }
                    Button { releasing = true } label: { FileBarLabel(title: "Release", kind: .danger) }
                        .accessibilityIdentifier("release-player")
                }
                .buttonStyle(.plain)
                .padding(.horizontal).padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(.regularMaterial)
            } else if let request = tradeRequest(in: career, file: file) {
                let loaded = loadedTrade?.request == request ? loadedTrade : nil
                Group {
                    if let quote = loaded?.quote {
                        VStack(spacing: 6) {
                            Text(verbatim: "\(career.clubs[request.owner].name) asks \(quote.equivalent)")
                                .font(.footnote).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.7)
                                .accessibilityIdentifier("player-trade-bar-price")
                            NavigationLink {
                                TradeProposalRoom(club: club, partner: request.owner,
                                                  receiving: TradeAssets(players: [request.player]), asksOnOpen: true)
                            } label: { FileBarLabel(title: "Trade for \(athlete.name)") }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("player-trade-for")
                        }
                    } else if loaded == nil {
                        ProgressView("Loading trade price…")
                    }
                }
                .padding(.horizontal).padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(.regularMaterial)
                .task(id: request) {
                    guard loadedTrade?.request != request else { return }
                    let quote = await LeagueHistoryReader.shared.playerTradeQuote(
                        in: career, player: request.player, owner: request.owner
                    )
                    guard !Task.isCancelled, tradeRevision == request.revision,
                          athlete.id == request.player else { return }
                    loadedTrade = (request, quote)
                }
            }
        }
    }

    private func tradeRequest(in career: Career, file: Affiliation) -> PlayerFileTradeRequest? {
        guard let club = career.userClub, let owner = file.club, owner != club, file.status == nil,
              career.tradeWindowOpen, career.market?.contracts[athlete.id] != nil else { return nil }
        return PlayerFileTradeRequest(career: career.id, player: athlete.id, owner: owner, revision: tradeRevision)
    }

    /// The short tags under the card: his place on the depth chart, his roster status, his health and, for the
    /// GM's own player, his morale.
    private func heroTags(_ career: Career, file: Affiliation) -> [String] {
        var tags: [String] = []
        if let club = file.club, file.status == nil,
           let rank = career.clubs[club].depth(at: athlete.position).firstIndex(where: { $0.id == athlete.id }) {
            tags.append("\(athlete.position.rawValue)\(rank + 1)")
        }
        if let status = file.status { tags.append(status) }
        if !file.retired { tags.append(athlete.weeksOut > 0 ? "Out \(athlete.weeksOut) wk" : "Healthy") }
        if file.club != nil, file.club == career.userClub, let morale = career.morale(of: athlete) {
            tags.append("Morale: \(morale.level.label.lowercased())")
        }
        return tags
    }

    /// The GM's players at this player's position, best first, with him among them. For a player on another
    /// club or on the market, he is placed by the staff's read, to show where he would rank.
    private func positionRoom(_ career: Career, file: Affiliation) -> (title: String, members: [RoomMember])? {
        guard let club = career.userClub, !file.retired else { return nil }
        let own = file.club == club
        var ranked = career.clubs[club].depth(at: athlete.position).map { player in
            (player: player, range: career.displayedProGrade(player, observer: club).grade)
        }
        if !ranked.contains(where: { $0.player.id == athlete.id }) {
            guard !own else { return nil }
            ranked.append((player: athlete, range: career.displayedProGrade(athlete, observer: club, onMarket: file.club == nil).grade))
        }
        guard ranked.count > 1 else { return nil }
        ranked.sort { left, right in
            let a = RatingSpan(left.range)?.middle ?? 0, b = RatingSpan(right.range)?.middle ?? 0
            return a == b ? left.player.id < right.player.id : a > b
        }
        // A read is a wider chip than a known rating, so a row with one holds four players.
        let limit = ranked.contains { Int($0.range) == nil } ? 4 : 5
        var shown = Array(ranked.prefix(limit))
        if !shown.contains(where: { $0.player.id == athlete.id }), let subject = ranked.first(where: { $0.player.id == athlete.id }) {
            shown[shown.count - 1] = subject
        }
        let members = shown.map { RoomMember(id: $0.player.id, name: $0.player.name, range: $0.range, isSubject: $0.player.id == athlete.id,
                                              file: $0.player.id == athlete.id ? nil : .athlete($0.player)) }
        return (own ? "Our \(athlete.position.rawValue) room" : "Where he would rank with us", members)
    }

    /// The card that opens the file: who he is, the club's overall, its potential read and his contract.
    @ViewBuilder private func header(_ career: Career, file: Affiliation, overview: PlayerFileSeasonOverview?) -> some View {
        let contract = career.market.flatMap { market in
            market.contracts[athlete.id].map { market.contractLabel(for: athlete.id, currentTerms: "\($0.years) yr · \(money($0.originalAnnual))/yr") }
        }
        let affiliation = file.club.map { career.clubs[$0].name } ?? (file.retired ? "League archive" : "Free agent")
        let assessment = file.retired ? nil
            : career.displayedProGrade(athlete, observer: career.userClub ?? file.club ?? 0, onMarket: file.club == nil)
        let filedGrade = overview.map { summary in summary.grades.last.map { String($0.overall) } ?? "Not filed" }
        let grade = assessment?.grade ?? filedGrade ?? "Loading…"
        let potential = file.retired ? nil : (career.userClub ?? file.club).map { career.potentialRead(of: athlete, observer: $0) }
        let deal = career.market?.contracts[athlete.id]
        let finalYear = deal.map { career.personnelYear + $0.years + (career.market?.extensions[athlete.id]?.years ?? 0) - 1 }
        // The change is his true overall now against the grade his last season closed on, for the GM's own player.
        let own = file.club != nil && file.club == career.userClub
        let change = own ? Int(grade).flatMap { now in overview?.grades.last.map { now - $0.overall } } : nil
        PlayerFileHero(portrait: PlayerPortrait(career: career.id, player: athlete.id, affiliation: affiliation),
                       name: athlete.name, detail: "\(athlete.position.rawValue) · Age \(athlete.age) · \(affiliation)",
                       gradeLabel: assessment == nil ? "Last filed" : (Int(grade) == nil ? "Staff read" : "Overall"),
                       grade: grade, change: change, potential: potential,
                       moneyLabel: deal == nil ? "Contract" : "Salary",
                       money: deal.map { money($0.originalAnnual) } ?? (file.retired ? "Retired" : contract ?? "Unsigned"),
                       moneyDetail: finalYear.map { "a year through \(String($0))" } ?? "",
                       tags: heroTags(career, file: file))
            .accessibilityIdentifier("player-card")
    }

    /// Every rating behind his overall, then his job and standing with the club.
    @ViewBuilder private func ratingsArea(_ career: Career, file: Affiliation, overview: PlayerFileSeasonOverview?) -> some View {
        if let observer = career.userClub {
            // A club sees the season's rise and fall only for a player whose review it wrote (#237).
            let review = overview?.development?.development
            let seen = review?.club == observer && file.club == observer ? review : nil
            let changes = Dictionary([seen?.gain.map { ($0.rawValue, true) }, seen?.loss.map { ($0.rawValue, false) }].compactMap { $0 },
                                     uniquingKeysWith: { first, _ in first })
            PlayerRatingsSection(readings: career.skillReadings(for: athlete, observer: observer),
                                 notes: athlete.position == .qb ? [PersonnelSkill.speed.rawValue:
                                    "His rushing rating: scrambles and designed runs. Not counted in his overall."] : [:],
                                 changes: changes)
        }
        Section("Role and status") {
            SheetFact(label: "Availability", value: athlete.weeksOut > 0 ? "Out \(athlete.weeksOut) weeks" : "Available",
                      tone: athlete.weeksOut > 0 ? .bad : .good)
            if let club = depthClub, career.userClub == club,
               let rank = career.clubs[club].depth(at: athlete.position).firstIndex(where: { $0.id == athlete.id }) {
                SheetFact(label: "Depth chart", value: "\(athlete.position.rawValue)\(rank + 1)")
                if rank > 0 {
                    Button("Move to first on the depth chart") { store.edit(feedback: .depthChart) { $0.moveOnDepthChart(athlete.id, to: 0, for: club) } }
                }
            }
            if let exhibition = career.exhibitionWorkIfOnlyGameFilm(for: athlete) {
                Text(exhibition).font(.subheadline.weight(.semibold))
            }
            if let observer = career.userClub, file.club == observer,
               file.status == nil || file.status == "Practice squad",
               let practice = career.scoutingPracticeNote(for: athlete, observer: observer,
                                                          limitedFilmOnly: file.status != "Practice squad") {
                Text(practice).font(.caption).foregroundStyle(.secondary)
            }
            if let team = file.club, let observer = career.userClub,
               let fit = career.backfieldAssessment(for: athlete, observer: observer) {
                SheetFact(label: "Staff view", value: fit)
                SheetFact(label: "Coach assignment", value: PlayerRole.preferred(at: .rb, in: career.clubs[team].plan).name)
            }
            if let team = file.club, let decision = career.openingWeekQuarterbackDecision(for: athlete, club: team) {
                Text(decision)
            }
            if let team = file.club, let cover = career.clubs[team].emergencyPlacekickDuty, cover.player.id == athlete.id {
                SheetFact(label: "Emergency kicker", value: cover.report)
            } else if let kicking = athlete.placekickReport {
                SheetFact(label: "Placekicking", value: kicking)
            }
            if receivesRoutes {
                SheetFact(label: "Route preference", value: athlete.style.routePreference)
                    .accessibilityIdentifier("receiver-preference")
                if let team = file.club ?? career.userClub {
                    let assignment = PlayerRole.preferred(at: athlete.position, in: career.clubs[team].plan)
                    SheetFact(label: file.club == nil ? "Projected assignment" : "Coach assignment", value: assignment.name)
                        .accessibilityIdentifier("receiver-assignment")
                }
                if let depth = line?.receivingDepthSummary {
                    Group {
                        if let charted = line?.film?.receivingDepth, charted.targets > 0 {
                            FigureTable(columns: ["Catches/targets", "Under 20 yd", "20+ yd", "All"],
                                        rows: [["Charted", "\(charted.catches - charted.deepCatches)/\(charted.targets - charted.deepTargets)",
                                                "\(charted.deepCatches)/\(charted.deepTargets)", "\(charted.catches)/\(charted.targets)"]])
                        } else {
                            SheetFact(label: "Catches/targets", value: depth)
                        }
                    }
                        .accessibilityIdentifier("receiver-target-depth")
                }
            }
        }
        if let team = file.club, career.openingWeekQuarterbackDecision(for: athlete, club: team) == nil {
            let depth = career.openingDepthFile(for: athlete, club: team)
            if !depth.isEmpty { DisclosureGroup("Opening depth chart") { ForEach(depth, id: \.self) { Text($0) } } }
        }
        if !receivesRoutes && (athlete.position != .rb || career.userClub == nil || file.club == nil) {
            staffObservations
        }
        if let room = positionRoom(career, file: file) {
            Section(room.title) {
                PositionRoomRow(members: room.members).accessibilityIdentifier("player-room")
            }
        }
    }

    /// His statistics as a table, season by season with a career total (#452), then the detail behind them.
    @ViewBuilder private func statsArea(_ career: Career, overview: PlayerFileSeasonOverview?) -> some View {
        let request = HistoryRequest(career, player: athlete.id)
        let hasOtherHistory = career.hasCareerYears(for: athlete.id)
            || career.careerProtectionHeadline(for: athlete) != nil
            || career.hasMedicalHistory(for: athlete.id)
        // The latest season leads: its figures with league ranks, the way into its full line, then its games.
        // The link stays near the top so the list has created it when the area opens.
        if let season = overview?.recent {
            let player = athlete
            let chartRequest = PlayerFileChartRequest(file: PlayerFileSeasonRequest(career, athlete: player), season: season.year)
            let chart = loadedChart.flatMap { $0.request == chartRequest ? $0.chart : nil }
            Section {
                let splits = season.splits
                if !season.tiles.isEmpty { FileTiles(tiles: season.tiles) }
                NavigationLink {
                    seasonStatistics(season.line, year: season.year, career: career, splits: splits)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(String(season.year) + " regular season" + (splits.isEmpty ? "" : " · \(splits.count)-club total"))
                            .font(.caption).foregroundStyle(.secondary)
                        Text(season.tiles.isEmpty ? season.line.headline(at: athlete.position) : "Full season line")
                            .font(.subheadline.weight(.semibold))
                    }
                }.accessibilityIdentifier("player-season-headline")
                if let chart {
                    PlayerGameBars(chart: chart) { club in career.clubs.indices.contains(club) ? career.clubs[club].name : "" }
                        .id(chart.year * 100_000 + player.id)
                }
            }
            .task(id: chartRequest) {
                guard loadedChart?.request != chartRequest else { return }
                let chart = await LeagueHistoryReader.shared.playerGameChart(in: career, athlete: player, year: chartRequest.season)
                guard !Task.isCancelled else { return }
                loadedChart = (chartRequest, chart)
            }
        }
        PlayerSeasonStatsSection(game: career, playerID: athlete.id, name: athlete.name, position: athlete.position, athlete: athlete)
        Section {
            if career.hasPlayedPlayoffs {
                NavigationLink("Playoff statistics") { PlayerPlayoffsRoom(game: career, athlete: athlete) }
                    .accessibilityIdentifier("player-playoff-record")
            }
            if hasOtherHistory || moves(matching: request)?.isEmpty == false || awards(matching: request)?.isEmpty == false {
                NavigationLink("Career history") { careerHistory }
            }
            if let game = career.latestGame, game.players[athlete.id] != nil {
                NavigationLink("Watch this player's film") { GameRoom(game: game, career: career, playerID: athlete.id) }
            }
        }
        .task(id: request) {
            guard !hasOtherHistory, let moves = await loadMoves(in: career, request: request),
                  moves.isEmpty else { return }
            await loadHonors(in: career, request: request)
        }
    }

    /// How high he could go, how fast he is moving and how willing he is to teach, apart from his ratings.
    @ViewBuilder private func developmentArea(_ career: Career, file: Affiliation, overview: PlayerFileSeasonOverview?) -> some View {
        let filed = overview?.grades ?? []
        let grades = filed.map(\.overall)
        let observer = file.retired ? nil : career.userClub ?? file.club
        let request = DevelopmentRequest(career: career.id, player: athlete.id, observer: observer,
                                         revision: developmentRevision)
        let details = loadedDevelopment?.request == request ? loadedDevelopment?.details : nil
        let prospect = details?.prospect
        let read = details?.current?.read.potential
        let trend = observer == nil ? nil : RatingTrend(grades: grades)
        Section("Development") {
            if let read {
                SheetFact(label: "Potential", value: read.text)
                    .accessibilityIdentifier("player-potential")
            }
            if let current = details?.current {
                let last = grades.count >= 2 ? grades[grades.count - 1] - grades[grades.count - 2] : nil
                FileTiles(tiles: [
                    FileTile(label: "Growth pace", value: current.read.outlook.pace.rawValue,
                             identifier: "player-development-outlook"),
                    FileTile(label: "Last season", value: last.map { $0 > 0 ? "+\($0)" : String($0) } ?? StatColumn.unrecorded,
                             note: trend?.rawValue ?? "", identifier: "player-trend"),
                    FileTile(label: "Room to grow", value: current.room, identifier: "player-room-to-grow"),
                    FileTile(label: "Mentoring", value: String(current.mentoring),
                             identifier: "player-mentoring"),
                ])
            }
            if details == nil { ProgressView("Loading development…") }
            else if overview == nil { ProgressView("Loading season reviews…") }
            if let recent = overview?.development, let review = recent.development {
                NavigationLink("Development · \(String(recent.year))") {
                    List {
                        Section("Season review · \(String(recent.year))") {
                            ForEach(Array(review.summaryRows(for: recent, at: athlete.position, observer: career.userClub).enumerated()), id: \.offset) { _, row in
                                SheetFact(label: row.label, value: row.value)
                            }
                        }
                        if let call = prospect?.selectionProjection {
                            Section("Draft night · \(String(call.year))") {
                                SheetFact(label: call.role, value: "\(call.low)–\(call.high)")
                                if let takeaway = call.takeaway { Text(takeaway) }
                            }
                        } else if let filed = prospect?.filedBoardRole {
                            Section("College scouting") { Text(filed) }
                        }
                    }.navigationTitle("Development").playerFiles()
                }
            }
            if let prospect {
                NavigationLink("Original scouting file") { CollegeScoutingFile(prospect: prospect, career: career) }
            }
            if let details, let overview, observer == nil && details.prospect == nil && overview.development == nil {
                Text("No development record on file.").foregroundStyle(.secondary)
            }
        }
        .task(id: request) {
            guard loadedDevelopment?.request != request,
                  let details = await LeagueHistoryReader.shared.playerDevelopmentDetails(
                    in: career, athlete: athlete, observer: observer, onMarket: file.club == nil
                  ), !Task.isCancelled, developmentRevision == request.revision,
                  athlete.id == request.player else { return }
            loadedDevelopment = (request, details)
        }
        if !filed.isEmpty {
            Section("Season-end overall") {
                OverallHistoryChart(grades: filed, band: read.flatMap { read -> ClosedRange<Int>? in
                    read.peaked ? nil : min(read.low, read.high)...max(read.low, read.high)
                })
                .accessibilityIdentifier("player-overall-history")
                if let read, !read.peaked {
                    Text(verbatim: "Shaded band: the scouts' potential range, \(min(read.low, read.high)) to \(max(read.low, read.high)).")
                        .font(.caption).foregroundStyle(Color.secondary)
                }
            }
        }
        if let drivers = details?.current?.read.drivers, !drivers.isEmpty {
            Section("What is driving it") { ForEach(drivers) { DevelopmentDriverRow(driver: $0) } }
        }
    }

    /// His money year by year, what he wants from a deal, and for the GM's own player the moves he can make.
    @ViewBuilder private func contractArea(_ career: Career, file: Affiliation) -> some View {
        let signed = career.market?.contracts[athlete.id] != nil
        Section("Contract") {
            if signed {
                ContractTermsRows(career: career, playerID: athlete.id)
            } else {
                SheetFact(label: "Contract", value: file.status ?? "Unsigned")
            }
            PlayerFilePriorities(priorities: career.contractPriorities(of: athlete))
                .accessibilityIdentifier("player-priorities")
            if let morale = career.morale(of: athlete) {
                MoraleBars(morale: morale).accessibilityIdentifier("player-morale")
            }
            if let holdout = career.holdoutStatus(of: athlete.id) {
                Text(holdout.text).font(.subheadline).accessibilityIdentifier("player-holdout")
            }
        }
        // Extend, Trade and Release sit on the bar pinned under the file (#486). A release that is closed says why here.
        if signed, let club = career.userClub, file.club == club, file.status == nil,
           let reason = career.releaseBlock(for: athlete.id) {
            Section {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Release unavailable")
                    Text(reason).font(.caption).foregroundStyle(Color.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("release-unavailable")
            }
        }
        // A rival's player: whether his club would move him, its price, and the way into a deal for him (#466).
        if let request = tradeRequest(in: career, file: file), loadedTrade?.request == request,
           let quote = loadedTrade?.quote {
            let status = quote.status
            let asking = quote.asking
            Section("Trade") {
                SheetFact(label: "Status", value: status.rawValue, tone: .info)
                SheetFact(label: "Asking price", value: "\(asking.formatted()) · \(career.pickEquivalent(asking))")
            }
        }
    }

    private var staffObservations: some View {
        Section("Staff observations") {
            if athlete.position == .qb {
                SheetFact(label: "First-read preference", value: athlete.style.firstReadPreference)
                SheetFact(label: "First read covered", value: athlete.style.coveredReadPreference)
                if let line, line.film != nil, let evidence = line.downfieldThrowEvidence { SheetNote(tag: "On film", tone: .info, text: evidence) }
                SheetNote(tag: "Tendency", text: athlete.style.risk > 0.6 ? "Will challenge tight coverage." : "Prefers a cleaner throwing window.")
            } else {
                switch athlete.position {
                case .rb:
                    SheetNote(tag: "Tendency", text: athlete.style.patience > 0.5
                              ? "Waits for the cutback. Early penetration can catch him before he accelerates."
                              : "Attacks the first crease and gets downhill quickly.")
                case .cb,.lb,.s:
                    SheetNote(tag: "Tendency", text: athlete.style.risk > 0.5
                              ? "Drives on early routes. A double move can get behind him without safety help."
                              : "Keeps leverage on deeper routes and concedes more space underneath.")
                case .edge,.dt:
                    SheetNote(tag: "Tendency", text: athlete.style.vertical > 0.5
                              ? "Takes an upfield path. Can shorten a long drop and open a lane inside."
                              : "Keeps his rush tighter to the pocket and protects the inside lane.")
                default:
                    if let career = store.career {
                        SheetNote(tag: "Matchup", text: career.matchupStyleNote(for: athlete, observer: career.userClub ?? career.playerAffiliation(athlete.id).club ?? 0))
                    }
                }
            }
        }
    }

    private func seasonStatistics(_ line: PlayerLine, year: Int, career: Career, splits: [String]) -> some View {
        let request = ReceivingAlignmentRequest(career, player: athlete.id)
        let periods = loadedAlignment?.request == request ? loadedAlignment?.periods : nil
        return List {
            Text(line.headline(at: athlete.position)).font(.headline)
            gameLogLink(year: year, career: career)
            if let periods, !periods.isEmpty {
                NavigationLink("Receiving alignment") {
                    ReceivingAlignmentRoom(periods: periods)
                }
            }
            if !splits.isEmpty {
                Section("By club") { ForEach(splits, id: \.self) { Text($0) } }
            }
            ForEach(Array(line.supportingFacts(at: athlete.position).enumerated()), id: \.offset) { _, fact in Text(fact) }
        }
        .navigationTitle("Season statistics").playerFiles()
        .task(id: request) {
            guard loadedAlignment?.request != request,
                  let periods = await LeagueHistoryReader.shared.receivingAlignment(in: career, player: request.player),
                  !Task.isCancelled else { return }
            loadedAlignment = (request, periods)
        }
    }

    private func gameLogLink(year: Int, career: Career) -> some View {
        NavigationLink("Game log") {
            PlayerGameLogRoom(game: career, source: .athlete(athlete, season: year))
        }.accessibilityIdentifier("player-game-log-\(year)")
    }

    private func awards(matching request: HistoryRequest) -> [String]? {
        guard let loadedHonors, loadedHonors.request == request else { return nil }
        return loadedHonors.awards
    }

    private func loadHonors(in career: Career, request: HistoryRequest) async {
        guard awards(matching: request) == nil,
              let awards = await LeagueHistoryReader.shared.playerAwards(in: career, player: request.player),
              !Task.isCancelled else { return }
        loadedHonors = (request, awards)
    }

    private func moves(matching request: HistoryRequest) -> [String]? {
        guard let loadedMoves, loadedMoves.request == request else { return nil }
        return loadedMoves.moves
    }

    private func loadMoves(in career: Career, request: HistoryRequest) async -> [String]? {
        if let moves = moves(matching: request) { return moves }
        guard let moves = await LeagueHistoryReader.shared.playerMoves(in: career, player: request.player),
              !Task.isCancelled else { return nil }
        loadedMoves = (request, moves)
        return moves
    }

    private var careerHistory: some View {
        let career = store.career
        let request = career.map { HistoryRequest($0, player: athlete.id) }
        let details = loadedDetails.flatMap { $0.request == request ? $0.details : nil }
        return List {
            if details == nil, request != nil {
                ProgressView("Loading career records…")
            }
            if let protection = details?.protection {
                Text(protection).font(.headline).accessibilityIdentifier("career-protection-total")
            }
            if let request {
                if let awards = awards(matching: request) {
                    if !awards.isEmpty {
                        Section("League honors") { ForEach(awards, id: \.self) { Text($0) } }
                    }
                } else {
                    ProgressView("Loading league honors…")
                }
            }
            if let career, let years = details?.years, !years.isEmpty {
                Section("Career history") {
                    ForEach(years.reversed()) { entry in
                        if let season = entry.season {
                            let lines = career.seasonStatLines(season, at: athlete.position)
                            VStack(alignment: .leading) {
                                Text(lines[0]).font(.headline)
                                Text(lines[1])
                                if let status = entry.status {
                                    Text(status).font(.subheadline.weight(.semibold))
                                        .accessibilityIdentifier("career-year-status-\(entry.year)")
                                }
                                gameLogLink(year: season.year, career: career)
                                ForEach(Array(lines.dropFirst(2)), id: \.self) { Text($0).font(.caption) }
                                if let grade = season.grade { Text("Season-end staff grade \(grade)").font(.caption) }
                                if season.development != nil {
                                    DisclosureGroup("Development review") {
                                        ForEach(season.developmentNotes(at: athlete.position, observer: store.career?.userClub), id: \.self) { Text($0).font(.caption) }
                                    }
                                }
                            }
                        } else {
                            // A year inside the career with no season file: confirmed time between teams, or unknown.
                            VStack(alignment: .leading) {
                                Text(String(entry.year)).font(.headline)
                                Text(entry.status ?? "No club record")
                            }.accessibilityElement(children: .combine)
                                .accessibilityIdentifier("career-year-status-\(entry.year)")
                        }
                    }
                }
            }
            if let request {
                if let moves = moves(matching: request) {
                    if !moves.isEmpty {
                        Section("Transactions") { ForEach(Array(moves.enumerated()), id: \.offset) { _, move in Text(move) } }
                    }
                } else {
                    ProgressView("Loading transactions…")
                }
            }
            if let reports = details?.medicalReports, !reports.isEmpty {
                Section("Medical history") {
                    ForEach(Array(reports.reversed().enumerated()), id: \.offset) { _, report in
                        Text(report).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .task(id: request) {
            guard let career, let request, loadedDetails?.request != request,
                  let result = await LeagueHistoryReader.shared.playerCareerDetails(in: career, athlete: athlete),
                  !Task.isCancelled else { return }
            loadedDetails = (request, result)
        }
        .task(id: request) {
            guard let career, let request else { return }
            await loadHonors(in: career, request: request)
        }
        .task(id: request) {
            guard let career, let request else { return }
            _ = await loadMoves(in: career, request: request)
        }
        .navigationTitle("Career history").playerFiles()
    }
}

private extension LeagueHistoryReader {
    func playerCareerDetails(in career: Career, athlete: Athlete) -> PlayerCareerDetails? {
        guard !Task.isCancelled else { return nil }
        let years = career.careerYears(for: athlete.id)
        guard !Task.isCancelled else { return nil }
        return PlayerCareerDetails(protection: career.careerProtectionHeadline(for: athlete),
                                   years: years, medicalReports: career.medicalHistory(for: athlete.id))
    }

    func playerMoves(in career: Career, player: Int) -> [String]? {
        try? career.playerMoves(player, checkingCancellation: Task.checkCancellation)
    }
}

private struct ReceivingAlignmentRoom: View {
    let periods: [ReceivingAlignmentPeriod]
    @State private var selected = 0

    var body: some View {
        List {
            if periods.count > 1 {
                Picker("Period", selection: $selected) {
                    ForEach(periods.indices, id: \.self) { index in Text(periods[index].title).tag(index) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("receiving-alignment-period")
            } else { Text(periods[0].title).font(.headline) }
            ForEach(periods[selected].rows, id: \.self) { Text($0) }
        }.navigationTitle("Receiving alignment").playerFiles()
    }
}

private struct CollegeScoutingReport {
    let headline: [String]
    let ratings: [ScoutedRating]
    let notes: [String]
    let workload: String?
}

private extension LeagueHistoryReader {
    func collegeScoutingReport(in career: Career, prospect: Prospect) -> CollegeScoutingReport? {
        guard !Task.isCancelled else { return nil }
        let headline = career.draftReportHeadline(for: prospect)
        let ratings = career.userClub.map { prospect.originalSkillRatings(observer: $0) } ?? []
        let notes = ([career.collegeEntry(for: prospect)] + prospect.originalScoutingNotes)
            .filter { !headline.contains($0) }
        guard !Task.isCancelled else { return nil }
        let workload = career.rookieWorkload(for: prospect)
        return Task.isCancelled ? nil : CollegeScoutingReport(
            headline: headline, ratings: ratings, notes: notes, workload: workload
        )
    }
}

struct CollegeScoutingFile: View {
    private struct Request: Equatable {
        let season: PlayerFileSeasonRequest
        let prospect: Prospect
        let observer: Int?
    }

    let prospect: Prospect
    let career: Career
    @State private var loaded: (request: Request, report: CollegeScoutingReport)?

    var body: some View {
        let request = Request(season: PlayerFileSeasonRequest(career, athlete: prospect.athlete),
                              prospect: prospect, observer: career.userClub)
        List {
            if let loaded, loaded.request == request {
                let report = loaded.report
                ForEach(Array(report.headline.enumerated()), id: \.offset) { index, line in
                    Text(line).font(index == 1 ? .headline : .subheadline)
                        .accessibilityIdentifier("draft-overview-\(index)")
                }
                if !report.ratings.isEmpty {
                    DisclosureGroup("Individual ratings") {
                        ForEach(report.ratings) { rating in
                            if let estimate = rating.originalEstimate {
                                LabeledContent(rating.label, value: estimate)
                                Text(rating.evidence).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                DisclosureGroup("Scouting evidence") {
                    ForEach(Array(report.notes.enumerated()), id: \.offset) { _, note in Text(note) }
                    if let workload = report.workload { Text(workload) }
                }
            } else {
                ProgressView("Loading scouting file…")
            }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let report = await LeagueHistoryReader.shared.collegeScoutingReport(in: career, prospect: prospect),
                  !Task.isCancelled else { return }
            loaded = (request, report)
        }
        .navigationTitle("Original scouting file").playerFiles()
    }
}

struct SeasonScheduleRoom: View {
    let career: Career
    @State private var selected = 1
    @State private var myClub = false

    var body: some View { ScheduleDesk(career: career) }
}

private struct PlayerFileTradeRequest: Equatable {
    let career: UUID
    let player, owner: Int
    let revision: UUID
}

private struct PlayerTradeQuote {
    let asking: Int
    let equivalent: String
    let status: TradeAvailability

}

private extension LeagueHistoryReader {
    func playerTradeQuote(in career: Career, player: Int, owner: Int) -> PlayerTradeQuote? {
        guard !Task.isCancelled, let asking = career.tradeAsk(for: player, from: owner) else { return nil }
        let equivalent = career.pickEquivalent(asking)
        let status = career.tradeAvailability(of: player, from: owner)
        return Task.isCancelled ? nil : PlayerTradeQuote(asking: asking, equivalent: equivalent, status: status)
    }
}
