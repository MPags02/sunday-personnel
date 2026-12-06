import SwiftUI

// The trade screens (#465): a desk that opens on the GM's own figures, three finders that ask the league
// before a proposal is built (#464), and one proposal screen with the partner's price, both clubs' books and
// the assets on each side. Rival players show by the GM staff's read; trade values are the partner's opinion.

private func points(_ value: Int?) -> String { value.map { $0.formatted() } ?? "–" }

extension Career {
    /// Changes whenever a roster, a pick's owner or the calendar changes, so finder answers are asked again.
    var tradeBoardKey: Int {
        var hasher = Hasher()
        hasher.combine(year)
        hasher.combine(week)
        hasher.combine(market?.phase.rawValue)
        hasher.combine(draft?.cursor)
        for club in clubs { hasher.combine(club.players.map(\.id)) }
        hasher.combine((pickRights ?? []).map(\.owner))
        return hasher.finalize()
    }

    /// The assets of one side by name, for a row that only has room for a line.
    func tradeAssetNames(_ assets: TradeAssets, owner: Int, observer: Int) -> [String] {
        clubs[owner].players.filter { assets.players.contains($0.id) }.map { nameWithOverall($0, observer: observer) }
            + availablePicks(owner).filter { assets.picks.contains($0.id) }.map { tradeOfferPickLabel($0) }
    }
}

/// The trade desk. From the draft board it opens straight on a proposal with the chosen club.
struct TradeDesk: View {
    let club: Int
    private let partner: Int?
    private let pick: PickRight?

    init(club: Int, partner: Int? = nil, offering pick: PickRight? = nil) {
        self.club = club
        self.partner = partner
        self.pick = pick
    }

    var body: some View {
        if let partner {
            TradeProposalRoom(club: club, partner: partner, sending: TradeAssets(picks: pick.map { [$0.id] } ?? []),
                              draftDay: true)
        } else {
            TradeHub(club: club)
        }
    }
}

private struct TradeHub: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int

    var body: some View {
        List {
            if let game = store.career {
                if !game.tradeWindowOpen {
                    Text("The trade window is closed.")
                } else {
                    let inbox = game.availableTradeCalls
                    Section {
                        TradeDeskFigures(game: game, club: club, offers: inbox.count)
                    }
                    TradeArrivals(game: game, club: club)
                    Section {
                        FinderLink(title: "Shop a player or pick", detail: "Every club's best offer for one of yours",
                                   symbol: "megaphone") { ShopRoom(club: club) }
                            .accessibilityIdentifier("trade-shop")
                        FinderLink(title: "Find a player", detail: "Rival players by position, with each club's price",
                                   symbol: "magnifyingglass") { TargetRoom(club: club) }
                            .accessibilityIdentifier("trade-find")
                        FinderLink(title: "Browse clubs", detail: "Records, cap room, rosters and picks",
                                   symbol: "building.2") { PartnerRoom(club: club) }
                            .accessibilityIdentifier("trade-clubs")
                    } header: {
                        Text("Find a trade")
                    }
                    if inbox.isEmpty {
                        Section("Incoming offers") {
                            Text("No clubs have sent a trade offer.").foregroundStyle(Color.secondary)
                        }
                    }
                    ForEach(inbox) { trade in
                        IncomingOffer(game: game, club: club, trade: trade)
                    }
                }
            }
        }
        .navigationTitle("Trade desk")
    }
}

/// The GM's own position before any trade: cap room, roster count against the limit, picks in hand, offers waiting.
private struct TradeDeskFigures: View {
    let game: Career
    let club: Int
    let offers: Int

    var body: some View {
        let room = game.market?.capRoom(for: game.clubs[club]) ?? 0
        FigureTable(columns: ["Your club", "Cap room", "Roster", "Picks", "Offers"],
                    rows: [[game.clubs[club].name, money(room),
                            "\(game.clubs[club].players.count)/\(game.tradeRosterLimit)",
                            String(game.availablePicks(club).count), String(offers)]])
            .accessibilityIdentifier("trade-desk-figures")
    }
}

private struct FinderLink<Destination: View>: View {
    let title, detail, symbol: String
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink(destination: destination) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(Color.primary)
                    Text(detail).font(.subheadline).foregroundStyle(Color.secondary)
                }
            } icon: {
                Image(systemName: symbol)
            }
        }
    }
}

/// Players who arrived in the last trade, with the staff's suggested depth chart place.
private struct TradeArrivals: View {
    @EnvironmentObject var store: FrontOffice
    let game: Career
    let club: Int

    var body: some View {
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
    }
}

/// One club's call: both sides as figures, both clubs' books, and the three answers.
private struct IncomingOffer: View {
    @EnvironmentObject var store: FrontOffice
    let game: Career
    let club: Int
    let trade: TradeProposal

    var body: some View {
        Section {
            if let reason = trade.reason { Text(reason).font(.subheadline) }
            TradeLedger(game: game, club: club, partner: trade.buyer, sending: trade.wanted, receiving: trade.offered,
                        values: game.tradeValues(trade, for: trade.buyer),
                        slots: game.tradeArrivalSlots(trade, for: club), sendingIsOffered: false)
            TradeBooksTable(game: game, books: game.tradeBooks(trade))
            TradeImpactDetail(lines: game.tradeImpact(trade, for: club))
            Button("Accept offer") { store.edit { try $0.submitTrade(trade) } }
                .disabled(store.busy)
            NavigationLink("Rework this offer") {
                TradeProposalRoom(club: club, partner: trade.buyer, sending: trade.wanted, receiving: trade.offered)
            }
            Button("Decline offer", role: .destructive) { store.edit { $0.tradeInbox?.removeAll { $0.id == trade.id } } }
                .disabled(store.busy)
        } header: {
            Text("Offer from \(game.clubs[trade.buyer].name)")
        } footer: {
            Text("Values are \(game.clubs[trade.buyer].name)’s opinion of both sides.")
        }
    }
}

