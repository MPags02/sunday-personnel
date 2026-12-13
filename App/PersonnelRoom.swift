import Combine
import SwiftUI
import UIKit

/// Money in millions, written the way the engine's own reports write it: "$12.50M" (#463). A negative amount
/// carries its sign before the dollar sign: "-$15.16M", not "$-15.16M".
func money(_ thousands: Int) -> String {
    let figure = String(format: "$%.2fM", Double(abs(thousands)) / 1_000)
    return thousands < 0 ? "-" + figure : figure
}

/// A player's position and name, with the club's overall in a chip at the trailing edge (#280). At
/// accessibility text sizes the chip sits under the name, so the name keeps the full width.
struct MarketLineText: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let line: MarketLine
    /// Replaces the position, such as a depth chart job.
    var job: String? = nil
    /// Whose file the name opens, where the row around it opens something else (#500).
    var file: PlayerFileTarget? = nil

    var body: some View {
        let player = job.map { "\($0) · \(line.name)" } ?? line.player
        // A row inside a button keeps the name in the text color, not the tint.
        let name = Text(verbatim: player).font(.headline).foregroundStyle(Color.primary).fixedSize(horizontal: false, vertical: true)
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    name.opensPlayerFile(file)
                    RatingChip(range: line.range)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    name.opensPlayerFile(file)
                    Spacer(minLength: 0)
                    RatingChip(range: line.range)
                }
            }
        }
        // VoiceOver and the UI tests read one line: position, name and overall.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(player) · \(line.overall)"))
    }
}

private struct FreeAgentBoardRequest: Equatable {
    let snapshot: UUID
    let club: Int
    /// Nil is every position at once.
    let position: Position?
}

private struct FreeAgentBoardLoad: Equatable {
    let board: FreeAgentBoardRequest
    let needsValues: Bool
}

private struct FreeAgentQuote {
    let estimate: Int
    let role: String

    init(_ value: Valuation) {
        estimate = value.estimate
        role = value.roleIncludingReturns
    }
}

private struct FreeAgentBoard {
    struct Row: Identifiable {
        let player: Athlete
        let line: MarketLine
        var id: Int { player.id }
    }

    let staff, youngest: [Row]
    var valuationOrder: [Row]?
}

private struct FreeAgentDetails {
    let quote: FreeAgentQuote
    let potential: String
}

private actor FreeAgentBoardReader {
    private var quotedPosition: FreeAgentBoardRequest?
    private var valuations: [Int: FreeAgentQuote] = [:]
    private var potentials: [Int: String] = [:]

    func board(in career: Career, club: Int, position: Position?) -> FreeAgentBoard? {
        guard let reports = try? career.rankedFreeAgentReports(for: club, at: position,
                                                              checkingCancellation: { try Task.checkCancellation() }),
              !Task.isCancelled else { return nil }
        let staff = reports.map { player, report in
            FreeAgentBoard.Row(player: player, line: MarketLine(position: player.position, name: player.name, range: report.range))
        }
        let youngest = staff.enumerated().sorted {
            ($0.element.player.age, $0.offset) < ($1.element.player.age, $1.offset)
        }.map(\.element)
        return FreeAgentBoard(staff: staff, youngest: youngest)
    }

    func valuationOrder(in career: Career, request: FreeAgentBoardRequest,
                        rows: [FreeAgentBoard.Row]) -> [FreeAgentBoard.Row]? {
        var ranked: [(row: FreeAgentBoard.Row, offset: Int, estimate: Int)] = []
        for (offset, row) in rows.enumerated() {
            guard !Task.isCancelled else { return nil }
            let value = quote(in: career, request: request, for: row.player)
            ranked.append((row, offset, value.estimate))
        }
        return ranked.sorted { left, right in
            left.estimate == right.estimate ? left.offset < right.offset : left.estimate > right.estimate
        }.map(\.row)
    }

    func details(in career: Career, request: FreeAgentBoardRequest, for player: Athlete) -> FreeAgentDetails? {
        guard !Task.isCancelled else { return nil }
        let value = quote(in: career, request: request, for: player)
        let potential = potentials[player.id] ?? career.potentialRead(of: player, observer: request.club).text
        potentials[player.id] = potential
        return FreeAgentDetails(quote: value, potential: potential)
    }

    private func quote(in career: Career, request: FreeAgentBoardRequest, for player: Athlete) -> FreeAgentQuote {
        if quotedPosition != request {
            quotedPosition = request
            valuations.removeAll()
            potentials.removeAll()
        }
        if let value = valuations[player.id] { return value }
        let value = FreeAgentQuote(career.scoutedContractValue(of: player, for: request.club))
        valuations[player.id] = value
        return value
    }
}

/// The free agency desk (#480): the club's room and roster, then the market as one table across every
/// position, the GM's offers with their answers, and the club's own expiring contracts.
struct FreeAgentsRoom: View {
    /// How the table is ordered. Each order uses only what the club's staff already shows the GM.
    fileprivate enum Order: String, CaseIterable {
        case age = "Age", read = "Read", value = "Value"
        var name: String {
            switch self {
            case .age: "Youngest first"
            case .read: "Staff read"
            case .value: "Staff valuation"
            }
        }
    }

    private enum Desk: String, CaseIterable {
        case market = "Market", offers = "Offers", resign = "Re-sign"
    }

    /// With every position listed, the valuation order ranks this many of the staff's best reads.
    private static let valuedInAll = 60

    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var desk = Desk.market
    @State private var position: Position? = nil
    @State private var order = Order.read
    @State private var snapshot = UUID()
    @State private var loaded: (request: FreeAgentBoardRequest, board: FreeAgentBoard)?
    @State private var reader = FreeAgentBoardReader()

    var body: some View {
        let career = store.career
        let request = FreeAgentBoardRequest(snapshot: snapshot, club: club, position: position)
        let load = FreeAgentBoardLoad(board: request, needsValues: order == .value)
        List {
            if let career, let market = career.market {
                Section {
                    DeskFigures(items: [(label: "Cap room", value: money(market.capRoom(for: career.clubs[club]))),
                                        (label: "Roster", value: "\(career.clubs[club].players.count) / \(market.phase == .season ? 53 : 90)"),
                                        (label: "Offers answered", value: String(career.offerAnswers.count))])
                        .listRowBackground(Palette.clubGreen)
                    Picker("Free agency desk", selection: $desk) {
                        ForEach(Desk.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).accessibilityIdentifier("free-agent-desk")
                }
                switch desk {
                case .market: marketSections(career: career, market: market, request: request, load: load)
                case .offers: offerSections(career: career, market: market)
                case .resign: resignSections(career: career, market: market)
                }
            }
        }
        .navigationTitle("Free agents")
        .playerFiles()
        .onReceive(store.$career) { _ in
            // Same-week roster, practice and staff edits can alter the list or its valuations.
            snapshot = UUID()
            loaded = nil
        }
        .task(id: load) {
            if let career, career.market != nil { await loadBoard(load, career: career) }
        }
        .task(id: desk == .offers ? career.flatMap { RivalOfferRead.Key($0) } : nil) {
            if desk == .offers { store.readRivalOffers() }
        }
    }

    @ViewBuilder
    private func marketSections(career: Career, market: LeagueMarket, request: FreeAgentBoardRequest,
                                load: FreeAgentBoardLoad) -> some View {
        let board = loaded.flatMap { $0.request == request ? $0.board : nil }
        let rows: [FreeAgentBoard.Row]? = switch order {
        case .read: board?.staff
        case .age: board?.youngest
        case .value: board?.valuationOrder
        }
        Section {
            PositionStrip(selection: $position, all: "All positions")
            if let round = market.lastBiddingRound {
                NavigationLink("Last bidding round") { BiddingRoundRoom(round: round, career: career, club: club) }
            }
            if market.phase == .freeAgency, let position, let supply = career.draft?.remainingSupply[position] {
                LabeledContent("Draft alternatives", value: supply.summary)
            }
        }
        Section {
            if let rows {
                if rows.isEmpty {
                    Text(position == nil ? "No free agents are available." : "No free agents at this position. Try another position.")
                        .foregroundStyle(.secondary)
                }
                ForEach(rows) { row in
                    FreeAgentBoardRow(row: row, career: career, request: request, reader: reader)
                }
            } else {
                ProgressView(load.needsValues ? "Loading staff valuations…" : "Loading free agents…")
            }
        } header: {
            FreeAgentTableHeader(order: $order)
        } footer: {
            if position == nil && order == .value {
                Text("With every position listed, the valuation order ranks the staff's \(Self.valuedInAll) best reads.")
            }
        }
    }

    @ViewBuilder
    private func offerSections(career: Career, market: LeagueMarket) -> some View {
        let pending = market.offers.filter { $0.clubID == club }
        Section("Outstanding offers") {
            if pending.isEmpty {
                Text("No offers are waiting on an answer.").foregroundStyle(.secondary)
            }
            ForEach(pending, id: \.playerID) { offer in
                if let player = market.freeAgents.first(where: { $0.id == offer.playerID }) {
                    NavigationLink {
                        DealEditor(player: player, club: club, extending: false)
                    } label: {
                        HStack(spacing: 8) {
                            PlayerHeadshot(athlete: player, career: career, affiliation: "Free agent")
                            VStack(alignment: .leading, spacing: 2) {
                                MarketLineText(line: career.marketLine(for: player, observer: club), file: .athlete(player))
                                Text(verbatim: offer.deal.marketSummary).font(.subheadline).monospacedDigit()
                                if let rivals = store.rivalOfferCount(for: player.id) {
                                    Text(verbatim: RivalOfferRead.line(rivals)).font(.footnote).foregroundStyle(Color.secondary)
                                }
                            }
                        }
                    }
                    .accessibilityIdentifier("pending-offer-\(player.id)")
                }
            }
        }
        // Every offer is answered: yes or no, and why (#468).
        let answers = career.offerAnswers
        Section("Answers this year") {
            if answers.isEmpty {
                Text("Answers to your offers will appear here.").foregroundStyle(.secondary)
            }
            OfferAnswerRows(career: career, club: club, answers: answers)
        }
    }

    @ViewBuilder
    private func resignSections(career: Career, market: LeagueMarket) -> some View {
        let expiring = market.expiringPlayers(on: career.clubs[club])
        Section("Expiring contracts") {
            if expiring.isEmpty {
                Text("No contracts are up for renewal right now.").foregroundStyle(.secondary)
            }
            ForEach(expiring) { player in
                NavigationLink {
                    PlayerContract(club: club, playerID: player.id)
                } label: {
                    HStack(spacing: 8) {
                        PlayerHeadshot(athlete: player, career: career, affiliation: career.clubs[club].name)
                        MarketLineText(line: career.marketLine(for: player, observer: club), file: .athlete(player))
                    }
                }
                .accessibilityIdentifier("resign-player-\(player.id)")
            }
        }
        if market.phase == .retention {
            Section {
                NavigationLink("Review expiring contracts") { ExpiringContractsRoom(club: club) }
            }
        }
    }

    private func loadBoard(_ load: FreeAgentBoardLoad, career: Career) async {
        let request = load.board
        var board: FreeAgentBoard
        if let loaded, loaded.request == request {
            board = loaded.board
        } else {
            guard let prepared = await reader.board(in: career, club: request.club, position: request.position),
                  !Task.isCancelled, request.snapshot == snapshot, request.position == position else { return }
            board = prepared
            loaded = (request, board)
        }
        if load.needsValues, board.valuationOrder == nil,
           let order = await reader.valuationOrder(in: career, request: request,
                                                   rows: request.position == nil ? Array(board.staff.prefix(Self.valuedInAll)) : board.staff),
           !Task.isCancelled, request.snapshot == snapshot, request.position == position {
            board.valuationOrder = order
            loaded = (request, board)
        }
    }
}

/// The table's column titles. Tapping one orders the table by it.
private struct FreeAgentTableHeader: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var order: FreeAgentsRoom.Order

