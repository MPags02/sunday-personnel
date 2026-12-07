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

/// The question, what happens next, and both answers as full-width buttons within thumb reach.
private struct SeasonStepSheet: View {
    let step: SeasonStep
    let confirm: () -> Void, cancel: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(step.title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                if let consequence = step.consequence { Text(consequence) }
                VStack(spacing: 10) {
                    Button(role: step.isRetirement ? .destructive : nil, action: confirm) {
                        Text(step.confirmation).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Button(action: cancel) { Text(step.isRetirement ? "Continue career" : "Not yet").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                }
                .controlSize(.large)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .padding(.top, 8)
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("season-step")
    }
}

struct ClubTabs: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career
    let club: Int
    @State private var openCutdownAfterSim = false
    @State private var showCutdown = false
    @State private var watchWeek: Int?
    @State private var showBroadcast = false
    @State private var pendingStep: SeasonStep?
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

    private var office: some View {
        let team = career.clubs[club]
        let owner = career.ownershipReport(for: club)
        let fixture = career.matchup(for: club)
        let table = Standings.table(career.schedule)
        let record = table[club].label
        return List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(String(career.personnelYear))  /  \(career.calendarPeriod.uppercased())" + (record == "0–0" ? "" : "  /  \(record)"))
                        .font(.caption.monospaced().bold()).foregroundStyle(Ink.lime)
                    HStack {
                        ClubCrest(club: club).frame(width: 43,height: 43)
                        Text(team.name).font(.system(.largeTitle, design: .serif).bold())
                    }
                    Text(owner.target).font(.subheadline)
                    if let progress = owner.progress { Text(progress).font(.caption) }
                    if !career.seasonEnded {
                        if let fixture {
                            let other = fixture.home == club ? fixture.away : fixture.home
                            let theirs = table[other].label
                            Text("\(fixture.home == club ? "Hosting" : "Visiting") \(career.clubs[other].name)" + (theirs == "0–0" ? "" : " · \(theirs)"))
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 10).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else if career.week <= 18 {
                            Text("Your club has a bye this week.").font(.subheadline.weight(.semibold))
                        }
                    }
                }.foregroundStyle(.white).padding(.vertical, 12)
            }.listRowBackground(Ink.green)
            Section {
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
            }
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            if let events = career.officeCalendarEvents, let first = events.first {
                Section("Calendar stopped") {
                    NavigationLink { calendarDestination(first) } label: {
                        Text(first.subject == .deadline ? career.tradeDeadlineNotice ?? first.detail : first.detail)
                    }
                    if events.count > 1 {
                        RowDisclosure("More updates · \(events.count - 1)") {
                            ForEach(Array(events.dropFirst().enumerated()), id: \.offset) { _, event in
                                NavigationLink { calendarDestination(event) } label: { Text(event.detail) }
                            }
                        }
                    }
                }
            } else if career.calendarEvents == nil, let notice = career.calendarNotice {
                Section("Calendar stopped") { Text(notice) }
            }
            if !career.seasonEnded {
                let cleared = career.clearedFromIR(for: club)
                let deadline = career.calendarEvents?.contains(where: { $0.subject == .deadline }) != true ? career.tradeDeadlineNotice : nil
                let injuries = career.weeklyStarterInjuries(for: club)
                if !cleared.isEmpty || deadline != nil || injuries != nil {
                    Section("Needs you") {
                        if let injuries {
                            NavigationLink { injuredStarterDepth(injuries) } label: { Label(injuries.title, systemImage: "cross.case") }
                                .accessibilityIdentifier("week-starter-injuries")
                        }
                        if let first = cleared.first {
                            if cleared.count == 1 {
                                NavigationLink { InjuryReturnRoom(playerID: first.id, club: club) } label: {
                                    Label("\(career.nameWithOverall(first, observer: club)) cleared · Review return", systemImage: "arrow.uturn.up")
                                }
                            } else {
                                NavigationLink { ReserveRoom(club: club) } label: { Label("\(cleared.count) cleared from IR", systemImage: "arrow.uturn.up") }
                            }
                        }
                        if let deadline {
                            NavigationLink { TradeDesk(club: club) } label: { Label(deadline, systemImage: "clock") }
                                .accessibilityIdentifier("week-trade-deadline")
                        }
                    }
                }
                Section("This week") {
                    Button {
                        store.edit { try $0.advanceWeek() }
                    } label: {
                        Label("Advance \(career.weekName.lowercased())", systemImage: "forward.fill")
                            .font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    // The club green holds white text in Light and Dark.
                    .buttonStyle(.borderedProminent).tint(Ink.green)
                    .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                    if fixture != nil {
                        Button {
                            watchWeek = career.week
                            store.edit { try $0.advanceWeek() }
                        } label: {
                            Label("Watch this game", systemImage: "play.rectangle")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                    }
                    NavigationLink("Advance several weeks") {
                        AdvanceCalendar(week: career.week)
                    }
                    // Offers settle as the week is played. Their answers wait here (#468).
                    let answers = career.latestOfferAnswers
                    if !answers.isEmpty {
                        NavigationLink { OfferAnswersRoom(club: club) } label: {
                            LabeledContent("Offer answers", value: OfferAnswerTally.summary(answers))
                        }
                        .accessibilityIdentifier("week-offer-answers")
                    }
                    if career.week >= 15 {
                        let field = PlayoffPicture(schedule: career.schedule, conference: club / 16)
                        NavigationLink { PlayoffPictureRoom(career: career, conference: club / 16) } label: {
                            Text(field.status(for: club, entering: career.week, name: { career.clubs[$0].name }))
                        }
                    }
                    if let last = career.previousClubGame(club) {
                        NavigationLink { ArchivedGameRoom(game: career, entry: last) } label: {
                            LabeledContent("Last game · \(Career.weekName(last.week))", value: last.result(for: club, in: career))
                        }
                    }
                }
                Section("Optional this week") {
                    if let fixture {
                        let other = fixture.home == club ? fixture.away : fixture.home
                        NavigationLink("Scout this matchup") { MatchupBrief(game: career, club: club, opponent: other) }
                    }
                    NavigationLink("Waiver wire report") { WeeklyWaiverRoom(club: club) }
                    if let update = career.developmentUpdate, update.club == club, update.year == career.year {
                        NavigationLink("Development update · after \(Career.weekName(update.week))") { DevelopmentUpdateRoom(club: club) }
                            .accessibilityIdentifier("development-update")
                    }
                }
            } else if let finish = career.history.last {
                if let market = career.market {
                    Section(market.phase.rawValue) {
                        switch market.phase {
                        case .review:
                            Button("Open retention period") { store.edit { try $0.openRetention() } }
                        case .retention:
                            let review = market.retentionReview(for: team)
                            ForEach(career.actingCoordinatorJobs.filter { $0.year == career.year }) { job in
                                CoordinatorOpeningLink(game: career, job: job)
                            }
                            Text(review.deadline)
                            NavigationLink("Review expiring contracts") { ExpiringContractsRoom(club: club) }
                            Button("Open free agency") { pendingStep = .freeAgency }
                        case .freeAgency:
                            NavigationLink("Browse free agents") { FreeAgentsRoom(club: club) }
                            Button("Resolve bidding round \(market.round)") { store.edit { try $0.resolveMarketRound() } }
                            Button("Start the draft") { pendingStep = .draft }
                            if market.round <= 1 {
                                Text("Other clubs settle their opening bids before the first pick, even if you pass.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        case .draft:
                            NavigationLink("Make your draft pick") { DraftRoom(club: club) }
                        case .camp:
                            LabeledContent("Active roster", value: "\(team.players.count) / 53")
                            if let report = career.campReport, report.club == club, report.year == career.year + 1 {
                                NavigationLink("Camp report · \(report.movers(atLeast: 3).count) big changes") { CampReportRoom(club: club) }
                                    .accessibilityIdentifier("camp-report")
                            }
                            NavigationLink("Undrafted rookies") { DraftRoom(club: club) }
                            NavigationLink("Camp position battles") { CampRoom(club: club) }
                            ForEach(team.players.filter { career.isHoldingOut($0.id) }) { player in
                                NavigationLink("\(player.name) is holding out") { PlayerContract(club: club, playerID: player.id) }
                                    .accessibilityIdentifier("holdout-\(player.id)")
                            }
                            if !market.offers.isEmpty {
                                Button("Resolve camp offers") { store.edit(feedback: .signing) { try $0.resolveMarketRound() } }
                            }
                            if !career.latestOfferAnswers.isEmpty {
                                NavigationLink { OfferAnswersRoom(club: club) } label: {
                                    LabeledContent("Offer answers", value: OfferAnswerTally.summary(career.latestOfferAnswers))
                                }
                                .accessibilityIdentifier("camp-offer-answers")
                            }
                            if career.remainingPreseasonGames > 0 {
                                Button("Play a preseason game") { store.edit { try $0.playPreseason() } }
                            }
                            NavigationLink("Review proposed 53") { CutdownRoom(club: club) }
                            if let advance = career.campFastForward {
                                Button(advance.title) {
                                    if advance.reviewRoster {
                                        openCutdownAfterSim = true
                                        store.edit { try $0.finishPreseason() }
                                    } else { pendingStep = .season(simulatesPreseason: career.remainingPreseasonGames > 0) }
                                }
                            }
                        case .season: EmptyView()
                        }
                        if !career.fifthYearOptions.isEmpty {
                            NavigationLink("Review fifth-year options") { FifthYearOptionsRoom() }
                        }
                        if [.freeAgency, .draft, .camp].contains(market.phase), let round = market.lastBiddingRound, round.year == career.year + 1 {
                            NavigationLink("Last bidding round") { BiddingRoundRoom(round: round, career: career, club: club) }
                        }
                    }
                }
                Section("Season review") {
                    let standing = Standings.table(career.schedule)[club]
                    let division = Standings.ranked(Standings.table(career.schedule).filter { $0.id / 4 == club / 4 })
                    LabeledContent("Your record", value: standing.label)
                    if let place = division.firstIndex(where: { $0.id == club }) {
                        LabeledContent("Division finish", value: "\(place + 1) of \(division.count)")
                    }
                    LabeledContent("Points for", value: standing.pointsFor.formatted())
                    LabeledContent("Points against", value: standing.pointsAgainst.formatted())
                    LabeledContent("Champion", value: career.clubs[finish.champion].name)
                }
            }
            let injured = team.players.filter { $0.weeksOut > 0 }
            Section("Medical report") {
                if injured.isEmpty {
                    Text("No injuries on your active roster.").foregroundStyle(.secondary)
                }
                ForEach(injured) { athlete in
                    LabeledContent(career.marketLine(for: athlete, observer: club).text, value: "\(athlete.weeksOut) wk")
                }
            }
            NavigationLink("League feed") { LeagueFeedRoom(career: career) }
            Section("Staff") {
                LabeledContent("Head coach", value: career.offices[club].coach)
                LabeledContent("Attack", value: team.plan.offense.rawValue)
                LabeledContent("Coverage", value: team.plan.defense.rawValue)
                NavigationLink("Manage staff") { StaffRoom(club: club) }
            }
            Section("Career") {
                Text(owner.pressure)
                if let review = owner.priorReview { Text(review) }
                NavigationLink("Career options") { CareerOptions() }
                Button("Retire as GM") { pendingStep = .retirement }
            }
        }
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
        .sheet(item: $pendingStep) { step in
            SeasonStepSheet(step: step, confirm: {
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

private struct AdvanceCalendar: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let week: Int

    var body: some View {
        List {
            Section {
                Button("Four weeks") { advance(to: min(23, week + 4)) }
                if week < 19 { Button("To the playoffs") { advance(to: 19) } }
                Button("To season review") { advance(to: 23) }
            } footer: {
                Text("The calendar pauses at deadlines and for the decisions you selected in Career options.")
            }
        }
        .navigationTitle("Advance calendar")
    }

    private func advance(to week: Int) {
        dismiss()
        store.advanceCalendar(to: week)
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
        /// The season's leading figures with their league rank, for the tiles above the table (#486).
        let tiles: [FileTile]
        let chart: PlayerGameChart?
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
            let chart = try? career.gameChart(for: athlete, season: season.year, checkingCancellation: Task.checkCancellation)
            recent = .init(year: season.year, line: season.line, splits: splits, tiles: tiles, chart: chart)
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
    private let subject: Athlete
    private let subjectLine: PlayerLine?
    var depthClub: Int?
    /// The list this file was opened from, in its order, so the GM can step to the next player (#486).
    private let siblings: [Athlete]
    @State private var stepped: Athlete?
    @State private var chosenArea: PlayerFileArea?
    @State private var releasing = false
    @State private var loadedOverview: (request: PlayerFileSeasonRequest, overview: PlayerFileSeasonOverview)?
    @State private var loadedAlignment: (request: ReceivingAlignmentRequest, periods: [ReceivingAlignmentPeriod])?
    @State private var loadedHonors: (request: HistoryRequest, awards: [String])?
    @State private var loadedMoves: (request: HistoryRequest, moves: [String])?
    @State private var loadedDetails: (request: HistoryRequest, details: PlayerCareerDetails)?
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
        .sheet(isPresented: $releasing) { ReleaseSheet(playerID: athlete.id) }
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar }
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
            } else if deal != nil, let owner = file.club, owner != club, file.status == nil, career.tradeWindowOpen,
                      let asking = career.tradeAsk(for: athlete.id, from: owner) {
                VStack(spacing: 6) {
                    Text(verbatim: "\(career.clubs[owner].name) asks \(career.pickEquivalent(asking))")
                        .font(.footnote).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    NavigationLink {
                        TradeProposalRoom(club: club, partner: owner, receiving: TradeAssets(players: [athlete.id]), asksOnOpen: true)
                    } label: { FileBarLabel(title: "Trade for \(athlete.name)") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("player-trade-for")
                }
                .padding(.horizontal).padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(.regularMaterial)
            }
        }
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
        let members = shown.map { RoomMember(id: $0.player.id, name: $0.player.name, range: $0.range, isSubject: $0.player.id == athlete.id) }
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
                if let chart = season.chart {
                    PlayerGameBars(chart: chart) { club in career.clubs.indices.contains(club) ? career.clubs[club].name : "" }
                        .id(chart.year * 100_000 + athlete.id)
                }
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
        let prospect = career.collegeFile(for: athlete.id)
        let filed = overview?.grades ?? []
        let grades = filed.map(\.overall)
        let observer = file.retired ? nil : career.userClub ?? file.club
        let read = observer.map { career.potentialRead(of: athlete, observer: $0) }
        let outlook = observer.flatMap { career.developmentOutlook(of: athlete, observer: $0) }
        let trend = observer == nil ? nil : RatingTrend(grades: grades)
        Section("Development") {
            if let read {
                LabeledContent("Potential", value: read.text)
                    .accessibilityIdentifier("player-potential")
            }
            if let observer, let read {
                let now = RatingSpan(career.displayedProGrade(athlete, observer: observer, onMarket: file.club == nil).grade)
                let room = read.peaked ? "At peak" : now.map { "Up to +\(max(0, read.high - $0.middle))" } ?? read.text
                let last = grades.count >= 2 ? grades[grades.count - 1] - grades[grades.count - 2] : nil
                FileTiles(tiles: [
                    FileTile(label: "Growth pace", value: outlook?.pace.rawValue ?? StatColumn.unrecorded,
                             identifier: "player-development-outlook"),
                    FileTile(label: "Last season", value: last.map { $0 > 0 ? "+\($0)" : String($0) } ?? StatColumn.unrecorded,
                             note: trend?.rawValue ?? "", identifier: "player-trend"),
                    FileTile(label: "Room to grow", value: room, identifier: "player-room-to-grow"),
                    FileTile(label: "Mentoring", value: String(career.mentoringRating(of: athlete, observer: observer)),
                             identifier: "player-mentoring"),
                ])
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
            if let prospect {
                NavigationLink("Original scouting file") { CollegeScoutingFile(prospect: prospect, career: career) }
            }
            if let overview, observer == nil && prospect == nil && overview.development == nil {
                Text("No development record on file.").foregroundStyle(.secondary)
            }
        }
        if !filed.isEmpty {
            Section("Season-end overall") {
                OverallHistoryChart(grades: filed, band: read.flatMap { read -> ClosedRange<Int>? in
                    read.peaked ? nil : min(read.low, read.high)...max(read.low, read.high)
                })
                .accessibilityIdentifier("player-overall-history")
            }
        }
        if let observer {
            let drivers = career.developmentDrivers(of: athlete, observer: observer)
            if !drivers.isEmpty {
                Section("What is driving it") { ForEach(drivers) { DevelopmentDriverRow(driver: $0) } }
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
            PriorityMeters(priorities: career.contractPriorities(of: athlete))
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
        if signed, let club = career.userClub, let owner = file.club, owner != club, file.status == nil, career.tradeWindowOpen,
           let asking = career.tradeAsk(for: athlete.id, from: owner) {
            let status = career.tradeAvailability(of: athlete.id, from: owner)
            Section("Trade") {
                LabeledContent("Status", value: status.rawValue)
                LabeledContent("Asking price", value: "\(asking.formatted()) · \(career.pickEquivalent(asking))")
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

    var body: some View {
        let fields = selected >= 19 ? (0..<2).map { PlayoffPicture(schedule: career.schedule, conference: $0) } : []
        List {
            Picker("Week", selection: $selected) {
                ForEach(Set(career.schedule.map(\.week)).sorted(), id: \.self) { w in Text(Career.weekName(w)).tag(w) }
            }
            Toggle("My club only", isOn: $myClub)
            let fixtures = career.schedule.filter { $0.week == selected && (!myClub || $0.includes(career.userClub ?? -1)) }
            if fixtures.isEmpty, let id = career.userClub {
                Text(selected <= 18 ? "Bye week" : fields[id / 16].status(for: id, entering: selected, name: { career.clubs[$0].name }))
            }
            ForEach(fixtures) { fixture in
                VStack(alignment: .leading) {
                    LabeledContent(scheduleName(fixture.away, fields), value: fixture.awayScore.map(String.init) ?? "Away")
                    LabeledContent(scheduleName(fixture.home, fields), value: fixture.homeScore.map(String.init) ?? "Home")
                    Text("Stadium · \(StadiumRoof.of(club: fixture.home).label)").font(.caption)
                    if let film = career.archivedGame(for: fixture) {
                        NavigationLink("Open game film") { ArchivedGameRoom(game: career, entry: film) }
                    } else if fixture.week > 18, fixture.played,
                              let saved = career.opposingPlayoffBook(year: career.year, fixture: fixture.id) {
                        NavigationLink("Box score") {
                            ArchivedBoxDestination(game: career, entry: saved, saved: saved.book)
                        }
                    }
                }
            }
        }
        .navigationTitle("Season schedule")
        .onAppear { selected = min(22, career.week) }
    }

    private func scheduleName(_ club: Int, _ fields: [PlayoffPicture]) -> String {
        fields.isEmpty ? career.clubs[club].name : fields[club / 16].seededName(club) { career.clubs[$0].name }
    }
}