// MARK: - Shop a player or pick

/// The GM's own players and picks. Choosing one asks every club for its best offer.
struct ShopRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var showingPicks = false
    @State private var position: Position?

    var body: some View {
        List {
            if let game = store.career {
                Section {
                    Picker("Asset type", selection: $showingPicks) {
                        Text("Players").tag(false)
                        Text("Picks").tag(true)
                    }.pickerStyle(.segmented)
                    if !showingPicks {
                        Picker("Position", selection: $position) {
                            Text("All positions").tag(Optional<Position>.none)
                            ForEach(Position.allCases) { Text($0.rawValue).tag(Optional($0)) }
                        }
                    }
                } footer: {
                    Text("Choose one to see what every club would give for it.")
                }
                if showingPicks {
                    Section {
                        ForEach(game.availablePicks(club)) { pick in
                            NavigationLink {
                                ShopOffersRoom(club: club, assets: TradeAssets(picks: [pick.id]))
                            } label: {
                                LabeledContent(game.tradeOfferPickLabel(pick),
                                               value: game.pickEquivalent(Int(game.expectedPickValue(pick))))
                            }
                        }
                    }
                } else {
                    Section {
                        ForEach(TradeRosterLine.lines(game, owner: club, observer: club, position: position)) { line in
                            NavigationLink {
                                ShopOffersRoom(club: club, assets: TradeAssets(players: [line.id]))
                            } label: {
                                TradeRosterRow(line: line, value: nil)
                            }
                            .accessibilityIdentifier("shop-player-\(line.id)")
                        }
                    } header: {
                        TradeRosterHeader(valueTitle: nil).padding(.trailing, 18)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Shop a player or pick").navigationBarTitleDisplayMode(.inline)
    }
}

/// Every club's best return for what the GM is shopping, best first, and why the others passed.
struct ShopOffersRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    let assets: TradeAssets
    @State private var wanting: Position?
    @State private var replies: TradeFinderReplies?
    @State private var answered = ""

    private func key(_ game: Career) -> String { "\(game.tradeBoardKey)/\(wanting?.rawValue ?? "picks")" }

    var body: some View {
        List {
            if let game = store.career {
                let names = game.tradeAssetNames(assets, owner: club, observer: club)
                if names.isEmpty {
                    Text("This asset has left your club.")
                } else {
                    Section {
                        ForEach(names, id: \.self) { Text($0).font(.headline) }
                        Picker("Ask for", selection: $wanting) {
                            Text("Draft picks").tag(Optional<Position>.none)
                            ForEach(Position.allCases) { Text("A \($0.rawValue), plus picks").tag(Optional($0)) }
                        }
                        .accessibilityIdentifier("shop-ask-for")
                    } header: {
                        Text("Shopping")
                    }
                    if let replies, answered == key(game) {
                        offers(replies, game)
                    } else {
                        Section {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Calling every club").foregroundStyle(Color.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Offers").navigationBarTitleDisplayMode(.inline)
        .task(id: store.career.map(key) ?? "") {
            guard let game = store.career else { return }
            let asked = key(game), shopped = assets, position = wanting
            let found = await Task.detached(priority: .userInitiated) {
                game.tradeOffers(for: shopped, wanting: position)
            }.value
            replies = found
            answered = asked
        }
    }

    @ViewBuilder private func offers(_ replies: TradeFinderReplies, _ game: Career) -> some View {
        Section {
            if replies.offers.isEmpty {
                Text("No club would make an offer.").foregroundStyle(Color.secondary)
            }
            ForEach(replies.offers) { offer in
                NavigationLink {
                    TradeProposalRoom(club: club, partner: offer.club, sending: offer.proposal.offered,
                                      receiving: offer.proposal.wanted)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(game.clubs[offer.club].name).font(.headline).foregroundStyle(Color.primary)
                        Text(game.tradeAssetNames(offer.proposal.wanted, owner: offer.club, observer: club).joined(separator: "\n"))
                            .font(.subheadline).foregroundStyle(Color.primary)
                        FigureStrip(items: [(label: "Value to you", value: points(offer.returnValue)),
                                            (label: "Equal to", value: game.pickEquivalent(offer.returnValue)),
                                            (label: "Their value of yours", value: points(offer.theirValue))])
                    }
                }
                .accessibilityIdentifier("shop-offer-\(offer.club)")
            }
        } header: {
            Text("\(replies.offers.count) \(replies.offers.count == 1 ? "offer" : "offers"), best first")
        } footer: {
            Text("Each club would sign its offer as shown. Open one to change it or complete it.")
        }
        if !replies.passes.isEmpty {
            Section("Passed") {
                FigureTable(columns: ["Club", "Reason"],
                            rows: replies.passes.map { [game.clubs[$0.club].name, $0.reason] })
            }
        }
    }
}

// MARK: - Find a player

private enum TargetColumn: String, CaseIterable, Identifiable {
    case overall, age, capHit, years, asking

    var id: String { rawValue }

    var short: String {
        switch self {
        case .overall: "OVR"
        case .age: "Age"
        case .capHit: "Cap"
        case .years: "Yrs"
        case .asking: "Ask"
        }
    }

    var title: String {
        switch self {
        case .overall: "Overall"
        case .age: "Age"
        case .capHit: "Cap hit"
        case .years: "Contract years left"
        case .asking: "Asking price"
        }
    }

    var lowerIsBetter: Bool { self == .age || self == .asking || self == .capHit }

    var width: CGFloat {
        switch self {
        case .overall: 42
        case .age: 26
        case .capHit: 52
        case .years: 22
        case .asking: 46
        }
    }
}

private struct TargetLine: Identifiable {
    let target: TradeTarget
    let line: MarketLine
    let clubName: String

    var id: Int { target.id }

    var overallValue: Double {
        let ends = line.range.split(whereSeparator: { !$0.isNumber }).compactMap { Double($0) }
        return ends.isEmpty ? 0 : ends.reduce(0, +) / Double(ends.count)
    }

    func value(_ column: TargetColumn) -> Double {
        switch column {
        case .overall: overallValue
        case .age: Double(target.player.age)
        case .capHit: Double(target.capHit)
        case .years: Double(target.years)
        case .asking: Double(target.asking)
        }
    }

    func text(_ column: TargetColumn) -> String {
        switch column {
        case .overall: line.range
        case .age: String(target.player.age)
        case .capHit: money(target.capHit)
        case .years: String(target.years)
        case .asking: points(target.asking)
        }
    }
}

/// Rival players at one position by the staff's read, with each club's asking price. Tapping a column sorts.
struct TargetRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var position: Position = .qb
    @State private var sort: TargetColumn = .overall
    @State private var ascending = false
    @State private var targets: [TradeTarget] = []
    @State private var answered = ""
    @Environment(\.dynamicTypeSize) private var typeSize

    private func key(_ game: Career) -> String { "\(game.tradeBoardKey)/\(position.rawValue)" }

    /// The value of a pick in the middle of the first round, to give the asking prices a scale.
    private func firstRound(_ game: Career) -> Int {
        Int(29_000 * Double(game.market?.cap ?? LeagueMarket.standardCap) / Double(LeagueMarket.standardCap))
    }

    private func lines(_ game: Career) -> [TargetLine] {
        targets.map {
            TargetLine(target: $0, line: game.marketLine(for: $0.player, observer: club), clubName: game.clubs[$0.club].name)
        }.sorted { a, b in
            let x = a.value(sort), y = b.value(sort)
            if x == y { return a.id < b.id }
            return ascending ? x < y : x > y
        }
    }

    var body: some View {
        let showsTable = typeSize < .xxLarge
        List {
            if let game = store.career {
                Section {
                    PositionStrip(selection: $position)
                    if !showsTable {
                        Picker("Sort by", selection: Binding(get: { sort }, set: { sort = $0; ascending = $0.lowerIsBetter })) {
                            ForEach(TargetColumn.allCases) { Text($0.title).tag($0) }
                        }
                    }
                }
                if answered == key(game) {
                    let rows = lines(game)
                    Section {
                        ForEach(rows) { row in
                            NavigationLink {
                                TradeProposalRoom(club: club, partner: row.target.club,
                                                  receiving: TradeAssets(players: [row.id]), asksOnOpen: true)
                            } label: {
                                TargetRow(row: row, sort: sort, showsTable: showsTable)
                            }
                            .accessibilityIdentifier("trade-target-\(row.id)")
                        }
                    } header: {
                        if showsTable { TargetHeader(sort: $sort, ascending: $ascending) }
                    } footer: {
                        Text(verbatim: "\(rows.count) players under contract. Overall is your staff’s read. Ask is the club’s price in trade value; \(points(firstRound(game))) is about a first-round pick. Open a player to see what it would take.")
                    }
                } else {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Pricing every \(position.rawValue)").foregroundStyle(Color.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Find a player").navigationBarTitleDisplayMode(.inline)
        .task(id: store.career.map(key) ?? "") {
            guard let game = store.career else { return }
            let asked = key(game), place = position
            let found = await Task.detached(priority: .userInitiated) { game.tradeTargets(at: place) }.value
            targets = found
            answered = asked
        }
    }
}

private struct TargetHeader: View {
    @Binding var sort: TargetColumn
    @Binding var ascending: Bool
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1

    var body: some View {
        HStack(spacing: 4) {
            Text("Player").frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .foregroundStyle(Color.secondary)
            ForEach(TargetColumn.allCases) { column in
                let sorted = column == sort
                Button {
                    if sorted { ascending.toggle() }
                    else {
                        ascending = column.lowerIsBetter
                        sort = column
                    }
                } label: {
                    HStack(spacing: 1) {
                        Text(column.short).lineLimit(1).minimumScaleFactor(0.7)
                        if sorted {
                            Image(systemName: ascending ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                        }
                    }
                    .frame(width: column.width * scale, alignment: .trailing)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(sorted ? Color.primary : Color.secondary)
                .fontWeight(sorted ? .bold : .regular)
                .accessibilityLabel(Text("Sort by \(column.title)"))
                .accessibilityValue(Text(sorted ? (ascending ? "Sorted lowest first" : "Sorted highest first") : ""))
                .accessibilityAddTraits(sorted ? .isSelected : [])
                .accessibilityIdentifier("target-sort-\(column.rawValue)")
            }
        }
        .font(.caption)
        .textCase(nil)
        .padding(.trailing, 18)
    }
}

private struct TargetRow: View {
    let row: TargetLine
    let sort: TargetColumn
    let showsTable: Bool
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1

    var body: some View {
        let injured = row.target.player.weeksOut > 0
        let status = [row.clubName, row.target.listed ? "For sale" : nil,
                      injured ? "Out \(row.target.player.weeksOut) wk" : nil].compactMap { $0 }.joined(separator: " · ")
        Group {
            if showsTable {
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: row.target.player.name).font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.75)
                        Text(verbatim: status).font(.caption2).foregroundStyle(Color.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(TargetColumn.allCases) { column in
                        Text(verbatim: row.text(column))
                            .font(.caption.weight(column == sort || column == .overall ? .bold : .regular)).monospacedDigit()
                            .foregroundStyle(Color.primary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(width: column.width * scale, alignment: .trailing)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: row.target.player.name).font(.headline).foregroundStyle(Color.primary)
                    Text(verbatim: status).font(.subheadline).foregroundStyle(Color.secondary)
                    Text(verbatim: TargetColumn.allCases.map { "\($0.short) \(row.text($0))" }.joined(separator: "\u{00A0}· "))
                        .font(.subheadline).foregroundStyle(Color.primary)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(row.target.player.name), \(status)"))
        .accessibilityValue(Text(verbatim: TargetColumn.allCases.map { "\($0.title) \(row.text($0))" }.joined(separator: ", ")))
    }
}

// MARK: - Browse clubs

/// Every other club as a partner: record, cap room, picks and its weakest starting job by the staff's read.
struct PartnerRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var partners: [TradePartnerLine] = []
    @State private var answered = -1

    private func weakest(_ line: TradePartnerLine) -> String {
        guard let position = line.weakest, let read = line.weakestRead else { return "–" }
        return "\(position.rawValue) \(read)"
    }

    var body: some View {
        List {
            if let game = store.career {
                if answered == game.tradeBoardKey {
                    Section {
                        ForEach(partners) { line in
                            NavigationLink {
                                TradeProposalRoom(club: club, partner: line.club)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(game.clubs[line.club].name).font(.headline).foregroundStyle(Color.primary)
                                    FigureStrip(items: [(label: "Record", value: line.record),
                                                        (label: "Cap room", value: money(line.capRoom)),
                                                        (label: "Picks", value: String(line.picks)),
                                                        (label: "Weakest starter", value: weakest(line))])
                                }
                            }
                            .accessibilityIdentifier("trade-club-\(line.club)")
                        }
                    } footer: {
                        Text("Weakest starter is your staff’s read of the club’s lowest-rated healthy starter.")
                    }
                } else {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Reading every roster").foregroundStyle(Color.secondary)
                    }
                }
            }
        }
        .navigationTitle("Browse clubs").navigationBarTitleDisplayMode(.inline)
        .task(id: store.career?.tradeBoardKey ?? 0) {
            guard let game = store.career else { return }
            let asked = game.tradeBoardKey
            let found = await Task.detached(priority: .userInitiated) { game.tradePartnerLines() }.value
            partners = found
            answered = asked
        }
    }
}

// MARK: - Proposal

/// One proposal with one club: the partner's price on open, the assets on each side, the club's answer to
/// "what would it take?", and both clubs' cap room and roster count before and after.
struct TradeProposalRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club, partner: Int
    private let draftDay: Bool
    private let asksOnOpen: Bool
    @State private var sending: TradeAssets
    @State private var receiving: TradeAssets
    @State private var answer: TradeCounter?
    @State private var asked = false

    init(club: Int, partner: Int, sending: TradeAssets = TradeAssets(), receiving: TradeAssets = TradeAssets(),
         draftDay: Bool = false, asksOnOpen: Bool = false) {
        self.club = club
        self.partner = partner
        self.draftDay = draftDay
        self.asksOnOpen = asksOnOpen
        _sending = State(initialValue: sending)
        _receiving = State(initialValue: receiving)
    }

    private func proposal(_ game: Career) -> TradeProposal {
        TradeProposal(id: 0, buyer: club, seller: partner, offered: sending, wanted: receiving, year: game.year, week: game.week)
    }

    var body: some View {
        List {
            if let game = store.career, game.clubs.indices.contains(partner) {
                if !game.tradeWindowOpen {
                    Text("The trade window is closed.")
                } else {
                    content(game)
                }
            }
        }
        .navigationTitle(store.career.flatMap { $0.clubs.indices.contains(partner) ? $0.clubs[partner].name : nil } ?? "Trade")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: sending) { _, _ in answer = nil }
        .onChange(of: receiving) { _, _ in answer = nil }
        .onAppear {
            if asksOnOpen, !asked, let game = store.career {
                asked = true
                answer = game.tradeCounter(to: proposal(game))
            }
        }
    }

    @ViewBuilder private func content(_ game: Career) -> some View {
        let offer = proposal(game)
        let values = game.tradeValues(offer, for: partner)
        let slots = game.tradeArrivalSlots(offer, for: club)
        let name = game.clubs[partner].name
        Section {
            TradeMeter(game: game, offer: offer)
        }
        TradeArrivals(game: game, club: club)
        if draftDay, let pins = game.draft?.availableTradePins(for: club), !pins.isEmpty {
            Section {
                NavigationLink("Pinned prospects (\(pins.count))") {
                    DraftTradePinsRoom(pins: pins, club: game.clubs[club], career: game)
                }.accessibilityIdentifier("trade-pinned-prospects")
            }
        }
        Section {
            TradeSideRows(game: game, observer: club, owner: club, assets: $sending, values: values, slots: [:])
            NavigationLink {
                TradeAssetPicker(owner: club, buyer: club, seller: partner, offered: $sending, wanted: $receiving)
            } label: {
                LabeledContent(sending.empty ? "Add your players or picks" : "Add or remove", value: assetCount(sending))
            }
            .accessibilityIdentifier("trade-sending")
            .accessibilityLabel("Send")
            .accessibilityValue(assetNames(sending, owner: club, in: game, values: values))
        } header: {
            TradeSideHeader(title: "You send", valueTitle: "Value to \(name)")
        }
        Section {
            TradeSideRows(game: game, observer: club, owner: partner, assets: $receiving, values: values, slots: slots)
            NavigationLink {
                TradeAssetPicker(owner: partner, buyer: club, seller: partner, offered: $sending, wanted: $receiving)
            } label: {
                LabeledContent(receiving.empty ? "Browse their roster and picks" : "Add or remove", value: assetCount(receiving))
            }
            .accessibilityIdentifier("trade-receiving")
            .accessibilityLabel("Receive")
            .accessibilityValue(assetNames(receiving, owner: partner, in: game, slots: slots, values: values))
        } header: {
            TradeSideHeader(title: "You receive", valueTitle: "Value to \(name)")
        }
        Section {
            Button("What would it take?") { answer = game.tradeCounter(to: offer) }
                .disabled(sending.empty && receiving.empty)
                .accessibilityIdentifier("trade-what-would-it-take")
            if let answer {
                TradeAnswerRows(game: game, club: club, current: offer, answer: answer) { deal in
                    sending = deal.offered
                    receiving = deal.wanted
                }
            }
        } header: {
            Text("\(name)’s answer")
        } footer: {
            Text("The club names the smallest addition of your picks that gets it done, or what it would add if you are over its price.")
        }
        if !sending.empty || !receiving.empty {
            Section("Cap and roster") {
                TradeBooksTable(game: game, books: game.tradeBooks(offer))
                TradeContractTable(game: game, club: club, partner: partner, sending: sending, receiving: receiving)
                TradeImpactDetail(lines: game.tradeImpact(offer, for: club))
            }
        }
        if !sending.empty && !receiving.empty, let review = try? game.assess(offer) {
            Section {
                if review.acceptable {
                    Button {
                        store.edit { try $0.submitTrade(offer) }
                        sending = TradeAssets()
                        receiving = TradeAssets()
                    } label: {
                        Text("Complete trade").fontWeight(.bold).prominentLabel().frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.busy)
                    .accessibilityIdentifier("trade-complete")
                } else {
                    Text(review.reason)
                }
            }
        }
    }

    private func assetCount(_ assets: TradeAssets) -> String {
        let count = assets.players.count + assets.picks.count
        return count == 0 ? "None" : "\(count) \(count == 1 ? "asset" : "assets")"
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

/// The key number of a proposal: the offer against the partner's asking price, as a verdict, a bar and the
/// price as it adds up.
private struct TradeMeter: View {
    let game: Career
    let offer: TradeProposal

    var body: some View {
        let partner = game.clubs[offer.seller].name
        if offer.offered.empty || offer.wanted.empty {
            VStack(alignment: .leading, spacing: 4) {
                Text("No proposal yet").font(.headline)
                Text(offer.offered.empty && offer.wanted.empty
                     ? "Add assets to either side, then ask \(partner) what it would take."
                     : "Ask \(partner) what it would take, or fill in the other side yourself.")
                    .font(.subheadline).foregroundStyle(Color.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("trade-meter")
        } else if let quote = game.tradeQuote(offer) {
            let price = quote.price
            let met = price.shortfall == 0
            let over = price.values.offered - price.asking
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(met ? (quote.blocker == nil ? "\(partner) accepts" : "\(partner) agrees on price")
                              : "Short by \(points(price.shortfall))",
                          systemImage: met ? "checkmark.circle.fill" : "arrow.up.circle")
                        .font(.title3.weight(.semibold))
                    if let blocker = quote.blocker {
                        Label(blocker, systemImage: "exclamationmark.triangle.fill").font(.subheadline.weight(.semibold))
                    }
                    Text(met ? (over > 0 ? "You are \(points(over)) over its price, about a \(game.pickEquivalent(over)) pick."
                                         : "Your offer meets its price.")
                             : "About a \(game.pickEquivalent(price.shortfall)) pick more.")
                        .font(.subheadline).foregroundStyle(Color.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("trade-meter")
                ProgressView(value: fraction(price))
                    .tint(met ? Color.green : Color.orange)
                    .accessibilityHidden(true)
                FigureTable(columns: ["Value to \(partner)", "Points", "Pick"],
                            rows: price.rows.map { [$0.label, points($0.value), game.pickEquivalent(abs($0.value))] })
                    .accessibilityIdentifier("trade-price")
            }
        } else if let review = try? game.assess(offer) {
            Label(review.reason, systemImage: "exclamationmark.triangle")
                .font(.headline)
                .accessibilityIdentifier("trade-meter")
        }
    }

    private func fraction(_ price: TradePrice) -> Double {
        guard price.asking > 0 else { return 1 }
        return min(1, max(0, Double(price.values.offered) / Double(price.asking)))
    }
}

private struct TradeSideHeader: View {
    let title, valueTitle: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(valueTitle)
        }
    }
}

/// The assets on one side of a proposal, one row each with the partner's value and a remove button.
private struct TradeSideRows: View {
    let game: Career
    let observer, owner: Int
    @Binding var assets: TradeAssets
    let values: TradeValues?
    let slots: [Int: String]

    var body: some View {
        let players = game.clubs[owner].players.filter { assets.players.contains($0.id) }
        let picks = game.availablePicks(owner).filter { assets.picks.contains($0.id) }
        ForEach(players) { player in
            let line = game.marketLine(for: player, observer: observer)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: line.player).font(.subheadline.weight(.semibold))
                    Text(verbatim: detail(player)).font(.caption).foregroundStyle(Color.secondary)
                }
                Spacer(minLength: 4)
                RatingChip(range: line.range)
                Text(verbatim: points(values?.players[player.id])).monospacedDigit()
                    .frame(minWidth: 52, alignment: .trailing)
                remove("Remove \(player.name)") { assets.players.removeAll { $0 == player.id } }
            }
        }
        ForEach(picks) { pick in
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: game.tradeOfferPickLabel(pick)).font(.subheadline.weight(.semibold))
                    if let quote = game.knownDraftSlot(pick) {
                        Text(verbatim: quote.terms).font(.caption).foregroundStyle(Color.secondary)
                    }
                }
                Spacer(minLength: 4)
                Text(verbatim: points(values?.picks[pick.id])).monospacedDigit()
                    .frame(minWidth: 52, alignment: .trailing)
                remove("Remove \(game.pickLabel(pick))") { assets.picks.removeAll { $0 == pick.id } }
            }
        }
        if players.count + picks.count > 1 {
            let total = players.compactMap { values?.players[$0.id] }.reduce(0, +) + picks.compactMap { values?.picks[$0.id] }.reduce(0, +)
            LabeledContent("Total", value: points(total)).fontWeight(.semibold)
        }
    }

    private func detail(_ player: Athlete) -> String {
        var parts = ["Age \(player.age)"]
        if let deal = game.market?.contracts[player.id] {
            let years = deal.years + (game.market?.extensions[player.id]?.years ?? 0)
            parts.append("\(money(deal.current)) cap hit")
            parts.append("\(years) yr")
        }
        if let slot = slots[player.id] { parts.append("enters at \(slot)") }
        if player.weeksOut > 0 { parts.append("out \(player.weeksOut) wk") }
        return parts.joined(separator: " · ")
    }

    private func remove(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "minus.circle.fill").font(.title3).foregroundStyle(Color.secondary)
                .frame(minWidth: 32, minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(label))
    }
}