    var body: some View {
        HStack(spacing: 8) {
            if !typeSize.isAccessibilitySize {
                Text("Player").frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(FreeAgentsRoom.Order.allCases, id: \.self) { column in
                Button { order = column } label: {
                    Text(verbatim: column.rawValue + (order == column ? " ↓" : ""))
                        .fontWeight(order == column ? .bold : .regular)
                        .foregroundStyle(order == column ? Color.primary : Color.secondary)
                        .frame(width: typeSize.isAccessibilitySize ? nil : FreeAgentColumn.width(column), alignment: .trailing)
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text(verbatim: "Order by \(column.name)"))
                .accessibilityAddTraits(order == column ? .isSelected : [])
                .accessibilityIdentifier("free-agent-sort-\(column.rawValue)")
            }
        }
        .font(.caption)
        .padding(.trailing, typeSize.isAccessibilitySize ? 0 : 18)
    }
}

private enum FreeAgentColumn {
    static func width(_ column: FreeAgentsRoom.Order) -> CGFloat {
        switch column {
        case .age: 34
        case .read: 62
        case .value: 64
        }
    }
}

private struct FreeAgentBoardRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let row: FreeAgentBoard.Row
    let career: Career
    let request: FreeAgentBoardRequest
    let reader: FreeAgentBoardReader
    @State private var loaded: (request: FreeAgentBoardRequest, details: FreeAgentDetails)?

    var body: some View {
        let player = row.player
        let details = loaded.flatMap { $0.request == request ? $0.details : nil }
        let role = details?.quote.role ?? "Loading staff valuation…"
        let value = details.map { money($0.quote.estimate) }
        return NavigationLink {
            FreeAgentFile(player: player, club: request.club)
        } label: {
            HStack(spacing: 8) {
                PlayerHeadshot(athlete: player, career: career, affiliation: "Free agent")
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) {
                        MarketLineText(line: row.line)
                        Text(verbatim: role).font(.subheadline).foregroundStyle(Color.secondary)
                        Text(verbatim: "Age \(player.age)" + (details.map { " · Pot \($0.potential)" } ?? "") + (value.map { " · Value \($0)/yr" } ?? ""))
                            .font(.footnote.weight(.semibold)).foregroundStyle(Color.primary).monospacedDigit()
                    }
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: player.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                            .lineLimit(1).minimumScaleFactor(0.75)
                        Text(verbatim: "\(player.position.rawValue) · \(role)").font(.caption).foregroundStyle(Color.secondary)
                            .lineLimit(1).minimumScaleFactor(0.75)
                        Text(verbatim: details.map { "Pot \($0.potential)" } ?? " ").font(.caption).monospacedDigit()
                            .foregroundStyle(Color.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: String(player.age)).font(.footnote.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(Color.primary)
                        .frame(width: FreeAgentColumn.width(.age), alignment: .trailing)
                    RatingChip(range: row.line.range)
                        .frame(width: FreeAgentColumn.width(.read), alignment: .trailing)
                    Text(verbatim: value ?? "").font(.footnote.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.75)
                        .frame(width: FreeAgentColumn.width(.value), alignment: .trailing)
                }
            }
            // VoiceOver and the UI tests read one line: position, name, overall, job and the staff's figures.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: [row.line.text, role, "Age \(player.age)",
                                                details.map { "Potential \($0.potential)" },
                                                value.map { "Value \($0) a year" }].compactMap { $0 }.joined(separator: ", ")))
        }
        .accessibilityIdentifier("free-agent-\(player.id)")
        .task(id: request) {
            guard loaded?.request != request,
                  let details = await reader.details(in: career, request: request, for: player),
                  !Task.isCancelled else { return }
            loaded = (request, details)
        }
    }
}

/// An available player's file before any offer (#455): his card, ratings, potential and statistics as the
/// GM's staff reads them, with the offer one tap away at the bottom of the screen.
struct FreeAgentFile: View {
    @EnvironmentObject var store: FrontOffice
    let player: Athlete
    let club: Int

    var body: some View {
        AthleteCard(athlete: player, line: store.career?.statistics[player.id])
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let career = store.career, let market = career.market,
                   market.freeAgents.contains(where: { $0.id == player.id }) {
                    let pending = market.offers.contains { $0.playerID == player.id && $0.clubID == club }
                    let value = career.scoutedContractValue(of: player, for: club)
                    VStack(spacing: 6) {
                        HStack {
                            figure("Staff valuation", money(value.estimate) + "/yr")
                            Spacer(minLength: 8)
                            figure("Cap room", money(market.capRoom(for: career.clubs[club])))
                        }
                        // The league takes offers in free agency, the draft, camp and the season (#547).
                        if market.takesOffers {
                            NavigationLink {
                                DealEditor(player: player, club: club, extending: false)
                            } label: {
                                Text(pending ? "Review your offer" : "Make offer")
                                    .fontWeight(.semibold).prominentLabel().frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("make-offer")
                        } else {
                            Text("Signings open with free agency")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Color.secondary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .accessibilityIdentifier("offer-closed")
                        }
                    }
                    .padding(.horizontal).padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial)
                }
            }
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption).foregroundStyle(Color.secondary)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

