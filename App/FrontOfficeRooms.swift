import SwiftUI

struct StaffRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    var body: some View {
        List {
            if let career = store.career, let office = career.staffOffice {
                let former = office.candidates.filter { office.returningRole(for: $0, at: club) != nil }
                Section("Football operations") {
                    if former.count == 1, let person = former.first,
                       let role = office.returningRole(for: person, at: club) {
                        returnLink(person, role: role)
                    } else if former.count > 1 {
                        NavigationLink {
                            List(former) { person in
                                if let role = office.returningRole(for: person, at: club) {
                                    returnLink(person, role: role)
                                }
                            }
                            .navigationTitle("Former coordinators")
                            .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            LabeledContent("Former coordinators", value: "\(former.count)")
                        }
                        .accessibilityIdentifier("former-coordinators")
                    }
                    let payroll = office.staffs[club].reduce(0) { $0 + $1.salary }
                    LabeledContent("Owner's budget", value: money(office.budgets[club]))
                    LabeledContent("Staff payroll", value: money(payroll))
                    LabeledContent("Budget room", value: money(office.budgets[club] - payroll))
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("staff-budget-room")
                }
                ForEach(office.staffs[club]) { member in
                    if let job = career.actingCoordinatorJobs.first(where: { $0.interim == member.id }) {
                        CoordinatorOpeningLink(game: career, job: job)
                    } else {
                        NavigationLink {
                            StaffSearch(club: club, role: member.role)
                        } label: {
                            StaffFigureRow(name: member.name, detail: member.role.rawValue, salary: member.salary,
                                           wins: member.wins, games: member.games, ratings: member.ratingFigures)
                        }
                        .accessibilityIdentifier("staff-member-\(member.id)")
                    }
                }
            }
        }.navigationTitle("Staff")
    }

    private func returnLink(_ person: StaffMember, role: StaffRole) -> some View {
        NavigationLink {
            StaffHireReview(person: person, route: .available(person.id, as: role))
        } label: {
            VStack(alignment: .leading) {
                Text(person.name).font(.headline)
                Text("Former \(role.rawValue.lowercased()) · \(money(person.salary(as: role)))/yr")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("returning-coordinator-\(person.id)")
    }
}

struct CoordinatorOpeningLink: View {
    let game: Career
    let job: ActingCoordinator
    var body: some View {
        NavigationLink {
            StaffSearch(club: job.club, role: job.role)
        } label: {
            VStack(alignment: .leading) {
                Text("\(job.abbreviation) opening").font(.headline)
                Text(job.departure(in: game)).foregroundStyle(.secondary)
            }
        }
    }
}

private struct StaffSearch: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    let role: StaffRole
    var body: some View {
        List {
            if let career = store.career, let front = career.staffOffice,
               let incumbent = career.staffMember(role, club: club) {
                let job = career.actingCoordinatorJobs.first { $0.role == role }
                Section(job == nil ? "Under contract" : "Interim appointment") {
                    if let job, let acting = front.staffs[club].first(where: { $0.id == job.interim }) {
                        Text(job.coverage(in: career))
                        NavigationLink("Review permanent appointment") {
                            StaffHireReview(person: acting, route: .confirmActing(acting.id, as: role))
                        }
                    } else {
                        Text(incumbent.name).font(.title2.bold())
                    }
                    Text(career.staffProfile(for: incumbent, at: club))
                    Text(incumbent.recordSummary).font(.caption).foregroundStyle(.secondary)
                    LabeledContent("Salary", value: money(incumbent.salary))
                    DefensiveCallHistory(records: career.recordedDefense(for: incumbent))
                    if let mentor = incumbent.mentor { Text("Previously worked under \(mentor).") }
                }
                if role == .head {
                    Section("Internal promotions") {
                        ForEach(front.staffs[club].filter { [.offense,.defense,.special].contains($0.role) }) { assistant in
                            NavigationLink(assistant.name) {
                                StaffHireReview(person: assistant, route: .promotion(assistant.id, from: club))
                            }
                        }
                    }
                    if [.retention,.freeAgency,.draft,.camp].contains(career.market?.phase ?? .season) {
                        NavigationLink("Interview other clubs’ coordinators") {
                            List {
                                ForEach(career.clubs.filter { $0.id != club }) { other in
                                    Section(other.name) {
                                        ForEach(front.staffs[other.id].filter { [.offense,.defense,.special].contains($0.role) }) { coach in
                                            NavigationLink {
                                                StaffHireReview(person: coach, route: .promotion(coach.id, from: other.id))
                                            } label: {
                                                VStack(alignment: .leading) {
                                                    Text(coach.name).font(.headline)
                                                    Text("\(coach.role.rawValue) · \(coach.recordSummary)")
                                                }
                                            }
                                        }
                                    }
                                }
                            }.navigationTitle("Coach interviews")
                        }
                    }
                }
                Section("Available candidates") {
                    if role == .head {
                        NavigationLink("Interview available coordinators") {
                            List {
                                ForEach(front.candidates.filter { $0.role != .head }) { person in
                                    let route = StaffHireRoute.available(person.id, as: .head)
                                    if let preview = career.previewStaffHire(route) {
                                        NavigationLink {
                                            StaffHireReview(person: person, route: route)
                                        } label: {
                                            VStack(alignment: .leading) {
                                                Text(person.name)
                                                Text("\(person.role.rawValue) · \(money(preview.hire.salary))/yr as head coach")
                                                    .font(.caption).foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                }
                            }.navigationTitle("Available coordinators")
                        }
                    }
                    ForEach(front.coordinatorCandidates(for: role, at: club)) { candidate in
                        NavigationLink {
                            StaffHireReview(person: candidate, route: .available(candidate.id, as: role))
                        } label: {
                            StaffFigureRow(name: candidate.name,
                                           detail: candidate.role == role ? candidate.jobProfile : "Former \(role.rawValue.lowercased()) here",
                                           salary: candidate.salary(as: role), wins: candidate.wins, games: candidate.games,
                                           ratings: candidate.ratingFigures)
                        }
                    }
                }
            }
        }.navigationTitle(role.rawValue)
    }

}

/// A coach as a row of figures (#460): name and job on the left, yearly salary and his regular-season wins
/// out of games on staff on the right. At accessibility text sizes the figures move under the name.
private struct StaffFigureRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let name, detail: String
    let salary, wins, games: Int
    /// Teaching, adaptability and evaluation, the three ratings that set a coach's salary.
    let ratings: String

    var body: some View {
        let record = games == 0 ? "No games" : "\(wins) W in \(games) G"
        let title = VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: name).font(.headline).foregroundStyle(Color.primary)
            Text(verbatim: detail).font(.subheadline).foregroundStyle(Color.secondary)
            Text(verbatim: ratings).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Color.primary)
        }
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 3) {
                    title
                    Text(verbatim: "\(money(salary))/yr · \(record)").font(.subheadline).foregroundStyle(Color.primary)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    title.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(verbatim: money(salary)).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                        Text(verbatim: record).font(.caption).foregroundStyle(Color.secondary)
                    }
                    .monospacedDigit().fixedSize()
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(name), \(detail), \(ratings)"))
        .accessibilityValue(Text(verbatim: "Salary \(money(salary)) a year, " + (games == 0 ? "no games on staff" : "\(wins) wins in \(games) games on staff")))
    }
}