/// What the club said, and the package it named, as rows the GM can take in one tap.
private struct TradeAnswerRows: View {
    let game: Career
    let club: Int
    let current: TradeProposal
    let answer: TradeCounter
    let use: (TradeProposal) -> Void

    var body: some View {
        Text(answer.note)
            .accessibilityIdentifier("trade-answer")
        if let deal = answer.proposal, deal != current {
            let added = TradeAssets(players: deal.offered.players.filter { !current.offered.players.contains($0) },
                                    picks: deal.offered.picks.filter { !current.offered.picks.contains($0) })
            let given = TradeAssets(players: deal.wanted.players.filter { !current.wanted.players.contains($0) },
                                    picks: deal.wanted.picks.filter { !current.wanted.picks.contains($0) })
            let values = game.tradeValues(deal, for: deal.seller)
            if !added.empty {
                FigureTable(columns: ["You add", "Value"], rows: rows(added, owner: deal.buyer, values))
            }
            if !given.empty {
                FigureTable(columns: ["They add", "Value"], rows: rows(given, owner: deal.seller, values))
            }
            Button("Use this package") { use(deal) }
                .accessibilityIdentifier("trade-use-package")
        }
    }

    private func rows(_ assets: TradeAssets, owner: Int, _ values: TradeValues?) -> [[String]] {
        game.clubs[owner].players.filter { assets.players.contains($0.id) }.map {
            [game.nameWithOverall($0, observer: club), points(values?.players[$0.id])]
        } + game.availablePicks(owner).filter { assets.picks.contains($0.id) }.map {
            [game.tradeOfferPickLabel($0), points(values?.picks[$0.id])]
        }
    }
}

