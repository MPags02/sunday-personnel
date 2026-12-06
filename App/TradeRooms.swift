import SwiftUI

// The trade screens (#466). The desk opens on tables: offers, every rival player with his club's price and
// status, the GM's own assets with the league's best value, and every club. A deal is built on one screen: the
// partner's verdict stays on top, the actions stay at the bottom, and the deal and both rosters switch in place.
// Rival players show by the GM staff's read; trade values are the partner's opinion.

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
        clubs[owner].players.filter { assets.players.contains($0.id) }.map { marketLine(for: $0, observer: observer).text }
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

// MARK: - Table rows

/// A figure a trade table can sort by. The last column is the price or value the table is about.
private enum TradeColumn: String, CaseIterable, Identifiable {
    case overall, age, capHit, years, value

    var id: String { rawValue }

    var width: CGFloat {
        switch self {
        case .overall: 42
        case .age: 26
        case .capHit: 52
        case .years: 22
        case .value: 50
        }
    }

    func short(_ valueTitle: String) -> String {
        switch self {
        case .overall: "OVR"
        case .age: "Age"
        case .capHit: "Cap"
        case .years: "Yrs"
        case .value: valueTitle
        }
    }

    func title(_ valueName: String) -> String {
        switch self {
        case .overall: "Overall"
        case .age: "Age"
        case .capHit: "Cap hit"
        case .years: "Contract years left"
        case .value: valueName
        }
    }
}

/// What the last column of a trade table shows.
private struct TradeValueColumn {
    /// The heading, such as "Ask", and its spoken name, such as "Asking price".
    let title, name: String
    /// True when a lower figure is the better one for the GM, as with an asking price.
    let lowFirst: Bool

    static let ask = TradeValueColumn(title: "Ask", name: "Asking price", lowFirst: true)
    static let value = TradeValueColumn(title: "Value", name: "Value", lowFirst: false)
    static let best = TradeValueColumn(title: "Best", name: "Best value to a club", lowFirst: false)
}

/// One player in a trade table: position and name, a line of status, then overall, age, cap hit, years left
/// and the table's price or value. The overall is what the GM's club may see of him.
private struct TradeRow: Identifiable {
    let athlete: Athlete
    let club: Int
    let status: TradeAvailability
    let line: MarketLine
    let detail: String
    let capHit, years: Int
    let value: Int?
    let valueText: String
    /// The row's place before any sort: depth chart order.
    let order: Int

    var id: Int { athlete.id }

    private var overallValue: Double {
        let ends = line.range.split(whereSeparator: { !$0.isNumber }).compactMap { Double($0) }
        return ends.isEmpty ? 0 : ends.reduce(0, +) / Double(ends.count)
    }

    func figure(_ column: TradeColumn) -> Double {
        switch column {
        case .overall: overallValue
        case .age: Double(athlete.age)
        case .capHit: Double(capHit)
        case .years: Double(years)
        case .value: Double(value ?? Int.min)
        }
    }

    func text(_ column: TradeColumn) -> String {
        switch column {
        case .overall: line.range
        case .age: String(athlete.age)
        case .capHit: money(capHit)
        case .years: String(years)
        case .value: valueText
        }
    }

    var spokenLabel: String { "\(line.player), \(detail)" }

    func spokenValue(_ column: TradeValueColumn) -> String {
        TradeColumn.allCases.map { "\($0.title(column.name)) \(text($0))" }.joined(separator: ", ")
    }

    /// A club's players under contract in depth chart order, each with the value the table is about.
    static func roster(_ game: Career, owner: Int, observer: Int, position: Position? = nil, only: [Int]? = nil,
                       value: (Athlete) -> Int?, text: (Int?) -> String = points) -> [TradeRow] {
        var rows: [TradeRow] = []
        for place in Position.allCases where position == nil || position == place {
            for (rank, player) in game.clubs[owner].depth(at: place).enumerated() {
                if let only, !only.contains(player.id) { continue }
                guard let deal = game.market?.contracts[player.id], deal.years > 0 else { continue }
                let agreed = game.market?.extensions[player.id]
                var notes = ["\(place.rawValue)\(rank + 1)"]
                let status = owner == observer ? TradeAvailability.available : game.tradeAvailability(of: player.id, from: owner)
                if status != .available { notes.append(status.rawValue) }
                if player.weeksOut > 0 { notes.append("Out \(player.weeksOut) wk") }
                if let agreed { notes.append(agreed.tradeExtensionLabel) }
                let worth = value(player)
                rows.append(TradeRow(athlete: player, club: owner, status: status,
                                     line: game.marketLine(for: player, observer: observer),
                                     detail: notes.joined(separator: " · "), capHit: deal.current,
                                     years: deal.years + (agreed?.years ?? 0), value: worth, valueText: text(worth),
                                     order: rows.count))
            }
        }
        return rows
    }

