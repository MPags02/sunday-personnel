import Combine
import SwiftUI

// The trade screens (#466, restyled in #488). The desk opens on the club's own figures and four tables: offers,
// every rival player with his club's price and status, the GM's own assets with the league's best value, and
// every club. A deal is built on one screen: the partner's verdict stays on top as a card, the actions stay at
// the bottom, and the deal and both rosters switch in place. One row shows a player everywhere: face, name,
// position, overall, age, cap hit and years, with the price or the partner's value in draft picks under it.
/// "Copperwings’" for a name that ends in s, "Rooks’"; "Big Bend’s" otherwise (#531).
func possessive(_ name: String) -> String { name.hasSuffix("s") ? name + "’" : name + "’s" }

// Rival players show by the GM staff's read; trade values are the partner's opinion.

private func points(_ value: Int?) -> String { value.map { $0.formatted() } ?? "–" }

/// "D. Whitlock" for "Dario Whitlock", so a name fits beside five figures.
private func shortName(_ name: String) -> String {
    let parts = name.split(separator: " ")
    guard parts.count > 1, let initial = parts[0].first else { return name }
    return "\(initial). " + parts.dropFirst().joined(separator: " ")
}

/// A small caps heading inside a card.
private struct TradeCaps: View {
    let text: String
    var body: some View {
        Text(verbatim: text.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A club's overall for a player at table size: a filled chip for a known rating, a dashed outline for a read.
private struct TradeRating: View {
    let range: String

    var body: some View {
        let tier = Int(range).map(RatingTier.init(overall:))
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Text(verbatim: range.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}"))
            .font(.caption.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(tier?.ink ?? Color.primary)
            .padding(.horizontal, 4).padding(.vertical, 2)
            .background {
                if let tier { shape.fill(tier.fill) }
                else { shape.strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 2])) }
            }
    }
}

/// A draft pick as a row: its round in a badge, its label, and the table's value for it.
private struct TradePickLine: View {
    let game: Career
    let pick: PickRight
    let value: String

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: "R\(pick.round)").font(.caption2.weight(.bold)).monospacedDigit()
                .foregroundStyle(Color.primary)
                .frame(width: 30, height: 30)
                .background(Color(uiColor: .tertiarySystemFill), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: game.tradeOfferPickLabel(pick)).font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary).lineLimit(2).minimumScaleFactor(0.8)
                if let quote = game.knownDraftSlot(pick) {
                    Text(verbatim: quote.terms).font(.caption2).foregroundStyle(Color.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Text(verbatim: value).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Color.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A club's name beside its crest, as the heading of a card.
private struct TradeClubHeading: View {
    let game: Career
    let club: Int
    var trailing = ""

    var body: some View {
        HStack(spacing: 8) {
            ClubCrest(club: club).frame(width: 26, height: 26)
            Text(verbatim: game.clubs[club].name).font(.system(.subheadline, design: .serif).bold())
                .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            if !trailing.isEmpty {
                Text(verbatim: trailing).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(Color.primary)
            }
        }
        .textCase(nil)
    }
}

/// The reserves a rival lets go to take the GM's players: "Waives CB Sam Hart to make room."
private func waiverNote(_ lead: String, _ waived: [Athlete]) -> String {
    let names = waived.map { $0.position.rawValue + " " + $0.name }
    return lead + " " + names.joined(separator: ", ") + " to make room."
}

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

    /// The sheet that asks before a trade goes through (#535): both sides by name and each club's books after.
    func tradeConfirmation(_ trade: TradeProposal, club: Int, partner: Int, receiving: TradeAssets, sending: TradeAssets,
                           title: String, confirm: String, keep: String, action: @escaping () -> Void) -> MoveConfirmation {
        var figures: [(label: String, value: String)] = []
        if let books = tradeBooks(trade).first(where: { $0.club == club }) {
            figures.append((label: "Your cap room after", value: money(books.roomAfter)))
            figures.append((label: "Your roster after", value: "\(books.rosterAfter)/\(books.rosterLimit)"))
            if !books.waived.isEmpty {
                figures.append((label: "Waived to make room", value: books.waived.map { nameWithOverall($0, observer: club) }.joined(separator: ", ")))
            }
        }
        return MoveConfirmation(
            title: title,
            summary: "The trade with \(clubs[partner].name) is final once you confirm. Players and picks change clubs right away.",
            figures: figures,
            lists: [(heading: "You get", lines: tradeAssetNames(receiving, owner: partner, observer: club)),
                    (heading: "You send", lines: tradeAssetNames(sending, owner: club, observer: club))],
            confirm: confirm, keep: keep, action: action)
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

    /// The figures every row shows as columns. The table's price or value sits on the row's second line.
    static let figures: [TradeColumn] = [.overall, .age, .capHit, .years]

    var width: CGFloat {
        switch self {
        case .overall: 44
        case .age: 22
        case .capHit: 48
        case .years: 18
        case .value: 0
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
    let portrait: PlayerPortrait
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

    /// The row's second line: his status, then the table's price or value when it has one.
    func note(_ column: TradeValueColumn) -> String {
        valueText.isEmpty ? detail : "\(detail) · \(column.title) \(valueText)"
    }

    func spokenValue(_ column: TradeValueColumn) -> String {
        TradeColumn.allCases.map { "\($0.title(column.name)) \(text($0))" }.joined(separator: ", ")
    }

    /// A club's players under contract in depth chart order, each with the value the table is about.
    static func roster(_ game: Career, owner: Int, observer: Int, position: Position? = nil, only: [Int]? = nil,
                          value: (Athlete) -> Int?, text: ((Int?) -> String)? = nil) -> [TradeRow] {
        var rows: [TradeRow] = []
        let name = game.clubs[owner].name
        let worded: (Int?) -> String = text ?? { $0.map { game.pickEquivalent($0) } ?? "" }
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
                rows.append(TradeRow(athlete: player, club: owner,
                                     portrait: PlayerPortrait(career: game.id, player: player.id, affiliation: name),
                                     status: status, line: game.marketLine(for: player, observer: observer),
                                     detail: notes.joined(separator: " · "), capHit: deal.current,
                                     years: deal.years + (agreed?.years ?? 0), value: worth, valueText: worded(worth),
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
            rows.append(TradeRow(athlete: target.player, club: target.club,
                                 portrait: PlayerPortrait(career: game.id, player: target.player.id,
                                                          affiliation: game.clubs[target.club].name),
                                 status: target.availability,
                                 line: game.marketLine(for: target.player, observer: observer),
                                 detail: notes.joined(separator: " · "), capHit: target.capHit, years: target.years,
                                 value: target.asking,
                                 valueText: game.pickEquivalent(target.asking),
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

    private func sorter(_ figure: TradeColumn) -> some View {
        let sorted = figure == sort
        return Button {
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
            .frame(width: figure == .value ? nil : figure.width * scale, alignment: .trailing)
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

    var body: some View {
        HStack(spacing: 4) {
            Button { sort = nil } label: {
                Text("Player").frame(minHeight: 32, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.secondary)
            .accessibilityLabel(Text("Sort by depth chart"))
            sorter(.value).padding(.leading, 8)
            Spacer(minLength: 0)
            Text("Pos").foregroundStyle(Color.secondary).frame(width: 30 * scale, alignment: .leading)
                .accessibilityHidden(true)
            ForEach(TradeColumn.figures) { figure in sorter(figure) }
        }
        .font(.caption)
        .textCase(nil)
    }
}

/// One player as a table row: face, name, position, overall, age, cap hit and years, with his status and the
/// table's price or value on a second line. At large text sizes the figures stack as lines.
private struct TradeRowView: View {
    let row: TradeRow
    let sort: TradeColumn?
    let column: TradeValueColumn
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var typeSize

    private var face: some View {
        PlayerPortraitView(portrait: row.portrait).frame(width: 30, height: 33)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    private func figure(_ column: TradeColumn) -> some View {
        Text(verbatim: row.text(column))
            .font(.caption.weight(column == sort ? .bold : .regular)).monospacedDigit()
            .foregroundStyle(Color.primary)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: column.width * scale, alignment: .trailing)
    }

    var body: some View {
        if typeSize < .xxLarge {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    face
                    Text(verbatim: shortName(row.athlete.name)).font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.75)
                        .opensPlayerFile(.athlete(row.athlete))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: row.athlete.position.rawValue).font(.caption.weight(.bold))
                        .foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: 30 * scale, alignment: .leading)
                    TradeRating(range: row.line.range).frame(width: TradeColumn.overall.width * scale, alignment: .trailing)
                    figure(.age)
                    figure(.capHit)
                    figure(.years)
                }
                Text(verbatim: row.note(column)).font(.caption2.weight(sort == .value ? .bold : .regular)).monospacedDigit()
                    .foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.leading, 34)
            }
        } else {
            HStack(alignment: .top, spacing: 8) {
                face
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: row.line.player).font(.headline).foregroundStyle(Color.primary)
                        .opensPlayerFile(.athlete(row.athlete))
                    Text(verbatim: row.detail).font(.subheadline).foregroundStyle(Color.secondary)
                    Text(verbatim: TradeColumn.allCases.map { "\($0.short(column.title)) \(row.text($0))" }.joined(separator: "\u{00A0}· "))
                        .font(.subheadline).foregroundStyle(Color.primary)
                }
            }
        }
    }
}

/// The players and picks on one side of a deal as a table: every player with his position, overall, age, cap
/// hit and years left in the row, and the partner's value in draft picks when the table has one.
private struct TradeAssetList: View {
    let game: Career
    let observer, owner: Int
    let assets: TradeAssets
    var values: TradeValues? = nil

    var body: some View {
        let rows = TradeRow.roster(game, owner: owner, observer: observer, only: assets.players,
                                   value: { values?.players[$0.id] })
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
                TradePickLine(game: game, pick: pick, value: game.pickEquivalent(worth))
            }
        }
    }
}

/// One position, or all of them, as chips that scroll sideways.
private struct TradePositionChips: View {
    @Binding var selection: Position?
    var includesAll = true

    private func chip(_ title: String, _ place: Position?) -> some View {
        let selected = place == selection
        return Button { selection = place } label: {
            Text(verbatim: title).font(.subheadline.weight(.semibold)).lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .foregroundStyle(selected ? Color(uiColor: .systemBackground) : Color.primary)
                .background(selected ? Color.primary : Color(uiColor: .tertiarySystemFill), in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(verbatim: place == nil ? "All positions" : title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("trade-position-\(place?.rawValue ?? "all")")
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if includesAll { chip("All", nil) }
                ForEach(Position.allCases) { place in chip(place.rawValue, place) }
            }
            .padding(.horizontal, 12)
        }
        .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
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
                    Section {
                        Text("The trade window is closed.").font(.headline)
                        // Say when it reopens, so the screen is not a dead end (#522).
                        Text(game.market?.phase == .season
                             ? "The trade deadline has passed. Trading reopens after the season, when the retention period opens."
                             : "Trading reopens when you open the retention period.")
                            .font(.subheadline).foregroundStyle(Color.secondary)
                    }
                } else {
                    let inbox = game.availableTradeCalls
                    let tab = chosenTab ?? (inbox.isEmpty ? "trade-tab-market" : "trade-tab-offers")
                    Section {
                        TradeDeskFigures(game: game, club: club, offers: inbox.count)
                        TradeChipStrip(chips: [TradeChip(id: "trade-tab-offers", title: "Offers (\(inbox.count))", spoken: "Offers", value: String(inbox.count)),
                                               TradeChip(id: "trade-tab-market", title: "Market", spoken: "Market"),
                                               TradeChip(id: "trade-tab-mine", title: "Shop", spoken: "Shop my players and picks"),
                                               TradeChip(id: "trade-tab-clubs", title: "Clubs", spoken: "Clubs")],
                                       selection: Binding(get: { tab }, set: { chosenTab = $0 }))
                            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 0))
                            .listRowBackground(Color.clear)
                    }
                    .listRowSeparator(.hidden)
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
        .navigationTitle("Trade desk").playerFiles()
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
            TradePositionChips(selection: $position)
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
                Text(verbatim: "\(rows.count) players. Overall is your staff’s read. Ask is the club’s price in draft picks: R2 is a second-round pick, 2×R1 is two firsts. Every player has a price. A franchise quarterback costs three times his value.")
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
            Text("Best is the most any club thinks he is worth, in draft picks. Tap one to ask every club for an offer.")
        }
        if showingPicks {
            Section {
                ForEach(game.availablePicks(club)) { pick in
                    NavigationLink {
                        ShopOffersRoom(club: club, assets: TradeAssets(picks: [pick.id]))
                    } label: {
                        TradePickLine(game: game, pick: pick, value: game.pickEquivalent(Int(game.expectedPickValue(pick))))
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
                        HStack(spacing: 10) {
                            ClubCrest(club: line.club).frame(width: 34, height: 34)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(game.clubs[line.club].name).font(.system(.headline, design: .serif))
                                    .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
                                FigureStrip(items: [(label: "Record", value: line.record),
                                                    (label: "Cap room", value: money(line.capRoom)),
                                                    (label: "Picks", value: String(line.picks)),
                                                    (label: "Need", value: weakest(line))])
                            }
                        }
                    }
                    .accessibilityIdentifier("trade-club-\(line.club)")
                }
            } footer: {
                Text("Need is your staff’s read of the club’s lowest-rated healthy starter.")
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

/// The GM's own position before any trade, on the club's green card: cap room, roster count against the limit,
/// picks in hand and offers waiting.
private struct TradeDeskFigures: View {
    let game: Career
    let club: Int
    let offers: Int

    var body: some View {
        let room = game.market?.capRoom(for: game.clubs[club]) ?? 0
        let figures: [(label: String, value: String)] = [
            (label: "Cap room", value: money(room)),
            (label: "Roster", value: "\(game.clubs[club].players.count)/\(game.tradeRosterLimit)"),
            (label: "Picks", value: String(game.availablePicks(club).count)),
            (label: "Offers", value: String(offers))]
        HStack(alignment: .top, spacing: 8) {
            ForEach(figures.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: figures[index].label.uppercased()).font(.caption2.weight(.bold))
                        .foregroundStyle(Color.white.opacity(0.78))
                    Text(verbatim: figures[index].value).font(.system(.title3, design: .serif).bold()).monospacedDigit()
                        .foregroundStyle(Color.white).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Palette.clubGreen, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: figures.map { "\($0.label) \($0.value)" }.joined(separator: ", ")))
        .accessibilityIdentifier("trade-desk-figures")
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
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
                        LabeledContent {
                            Text(verbatim: depth.current)
                        } label: {
                            Text(verbatim: game.nameWithOverall(player, observer: club)).opensPlayerFile(.athlete(player))
                        }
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

/// One club's call as a card: what the GM gets, what he sends, both clubs' books and the three answers.
private struct IncomingOffer: View {
    @EnvironmentObject var store: FrontOffice
    let game: Career
    let club: Int
    let trade: TradeProposal
    @State private var pending: MoveConfirmation?

    var body: some View {
        let values = game.tradeValues(trade, for: trade.buyer)
        let partner = game.clubs[trade.buyer].name
        Section {
            if let reason = trade.reason { Text(reason).font(.subheadline) }
            TradeSideTable(title: "You get", game: game, observer: club, owner: trade.buyer, assets: trade.offered,
                           values: values, total: values?.offered)
            TradeSideTable(title: "You send", game: game, observer: club, owner: club, assets: trade.wanted,
                           values: values, total: values?.wanted)
            TradeBooksTable(game: game, books: game.tradeBooks(trade))
            TradeImpactDetail(lines: game.tradeImpact(trade, for: club))
            Button("Accept offer") {
                pending = game.tradeConfirmation(trade, club: club, partner: trade.buyer, receiving: trade.offered,
                                                 sending: trade.wanted, title: "Accept trade", confirm: "Accept the trade",
                                                 keep: "Not yet") {
                    store.edit(done: "Trade made with \(partner)") { try $0.submitTrade(trade) }
                }
            }
                .fontWeight(.semibold)
                .disabled(store.busy)
                .accessibilityIdentifier("trade-offer-accept-\(trade.id)")
                .confirmsMove($pending)
            NavigationLink("Rework this offer") {
                TradeProposalRoom(club: club, partner: trade.buyer, sending: trade.wanted, receiving: trade.offered)
            }
            Button("Decline offer", role: .destructive) {
                pending = MoveConfirmation(
                    title: "Decline offer",
                    summary: "\(partner) takes its offer off the table. You can still build a new proposal with them.",
                    confirm: "Decline the offer", keep: "Keep the offer", destructive: true
                ) {
                    store.edit(done: "Offer from \(partner) declined") { $0.tradeInbox?.removeAll { $0.id == trade.id } }
                }
            }
                .disabled(store.busy)
                .accessibilityIdentifier("trade-offer-decline-\(trade.id)")
        } header: {
            TradeClubHeading(game: game, club: trade.buyer)
        } footer: {
            Text("Values are \(possessive(game.clubs[trade.buyer].name)) opinion of both sides, in draft picks.")
        }
    }
}

/// One side of a finished offer: a heading with the side's total in draft picks, then every asset as a table row.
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
                TradeCaps(text: title)
                Spacer()
                if let total {
                    Text(verbatim: game.pickEquivalent(total)).font(.caption.weight(.bold)).monospacedDigit()
                        .accessibilityLabel(Text(verbatim: "Value \(game.pickTerms(total))"))
                }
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
                    } header: {
                        Text("Shopping")
                    }
                    Section {
                        Picker("Want back", selection: Binding(get: { wanting != nil },
                                                               set: { wanting = $0 ? (wanting ?? Position.allCases[0]) : nil })) {
                            Text("Picks").tag(false)
                            Text("A player").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("shop-ask-for")
                        if wanting != nil { TradePositionChips(selection: $wanting, includesAll: false) }
                    } header: {
                        Text("Want back")
                    } footer: {
                        Text(wanting == nil ? "Every offer comes back as draft picks only."
                             : "Each club leads with its best \(wanting?.rawValue ?? "player") it can move. Picks fill the rest.")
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
        .navigationTitle("Offers").playerFiles().navigationBarTitleDisplayMode(.inline)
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
        if replies.offers.isEmpty {
            Section { Text("No club would make an offer.").foregroundStyle(Color.secondary) }
        }
        ForEach(replies.offers) { offer in
            Section {
                TradeAssetList(game: game, observer: club, owner: offer.club, assets: offer.proposal.wanted)
                if let waived = game.tradeRoomReleases(offer.proposal), !waived.isEmpty {
                    Text(verbatim: waiverNote("Waives", waived)).font(.caption).foregroundStyle(Color.secondary)
                }
                NavigationLink("Open on the trade table") {
                    TradeProposalRoom(club: club, partner: offer.club, sending: offer.proposal.offered,
                                      receiving: offer.proposal.wanted)
                }
                .fontWeight(.semibold)
                .accessibilityIdentifier("shop-offer-\(offer.club)")
            } header: {
                TradeClubHeading(game: game, club: offer.club, trailing: game.pickEquivalent(offer.returnValue))
            }
        }
        if !replies.offers.isEmpty {
            Section {
                Text("Best offer first. The figure beside each club is what its offer is worth to you, in draft picks. Each club would sign its offer as shown.")
                    .font(.footnote).foregroundStyle(Color.secondary)
            }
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


private struct TradeTableRequest: Equatable {
    let career: UUID
    let revision: UUID
    let offer: TradeProposal
}

private struct TradeTableRead {
    let values: TradeValues?
    let quote: TradeQuote?
    let fallback: TradeAssessment?
    let slots: [Int: String]
    let books: [TradeClubBooks]
    let impact: [String]

    var canComplete: Bool {
        quote.map { $0.price.shortfall == 0 && $0.blocker == nil } ?? (fallback?.acceptable == true)
    }
}

private extension LeagueHistoryReader {
    func tradeTableRead(in game: Career, offer: TradeProposal) -> TradeTableRead? {
        guard !Task.isCancelled else { return nil }
        let complete = !offer.offered.empty && !offer.wanted.empty
        let quote = complete ? game.tradeQuote(offer) : nil
        guard !Task.isCancelled else { return nil }
        let fallback = complete && quote == nil ? try? game.assess(offer) : nil
        let values = quote?.price.values ?? game.tradeValues(offer, for: offer.seller)
        guard !Task.isCancelled else { return nil }
        let read = TradeTableRead(values: values, quote: quote, fallback: fallback,
                                  slots: game.tradeArrivalSlots(offer, for: offer.buyer),
                                  books: game.tradeBooks(offer), impact: game.tradeImpact(offer, for: offer.buyer))
        return Task.isCancelled ? nil : read
    }
}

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
    /// The deal the club's answer was about. The answer shows only while the table still holds it.
    @State private var answerSending = TradeAssets()
    @State private var answerReceiving = TradeAssets()
    @State private var made = false
    @State private var pendingTrade: MoveConfirmation?
    @State private var pane: String
    @State private var choosingPlayers = true
    @State private var position: Position?
    @State private var sort: TradeColumn?
    @State private var ascending = false
    @State private var prices: [Int: Int] = [:]
    @State private var revision = UUID()
    @State private var loaded: (request: TradeTableRequest, read: TradeTableRead)?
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

    private func requestedRead(in game: Career) -> TradeTableRequest? {
        guard open(game), !sending.empty || !receiving.empty else { return nil }
        return TradeTableRequest(career: game.id, revision: revision, offer: proposal(game))
    }

    var body: some View {
        let request = store.career.flatMap { requestedRead(in: $0) }
        let read = loaded.flatMap { $0.request == request ? $0.read : nil }
        List {
            if let game = store.career, game.clubs.indices.contains(partner) {
                if !game.tradeWindowOpen {
                    Text("The trade window is closed.")
                } else {
                    switch pane {
                    case "trade-sending": roster(game, owner: club)
                    case "trade-receiving": roster(game, owner: partner)
                    default: deal(game, read: read)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(pane == "trade-pane-deal" ? "Trade table" : (pane == "trade-sending" ? "Add from your club" : "Add from their club")).playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let game = store.career, open(game) {
                if request != nil && read == nil {
                    ProgressView("Pricing this trade…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(uiColor: .systemGroupedBackground))
                } else {
                    top(game, read: read)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let game = store.career, open(game) { actions(game, read: read) }
        }
        .onReceive(store.$career.dropFirst()) { _ in
            revision = UUID()
            loaded = nil
            prices = [:]
        }
        .task(id: request) {
            guard let request, loaded?.request != request, let game = store.career, requestedRead(in: game) == request,
                  let read = await LeagueHistoryReader.shared.tradeTableRead(in: game, offer: request.offer),
                  !Task.isCancelled, let current = store.career, requestedRead(in: current) == request else { return }
            loaded = (request, read)
        }
        .task(id: revision) {
            guard let game = store.career, open(game), game.clubs.indices.contains(club) else { return }
            let mine = club, theirs = partner, requestedRevision = revision
            let worker = Task.detached(priority: .userInitiated) { () -> [Int: Int] in
                var values: [Int: Int] = [:]
                for owner in [mine, theirs] {
                    for player in game.clubs[owner].players {
                        guard !Task.isCancelled else { return [:] }
                        if let value = game.tradeValue(ofPlayer: player.id, from: owner, for: theirs) { values[player.id] = value }
                    }
                }
                return values
            }
            let found = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
            if !Task.isCancelled, revision == requestedRevision { prices = found }
        }
        .sheet(item: $opened) { player in
            NavigationStack {
                AthleteCard(athlete: player, line: store.career?.statistics[player.id])
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { opened = nil } } }
            }
        }
    }

    // The partner's verdict, always on screen.
    private func top(_ game: Career, read: TradeTableRead?) -> some View {
        TradeVerdict(game: game, offer: proposal(game), read: read, made: made)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Color(uiColor: .systemGroupedBackground))
    }

    /// Asks the club what it would take, or what it would add, and puts its package on the table.
    private func ask(_ game: Career, _ offer: TradeProposal) {
        let reply = game.tradeCounter(to: offer)
        let nextSending = reply.proposal?.offered ?? sending
        let nextReceiving = reply.proposal?.wanted ?? receiving
        sending = nextSending
        receiving = nextReceiving
        answerSending = nextSending
        answerReceiving = nextReceiving
        answer = reply
        made = false
    }

    private func barLabel(_ title: LocalizedStringKey, prominent: Bool) -> some View {
        Text(title).fontWeight(prominent ? .bold : .semibold).lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 44)
    }

    // One button moves the deal on: ask what it would take, or make the trade once the price is met.
    private func actions(_ game: Career, read: TradeTableRead?) -> some View {
        let offer = proposal(game)
        return HStack(spacing: 10) {
            if pane != "trade-pane-deal" {
                Button { pane = "trade-pane-deal" } label: { barLabel("Done", prominent: true).prominentLabel() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("trade-pane-deal")
            } else if sending.empty && receiving.empty {
                Text("Add players or picks to start.").font(.subheadline).foregroundStyle(Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else if read?.canComplete == true {
                Button { ask(game, offer) } label: { barLabel("Ask for more", prominent: false) }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("trade-what-would-it-take")
                Button {
                    let name = game.clubs[partner].name
                    pendingTrade = game.tradeConfirmation(offer, club: club, partner: partner, receiving: receiving,
                                                          sending: sending, title: "Make the trade",
                                                          confirm: "Make the trade", keep: "Keep working") {
                        store.edit(done: "Trade made with \(name)") { try $0.submitTrade(offer) }
                        sending = TradeAssets()
                        receiving = TradeAssets()
                        answer = nil
                        made = true
                    }
                } label: { barLabel("Make the trade", prominent: true).prominentLabel() }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.busy)
                    .accessibilityIdentifier("trade-complete")
                    .confirmsMove($pendingTrade)
            } else {
                Button { ask(game, offer) } label: { barLabel("What would it take?", prominent: true).prominentLabel() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!sending.empty && !receiving.empty && read == nil)
                    .accessibilityIdentifier("trade-what-would-it-take")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: Deal pane

    private func addButton(_ identifier: String, _ assets: TradeAssets, owner: Int, in game: Career) -> some View {
        Button {
            made = false
            pane = identifier
        } label: {
            Label("Add player or pick", systemImage: "plus").font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityValue(Text(verbatim: names(assets, owner: owner, in: game)))
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private func deal(_ game: Career, read: TradeTableRead?) -> some View {
        let values = read?.values
        let slots = read?.slots ?? [:]
        let name = game.clubs[partner].name
        if let answer, sending == answerSending, receiving == answerReceiving {
            Section {
                Text(answer.note).font(.subheadline)
                    .accessibilityIdentifier("trade-answer")
            } header: {
                Text("\(possessive(name)) answer")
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
            if receiving.empty { Text("Nothing yet").foregroundStyle(Color.secondary) }
            TradeSideRows(game: game, observer: club, owner: partner, assets: $receiving, values: values, slots: slots)
            addButton("trade-receiving", receiving, owner: partner, in: game)
        } header: {
            TradeSideHeader(title: "You get", total: values.map { game.pickEquivalent($0.wanted) } ?? "")
        }
        Section {
            if sending.empty { Text("Nothing yet").foregroundStyle(Color.secondary) }
            TradeSideRows(game: game, observer: club, owner: club, assets: $sending, values: values, slots: [:])
            addButton("trade-sending", sending, owner: club, in: game)
        } header: {
            TradeSideHeader(title: "You send", total: values.map { game.pickEquivalent($0.offered) } ?? "")
        } footer: {
            Text("Values are \(possessive(name)) opinion of both sides, in draft picks.")
        }
        if let quote = read?.quote {
            Section {
                FigureTable(columns: ["Value to \(name)", "Points", "Picks"],
                            rows: quote.price.rows.map { [$0.label, points($0.value), game.pickEquivalent(abs($0.value))] })
                    .accessibilityIdentifier("trade-price")
            } header: {
                Text("How \(name) prices it")
            }
        }
        if let read {
            Section {
                TradeBooksTable(game: game, books: read.books)
                ForEach(read.books) { side in
                    if !side.waived.isEmpty {
                        Text(verbatim: waiverNote(game.clubs[side.club].name + " waives", side.waived)).font(.subheadline)
                    }
                }
                TradeImpactDetail(lines: read.impact)
            } header: {
                Text("After the trade")
            } footer: {
                Text("The receiving club takes over the remaining contract. Restructured bonus charges stay with the sending club.")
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

    private func tick(_ selected: Bool) -> some View {
        Image(systemName: selected ? "checkmark.circle.fill" : "plus.circle")
            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
            .frame(width: 24)
            .accessibilityHidden(true)
    }

    @ViewBuilder private func roster(_ game: Career, owner: Int) -> some View {
        let name = game.clubs[partner].name
        Section {
            Picker("Asset type", selection: $choosingPlayers) {
                Text("Players").tag(true)
                Text("Picks").tag(false)
            }.pickerStyle(.segmented)
            if choosingPlayers { TradePositionChips(selection: $position) }
        } header: {
            Text(owner == club ? "Your club" : name)
        } footer: {
            Text("Value is what \(name) thinks each one is worth, in draft picks."
                 + (owner == club ? "" : " Overall is your staff’s read.") + " Swipe a player to open his file.")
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
                    .padding(.trailing, 28)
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
        return Button { toggle(player: row.id, owner: owner) } label: {
            HStack(spacing: 4) {
                TradeRowView(row: row, sort: sort, column: .value)
                tick(selected)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("trade-player-\(row.id)")
        .accessibilityLabel(Text(verbatim: row.spokenLabel))
        .accessibilityValue(Text(verbatim: row.spokenValue(.value)))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .swipeActions(edge: .trailing) {
            Button("File") { opened = row.athlete }
                .accessibilityIdentifier("trade-player-file-\(row.id)")
        }
    }

    private func pickRow(_ pick: PickRight, _ trade: TradeProposal, _ game: Career, owner: Int) -> some View {
        let selected = assets(owner).picks.contains(pick.id)
        let worth = game.tradeValue(ofPick: pick, in: trade)
        return Button { toggle(pick: pick.id, owner: owner) } label: {
            HStack(spacing: 4) {
                TradePickLine(game: game, pick: pick, value: game.pickEquivalent(worth))
                tick(selected)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("trade-pick-\(pick.id)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func names(_ assets: TradeAssets, owner: Int, in game: Career) -> String {
        let all = game.tradeAssetNames(assets, owner: owner, observer: club)
        return all.isEmpty ? "Nothing selected" : all.joined(separator: ", ")
    }
}

/// The tone for a deal the partner turns down or cannot take, readable on the club green.

/// The key number of a deal, pinned above everything on the partner's card: its answer as one word, what it gets
/// against what it gives in draft picks, and how far apart the two sides are.
private struct TradeVerdict: View {
    let game: Career
    let offer: TradeProposal
    let read: TradeTableRead?
    var made = false

    private struct Reading {
        var word = ""
        var note = ""
        var spoken = ""
        var good = true
        var get = 0
        var give = 0
    }

    private func reading() -> Reading {
        let partner = game.clubs[offer.seller].name
        if offer.offered.empty || offer.wanted.empty {
            let values = read?.values
            let none = offer.offered.empty && offer.wanted.empty
            let hint = none ? "Add players or picks, then ask \(partner) what it would take."
                : "Ask \(partner) what it would take, or fill in the other side yourself."
            let finished = made && none
            return Reading(word: finished ? "DONE" : "", note: finished ? "Trade made. Add players or picks for another." : hint,
                           spoken: (finished ? "Trade made. " : "") + "No proposal yet. " + hint,
                           good: true, get: values?.offered ?? 0, give: values?.wanted ?? 0)
        }
        if let quote = read?.quote {
            let price = quote.price
            let met = price.shortfall == 0
            let headline = verdict(quote, met: met, partner: partner)
            let lines = [headline, quote.blocker].compactMap { $0 }
            return Reading(word: !met ? "NO" : (quote.blocker == nil ? "YES" : "HOLD"), note: lines.joined(separator: ". "),
                           spoken: (lines + [figures(price, met: met)]).joined(separator: ". "),
                           good: met && quote.blocker == nil, get: price.values.offered, give: price.asking)
        }
        let reason = read?.fallback?.reason ?? "This deal cannot be priced."
        return Reading(word: "NO", note: reason, spoken: reason, good: false, get: 0, give: 0)
    }

    private func verdict(_ quote: TradeQuote, met: Bool, partner: String) -> String {
        if !met { return "Short by " + game.pickTerms(quote.price.shortfall) }
        return quote.blocker == nil ? partner + " accepts" : partner + " agrees on price"
    }

    private func figures(_ price: TradePrice, met: Bool) -> String {
        let over = price.values.offered - price.asking
        var parts = ["Offer " + points(price.values.offered), "Ask " + points(price.asking)]
        if !met { parts.append("Gap " + points(price.shortfall)) }
        if met, over > 0 { parts.append("Over by " + game.pickTerms(over)) }
        return parts.joined(separator: " · ")
    }

    private func bar(_ label: String, _ value: Int, of top: Int, color: Color) -> some View {
        let share = top > 0 ? min(1, max(0, Double(value) / Double(top))) : 0
        return HStack(spacing: 8) {
            Text(verbatim: label.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Color.white.opacity(0.78))
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 70, alignment: .leading)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.3))
                    Capsule().fill(color).frame(width: geometry.size.width * CGFloat(share))
                }
            }
            .frame(height: 8)
            Text(verbatim: game.pickEquivalent(value)).font(.footnote.weight(.bold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 60, alignment: .trailing)
        }
    }

    var body: some View {
        let state = reading()
        let club = game.clubs[offer.seller]
        let room = game.market?.capRoom(for: club) ?? 0
        let tone = state.good ? Palette.lime : Palette.alertOnGreen
        let top = max(state.get, state.give)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ClubCrest(club: offer.seller).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: club.name).font(.system(.headline, design: .serif))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(verbatim: "Cap room \(money(room)) · Roster \(club.players.count)/\(game.tradeRosterLimit)")
                        .font(.caption).monospacedDigit().foregroundStyle(Color.white.opacity(0.78))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 4)
                Text(verbatim: state.word).font(.system(.title, design: .serif).bold()).foregroundStyle(tone)
            }
            bar("They get", state.get, of: top, color: Palette.lime)
            bar("They give", state.give, of: top, color: Palette.fieldPass)
            Text(verbatim: state.note).font(.footnote.weight(.semibold))
                .foregroundStyle(state.word.isEmpty ? Color.white : tone)
                .lineLimit(3).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.clubGreen, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: state.spoken))
        .accessibilityIdentifier("trade-meter")
    }
}

private struct TradeSideHeader: View {
    let title, total: String

    var body: some View {
        HStack {
            Text(verbatim: title)
            Spacer()
            Text(verbatim: total).fontWeight(.bold).monospacedDigit().foregroundStyle(Color.primary)
        }
    }
}

/// The assets on one side of a deal, one row each: the shared player row or a pick, and a remove button.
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
                            .padding(.leading, 34)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: row.spokenLabel))
                .accessibilityValue(Text(verbatim: row.spokenValue(.value)))
                remove("Remove \(row.athlete.name)") { assets.players.removeAll { $0 == row.id } }
            }
        }
        ForEach(picks) { pick in
            HStack(spacing: 4) {
                TradePickLine(game: game, pick: pick, value: values?.picks[pick.id].map { game.pickEquivalent($0) } ?? "")
                remove("Remove \(game.pickLabel(pick))") { assets.picks.removeAll { $0 == pick.id } }
            }
        }
    }

    private func remove(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill").font(.body).foregroundStyle(Color.secondary)
                .frame(minWidth: 28, minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(label))
    }
}

/// Both clubs after a proposal: cap room this season and next, and the roster count against the limit.
struct TradeBooksTable: View {
    let game: Career
    let books: [TradeClubBooks]

    private func name(_ side: TradeClubBooks) -> String {
        side.club == game.userClub ? "You" : game.clubs[side.club].name
    }

    var body: some View {
        if let first = books.first {
            FigureTable(columns: ["After", "\(first.season) room", "\(first.season + 1) room", "Roster"],
                        rows: books.map { [name($0), money($0.roomAfter), money($0.nextRoomAfter),
                                           "\($0.rosterAfter)/\($0.rosterLimit)"] })
                .accessibilityIdentifier("trade-room-after")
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
                    MarketLineText(line: career.marketLine(for: prospect, observer: club.id),
                                   file: .prospect(club: club.id, id: prospect.id))
                    Text(brief.takeaway)
                    Text("\(role.name) · \(estimate.confidence) · \(estimate.low)–\(estimate.high)")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }.accessibilityHint("Opens individual ratings")
        }.navigationTitle("Pinned prospects").playerFiles().navigationBarTitleDisplayMode(.inline)
    }
}