/// Cap room this season and next, and the roster count, for both clubs before and after a proposal.
struct TradeBooksTable: View {
    let game: Career
    let books: [TradeClubBooks]

    private func name(_ side: TradeClubBooks) -> String {
        side.club == game.userClub ? "You" : game.clubs[side.club].name
    }

    var body: some View {
        if let first = books.first {
            FigureTable(columns: ["\(first.season) cap room", "Now", "After"],
                        rows: books.map { [name($0), money($0.roomBefore), money($0.roomAfter)] })
                .accessibilityIdentifier("trade-room-after")
            FigureTable(columns: ["\(first.season + 1) cap room", "Now", "After"],
                        rows: books.map { [name($0), money($0.nextRoomBefore), money($0.nextRoomAfter)] })
            FigureTable(columns: ["Roster", "Now", "After", "Limit"],
                        rows: books.map { [name($0), String($0.rosterBefore), String($0.rosterAfter), String($0.rosterLimit)] })
        }
    }
}

/// Each player in a proposal with his cap hit, years and guaranteed money.
private struct TradeContractTable: View {
    let game: Career
    let club, partner: Int
    let sending, receiving: TradeAssets

    private func rows(_ market: LeagueMarket, _ assets: TradeAssets, owner: Int, way: String) -> [[String]] {
        game.clubs[owner].players.filter { assets.players.contains($0.id) }.compactMap { player -> [String]? in
            guard let deal = market.contracts[player.id] else { return nil }
            let years = deal.years + (market.extensions[player.id]?.years ?? 0)
            let guaranteed = deal.guaranteed + (market.extensions[player.id]?.guaranteed ?? 0)
            return ["\(way) · \(player.name)", money(deal.current), String(years), money(guaranteed)]
        }
    }

