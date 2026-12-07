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
            SeasonStepCard(career: career, club: club, kicker: kicker, title: step.title, figures: [
                StepFigure(label: "Preseason games left", value: left == 0 ? "None" : "\(left), simulated", tone: left == 0 ? .plain : .notice),
                StepFigure(label: "Camp", value: "Ends now", tone: .notice),
                StepFigure(label: "Opening roster", value: "\(team.players.count) / 53", tone: team.players.count == 53 ? .good : .alert),
                StepFigure(label: "Holdouts", value: String(holdouts.count), tone: holdouts.isEmpty ? .plain : .alert),
                StepFigure(label: "Cap room", value: money(career.market?.capRoom(for: team) ?? 0)),
            ], playersTitle: "Holding out", players: Array(holdouts.prefix(4)),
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

/// The three desks under the office's figures (#481).
private enum DeskTab: String, CaseIterable { case todo = "To do", news = "News", club = "Club" }

struct ClubTabs: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career
    let club: Int
    @State private var openCutdownAfterSim = false
    @State private var showCutdown = false
    @State private var watchWeek: Int?
    @State private var showBroadcast = false
    @State private var pendingStep: SeasonStep?
    @State private var showAdvance = false
    @State private var deskTab = DeskTab.todo
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        TabView {
            NavigationStack { office }
                .tabItem { Label("Office", systemImage: "briefcase") }
            NavigationStack { DepthChart(career: career, club: club, editable: true) }
                .tabItem { Label("Team", systemImage: "person.3") }
            NavigationStack { PersonnelRoom(career: career, club: club) }
                .tabItem { Label("Personnel", systemImage: "person.text.rectangle") }
            NavigationStack {
                if let game = career.latestGame { GameRoom(game: game, career: career) }
                else {
                    ContentUnavailableView("First kickoff ahead", systemImage: "football",
                                           description: Text("Advance the week to review your club's game."))
                }
            }
            .tabItem { Label("Game day", systemImage: "football") }
            NavigationStack { LeagueRoom(career: career) }
                .tabItem { Label("League", systemImage: "list.number") }
        }
        .onChange(of: career.week) { previous, current in
            if watchWeek == previous && current != previous {
                watchWeek = nil
                showBroadcast = true
            }
        }
        .sheet(isPresented: $showBroadcast) {
            if let game = career.latestGame { BroadcastRoom(game: game, career: career) }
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
            }.navigationTitle("New starter injuries")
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
                PhaseTrack(steps: ["Review", "Re-sign", "Free agency", "Draft", "Camp", "Kickoff"],
                           current: order.firstIndex(of: phase) ?? 0)
            } else {
                SeasonStrip(marks: seasonMarks)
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
                                        position: $0.0.position.rawValue, range: $0.1.range) }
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
                       action: "Set depth", urgent: true, spoken: injuries.title)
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
            DeskRow(symbol: "calendar", title: stoppedNotice)
            Divider()
        }
        if let first = cleared.first {
            if cleared.count == 1 {
                deskLink(DeskRow(portrait: portrait(first, clubID: club), title: "\(first.position.rawValue) \(first.name)",
                                 range: career.marketLine(for: first, observer: club).range,
                                 detail: "Cleared from injured reserve", action: "Review", urgent: true,
                                 spoken: "\(career.nameWithOverall(first, observer: club)) cleared · Review return")) {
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
        DeskHeading(title: "Optional this week")
        if career.week >= 15 {
            let field = PlayoffPicture(schedule: career.schedule, conference: club / 16)
            deskLink(DeskRow(symbol: "trophy", title: field.status(for: club, entering: career.week, name: { career.clubs[$0].name }),
                             action: "Open")) { PlayoffPictureRoom(career: career, conference: club / 16) }
        }
        if let last = career.previousClubGame(club) {
            deskLink(DeskRow(symbol: "film", title: "Last game · \(Career.weekName(last.week))",
                             detail: last.result(for: club, in: career), action: "Open")) { ArchivedGameRoom(game: career, entry: last) }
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
                            Text("OVR").frame(width: 48, alignment: .trailing)
                            Text("AGE").frame(width: 32, alignment: .trailing)
                        }
                        .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                        ForEach(review.players.prefix(4)) { player in
                            HStack(spacing: 8) {
                                PlayerPortraitView(portrait: portrait(player, clubID: club)).frame(width: 30, height: 33)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .accessibilityHidden(true)
                                Text(verbatim: "\(player.position.rawValue) \(player.name)").font(.subheadline.weight(.semibold))
                                    .lineLimit(1).minimumScaleFactor(0.8)
                                Spacer(minLength: 4)
                                RatingChip(range: career.marketLine(for: player, observer: club).range)
                                    .frame(width: 48, alignment: .trailing)
                                Text(verbatim: String(player.age)).font(.subheadline).monospacedDigit()
                                    .foregroundStyle(Color.secondary).frame(width: 32, alignment: .trailing)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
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
            DeskRow(symbol: "tag", title: "Franchise tag", detail: review.tagStatus)
                .accessibilityElement(children: .combine)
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
            ForEach(team.players.filter { career.isHoldingOut($0.id) }) { player in
                deskLink(DeskRow(portrait: portrait(player, clubID: club), title: "\(player.name) is holding out",
                                 range: career.marketLine(for: player, observer: club).range, action: "Contract", urgent: true),
                         id: "holdout-\(player.id)") { PlayerContract(club: club, playerID: player.id) }
            }
            deskLink(DeskRow(symbol: "checklist", title: "Review proposed 53", detail: "\(team.players.count) / 53 on the active roster",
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
            deskLink(DeskRow(symbol: "figure.american.football", title: "Camp position battles", action: "Open")) { CampRoom(club: club) }
            deskLink(DeskRow(symbol: "graduationcap", title: "Undrafted rookies", action: "Open")) { DraftRoom(club: club) }
        default:
            EmptyView()
        }
        if !career.fifthYearOptions.isEmpty {
            deskLink(DeskRow(symbol: "calendar.badge.plus", title: "Review fifth-year options", action: "Review")) { FifthYearOptionsRoom() }
        }
        if [.freeAgency, .draft, .camp].contains(market.phase), let round = market.lastBiddingRound, round.year == career.year + 1 {
            deskLink(DeskRow(symbol: "list.number", title: "Last bidding round", action: "Open")) {
                BiddingRoundRoom(round: round, career: career, club: club)
            }
        }
    }

    // MARK: News

    @ViewBuilder private var news: some View {
        deskLink(DeskRow(symbol: "newspaper", title: "League feed", action: "Open")) { LeagueFeedRoom(career: career) }
        let played = career.schedule.filter(\.played)
        if let week = played.map(\.week).max() {
            // The GM's own game leads; the rest follow in schedule order.
            let games = played.filter { $0.week == week }.sorted { ($0.includes(club) ? 0 : 1, $0.id) < ($1.includes(club) ? 0 : 1, $1.id) }
            DeskHeading(title: "\(Career.weekName(week)) scores")
            DeskCard {
                VStack(spacing: 4) {
                    ForEach(games) { game in
                        DeskScore(away: game.away, home: game.home, awayName: career.clubs[game.away].name,
                                  homeName: career.clubs[game.home].name, awayPoints: game.awayScore ?? 0, homePoints: game.homeScore ?? 0)
                        if game.id != games.last?.id { Divider() }
                    }
                }
            }
        } else {
            Text("No games have been played yet.").font(.subheadline).foregroundStyle(Color.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Club

    @ViewBuilder private var clubDesk: some View {
        let team = career.clubs[club]
        let owner = career.ownershipReport(for: club)
        let injured = team.players.filter { $0.weeksOut > 0 }
        DeskHeading(title: "Medical report")
        if injured.isEmpty {
            Text("No injuries on your active roster.").font(.subheadline).foregroundStyle(Color.secondary)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        ForEach(injured) { athlete in
            HStack(spacing: 10) {
                DeskRow(portrait: portrait(athlete, clubID: club), title: "\(athlete.position.rawValue) \(athlete.name)",
                        range: career.marketLine(for: athlete, observer: club).range)
                Text(verbatim: "\(athlete.weeksOut) wk").font(.subheadline.weight(.bold)).monospacedDigit()
                    .foregroundStyle(Color.primary)
            }
            .accessibilityElement(children: .combine)
            Divider()
        }
        DeskHeading(title: "Staff")
        DeskCard {
            VStack(spacing: 8) {
                LabeledContent("Head coach", value: career.offices[club].coach)
                LabeledContent("Attack", value: team.plan.offense.rawValue)
                LabeledContent("Coverage", value: team.plan.defense.rawValue)
            }
            .font(.subheadline)
        }
        deskLink(DeskRow(symbol: "person.2", title: "Manage staff", action: "Open")) { StaffRoom(club: club) }
        DeskHeading(title: "Owner")
        DeskCard {
            VStack(alignment: .leading, spacing: 6) {
                Text(owner.target).font(.subheadline.weight(.semibold))
                if let progress = owner.progress { Text(progress).font(.subheadline) }
                Text(owner.pressure).font(.subheadline)
                if let review = owner.priorReview { Text(review).font(.subheadline) }
            }
        }
        if career.seasonEnded, let finish = career.history.last {
            let table = Standings.table(career.schedule)
            let division = Standings.ranked(table.filter { $0.id / 4 == club / 4 })
            DeskHeading(title: "Season review")
            DeskCard {
                VStack(spacing: 8) {
                    LabeledContent("Your record", value: table[club].label)
                    if let place = division.firstIndex(where: { $0.id == club }) {
                        LabeledContent("Division finish", value: "\(place + 1) of \(division.count)")
                    }
                    LabeledContent("Points for", value: table[club].pointsFor.formatted())
                    LabeledContent("Points against", value: table[club].pointsAgainst.formatted())
                    LabeledContent("Champion", value: career.clubs[finish.champion].name)
                }
                .font(.subheadline)
            }
        }
        DeskHeading(title: "Career")
        deskLink(DeskRow(symbol: "gearshape", title: "Career options", action: "Open")) { CareerOptions() }
        deskButton(DeskRow(symbol: "door.left.hand.open", title: "Retire as GM")) { pendingStep = .retirement }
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

    @ViewBuilder private func actionBar(fixture: Fixture?) -> some View {
        if barIsNeeded {
            HStack(spacing: 6) {
                if !career.seasonEnded {
                    barButton("Advance \(career.weekName.lowercased())") { store.edit { try $0.advanceWeek() } }
                    if fixture != nil {
                        Button {
                            watchWeek = career.week
                            store.edit { try $0.advanceWeek() }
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
                        barButton("Open retention period") { store.edit { try $0.openRetention() } }
                    case .retention:
                        barButton("Open free agency") { pendingStep = .freeAgency }
                    case .freeAgency:
                        barButton("Resolve bidding round \(market.round)") { store.edit { try $0.resolveMarketRound() } }
                        barButton("Start the draft", prominent: false) { pendingStep = .draft }
                    case .draft:
                        NavigationLink { DraftRoom(club: club) } label: { DeskBarLabel(title: "Make your draft pick") }
                            .buttonStyle(.plain)
                    case .camp:
                        if let advance = career.campFastForward {
                            barButton(advance.title) {
                                if advance.reviewRoster {
                                    openCutdownAfterSim = true
                                    store.edit { try $0.finishPreseason() }
                                } else { pendingStep = .season(simulatesPreseason: career.remainingPreseasonGames > 0) }
                            }
                        }
                        if career.remainingPreseasonGames > 0 {
                            barButton("Play a preseason game", prominent: career.campFastForward == nil) {
                                store.edit { try $0.playPreseason() }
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
                    if let market = career.market {
                        let room = money(market.capRoom(for: team))
                        OfficeTile(value: room, label: "Cap room")
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Cap room")
                            .accessibilityValue(room)
                            .accessibilityIdentifier("office-cap-room")
                    }
                    OfficeTile(value: "\(team.players.count)", label: "Active roster")
                    OfficeTile(value: "\(team.players.filter { $0.weeksOut > 0 }.count)", label: "Injured")
                }
                Picker("Desk", selection: $deskTab) {
                    ForEach(DeskTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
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
        .navigationTitle("Front office")
        .navigationDestination(isPresented: $showCutdown) { CutdownRoom(club: club) }
        .onChange(of: store.busy) { _, busy in
            guard openCutdownAfterSim, !busy else { return }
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
                case .freeAgency: store.edit { try $0.openFreeAgency() }
                case .draft: store.edit { try $0.beginDraft() }
                case .season: store.edit { try $0.startNextSeason() }
                case .retirement: store.edit { $0.retireGM() }
                }
            }, cancel: { pendingStep = nil })
        }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Careers") { store.closeCareer() } } }
    }
}

/// One figure the GM checks every week, on the office's first screen (#281).
struct OfficeTile: View {
    let value, label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct CampRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var position: Position = .qb
    var body: some View {
        List {
            if let career = store.career {
                let team = career.clubs[club]
                Picker("Position", selection: $position) {
                    ForEach(Position.allCases) { Text($0.rawValue).tag($0) }
                }
                let depth = team.depth(at: position)
                Section("Depth chart · \(depth.count) competing for \(position.rosterSize) typical spots") {
                    ForEach(Array(depth.enumerated()), id: \.element.id) { index, p in
                        let film = career.preseasonStatistics?[p.id]
                        NavigationLink {
                            AthleteCard(athlete: p, line: career.statistics[p.id])
                        } label: {
                            VStack(alignment: .leading) {
                                MarketLineText(line: career.marketLine(for: p, observer: club), job: "\(position.rawValue)\(index + 1)")
                                Text("\(film?.snaps ?? 0) preseason snaps · Age \(p.age)").font(.subheadline)
                            }
                        }
                    }
                }
                NavigationLink("Set the depth chart") { DepthChart(career: career, club: club, editable: true) }
                NavigationLink("Review contracts and cuts") { PayrollRoom(club: club) }
            }
        }.navigationTitle("Camp battles")
    }
}

struct DepthChart: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career
    let club: Int
    let editable: Bool
    @State private var position: Position
    @State private var view = TeamView.depth
    init(career: Career, club: Int, editable: Bool, startingAt position: Position = .qb) {
        self.career = career
        self.club = club
        self.editable = editable
        _position = State(initialValue: position)
    }
    var body: some View {
        let team = career.clubs[club]
        let players = team.depth(at: position)
        Group {
          if view == .roster {
            RosterTable(career: career, club: club, editable: editable, view: $view)
          } else {
          List {
            Section {
                TeamViewPicker(selection: $view)
                PositionStrip(selection: $position)
                if editable {
                    NavigationLink("Return depth") { ReturnDepthRoom(club: club) }
                        .accessibilityIdentifier("return-depth")
                    NavigationLink("Team leaders") { StatLeadersRoom(game: career, club: club, showsTeam: true) }
                        .accessibilityIdentifier("team-leaders")
                }
                if position == .k, let duty = team.emergencyPlacekickDuty {
                    NavigationLink {
                        AthleteCard(athlete: duty.player, line: career.statistics[duty.player.id], depthClub: editable ? club : nil)
                    } label: {
                        VStack(alignment: .leading) {
                            Text("Emergency kicker · " + (career.userClub.map { career.nameWithUnbrokenOverall(duty.player, observer: $0) } ?? duty.player.name))
                            Text(duty.report).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                if players.count > 1 {
                    NavigationLink {
                        DepthComparison(career: career, club: club, position: position)
                    } label: {
                        Text("Compare players")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                }
            }
            let jobs = position.startingJobs(in: team.plan)
            Section("\(team.name) · \(jobs) \(jobs == 1 ? "starter" : "starters")") {
                ForEach(Array(players.enumerated()), id: \.element.id) { rank, player in
                    NavigationLink {
                        AthleteCard(athlete: player, line: career.statistics[player.id], depthClub: editable ? club : nil)
                    } label: {
                        HStack {
                            PlayerHeadshot(athlete: player, career: career, affiliation: team.name)
                            VStack(alignment: .leading, spacing: 3) {
                                MarketLineText(line: career.marketLine(for: player, observer: career.userClub ?? club), job: "\(position.rawValue)\(rank + 1)")
                                if player.weeksOut > 0 {
                                    // An icon and weight mark the injury, so color is not the only signal.
                                    HStack(spacing: 4) {
                                        Image(systemName: "cross.case.fill").accessibilityHidden(true)
                                        Text("Out \(player.weeksOut) wk")
                                    }.font(.subheadline.weight(.semibold))
                                } else {
                                    Text("Age \(player.age)").font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .swipeActions(edge: .leading) {
                        if editable && rank > 0 {
                            Button("Promote") { move(player.id, to: rank - 1) }.tint(.green)
                        }
                    }
                    .accessibilityIdentifier("depth-\(player.id)")
                }
                .onMove { from, destination in
                    guard let source = from.first, editable else { return }
                    move(players[source].id, to: destination > source ? destination - 1 : destination)
                }
                .moveDisabled(!editable)
            }
          }
          }
        }.navigationTitle("Depth chart")
            .toolbar {
                if editable {
                    // The Team tab's root: the club's season stats stay one tap away without moving the depth chart down.
                    ToolbarItem(placement: .topBarLeading) {
                        NavigationLink { SeasonStatsRoom(game: career, club: club) } label: {
                            Label("Club stats", systemImage: "chart.bar.xaxis")
                        }.accessibilityIdentifier("club-season-stats")
                    }
                    if view == .depth { ToolbarItem(placement: .topBarTrailing) { EditButton() } }
                }
            }
    }

    private func move(_ id: Int, to rank: Int) {
        store.edit(feedback: .depthChart) { $0.moveOnDepthChart(id, to: rank, for: club) }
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

private struct PlayerFileSeasonOverview {
    struct RecentSeason {
        let year: Int
        let line: PlayerLine
        let splits: [String]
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
            recent = .init(year: season.year, line: season.line, splits: splits)
        } else {
            recent = nil
        }
        guard !Task.isCancelled else { return nil }
        return PlayerFileSeasonOverview(grades: Array(grades.suffix(8)), development: development, recent: recent)
    }
}

private struct PlayerCareerDetails {
    let protection: String?
    let years: [CareerYear]
    let medicalReports: [String]
}

struct AthleteCard: View {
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
    let athlete: Athlete
    let line: PlayerLine?
    var depthClub: Int? = nil
    @State private var chosenArea: PlayerFileArea?
    @State private var releasing = false
    @State private var loadedOverview: (request: PlayerFileSeasonRequest, overview: PlayerFileSeasonOverview)?
    @State private var loadedAlignment: (request: ReceivingAlignmentRequest, periods: [ReceivingAlignmentPeriod])?
    @State private var loadedHonors: (request: HistoryRequest, awards: [String])?
    @State private var loadedMoves: (request: HistoryRequest, moves: [String])?
    @State private var loadedDetails: (request: HistoryRequest, details: PlayerCareerDetails)?
    private var receivesRoutes: Bool { [.wr, .te].contains(athlete.position) }

    var body: some View {
        List {
            if let career = store.career {
                let file = career.playerAffiliation(athlete.id)
                // A retired player's file is his record: statistics, then how he developed.
                let areas: [PlayerFileArea] = file.retired ? [.stats, .development] : PlayerFileArea.allCases
                let area = chosenArea.flatMap { areas.contains($0) ? $0 : nil } ?? areas[0]
                let needsOverview = file.retired || area == .stats || area == .development
                let request = needsOverview ? PlayerFileSeasonRequest(career, athlete: athlete) : nil
                let overview = request == loadedOverview?.request ? loadedOverview?.overview : nil
                Section {
                    header(career, file: file, overview: overview)
                    PlayerFileAreaStrip(areas: areas, selection: Binding(get: { area }, set: { chosenArea = $0 }))
                }
                .task(id: request) {
                    guard let request, loadedOverview?.request != request,
                          let result = await LeagueHistoryReader.shared.playerSeasonOverview(in: career, athlete: athlete),
                          !Task.isCancelled else { return }
                    loadedOverview = (request, result)
                }
                switch area {
                case .ratings: ratingsArea(career, file: file)
                case .stats: statsArea(career, overview: overview)
                case .development: developmentArea(career, file: file, overview: overview)
                case .contract: contractArea(career, file: file)
                }
            } else { Text(athlete.name).font(.headline) }
        }
        .navigationTitle("Player file")
        .sheet(isPresented: $releasing) { ReleaseSheet(playerID: athlete.id) }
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
        let potential = file.retired ? nil : (career.userClub ?? file.club).map { career.potentialRead(of: athlete, observer: $0).text }
        FootballPlayerCard(face: PlayerCardFace(athlete, career: career.id, affiliation: affiliation,
            edition: file.retired ? "Career archive" : "\(career.personnelYear) player file", grade: grade,
            gradeLabel: assessment?.label ?? "Last filed grade", context: file.status ?? contract ?? "Unsigned",
            contextLabel: file.status == nil ? "Contract" : "Status"),
            middle: potential.map { (label: "Potential", value: $0) })
            .accessibilityIdentifier("player-card")
    }

    /// Every rating behind his overall, then his job and standing with the club.
    @ViewBuilder private func ratingsArea(_ career: Career, file: Affiliation) -> some View {
        if let observer = career.userClub {
            PlayerRatingsSection(readings: career.skillReadings(for: athlete, observer: observer),
                                 notes: athlete.position == .qb ? [PersonnelSkill.speed.rawValue:
                                    "His rushing rating: scrambles and designed runs. Not counted in his overall."] : [:])
        }
        Section("Role and status") {
            LabeledContent("Availability", value: athlete.weeksOut > 0 ? "Out \(athlete.weeksOut) weeks" : "Available")
            if let club = depthClub, career.userClub == club,
               let rank = career.clubs[club].depth(at: athlete.position).firstIndex(where: { $0.id == athlete.id }) {
                LabeledContent("Depth chart", value: "\(athlete.position.rawValue)\(rank + 1)")
                if rank > 0 {
                    Button("Move to first on the depth chart") { store.edit(feedback: .depthChart) { $0.moveOnDepthChart(athlete.id, to: 0, for: club) } }
                }
            }
            if let exhibition = career.exhibitionWorkIfOnlyGameFilm(for: athlete) {
                Text(exhibition).font(.subheadline.weight(.semibold))
            }
            if let observer = career.userClub, file.club == observer,
               file.status == nil || file.status == "Practice squad" {
                let report = career.proScoutingReport(for: athlete, observer: observer)
                if let practice = file.status == "Practice squad" ? report.privatePractice : report.practiceWithLimitedFilm {
                    Text(practice).font(.caption).foregroundStyle(.secondary)
                }
            }
            if let team = file.club, let observer = career.userClub,
               let fit = career.backfieldAssessment(for: athlete, observer: observer) {
                LabeledContent("Staff view", value: fit)
                LabeledContent("Coach assignment", value: PlayerRole.preferred(at: .rb, in: career.clubs[team].plan).name)
            }
            if let team = file.club, let decision = career.openingWeekQuarterbackDecision(for: athlete, club: team) {
                Text(decision)
            }
            if let team = file.club, let cover = career.clubs[team].emergencyPlacekickDuty, cover.player.id == athlete.id {
                LabeledContent("Emergency kicker", value: cover.report)
            } else if let kicking = athlete.placekickReport {
                LabeledContent("Placekicking", value: kicking)
            }
            if receivesRoutes {
                LabeledContent("Route preference", value: athlete.style.routePreference)
                    .accessibilityIdentifier("receiver-preference")
                if let team = file.club ?? career.userClub {
                    let assignment = PlayerRole.preferred(at: athlete.position, in: career.clubs[team].plan)
                    LabeledContent(file.club == nil ? "Projected assignment" : "Coach assignment", value: assignment.name)
                        .accessibilityIdentifier("receiver-assignment")
                }
                if let depth = line?.receivingDepthSummary {
                    LabeledContent("Catches/targets", value: depth)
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
    }

    /// His statistics as a table, season by season with a career total (#452), then the detail behind them.
    @ViewBuilder private func statsArea(_ career: Career, overview: PlayerFileSeasonOverview?) -> some View {
        let request = HistoryRequest(career, player: athlete.id)
        let hasOtherHistory = career.hasCareerYears(for: athlete.id)
            || career.careerProtectionHeadline(for: athlete) != nil
            || career.hasMedicalHistory(for: athlete.id)
        PlayerSeasonStatsSection(game: career, playerID: athlete.id, name: athlete.name, position: athlete.position, athlete: athlete)
        Section {
            if let season = overview?.recent {
                let splits = season.splits
                NavigationLink {
                    seasonStatistics(season.line, year: season.year, career: career, splits: splits)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(String(season.year) + " regular season" + (splits.isEmpty ? "" : " · \(splits.count)-club total"))
                            .font(.caption).foregroundStyle(.secondary)
                        Text(season.line.headline(at: athlete.position)).font(.subheadline.weight(.semibold))
                    }
                }.accessibilityIdentifier("player-season-headline")
            }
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
        let prospect = career.collegeFile(for: athlete.id)
        let filed = overview?.grades ?? []
        let grades = filed.map(\.overall)
        let observer = file.retired ? nil : career.userClub ?? file.club
        Section("Development") {
            if let observer {
                LabeledContent("Potential", value: career.potentialRead(of: athlete, observer: observer).text)
                    .accessibilityIdentifier("player-potential")
                if let outlook = career.developmentOutlook(of: athlete, observer: observer) {
                    VStack(alignment: .leading, spacing: 2) {
                        LabeledContent("Development outlook", value: outlook.pace.rawValue)
                        Text(outlook.reason).font(.caption).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("player-development-outlook")
                }
            }
            if overview == nil { ProgressView("Loading season reviews…") }
            if let recent = overview?.development, let review = recent.development {
                NavigationLink("Development · \(String(recent.year))") {
                    List {
                        Section("Season review · \(String(recent.year))") {
                            ForEach(review.findings(for: recent, at: athlete.position, observer: career.userClub), id: \.self) { Text($0) }
                        }
                        if let call = prospect?.selectionProjection {
                            Section("Draft night · \(String(call.year))") {
                                LabeledContent(call.role, value: "\(call.low)–\(call.high)")
                                if let takeaway = call.takeaway { Text(takeaway) }
                            }
                        } else if let filed = prospect?.filedBoardRole {
                            Section("College scouting") { Text(filed) }
                        }
                        Section("Evidence") {
                            if let sample = prospect?.professionalRoleSample(in: recent) { Text(sample) }
                            ForEach(review.evidence(for: recent, at: athlete.position, observer: career.userClub), id: \.self) { Text($0) }
                        }
                    }.navigationTitle("Development")
                }
            }
            if observer != nil, let trend = RatingTrend(grades: grades) {
                VStack(alignment: .leading, spacing: 2) {
                    LabeledContent("Last season", value: trend.rawValue)
                    Text("Season-end overall \(grades[grades.count - 2]) to \(grades[grades.count - 1])")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("player-trend")
            }
            if let observer {
                VStack(alignment: .leading, spacing: 2) {
                    LabeledContent("Mentoring willingness", value: String(career.mentoringRating(of: athlete, observer: observer)))
                    Text("How readily he teaches younger players at his position.").font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("player-mentoring")
            }
            if let prospect {
                NavigationLink("Original scouting file") { CollegeScoutingFile(prospect: prospect, career: career) }
            }
            if let overview, observer == nil && prospect == nil && overview.development == nil {
                Text("No development record on file.").foregroundStyle(.secondary)
            }
        }
        if !filed.isEmpty {
            Section("Season-end overall") {
                FigureTable(columns: ["Season", "Overall"], rows: filed.map { [String($0.year), String($0.overall)] })
                    .accessibilityIdentifier("player-overall-history")
            }
        }
    }

    /// His money year by year, what he wants from a deal, and for the GM's own player the moves he can make.
    @ViewBuilder private func contractArea(_ career: Career, file: Affiliation) -> some View {
        let signed = career.market?.contracts[athlete.id] != nil
        Section("Contract") {
            if signed {
                ContractTermsRows(career: career, playerID: athlete.id)
            } else {
                LabeledContent("Contract", value: file.status ?? "Unsigned")
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Contract priorities").font(.caption).foregroundStyle(.secondary)
                Text(career.contractPriorities(of: athlete).summary).font(.subheadline)
            }.accessibilityElement(children: .combine)
                .accessibilityIdentifier("player-priorities")
            if let morale = career.morale(of: athlete) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Morale").font(.caption).foregroundStyle(.secondary)
                    Text(morale.summary).font(.subheadline)
                }.accessibilityElement(children: .combine)
                    .accessibilityIdentifier("player-morale")
            }
            if let holdout = career.holdoutStatus(of: athlete.id) {
                Text(holdout.text).font(.subheadline).accessibilityIdentifier("player-holdout")
            }
        }
        if signed, let club = career.userClub, file.club == club, file.status == nil {
            Section {
                NavigationLink("Extension, tag and trade options") { PlayerContract(club: club, playerID: athlete.id) }
                    .accessibilityIdentifier("player-contract-desk")
                if career.tradeWindowOpen, (career.market?.contracts[athlete.id]?.years ?? 0) > 0 {
                    NavigationLink("Shop to the league") { ShopOffersRoom(club: club, assets: TradeAssets(players: [athlete.id])) }
                        .accessibilityIdentifier("player-shop")
                }
                ReleaseRow(career: career, playerID: athlete.id, releasing: $releasing)
            }
        }
        // A rival's player: whether his club would move him, its price, and the way into a deal for him (#466).
        if signed, let club = career.userClub, let owner = file.club, owner != club, file.status == nil, career.tradeWindowOpen,
           let asking = career.tradeAsk(for: athlete.id, from: owner) {
            let status = career.tradeAvailability(of: athlete.id, from: owner)
            Section("Trade") {
                LabeledContent("Status", value: status.rawValue)
                LabeledContent("Asking price", value: "\(asking.formatted()) · \(career.pickEquivalent(asking))")
                NavigationLink("Trade for \(athlete.name)") {
                    TradeProposalRoom(club: club, partner: owner, receiving: TradeAssets(players: [athlete.id]), asksOnOpen: true)
                }
                .accessibilityIdentifier("player-trade-for")
            }
        }
    }

    private var staffObservations: some View {
        Section("Staff observations") {
            if athlete.position == .qb {
                LabeledContent("First-read preference", value: athlete.style.firstReadPreference)
                LabeledContent("First read covered", value: athlete.style.coveredReadPreference)
                if let line, line.film != nil, let evidence = line.downfieldThrowEvidence { Text(evidence) }
                Text(athlete.style.risk > 0.6 ? "Will challenge tight coverage." : "Prefers a cleaner throwing window.")
            } else {
                switch athlete.position {
                case .rb:
                    Text(athlete.style.patience > 0.5 ? "Waits for the cutback. Early penetration can catch him before he accelerates." :
                            "Attacks the first crease and gets downhill quickly.")
                case .cb,.lb,.s:
                    Text(athlete.style.risk > 0.5 ? "Drives on early routes. A double move can get behind him without safety help." :
                            "Keeps leverage on deeper routes and concedes more space underneath.")
                case .edge,.dt:
                    Text(athlete.style.vertical > 0.5 ? "Takes an upfield path. Can shorten a long drop and open a lane inside." :
                            "Keeps his rush tighter to the pocket and protects the inside lane.")
                default:
                    if let career = store.career {
                        Text(career.matchupStyleNote(for: athlete, observer: career.userClub ?? career.playerAffiliation(athlete.id).club ?? 0))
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
        .navigationTitle("Season statistics")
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
        .navigationTitle("Career history")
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
        }.navigationTitle("Receiving alignment")
    }
}

struct CollegeScoutingFile: View {
    let prospect: Prospect
    let career: Career
    var body: some View {
        List {
            let headline = career.draftReportHeadline(for: prospect)
            ForEach(Array(headline.enumerated()), id: \.offset) { index, line in
                Text(line).font(index == 1 ? .headline : .subheadline)
                    .accessibilityIdentifier("draft-overview-\(index)")
            }
            if let observer = career.userClub {
                let observed = prospect.originalSkillRatings(observer: observer)
                if !observed.isEmpty {
                    DisclosureGroup("Individual ratings") {
                        ForEach(observed) { rating in
                            if let estimate = rating.originalEstimate {
                                LabeledContent(rating.label, value: estimate)
                                Text(rating.evidence).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            DisclosureGroup("Scouting evidence") {
                let notes = [career.collegeEntry(for: prospect)] + prospect.originalScoutingNotes
                ForEach(Array(notes.filter { !headline.contains($0) }.enumerated()), id: \.offset) { _, note in Text(note) }
                if let workload = career.rookieWorkload(for: prospect) { Text(workload) }
            }
        }.navigationTitle("Original scouting file")
    }
}

private struct GameFilmLookup {
    let name: (Int) -> String
    let position: Position?
}

private actor GameFilmReader {
    func lookup(in career: Career, player: Int?) -> GameFilmLookup? {
        guard !Task.isCancelled else { return nil }
        let name = career.filmNameLookup()
        let position = player.flatMap { id in
            career.currentPersonnel(for: id)?.player.position ?? career.priorSeasons(id).last?.position
        }
        return GameFilmLookup(name: name, position: position)
    }
}

struct GameRoom: View {
    private struct Request: Equatable {
        let career, snapshot: UUID
        let player: Int?
    }

    @EnvironmentObject private var store: FrontOffice
    let game: GameRecord
    let career: Career
    let playerID: Int?
    @State private var highlights = true
    @State private var sacksOnly = false
    @State private var snapshot = UUID()
    @State private var reader = GameFilmReader()
    @State private var loaded: (request: Request, lookup: GameFilmLookup)?

    init(game: GameRecord, career: Career, playerID: Int? = nil) {
        self.game = game
        self.career = career
        self.playerID = playerID
    }

    var body: some View {
        let request = Request(career: career.id, snapshot: snapshot, player: playerID)
        let lookup = loaded.flatMap { $0.request == request ? $0.lookup : nil }
        let sacksTaken = (playerID.flatMap { game.players[$0]?.sacksTaken } ?? 0) > 0
        let sacksAllowed = (playerID.flatMap { game.players[$0]?.sacksAllowed } ?? 0) > 0
        let hasSacks = sacksTaken || sacksAllowed
        List {
            if let playerID, let line = game.players[playerID] {
                if let lookup {
                    let headline = line.headline(at: lookup.position)
                    let facts = line.supportingFacts(at: lookup.position)
                    Section("Game line · \(game.periodLabel)") {
                        Text(headline).accessibilityIdentifier("individual-game-line")
                        StatLineTables(line: line, position: lookup.position, rowName: "Game")
                        if !facts.isEmpty {
                            DisclosureGroup("Full box score") {
                                ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in Text(fact) }
                            }
                        }
                    }
                }
            } else {
                Section("Final · \(game.periodLabel)") {
                    ClubScoreLine(club: career.clubs[game.awayID], points: game.awayPoints, away: true)
                    ClubScoreLine(club: career.clubs[game.homeID], points: game.homePoints, away: false)
                }.font(.headline)
            }
            if playerID == nil {
                ScoringSummaryLink(career: career, game: game)
                NavigationLink("Box score") { BoxScoreRoom(game: game, career: career) }
            }
            Section {
                if let lookup {
                    if playerID == nil {
                        Picker("Film", selection: $highlights) {
                            Text("Highlights").tag(true)
                            Text("All plays").tag(false)
                        }.pickerStyle(.segmented)
                    } else if hasSacks {
                        Picker("Player film", selection: $sacksOnly) {
                            Text("All snaps").tag(false)
                            Text(sacksAllowed ? "Sacks allowed" : "Sacks taken").tag(true)
                        }.pickerStyle(.segmented)
                    }
                    if let playerID, !(sacksOnly && hasSacks) {
                        ForEach(game.snaps(for: playerID)) { snap in
                            if let attempt = snap.conversion {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(attempt.result) · \(attempt.role)").font(.subheadline.weight(.semibold))
                                    Text("\(snap.clock) · \(career.clubs[attempt.participantClub].name)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            } else {
                                FilmRow(play: snap.play, club: career.clubs[snap.play.filmClubID].name,
                                        film: snap.play.film(name: lookup.name, clubName: { career.clubs[$0].name }))
                            }
                        }
                    } else {
                        ForEach(game.events.filter { play in
                            if let playerID { return sacksAllowed ? play.sackAllowedBy == playerID : play.isSackTaken(by: playerID) }
                            return !highlights || play.isHighlight
                        }) { play in
                            FilmRow(play: play, club: career.clubs[play.filmClubID].name,
                                    film: play.film(name: lookup.name, focus: playerID == nil ? nil : .sacks, clubName: { career.clubs[$0].name }))
                        }
                    }
                } else {
                    ProgressView("Loading game film…")
                }
            }
        }
        .navigationTitle(playerID.map { lookup?.name($0) ?? "Player film" } ?? "Game film")
        .onReceive(store.$career) { _ in
            snapshot = UUID()
            loaded = nil
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let lookup = await reader.lookup(in: career, player: playerID),
                  !Task.isCancelled else { return }
            loaded = (request, lookup)
        }
    }
}

struct LeagueRoom: View {
    let career: Career
    @State private var conference = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var columnScale: CGFloat = 1

    private var showsTable: Bool { typeSize < .xxLarge }

    var body: some View {
        let table = Standings.table(career.schedule)
        let streaks = Self.streaks(in: career.schedule)
        List {
            weeklyGames
            Picker("Conference", selection: $conference) {
                Text("Continental").tag(0)
                Text("Federation").tag(1)
            }.pickerStyle(.segmented)
            NavigationLink("League history") { LeagueHistoryRoom() }
            NavigationLink("Season stats") { SeasonStatsRoom(game: career) }
                .accessibilityIdentifier("league-season-stats")
            NavigationLink("League leaders") { StatLeadersRoom(game: career) }
                .accessibilityIdentifier("league-leaders")
            NavigationLink("Season schedule") { SeasonScheduleRoom(career: career) }
            NavigationLink("Playoff picture") { PlayoffPictureRoom(career: career, conference: conference) }
            ForEach(0..<4) { division in
                let teams = table.filter { $0.id / 4 == conference * 4 + division }
                Section(["North", "East", "South", "West"][division]) {
                    if showsTable { tableHeader }
                    ForEach(Standings.ranked(teams, table: table)) { row in
                        NavigationLink {
                            ClubReportRoom(career: career, club: row.id)
                        } label: {
                            standing(row, streak: streaks[row.id])
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .accessibilityIdentifier("standings-club-\(row.id)")
                    }
                }
            }
        }.navigationTitle("League")
    }

    private var weeklyGames: some View {
        let week = min(22, career.week)
        let games = career.schedule.filter { $0.week == week }
        return Section("\(Career.weekName(week)) games") {
            if games.isEmpty {
                Text("No games scheduled.").foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(games) { game in
                            VStack(alignment: .leading, spacing: 4) {
                                matchupTeam(career.clubs[game.away].name, score: game.awayScore)
                                matchupTeam("at \(career.clubs[game.home].name)", score: game.homeScore)
                            }
                            .font(.subheadline)
                            .padding(10)
                            .background(Color(uiColor: .systemGray5), in: RoundedRectangle(cornerRadius: 10))
                            .containerRelativeFrame(.horizontal, count: 4, span: 3, spacing: 10)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
    }

    private func matchupTeam(_ name: String, score: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(name).frame(maxWidth: .infinity, alignment: .leading)
            if let score { Text(score.formatted()).monospacedDigit().fontWeight(.semibold) }
        }
    }

    private var tableHeader: some View {
        HStack(spacing: 7) {
            Text("Club").frame(maxWidth: .infinity, alignment: .leading)
            columns(record: "Record", forPoints: "PF", against: "PA", streak: "Streak")
            Color.clear.frame(width: 13, height: 1)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
        .environment(\.defaultMinListRowHeight, 0)
        .accessibilityHidden(true)
    }

    private func standing(_ row: TeamStanding, streak: Streak?) -> some View {
        let name = career.clubs[row.id].name
        let form = streak?.spoken ?? "No games played"
        let club = HStack(spacing: 7) {
            ClubCrest(club: row.id).frame(width: 24, height: 24)
            Text(name).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
        }
        return Group {
            if showsTable {
                HStack(spacing: 7) {
                    club.frame(maxWidth: .infinity, alignment: .leading)
                    columns(record: row.label, forPoints: row.pointsFor.formatted(),
                            against: row.pointsAgainst.formatted(), streak: streak?.label ?? "None")
                        .font(.caption)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    club
                    Text("Record \(row.label) · \(form)")
                    Text("\(row.pointsFor) points for · \(row.pointsAgainst) against")
                }.font(.caption)
            }
        }
        .foregroundStyle(.primary)
        .frame(minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name). Wins \(row.wins), losses \(row.losses), ties \(row.ties). \(row.pointsFor) points for, \(row.pointsAgainst) points against. \(form).")
    }

    private func columns(record: String, forPoints: String, against: String, streak: String) -> some View {
        HStack(spacing: 7) {
            Text(record).frame(width: 49 * columnScale, alignment: .trailing)
            Text(forPoints).frame(width: 29 * columnScale, alignment: .trailing)
            Text(against).frame(width: 29 * columnScale, alignment: .trailing)
            Text(streak).frame(width: 43 * columnScale, alignment: .trailing)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private struct Streak {
        enum Result: String {
            case win = "W", loss = "L", tie = "T"
        }

        let result: Result
        let count: Int
        var label: String { "\(result.rawValue)\(count)" }
        var spoken: String {
            switch result {
            case .win: "Won \(count) in a row"
            case .loss: "Lost \(count) in a row"
            case .tie: "Tied \(count) in a row"
            }
        }
    }

    private static func streaks(in schedule: [Fixture]) -> [Int: Streak] {
        var streaks: [Int: Streak] = [:]
        for fixture in schedule.filter({ $0.week <= 18 }).sorted(by: { $0.week < $1.week }) {
            guard fixture.homeScore != nil, fixture.awayScore != nil else { continue }
            for club in [fixture.home, fixture.away] {
                let result: Streak.Result = fixture.winner.map { $0 == club ? .win : .loss } ?? .tie
                let previous = streaks[club]
                let count = previous?.result == result ? (previous?.count ?? 0) + 1 : 1
                streaks[club] = Streak(result: result, count: count)
            }
        }
        return streaks
    }
}

private struct SeasonScheduleRoom: View {
    let career: Career
    @State private var selected = 1
    @State private var myClub = false

    var body: some View { ScheduleDesk(career: career) }
}
