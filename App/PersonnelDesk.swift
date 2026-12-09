import Combine
import SwiftUI
import UIKit

// The Personnel tab is the club's cap and contracts desk (#496): the cap for three seasons, four doors to the
// markets, and the payroll, expiring deals, fifth-year options and bidding results as tables.

/// A club's overall for a player in a table column. A known rating is filled in its tier's color; a staff
/// read is a range inside a dashed outline. The row's spoken label already carries the number.
struct DeskChip: View {
    let range: String

    var body: some View {
        let tier = Int(range).map(RatingTier.init(overall:))
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Text(verbatim: range.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}"))
            .font(.caption.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(tier?.ink ?? Color.primary)
            .padding(.horizontal, 5).padding(.vertical, 3)
            .frame(minWidth: 30)
            .background {
                if let tier { shape.fill(tier.fill) }
                else { shape.strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 2])) }
            }
            .accessibilityHidden(true)
    }
}

/// The desk's buttons: one primary action in the shared fill (#528), quiet secondary actions, and an outlined warning action.
struct DeskButtonStyle: ButtonStyle {
    enum Kind { case primary, quiet, warning }
    var kind = Kind.quiet

    func makeBody(configuration: Configuration) -> some View {
        DeskButtonBody(kind: kind, configuration: configuration)
    }
}

private struct DeskButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    let kind: DeskButtonStyle.Kind
    let configuration: ButtonStyleConfiguration

    
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let ink: Color = !isEnabled ? Color.secondary
            : kind == .primary ? Palette.prominentLabel : kind == .warning ? Palette.alert : Color.primary
        configuration.label
            .font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 46)
            .foregroundStyle(ink)
            .background {
                if kind == .warning && isEnabled { shape.strokeBorder(Palette.alert, lineWidth: 1.5) }
                else if kind == .primary && isEnabled { shape.fill(Palette.primaryFill) }
                else { shape.fill(Color(uiColor: .tertiarySystemFill)) }
            }
            .opacity(configuration.isPressed ? 0.65 : 1)
            .contentShape(shape)
    }
}

/// A small capital heading over a figure.
struct DeskCaption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(verbatim: text.uppercased()).font(.caption2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// A figure under its heading, as on the cap card and a contract's top card.
struct CapFigure: View {
    let title, value: String
    var tint: Color? = nil
    var caption = Color.secondary

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            DeskCaption(title).foregroundStyle(caption)
            Text(verbatim: value).font(.system(.title3, design: .serif).weight(.bold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(tint ?? Color.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: value))
    }
}


/// This season's cap hit as the payroll books it: salary still due, pay already earned and any bonus share.
func capHit(of player: Int, club: Int, in market: LeagueMarket) -> Int? {
    market.contracts[player].map {
        $0.current + (market.activePayroll?.earnedByClub[club]?[player] ?? 0) + market.scheduledBonus(for: player)
    }
}

/// The club's cap at a glance: room now, how the cap is spent, and three seasons of commitments.
struct CapCard: View {
    let career: Career
    let club: Int

    var body: some View {
        if let market = career.market {
            let team = career.clubs[club]
            let year = career.personnelYear
            let room = (0..<3).map { market.capRoom(for: team, year: $0) }
            let committed = (0..<3).map { market.committed(team, year: $0) }
            let charges = market.dead[club] ?? []
            let dead = (0..<3).map { charges.indices.contains($0) ? charges[$0] : 0 }
            let soft = Color.white.opacity(0.75)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .lastTextBaseline) {
                    VStack(alignment: .leading, spacing: 0) {
                        DeskCaption("Cap room").foregroundStyle(soft)
                        Text(verbatim: money(room[0]))
                            .font(.system(.largeTitle, design: .serif).weight(.bold)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(room[0] < 0 ? Palette.alertOnGreen : Color.white)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Current cap room")
                    .accessibilityValue(money(room[0]))
                    .accessibilityIdentifier("payroll-cap-room")
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(verbatim: "Roster \(team.players.count)")
                        if market.phase != .season { Text(verbatim: market.phase.rawValue) }
                    }
                    .font(.caption).foregroundStyle(soft)
                }
                CapShareBar(active: committed[0] - dead[0], dead: dead[0], room: room[0])
                Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 4) {
                    GridRow {
                        Text("SEASON").frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(0..<3, id: \.self) { Text(verbatim: String(year + $0)) }
                    }
                    .font(.caption2.weight(.bold)).foregroundStyle(soft).accessibilityHidden(true)
                    outlook("Committed", committed, year: year, ink: .white)
                    outlook("Dead money", dead, year: year, ink: Palette.alertOnGreen)
                    outlook("Cap room", room, year: year, ink: Palette.lime)
                }
                VStack(spacing: 3) {
                    line("Fixed annual cap", money(market.cap))
                    if let rollover = market.capRollover {
                        line("Carried from \(String(rollover.fromYear))", money(rollover.amount(for: club)))
                        line("Adjusted cap", money(market.adjustedCap(for: club)))
                    }
                    if let earned = market.developmentalPayEarned?[club], earned > 0 {
                        line("Paid to practice players and call-ups", money(earned))
                    }
                }
                .font(.caption).foregroundStyle(soft)
            }
            .padding(14)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Palette.clubGreen)
        }
    }

    private func outlook(_ title: String, _ values: [Int], year: Int, ink: Color) -> some View {
        GridRow {
            Text(verbatim: title).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(values.indices, id: \.self) { index in
                Text(verbatim: money(values[index])).fontWeight(.semibold).monospacedDigit()
            }
        }
        .font(.footnote).lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: values.indices.map { "\(year + $0) \(money(values[$0]))" }.joined(separator: ", ")))
    }

    private func line(_ title: String, _ value: String) -> some View {
        HStack {
            Text(verbatim: title)
            Spacer(minLength: 8)
            Text(verbatim: value).monospacedDigit()
        }
    }
}