    var body: some View {
        if let market = game.market {
            let contracts = rows(market, sending, owner: club, way: "Out") + rows(market, receiving, owner: partner, way: "In")
            if !contracts.isEmpty {
                FigureTable(columns: ["Contract", "Cap hit", "Yrs", "Guar."], rows: contracts)
            }
        }
    }
}

/// Both sides of a trade as figures (#457): one row per asset with the partner's value, a total per side and
/// each player's contract. Values are the partner's opinion of both sides.
private struct TradeLedger: View {
    let game: Career
    let club, partner: Int
    let sending, receiving: TradeAssets
    let values: TradeValues?
    var slots: [Int: String] = [:]
    /// True when the GM's club is the proposal's buyer, so what he sends is the partner's "offered" side.
    var sendingIsOffered = true

    private func rows(_ assets: TradeAssets, owner: Int) -> [[String]] {
        let names = game.clubs[owner].players.filter { assets.players.contains($0.id) }.map { player in
            [game.nameWithOverall(player, observer: club) + (slots[player.id].map { " (enters at \($0))" } ?? ""),
             points(values?.players[player.id])]
        }
        let picks = game.availablePicks(owner).filter { assets.picks.contains($0.id) }.map {
            [game.tradeOfferPickLabel($0), points(values?.picks[$0.id])]
        }
        return names + picks
    }