    /// Rival players with their clubs' asking prices, in pick terms.
    static func market(_ game: Career, targets: [TradeTarget], observer: Int) -> [TradeRow] {
        var rows: [TradeRow] = []
        for target in targets {
            var notes = [game.clubs[target.club].name]
            if target.availability != .available { notes.append(target.availability.rawValue) }
            if target.player.weeksOut > 0 { notes.append("Out \(target.player.weeksOut) wk") }
            rows.append(TradeRow(athlete: target.player, club: target.club, status: target.availability,
                                 line: game.marketLine(for: target.player, observer: observer),
                                 detail: notes.joined(separator: " · "), capHit: target.capHit, years: target.years,
                                 value: target.asking,
                                 valueText: target.availability == .notForSale ? "No" : game.pickEquivalent(target.asking),
                                 order: rows.count))
        }
        return rows
    }

    static func sorted(_ rows: [TradeRow], by column: TradeColumn?, ascending: Bool) -> [TradeRow] {
        guard let column else { return rows }
        return rows.sorted { first, second in
            let x = first.figure(column), y = second.figure(column)
            if x == y { return first.order < second.order }
            return ascending ? x < y : x > y
        }
    }
}

/// The heading of a trade table. Tapping a figure sorts by it; tapping Player returns to depth chart order.
private struct TradeRowHeader: View {
    @Binding var sort: TradeColumn?
    @Binding var ascending: Bool
    let column: TradeValueColumn
    var identifier = "trade-sort"
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1

    private func lowFirst(_ figure: TradeColumn) -> Bool {
        figure == .age || figure == .capHit || (figure == .value && column.lowFirst)
    }

    var body: some View {
        HStack(spacing: 4) {
            Button { sort = nil } label: {
                Text("Player").frame(maxWidth: .infinity, minHeight: 32, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.secondary)
            .accessibilityLabel(Text("Sort by depth chart"))
            ForEach(TradeColumn.allCases) { figure in
                let sorted = figure == sort
                Button {
                    if sorted { ascending.toggle() }
                    else {
                        ascending = lowFirst(figure)
                        sort = figure
                    }
                } label: {
                    HStack(spacing: 1) {
                        Text(verbatim: figure.short(column.title)).lineLimit(1).minimumScaleFactor(0.7)
                        if sorted {
                            Image(systemName: ascending ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                        }
                    }
                    .frame(width: figure.width * scale, alignment: .trailing)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(sorted ? Color.primary : Color.secondary)
                .fontWeight(sorted ? .bold : .regular)
                .accessibilityLabel(Text(verbatim: "Sort by \(figure.title(column.name))"))
                .accessibilityValue(Text(sorted ? (ascending ? "Sorted lowest first" : "Sorted highest first") : ""))
                .accessibilityAddTraits(sorted ? .isSelected : [])
                .accessibilityIdentifier("\(identifier)-\(figure.rawValue)")
            }
        }
        .font(.caption)
        .textCase(nil)
    }
}

/// One player as a table row, or as stacked lines at large text sizes.
private struct TradeRowView: View {
    let row: TradeRow
    let sort: TradeColumn?
    let column: TradeValueColumn
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize < .xxLarge {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: row.line.player).font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary).lineLimit(2).minimumScaleFactor(0.8)
                    Text(verbatim: row.detail).font(.caption2).foregroundStyle(Color.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(TradeColumn.allCases) { figure in
                    Text(verbatim: row.text(figure))
                        .font(.caption.weight(figure == sort || figure == .overall ? .bold : .regular)).monospacedDigit()
                        .foregroundStyle(Color.primary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: figure.width * scale, alignment: .trailing)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: row.line.player).font(.headline).foregroundStyle(Color.primary)
                Text(verbatim: row.detail).font(.subheadline).foregroundStyle(Color.secondary)
                Text(verbatim: TradeColumn.allCases.map { "\($0.short(column.title)) \(row.text($0))" }.joined(separator: "\u{00A0}· "))
                    .font(.subheadline).foregroundStyle(Color.primary)
            }
        }
    }
}