struct DealEditor: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dynamicTypeSize) private var typeSize
    let player: Athlete
    let club: Int
    let extending: Bool
    @State private var annual = 1.0
    @State private var guarantee = 1.0
    @State private var years = 1
    @State private var shape = SalaryShape.even
    @State private var initialized = false
    @State private var fallback = false
    @State private var releasing: Int?
    /// The offer the GM just sent, until the store has saved it (#499).
    @State private var sent: Sent?
    /// His answer to an offer sent in season or at camp, shown the moment it is back.
    @State private var shownAnswer: OfferAnswer?
    private enum Sent { case forAnswer, forRound }

    /// In season, during the draft and at camp nothing else is waiting on the offer, so he answers at once
    /// (#499, #547). A spring offer waits for the bidding round, when every club's offers are weighed together.
    private func answersAtOnce(_ market: LeagueMarket) -> Bool {
        !extending && [.season, .draft, .camp].contains(market.phase)
    }

    /// Loads one change that would have met his ask into the terms being edited.
    private func load(_ change: OfferAnswer.Change) {
        switch change.name {
        case "Pay per year": annual = Double(change.amount) / 1_000
        case "Total guarantee": guarantee = Double(change.amount) / 1_000
        default: years = change.amount
        }
    }

    var body: some View {
        Group {
            if let career = store.career, let market = career.market {
                let value = career.scoutedContractValue(of: player, for: club, releasing: releasing, extensionMarket: extending ? market : nil)
                let cap = Double(market.adjustedCap(for: club))
                let deal = try? Deal(annual: Int(min(cap + 1, max(0, annual * 1_000)).rounded()), years: years,
                                     guaranteed: Int(min(cap * 7 + 1, max(0, guarantee * 1_000)).rounded()), shape: shape)
                let preview = deal.map { terms in
                    Result { try career.contractOutlook(for: player, club: club, deal: terms, extending: extending, releasing: releasing) }
                }
                let outcome = signingStatus(in: market)
                Form {
                    Section {
                        let signedClub = market.signings?[player.id]?.club
                        let grade = career.displayedProGrade(player, observer: club, onMarket: !extending)
                        let affiliation = extending ? career.clubs[club].name :
                            (market.freeAgents.contains { $0.id == player.id } ? "Free agent" : signedClub.map { career.clubs[$0].name } ?? "Free agent")
                        DealHeaderCard(player: player, career: career, affiliation: affiliation, range: grade.grade, title: grade.label,
                                       figures: headerFigures(value: value, market: market, career: career))
                            .listRowInsets(EdgeInsets()).listRowBackground(Palette.clubGreen)
                        PriorityMeters(priorities: career.contractPriorities(of: player))
                        let priority = value.agentFocus(for: player)
                        SheetFact(label: "Agent priority", value: priority)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Agent priority")
                            .accessibilityValue(priority)
                            .accessibilityIdentifier("contract-agent-priority")
                        if !extending, market.phase == .freeAgency, market.freeAgents.contains(where: { $0.id == player.id }) {
                            // The count only, never the clubs or their terms (#499).
                            let count = store.rivalOfferCount(for: player.id)
                            LabeledContent("Other clubs bidding", value: count.map(String.init) ?? "Checking…")
                                .accessibilityIdentifier("rival-offers")
                        }
                    }
                    if !extending, let answer = career.offerAnswer(for: player.id) {
                        OfferAnswerSections(answer: answer, title: "His last answer") { load($0) }
                    }
                    Section("Offer") {
                        if let term = career.initialRookieTerm(for: player, club: club), !extending {
                            SheetFact(label: "First rookie contract", value: "\(term) years")
                        } else { YearPills(years: $years) }
                        // Each amount can be typed or stepped. The steppers give way to the label at accessibility text sizes.
                        LabeledContent("Annual salary ($M)") {
                            HStack(spacing: 8) {
                                TextField("Salary", value: $annual, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityIdentifier("annual-offer")
                                if !typeSize.isAccessibilitySize {
                                    Stepper("Annual salary", value: $annual, in: 0...Double(market.cap) / 1_000, step: 0.25).labelsHidden()
                                }
                            }
                        }
                        if !typeSize.isAccessibilitySize {
                            MarkedSlider(value: $annual, range: 0...max(1, Double(max(value.estimate, lastOfferAsk(career) ?? 0)) * 1.6 / 1_000), step: 0.05,
                                         label: "Annual salary", marks: salaryMarks(value: value, career: career))
                        }
                        LabeledContent("Total guarantee ($M)") {
                            HStack(spacing: 8) {
                                TextField("Guarantee", value: $guarantee, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                if !typeSize.isAccessibilitySize {
                                    Stepper("Total guarantee", value: $guarantee, in: 0...Double(market.cap) * 7 / 1_000, step: 0.5).labelsHidden()
                                }
                            }
                        }
                        if !typeSize.isAccessibilitySize {
                            MarkedSlider(value: $guarantee, range: 0...max(0.5, annual * Double(years)), step: 0.25, label: "Total guarantee")
                        }
                        if let deal {
                            // The guarantee is part of the whole contract, not a second yearly figure (#478).
                            SheetFact(label: "Total value", value: money(deal.salaries.reduce(0, +)), strong: true)
                                .accessibilityIdentifier("offer-total-value")
                        }
                        Picker("Salary loading", selection: $shape) {
                            ForEach(SalaryShape.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        if !extending && market.offers.contains(where: { offer in
                            market.freeAgents.contains { $0.id == offer.playerID && $0.id != player.id && $0.position == player.position }
                        }) {
                            Toggle("Only if earlier \(player.position.rawValue) offers fall through", isOn: $fallback)
                        }
                    }
                    .disabled(outcome != nil)
                    Section {
                        if let prospect = career.collegeFile(for: player.id) {
                            NavigationLink("Original scouting file") { CollegeScoutingFile(prospect: prospect, career: career) }
                        }
                        if !extending {
                            DisclosureGroup {
                                if let preference = career.coachPreferenceLine(value, observer: club) { Text(preference) }
                                Text(career.proScoutingReport(for: player, observer: club).film)
                                ForEach(career.freeAgentTraitCall(for: player, observer: club).lines, id: \.self) { Text($0) }
                                if let assignment = career.proAssignmentFilm(for: player) { Text(assignment) }
                                if let outlook = career.specialistMarketOutlook(for: player) {
                                    SheetFact(label: "2-year outlook", value: outlook)
                                }
                            } label: {
                                LabeledContent("Scouting report", value: value.roleIncludingReturns)
                            }.accessibilityIdentifier("free-agent-scout-report")
                            ForEach(career.closerLookLines(for: player, observer: club), id: \.self) { Text($0) }
                            if [.freeAgency, .camp].contains(market.phase) && market.freeAgents.contains(where: { $0.id == player.id }) {
                                let remaining = career.closerLooksRemaining(for: club)
                                RowDisclosure(headerIdentifier: "free-agent-closer-look") {
                                    ForEach(career.closerLookOptions(for: player, observer: club)) { option in
                                        if option.answerable && remaining > 0 {
                                            Button(option.summary) {
                                                store.edit(done: "Closer look filed on \(player.name)") {
                                                    try $0.requestCloserLook(playerID: player.id, skill: option.id)
                                                }
                                            }.disabled(store.busy)
                                            .accessibilityIdentifier("closer-look-\(option.id)")
                                        } else {
                                            Text(option.summary).foregroundStyle(.secondary)
                                        }
                                    }
                                } label: {
                                    LabeledContent("Closer look", value: "\(remaining) left this offseason")
                                }
                            }
                        }
                        if let note = value.unsignedMarketNote { Text(note).font(.footnote).foregroundStyle(.secondary) }
                        if let read = career.receiverValuationRead(for: player, club: club, value: value) {
                            DisclosureGroup("Receiver valuation") {
                                ForEach(read.lines, id: \.self) { Text($0) }
                            }
                        }
                    } header: { Text(extending ? "Staff notes" : "Scouting") }
                    if !extending && market.freeAgents.contains(where: { $0.id == player.id }) {
                        ConditionalReleaseSection(career: career, club: club, incoming: player, releasing: $releasing)
                    }
                    if let counter = career.agentCounter(for: player.id, extending: extending) {
                        Section("Agent counteroffer") {
                            SheetNote(tag: "His agent", tone: .info, text: counter.reason)
                            FileTiles(tiles: [
                                FileTile(label: "Per year", value: money(counter.terms.originalAnnual)),
                                FileTile(label: "Term", value: "\(counter.terms.years) yr", note: counter.terms.shape.rawValue),
                                FileTile(label: "Guarantee", value: money(counter.terms.guaranteed)),
                            ])
                            Button("Use counteroffer terms") { setTerms(counter.terms) }
                        }
                    }
                    if let preview, outcome == nil {
                        switch preview {
                        case .success(let outlook):
                            Section {
                                if outlook.seasons.count > 1 && !typeSize.isAccessibilitySize {
                                    CapChargeBars(seasons: outlook.seasons)
                                }
                                if let first = outlook.seasons.first {
                                    capRow(first, weeks: outlook.remainingSalaryWeeks)
                                    let later = Array(outlook.seasons.dropFirst())
                                    if !later.isEmpty {
                                        if let short = later.first(where: { $0.room < 0 }) {
                                            SheetFact(label: "Cap shortfall in \(String(short.year))", value: short.roomLabel, alert: true)
                                        }
                                        DisclosureGroup(later.count == 1 ? "Final year" : "Remaining \(later.count) years") {
                                            ForEach(later) { season in capRow(season) }
                                        }
                                    }
                                }
                            } header: { Text("Annual cap charges") } footer: { Text("Room includes reserves for unsigned picks and open roster spots.") }
                        case .failure(let error):
                            Text(error.localizedDescription)
                        }
                    } else if outcome == nil { Text("Enter a valid salary and a guarantee within the total contract value.") }
                    if let outcome {
                        Section("Done") {
                            Label(outcome, systemImage: "checkmark.circle").accessibilityIdentifier("offer-outcome")
                        }
                    }
                    Section {
                        DisclosureGroup("Valuation details") {
                            let band = "\(player.position.rawValue)-\(Int(value.projectedGrade) / 8)"
                            if let sample = market.comparables?[band], sample.count >= 4,
                               let low = sample.lowerQuartile, let high = sample.upperQuartile {
                                SheetFact(label: "Middle half of comparable deals", value: "\(money(low))–\(money(high))/yr")
                            }
                            Text(value.fit)
                            Text(value.evidence).foregroundStyle(.secondary)
                        }
                    }
                    let receivingJob = career.receivingJob(for: player.position, at: club)
                    if extending || (value.receiving != nil && receivingJob != nil) {
                        Section("Agent’s view") {
                            if extending { SheetFact(label: "Projected job", value: value.roleIncludingReturns) }
                            if let outlook = value.receiving, let job = receivingJob {
                                LabeledContent("Projected QB", value: outlook.quarterbacks)
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityLabel("Projected quarterback")
                                    .accessibilityValue(outlook.quarterbacks)
                                    .accessibilityIdentifier("receiving-qb")
                                DisclosureGroup("Projected role · \(job.role)") {
                                    Text(job.offense)
                                    Text(outlook.practice).font(.headline)
                                    Text(ReceivingOutlook.method).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if outcome == nil {
                        let outlook = try? preview?.get()
                        VStack(spacing: 0) {
                            if let summary = outlook?.partialPaySummary {
                                Text(summary).font(.footnote).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity).padding(.top, 4)
                            }
                            // Why the offer cannot go in yet, shown beside the button.
                            let blocked: String? = outlook == nil ? "Enter terms the club can offer"
                                : (outlook?.needsRosterSpot == true ? "Choose a release to submit"
                                   : (outlook?.fitsCap == true ? nil : "These terms do not fit under the cap"))
                            offerActions(in: market, deal: blocked == nil ? deal : nil, blocked: blocked)
                        }.background(.regularMaterial)
                    }
                }
            }
        }.navigationTitle(extending ? "Extension" : "Contract offer").playerFiles()
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: store.busy) { _, busy in
                guard !busy, let sent else { return }
                self.sent = nil
                guard store.error == nil else { return }
                switch sent {
                case .forAnswer:
                    shownAnswer = store.career?.offerAnswer(for: player.id)
                case .forRound:
                    AccessibilityNotification.Announcement("Offer submitted").post()
                }
            }
            .sheet(item: $shownAnswer) { answer in
                NavigationStack {
                    List {
                        OfferAnswerSections(answer: answer) { change in
                            load(change)
                            shownAnswer = nil
                        }
                    }
                    .navigationTitle(answer.player.name).navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { shownAnswer = nil }.accessibilityIdentifier("offer-answer-done")
                        }
                    }
                }
            }
            .task(id: store.career.flatMap { RivalOfferRead.Key($0) }) {
                if !extending { store.readRivalOffers() }
            }
            .task {
                guard !initialized, let career = store.career else { return }
                let value = career.evaluation(of: player, for: club, extensionMarket: extending ? career.market : nil)
                annual = Double(value.estimate) / 1000
                guarantee = annual
                // A spring offer to a starter-priced player opens at the league's standard terms: three years, two
                // from age 30, half guaranteed (#549). Camp and in-season signings stay at one year.
                if !extending, career.market?.phase == .freeAgency, value.estimate >= 3_000 {
                    years = player.age >= 30 ? 2 : 3
                    guarantee = (annual * Double(years) / 2 * 100).rounded() / 100
                }
                if let rookie = value.undraftedOffer { setTerms(rookie) }
                if let offer = career.market?.offers.first(where: { $0.playerID == player.id && $0.clubID == club }) {
                    setTerms(offer.deal)
                    fallback = offer.fallbackAtPosition == true
                    releasing = offer.releasing
                } else if !extending {
                    releasing = career.agentCounter(for: player.id, extending: false)?.releasing
                    // An offer he did not take starts the next one from the same terms (#549).
                    if let last = career.latestOfferAnswers.first(where: { $0.id == player.id }), last.verdict != .yes,
                       career.market?.freeAgents.contains(where: { $0.id == player.id }) == true {
                        setTerms(last.terms)
                    }
                }
                initialized = true
            }
    }

    /// The figures on the player's card: the staff's value, the club's room, and his ask or counter once he has given one.
    private func headerFigures(value: Valuation, market: LeagueMarket, career: Career) -> [(label: String, value: String)] {
        var figures = [(label: "Staff value", value: money(value.estimate) + "/yr"),
                       (label: "Cap room", value: money(market.capRoom(for: career.clubs[club])))]
        if let ask = lastOfferAsk(career) {
            figures.append((label: "His ask", value: money(ask) + "/yr"))
        } else if let counter = career.agentCounter(for: player.id, extending: extending) {
            figures.append((label: "His counter", value: money(counter.terms.originalAnnual) + "/yr"))
        }
        return figures
    }

    /// His ask from his last answer, in thousands. Nothing is shown before he has answered an offer.
    private func lastOfferAsk(_ career: Career) -> Int? {
        extending ? nil : career.offerAnswer(for: player.id)?.ask
    }

    /// Marks under the salary slider: the staff's value, and his ask or counter once he has given one.
    private func salaryMarks(value: Valuation, career: Career) -> [(title: String, at: Double)] {
        var marks = [(title: "staff value", at: Double(value.estimate) / 1_000)]
        if let ask = lastOfferAsk(career) {
            marks.append((title: "his ask", at: Double(ask) / 1_000))
        } else if let counter = career.agentCounter(for: player.id, extending: extending) {
            marks.append((title: "his counter", at: Double(counter.terms.originalAnnual) / 1_000))
        }
        return marks
    }

    private func signingStatus(in market: LeagueMarket) -> String? {
        if extending {
            func terms(_ deal: Deal) -> String {
                "\(deal.years) yr · \(money(deal.originalAnnual))/yr · \(money(deal.guaranteed)) guaranteed"
            }
            if let deal = market.extensions[player.id] { return "Extension signed · " + terms(deal) }
            if market.phase == .retention && market.renewedDuringRetention?.contains(player.id) == true,
               let deal = market.contracts[player.id] {
                return "Re-signed · " + terms(deal)
            }
        } else if !market.freeAgents.contains(where: { $0.id == player.id }) {
            if let signed = market.signings?[player.id], let career = store.career {
                return "Signed with \(career.clubs[signed.club].name). \(signed.reason)"
            }
            return "This player has left free agency."
        }
        return nil
    }

    private func offerActions(in market: LeagueMarket, deal: Deal?, blocked: String?) -> some View {
        let pending = market.offers.contains { $0.playerID == player.id && $0.clubID == club }
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        let instant = answersAtOnce(market)
        return VStack(spacing: 4) {
          // A spring offer waits for the round. Say that it went in, and how many other clubs he is hearing from (#499).
          if pending, !instant, !extending {
              let rivals = store.rivalOfferCount(for: player.id).map { " · " + RivalOfferRead.line($0) } ?? ""
              Label("Offer submitted" + rivals, systemImage: "checkmark.circle.fill")
                  .font(.footnote.weight(.semibold)).foregroundStyle(Color.primary)
                  .lineLimit(2).minimumScaleFactor(0.8)
                  // One element that reads the sentence, not the checkmark and the text apart.
                  .accessibilityElement(children: .ignore)
                  .accessibilityLabel(Text(verbatim: "Offer submitted" + rivals))
                  .accessibilityIdentifier("offer-submitted")
              Text("He answers when bidding round \(market.round) is resolved.")
                  .font(.caption).foregroundStyle(Color.secondary)
          }
          // During the draft the offer form works as it does at camp. Say when he answers (#547).
          if market.phase == .draft, !extending {
              Text("He answers as soon as you submit. Other clubs wait until after the draft to shop, but one with a job for him can still outbid you.")
                  .font(.caption).foregroundStyle(Color.secondary)
                  .accessibilityIdentifier("draft-offer-rule")
          }
          // The terms stay in view beside the button while the form scrolls.
          if let blocked, initialized {
              Label(blocked, systemImage: "exclamationmark.circle").font(.footnote.weight(.semibold))
                  .foregroundStyle(Color.primary).accessibilityIdentifier("offer-blocked")
          } else if let deal, initialized {
              Text("\(deal.years) yr · \(money(deal.originalAnnual))/yr · \(money(Int((guarantee * 1_000).rounded()))) guaranteed")
                  .font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                  .accessibilityIdentifier("offer-summary")
          }
          layout {
            Button {
                guard let deal else { return }
                if !extending { sent = instant ? .forAnswer : .forRound }
                store.edit(feedback: extending ? .signing : .offer) {
                    if extending { try $0.negotiateExtension(player.id, deal: deal) }
                    else {
                        try $0.makeOffer(to: player.id, deal: deal, fallback: fallback, releasing: releasing)
                        // One tap sends the offer and brings back his answer (#499).
                        if instant { try $0.resolveMarketRound() }
                    }
                }
            } label: {
                Text(extending ? "Offer extension" : (pending ? (instant ? "Get his answer" : "Update offer") : "Submit offer"))
                    .fontWeight(.semibold).prominentLabel().frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(OfferButtonStyle())
            .disabled(deal == nil || !initialized)
            if pending {
                Button("Withdraw offer") {
                    store.edit(done: "Offer to \(player.name) withdrawn") { $0.withdrawOffer(to: player.id) }
                }
                    .frame(minHeight: 44)
            }
          }
        }
        .disabled(store.busy)
        .padding(.horizontal).padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }

    /// One season of the offer: the year and its cap charge on one line, then the room it leaves and what a cut would cost.
    private func capRow(_ season: ContractSeason, weeks: Int? = nil) -> some View {
        let title = weeks.map { $0 == 0 ? "Postseason signing pay" : "\(season.year) · \($0) salary \($0 == 1 ? "week" : "weeks")" } ?? String(season.year)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: title).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text(verbatim: contractDollars(season.salary)).font(.system(.body, design: .serif).bold()).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            SheetFact(label: "Room after deal", value: season.roomLabel, alert: season.room < 0)
                .accessibilityIdentifier("contract-room-\(season.year)")
            SheetFact(label: "Owed if cut afterward", value: contractDollars(season.guaranteeAfterSeason))
        }
    }

    private func setTerms(_ deal: Deal) {
        annual = Double(deal.originalAnnual) / 1000
        guarantee = Double(deal.guaranteed) / 1000
        years = deal.years
        shape = deal.shape
    }
}

/// The offer button stays readable when it is off: a gray fill, an outline and full-strength text in Light,
/// Dark and at accessibility text sizes. The line above it says why it is off.
private struct OfferButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        configuration.label
            .foregroundStyle(enabled ? Palette.prominentLabel : Color.primary)
            .background(enabled ? Palette.primaryFill : Color(uiColor: .systemGray5), in: shape)
            .overlay { if !enabled { shape.strokeBorder(Color.secondary, lineWidth: 1) } }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct ConditionalReleaseSection: View {
    let career: Career
    let club: Int
    let incoming: Athlete
    @Binding var releasing: Int?

    var body: some View {
        let options = career.releaseOptions(for: incoming, club: club)
        let chosen = options.first { $0.id == releasing }
        Section("Roster spot") {
            Picker("Release if signed", selection: $releasing) {
                Text("Keep current roster").tag(Optional<Int>.none)
                if let releasing, chosen == nil { Text("Agreed release unavailable").tag(Optional(releasing)) }
                ForEach(options) { option in Text(option.label).tag(Optional(option.id)) }
            }.pickerStyle(.navigationLink).accessibilityIdentifier("conditional-release")
            if let chosen {
                Text(chosen.summary)
                Text("\(career.inlineNameWithOverall(chosen.player, observer: club)) stays on your roster until \(career.inlineNameWithOverall(incoming, observer: club)) accepts.").foregroundStyle(.secondary)
            } else if career.clubs[club].players.count >= (career.market?.phase == .season ? 53 : 90) {
                Text("Your roster is full. Choose who gives up his spot if the player signs.")
            }
        }
    }
}

struct DraftRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var position: Position? = nil
    @State private var boardRole: String?
    private enum BoardList: String, CaseIterable {
        case all = "All", pinned = "Pinned", scouted = "Scouted"

        func includes(_ prospect: Prospect) -> Bool {
            switch self {
            case .all: true
            case .pinned: prospect.pinned
            case .scouted: !prospect.visits.isEmpty
            }
        }
    }
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var boardList = BoardList.all
    private enum Order: String, CaseIterable { case publicBoard = "Public board", staff = "Staff projection", potential = "Potential", confidence = "Staff confidence", boardFit = "Board role grade", advice = "Staff recommendation" }
    @State private var order = Order.publicBoard
    @State private var revision = UUID()
    @State private var ranker = Ranker()
    @State private var ranked: (request: RankingRequest, rows: [RankedProspect])?
    @State private var preparedAdvice: (request: AdviceRequest, snapshot: AdviceSnapshot)?
    /// Draft day's lists (#482): who is left, every selection so far, and the club's own class.
    private enum RoomTab: String, CaseIterable { case available = "Available", picks = "Picks", ourClass = "Our class" }
    @State private var roomTab = RoomTab.available
    /// Draft day is live (#490): while this plays, rival picks come in one at a time.
    @State private var reelPlaying = false
    @State private var reelSpeed = 1
    private struct ReelPlayback: Equatable { let playing: Bool; let speed: Int }
    @State private var pickSession = DraftPickSession()
    @State private var selectedProspect: Prospect?
    @State private var tradingPick: PickRight?
    @State private var reviewingClockBid = false
    @State private var pendingTrade: PickRight?
    @State private var filtersOpen = false
    @State private var searchText = ""
    @State private var searching = false

    @FocusState private var searchFocused: Bool

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Name, school, position or role", text: $searchText)
                .accessibilityLabel("Search draft board").accessibilityIdentifier("prospect-query")
                .focused($searchFocused)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.search).onSubmit { searchFocused = false }
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    searchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Clear search").accessibilityIdentifier("clear-prospect-query")
            }
        }
        .padding(.horizontal).frame(minHeight: 48)
        .background(.bar)
        .onAppear { searchFocused = true }
    }

    private var positionFilter: some View {
        DraftFilterMenu("Position", value: position?.rawValue ?? "All") {
            Picker("Position", selection: $position) {
                Text("All").tag(Optional<Position>.none)
                ForEach(Position.allCases) { Text($0.rawValue).tag(Optional($0)) }
            }.pickerStyle(.inline)
        }.accessibilityIdentifier("board-position")
    }

    @ViewBuilder private var listPicker: some View {
        if typeSize.isAccessibilitySize {
            DraftFilterMenu("Show prospects", value: boardList.rawValue) {
                ForEach(BoardList.allCases, id: \.self) { list in
                    Button(list.rawValue) { boardList = list }
                }
            }.accessibilityIdentifier("board-list")
        } else {
            Picker("Show prospects", selection: $boardList) {
                ForEach(BoardList.allCases, id: \.self) { list in Text(list.rawValue).tag(list) }
            }.pickerStyle(.segmented).accessibilityIdentifier("board-list")
        }
    }

    @ViewBuilder private var filters: some View {
        positionFilter
        if let position, order != .boardFit {
            DraftFilterMenu("Football role", value: boardRole ?? "Overall") {
                Picker("Football role", selection: $boardRole) {
                    Text("Overall").tag(Optional<String>.none)
                    ForEach(PlayerRole.options(at: position), id: \.name) { role in
                        Text(role.name).tag(Optional(role.name))
                    }
                }.pickerStyle(.inline)
            }
        }
        DraftFilterMenu("Board order", value: order.rawValue) {
            Picker("Board order", selection: $order) {
                ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.inline)
        }.accessibilityIdentifier("board-order")
    }

    /// The selection made most recently in this draft.
    private func latestPick(_ board: DraftOffice) -> Prospect? {
        board.selected.filter { $0.draftSlot != nil }.max { ($0.draftSlot ?? 0) < ($1.draftSlot ?? 0) }
    }

    /// Lets the next rival selection in while the GM watches. His own clock, an open file or a trade holds the draft.
    private func stepDraft() {
        guard let career = store.career, career.market?.phase == .draft, let board = career.draft,
              let pick = board.onClock, pick.owner != club else { reelPlaying = false; return }
        let session = pickSession
        let nextPick: (inout Career) throws -> Void = { try session.advance(&$0) }
        // The last pick also opens training camp, which takes long enough to show the spinner.
        if board.cursor + 1 >= board.order.count {
            store.edit(nextPick)
        } else {
            store.step(nextPick)
        }
    }

    private var sortColumn: Int {
        switch order {
        case .publicBoard: 0
        case .staff: 1
        case .potential: 2
        default: -1
        }
    }

    @ViewBuilder private func boardControls(_ board: DraftOffice, career: Career, phase: LeaguePhase?) -> some View {
        Section {
            let assignments = board.remainingVisits == 1 ? "1 scouting assignment left" : "\(board.remainingVisits) scouting assignments left"
            if let pick = board.onClock {
                // On his own clock the GM trades the pick from the card itself, so the board's first prospect
                // still shows above the bar (#490). A rival's offer for the pick shows in the card too.
                let ours = pick.owner == club
                let bid = ours ? career.currentClockBid : nil
                let trade: (() -> Void)? = ours && bid == nil ? { tradingPick = pick } : nil
                let offer = bid.map { (buyer: $0.buyer, summary: career.draftBidSummary($0), review: { reviewingClockBid = true }) }
                DraftClockCard(board: board, career: career, club: club, assignments: assignments, trade: trade, offer: offer)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(pick.owner == club ? Palette.lime : Palette.clubGreen)
            } else if !board.order.isEmpty {
                Text(career.campRecruitingNotice ?? "Draft complete").font(.headline).accessibilityIdentifier("draft-complete")
            } else {
                let rights = career.availablePicks(club).filter { $0.year == board.year }
                    .sorted { ($0.round, $0.compensatory ?? 0) < ($1.round, $1.compensatory ?? 0) }
                ScoutingBoardCard(club: club, assignments: assignments, picks: rights.map { pick in
                    (label: career.knownDraftSlot(pick).map { "#\($0.slot)" } ?? "R\(pick.round)", first: pick.round == 1)
                })
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Palette.clubGreen)
            }
            if !board.order.isEmpty {
                let latest = latestPick(board)
                NavigationLink { DraftTrackerRoom(club: club) } label: {
                    if let latest {
                        DraftReelCard(prospect: latest, career: career, club: club, position: "LATEST")
                    } else {
                        Text("Draft tracker")
                    }
                }
                .accessibilityLabel(Text("Draft tracker"))
                .accessibilityValue(Text(verbatim: latest.map {
                    "Latest pick: " + DraftSelectionRow.spokenLine($0, career: career, club: club)
                } ?? ""))
                .accessibilityIdentifier("draft-latest-pick")
            }
            if board.onClock != nil {
                if let trade = career.latestDraftTradeNote(for: club) {
                    Text(trade).font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("draft-trade-header")
                }
            }
            if !board.order.isEmpty, let notice = board.tradedPinNotice(for: club) {
                NavigationLink(notice) { DraftTrackerRoom(club: club, tradePinsOnly: true) }
            }
            if phase == .draft {
                Picker("Draft lists", selection: $roomTab) {
                    ForEach(RoomTab.allCases, id: \.self) { tab in Text(tab.rawValue).tag(tab) }
                }.pickerStyle(.segmented).accessibilityIdentifier("draft-room-lists")
            } else {
                listPicker
            }
            if phase != .draft || roomTab == .available {
                PositionChips(position: $position)
                RowDisclosure(isExpanded: $filtersOpen, headerIdentifier: "draft-board-filters") {
                    if phase == .draft { listPicker }
                    filters
                } label: {
                    let subset = phase == .draft && boardList != .all ? boardList.rawValue : nil
                    LabeledContent("Board filters", value: [position?.rawValue, boardRole, subset, order.rawValue].compactMap { $0 }.joined(separator: " · "))
                }
                if !typeSize.isAccessibilitySize {
                    BoardColumnHeader(active: sortColumn) { column in
                        order = column == 0 ? .publicBoard : (column == 1 ? .staff : .potential)
                    }
                    .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16))
                }
            }
        }
    }

    /// Every selection so far, newest first.
    @ViewBuilder private func pickRows(_ board: DraftOffice, career: Career) -> some View {
        let picks = board.selected.filter { $0.draftSlot != nil }.sorted { ($0.draftSlot ?? 0) > ($1.draftSlot ?? 0) }
        if picks.isEmpty { Text("No selections yet.").foregroundStyle(.secondary) }
        ForEach(picks) { prospect in
            NavigationLink {
                ProspectCard(club: club, prospectID: prospect.id)
            } label: {
                DraftSelectionRow(prospect: prospect, career: career, club: club)
            }
            .accessibilityLabel(Text(verbatim: DraftSelectionRow.spokenLine(prospect, career: career, club: club)))
            .accessibilityIdentifier("pick-\(prospect.id)")
        }
    }

    /// The club's own class: the players it has taken, by true rating, then the picks it still holds.
    @ViewBuilder private func classRows(_ board: DraftOffice, career: Career) -> some View {
        let made = board.selected.filter { $0.teamID == club && $0.draftSlot != nil }.sorted { ($0.draftSlot ?? 0) < ($1.draftSlot ?? 0) }
        ForEach(made) { prospect in
            NavigationLink {
                // His own pick opens the player file with true ratings (#239, #554). The file links the scouting report.
                if let player = career.clubs[club].players.first(where: { $0.id == prospect.id }) {
                    AthleteCard(athlete: player, line: career.statistics[player.id])
                } else {
                    ProspectCard(club: club, prospectID: prospect.id)
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    DraftSelectionRow(prospect: prospect, career: career, club: club)
                    if let player = career.clubs[club].players.first(where: { $0.id == prospect.id }) {
                        Text(verbatim: "Potential \(career.potentialRead(of: player, observer: club).text)")
                            .font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Color("PitchAccent"))
                    }
                }
            }
            .accessibilityIdentifier("class-\(prospect.id)")
        }
        ForEach(board.remainingPicks(for: club), id: \.slot) { pick in
            HStack(spacing: 8) {
                Text(verbatim: "#\(pick.slot)").font(.subheadline.weight(.bold)).monospacedDigit()
                    .foregroundStyle(Color.secondary).frame(width: 38, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Round \(pick.round) · open pick").font(.subheadline.weight(.semibold))
                    Text(verbatim: pick.terms).font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// The bar pinned under draft day's lists. On a rival's clock it runs the live draft: play, one pick at a time,
    /// or straight to the GM's turn. On his own clock it offers the top of his board.
    @ViewBuilder private func reelBar(advice: AdviceSnapshot?) -> some View {
        if !searching, let career = store.career, career.market?.phase == .draft, let board = career.draft,
           let pick = board.onClock {
            Group {
                if pick.owner != club {
                    HStack(spacing: 6) {
                        Button { reelPlaying.toggle() } label: {
                            Label(reelPlaying ? "Pause" : "Play", systemImage: reelPlaying ? "pause.fill" : "play.fill")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(Palette.prominentLabel)
                        }
                        .accessibilityIdentifier("draft-reel-play")
                        reelButton("Next pick", identifier: "draft-next-pick") { stepDraft() }
                        // With no picks left the same button runs the draft out (#555).
                        reelButton(board.remainingPicks(for: club).isEmpty ? "Finish draft" : "My pick", identifier: "draft-my-pick") {
                            store.edit { try $0.advanceDraft() }
                        }
                        Button { reelSpeed = reelSpeed == 1 ? 2 : (reelSpeed == 2 ? 4 : 1) } label: {
                            Text(verbatim: "\(reelSpeed)x").font(.subheadline.weight(.bold)).monospacedDigit()
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.secondary))
                        }
                        .accessibilityLabel("Draft speed").accessibilityValue("\(reelSpeed) times")
                    }
                } else if advice == nil {
                    ProgressView("Reading draft board…")
                        .frame(maxWidth: .infinity, minHeight: 48)
                } else if let top = advice?.choice {
                    Button { searchFocused = false; selectedProspect = top.prospect } label: {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: "\(top.pinned ? "Top pin" : "Staff pick"): \(top.prospect.athlete.position.rawValue) \(top.prospect.athlete.name)")
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                Text(verbatim: top.reason).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            Spacer(minLength: 4)
                            Text(verbatim: top.range).monospacedDigit()
                        }
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(Palette.prominentLabel)
                    }
                    .accessibilityIdentifier("top-of-board")
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(.bar)
        }
    }

    private func reelButton(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button {
            reelPlaying = false
            action()
        } label: {
            Text(verbatim: title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private func campRookies(_ career: Career) -> some View {
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let rookies = career.undraftedRookies.filter { rookie in
            boardList.includes(rookie.prospect) && (position == nil || rookie.player.position == position)
                && (term.isEmpty || [rookie.player.name, rookie.player.position.rawValue, rookie.prospect.school,
                                     rookie.status, rookie.prospect.evaluationRole(in: career.clubs[club].plan).name]
                                      .contains { $0.localizedStandardContains(term) })
        }
        if !searching {
            Section {
                Text("Draft complete").font(.headline).accessibilityIdentifier("draft-complete")
                if let notice = career.campRecruitingNotice {
                    Text(notice).font(.subheadline).foregroundStyle(Color.secondary)
                }
                if let notice = career.draft?.tradedPinNotice(for: club) {
                    NavigationLink(notice) { DraftTrackerRoom(club: club, tradePinsOnly: true) }
                }
                NavigationLink("Draft tracker") { DraftTrackerRoom(club: club) }
                RowDisclosure("Filters", isExpanded: $filtersOpen) {
                    positionFilter
                    listPicker
                }
            }
        }
        // The class he just drafted leads the screen once the draft is over (#553).
        if !searching, let board = career.draft, board.selected.contains(where: { $0.teamID == club && $0.draftSlot != nil }) {
            Section("Our draft class") { classRows(board, career: career) }
        }
        Section("Undrafted rookies · \(rookies.count)") {
            if rookies.isEmpty { Text("No matching rookies").foregroundStyle(.secondary) }
            ForEach(rookies) { rookie in
                NavigationLink {
                    if rookie.available {
                        FreeAgentFile(player: rookie.player, club: club)
                    } else {
                        AthleteCard(athlete: rookie.player, line: career.statistics[rookie.id], depthClub: rookie.club)
                    }
                } label: {
                    HStack {
                        PlayerHeadshot(athlete: rookie.player, career: career, affiliation: rookie.prospect.school)
                        VStack(alignment: .leading, spacing: 2) {
                            MarketLineText(line: career.marketLine(for: rookie.player, observer: club))
                            Text(rookie.status).font(.subheadline)
                            Text([rookie.prospect.school, rookie.prospect.boardRole].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if rookie.prospect.pinned { Image(systemName: "pin.fill").accessibilityLabel("Pinned") }
                    }
                }.accessibilityIdentifier("undrafted-rookie-\(rookie.id)")
            }
        }
    }

    private struct RankingRequest: Equatable {
        let career: UUID
        let revision: UUID
        let club: Int
        let order: Order
        let position: Position?
        let role: String?
        let list: BoardList
        let term: String

        var focus: PlayerRole? {
            position.flatMap { position in PlayerRole.options(at: position).first { $0.name == role } }
        }

        func includes(_ prospect: Prospect, plan: StaffPlan) -> Bool {
            guard prospect.teamID == nil, list.includes(prospect),
                  position == nil || prospect.athlete.position == position else { return false }
            if term.isEmpty { return true }
            return [prospect.athlete.name, prospect.school, prospect.athlete.position.rawValue,
                    prospect.evaluationRole(in: plan).name].contains { $0.localizedStandardContains(term) }
        }

        func projectionRole(for prospect: Prospect, plan: StaffPlan, focus: PlayerRole?) -> PlayerRole? {
            if order == .boardFit || (order == .publicBoard && focus == nil && prospect.boardRole != nil) {
                return prospect.evaluationRole(in: plan)
            }
            return focus
        }
    }

    private struct RankedProspect: Identifiable {
        let prospect: Prospect
        let estimate: ScoutingEstimate?

        var id: Int { prospect.id }
    }

    private struct AdviceRequest: Equatable {
        let career: UUID
        let revision: UUID
        let club: Int
    }

    private struct ClockRecommendation {
        let prospect: Prospect
        let range: String
        let reason: String
        let pinned: Bool
    }

    private struct AdviceSnapshot {
        let entries: [Int: (rank: Int, reason: String)]
        let choice: ClockRecommendation?

        func rank(of id: Int) -> Int {
            entries[id]?.rank ?? .max
        }
    }

    private actor Ranker {
        func advice(for board: DraftOffice, in career: Career, club: Int) -> AdviceSnapshot? {
            guard !Task.isCancelled else { return nil }
            let recommendations = career.staffDraftAdvice(for: club)
            guard !Task.isCancelled else { return nil }
            let entries = Dictionary(recommendations.enumerated().map {
                ($0.element.id, (rank: $0.offset, reason: $0.element.reason))
            }, uniquingKeysWith: { first, _ in first })
            let pins = Set(board.board.lazy.filter { $0.teamID == nil && $0.pinned }.map(\.id))
            let choice = recommendations.first { pins.isEmpty || pins.contains($0.id) }.flatMap { candidate -> ClockRecommendation? in
                guard let prospect = board.board.first(where: { $0.id == candidate.id }) else { return nil }
                return ClockRecommendation(prospect: prospect, range: career.marketLine(for: prospect, observer: club).range,
                                           reason: candidate.reason, pinned: !pins.isEmpty)
            }
            return AdviceSnapshot(entries: entries, choice: choice)
        }

        func rows(for board: DraftOffice, in career: Career, request: RankingRequest) -> [RankedProspect]? {
            let plan = career.clubs[request.club].plan
            let focus = request.focus
            var ranked: [(row: RankedProspect, grade: Int)] = []
            for prospect in board.board {
                guard !Task.isCancelled else { return nil }
                guard request.includes(prospect, plan: plan) else { continue }
                if request.order == .potential {
                    let high = career.potentialRead(of: prospect, observer: request.club).high
                    ranked.append((RankedProspect(prospect: prospect, estimate: nil), high))
                } else {
                    let role = request.projectionRole(for: prospect, plan: plan, focus: focus)
                    let estimate = career.prospectEstimate(for: prospect, observer: request.club, role: role)
                    ranked.append((RankedProspect(prospect: prospect, estimate: estimate), estimate.midpoint))
                }
            }
            guard !Task.isCancelled else { return nil }
            return ranked.sorted { a, b in
                if request.order == .confidence, let left = a.row.estimate, let right = b.row.estimate,
                   left.uncertainty != right.uncertainty {
                    return left.uncertainty < right.uncertainty
                }
                if a.grade != b.grade { return a.grade > b.grade }
                return a.row.id < b.row.id
            }.map(\.row)
        }
    }

    /// The role projection under a prospect's school, when the board is asking about a role.
    private func roleLine(_ row: RankedProspect, career: Career, request: RankingRequest,
                          plan: StaffPlan, focus: PlayerRole?) -> String? {
        let prospect = row.prospect
        let boardRole = prospect.evaluationRole(in: plan)
        let matchesRole = !request.term.isEmpty && boardRole.name.localizedStandardContains(request.term)
        guard matchesRole || focus != nil || request.order != .publicBoard || prospect.boardRole != nil
                || !prospect.visits.isEmpty else { return nil }
        let projection = request.projectionRole(for: prospect, plan: plan, focus: focus)
        let role = matchesRole ? boardRole : projection
        let estimate = (role?.name == projection?.name ? row.estimate : nil)
            ?? career.prospectEstimate(for: prospect, observer: request.club, role: role)
        return role.map { "\($0.name) \(estimate.low)–\(estimate.high) · \(estimate.confidence)" } ?? "Overall · \(estimate.confidence)"
    }

    @ViewBuilder private func prospectRows(_ board: DraftOffice, career: Career, request: RankingRequest,
                                           showingResults: Bool, advice: AdviceSnapshot?) -> some View {
        let focus = request.focus
        if let position, !showingResults {
            LabeledContent("\(position.rawValue) draft supply", value: (board.remainingSupply[position] ?? DraftSupply()).summary)
        }
        let plan = career.clubs[club].plan
        let available: [RankedProspect]? = switch request.order {
        case .publicBoard:
            board.board.filter { request.includes($0, plan: plan) }
                .sorted { ($0.publicRank ?? $0.id) < ($1.publicRank ?? $1.id) }
                .map { RankedProspect(prospect: $0, estimate: nil) }
        case .advice:
            advice.map { prepared in
                board.board.filter { request.includes($0, plan: plan) }
                    .sorted {
                        let left = prepared.rank(of: $0.id)
                        let right = prepared.rank(of: $1.id)
                        return left != right ? left < right : $0.id < $1.id
                    }
                    .map { RankedProspect(prospect: $0, estimate: nil) }
            }
        default:
            ranked.flatMap { $0.request == request ? $0.rows : nil }
        }
        if let available, available.isEmpty {
            if !showingResults && position == nil && boardList == .scouted {
                Text("No available prospects with filed reports").foregroundStyle(.secondary)
            } else if !showingResults && position == nil && boardList == .pinned {
                Text("No available pinned prospects").foregroundStyle(.secondary)
            } else {
                Text("No matching prospects").foregroundStyle(.secondary)
            }
        } else if available == nil {
            ProgressView("Ranking prospects…")
        }
        ForEach(available ?? []) { row in
            let p = row.prospect
            let line = request.order == .advice ? advice?.entries[p.id]?.reason
                : roleLine(row, career: career, request: request, plan: plan, focus: focus)
            Button { searchFocused = false; selectedProspect = p } label: {
                ProspectBoardRow(prospect: p, career: career, club: club, roleLine: line)
            }
            .accessibilityLabel(Text(verbatim: ProspectBoardRow.spokenLine(p, career: career, club: club, roleLine: line)))
            .accessibilityIdentifier("prospect-\(p.id)")
        }
    }

    var body: some View {
        let career = store.career
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let showingResults = searching || !term.isEmpty
        let drafting = career?.market?.phase == .draft
        let request = career.map {
            RankingRequest(career: $0.id, revision: revision, club: club, order: order,
                           position: position, role: boardRole, list: boardList, term: term)
        }
        let showsProspects = career?.market?.phase != .camp && (!drafting || showingResults || roomTab == .available)
        let staffRequest = showsProspects && order != .publicBoard && order != .advice && career?.draft != nil ? request : nil
        let adviceRequest: AdviceRequest? = career.flatMap { career in
            guard let board = career.draft else { return nil }
            let ownClock = !searching && drafting && board.onClock?.owner == club
            guard ownClock || (showsProspects && order == .advice) else { return nil }
            return AdviceRequest(career: career.id, revision: revision, club: club)
        }
        let advice = preparedAdvice.flatMap { $0.request == adviceRequest ? $0.snapshot : nil }
        List {
            if let career, career.market?.phase == .camp {
                campRookies(career)
            } else if let career, let board = career.draft, let request {
                if !showingResults {
                    boardControls(board, career: career, phase: career.market?.phase)
                } else if position != nil || boardList != .all {
                    Text([position?.rawValue, boardList == .all ? nil : boardList.rawValue].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if drafting && !showingResults && roomTab == .picks {
                    pickRows(board, career: career)
                } else if drafting && !showingResults && roomTab == .ourClass {
                    classRows(board, career: career)
                } else {
                    prospectRows(board, career: career, request: request, showingResults: showingResults, advice: advice)
                }
            }
        }
        // The board's controls and its first prospects share one screen, on draft day too.
        .listSectionSpacing(.compact)
        .navigationTitle(store.career?.market?.phase == .camp ? "Undrafted rookies" : "Draft board").playerFiles().navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        searchText = ""
                        searching.toggle()
                    } label: {
                        Image(systemName: searching ? "xmark" : "magnifyingglass")
                    }
                    .accessibilityLabel(searching ? "Close search" : "Search draft board")
                    .accessibilityIdentifier("search-draft-board")
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if searching { searchField }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { reelBar(advice: advice) }
            .onReceive(store.$career.dropFirst()) { _ in
                revision = UUID()
                ranked = nil
                preparedAdvice = nil
            }
            .task(id: adviceRequest) {
                guard let career, let board = career.draft, let request = adviceRequest,
                      preparedAdvice?.request != request,
                      let snapshot = await ranker.advice(for: board, in: career, club: request.club),
                      !Task.isCancelled, store.career?.id == request.career,
                      revision == request.revision else { return }
                preparedAdvice = (request, snapshot)
            }
            .task(id: staffRequest) {
                guard let career, let board = career.draft, let request = staffRequest,
                      ranked?.request != request,
                      let rows = await ranker.rows(for: board, in: career, request: request),
                      !Task.isCancelled, store.career?.id == request.career,
                      revision == request.revision else { return }
                ranked = (request, rows)
            }
            .task(id: ReelPlayback(playing: reelPlaying, speed: reelSpeed)) {
                guard reelPlaying else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(1400 / max(1, reelSpeed)))
                    if Task.isCancelled { return }
                    guard store.career?.market?.phase == .draft, let pick = store.career?.draft?.onClock, pick.owner != club else {
                        reelPlaying = false
                        return
                    }
                    // An open scouting report or trade sheet holds the draft, and so does a pick still being saved.
                    if selectedProspect != nil || tradingPick != nil || store.busy || store.stepping { continue }
                    stepDraft()
                }
            }
            .onChange(of: position) { _, _ in boardRole = nil }
            .sheet(isPresented: $reviewingClockBid, onDismiss: {
                if let pick = pendingTrade { pendingTrade = nil; tradingPick = pick }
            }) {
                if let career = store.career, let bid = career.currentClockBid {
                    DraftClockOfferSheet(career: career, bid: bid,
                        accept: { reviewingClockBid = false; store.edit { try $0.acceptDraftClockBid(bid.key) } },
                        keep: { reviewingClockBid = false; store.edit { try $0.declineDraftClockBid(bid.key) } },
                        build: { pendingTrade = career.draft?.onClock; reviewingClockBid = false },
                        back: { reviewingClockBid = false })
                }
            }
            .sheet(item: $tradingPick) { pick in
                NavigationStack {
                    DraftTradePartnersRoom(pick: pick)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back to board") { tradingPick = nil } } }
                }
            }
            .sheet(item: $selectedProspect) { player in
                NavigationStack {
                    ProspectCard(club: club, prospectID: player.id)
                        // An icon keeps the "Scouting report" title whole between this and Compare (#531).
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button { selectedProspect = nil } label: { Label("Back to board", systemImage: "chevron.down") }
                            }
                        }
                }
            }
            .onChange(of: store.career?.draft?.cursor) { _, cursor in
                guard let cursor, let board = store.career?.draft else { reelPlaying = false; return }
                // Play stops when the GM's turn comes up or the draft ends.
                if board.onClock?.owner == club || board.onClock == nil { reelPlaying = false }
                if let pick = tradingPick, pick.id != board.onClock?.id { tradingPick = nil }
                if let player = selectedProspect, board.board.first(where: { $0.id == player.id })?.teamID != nil { selectedProspect = nil }
                guard UIAccessibility.isVoiceOverRunning, board.onClock == nil || board.onClock?.owner == club else { return }
                let text = cursor == board.order.count ? "Draft complete." : "Your club is on the clock at pick \(cursor + 1)."
                UIAccessibility.post(notification: .announcement, argument: text)
            }
    }
}

struct ProspectRatings: View {
    let prospect: Prospect
    let observer: Int
    @State private var showGrowth = false

    var body: some View {
        let drafted = prospect.draftSlot != nil
        let ratings = drafted ? prospect.originalSkillRatings(observer: observer) : prospect.displayedSkillRatings(observer: observer)
        let hasGrowth = ratings.contains { $0.twoYearChange != nil }
        List {
            Section(prospect.marketLine(observer: observer).text) {
                if hasGrowth {
                    Picker("Rating view", selection: $showGrowth) {
                        Text(drafted ? "Draft day" : "Today").tag(false)
                        Text("2-year growth").tag(true)
                    }.pickerStyle(.segmented)
                }
                ForEach(ratings) { rating in
                    let estimate = if let low = rating.low, let high = rating.high {
                        rating.publicTape == true ? "\(low)–\(high) · public tape" : "\(low)–\(high)"
                    } else { "Unscouted" }
                    let change = rating.twoYearChange ?? "No projection"
                    let reading = if showGrowth && hasGrowth, rating.low != nil {
                        drafted ? "\(estimate) at draft · \(change)" : "\(estimate) today · \(change)"
                    } else { estimate }
                    LabeledContent(rating.label, value: reading)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("skill-projection-\(rating.id)")
                }
                if drafted && ratings.isEmpty { Text("No individual skills were graded before the pick.") }
                if showGrowth && hasGrowth {
                    Text("Typical change in rating points. Reps, coaching and health affect growth.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            DisclosureGroup("Sources and next visits") {
                ForEach(ratings) { rating in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(rating.label).font(.headline)
                        Text(rating.evidence).foregroundStyle(.secondary)
                    }
                }
            }
        }.navigationTitle("Individual ratings").playerFiles().navigationBarTitleDisplayMode(.inline)
    }
}

struct ProspectCard: View {
    @EnvironmentObject var store: FrontOffice
    let club, prospectID: Int
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var rationale = ""
    @State private var question = ""
    @State private var pendingPick: MoveConfirmation?
    var body: some View {
        VStack(spacing: 0) {
            report
            draftAction
        }.navigationTitle("Scouting report").playerFiles().navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let career = store.career, career.market?.phase != .camp, let board = career.draft,
                   let prospect = board.board.first(where: { $0.id == prospectID }),
                   board.board.contains(where: { $0.teamID == nil && $0.id != prospect.id && $0.athlete.position == prospect.athlete.position }) {
                    NavigationLink {
                        DraftComparisonRoom(club: club, prospectID: prospect.id)
                    } label: {
                        if typeSize.isAccessibilitySize { Image(systemName: "rectangle.split.2x1") }
                        else { Text("Compare") }
                    }
                    .accessibilityLabel("Compare prospects")
                    .accessibilityIdentifier("compare-prospects")
                }
            }
        }
    }

    private var report: some View {
        List {
            if let career = store.career, let board = career.draft, let p = board.board.first(where: { $0.id == prospectID }) {
                let openFile = p.teamID == nil && career.market?.phase != .camp
                let assignments = openFile ? p.scoutingAssignments : []
                let scheme = PlayerRole.preferred(at: p.athlete.position, in: career.clubs[club].plan)
                let roles = PlayerRole.options(at: p.athlete.position)
                let boardRole = p.evaluationRole(in: career.clubs[club].plan)
                Section {
                    if p.teamID == nil {
                        ProspectHero(prospect: p, career: career, club: club)
                            .listRowInsets(EdgeInsets()).listRowBackground(Palette.clubGreen)
                    } else {
                        FootballPlayerCard(face: PlayerCardFace(prospect: p, career: career, observer: club, draftYear: board.year))
                        SheetFact(label: "Potential", value: career.potentialRead(of: p, observer: club).text)
                            .accessibilityIdentifier("prospect-potential")
                    }
                    if openFile {
                        DraftFilterMenu("Role on our board", value: p.boardRole ?? "Club scheme · \(scheme.name)") {
                            Button("Follow club scheme") { store.edit { try $0.setBoardRole(nil, for: p.id) } }
                            ForEach(roles, id: \.name) { role in
                                Button(role.name) { store.edit { try $0.setBoardRole(role.name, for: p.id) } }
                                    .accessibilityIdentifier(role.name == scheme.name ? "file-scheme-role" : "file-alternate-role-\(role.name)")
                            }
                        }.disabled(store.busy).accessibilityIdentifier("prospect-board-role")
                    }
                    let brief = p.scoutingBrief(for: boardRole, observer: club)
                    Text(p.selectionProjection?.takeaway ?? brief.takeaway).font(.subheadline.weight(.semibold)).accessibilityIdentifier("scout-role-brief")
                    if openFile, let market = career.market {
                        let pos = p.athlete.position
                        let room = ProspectPositionDepth(position: pos, club: career.clubs[club], market: market,
                                                         supply: board.remainingSupply[pos] ?? DraftSupply())
                        RowDisclosure(headerIdentifier: "prospect-position-depth") {
                            PositionRoomRows(position: pos, career: career, club: club)
                            Text(room.details).font(.subheadline)
                        } label: {
                            Text(room.title)
                        }
                    }
                    if let owner = p.teamID, let slot = p.draftSlot {
                        SheetFact(label: "Pick #\(slot)", value: career.clubs[owner].name)
                        if let trade = p.draftTradeNote { Text(trade).font(.subheadline).accessibilityIdentifier("draft-trade-note") }
                        if let call = p.selectionProjection { Text(call.summary).accessibilityIdentifier("draft-role-projection") }
                        else if let role = p.boardRole { SheetFact(label: "Our board role", value: role) }
                    } else if p.teamID == nil, career.market?.phase == .draft, board.cursor < board.order.count,
                              board.order[board.cursor].owner == club {
                        RowDisclosure("Draft notes") {
                            TextField("Why make this pick? (optional)", text: $rationale, axis: .vertical)
                            TextField("What do you want to learn in camp?", text: $question, axis: .vertical)
                        }
                    }
                    NavigationLink("Rating sources and growth") {
                        ProspectRatings(prospect: p, observer: club)
                    }.accessibilityIdentifier("individual-ratings")
                    if openFile {
                        scoutingTiles(p, board: board, boardRole: boardRole, assignments: assignments)
                    }
                    DisclosureGroup("Scout’s evidence") {
                        if let strength = brief.strength { SheetNote(tag: "Strength", tone: .good, text: strength) }
                        if let concern = brief.concern { SheetNote(tag: "Concern", tone: .bad, text: concern) }
                        if let question = brief.question { SheetNote(tag: "Open question", tone: .info, text: question) }
                        Text(brief.source).font(.caption).foregroundStyle(.secondary)
                        SheetFact(label: "Role confidence", value: career.prospectEstimate(for: p, observer: club, role: boardRole).confidence)
                    }.font(.subheadline)
                    if p.athlete.position == .qb && career.market?.phase != .camp {
                        NavigationLink("Project in our offense") {
                            QuarterbackFitRoom(career: career, club: club, prospect: p)
                        }.accessibilityIdentifier("project-passer")
                    }
                    if let stats = p.collegeStats, !stats.isEmpty {
                        // The college season as counted figures (#491), with the film note one tap away.
                        FigureTable(columns: ["College", "Snaps"] + stats.map(\.label),
                                    rows: [["Final season", String(p.collegeSnaps)] + stats.map { $0.value.formatted() }])
                            .accessibilityIdentifier("college-stat-table")
                        DisclosureGroup("College film notes") { Text(p.collegeNote) }
                    } else {
                        DisclosureGroup("College production · \(String(p.collegeSnaps)) snaps") {
                            if let production = p.collegeProduction { Text(production) }
                            Text(p.collegeNote)
                        }
                    }
                }
                let drafted = p.draftSlot != nil
                let ratings = drafted ? p.originalSkillRatings(observer: club) : p.displayedSkillRatings(observer: club)
                if !ratings.isEmpty {
                    // Every scouted rating on the report itself (#459). Sources and growth stay one tap away.
                    Section {
                        ForEach(ratings) { rating in
                            ScoutedRatingRow(rating: rating)
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("prospect-rating-\(rating.id)")
                        }
                    } header: {
                        Text(drafted ? "Ratings · draft day read" : "Ratings · staff read")
                    } footer: {
                        if ratings.contains(where: { $0.publicTape == true }) {
                            Text("Lighter bars are the public tape read. A workout, an interview or film study replaces one with your staff's narrower range.")
                        }
                    }
                }
                Section("Projected football roles") {
                    ForEach(roles.sorted { $0.name == boardRole.name && $1.name != boardRole.name }, id: \.name) { role in
                        let projection = career.prospectEstimate(for: p, observer: club, role: role)
                        let tape = p.assignment(for: role)
                        let filed = p.visits.first { $0.method == .film && $0.roleName == role.name }
                        VStack(alignment: .leading) {
                            HStack(spacing: 6) {
                                Text(verbatim: role.name).font(.headline)
                                if role.name == scheme.name { SheetTag(text: "Club scheme", tone: .good) }
                                Spacer(minLength: 8)
                                RatingChip(range: "\(projection.low)–\(projection.high)")
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: role.name + (role.name == scheme.name ? ", club scheme" : "")))
                            .accessibilityValue(Text(verbatim: "Staff read \(projection.low) to \(projection.high)"))
                            Text(role.assignment).font(.caption).foregroundStyle(.secondary)
                            if let tape { Text(tape.inventory).font(.subheadline) }
                            Text(verbatim: "Confidence: \(projection.confidence)").font(.caption)
                            if let filed {
                                if let evidence = filed.contactEvidence {
                                    Text(filed.finding).font(.subheadline).accessibilityIdentifier("filed-film-\(role.name)")
                                    DisclosureGroup("Run-fit evidence") {
                                        ForEach(evidence, id: \.self) { Text($0).font(.subheadline) }
                                    }
                                } else {
                                    Text(filed.report).font(.subheadline).accessibilityIdentifier("filed-film-\(role.name)")
                                }
                                Text("\(filed.source) · \(filed.dateLabel)").font(.caption).foregroundStyle(.secondary)
                            } else if let visit = assignments.first(where: { $0.roleName == role.name }) {
                                ScoutCoverage(visit: visit)
                                Button {
                                    store.edit(done: "\(role.name) film filed on \(p.athlete.name)") {
                                        try $0.scout(p.id, method: .film, roleName: role.name)
                                    }
                                } label: {
                                    Text("Study \(role.name.lowercased()) film")
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                .accessibilityIdentifier("study-film-\(role.name)")
                                .disabled(store.busy || board.remainingVisits == 0)
                                if board.remainingVisits == 0 {
                                    DisabledReason(text: "No scouting assignments left.")
                                }
                            }
                        }
                    }
                    if let scout = career.staffMember(.scouting, club: club), scout.scoutingRegion == p.region {
                        Text("\(scout.name) covers this school's region.").font(.caption)
                    }
                }
                Section("Scouting file") {
                    if openFile {
                        SheetFact(label: "Visits available", value: String(board.remainingVisits))
                    } else if p.visits.isEmpty {
                        Text("No visits on file.").foregroundStyle(.secondary)
                    }
                    ForEach(p.visits.filter { $0.method != .film || $0.roleName == nil }) { visit in
                        VStack(alignment: .leading) {
                            Text(visit.roleName ?? visit.method.rawValue).font(.headline)
                            Text(visit.finding)
                            Text("\(visit.source) · \(visit.dateLabel)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    ForEach(assignments.filter { $0.method != .film }) { visit in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: "\(visit.method.rawValue) · not assigned").font(.subheadline.weight(.semibold))
                            ScoutCoverage(visit: visit)
                        }
                    }
                }
                if p.teamID != nil {
                    if let note = p.selectionRationale { SheetNote(tag: "Draft-day note", text: note) }
                    if let question = p.openQuestion { SheetNote(tag: "Camp question", tone: .info, text: question) }
                }
            }
        }
    }

    /// The three scouting assignments as tiles: film for the role on the board, the position workout and the
    /// interview. A filed tile shows its finding; an open one spends an assignment.
    private func scoutingTiles(_ p: Prospect, board: DraftOffice, boardRole: PlayerRole, assignments: [ScoutAssignment]) -> some View {
        let canAssign = !store.busy && board.remainingVisits > 0
        let film = p.visits.first { $0.method == .film && $0.roleName == boardRole.name }
        let filmOpen = assignments.contains(where: { $0.method == .film && $0.roleName == boardRole.name })
        let workout = p.visits.first { $0.method == .workout }
        let interview = p.visits.first { $0.method == .interview }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("SCOUTING").font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                Spacer()
                Text(verbatim: board.remainingVisits == 1 ? "1 assignment left" : "\(board.remainingVisits) assignments left")
                    .font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Color("PitchAccent"))
            }
            HStack(alignment: .top, spacing: 6) {
                ScoutingTile(title: "Game film", filed: film?.finding, available: canAssign && filmOpen, identifier: "scout-tile-film") {
                    store.edit(done: "Film study filed on \(p.athlete.name)") { try $0.scout(p.id, method: .film, roleName: boardRole.name) }
                }
                ScoutingTile(title: "Workout", filed: workout?.finding, available: canAssign && assignments.contains(where: { $0.method == .workout }),
                             identifier: "scout-tile-workout") {
                    store.edit(done: "Workout filed on \(p.athlete.name)") { try $0.scout(p.id, method: .workout) }
                }
                ScoutingTile(title: "Interview", filed: interview?.finding, available: canAssign && assignments.contains(where: { $0.method == .interview }),
                             identifier: "scout-tile-interview") {
                    store.edit(done: "Interview filed on \(p.athlete.name)") { try $0.scout(p.id, method: .interview) }
                }
            }
            .buttonStyle(.borderless)
        }
    }

    @ViewBuilder private var draftAction: some View {
        if let career = store.career, career.market?.phase != .camp, let board = career.draft,
           let p = board.board.first(where: { $0.id == prospectID }), p.teamID == nil {
            let onClock = career.market?.phase == .draft && board.cursor < board.order.count && board.order[board.cursor].owner == club
            let pick = onClock ? board.remainingPicks(for: club).first : nil
            VStack(alignment: .leading, spacing: 4) {
                if let pick {
                    let role = p.evaluationRole(in: career.clubs[club].plan)
                    let grade = career.prospectEstimate(for: p, observer: club, role: role)
                    Text("Pick #\(pick.slot) · \(pick.terms)").font(.subheadline)
                    Text("\(role.name) · \(grade.low)–\(grade.high)").font(.subheadline).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button {
                        store.edit { $0.pinProspect(p.id) }
                    } label: {
                        Label(p.pinned ? "Pinned" : "Pin", systemImage: p.pinned ? "bookmark.fill" : "bookmark")
                            .fontWeight(.semibold)
                            .frame(maxWidth: pick == nil ? .infinity : nil, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .disabled(store.busy)
                    .accessibilityLabel(p.pinned ? "Remove pin" : "Pin to board")
                    .accessibilityIdentifier("pin-prospect")
                    if let pick {
                        Button {
                            let role = p.evaluationRole(in: career.clubs[club].plan)
                            let grade = career.prospectEstimate(for: p, observer: club, role: role)
                            let name = p.athlete.name, id = p.id, why = rationale, ask = question
                            pendingPick = MoveConfirmation(
                                title: "Draft pick",
                                summary: "You use pick #\(pick.slot) on \(name). He joins your roster and the pick is spent.",
                                figures: [(label: "Pick", value: "#\(pick.slot) · \(pick.terms)"),
                                          (label: "Position", value: p.athlete.position.rawValue),
                                          (label: "Scouted as \(role.name)", value: "\(grade.low)–\(grade.high)")],
                                confirm: "Draft \(name)", keep: "Keep looking"
                            ) {
                                store.edit(feedback: .draft, done: "Drafted \(name) with pick #\(pick.slot)") {
                                    try $0.chooseProspect(id, rationale: why, openQuestion: ask)
                                }
                            }
                        } label: {
                            Text("Draft \(p.athlete.name)").fontWeight(.bold).prominentLabel()
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.busy)
                        .accessibilityIdentifier("draft-player")
                        .confirmsMove($pendingPick)
                    }
                }
            }
            .padding(.horizontal).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial)
        }
    }
}