private extension StaffMember {
    var ratingFigures: String { "Teach \(teaching)\u{00A0}· Adapt \(adaptation)\u{00A0}· Eval \(evaluation)" }
}

private struct StaffHireReview: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let person: StaffMember
    let route: StaffHireRoute
    private var appointed: Bool {
        guard let game = store.career, let club = game.userClub else { return false }
        if case .confirmActing = route, game.actingCoordinatorJobs.contains(where: { $0.interim == person.id }) { return false }
        return game.staffMember(route.role, club: club)?.id == person.id
    }

    var body: some View {
        List {
            if let game = store.career, let preview = game.previewStaffHire(route) {
                Section("Appointment") {
                    if case .available = route, person.role == .head, route.role != .head,
                       let club = game.userClub, let incumbent = game.staffMember(route.role, club: club) {
                        Text("Replaces \(incumbent.name)")
                    }
                    LabeledContent("Teaching", value: String(person.teaching))
                    LabeledContent("Adaptability", value: String(person.adaptation))
                    LabeledContent("Evaluation", value: String(person.evaluation))
                    LabeledContent("Salary", value: money(preview.hire.salary) + "/yr")
                    LabeledContent("Payroll change", value: preview.change == 0 ? "None" : (preview.change > 0 ? "+" : "−") + money(abs(preview.change)))
                    LabeledContent("Budget room after", value: money(preview.budget - preview.payroll))
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("staff-hire-room-after")
                    ForEach(Array(preview.summary.dropFirst(2)), id: \.self) { Text($0) }
                    Button("Appoint \(person.name)") {
                        store.edit { try $0.fillStaffJob(route) }
                    }.disabled(!preview.canHire)
                }
                Section(person.role == .head && route.role != .head ? "Most recent job" : "Current job") {
                    if let job = game.actingCoordinatorJobs.first(where: { $0.interim == person.id }) {
                        Text(job.coverage(in: game))
                    } else {
                        Text(person.role.rawValue)
                        Text(person.jobProfile)
                    }
                    Text(person.recordSummary)
                    DefensiveCallHistory(records: game.recordedDefense(for: person))
                }
            } else {
                Text("This appointment is unavailable.")
            }
        }
        .navigationTitle(person.name).navigationBarTitleDisplayMode(.inline)
        .onChange(of: appointed) { _, installed in if installed { dismiss() } }
    }
}

private struct DefensiveCallHistory: View {
    let records: [String]

    var body: some View {
        if !records.isEmpty {
            DisclosureGroup("Defensive calls") {
                ForEach(records, id: \.self) { Text($0) }
            }
        }
    }
}

struct DraftTradePartnersRoom: View {
    @EnvironmentObject var store: FrontOffice
    let pick: PickRight

