import SwiftUI

struct ClubTabs: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career
    let club: Int
    @State private var watchWeek: Int?
    @State private var showBroadcast = false
    @State private var confirmRetirement = false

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

    private var office: some View {
        let team = career.clubs[club]
        let standings = Standings.table(career.schedule)
        let fixture = career.matchup(for: club)
        return List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(String(career.personnelYear))  /  \(career.calendarPeriod.uppercased())")
                        .font(.caption.monospaced().bold()).foregroundStyle(Ink.lime)
                    HStack {
                        ClubCrest(club: club).frame(width: 43,height: 43)
                        Text(team.name).font(.system(.largeTitle, design: .serif).bold())
                    }
                    Text("\(standings[club].label)  ·  \(career.offices[club].mandate)").font(.subheadline)
                }.foregroundStyle(.white).padding(.vertical, 12)
            }.listRowBackground(Ink.green)
            if let events = career.calendarEvents, let first = events.first {
                Section("Calendar stopped") {
                    NavigationLink { calendarDestination(first) } label: { Text(first.detail) }
                    if events.count > 1 {
                        DisclosureGroup("More updates · \(events.count - 1)") {
                            ForEach(Array(events.dropFirst().enumerated()), id: \.offset) { _, event in
                                NavigationLink { calendarDestination(event) } label: { Text(event.detail) }
                            }
                        }
                    }
                }
            } else if let notice = career.calendarNotice {
                Section("Calendar stopped") { Text(notice) }
            }
            if !career.seasonEnded {
                Section("This week") {
                    let cleared = career.clearedFromIR(for: club)
                    if let first = cleared.first {
                        if cleared.count == 1 {
                            NavigationLink("\(first.name) cleared · Review return") { InjuryReturnRoom(playerID: first.id, club: club) }
                        } else {
                            NavigationLink("\(cleared.count) cleared from IR") { ReserveRoom(club: club) }
                        }
                    }
                    if let fixture {
                        let other = fixture.home == club ? fixture.away : fixture.home
                        LabeledContent(fixture.home == club ? "Hosting" : "Visiting", value: career.clubs[other].name)
                    } else {
                        Text(career.week <= 18 ? "Your club has a bye this week." : "Follow the remaining playoff clubs.")
                    }
                    Button {
                        store.edit { try $0.advanceWeek() }
                    } label: { Label("Advance \(career.weekName.lowercased())", systemImage: "forward.fill") }
                    if fixture != nil {
                        Button("Watch this game", systemImage: "play.rectangle") {
                            watchWeek = career.week
                            store.edit { try $0.advanceWeek() }
                        }
                    }
                    NavigationLink("Advance several weeks") {
                        AdvanceCalendar(week: career.week)
                    }
                }
                Section("Optional this week") {
                    if let fixture {
                        let other = fixture.home == club ? fixture.away : fixture.home
                        NavigationLink("Scout this matchup") { MatchupBrief(game: career, club: club, opponent: other) }
                    }
                    NavigationLink("Waiver wire report") { WeeklyWaiverRoom(club: club) }
                }
            } else if let finish = career.history.last {
                if let market = career.market {
                    Section(market.phase.rawValue) {
                        switch market.phase {
                        case .review:
                            Button("Open retention period") { store.edit { try $0.openRetention() } }
                        case .retention:
                            let review = market.retentionReview(for: team)
                            Text(review.deadline)
                            NavigationLink("Review expiring contracts") { ExpiringContractsRoom(club: club) }
                            Button("Open free agency") { store.edit { try $0.openFreeAgency() } }
                        case .freeAgency:
                            NavigationLink("Browse free agents") { FreeAgentsRoom(club: club) }
                            Button("Resolve bidding round \(market.round)") { store.edit { try $0.resolveMarketRound() } }
                            Button("Start the draft") { store.edit { try $0.beginDraft() } }
                            if market.round <= 1 {
                                Text("Other clubs settle their opening bids before the first pick, even if you pass.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        case .draft:
                            NavigationLink("Make your draft pick") { DraftRoom(club: club) }
                        case .camp:
                            LabeledContent("Active roster", value: "\(team.players.count) / 53")
                            NavigationLink("Undrafted rookies") { DraftRoom(club: club) }
                            NavigationLink("Camp position battles") { CampRoom(club: club) }
                            if !market.offers.isEmpty {
                                Button("Resolve camp offers") { store.edit { try $0.resolveMarketRound() } }
                            }
                            if (career.campGamesPlayed ?? 0) < 3 {
                                Button("Play a preseason game") { store.edit { try $0.playPreseason() } }
                            }
                            NavigationLink("Review proposed 53") { CutdownRoom(club: club) }
                            Button("Start next season") { store.edit { try $0.startNextSeason() } }
                        case .season: EmptyView()
                        }
                        if [.freeAgency, .draft, .camp].contains(market.phase), let round = market.lastBiddingRound, round.year == career.year + 1 {
                            NavigationLink("Last bidding round") { BiddingRoundRoom(round: round, career: career, club: club) }
                        }
                    }
                }
                Section("Season review") {
                    LabeledContent("Champion", value: career.clubs[finish.champion].name)
                    LabeledContent("Your record", value: standings[club].label)
                }
            }
            let injured = team.players.filter { $0.weeksOut > 0 }
            if !injured.isEmpty {
                Section("Medical report") {
                    ForEach(injured) { athlete in
                        LabeledContent("\(athlete.position.rawValue)  \(athlete.name)", value: "\(athlete.weeksOut) wk")
                    }
                }
            }
            Section("Staff") {
                LabeledContent("Head coach", value: career.offices[club].coach)
                LabeledContent("Attack", value: team.plan.offense.rawValue)
                LabeledContent("Coverage", value: team.plan.defense.rawValue)
                NavigationLink("Manage staff") { StaffRoom(club: club) }
            }
            Section("Career") {
                if let review = career.offices[club].lastReview { Text("Owner’s last review · " + review) }
                NavigationLink("Career options") { CareerOptions() }
                Button("Retire as GM") { confirmRetirement = true }
            }
        }
        .navigationTitle("Front office")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Retire from this career?", isPresented: $confirmRetirement) {
            Button("Retire and archive career", role: .destructive) { store.edit { $0.retireGM() } }
            Button("Continue career", role: .cancel) {}
        }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Careers") { store.career = nil } } }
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
                                Text("\(position.rawValue)\(index + 1) · \(p.name)").font(.headline)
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
    init(career: Career, club: Int, editable: Bool, startingAt position: Position = .qb) {
        self.career = career
        self.club = club
        self.editable = editable
        _position = State(initialValue: position)
    }
    var body: some View {
        let team = career.clubs[club]
        let players = team.depth(at: position)
        List {
            Section {
                Picker("Position", selection: $position) {
                    ForEach(Position.allCases) { Text($0.rawValue).tag($0) }
                }.accessibilityIdentifier("depth-position")
                if players.count > 1 {
                    NavigationLink("Compare players") { DepthComparison(career: career, club: club, position: position) }
                }
            }
            Section(team.name) {
                ForEach(Array(players.enumerated()), id: \.element.id) { rank, player in
                    NavigationLink {
                        AthleteCard(athlete: player, line: career.statistics[player.id], depthClub: editable ? club : nil)
                    } label: {
                        HStack {
                            PlayerHeadshot(athlete: player, career: career, affiliation: team.name)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(position.rawValue)\(rank + 1)  \(player.name)").font(.headline)
                                Text(player.weeksOut > 0 ? "Out \(player.weeksOut) wk" : "Age \(player.age)")
                                    .font(.subheadline).foregroundStyle(.secondary)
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
        }.navigationTitle("Depth chart")
            .toolbar { if editable { EditButton() } }
    }

    private func move(_ id: Int, to rank: Int) {
        store.edit { $0.clubs[club].move(id, to: rank) }
    }
}

struct AthleteCard: View {
    @EnvironmentObject var store: FrontOffice
    let athlete: Athlete
    let line: PlayerLine?
    var depthClub: Int? = nil
    private var receivesRoutes: Bool { [.wr, .te].contains(athlete.position) }
    var body: some View {
        List {
            Section {
                if let career = store.career {
                    let file = career.playerAffiliation(athlete.id)
                    let contract = career.market?.contracts[athlete.id]
                    let affiliation = file.club.map { career.clubs[$0].name } ?? (file.retired ? "League archive" : "Free agent")
                    let grade = file.retired ? career.priorSeasons(athlete.id).reversed().compactMap(\.grade).first.map(String.init) ?? "—"
                        : String(Evaluation.grade(athlete, observer: career.userClub ?? file.club ?? 0))
                    FootballPlayerCard(face: PlayerCardFace(athlete, career: career.id, affiliation: affiliation,
                        edition: file.retired ? "Career archive" : "\(career.personnelYear) player file", grade: grade,
                        gradeLabel: file.retired ? "Last filed grade" : "Staff grade", context: file.status ?? contract.map { "\($0.years) yr · \(money($0.originalAnnual))/yr" } ?? "Unsigned",
                        contextLabel: file.status == nil ? "Contract" : "Status"))
                    if !file.retired { LabeledContent("Availability", value: athlete.weeksOut > 0 ? "Out \(athlete.weeksOut) weeks" : "Available") }
                    if receivesRoutes {
                        LabeledContent("Route preference", value: athlete.style.routePreference)
                            .accessibilityIdentifier("receiver-preference")
                        if !file.retired, let team = file.club ?? career.userClub {
                            let assignment = PlayerRole.preferred(at: athlete.position, in: career.clubs[team].plan)
                            LabeledContent(file.club == nil ? "Projected assignment" : "Coach assignment", value: assignment.name)
                                .accessibilityIdentifier("receiver-assignment")
                        }
                        if let depth = line?.receivingDepthSummary {
                            LabeledContent("Catches/targets", value: depth)
                                .accessibilityIdentifier("receiver-target-depth")
                        }
                    }
                } else { Text(athlete.name).font(.headline) }
                if let club = depthClub, let career = store.career, career.userClub == club,
                   let rank = career.clubs[club].depth(at: athlete.position).firstIndex(where: { $0.id == athlete.id }) {
                    LabeledContent("Depth chart", value: "\(athlete.position.rawValue)\(rank + 1)")
                    if rank > 0 {
                        Button("Move to first on the depth chart") { store.edit { $0.clubs[club].move(athlete.id, to: 0) } }
                    }
                }
            }
            if let career = store.career {
                let prospect = career.collegeFile(for: athlete.id)
                let seasons = career.priorSeasons(athlete.id)
                Section {
                    if let recent = seasons.last(where: { $0.development != nil }), let review = recent.development {
                        NavigationLink("Development · \(String(recent.year))") {
                            List {
                                Section("Season review · \(String(recent.year))") {
                                    ForEach(review.findings(for: recent, at: athlete.position, observer: career.userClub), id: \.self) { Text($0) }
                                }
                                if let call = prospect?.selectionProjection {
                                    Section("Draft night · \(String(call.year))") {
                                        LabeledContent(call.role, value: "\(call.low)–\(call.high)")
                                    }
                                } else if let filed = prospect?.filedBoardRole {
                                    Section("College scouting") { Text(filed) }
                                }
                                Section("Evidence") {
                                    if let sample = prospect?.professionalRoleSample(in: recent.line) { Text(sample) }
                                    ForEach(review.evidence(for: recent, at: athlete.position, observer: career.userClub), id: \.self) { Text($0) }
                                }
                            }.navigationTitle("Development")
                        }
                    }
                    if let prospect {
                        NavigationLink("Original scouting file") { CollegeScoutingFile(prospect: prospect, career: career) }
                    }
                    if let line { NavigationLink("Season statistics") { seasonStatistics(line) } }
                    if !seasons.isEmpty || !career.playerMoves(athlete.id).isEmpty || !career.medicalHistory(for: athlete.id).isEmpty {
                        NavigationLink("Career history") { careerHistory }
                    }
                }
            }
            if let career = store.career, let game = career.latestGame,
               game.players[athlete.id] != nil {
                NavigationLink("Watch this player's film") { GameRoom(game: game, career: career, playerID: athlete.id) }
            }
            if let career = store.career, let team = career.playerAffiliation(athlete.id).club {
                let depth = career.openingDepthFile(for: athlete, club: team)
                if !depth.isEmpty { DisclosureGroup("Opening depth chart") { ForEach(depth, id: \.self) { Text($0) } } }
            }
            if !receivesRoutes { staffObservations }
        }.navigationTitle("Player file")
    }

    private var staffObservations: some View {
        Section("Staff observations") {
            if athlete.position == .qb {
                Text(athlete.style.vertical > 0.6 ? "Looks downfield early in the progression." :
                      athlete.style.vertical < 0.35 ? "Looks for a quick completion first." : "Works through short and deep options.")
                LabeledContent("First read covered", value: athlete.style.coveredReadPreference)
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
                    Text(athlete.skills.speed > athlete.skills.power ? "Wins more often with movement than power." :
                            "Leans on strength in individual matchups.")
                }
            }
        }
    }

    private func seasonStatistics(_ line: PlayerLine) -> some View {
        List {
            LabeledContent("Snaps", value: String(line.snaps))
            if let special = line.specialSnaps, special > 0 { LabeledContent("Special teams snaps", value: String(special)) }
            if let punts = line.punting { Text(punts.summary) }
            if let stops = line.puntStops, stops > 0 { LabeledContent("Punt coverage stops under 10 yards", value: String(stops)) }
            if let count = line.returns, count > 0 { LabeledContent("Returns", value: "\(count) · \(line.returnYards ?? 0) yards") }
            if line.attempts > 0 {
                LabeledContent("Passing", value: "\(line.completions)/\(line.attempts) · \(line.passYards) yd")
                LabeledContent("TD / INT", value: "\(line.passTD) / \(line.interceptions)")
                LabeledContent("Sacks taken", value: String(line.sacksTaken))
            }
            if line.rushes > 0 { LabeledContent("Rushing", value: "\(line.rushes) for \(line.rushYards) yd") }
            if line.targets > 0 { LabeledContent("Receiving", value: "\(line.catches)/\(line.targets) · \(line.receivingYards) yd") }
            if let depth = line.receivingDepthSummary { LabeledContent("Catches/targets", value: depth) }
            if line.pressures > 0 { LabeledContent("Pressures / sacks", value: "\(line.pressures) / \(line.defensiveSacks)") }
            if line.fieldGoalAttempts > 0 { LabeledContent("Field goals", value: "\(line.fieldGoals)/\(line.fieldGoalAttempts)") }
            if let film = line.film {
                ForEach(film.assignments?.summary ?? [], id: \.self) { Text($0).font(.subheadline) }
                if film.firstReads > 0 { LabeledContent("Open on first read", value: "\(film.wonWindow) / \(film.firstReads)") }
                if film.catchableTargets > 0 { LabeledContent("Catchable targets / drops", value: "\(film.catchableTargets) / \(film.drops)") }
                if film.deepLooks > 0 { LabeledContent("Downfield looks / throws", value: "\(film.deepLooks) / \(film.deepAttempts)") }
                if film.passBlocks > 0 { LabeledContent("Pressures allowed / blocks", value: "\(film.pressuresAllowed) / \(film.passBlocks)") }
                if let blocking = film.blockingReference { Text("Protection · " + blocking.summary) }
                if let rushing = film.rushingReference { Text("Rush · " + rushing.summary) }
                if let reads = film.coverageReads { LabeledContent("Open windows allowed", value: "\(film.openWindowsAllowed ?? 0) / \(reads) reads") }
                if let rushes = film.rushOpportunities { LabeledContent("Charted pass rushes", value: String(rushes)) }
            }
        }.navigationTitle("Season statistics")
    }

    private var careerHistory: some View {
        List {
            if let seasons = store.career?.priorSeasons(athlete.id), !seasons.isEmpty {
                Section("Career history") {
                    ForEach(seasons.reversed()) { season in
                        VStack(alignment: .leading) {
                            LabeledContent(String(season.year), value: "\(season.line.snaps) snaps · \(season.line.passTD + season.line.rushTD + season.line.receivingTD) TD")
                            if let grade = season.grade { Text("Season-end staff grade \(grade)").font(.caption) }
                            if season.development != nil {
                                DisclosureGroup("Development review") {
                                    ForEach(season.developmentNotes(at: athlete.position, observer: store.career?.userClub), id: \.self) { Text($0).font(.caption) }
                                }
                            }
                            if let splits = season.splits, splits.count > 1 {
                                ForEach(splits.keys.sorted(), id: \.self) { id in
                                    Text("\(store.career?.clubs[id].name ?? "Club") · \(splits[id]?.snaps ?? 0) snaps").font(.caption)
                                }
                            }
                        }
                    }
                }
            }
            if let moves = store.career?.playerMoves(athlete.id), !moves.isEmpty {
                Section("Transactions") { ForEach(Array(moves.enumerated()), id: \.offset) { _, move in Text(move) } }
            }
            if let reports = store.career?.medicalHistory(for: athlete.id), !reports.isEmpty {
                Section("Medical history") {
                    ForEach(Array(reports.reversed().enumerated()), id: \.offset) { _, report in
                        Text(report).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }.navigationTitle("Career history")
    }
}

struct CollegeScoutingFile: View {
    let prospect: Prospect
    let career: Career
    var body: some View {
        List {
            Text(career.collegeEntry(for: prospect))
            if let observer = career.userClub {
                if let role = prospect.filedRoleRange(observer: observer) { LabeledContent("Our board role", value: role) }
                let observed = prospect.individualRatings(observer: observer).filter { $0.low != nil && $0.high != nil }
                if !observed.isEmpty {
                    DisclosureGroup("Individual ratings") {
                        ForEach(observed) { rating in
                            if let low = rating.low, let high = rating.high {
                                LabeledContent(rating.label, value: "\(low)–\(high)")
                                Text(rating.evidence).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if let call = prospect.selectionProjection {
                Text(call.summary).font(.headline)
                if let outlook = call.passingOutlook { Text(outlook) }
            }
            if let usage = career.rookieWorkload(for: prospect) { Text(usage).font(.subheadline) }
            Text(prospect.collegeNote)
            ForEach(prospect.collegeAssignments ?? [], id: \.roleName) { tape in
                Text("\(tape.roleName) · \(tape.inventory)").font(.caption)
            }
            if let rationale = prospect.selectionRationale { Text("Draft-day note · " + rationale) }
            if let question = prospect.openQuestion { Text("Question from draft night · " + question) }
            ForEach(prospect.visits) { visit in
                VStack(alignment: .leading) {
                    Text(visit.roleName ?? visit.method.rawValue).font(.headline)
                    Text(visit.report)
                    Text("\(visit.source) · \(visit.dateLabel)").font(.caption).foregroundStyle(.secondary)
                }
            }
        }.navigationTitle("Original scouting file")
    }
}

struct GameRoom: View {
    let game: GameRecord
    let career: Career
    var playerID: Int? = nil
    @State private var highlights = true
    @State private var sacksOnly = false
    var body: some View {
        let name = career.filmNameLookup()
        let hasSacks = (playerID.flatMap { game.players[$0]?.sacksTaken } ?? 0) > 0
        List {
            if let playerID, let line = game.players[playerID] {
                let facts = line.boxFacts
                Section("Game line") {
                    Text(facts[0]).accessibilityIdentifier("individual-game-line")
                    if facts.count > 1 {
                        DisclosureGroup("More statistics") {
                            ForEach(Array(facts.dropFirst().enumerated()), id: \.offset) { _, fact in Text(fact) }
                        }
                    }
                }
            } else {
                Section("Final") {
                    ClubScoreLine(club: career.clubs[game.awayID], points: game.awayPoints, away: true)
                    ClubScoreLine(club: career.clubs[game.homeID], points: game.homePoints, away: false)
                }.font(.headline)
            }
            if playerID == nil {
                NavigationLink("Box score") { BoxScoreRoom(game: game, career: career) }
            }
            Section {
                if playerID == nil {
                    Picker("Film", selection: $highlights) {
                        Text("Highlights").tag(true)
                        Text("All plays").tag(false)
                    }.pickerStyle(.segmented)
                } else if hasSacks {
                    Picker("Player film", selection: $sacksOnly) {
                        Text("All snaps").tag(false)
                        Text("Sacks taken").tag(true)
                    }.pickerStyle(.segmented)
                }
                ForEach(game.events.filter { play in
                    if let playerID {
                        if sacksOnly && hasSacks { return play.isSackTaken(by: playerID) }
                        return play.includes(player: playerID)
                    }
                    return !highlights || play.points > 0 || play.onside != nil || [.interception, .fumble].contains(play.kind) || play.yards >= 20
                }) { play in
                    FilmRow(play: play, club: career.clubs[play.filmClubID].name,
                            film: play.film(name: name, focus: sacksOnly && hasSacks ? .sacks : nil))
                }
            }
        }.navigationTitle(playerID.map(name) ?? "Game film")
    }
}

struct LeagueRoom: View {
    let career: Career
    @State private var conference = 0
    var body: some View {
        let table = Standings.table(career.schedule)
        List {
            Picker("Conference", selection: $conference) {
                Text("Continental").tag(0)
                Text("Federation").tag(1)
            }.pickerStyle(.segmented)
            NavigationLink("League history") { LeagueHistoryRoom() }
            NavigationLink("League leaders") { LeagueLeaders(game: career) }
            NavigationLink("Season schedule") { SeasonScheduleRoom(career: career) }
            ForEach(0..<4) { division in
                let teams = table.filter { $0.id / 4 == conference * 4 + division }
                Section(["North", "East", "South", "West"][division]) {
                    ForEach(Standings.ranked(teams)) { row in
                        NavigationLink {
                            ClubReportRoom(career: career, club: row.id)
                        } label: {
                            HStack {
                                ClubCrest(club: row.id).frame(width: 28,height: 28)
                                LabeledContent(career.clubs[row.id].name, value: row.label)
                            }
                        }
                        .accessibilityIdentifier("standings-club-\(row.id)")
                    }
                }
            }
            Section("Schedule") {
                ForEach(career.schedule.filter { $0.week == min(22, career.week) }) { game in
                    VStack(alignment: .leading) {
                        Text("\(career.clubs[game.away].name) at \(career.clubs[game.home].name)")
                        if let h = game.homeScore, let a = game.awayScore { Text("\(a) – \(h)").font(.caption.monospaced()) }
                    }
                }
            }
        }.navigationTitle("League")
    }
}

private struct SeasonScheduleRoom: View {
    let career: Career
    @State private var selected = 1
    @State private var myClub = false

    var body: some View {
        List {
            Picker("Week", selection: $selected) {
                ForEach(Set(career.schedule.map(\.week)).sorted(), id: \.self) { w in Text("Week \(w)").tag(w) }
            }
            Toggle("My club only", isOn: $myClub)
            let fixtures = career.schedule.filter { $0.week == selected && (!myClub || $0.includes(career.userClub ?? -1)) }
            if fixtures.isEmpty { Text(selected <= 18 ? "Bye week" : "No fixture for your club this round.") }
            ForEach(fixtures) { fixture in
                VStack(alignment: .leading) {
                    LabeledContent(career.clubs[fixture.away].name, value: fixture.awayScore.map(String.init) ?? "Away")
                    LabeledContent(career.clubs[fixture.home].name, value: fixture.homeScore.map(String.init) ?? "Home")
                    if let film = career.archivedGame(for: fixture) {
                        NavigationLink("Open game film") { ArchivedGameRoom(game: career, entry: film) }
                    }
                }
            }
        }
        .navigationTitle("Season schedule")
        .onAppear { selected = min(22, career.week) }
    }
}