/// A club's standing offer for the GM's pick on the clock: what he gives, what he receives and his four choices.
private struct DraftClockOfferSheet: View {
    let career: Career
    let bid: DraftClockBid
    let accept: () -> Void, keep: () -> Void, build: () -> Void, back: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Offer from " + career.clubs[bid.buyer].name.replacingOccurrences(of: " ", with: "\u{00A0}"))
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Give").font(.subheadline).foregroundStyle(.secondary)
                    Text("Pick #\(bid.slot)").font(.body.weight(.semibold))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Receive").font(.subheadline).foregroundStyle(.secondary)
                    // One right per line, so a pick's name never breaks across lines at the default size.
                    ForEach(career.draftBidRights(bid), id: \.self) { Text($0).font(.body.weight(.semibold)) }
                }
                if let wait = career.draftBidWait(bid) {
                    // "Next turn #3" and "1 pick before you" each get their own line rather than wrapping mid-phrase.
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(wait.components(separatedBy: " · "), id: \.self) { Text($0) }
                    }.font(.subheadline).foregroundStyle(.secondary)
                }
                VStack(spacing: 10) {
                    Button(action: accept) { Text("Accept trade").prominentLabel().frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                    Button(action: keep) { Text("Keep our pick").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                    Button(action: build) { Text("Build a different trade").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                    Button(action: back) { Text("Back to board").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                }
                .controlSize(.large)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .padding(.top, 8)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("draft-clock-offer")
    }
}