    var body: some View {
        List {
            if let game = store.career, let board = game.draft, board.onClock == pick {
                Section("Offering \(game.pickLabel(pick))") {
                    ForEach(board.tradePartners(for: pick.owner, among: game.clubs)) { partner in
                        NavigationLink {
                            TradeDesk(club: pick.owner, partner: partner.id, offering: pick)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(partner.club.name)
                                Text(partner.nextPickLabel).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }.accessibilityIdentifier("draft-partner-\(partner.id)")
                    }
                }
            }
        }.navigationTitle("Trade this pick").navigationBarTitleDisplayMode(.inline)
    }
}

private struct DraftTradePinsRoom: View {
    let pins: [Prospect]
    let club: GameClub
    let career: Career

    var body: some View {
        List(pins) { prospect in
            let role = prospect.evaluationRole(in: club.plan)
            let brief = prospect.scoutingBrief(for: role, observer: club.id)
            let estimate = career.prospectEstimate(for: prospect, observer: club.id, role: role)
            NavigationLink {
                ProspectRatings(prospect: prospect, observer: club.id)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    MarketLineText(line: career.marketLine(for: prospect, observer: club.id))
                    Text(brief.takeaway)
                    Text("\(role.name) · \(estimate.confidence) · \(estimate.low)–\(estimate.high)")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }.accessibilityHint("Opens individual ratings")
        }.navigationTitle("Pinned prospects").navigationBarTitleDisplayMode(.inline)
    }
}