    @ViewBuilder private func side(_ title: String, _ assets: TradeAssets, owner: Int, total: Int?) -> some View {
        let items = rows(assets, owner: owner)
        if items.isEmpty {
            LabeledContent(title, value: "Nothing selected")
        } else {
            FigureTable(columns: [title, "Value"], rows: items + (items.count > 1 ? [["Total", points(total)]] : []))
        }
    }

    var body: some View {
        side("You send", sending, owner: club, total: values.map { sendingIsOffered ? $0.offered : $0.wanted })
        side("You receive", receiving, owner: partner, total: values.map { sendingIsOffered ? $0.wanted : $0.offered })
        TradeContractTable(game: game, club: club, partner: partner, sending: sending, receiving: receiving)
    }
}

/// The engine's roster and cap notes for a trade, kept one tap away under the figures.
private struct TradeImpactDetail: View {
    let lines: [String]

    var body: some View {
        if !lines.isEmpty {
            DisclosureGroup("Depth chart and contract detail") {
                ForEach(lines, id: \.self) { Text($0).font(.subheadline) }
            }
        }
    }
}

// MARK: - Rosters and picks

/// One player in a trade roster table. The overall is what the GM's club may see of him.
private struct TradeRosterLine: Identifiable {
    let athlete: Athlete
    let job: String
    let line: MarketLine
    let capHit, years: Int
    let agreement: String?