/// How this season's cap divides: contracts on the books, dead money and the room left.
private struct CapShareBar: View {
    let active, dead, room: Int

    var body: some View {
        let parts = [max(active, 0), max(dead, 0), max(room, 0)]
        let total = max(parts.reduce(0, +), 1)
        GeometryReader { box in
            HStack(spacing: 0) {
                Color.white.frame(width: box.size.width * CGFloat(parts[0]) / CGFloat(total))
                Palette.alertOnGreen.frame(width: box.size.width * CGFloat(parts[1]) / CGFloat(total))
                Palette.lime
            }
        }
        .frame(height: 8)
        .background(Color.black.opacity(0.35))
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

/// Where a desk button or row leads. The rooms own the route so a push never starts inside a lazy list row.
enum DeskRoute: Hashable {
    case freeAgents, trades, draft, reserve
    case extend(Int), contract(Int)
}

private struct DeskDestinations: ViewModifier {
    @EnvironmentObject private var store: FrontOffice
    @Binding var route: DeskRoute?
    let club: Int

    func body(content: Content) -> some View {
        content.navigationDestination(item: $route) { route in
            switch route {
            case .freeAgents: FreeAgentsRoom(club: club)
            case .trades: TradeDesk(club: club)
            case .draft: DraftRoom(club: club)
            case .reserve: ReserveRoom(club: club)
            case .contract(let id): PlayerContract(club: club, playerID: id)
            case .extend(let id):
                if let player = store.career?.clubs[club].players.first(where: { $0.id == id }) {
                    DealEditor(player: player, club: club, extending: true)
                } else {
                    Text("Player has left the roster.")
                }
            }
        }
    }
}

extension View {
    func deskDestinations(_ route: Binding<DeskRoute?>, club: Int) -> some View {
        modifier(DeskDestinations(route: route, club: club))
    }
}

/// The four doors off the desk: free agents, trades, the draft and the reserve lists, each with a live count.
private struct DeskTiles: View {
    let career: Career
    let club: Int
    @Binding var route: DeskRoute?

    var body: some View {
        if let market = career.market {
            let camp = market.phase == .camp
            let injured = market.reserves?.injured[club]?.count ?? 0
            let practice = market.reserves?.practice[club]?.count ?? 0
            HStack(spacing: 6) {
                tile("Free agents", market.offers.isEmpty ? "\(market.freeAgents.count) unsigned" : "\(market.offers.count) offers out",
                     spoken: "Free agents", route: .freeAgents)
                tile("Trades", career.tradeWindowOpen ? "Window open" : "Window closed", spoken: "Trade desk", route: .trades)
                tile(camp ? "Rookies" : "Draft", camp ? "Undrafted" : "Scouting board",
                     spoken: camp ? "Undrafted rookies" : "College scouting and draft", route: .draft)
                    .accessibilityIdentifier("open-draft-board")
                tile("Reserve", "IR \(injured) · PS \(practice)", spoken: "Reserve lists and waivers", route: .reserve)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    private func tile(_ title: String, _ count: String, spoken: String, route target: DeskRoute) -> some View {
        Button { route = target } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.footnote.weight(.bold)).foregroundStyle(Color.primary)
                Text(verbatim: count).font(.caption2).monospacedDigit().foregroundStyle(Color.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        // Borderless lets each tile take its own tap inside one list row.
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityValue(Text(verbatim: count))
    }
}

private enum DeskTab: String, Identifiable {
    case payroll = "Payroll", expiring = "Expiring", options = "Options", results = "Results", offers = "Offers"
    var id: String { rawValue }
}

/// A club's players whose deals are up: the unsigned players of the retention period, or at any other time
/// the players in the last season of their contracts with no extension agreed.
func expiringPlayers(in career: Career, club: Int) -> [Athlete] {
    guard let market = career.market else { return [] }
    let team = career.clubs[club]
    if market.phase == .retention { return market.retentionReview(for: team).players }
    return team.players.filter { market.contracts[$0.id]?.years == 1 && market.extensions[$0.id] == nil }
        .sorted {
            let first = market.contracts[$0.id]?.current ?? 0, second = market.contracts[$1.id]?.current ?? 0
            return first == second ? $0.id < $1.id : first > second
        }
}

struct PersonnelRoom: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career
    let club: Int
    @State private var tab = DeskTab.payroll
    @State private var route: DeskRoute?

    var body: some View {
        WithFifthYearOptions(visible: tab == .options, content: desk)
    }

    private func desk(_ quotes: [FifthYearOption]?) -> some View {
        List {
            if let market = career.market {
                let counters = market.freeAgents.filter { career.agentCounter(for: $0.id, extending: false) != nil }
                let offers = !market.offers.isEmpty || !career.offerAnswers.isEmpty || !counters.isEmpty
                let expiring = expiringPlayers(in: career, club: club).count
                let options = career.fifthYearOptionCount
                let tabs: [DeskTab] = [.payroll, .expiring, .options, .results] + (offers ? [.offers] : [])
                let shown = tabs.contains(tab) ? tab : .payroll
                Section { CapCard(career: career, club: club) }
                Section {
                    DeskTiles(career: career, club: club, route: $route)
                    Picker("Desk", selection: Binding(get: { shown }, set: { tab = $0 })) {
                        ForEach(tabs) { item in
                            Text(verbatim: title(item, expiring: expiring, options: options, offers: market.offers.count)).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("personnel-desk")
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                .listRowSeparator(.hidden)
                switch shown {
                case .payroll: PayrollTable(club: club, route: $route)
                case .expiring: ExpiringBoard(club: club, route: $route)
                case .options: FifthYearOptionCards(options: quotes)
                case .results:
                    if let round = market.lastBiddingRound {
                        BiddingRoundRows(round: round, career: career, club: club, search: "")
                    } else {
                        Section { Text("No bidding round has been resolved yet.").foregroundStyle(.secondary) }
                    }
                case .offers: PersonnelOffers(career: career, club: club)
                }
                if !market.briefingNews.isEmpty {
                    Section {
                        RowDisclosure(headerIdentifier: "personnel-wire-toggle") {
                            PersonnelWireRows(career: career)
                        } label: {
                            Text("Transaction wire")
                        }
                    }
                }
            } else {
                ContentUnavailableView("No contracts on file", systemImage: "person.text.rectangle",
                                       description: Text("This career has no contract market, so there is no payroll, cap or free agency to manage."))
            }
        }
        .listSectionSpacing(.compact)
        .navigationTitle("Personnel")
        .deskDestinations($route, club: club)
        .playerFiles()
    }

    private func title(_ tab: DeskTab, expiring: Int, options: Int, offers: Int) -> String {
        switch tab {
        case .expiring where expiring > 0: "\(tab.rawValue) \(expiring)"
        case .options where options > 0: "\(tab.rawValue) \(options)"
        case .offers where offers > 0: "\(tab.rawValue) \(offers)"
        default: tab.rawValue
        }
    }
}

private extension LeagueHistoryReader {
    func personnelWire(in career: Career) -> [String]? {
        guard !Task.isCancelled else { return nil }
        return Array(career.briefingWire(limit: 16).reversed())
    }
}

private struct PersonnelWireRows: View {
    private struct Request: Equatable {
        let career: UUID
        let revision: UUID
    }

    @EnvironmentObject private var store: FrontOffice
    let career: Career
    @State private var revision = UUID()
    @State private var loaded: (request: Request, lines: [String])?

    var body: some View {
        let request = Request(career: career.id, revision: revision)
        Group {
            if let loaded, loaded.request == request {
                ForEach(Array(loaded.lines.enumerated()), id: \.offset) { index, message in
                    Text(message).font(.subheadline).accessibilityIdentifier("personnel-wire-\(index)")
                }
            } else {
                ProgressView("Reading the transaction wire…")
            }
        }
        .onReceive(store.$career.dropFirst()) { _ in
            revision = UUID()
            loaded = nil
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let lines = await LeagueHistoryReader.shared.personnelWire(in: career),
                  !Task.isCancelled, revision == request.revision else { return }
            loaded = (request, lines)
        }
    }
}

/// The GM's offers still out, the answers he has had, and agents' counteroffers. The tab shows while any exist.
private struct PersonnelOffers: View {
    @EnvironmentObject private var store: FrontOffice
    let career: Career
    let club: Int

    var body: some View {
        if let m = career.market {
            Section("Outstanding offers") {
                if m.offers.isEmpty {
                    Text("No pending contract offers. Offers you submit will appear here.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(m.offers.enumerated()), id: \.element.id) { rank, offer in
                        let player = m.freeAgents.first { $0.id == offer.playerID }
                        let name = player.map { career.nameWithOverall($0, observer: club) } ?? "Free agent"
                        VStack(alignment: .leading) {
                            LabeledContent {
                                Text(verbatim: offer.deal.partialSeasonPay ?? "\(offer.deal.years) yr · \(money(offer.deal.originalAnnual))")
                            } label: {
                                Text(verbatim: "\(rank + 1). \(name)").opensPlayerFile(player.map { PlayerFileTarget.athlete($0) })
                            }
                            if let rivals = store.rivalOfferCount(for: offer.playerID) {
                                Text(verbatim: RivalOfferRead.line(rivals)).font(.caption).foregroundStyle(Color.secondary)
                            }
                            if offer.fallbackAtPosition == true { Text("Fallback offer at this position").font(.caption) }
                            if let report = offer.filedReport, !report.isEmpty {
                                DisclosureGroup("Report when filed") {
                                    ForEach(report, id: \.self) { Text($0).font(.caption) }
                                }.accessibilityIdentifier("filed-report-\(offer.playerID)")
                            }
                            if let id = offer.releasing {
                                Text(career.clubs[club].players.first(where: { $0.id == id }).map { "Release \(career.nameWithOverall($0, observer: club)) if signed" } ?? "Agreed release unavailable").font(.caption)
                            }
                            Menu("Manage offer") {
                                if rank > 0 { Button("Make first priority") { store.edit { $0.prioritizeOffer(to: offer.playerID) } } }
                                Button("Withdraw offer") {
                                    store.edit(done: "Offer to \(name) withdrawn") { $0.withdrawOffer(to: offer.playerID) }
                                }
                            }
                        }
                    }
                    if [.season, .draft, .camp].contains(m.phase) {
                        Button("Resolve outstanding offers") { store.edit(feedback: .signing) { try $0.resolveMarketRound() } }
                    }
                }
            }
            .task(id: RivalOfferRead.Key(career)) { store.readRivalOffers() }
            // Every offer is answered: yes or no, and why (#468).
            let answers = career.offerAnswers
            if !answers.isEmpty {
                Section {
                    OfferAnswerRows(career: career, club: club, answers: Array(answers.prefix(8)))
                    if answers.count > 8 {
                        NavigationLink("All \(answers.count) answers this year") { OfferAnswersRoom(club: club) }
                    }
                } header: { Text("Offer answers") }
            }
            let replies = m.freeAgents.filter { career.agentCounter(for: $0.id, extending: false) != nil }
            if !replies.isEmpty {
                Section("Agent counteroffers") {
                    ForEach(replies) { player in
                        NavigationLink {
                            DealEditor(player: player, club: club, extending: false)
                        } label: {
                            Text(verbatim: career.marketLine(for: player, observer: club).text).opensPlayerFile(.athlete(player))
                        }
                    }
                }
            }
        }
    }
}

// MARK: Payroll

/// A figure the payroll table can sort by (#456).
private enum PayrollColumn: String, CaseIterable, Identifiable {
    case overall, capHit, years, guaranteed, savings

    var id: String { rawValue }

    /// The columns the table has room for beside a face and a name. The guarantee is on the contract.
    static let table: [PayrollColumn] = [.overall, .capHit, .years, .savings]

    var short: String {
        switch self {
        case .overall: "OVR"
        case .years: "Yrs"
        case .capHit: "Cap"
        case .guaranteed: "Guar."
        case .savings: "Saves"
        }
    }

    var title: String {
        switch self {
        case .overall: "Overall"
        case .years: "Contract years left"
        case .capHit: "Cap hit"
        case .guaranteed: "Guaranteed remaining"
        case .savings: "Cap savings this season if cut"
        }
    }

    var width: CGFloat {
        switch self {
        case .overall: 34
        case .years: 24
        default: 56
        }
    }
}

/// The club's contracts as a sortable table: face, overall, cap hit, years left and what a cut saves today.
/// A row opens the player's contract.
struct PayrollTable: View {
    @EnvironmentObject private var store: FrontOffice
    let club: Int
    @Binding var route: DeskRoute?
    @State private var filter: Position?
    @State private var sort = PayrollColumn.capHit
    @State private var ascending = false
    /// This season's cap savings from cutting each player today, priced in the background from the same
    /// release the Contract screen performs. A player who cannot be released has no entry.
    @State private var savings: [Int: Int] = [:]
    @State private var priced = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1

    private var showsTable: Bool { typeSize < .xxLarge }

    /// Changes whenever a signing, release or trade changes the club's books, so the cut savings are priced again.
    private var pricingKey: Int {
        guard let career = store.career, let market = career.market else { return 0 }
        return market.capRoom(for: career.clubs[club]) &+ career.clubs[club].players.count
    }

    private func value(_ column: PayrollColumn, _ player: Athlete, _ career: Career, _ market: LeagueMarket) -> Int? {
        let deal = market.contracts[player.id]
        switch column {
        case .overall: return Int(career.marketLine(for: player, observer: club).range)
        case .years: return deal.map { market.rights[player.id] == club ? 0 : $0.years + (market.extensions[player.id]?.years ?? 0) }
        case .capHit: return capHit(of: player.id, club: club, in: market)
        case .guaranteed: return deal.map { $0.guaranteed + (market.extensions[player.id]?.guaranteed ?? 0) }
        case .savings: return savings[player.id]
        }
    }

    private func text(_ column: PayrollColumn, _ player: Athlete, _ career: Career, _ market: LeagueMarket) -> String {
        guard let value = value(column, player, career, market) else { return column == .savings && !priced ? "…" : "–" }
        switch column {
        case .overall: return String(value)
        case .years: return value == 0 ? "Exp" : String(value)
        default: return money(value)
        }
    }

    var body: some View {
        if let career = store.career, let market = career.market {
            let team = career.clubs[club]
            let players = team.players.filter { filter == nil || $0.position == filter }
                .sorted { a, b in
                    let x = value(sort, a, career, market) ?? -1, y = value(sort, b, career, market) ?? -1
                    if x == y { return a.id < b.id }
                    return ascending ? x < y : x > y
                }
            Section {
                positions
                    .task(id: pricingKey) {
                        let ids = team.players.map(\.id)
                        let quotes = await Task.detached(priority: .userInitiated) { () -> [Int: Int] in
                            var result: [Int: Int] = [:]
                            for id in ids {
                                if let quote = career.releaseQuote(for: id), let first = quote.years.first { result[id] = first.savings }
                            }
                            return result
                        }.value
                        savings = quotes
                        priced = true
                    }
                if !showsTable {
                    Picker("Sort by", selection: Binding(get: { sort }, set: { sort = $0; ascending = false })) {
                        ForEach(PayrollColumn.table) { Text($0.title).tag($0) }
                    }
                }
                ForEach(players) { p in
                    Button { route = .contract(p.id) } label: {
                        row(p, line: career.marketLine(for: p, observer: club), career: career, market: market)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10))
                    .accessibilityIdentifier("payroll-player-\(p.id)")
                }
            } header: {
                if showsTable { header }
            } footer: {
                let total = players.compactMap { value(.capHit, $0, career, market) }.reduce(0, +)
                Text("\(players.count) \(players.count == 1 ? "player" : "players") · \(money(total)) cap hit this season. Saves is this season's cap room gained by releasing him today.")
            }
        }
    }

    /// Every position one tap away, with All first.
    private var positions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("All", nil)
                ForEach(Position.allCases) { chip($0.rawValue, $0) }
            }
            .padding(.horizontal, 10)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
    }

    private func chip(_ title: String, _ position: Position?) -> some View {
        let selected = filter == position
        return Button { filter = position } label: {
            Text(verbatim: title).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .frame(minWidth: 44, minHeight: 36)
                .foregroundStyle(selected ? Palette.prominentLabel : Color.primary)
                .background(selected ? Palette.primaryFill : Color(uiColor: .tertiarySystemFill), in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("payroll-position-\(title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var header: some View {
        HStack(spacing: 5) {
            Text("Player").frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
            ForEach(PayrollColumn.table) { column in
                let sorted = column == sort
                Button {
                    if sorted { ascending.toggle() }
                    else {
                        ascending = false
                        sort = column
                    }
                } label: {
                    HStack(spacing: 1) {
                        Text(column.short).lineLimit(1).minimumScaleFactor(0.6)
                        if sorted {
                            Image(systemName: ascending ? "chevron.up" : "chevron.down")
                                .font(.caption2.weight(.bold)).imageScale(.small)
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
                .accessibilityAddTraits(sorted ? .isSelected : [])
                .accessibilityIdentifier("payroll-sort-\(column.rawValue)")
            }
        }
        .font(.caption)
        .textCase(nil)
        .listRowInsets(EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10))
    }

    private func row(_ player: Athlete, line: MarketLine, career: Career, market: LeagueMarket) -> some View {
        Group {
            if showsTable {
                HStack(spacing: 5) {
                    PlayerHeadshot(athlete: player, career: career, affiliation: career.clubs[club].name)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: player.name).font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
                            .opensPlayerFile(.athlete(player))
                        Text(verbatim: "\(player.position.rawValue) · \(player.age)").font(.caption2).foregroundStyle(Color.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(PayrollColumn.table) { column in
                        if column == .overall {
                            DeskChip(range: line.range).frame(width: column.width * scale, alignment: .trailing)
                        } else {
                            let figure = value(column, player, career, market)
                            Text(verbatim: text(column, player, career, market))
                                .font(.caption.weight(column == sort ? .bold : .regular)).monospacedDigit()
                                .foregroundStyle(column == .savings && (figure ?? 0) < 0 ? Palette.alertOnGreen : Color.primary)
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(width: column.width * scale, alignment: .trailing)
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: line.text).font(.headline).foregroundStyle(Color.primary).opensPlayerFile(.athlete(player))
                    ForEach(PayrollColumn.allCases.filter { $0 != .overall }) { column in
                        Text(verbatim: "\(column.title) \(text(column, player, career, market))").font(.subheadline).foregroundStyle(Color.primary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: line.text))
        .accessibilityValue(Text(verbatim: PayrollColumn.allCases.filter { $0 != .overall }
            .map { "\($0.title) \(text($0, player, career, market))" }.joined(separator: ", ")))
    }
}

/// The payroll on its own, opened from the opening roster and the camp checklist.
struct PayrollRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var route: DeskRoute?

    var body: some View {
        List {
            if let career = store.career, career.market != nil {
                Section { CapCard(career: career, club: club) }
                PayrollTable(club: club, route: $route)
            }
        }
        .listSectionSpacing(.compact)
        .navigationTitle("Payroll")
        .deskDestinations($route, club: club)
        .playerFiles()
    }
}

// MARK: Expiring contracts

private struct ExpiringContractQuote {
    let estimate: Int
    let tagPrice, tagRoomAfter: Int?
    let outlook: ResignOutlook?
}

private actor ExpiringContractReader {
    func quotes(in career: Career, club: Int, players: [Athlete]) -> [Int: ExpiringContractQuote]? {
        guard let market = career.market, market.phase == .retention else { return nil }
        var quotes: [Int: ExpiringContractQuote] = [:]
        for player in players {
            guard !Task.isCancelled else { return nil }
            let tag = career.franchiseTagQuote(for: player)
            quotes[player.id] = ExpiringContractQuote(
                estimate: career.evaluation(of: player, for: club, extensionMarket: market).estimate,
                tagPrice: tag?.price, tagRoomAfter: tag?.roomAfter,
                outlook: career.resignRead(of: player, club: club)?.outlook
            )
        }
        return quotes
    }
}

/// The players whose deals are up, as a table. Tapping one shows what the GM can do: extend him, tag him
/// during the retention period, or open his contract.
struct ExpiringBoard: View {
    private struct Request: Equatable {
        let career: UUID
        let revision: UUID
        let club: Int
    }

    @EnvironmentObject private var store: FrontOffice
    let club: Int
    @Binding var route: DeskRoute?
    @State private var revision = UUID()
    @State private var reader = ExpiringContractReader()
    @State private var loaded: (request: Request, quotes: [Int: ExpiringContractQuote])?
    @State private var picked: Int?
    @State private var tagging: MoveConfirmation?
    @State private var withdrawingTag = false

    var body: some View {
        if let career = store.career, let market = career.market {
            let retention = market.phase == .retention
            let request = retention ? Request(career: career.id, revision: revision, club: club) : nil
            let players = expiringPlayers(in: career, club: club)
            let quotes = loaded.flatMap { $0.request == request ? $0.quotes : nil }
            Section {
                status(career: career, market: market, count: players.count)
                    .onReceive(store.$career.dropFirst()) { _ in
                        revision = UUID()
                        loaded = nil
                    }
                    .task(id: request) {
                        guard let request, loaded?.request != request else { return }
                        guard let quotes = await reader.quotes(in: career, club: club, players: players),
                              !Task.isCancelled, revision == request.revision else { return }
                        loaded = (request, quotes)
                    }
                    .confirmsMove($tagging)
                ForEach(players) { player in
                    let quote = quotes?[player.id]
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { picked = picked == player.id ? nil : player.id }
                    } label: {
                        row(player, career: career, market: market, retention: retention, quote: quote)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10))
                    .accessibilityIdentifier("expiring-player-\(player.id)")
                    .accessibilityValue(Text(picked == player.id ? "Expanded" : "Collapsed"))
                    if picked == player.id {
                        actions(player, career: career, market: market, quote: quote)
                    }
                }
            } header: {
                if !players.isEmpty {
                    HStack(spacing: 5) {
                        Text("Player").frame(maxWidth: .infinity, alignment: .leading)
                        Text("OVR").frame(width: 34, alignment: .trailing)
                        Text(retention ? "Est." : "Cap").frame(width: 56, alignment: .trailing)
                        Text(retention ? "Tag" : "Guar.").frame(width: 56, alignment: .trailing)
                    }
                    .font(.caption).textCase(nil)
                    .listRowInsets(EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10))
                    .accessibilityHidden(true)
                }
            } footer: {
                if !players.isEmpty {
                    Text(retention ? "Est. is our staff's price for a year. Snaps are last season's."
                         : "These players are in the last season of their contracts.")
                }
            }
        }
    }

    @ViewBuilder
    private func status(career: Career, market: LeagueMarket, count: Int) -> some View {
        if market.phase == .retention {
            let review = market.retentionReview(for: career.clubs[club])
            VStack(alignment: .leading, spacing: 6) {
                Text(review.deadline).font(.subheadline)
                LabeledContent("Franchise tag", value: review.tagStatus)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Franchise tag")
                    .accessibilityValue(review.tagStatus)
                    .accessibilityIdentifier("retention-tag-status")
                // The tagged player has left the list below. His contract, an extension and taking the tag back
                // stay one tap away (#545).
                if let tagged = career.withdrawableTag {
                    HStack(spacing: 8) {
                        Button("Extend \(tagged.name)") { route = .extend(tagged.id) }
                            .buttonStyle(DeskButtonStyle(kind: .primary))
                        Button("Contract") { route = .contract(tagged.id) }
                            .buttonStyle(DeskButtonStyle())
                        Button("Withdraw tag") { withdrawingTag = true }
                            .buttonStyle(DeskButtonStyle(kind: .warning))
                            .disabled(store.busy)
                            .accessibilityIdentifier("withdraw-tag")
                    }
                    .alert("Withdraw the franchise tag from \(tagged.name)?", isPresented: $withdrawingTag) {
                        Button("Withdraw tag", role: .destructive) { store.edit { try $0.withdrawTag() } }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("He returns to your expiring contracts and reaches free agency unless you re-sign him. The tag stays used for this year.")
                    }
                }
            }
        } else {
            LabeledContent("Final contract year", value: count == 1 ? "1 player" : "\(count) players")
        }
    }

    private func row(_ player: Athlete, career: Career, market: LeagueMarket, retention: Bool, quote: ExpiringContractQuote?) -> some View {
        let line = career.marketLine(for: player, observer: club)
        let snaps = market.lastSeason[player.id].map { $0.snaps.formatted() } ?? "0"
        let deal = market.contracts[player.id]
        let first = retention ? quote.map { money($0.estimate) } ?? "…" : capHit(of: player.id, club: club, in: market).map(money) ?? "–"
        let second = retention ? (quote == nil ? "…" : quote?.tagPrice.map(money) ?? "–") : deal.map { money($0.guaranteed) } ?? "–"
        var spoken = ["Age \(player.age)", "Snaps \(snaps)"]
        if retention {
            if let quote {
                spoken.append("Club estimate \(money(quote.estimate))/yr")
                if let price = quote.tagPrice { spoken.append("Tag \(money(price))") }
                if let outlook = quote.outlook { spoken.append(outlook.rawValue) }
            }
        } else {
            spoken += ["Cap hit \(first)", "Guaranteed \(second)"]
        }
        let counter = career.agentCounter(for: player.id, extending: true) != nil
        if counter { spoken.append("Agent counteroffer") }
        return HStack(spacing: 5) {
            PlayerHeadshot(athlete: player, career: career, affiliation: career.clubs[club].name)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: player.name).font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
                    .opensPlayerFile(.athlete(player))
                Text(verbatim: "\(player.position.rawValue) · \(player.age) · \(snaps) snaps").font(.caption2)
                    .foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.7)
                if let outlook = quote?.outlook {
                    Text(verbatim: counter ? "\(outlook.rawValue) · Counteroffer" : outlook.rawValue).font(.caption2)
                        .foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.7)
                } else if counter {
                    Text("Counteroffer").font(.caption2).foregroundStyle(Color.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            DeskChip(range: line.range).frame(width: 34, alignment: .trailing)
            Text(verbatim: first).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Color.primary)
                .lineLimit(1).minimumScaleFactor(0.7).frame(width: 56, alignment: .trailing)
            Text(verbatim: second).font(.caption).monospacedDigit().foregroundStyle(Color.primary)
                .lineLimit(1).minimumScaleFactor(0.7).frame(width: 56, alignment: .trailing)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: ([line.text] + spoken).joined(separator: ", ")))
    }

    private func actions(_ player: Athlete, career: Career, market: LeagueMarket, quote: ExpiringContractQuote?) -> some View {
        let short = (quote?.tagRoomAfter ?? 0) < 0
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if career.canExtend(player.id) {
                    Button(career.isHoldingOut(player.id) ? "Negotiate a new contract" : "Negotiate extension") { route = .extend(player.id) }
                        .buttonStyle(DeskButtonStyle(kind: .primary))
                }
                if let price = quote?.tagPrice {
                    Button("Franchise tag · \(money(price))") {
                        tagging = career.tagConfirmation(for: player) {
                            store.edit(done: "Franchise tag applied to \(player.name)") { try $0.useTag(on: player.id) }
                        }
                    }
                        .buttonStyle(DeskButtonStyle())
                        .disabled(short || store.busy)
                }
                Button("Contract") { route = .contract(player.id) }
                    .buttonStyle(DeskButtonStyle())
                    .accessibilityIdentifier("expiring-contract-\(player.id)")
            }
            if let closed = career.extensionStatus(for: player.id).reason {
                Text(closed).font(.caption).foregroundStyle(Color.secondary)
            }
            if short, let after = quote?.tagRoomAfter {
                Text("The tag leaves the club \(money(-after)) short after the money held for draft picks and open roster spots.").font(.caption).foregroundStyle(Color.secondary)
            }
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 8, trailing: 10))
    }
}

/// The expiring contracts on their own, opened from the Office during the retention period.
struct ExpiringContractsRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var route: DeskRoute?

    var body: some View {
        List { ExpiringBoard(club: club, route: $route) }
            .navigationTitle("Expiring contracts")
            .deskDestinations($route, club: club)
            .playerFiles()
    }
}