struct TradeDesk: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    private let draftPartner: Int?
    @State private var partner: Int
    @State private var sending: TradeAssets
    @State private var asking = TradeAssets()

    init(club: Int, partner: Int? = nil, offering pick: PickRight? = nil) {
        self.club = club
        draftPartner = partner
        _partner = State(initialValue: partner ?? -1)
        _sending = State(initialValue: TradeAssets(picks: pick.map { [$0.id] } ?? []))
    }

    var body: some View {
        List {
            if let game = store.career {
                if !game.tradeWindowOpen { Text("The trade window is closed.") }
                else {
                    if !game.recentTradeArrivals.isEmpty {
                        Section("Acquired in last trade") {
                            ForEach(game.recentTradeArrivals) { player in
                                if let depth = game.tradeDepth(for: player.id) {
                                    LabeledContent(game.nameWithOverall(player, observer: club), value: depth.current)
                                    if let placement = depth.placement {
                                        Button(placement.action) {
                                            store.edit(feedback: .depthChart) { try $0.placeTradeArrival(player.id, placementKey: placement.key) }
                                        }.disabled(store.busy)
                                    }
                                }
                            }
                        }
                    }
                    let inbox = game.availableTradeCalls
                    if draftPartner == nil {
                        Section("Incoming calls") {
                            if inbox.isEmpty {
                                Text("No clubs have sent a trade offer.").foregroundStyle(.secondary)
                            }
                            ForEach(inbox) { trade in
                                VStack(alignment: .leading) {
                                    Text(game.clubs[trade.buyer].name).font(.headline)
                                    if let reason = trade.reason { Text(reason) }
                                    let values = game.tradeValues(trade, for: trade.buyer)
                                    TradeLedger(game: game, club: club, partner: trade.buyer, sending: trade.wanted,
                                                receiving: trade.offered, values: values,
                                                slots: game.tradeArrivalSlots(trade, for: club), sendingIsOffered: false)
                                    TradeImpactDetail(lines: game.tradeImpact(trade, for: club))
                                    Button("Accept offer") { store.edit { try $0.submitTrade(trade) } }
                                        .buttonStyle(.borderless)
                                    Button("Decline offer") { store.edit { $0.tradeInbox?.removeAll { $0.id == trade.id } } }
                                        .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                    if draftPartner == nil {
                        Section("Trade partner") {
                            Picker("Club", selection: $partner) {
                                Text("Select a club").tag(-1)
                                ForEach(game.clubs.filter { $0.id != club }) { Text($0.name).tag($0.id) }
                            }
                        }
                    }
                    if game.clubs.indices.contains(partner) {
                        let offer = TradeProposal(id: 0, buyer: club, seller: partner, offered: sending,
                                                  wanted: asking, year: game.year, week: game.week)
                        let values = game.tradeValues(offer, for: partner)
                        Section("Build a proposal") {
                            if draftPartner != nil, let pins = game.draft?.availableTradePins(for: club), !pins.isEmpty {
                                NavigationLink("Pinned prospects (\(pins.count))") {
                                    DraftTradePinsRoom(pins: pins, club: game.clubs[club], career: game)
                                }.accessibilityIdentifier("trade-pinned-prospects")
                            }
                            NavigationLink {
                                AssetPicker(owner: club, buyer: club, seller: partner, offered: $sending, wanted: $asking)
                            } label: { LabeledContent("Send", value: assetCount(sending)) }
                            .accessibilityIdentifier("trade-sending")
                            .accessibilityLabel("Send")
                            .accessibilityValue(assetNames(sending, owner: club, in: game, values: values))
                            NavigationLink {
                                AssetPicker(owner: partner, buyer: club, seller: partner, offered: $sending, wanted: $asking)
                            } label: {
                                LabeledContent("Receive", value: assetCount(asking))
                            }
                            .accessibilityIdentifier("trade-receiving")
                            .accessibilityLabel("Receive")
                            .accessibilityValue(assetNames(asking, owner: partner, in: game,
                                slots: game.tradeArrivalSlots(offer, for: club), values: values))
                        }
                        if let values, !sending.empty || !asking.empty {
                            let rows = game.tradePrice(offer)?.rows
                                ?? [(label: "Your offer", value: values.offered), (label: "Their assets", value: values.wanted)]
                            Section {
                                ForEach(rows, id: \.label) { row in
                                    LabeledContent(row.label, value: row.value.formatted())
                                        .fontWeight(["Still needed", "Above asking price"].contains(row.label) ? .semibold : nil)
                                        .accessibilityElement(children: .combine)
                                        .accessibilityIdentifier("trade-price-\(row.label)")
                                }
                            } header: {
                                Text("Value to \(game.clubs[partner].name)")
                            } footer: {
                                Text("Both sides use this club’s opinions. Another club can value the same players differently.")
                            }
                        }
                        if !sending.empty || !asking.empty {
                            Section("Proposal") {
                                TradeLedger(game: game, club: club, partner: partner, sending: sending, receiving: asking,
                                            values: values, slots: game.tradeArrivalSlots(offer, for: club))
                            }
                        }
                        if !sending.empty && !asking.empty {
                            if let assessment = try? game.assess(offer) {
                                Section("Front office response") {
                                    Text(assessment.reason)
                                    TradeImpactDetail(lines: game.tradeImpact(offer, for: club))
                                    if assessment.acceptable {
                                        Button("Complete trade") {
                                            store.edit { try $0.submitTrade(offer) }
                                            sending = TradeAssets()
                                            asking = TradeAssets()
                                        }
                                    } else if let counter = game.counteroffer(to: offer) {
                                        Button("Review counteroffer") { sending = counter.offered }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }.navigationTitle(draftPartner.flatMap { store.career?.clubs[$0].name } ?? "Trade desk")
            .onChange(of: partner) { _, _ in sending = TradeAssets(); asking = TradeAssets() }
    }

    private func assetCount(_ assets: TradeAssets) -> String {
        let count = assets.players.count + assets.picks.count
        return count == 0 ? "Select assets" : "\(count) \(count == 1 ? "asset" : "assets")"
    }

    private func assetNames(_ assets: TradeAssets, owner: Int, in game: Career, slots: [Int: String] = [:],
                            values: TradeValues?) -> String {
        func valued(_ name: String, _ value: Int?) -> String { name + (value.map { " · Value " + $0.formatted() } ?? "") }
        let names = game.clubs[owner].players.filter { assets.players.contains($0.id) }.map { player in
            valued(game.nameWithOverall(player, observer: club) + (slots[player.id].map { " (enters at \($0))" } ?? ""), values?.players[player.id])
        }
        let picks = game.availablePicks(owner).filter { assets.picks.contains($0.id) }.map {
            valued(game.tradeOfferPickLabel($0), values?.picks[$0.id])
        }
        return (names + picks).isEmpty ? "Select assets" : (names + picks).joined(separator: ", ")
    }
}

/// Both sides of a trade as figures (#457): one row per asset with the partner's value, a total per side, each
/// player's contract, and the GM's cap room before and after. Values are the partner's opinion of both sides.
private struct TradeLedger: View {
    let game: Career
    let club, partner: Int
    let sending, receiving: TradeAssets
    let values: TradeValues?
    var slots: [Int: String] = [:]
    /// True when the GM's club is the proposal's buyer, so what he sends is the partner's "offered" side.
    var sendingIsOffered = true

    private func players(_ assets: TradeAssets, owner: Int) -> [Athlete] {
        game.clubs[owner].players.filter { assets.players.contains($0.id) }
    }

    private func figure(_ value: Int?) -> String { value.map { $0.formatted() } ?? "–" }

    private func rows(_ assets: TradeAssets, owner: Int) -> [[String]] {
        let names = players(assets, owner: owner).map { player in
            [game.nameWithOverall(player, observer: club) + (slots[player.id].map { " (enters at \($0))" } ?? ""),
             figure(values?.players[player.id])]
        }
        let picks = game.availablePicks(owner).filter { assets.picks.contains($0.id) }.map {
            [game.tradeOfferPickLabel($0), figure(values?.picks[$0.id])]
        }
        return names + picks
    }

    @ViewBuilder private func side(_ title: String, _ assets: TradeAssets, owner: Int, total: Int?) -> some View {
        let items = rows(assets, owner: owner)
        if items.isEmpty {
            LabeledContent(title, value: "Nothing selected")
        } else {
            FigureTable(columns: [title, "Value"], rows: items + (items.count > 1 ? [["Total", figure(total)]] : []))
        }
    }

    private func roomAfter(_ market: LeagueMarket, outgoing: [Athlete], incoming: [Athlete]) -> Int {
        var projected = game.clubs[club]
        let leaving = Set(outgoing.map(\.id))
        projected.players.removeAll { leaving.contains($0.id) }
        projected.players.append(contentsOf: incoming)
        return market.capRoom(for: projected)
    }

    private func contractRows(_ market: LeagueMarket, _ players: [Athlete], way: String) -> [[String]] {
        players.compactMap { player -> [String]? in
            guard let deal = market.contracts[player.id] else { return nil }
            let years = deal.years + (market.extensions[player.id]?.years ?? 0)
            let guaranteed = deal.guaranteed + (market.extensions[player.id]?.guaranteed ?? 0)
            return ["\(way) · \(player.name)", money(deal.current), String(years), money(guaranteed)]
        }
    }

    var body: some View {
        let outgoing = players(sending, owner: club), incoming = players(receiving, owner: partner)
        side("You send", sending, owner: club, total: values.map { sendingIsOffered ? $0.offered : $0.wanted })
        side("You receive", receiving, owner: partner, total: values.map { sendingIsOffered ? $0.wanted : $0.offered })
        if let market = game.market, !outgoing.isEmpty || !incoming.isEmpty {
            let contracts = contractRows(market, outgoing, way: "Out") + contractRows(market, incoming, way: "In")
            if !contracts.isEmpty {
                FigureTable(columns: ["Contract", "Cap hit", "Yrs", "Guar."], rows: contracts)
            }
            LabeledContent("Cap room now", value: money(market.capRoom(for: game.clubs[club])))
            LabeledContent("Cap room after", value: money(roomAfter(market, outgoing: outgoing, incoming: incoming)))
                .fontWeight(.semibold)
                .accessibilityIdentifier("trade-room-after")
        }
    }
}

/// The engine's roster and cap notes for a trade, kept one tap away under the figures.
private struct TradeImpactDetail: View {
    let lines: [String]

    var body: some View {
        if !lines.isEmpty {
            DisclosureGroup("Roster and cap detail") {
                ForEach(lines, id: \.self) { Text($0).font(.subheadline) }
            }
        }
    }
}

private struct AssetPicker: View {
    @EnvironmentObject var store: FrontOffice
    let owner, buyer, seller: Int
    @Binding var offered: TradeAssets
    @Binding var wanted: TradeAssets
    @State private var choosingPlayers = false

    private var assets: TradeAssets {
        get { owner == buyer ? offered : wanted }
        nonmutating set { if owner == buyer { offered = newValue } else { wanted = newValue } }
    }

    private func assetValue(_ value: Int?, selected: Bool) -> String {
        [value.map { $0.formatted() }, selected ? "Selected" : nil].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        List {
            if let game = store.career {
                let trade = TradeProposal(id: 0, buyer: buyer, seller: seller, offered: offered, wanted: wanted,
                                          year: game.year, week: game.week)
                Section {
                    Picker("Asset type", selection: $choosingPlayers) {
                        Text("Picks").tag(false)
                        Text("Players").tag(true)
                    }.pickerStyle(.segmented)
                } footer: { Text("Values are what \(game.clubs[seller].name) thinks each asset is worth.") }
                if !choosingPlayers {
                    ForEach(game.availablePicks(owner)) { p in
                        Button {
                            if assets.picks.contains(p.id) { assets.picks.removeAll { $0 == p.id } }
                            else { assets.picks.append(p.id) }
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                LabeledContent(game.pickLabel(p) + " · " + game.clubs[p.original].name,
                                               value: assetValue(game.tradeValue(ofPick: p, in: trade), selected: assets.picks.contains(p.id)))
                                if let quote = game.knownDraftSlot(p) { Text(quote.terms).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                } else {
                    ForEach(game.clubs[owner].players.filter { (game.market?.contracts[$0.id]?.years ?? 0) > 0 }) { player in
                        let agreement = game.market?.extensions[player.id]?.tradeExtensionLabel
                        let value = game.tradeValue(ofPlayer: player.id, from: owner, for: seller)
                        Button {
                            if assets.players.contains(player.id) { assets.players.removeAll { $0 == player.id } }
                            else { assets.players.append(player.id) }
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                LabeledContent(game.marketLine(for: player, observer: buyer).text,
                                               value: assetValue(value, selected: assets.players.contains(player.id)))
                                if let deal = game.market?.contracts[player.id] {
                                    Text("Age \(player.age) · \(money(deal.current)) cap hit · \(deal.years) yr")
                                        .font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
                                }
                                if let agreement { Text(agreement).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                        .accessibilityIdentifier("trade-player-\(player.id)")
                        .accessibilityLabel([game.marketLine(for: player, observer: buyer).text, agreement].compactMap { $0 }.joined(separator: ", "))
                        .accessibilityValue(value.map { "Value \($0.formatted())" } ?? "")
                        .accessibilityAddTraits(assets.players.contains(player.id) ? .isSelected : [])
                    }
                }
            }
        }.navigationTitle("Trade assets")
    }
}

private struct HistoryHonorsRead: Equatable {
    let career: UUID
    let year, week, seasons, ballots: Int
    let phase: LeaguePhase?
    let season: Int?

    init(_ game: Career, season: Int? = nil) {
        career = game.id
        year = game.year
        week = game.week
        seasons = game.history.count
        ballots = game.honorRolls?.count ?? 0
        phase = game.market?.phase
        self.season = season
    }
}

struct LeagueHistoryRoom: View {
    @EnvironmentObject var store: FrontOffice
    @State private var honors: (request: HistoryHonorsRead, seasons: [Int])?

    var body: some View {
        let request = store.career.map { HistoryHonorsRead($0) }
        let honorYears = honors.flatMap { $0.request == request ? $0.seasons : nil } ?? []
        List {
            if let game = store.career {
                Section("Championships") {
                    if let latest = game.history.last {
                        SeasonHistoryLink(game: game, season: latest)
                        if game.history.count > 1 {
                            NavigationLink("All seasons") { ChampionshipIndex(game: game) }
                        }
                    } else {
                        Text("The first championship is still ahead.")
                    }
                }
                NavigationLink("Season stats") { SeasonStatsRoom(game: game) }
                NavigationLink("League leaders") { LeagueLeaders(game: game) }
                HonorsHistoryLinks(game: game, seasons: honorYears)
                if let honors = game.honors, !honors.isEmpty {
                    NavigationLink("Award winners") {
                        List(honors.reversed()) { award in
                            Section(String(award.year)) {
                                SeasonAwardRows(game: game, award: award)
                            }
                        }
                        .navigationTitle("Award winners")
                    }
                }
                if game.staffOffice?.jobs.isEmpty == false {
                    NavigationLink("GM career") {
                        let history = game.gmHistory
                        List {
                            ForEach(history.tenures) { tenure in
                                NavigationLink {
                                    List(tenure.events, id: \.self) { Text($0) }
                                        .navigationTitle(game.clubs[tenure.club].name)
                                } label: {
                                    VStack(alignment: .leading) {
                                        Text(game.clubs[tenure.club].name).font(.headline)
                                        Text("\(tenure.years) · Regular season \(tenure.regularSeason)").font(.subheadline)
                                        if let titles = tenure.championships { Text(titles).font(.caption) }
                                    }
                                }
                            }
                            ForEach(Array(history.otherEvents.enumerated()), id: \.offset) { _, event in Text(event) }
                        }.navigationTitle("GM career")
                    }
                }
                if let seasons = game.market?.transactionYears, !seasons.isEmpty {
                    NavigationLink("Transaction history") {
                        List(seasons.sorted(by: >), id: \.self) { year in
                            NavigationLink(String(year)) { TransactionHistoryRoom(game: game, year: year) }
                        }.navigationTitle("Transactions")
                    }
                }
                if let changes = game.staffOffice?.appointments, !changes.isEmpty {
                    NavigationLink("Coaching history") {
                        List(Array(changes.reversed().enumerated()), id: \.offset) { _, move in
                            VStack(alignment: .leading) {
                                Text("\(move.name) · \(move.jobTitle)").font(.headline)
                                Text("\(String(move.year)) · \(game.clubs[move.club].name)")
                                if let source = move.previousClub, source != move.club {
                                    Text("Joined from \(game.clubs[source].name)").font(.caption)
                                }
                                if let mentor = move.mentor { Text("Previously on \(mentor)’s staff").font(.caption) }
                            }
                        }.navigationTitle("Coaching history")
                    }
                }
                if game.filmArchive?.isEmpty == false {
                    NavigationLink("Archived game film") { FilmIndex(game: game) }
                }
                if game.retirees?.isEmpty == false {
                    NavigationLink("Retired players") { RetirementDirectoryRoom(game: game) }
                }
            }
        }
        .task(id: request) {
            guard let request, let game = store.career, honors?.request != request,
                  let seasons = await LeagueHistoryReader.shared.honorYears(in: game), !Task.isCancelled else { return }
            honors = (request, seasons)
        }
        .navigationTitle("League history")
    }
}

private struct TransactionHistoryRow: Identifiable {
    let id: Int
    let period: String
    let summary: String
}

extension LeagueHistoryReader {
    fileprivate func transactions(in game: Career, year: Int) -> [TransactionHistoryRow]? {
        guard !Task.isCancelled else { return nil }
        let entries = Array((game.market?.transactions(in: year) ?? []).reversed())
        let summaries = game.wireLines(entries)
        return zip(entries, summaries).enumerated().map { offset, pair in
            let (entry, summary) = pair
            let period = entry.phase == .season ? "Week \(entry.week)" : entry.phase.rawValue
            return TransactionHistoryRow(id: offset, period: period, summary: summary)
        }
    }
}

private struct TransactionHistoryRoom: View {
    let game: Career
    let year: Int
    @State private var loaded: (year: Int, rows: [TransactionHistoryRow])?

    var body: some View {
        let rows = loaded.flatMap { $0.year == year ? $0.rows : nil }
        List(rows ?? []) { row in
            VStack(alignment: .leading) {
                Text(row.period).font(.caption)
                Text(row.summary)
            }
        }
        .overlay {
            if rows == nil { ProgressView("Loading transactions…") }
        }
        .task(id: year) {
            guard loaded?.year != year,
                  let rows = await LeagueHistoryReader.shared.transactions(in: game, year: year),
                  !Task.isCancelled else { return }
            loaded = (year, rows)
        }
        .navigationTitle("\(String(year)) transactions").navigationBarTitleDisplayMode(.inline)
    }
}

private struct RetirementDirectoryRow: Identifiable {
    let player: RetiredPlayer
    let position, club, year: String

    var id: Int { player.id }

    func matches(_ term: String) -> Bool {
        player.athlete.name.localizedStandardContains(term)
            || position.localizedStandardContains(term)
            || club.localizedStandardContains(term)
            || year.localizedStandardContains(term)
    }
}

private struct RetirementDirectorySearch: Equatable {
    let terms: [String]
    let club: Int?

    var isUnfiltered: Bool { terms.isEmpty && club == nil }
}

extension LeagueHistoryReader {
    fileprivate func retirementRows(in game: Career) -> [RetirementDirectoryRow]? {
        guard !Task.isCancelled else { return nil }
        return game.retirementDirectory.map { player in
            RetirementDirectoryRow(player: player, position: player.athlete.position.rawValue,
                                   club: game.retirementClub(player), year: String(player.year))
        }
    }

    fileprivate func retiredPlayers(matching search: RetirementDirectorySearch,
                                    in directory: [RetirementDirectoryRow]) -> [RetirementDirectoryRow]? {
        var matches: [RetirementDirectoryRow] = []
        for row in directory {
            guard !Task.isCancelled else { return nil }
            if let club = search.club, row.player.clubID != club { continue }
            if search.terms.allSatisfy(row.matches) { matches.append(row) }
        }
        return matches
    }
}

private struct RetirementDirectoryRoom: View {
    let game: Career
    @State private var query = ""
    @State private var ownClub = false
    @State private var directory: [RetirementDirectoryRow]?
    @State private var loadedMatches: (search: RetirementDirectorySearch, rows: [RetirementDirectoryRow])?

    var body: some View {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let search = RetirementDirectorySearch(terms: terms, club: ownClub ? game.userClub : nil)
        let request = directory != nil && !search.isUnfiltered ? search : nil
        let rows = search.isUnfiltered ? directory : loadedMatches.flatMap { $0.search == search ? $0.rows : nil }
        List {
            if game.userClub != nil { Toggle("My club only", isOn: $ownClub) }
            if let rows, rows.isEmpty { ContentUnavailableView.search(text: query) }
            ForEach(rows ?? []) { row in
                NavigationLink {
                    AthleteCard(athlete: row.player.athlete, line: nil)
                } label: {
                    VStack(alignment: .leading) {
                        Text(row.player.athlete.name).font(.headline)
                        Text("\(row.position) · \(row.club) · \(row.year)").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("retired-player-\(row.id)")
            }
        }
        .overlay {
            if rows == nil {
                ProgressView(directory == nil ? "Loading retired players…" : "Searching retired players…")
            }
        }
        .task {
            guard directory == nil, let rows = await LeagueHistoryReader.shared.retirementRows(in: game),
                  !Task.isCancelled else { return }
            directory = rows
        }
        .task(id: request) {
            guard let request, let directory, loadedMatches?.search != request,
                  let rows = await LeagueHistoryReader.shared.retiredPlayers(matching: request, in: directory),
                  !Task.isCancelled else { return }
            loadedMatches = (request, rows)
        }
        .navigationTitle("Retired players")
        .searchable(text: $query, prompt: "Player, position, last club or year")
    }
}

private struct ChampionshipIndex: View {
    let game: Career
    @State private var query = ""

    var body: some View {
        let seasons = game.history.reversed().filter { season in
            query.isEmpty || String(season.year).contains(query)
                || game.clubs[season.champion].name.localizedCaseInsensitiveContains(query)
                || game.clubs[season.runnerUp].name.localizedCaseInsensitiveContains(query)
        }
        List {
            if seasons.isEmpty { ContentUnavailableView.search(text: query) }
            ForEach(seasons) { season in SeasonHistoryLink(game: game, season: season) }
        }
        .navigationTitle("All seasons")
        .searchable(text: $query, prompt: "Year or finalist")
    }
}

private struct SeasonHistoryLink: View {
    let game: Career
    let season: SeasonFinish
    @State private var honors: (request: HistoryHonorsRead, available: Bool)?

    var body: some View {
        let request = HistoryHonorsRead(game, season: season.year)
        NavigationLink {
            List {
                NavigationLink("Season stats") { SeasonStatsRoom(game: game, startingYear: season.year) }
                NavigationLink("League leaders") { LeagueLeaders(game: game, startingYear: season.year) }
                let playoffs = game.recordedPlayoffGames(in: season.year)
                if !playoffs.isEmpty {
                    NavigationLink("Playoff results") {
                        HistoricalPlayoffsRoom(game: game, year: season.year, results: playoffs)
                    }
                }
                if let final = game.filmArchive?.last(where: { $0.year == season.year && $0.week == 22 }) {
                    NavigationLink("Championship film") { ArchivedGameRoom(game: game, entry: final) }
                }
                if let award = game.honors?.first(where: { $0.year == season.year }) {
                    Section("Awards") { SeasonAwardRows(game: game, award: award) }
                }
                if let honors, honors.request == request, honors.available {
                    NavigationLink("All-Pro and Pro Bowl") { SeasonHonorsRoom(game: game, year: season.year) }
                }
                ForEach(0..<8) { division in
                    let conference = division < 4 ? "Continental" : "Federation"
                    let region = ["North","East","South","West"][division % 4]
                    Section(conference + " · " + region) {
                        ForEach(Standings.ranked(season.standings.filter { $0.id / 4 == division }, table: season.standings)) { row in
                            LabeledContent(game.clubs[row.id].name, value: row.label)
                        }
                    }
                }
            }
            .task(id: request) {
                guard honors?.request != request else { return }
                guard let available = await LeagueHistoryReader.shared.hasHonors(in: game, year: season.year),
                      !Task.isCancelled else { return }
                honors = (request, available)
            }
            .navigationTitle("\(String(season.year)) season")
        } label: {
            VStack(alignment: .leading) {
                Text("\(String(season.year)) · \(game.clubs[season.champion].name)").font(.headline)
                Text("Runner-up · \(game.clubs[season.runnerUp].name)").foregroundStyle(.secondary)
            }
        }.accessibilityIdentifier("season-history-\(season.year)")
    }
}

private struct SeasonAwardRows: View {
    let game: Career
    let award: LeagueHonors
    var body: some View {
        ForEach(award.recipients, id: \.award) { win in
            let label = win.award == "Most valuable player" ? "MVP" : win.award
            if win.player >= 0 {
                NavigationLink {
                    AwardSeasonFile(game: game, year: award.year, title: win.award, playerID: win.player, name: win.name)
                } label: {
                    LabeledContent(label, value: win.name)
                }.accessibilityIdentifier("season-award-\(win.award)-\(award.year)")
            } else {
                LabeledContent(label, value: win.name)
            }
        }
    }
}

private struct HistoricalPlayoffsRoom: View {
    let game: Career
    let year: Int
    let results: [RecordedPlayoffGame]
    @State private var query = ""

    var body: some View {
        let visible = results.filter { item in
            let match = item.result
            let label = "\(Career.weekName(match.week)) \(game.clubs[match.away].name) \(game.clubs[match.home].name)"
            return query.isEmpty || label.localizedCaseInsensitiveContains(query)
        }
        List {
            if results.count < 13 { Text("\(results.count) of 13 playoff results on file").foregroundStyle(.secondary) }
            if visible.isEmpty { ContentUnavailableView.search(text: query) }
            ForEach(visible) { item in
                let result = item.result
                let label = VStack(alignment: .leading) {
                    Text(Career.weekName(result.week)).font(.caption).foregroundStyle(.secondary)
                    Text("\(game.clubs[result.away].name) \(result.awayPoints) at \(game.clubs[result.home].name) \(result.homePoints)")
                }
                switch item {
                case .film(let entry):
                    NavigationLink { ArchivedGameRoom(game: game, entry: entry) } label: { label }
                case .box(let entry):
                    NavigationLink {
                        ArchivedBoxDestination(game: game, entry: entry, saved: entry.book)
                    } label: { label }
                }
            }
        }.navigationTitle("\(String(year)) playoff results")
        .searchable(text: $query, prompt: "Club or playoff round")
    }
}

private struct AwardSeasonRead: Equatable {
    let history: HistoryHonorsRead
    let player: Int
}

private struct AwardSeasonDetails {
    let athlete: Athlete?
    let season: PlayerSeason?
}

extension LeagueHistoryReader {
    fileprivate func awardSeason(in game: Career, player: Int, year: Int) -> AwardSeasonDetails? {
        guard !Task.isCancelled else { return nil }
        let athlete = game.currentPersonnel()[player]?.player ?? game.retirees?.first { $0.id == player }?.athlete
        let season = game.priorSeasons(player).first { $0.year == year }
        return AwardSeasonDetails(athlete: athlete, season: season)
    }
}

private struct AwardSeasonFile: View {
    let game: Career
    let year: Int
    let title: String
    let playerID: Int
    let name: String
    @State private var loaded: (request: AwardSeasonRead, details: AwardSeasonDetails)?

    var body: some View {
        let request = AwardSeasonRead(history: HistoryHonorsRead(game, season: year), player: playerID)
        let details = loaded.flatMap { $0.request == request ? $0.details : nil }
        let player = details?.athlete
        List {
            Section(title) {
                if let season = details?.season {
                    let lines = game.seasonStatLines(season, at: player?.position)
                    Text(lines[0]).font(.headline)
                    Text(lines[1]).accessibilityIdentifier("award-season-stats")
                    StatLineTables(line: season.line, position: season.position ?? player?.position, rowName: String(year))
                    ForEach(Array(lines.dropFirst(2)), id: \.self) { Text($0).font(.subheadline) }
                    let facts = season.line.supportingFacts(at: season.position ?? player?.position)
                    if !facts.isEmpty {
                        DisclosureGroup("More statistics") {
                            ForEach(facts, id: \.self) { Text($0) }
                        }
                    }
                } else if details != nil {
                    Text("\(String(year)) · Season statistics unavailable").foregroundStyle(.secondary)
                } else {
                    ProgressView("Loading season statistics…")
                }
            }
            if let player {
                NavigationLink("Career player card") { AthleteCard(athlete: player, line: nil) }
            }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let details = await LeagueHistoryReader.shared.awardSeason(in: game, player: playerID, year: year),
                  !Task.isCancelled else { return }
            loaded = (request, details)
        }
        .navigationTitle(name)
    }
}