/// The players and picks on one side of a deal as a table: every player with his position, overall, age, cap
/// hit and years left in the row, and the partner's value when the table has one.
private struct TradeAssetList: View {
    let game: Career
    let observer, owner: Int
    let assets: TradeAssets
    var values: TradeValues? = nil

    var body: some View {
        let rows = TradeRow.roster(game, owner: owner, observer: observer, only: assets.players,
                                   value: { values?.players[$0.id] }, text: { $0.map { $0.formatted() } ?? "" })
        let picks = game.availablePicks(owner).filter { assets.picks.contains($0.id) }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows) { row in
                TradeRowView(row: row, sort: nil, column: .value)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: row.spokenLabel))
                    .accessibilityValue(Text(verbatim: row.spokenValue(.value)))
            }
            ForEach(picks) { pick in
                let worth = values?.picks[pick.id] ?? Int(game.expectedPickValue(pick))
                HStack(spacing: 4) {
                    Text(verbatim: "Pick · " + game.tradeOfferPickLabel(pick)).font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary)
                    Spacer(minLength: 4)
                    Text(verbatim: values == nil ? game.pickEquivalent(worth) : points(worth))
                        .font(.caption).monospacedDigit().foregroundStyle(Color.primary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// One choice in a chip strip. Its id is also its accessibility identifier.
private struct TradeChip: Identifiable {
    let id, title, spoken: String
    var value = ""
}

/// A row of choices as chips, one tap each.
private struct TradeChipStrip: View {
    let chips: [TradeChip]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 6) {
            ForEach(chips) { chip in
                let selected = chip.id == selection
                Button { selection = chip.id } label: {
                    Text(verbatim: chip.title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(selected ? Color(uiColor: .systemBackground) : Color.primary)
                        .background(selected ? Color.primary : Color(uiColor: .tertiarySystemFill),
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                // Borderless lets each chip take its own tap inside one list row.
                .buttonStyle(.borderless)
                .accessibilityLabel(Text(verbatim: chip.spoken))
                .accessibilityValue(Text(verbatim: chip.value))
                .accessibilityIdentifier(chip.id)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

// MARK: - Desk

/// What the desk asks the league once, away from the main thread.
private struct TradeBoard {
    let market: [TradeRow]
    let partners: [TradePartnerLine]
    let interest: [Int: TradeMarketInterest]
}

private struct TradeHub: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var chosenTab: String?
    @State private var board: TradeBoard?
    @State private var answered = 0
    @State private var position: Position?
    @State private var forSaleOnly = false
    @State private var marketSort: TradeColumn? = .overall
    @State private var marketAscending = false
    @State private var showingPicks = false
    @State private var mineSort: TradeColumn?
    @State private var mineAscending = false

    var body: some View {
        List {
            if let game = store.career {
                if !game.tradeWindowOpen {
                    Text("The trade window is closed.")
                } else {
                    let inbox = game.availableTradeCalls
                    let tab = chosenTab ?? (inbox.isEmpty ? "trade-tab-market" : "trade-tab-offers")
                    Section {
                        TradeDeskFigures(game: game, club: club, offers: inbox.count)
                        TradeChipStrip(chips: [TradeChip(id: "trade-tab-offers", title: "Offers (\(inbox.count))", spoken: "Offers", value: String(inbox.count)),
                                               TradeChip(id: "trade-tab-market", title: "Market", spoken: "Market"),
                                               TradeChip(id: "trade-tab-mine", title: "My assets", spoken: "My assets"),
                                               TradeChip(id: "trade-tab-clubs", title: "Clubs", spoken: "Clubs")],
                                       selection: Binding(get: { tab }, set: { chosenTab = $0 }))
                            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    }
                    TradeArrivals(game: game, club: club)
                    switch tab {
                    case "trade-tab-offers": offers(game, inbox)
                    case "trade-tab-mine": mine(game)
                    case "trade-tab-clubs": clubs(game)
                    default: market(game)
                    }
                }
            }
        }
        .navigationTitle("Trade desk")
        .task(id: store.career?.tradeBoardKey ?? 0) {
            guard let game = store.career, game.tradeWindowOpen else { return }
            let asked = game.tradeBoardKey, observer = club
            let found = await Task.detached(priority: .userInitiated) { () -> TradeBoard in
                var targets: [TradeTarget] = []
                for place in Position.allCases { targets += game.tradeTargets(at: place) }
                return TradeBoard(market: TradeRow.market(game, targets: targets, observer: observer),
                                  partners: game.tradePartnerLines(), interest: game.tradeMarketInterest())
            }.value
            board = found
            answered = asked
        }
    }

    private func ready(_ game: Career) -> TradeBoard? { answered == game.tradeBoardKey ? board : nil }

    private func waiting(_ text: String) -> some View {
        Section {
            HStack(spacing: 10) {
                ProgressView()
                Text(text).foregroundStyle(Color.secondary)
            }
        }
    }

    @ViewBuilder private func offers(_ game: Career, _ inbox: [TradeProposal]) -> some View {
        if inbox.isEmpty {
            Section("Incoming offers") {
                Text("No clubs have sent a trade offer.").foregroundStyle(Color.secondary)
            }
        }
        ForEach(inbox) { trade in
            IncomingOffer(game: game, club: club, trade: trade)
        }
    }

    @ViewBuilder private func market(_ game: Career) -> some View {
        Section {
            Picker("Position", selection: $position) {
                Text("All positions").tag(Optional<Position>.none)
                ForEach(Position.allCases) { Text($0.rawValue).tag(Optional($0)) }
            }
            .accessibilityIdentifier("trade-market-position")
            Toggle("For sale only", isOn: $forSaleOnly)
                .accessibilityIdentifier("trade-market-for-sale")
        }
        if let board = ready(game) {
            let place = position, listedOnly = forSaleOnly
            let shown = board.market.filter { row in
                if let place, row.athlete.position != place { return false }
                return !listedOnly || row.status == .forSale
            }
            let rows = TradeRow.sorted(shown, by: marketSort, ascending: marketAscending)
            Section {
                ForEach(rows) { row in
                    NavigationLink {
                        TradeProposalRoom(club: club, partner: row.club,
                                          receiving: TradeAssets(players: [row.id]), asksOnOpen: true)
                    } label: {
                        TradeRowView(row: row, sort: marketSort, column: .ask)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: row.spokenLabel))
                            .accessibilityValue(Text(verbatim: row.spokenValue(.ask)))
                    }
                    .accessibilityIdentifier("trade-target-\(row.id)")
                }
            } header: {
                TradeRowHeader(sort: $marketSort, ascending: $marketAscending, column: .ask).padding(.trailing, 18)
            } footer: {
                Text(verbatim: "\(rows.count) players under contract. Overall is your staff’s read. Ask is the club’s price in draft picks: R2 is a second-round pick, 2×R1 is two firsts. Core starters cost a premium, and a club will not trade its franchise quarterback. Open a player to see what it would take.")
            }
        } else {
            waiting("Pricing every rival player")
        }
    }

    @ViewBuilder private func mine(_ game: Career) -> some View {
        Section {
            Picker("Asset type", selection: $showingPicks) {
                Text("Players").tag(false)
                Text("Picks").tag(true)
            }.pickerStyle(.segmented)
        } footer: {
            Text("Best is the most any club thinks he is worth, in draft picks. Choose one to see every club’s offer.")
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
        } else if let board = ready(game) {
            let interest = board.interest
            let rows = TradeRow.sorted(TradeRow.roster(game, owner: club, observer: club, value: { interest[$0.id]?.value },
                                                       text: { $0.map { game.pickEquivalent($0) } ?? "–" }),
                                       by: mineSort, ascending: mineAscending)
            Section {
                ForEach(rows) { row in
                    NavigationLink {
                        ShopOffersRoom(club: club, assets: TradeAssets(players: [row.id]))
                    } label: {
                        TradeRowView(row: row, sort: mineSort, column: .best)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: row.spokenLabel))
                            .accessibilityValue(Text(verbatim: row.spokenValue(.best)))
                    }
                    .accessibilityIdentifier("shop-player-\(row.id)")
                }
            } header: {
                TradeRowHeader(sort: $mineSort, ascending: $mineAscending, column: .best, identifier: "trade-mine-sort")
                    .padding(.trailing, 18)
            }
        } else {
            waiting("Asking every club about your players")
        }
    }

    @ViewBuilder private func clubs(_ game: Career) -> some View {
        if let board = ready(game) {
            Section {
                ForEach(board.partners) { line in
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
            waiting("Reading every roster")
        }
    }

    private func weakest(_ line: TradePartnerLine) -> String {
        guard let position = line.weakest, let read = line.weakestRead else { return "–" }
        return "\(position.rawValue) \(read)"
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

/// One club's call: both sides as tables, both clubs' books, and the three answers.
private struct IncomingOffer: View {
    @EnvironmentObject var store: FrontOffice
    let game: Career
    let club: Int
    let trade: TradeProposal

    var body: some View {
        let values = game.tradeValues(trade, for: trade.buyer)
        Section {
            if let reason = trade.reason { Text(reason).font(.subheadline) }
            TradeSideTable(title: "You send", game: game, observer: club, owner: club, assets: trade.wanted,
                           values: values, total: values?.wanted)
            TradeSideTable(title: "You receive", game: game, observer: club, owner: trade.buyer, assets: trade.offered,
                           values: values, total: values?.offered)
            TradeBooksTable(game: game, books: game.tradeBooks(trade))
            TradeContractTable(game: game, club: club, partner: trade.buyer, sending: trade.wanted, receiving: trade.offered)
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

/// One side of a finished offer: a heading, every asset as a table row, and the side's total.
private struct TradeSideTable: View {
    let title: String
    let game: Career
    let observer, owner: Int
    let assets: TradeAssets
    let values: TradeValues?
    let total: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(verbatim: title).font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
                Spacer()
                if let total { Text(verbatim: "Value " + points(total)).font(.caption.weight(.semibold)).monospacedDigit() }
            }
            if assets.empty {
                Text("Nothing").foregroundStyle(Color.secondary)
            } else {
                TradeAssetList(game: game, observer: observer, owner: owner, assets: assets, values: values)
            }
        }
    }
}

// MARK: - Shop a player or pick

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
                if game.tradeAssetNames(assets, owner: club, observer: club).isEmpty {
                    Text("This asset has left your club.")
                } else {
                    Section {
                        TradeAssetList(game: game, observer: club, owner: club, assets: assets)
                        Picker("Ask for", selection: $wanting) {
                            Text("Draft picks only").tag(Optional<Position>.none)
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
                    VStack(alignment: .leading, spacing: 6) {
                        Text(game.clubs[offer.club].name).font(.headline).foregroundStyle(Color.primary)
                        TradeAssetList(game: game, observer: club, owner: offer.club, assets: offer.proposal.wanted)
                        FigureStrip(items: [(label: "Worth to you", value: game.pickEquivalent(offer.returnValue)),
                                            (label: "Points", value: points(offer.returnValue)),
                                            (label: "Their value of yours", value: points(offer.theirValue))])
                        if let waived = game.tradeRoomReleases(offer.proposal), !waived.isEmpty {
                            Text(verbatim: "Waives \(waived.map { "\($0.position.rawValue) \($0.name)" }.joined(separator: ", ")) to make room.")
                                .font(.caption).foregroundStyle(Color.secondary)
                        }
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

// MARK: - Trade table

/// One deal with one club on one screen. The partner's verdict stays on top and the actions stay at the bottom,
/// while the deal and both rosters switch in place, so every tick on a roster shows its effect at once.
struct TradeProposalRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club, partner: Int
    private let draftDay: Bool
    private let asksOnOpen: Bool
    @State private var sending: TradeAssets
    @State private var receiving: TradeAssets
    @State private var answer: TradeCounter?
    @State private var asked = false
    @State private var pane: String
    @State private var choosingPlayers = true
    @State private var position: Position?
    @State private var sort: TradeColumn?
    @State private var ascending = false
    @State private var prices: [Int: Int] = [:]
    @State private var opened: Athlete?

    init(club: Int, partner: Int, sending: TradeAssets = TradeAssets(), receiving: TradeAssets = TradeAssets(),
         draftDay: Bool = false, asksOnOpen: Bool = false) {
        self.club = club
        self.partner = partner
        self.draftDay = draftDay
        self.asksOnOpen = asksOnOpen
        _sending = State(initialValue: sending)
        _receiving = State(initialValue: receiving)
        _pane = State(initialValue: sending.empty && receiving.empty ? "trade-receiving" : "trade-pane-deal")
    }

    private func proposal(_ game: Career) -> TradeProposal {
        TradeProposal(id: 0, buyer: club, seller: partner, offered: sending, wanted: receiving, year: game.year, week: game.week)
    }

    private func open(_ game: Career) -> Bool { game.clubs.indices.contains(partner) && game.tradeWindowOpen }

    var body: some View {
        List {
            if let game = store.career, game.clubs.indices.contains(partner) {
                if !game.tradeWindowOpen {
                    Text("The trade window is closed.")
                } else {
                    switch pane {
                    case "trade-sending": roster(game, owner: club)
                    case "trade-receiving": roster(game, owner: partner)
                    default: deal(game)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(store.career.flatMap { $0.clubs.indices.contains(partner) ? $0.clubs[partner].name : nil } ?? "Trade")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let game = store.career, open(game) { top(game) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let game = store.career, open(game) { actions(game) }
        }
        .onChange(of: sending) { _, _ in answer = nil }
        .onChange(of: receiving) { _, _ in answer = nil }
        .onAppear {
            if asksOnOpen, !asked, let game = store.career {
                asked = true
                answer = game.tradeCounter(to: proposal(game))
            }
        }
        .task(id: store.career?.tradeBoardKey ?? 0) {
            guard let game = store.career, game.clubs.indices.contains(partner) else { return }
            let mine = club, theirs = partner
            let found = await Task.detached(priority: .userInitiated) { () -> [Int: Int] in
                var values: [Int: Int] = [:]
                for owner in [mine, theirs] {
                    for player in game.clubs[owner].players {
                        if let value = game.tradeValue(ofPlayer: player.id, from: owner, for: theirs) { values[player.id] = value }
                    }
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

    // The verdict and the three panes, always in reach.
    private func top(_ game: Career) -> some View {
        let offer = proposal(game)
        let name = game.clubs[partner].name
        return VStack(alignment: .leading, spacing: 8) {
            TradeVerdict(game: game, offer: offer)
            TradeChipStrip(chips: [TradeChip(id: "trade-pane-deal", title: "Deal", spoken: "Deal"),
                                   TradeChip(id: "trade-sending", title: "You send (\(count(sending)))", spoken: "Send",
                                             value: names(sending, owner: club, in: game)),
                                   TradeChip(id: "trade-receiving", title: "\(name) (\(count(receiving)))", spoken: "Receive",
                                             value: names(receiving, owner: partner, in: game))],
                           selection: $pane)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.bar)
    }

    private func actions(_ game: Career) -> some View {
        let offer = proposal(game)
        let review: TradeAssessment? = (sending.empty || receiving.empty) ? nil : (try? game.assess(offer))
        return HStack(spacing: 10) {
            if !sending.empty || !receiving.empty {
                Button {
                    answer = game.tradeCounter(to: offer)
                    pane = "trade-pane-deal"
                } label: {
                    Text(review?.acceptable == true ? "Ask for more" : "What would it take?")
                        .fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("trade-what-would-it-take")
            } else {
                Text("Tick players or picks on either roster to start.").font(.subheadline).foregroundStyle(Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            if review?.acceptable == true {
                Button {
                    store.edit { try $0.submitTrade(offer) }
                    sending = TradeAssets()
                    receiving = TradeAssets()
                    pane = "trade-pane-deal"
                } label: {
                    Text("Complete trade").fontWeight(.bold).prominentLabel().frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.busy)
                .accessibilityIdentifier("trade-complete")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: Deal pane

    @ViewBuilder private func deal(_ game: Career) -> some View {
        let offer = proposal(game)
        let values = game.tradeValues(offer, for: partner)
        let slots = game.tradeArrivalSlots(offer, for: club)
        let name = game.clubs[partner].name
        if let answer {
            Section {
                TradeAnswerRows(game: game, club: club, current: offer, answer: answer) { deal in
                    sending = deal.offered
                    receiving = deal.wanted
                }
            } header: {
                Text("\(name)’s answer")
            }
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
            if sending.empty {
                Text("Nothing yet. Open You send to tick your players or picks.").foregroundStyle(Color.secondary)
            }
            TradeSideRows(game: game, observer: club, owner: club, assets: $sending, values: values, slots: [:])
        } header: {
            TradeSideHeader(title: "You send", valueTitle: "Value to \(name)")
        }
        Section {
            if receiving.empty {
                Text("Nothing yet. Open \(name) to tick its players or picks.").foregroundStyle(Color.secondary)
            }
            TradeSideRows(game: game, observer: club, owner: partner, assets: $receiving, values: values, slots: slots)
        } header: {
            TradeSideHeader(title: "You receive", valueTitle: "Value to \(name)")
        }
        if !sending.empty, !receiving.empty, let quote = game.tradeQuote(offer) {
            Section {
                FigureTable(columns: ["Value to \(name)", "Points", "Picks"],
                            rows: quote.price.rows.map { [$0.label, points($0.value), game.pickEquivalent(abs($0.value))] })
                    .accessibilityIdentifier("trade-price")
            } header: {
                Text("How \(name) prices it")
            }
        }
        if !sending.empty || !receiving.empty {
            let books = game.tradeBooks(offer)
            Section {
                TradeBooksTable(game: game, books: books)
                ForEach(books) { side in
                    if !side.waived.isEmpty {
                        Text(verbatim: "\(game.clubs[side.club].name) waives \(side.waived.map { "\($0.position.rawValue) \($0.name)" }.joined(separator: ", ")) to make room.")
                            .font(.subheadline)
                    }
                }
                TradeContractTable(game: game, club: club, partner: partner, sending: sending, receiving: receiving)
                TradeImpactDetail(lines: game.tradeImpact(offer, for: club))
            } header: {
                Text("Cap and roster")
            } footer: {
                Text("A traded contract moves whole to the new club. A trade leaves no dead money.")
            }
        }
    }

    // MARK: Roster panes

    private func assets(_ owner: Int) -> TradeAssets { owner == club ? sending : receiving }

    private func toggle(player id: Int, owner: Int) {
        if owner == club {
            if sending.players.contains(id) { sending.players.removeAll { $0 == id } } else { sending.players.append(id) }
        } else {
            if receiving.players.contains(id) { receiving.players.removeAll { $0 == id } } else { receiving.players.append(id) }
        }
    }

    private func toggle(pick id: Int, owner: Int) {
        if owner == club {
            if sending.picks.contains(id) { sending.picks.removeAll { $0 == id } } else { sending.picks.append(id) }
        } else {
            if receiving.picks.contains(id) { receiving.picks.removeAll { $0 == id } } else { receiving.picks.append(id) }
        }
    }

    @ViewBuilder private func roster(_ game: Career, owner: Int) -> some View {
        let name = game.clubs[partner].name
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
            Text("Value is what \(name) thinks each asset is worth." + (owner == club ? "" : " Overall is your staff’s read."))
        }
        if choosingPlayers {
            let known = prices
            let rows = TradeRow.sorted(TradeRow.roster(game, owner: owner, observer: club, position: position,
                                                       value: { known[$0.id] }),
                                       by: sort, ascending: ascending)
            Section {
                ForEach(rows) { row in playerRow(row, owner: owner) }
            } header: {
                TradeRowHeader(sort: $sort, ascending: $ascending, column: .value, identifier: "trade-roster-sort")
                    .padding(.leading, 30).padding(.trailing, 36)
            }
        } else {
            let offer = proposal(game)
            Section {
                ForEach(game.availablePicks(owner)) { pick in pickRow(pick, offer, game, owner: owner) }
            }
        }
    }

    private func playerRow(_ row: TradeRow, owner: Int) -> some View {
        let selected = assets(owner).players.contains(row.id)
        return HStack(spacing: 6) {
            Button { toggle(player: row.id, owner: owner) } label: {
                HStack(spacing: 6) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                        .frame(width: 24)
                    TradeRowView(row: row, sort: sort, column: .value)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("trade-player-\(row.id)")
            .accessibilityLabel(Text(verbatim: row.spokenLabel))
            .accessibilityValue(Text(verbatim: row.spokenValue(.value)))
            .accessibilityAddTraits(selected ? .isSelected : [])
            Button { opened = row.athlete } label: {
                Image(systemName: "info.circle").frame(width: 30, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text("Open \(row.athlete.name)’s file"))
            .accessibilityIdentifier("trade-player-file-\(row.id)")
        }
    }

    private func pickRow(_ pick: PickRight, _ trade: TradeProposal, _ game: Career, owner: Int) -> some View {
        let selected = assets(owner).picks.contains(pick.id)
        let worth = game.tradeValue(ofPick: pick, in: trade)
        return Button { toggle(pick: pick.id, owner: owner) } label: {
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
                Text(verbatim: points(worth)).monospacedDigit().foregroundStyle(Color.primary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("trade-pick-\(pick.id)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func count(_ assets: TradeAssets) -> Int { assets.players.count + assets.picks.count }

    private func names(_ assets: TradeAssets, owner: Int, in game: Career) -> String {
        let all = game.tradeAssetNames(assets, owner: owner, observer: club)
        return all.isEmpty ? "Nothing selected" : all.joined(separator: ", ")
    }
}

/// The key number of a deal, pinned above everything: the partner's answer as a verdict, how far apart the two
/// sides are in draft picks, and a bar of the offer against the asking price.
private struct TradeVerdict: View {
    let game: Career
    let offer: TradeProposal

    var body: some View {
        let partner = game.clubs[offer.seller].name
        if offer.offered.empty || offer.wanted.empty {
            VStack(alignment: .leading, spacing: 2) {
                Text("No proposal yet").font(.headline)
                Text(offer.offered.empty && offer.wanted.empty
                     ? "Tick assets on either roster, then ask \(partner) what it would take."
                     : "Ask \(partner) what it would take, or fill in the other side yourself.")
                    .font(.subheadline).foregroundStyle(Color.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("trade-meter")
        } else if let review = try? game.assess(offer, ignoringLimits: true), review.offLimits {
            Label(review.reason, systemImage: "lock.fill")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("trade-meter")
        } else if let quote = game.tradeQuote(offer) {
            let price = quote.price
            let met = price.shortfall == 0
            let over = price.values.offered - price.asking
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(met ? (quote.blocker == nil ? "\(partner) accepts" : "\(partner) agrees on price")
                              : "Short by \(game.pickTerms(price.shortfall))",
                          systemImage: met ? "checkmark.circle.fill" : "arrow.up.circle")
                        .font(.headline)
                    if let blocker = quote.blocker {
                        Label(blocker, systemImage: "exclamationmark.triangle.fill").font(.subheadline.weight(.semibold))
                    }
                    Text(verbatim: "Offer \(points(price.values.offered)) · Ask \(points(price.asking))"
                         + (met ? (over > 0 ? " · Over by \(game.pickTerms(over))" : "") : " · Gap \(points(price.shortfall))"))
                        .font(.subheadline).monospacedDigit().foregroundStyle(Color.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("trade-meter")
                ProgressView(value: fraction(price))
                    .tint(met ? Color.green : Color.orange)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let review = try? game.assess(offer) {
            Label(review.reason, systemImage: "exclamationmark.triangle")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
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

/// The assets on one side of a deal, one row each: position and name, overall, age, cap hit, years left, the
/// partner's value and a remove button.
private struct TradeSideRows: View {
    let game: Career
    let observer, owner: Int
    @Binding var assets: TradeAssets
    let values: TradeValues?
    let slots: [Int: String]

    var body: some View {
        let rows = TradeRow.roster(game, owner: owner, observer: observer, only: assets.players,
                                   value: { values?.players[$0.id] })
        let picks = game.availablePicks(owner).filter { assets.picks.contains($0.id) }
        if !rows.isEmpty {
            HStack(spacing: 4) {
                TradeRowHeader(sort: .constant(nil), ascending: .constant(false), column: .value, identifier: "trade-side-sort")
                    .allowsHitTesting(false)
                Color.clear.frame(width: 32, height: 1)
            }
            .accessibilityHidden(true)
        }
        ForEach(rows) { row in
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 1) {
                    TradeRowView(row: row, sort: nil, column: .value)
                    if let slot = slots[row.id] {
                        Text(verbatim: "Enters your depth chart at \(slot)").font(.caption2).foregroundStyle(Color.secondary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: row.spokenLabel))
                .accessibilityValue(Text(verbatim: row.spokenValue(.value)))
                remove("Remove \(row.athlete.name)") { assets.players.removeAll { $0 == row.id } }
            }
        }
        ForEach(picks) { pick in
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Pick · " + game.tradeOfferPickLabel(pick)).font(.subheadline.weight(.semibold))
                    if let quote = game.knownDraftSlot(pick) {
                        Text(verbatim: quote.terms).font(.caption).foregroundStyle(Color.secondary)
                    }
                }
                Spacer(minLength: 4)
                Text(verbatim: points(values?.picks[pick.id])).font(.caption).monospacedDigit()
                    .frame(minWidth: 52, alignment: .trailing)
                remove("Remove \(game.pickLabel(pick))") { assets.picks.removeAll { $0 == pick.id } }
            }
        }
        if rows.count + picks.count > 1 {
            let total = rows.compactMap { values?.players[$0.id] }.reduce(0, +) + picks.compactMap { values?.picks[$0.id] }.reduce(0, +)
            LabeledContent("Total", value: "\(points(total)) · \(game.pickEquivalent(total))").fontWeight(.semibold)
        }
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

/// What the club said, and the package it named, as table rows the GM can take in one tap.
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
                TradeSideTable(title: "You add", game: game, observer: club, owner: deal.buyer, assets: added,
                               values: values, total: nil)
            }
            if !given.empty {
                TradeSideTable(title: "They add", game: game, observer: club, owner: deal.seller, assets: given,
                               values: values, total: nil)
            }
            Button("Use this package") { use(deal) }
                .accessibilityIdentifier("trade-use-package")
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
            return ["\(way) · \(player.position.rawValue) \(player.name)", money(deal.current), String(years), money(guaranteed)]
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