    var id: Int { athlete.id }

    /// A club's players under contract in depth chart order.
    static func lines(_ game: Career, owner: Int, observer: Int, position: Position?) -> [TradeRosterLine] {
        var rows: [TradeRosterLine] = []
        for place in Position.allCases where position == nil || position == place {
            for (rank, player) in game.clubs[owner].depth(at: place).enumerated() {
                guard let deal = game.market?.contracts[player.id], deal.years > 0 else { continue }
                let agreed = game.market?.extensions[player.id]
                rows.append(TradeRosterLine(athlete: player, job: "\(place.rawValue)\(rank + 1)",
                                            line: game.marketLine(for: player, observer: observer),
                                            capHit: deal.current, years: deal.years + (agreed?.years ?? 0),
                                            agreement: agreed?.tradeExtensionLabel))
            }
        }
        return rows
    }
}

private struct TradeRosterHeader: View {
    let valueTitle: String?
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1

    var body: some View {
        HStack(spacing: 4) {
            Text("Player").frame(maxWidth: .infinity, alignment: .leading)
            Text("OVR").frame(width: 42 * scale, alignment: .trailing)
            Text("Age").frame(width: 26 * scale, alignment: .trailing)
            Text("Cap").frame(width: 52 * scale, alignment: .trailing)
            Text("Yrs").frame(width: 22 * scale, alignment: .trailing)
            if let valueTitle { Text(valueTitle).frame(width: 46 * scale, alignment: .trailing) }
        }
        .font(.caption)
        .foregroundStyle(Color.secondary)
        .textCase(nil)
        .accessibilityHidden(true)
    }
}

private struct TradeRosterRow: View {
    let line: TradeRosterLine
    /// The partner's value when the table has that column; nil while it is still being priced.
    let value: String?
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let injured = line.athlete.weeksOut > 0
        let status = [line.job, injured ? "Out \(line.athlete.weeksOut) wk" : nil, line.agreement].compactMap { $0 }.joined(separator: " · ")
        Group {
            if typeSize < .xxLarge {
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: line.athlete.name).font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.75)
                        Text(verbatim: status).font(.caption2).foregroundStyle(Color.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    figure(line.line.range, 42, bold: true)
                    figure(String(line.athlete.age), 26)
                    figure(money(line.capHit), 52)
                    figure(String(line.years), 22)
                    if let value { figure(value, 46) }
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: line.athlete.name).font(.headline).foregroundStyle(Color.primary)
                    Text(verbatim: status).font(.subheadline).foregroundStyle(Color.secondary)
                    Text(verbatim: spoken.joined(separator: "\u{00A0}· ")).font(.subheadline).foregroundStyle(Color.primary)
                }
            }
        }
    }

    private var spoken: [String] {
        ["OVR \(line.line.range)", "Age \(line.athlete.age)", "Cap \(money(line.capHit))", "Yrs \(line.years)"]
            + (value.map { ["Value \($0)"] } ?? [])
    }

    private func figure(_ text: String, _ width: CGFloat, bold: Bool = false) -> some View {
        Text(verbatim: text).font(.caption.weight(bold ? .bold : .regular)).monospacedDigit()
            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: width * scale, alignment: .trailing)
    }
}

/// One club's players and picks as tables. A tap adds an asset to the proposal or takes it out; the info
/// button opens the player's file.
struct TradeAssetPicker: View {
    @EnvironmentObject var store: FrontOffice
    let owner, buyer, seller: Int
    @Binding var offered: TradeAssets
    @Binding var wanted: TradeAssets
    @State private var choosingPlayers = true
    @State private var position: Position?
    @State private var prices: [Int: Int] = [:]
    @State private var opened: Athlete?

    private var assets: TradeAssets {
        get { owner == buyer ? offered : wanted }
        nonmutating set { if owner == buyer { offered = newValue } else { wanted = newValue } }
    }

    var body: some View {
        List {
            if let game = store.career {
                let trade = TradeProposal(id: 0, buyer: buyer, seller: seller, offered: offered, wanted: wanted,
                                          year: game.year, week: game.week)
                Section {
                    Picker("Asset type", selection: $choosingPlayers) {
                        Text("Players").tag(true)
                        Text("Picks").tag(false)
                    }.pickerStyle(.segmented)
                    if choosingPlayers {
                        Picker("Position", selection: $position) {
                            Text("All positions").tag(Optional<Position>.none)
                            ForEach(Position.allCases) { Text($0.rawValue).tag(Optional($0)) }
                        }
                    }
                } footer: {
                    Text("Value is what \(game.clubs[seller].name) thinks each asset is worth."
                         + (owner == buyer ? "" : " Overall is your staff’s read."))
                }
                if choosingPlayers {
                    Section {
                        ForEach(TradeRosterLine.lines(game, owner: owner, observer: buyer, position: position)) { line in
                            playerRow(line, game)
                        }
                    } header: {
                        TradeRosterHeader(valueTitle: "Value").padding(.leading, 30).padding(.trailing, 36)
                    }
                } else {
                    Section {
                        ForEach(game.availablePicks(owner)) { pick in
                            pickRow(pick, trade, game)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(store.career.map { owner == buyer ? "Your assets" : $0.clubs[owner].name } ?? "Trade assets")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: store.career?.tradeBoardKey ?? 0) {
            guard let game = store.career else { return }
            let from = owner, observer = seller
            let found = await Task.detached(priority: .userInitiated) { () -> [Int: Int] in
                var values: [Int: Int] = [:]
                for player in game.clubs[from].players {
                    if let value = game.tradeValue(ofPlayer: player.id, from: from, for: observer) { values[player.id] = value }
                }
                return values
            }.value
            prices = found
        }
        .sheet(item: $opened) { player in
            NavigationStack {
                AthleteCard(athlete: player, line: store.career?.statistics[player.id])
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { opened = nil } } }
            }
        }
    }

    private func playerRow(_ line: TradeRosterLine, _ game: Career) -> some View {
        let selected = assets.players.contains(line.id)
        return HStack(spacing: 6) {
            Button {
                if selected { assets.players.removeAll { $0 == line.id } }
                else { assets.players.append(line.id) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                        .frame(width: 24)
                    TradeRosterRow(line: line, value: points(prices[line.id]))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("trade-player-\(line.id)")
            .accessibilityLabel([line.line.text, line.agreement].compactMap { $0 }.joined(separator: ", "))
            .accessibilityValue("Age \(line.athlete.age), cap hit \(money(line.capHit)), \(line.years) years"
                                + (prices[line.id].map { ", value \($0.formatted())" } ?? ""))
            .accessibilityAddTraits(selected ? .isSelected : [])
            Button { opened = line.athlete } label: {
                Image(systemName: "info.circle").frame(width: 30, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text("Open \(line.athlete.name)’s file"))
            .accessibilityIdentifier("trade-player-file-\(line.id)")
        }
    }

    private func pickRow(_ pick: PickRight, _ trade: TradeProposal, _ game: Career) -> some View {
        let selected = assets.picks.contains(pick.id)
        return Button {
            if selected { assets.picks.removeAll { $0 == pick.id } }
            else { assets.picks.append(pick.id) }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: game.pickLabel(pick) + " · " + game.clubs[pick.original].name)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                    if let quote = game.knownDraftSlot(pick) {
                        Text(verbatim: quote.terms).font(.caption).foregroundStyle(Color.secondary)
                    }
                }
                Spacer(minLength: 4)
                Text(verbatim: points(game.tradeValue(ofPick: pick, in: trade))).monospacedDigit()
                    .foregroundStyle(Color.primary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("trade-pick-\(pick.id)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct DraftTradePinsRoom: View {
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
