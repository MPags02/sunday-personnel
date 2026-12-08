import Combine
import SwiftUI
import UIKit

/// Money in millions, written the way the engine's own reports write it: "$12.50M" (#463).
func money(_ thousands: Int) -> String {
    String(format: "$%.2fM", Double(thousands) / 1_000)
}

struct PersonnelRoom: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career
    let club: Int
    var body: some View {
        List {
            if let m = career.market {
                Section {
                    LabeledContent("Cap room", value: money(m.capRoom(for: career.clubs[club])))
                    LabeledContent("Active roster", value: "\(career.clubs[club].players.count)")
                    if m.phase != .season { LabeledContent("League phase", value: m.phase.rawValue) }
                }
                Section {
                    NavigationLink("Contracts and salaries") { PayrollRoom(club: club) }
                    if !career.fifthYearOptions.isEmpty {
                        NavigationLink("Fifth-year options") { FifthYearOptionsRoom() }
                    }
                    NavigationLink("Free agents") { FreeAgentsRoom(club: club) }
                    NavigationLink("Trade desk") { TradeDesk(club: club) }
                    NavigationLink("Reserve lists and waivers") { ReserveRoom(club: club) }
                    NavigationLink {
                        DraftRoom(club: club)
                    } label: {
                        Text(m.phase == .camp ? "Undrafted rookies" : "College scouting and draft")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("open-draft-board")
                }
                Section("Outstanding offers") {
                    if m.offers.isEmpty {
                        Text("No pending contract offers. Offers you submit will appear here.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(m.offers.enumerated()), id: \.element.id) { rank, offer in
                            let name = m.freeAgents.first { $0.id == offer.playerID }.map { career.nameWithOverall($0, observer: club) } ?? "Free agent"
                            VStack(alignment: .leading) {
                                LabeledContent("\(rank + 1). \(name)", value: offer.deal.partialSeasonPay ?? "\(offer.deal.years) yr · \(money(offer.deal.originalAnnual))")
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
                                    Button("Withdraw offer") { store.edit { $0.withdrawOffer(to: offer.playerID) } }
                                }
                            }
                        }
                        if [.season,.camp].contains(m.phase) {
                            Button("Resolve outstanding offers") { store.edit(feedback: .signing) { try $0.resolveMarketRound() } }
                        }
                    }
                }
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
                            NavigationLink(career.marketLine(for: player, observer: club).text) {
                                DealEditor(player: player, club: club, extending: false)
                            }
                        }
                    }
                }
                if !m.briefingNews.isEmpty {
                    PersonnelWireSection(career: career)
                }
            }
        }.navigationTitle("Personnel")
            .screenHelp(.capRoom, .activeRoster, .biddingRound, .franchiseTag, .waivers)
    }
}

private struct ExpiringContractQuote {
    let line: MarketLine
    let estimate: Int
    let tagPrice: Int?
    let outlook: ResignOutlook?
}

private actor ExpiringContractReader {
    func quotes(in career: Career, club: Int, players: [Athlete]) -> [Int: ExpiringContractQuote]? {
        guard let market = career.market, market.phase == .retention else { return nil }
        var quotes: [Int: ExpiringContractQuote] = [:]
        for player in players {
            guard !Task.isCancelled else { return nil }
            quotes[player.id] = ExpiringContractQuote(
                line: career.marketLine(for: player, observer: club),
                estimate: career.evaluation(of: player, for: club, extensionMarket: market).estimate,
                tagPrice: career.franchiseTagQuote(for: player)?.price,
                outlook: career.resignRead(of: player, club: club)?.outlook
            )
        }
        return quotes
    }
}

private extension LeagueHistoryReader {
    func personnelWire(in career: Career) -> [String]? {
        guard !Task.isCancelled else { return nil }
        return Array(career.briefingWire(limit: 16).reversed())
    }
}

private struct PersonnelWireSection: View {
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
        Section("Transaction wire") {
            if let loaded, loaded.request == request {
                ForEach(Array(loaded.lines.enumerated()), id: \.offset) { index, message in
                    Text(message).accessibilityIdentifier("personnel-wire-\(index)")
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

struct ExpiringContractsRoom: View {
    private struct Request: Equatable {
        let career: UUID
        let revision: UUID
        let club: Int
    }

    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var revision = UUID()
    @State private var reader = ExpiringContractReader()
    @State private var loaded: (request: Request, quotes: [Int: ExpiringContractQuote])?

    var body: some View {
        let career = store.career
        let market = career?.market
        let request = market?.phase == .retention ? career.map { Request(career: $0.id, revision: revision, club: club) } : nil
        List {
            if let career, let market, let request {
                let review = market.retentionReview(for: career.clubs[club])
                let quotes = loaded.flatMap { $0.request == request ? $0.quotes : nil }
                Section {
                    Text(review.deadline)
                    LabeledContent("Franchise tag", value: review.tagStatus)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Franchise tag")
                        .accessibilityValue(review.tagStatus)
                        .accessibilityIdentifier("retention-tag-status")
                }
                if !review.players.isEmpty {
                    Section("By last season’s snaps") {
                        ForEach(review.players) { player in
                            playerLink(player, career: career, market: market, quote: quotes?[player.id])
                        }
                    }
                }
            } else { Text("Retention has ended.") }
        }
        .navigationTitle("Expiring contracts")
        .onReceive(store.$career.dropFirst()) { _ in
            revision = UUID()
            loaded = nil
        }
        .task(id: request) {
            guard let request, let career, let market, loaded?.request != request else { return }
            let players = market.retentionReview(for: career.clubs[club]).players
            guard let quotes = await reader.quotes(in: career, club: club, players: players),
                  !Task.isCancelled, revision == request.revision else { return }
            loaded = (request, quotes)
        }
    }

    private func playerLink(_ player: Athlete, career: Career, market: LeagueMarket, quote: ExpiringContractQuote?) -> some View {
        NavigationLink {
            PlayerContract(club: club, playerID: player.id)
        } label: {
            HStack {
                PlayerHeadshot(athlete: player, career: career, affiliation: career.clubs[club].name)
                VStack(alignment: .leading, spacing: 4) {
                    if let quote {
                        MarketLineText(line: quote.line)
                    } else {
                        Text(verbatim: "\(player.position.rawValue) · \(player.name)")
                            .font(.headline).foregroundStyle(Color.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    FigureStrip(items: figures(for: player, market: market, quote: quote))
                    if let outlook = quote?.outlook { Text(outlook.rawValue).font(.caption) }
                    if career.agentCounter(for: player.id, extending: true) != nil {
                        Text("Agent counteroffer").font(.caption)
                    }
                }
            }
        }.accessibilityIdentifier("expiring-player-\(player.id)")
    }

    private func figures(for player: Athlete, market: LeagueMarket, quote: ExpiringContractQuote?) -> [(label: String, value: String)] {
        let snaps = market.lastSeason[player.id].map { $0.snaps.formatted() } ?? "None"
        var figures = [(label: "Age", value: String(player.age)), (label: "Snaps", value: snaps)]
        if let quote {
            figures.append((label: "Club estimate", value: money(quote.estimate) + "/yr"))
            if let price = quote.tagPrice { figures.append((label: "Tag", value: money(price))) }
        }
        return figures
    }
}

/// A figure the payroll table can sort by (#456).
private enum PayrollColumn: String, CaseIterable, Identifiable {
    case years, capHit, guaranteed, savings

    var id: String { rawValue }

    var short: String {
        switch self {
        case .years: "Yrs"
        case .capHit: "Cap"
        case .guaranteed: "Guar."
        case .savings: "Cut saves"
        }
    }

    var title: String {
        switch self {
        case .years: "Contract years left"
        case .capHit: "Cap hit"
        case .guaranteed: "Guaranteed remaining"
        case .savings: "Cap savings this season if cut"
        }
    }

    var width: CGFloat { self == .years ? 26 : 56 }
}

struct PayrollRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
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

    private func value(_ column: PayrollColumn, _ player: Athlete, _ market: LeagueMarket) -> Int? {
        let deal = market.contracts[player.id]
        switch column {
        case .years: return deal.map { market.rights[player.id] == club ? 0 : $0.years + (market.extensions[player.id]?.years ?? 0) }
        case .capHit:
            return deal.map {
                $0.current + (market.activePayroll?.earnedByClub[club]?[player.id] ?? 0)
                    + market.scheduledBonus(for: player.id)
            }
        case .guaranteed: return deal.map { $0.guaranteed + (market.extensions[player.id]?.guaranteed ?? 0) }
        case .savings: return savings[player.id]
        }
    }

    private func text(_ column: PayrollColumn, _ player: Athlete, _ market: LeagueMarket) -> String {
        guard let value = value(column, player, market) else { return column == .savings && !priced ? "…" : "–" }
        if column == .years { return value == 0 ? "Exp" : String(value) }
        return money(value)
    }

    var body: some View {
        List {
            if let career = store.career, let market = career.market {
                let team = career.clubs[club]
                Section("Cap outlook") {
                    let year = career.personnelYear
                    FigureTable(columns: ["Season"] + (0..<3).map { String(year + $0) }, rows: [
                        ["Committed"] + (0..<3).map { money(market.committed(team, year: $0)) },
                        ["Cap room"] + (0..<3).map { money(market.capRoom(for: team, year: $0)) },
                    ])
                    LabeledContent("Fixed annual cap", value: money(market.cap))
                    if let rollover = market.capRollover {
                        LabeledContent("Carried from \(String(rollover.fromYear))", value: money(rollover.amount(for: club)))
                        LabeledContent("Adjusted cap", value: money(market.adjustedCap(for: club)))
                    }
                    let room = money(market.capRoom(for: team))
                    LabeledContent("Current cap room", value: room)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Current cap room")
                        .accessibilityValue(room)
                        .accessibilityIdentifier("payroll-cap-room")
                    if let earned = market.developmentalPayEarned?[club], earned > 0 {
                        LabeledContent("Paid to practice players and call-ups", value: money(earned))
                    }
                }
                let players = team.players.filter { filter == nil || $0.position == filter }
                    .sorted { a, b in
                        let x = value(sort, a, market) ?? -1, y = value(sort, b, market) ?? -1
                        if x == y { return a.id < b.id }
                        return ascending ? x < y : x > y
                    }
                Section {
                    Picker("Position", selection: $filter) {
                        Text("All").tag(Optional<Position>.none)
                        ForEach(Position.allCases) { Text($0.rawValue).tag(Optional($0)) }
                    }
                    if !showsTable {
                        Picker("Sort by", selection: Binding(get: { sort }, set: { sort = $0; ascending = false })) {
                            ForEach(PayrollColumn.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    ForEach(players) { p in
                        NavigationLink {
                            PlayerContract(club: club, playerID: p.id)
                        } label: {
                            row(p, line: career.marketLine(for: p, observer: club), market: market)
                        }
                        .accessibilityIdentifier("payroll-player-\(p.id)")
                    }
                } header: {
                    if showsTable { header }
                } footer: {
                    let total = players.compactMap { value(.capHit, $0, market) }.reduce(0, +)
                    Text("\(players.count) \(players.count == 1 ? "player" : "players") · \(money(total)) cap hit this season. Cut saves is this season's cap room gained by releasing him today.")
                }
            }
        }.navigationTitle("Payroll")
            .screenHelp(.capRoom, .capRollover, .guarantee, .salaryLoading)
            .task(id: pricingKey) {
                guard let career = store.career else { return }
                let ids = career.clubs[club].players.map(\.id)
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
    }

    private var header: some View {
        HStack(spacing: 4) {
            Text("Player").frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
            ForEach(PayrollColumn.allCases) { column in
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
                .accessibilityAddTraits(sorted ? .isSelected : [])
                .accessibilityIdentifier("payroll-sort-\(column.rawValue)")
            }
        }
        .font(.caption)
        .textCase(nil)
        .padding(.trailing, 18)
    }

    private func row(_ player: Athlete, line: MarketLine, market: LeagueMarket) -> some View {
        Group {
            if showsTable {
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: player.name).font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.75)
                        Text(verbatim: "\(player.position.rawValue) · \(line.overall)").font(.caption2).foregroundStyle(Color.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(PayrollColumn.allCases) { column in
                        Text(verbatim: text(column, player, market))
                            .font(.caption.weight(column == sort ? .bold : .regular)).monospacedDigit()
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
                            .frame(width: column.width * scale, alignment: .trailing)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: line.text).font(.headline).foregroundStyle(Color.primary)
                    ForEach(PayrollColumn.allCases) { column in
                        Text(verbatim: "\(column.title) \(text(column, player, market))").font(.subheadline).foregroundStyle(Color.primary)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: line.text))
        .accessibilityValue(Text(verbatim: PayrollColumn.allCases.map { "\($0.title) \(text($0, player, market))" }.joined(separator: ", ")))
    }
}

struct PlayerContract: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) var dismiss
    let club, playerID: Int
    @State private var release = false
    @State private var confirmTag = false
    var body: some View {
        List {
            if let career = store.career, let m = career.market,
               let p = career.clubs[club].players.first(where: { $0.id == playerID }),
               let deal = m.contracts[p.id] {
                Section {
                    let expiring = m.rights[p.id] == club
                    let grade = career.displayedProGrade(p, observer: career.userClub ?? club)
                    FootballPlayerCard(face: PlayerCardFace(p, career: career.id, affiliation: career.clubs[club].name,
                        edition: "\(career.personnelYear) active roster", grade: grade.grade,
                        gradeLabel: grade.label, context: expiring ? "Expiring" : m.contractLabel(for: p.id, currentTerms: "\(deal.years) yr · \(money(deal.originalAnnual))/yr"), contextLabel: "Contract"))
                    if let holdout = career.holdoutStatus(of: p.id) {
                        Text(holdout.text).font(.subheadline).accessibilityIdentifier("contract-holdout")
                    }
                    if let morale = career.morale(of: p) {
                        Text("Morale · " + morale.summary).font(.subheadline).accessibilityIdentifier("contract-morale")
                    }
                    if m.canExtend(p.id) {
                        NavigationLink(career.isHoldingOut(p.id) ? "Negotiate a new contract" : "Negotiate extension") {
                            DealEditor(player: p, club: club, extending: true)
                        }
                    }
                    let possibleConversion = career.contractRestructureLimit(p.id)
                    if possibleConversion > 0 {
                        NavigationLink("Restructure contract") {
                            ContractRestructureRoom(player: p.id, initial: min(1_000, possibleConversion))
                        }
                    }
                    if let tag = career.franchiseTagQuote(for: p) {
                        Button { confirmTag = true } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Franchise tag · \(money(tag.price))")
                                Text(tag.budget).font(.caption)
                            }
                        }
                        .disabled(tag.roomAfter < 0 || store.busy)
                        .confirmationDialog("Use your franchise tag on \(p.name)?", isPresented: $confirmTag, titleVisibility: .visible) {
                            Button("Apply franchise tag") { store.edit { try $0.useTag(on: p.id) } }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("\(tag.terms)\n\(tag.budget)\n\(FranchiseTagQuote.extensionDeadline)")
                        }
                    } else if m.phase == .retention && m.taggedPlayers?[club] == p.id {
                        Text("Playing on franchise tag · \(FranchiseTagQuote.extensionDeadline)").font(.subheadline)
                    }
                    ContractTermsRows(career: career, playerID: p.id)
                    if let next = m.extensions[p.id] {
                        Text("Extension agreed · \(next.years) yr · \(money(next.originalAnnual))/yr · \(money(next.guaranteed)) guaranteed")
                    }
                }
                if let read = career.resignRead(of: p, club: club) {
                    Section("Re-sign read") {
                        Text(read.outlook.rawValue).font(.headline)
                        ForEach(read.reasons, id: \.self) { Text($0) }
                        Text(read.agentNote).foregroundStyle(.secondary)
                        Text("Priorities · " + career.contractPriorities(of: p).summary).font(.subheadline)
                    }.accessibilityIdentifier("resign-read")
                }
                if let report = m.signings?[p.id] {
                    Section("Last free agency") {
                        Text(report.reason)
                        Text(report.bidderSummary).foregroundStyle(.secondary)
                    }
                }
                if career.tradeWindowOpen && deal.years > 0 {
                    NavigationLink("Shop to the league") { ShopOffersRoom(club: club, assets: TradeAssets(players: [p.id])) }
                        .accessibilityIdentifier("contract-shop-player")
                    NavigationLink("Trade desk") { TradeDesk(club: club) }
                }
                if [.season,.camp,.freeAgency,.retention].contains(m.phase) {
                    Section { ReleaseRow(career: career, playerID: p.id, releasing: $release) }
                }
            } else { Text("Player has left the roster.") }
        }.navigationTitle("Contract")
            .navigationBarTitleDisplayMode(.inline)
            // The release sheet shows the cap consequences before the GM confirms (#453).
            .sheet(isPresented: $release) { ReleaseSheet(playerID: playerID) }
    }
}

private struct ContractRestructureRoom: View {
    @EnvironmentObject private var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let player: Int
    @State private var amount: Int
    @State private var submitted = false

    init(player: Int, initial: Int) {
        self.player = player
        _amount = State(initialValue: initial)
    }

    var body: some View {
        let career = store.career
        let limit = career?.contractRestructureLimit(player) ?? 0
        let quote = try? career?.restructureQuote(for: player, amount: amount)
        Form {
            Section("Salary to convert") {
                TextField("Amount in $1,000s", value: $amount, format: .number.grouping(.never))
                    .keyboardType(.numberPad)
                    .accessibilityIdentifier("restructure-amount")
                Text("Enter an amount in $1,000s. Up to \(money(limit)) can become an immediate bonus.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let quote {
                Section("Proposed change") {
                    LabeledContent("Bonus paid now", value: money(quote.bonus))
                    LabeledContent("Cap room created", value: money(quote.roomCreated))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Cap room created")
                        .accessibilityValue(money(quote.roomCreated))
                        .accessibilityIdentifier("restructure-room-created")
                    LabeledContent("Newly guaranteed pay", value: money(quote.newGuarantee))
                    if !quote.accepted {
                        Text("The player declined this amount.").foregroundStyle(.secondary)
                    }
                }
                ForEach(quote.seasons) { season in
                    Section(String(season.year)) {
                        LabeledContent("Cap charge", value: money(season.capCharge))
                        LabeledContent("Club cap room", value: season.room < 0 ? "Short " + money(-season.room) : money(season.room))
                        LabeledContent("Total dead cap if released", value: money(season.deadIfReleased))
                    }
                }
                Button("Convert salary to bonus") {
                    let conversion = amount
                    submitted = true
                    store.edit { try $0.restructure(player, amount: conversion) }
                }
                .disabled(!quote.accepted || !quote.fitsCap || store.busy)
                .accessibilityIdentifier("confirm-restructure")
            }
        }
        .navigationTitle("Restructure contract")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: career?.market?.remainingBonus(for: player)) { _, _ in
            if submitted { dismiss() }
        }
    }
}

/// A player's position and name, with the club's overall in a chip at the trailing edge (#280). At
/// accessibility text sizes the chip sits under the name, so the name keeps the full width.
struct MarketLineText: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let line: MarketLine
    /// Replaces the position, such as a depth chart job.
    var job: String? = nil

    var body: some View {
        let player = job.map { "\($0) · \(line.name)" } ?? line.player
        // A row inside a button keeps the name in the text color, not the tint.
        let name = Text(verbatim: player).font(.headline).foregroundStyle(Color.primary).fixedSize(horizontal: false, vertical: true)
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    name
                    RatingChip(range: line.range)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    name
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
    let position: Position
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

    func board(in career: Career, club: Int, position: Position) -> FreeAgentBoard? {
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

struct FreeAgentsRoom: View {
    /// How the list is ordered. Each order uses only what the club's staff already shows the GM.
    private enum Order: String, CaseIterable {
        case read = "Staff read", value = "Staff valuation", age = "Youngest first"
    }

    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var position: Position = .wr
    @State private var order = Order.read
    @State private var snapshot = UUID()
    @State private var loaded: (request: FreeAgentBoardRequest, board: FreeAgentBoard)?
    @State private var reader = FreeAgentBoardReader()

    var body: some View {
        let career = store.career
        let request = FreeAgentBoardRequest(snapshot: snapshot, club: club, position: position)
        let load = FreeAgentBoardLoad(board: request, needsValues: order == .value)
        let board = loaded.flatMap { $0.request == request ? $0.board : nil }
        let rows: [FreeAgentBoard.Row]? = switch order {
        case .read: board?.staff
        case .age: board?.youngest
        case .value: board?.valuationOrder
        }
        List {
            PositionStrip(selection: $position)
            if let career, let market = career.market {
                if let round = market.lastBiddingRound {
                    NavigationLink("Last bidding round") { BiddingRoundRoom(round: round, career: career, club: club) }
                }
                if market.phase == .freeAgency, let supply = career.draft?.remainingSupply[position] {
                    LabeledContent("Draft alternatives", value: supply.summary)
                }
                if let rows {
                    if rows.isEmpty {
                        Text("No free agents at this position. Try another position.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(rows) { row in
                        FreeAgentBoardRow(row: row, career: career, request: request, reader: reader)
                    }
                } else {
                    ProgressView(load.needsValues ? "Loading staff valuations…" : "Loading free agents…")
                }
            }
        }
        .navigationTitle("Free agents")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Order", selection: $order) {
                        ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                } label: { Label("Order", systemImage: "arrow.up.arrow.down") }
                .accessibilityIdentifier("free-agent-order")
            }
        }
        .onReceive(store.$career) { _ in
            // Same-week roster, practice and staff edits can alter the list or its valuations.
            snapshot = UUID()
            loaded = nil
        }
        .task(id: load) {
            if let career, career.market != nil { await loadBoard(load, career: career) }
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
           let order = await reader.valuationOrder(in: career, request: request, rows: board.staff),
           !Task.isCancelled, request.snapshot == snapshot, request.position == position {
            board.valuationOrder = order
            loaded = (request, board)
        }
    }
}

private struct FreeAgentBoardRow: View {
    let row: FreeAgentBoard.Row
    let career: Career
    let request: FreeAgentBoardRequest
    let reader: FreeAgentBoardReader
    @State private var loaded: (request: FreeAgentBoardRequest, details: FreeAgentDetails)?

    var body: some View {
        let player = row.player
        let details = loaded.flatMap { $0.request == request ? $0.details : nil }
        return NavigationLink {
            FreeAgentFile(player: player, club: request.club)
        } label: {
            HStack {
                PlayerHeadshot(athlete: player, career: career, affiliation: "Free agent")
                VStack(alignment: .leading, spacing: 2) {
                    MarketLineText(line: row.line)
                    Text(details?.quote.role ?? "Loading staff valuation…")
                        .font(.subheadline).foregroundStyle(.secondary)
                    let line = details.map {
                        "Age \(player.age)\u{00A0}· Pot \($0.potential)\u{00A0}· Value \(money($0.quote.estimate))/yr"
                    }
                    Text(line ?? "Age \(player.age)")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Color.primary).monospacedDigit()
                }
            }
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
                        NavigationLink {
                            DealEditor(player: player, club: club, extending: false)
                        } label: {
                            Text(pending ? "Review your offer" : "Make offer")
                                .fontWeight(.semibold).prominentLabel().frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("make-offer")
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
                        FootballPlayerCard(face: PlayerCardFace(player, career: career.id, affiliation: affiliation,
                            edition: "\(career.personnelYear) \(extending ? "contract extension" : "free agency")",
                            grade: grade.grade, gradeLabel: grade.label,
                            context: money(value.estimate) + "/yr", contextLabel: "Staff valuation"))
                        if let prospect = career.collegeFile(for: player.id) {
                            NavigationLink("Original scouting file") { CollegeScoutingFile(prospect: prospect, career: career) }
                        }
                        LabeledContent("Current cap room", value: money(market.capRoom(for: career.clubs[club])))
                        let priority = value.agentFocus(for: player)
                        LabeledContent("Agent priority", value: priority)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Agent priority")
                            .accessibilityValue(priority)
                            .accessibilityIdentifier("contract-agent-priority")
                        if !extending {
                            DisclosureGroup {
                                if let preference = career.coachPreferenceLine(value, observer: club) { Text(preference) }
                                Text(career.proScoutingReport(for: player, observer: club).film)
                                ForEach(career.freeAgentTraitCall(for: player, observer: club).lines, id: \.self) { Text($0) }
                                if let assignment = career.proAssignmentFilm(for: player) { Text(assignment) }
                                if let outlook = career.specialistMarketOutlook(for: player) {
                                    LabeledContent("2-year outlook", value: outlook)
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
                                                store.edit { try $0.requestCloserLook(playerID: player.id, skill: option.id) }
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
                    }
                    if !extending, let answer = career.offerAnswer(for: player.id) {
                        OfferAnswerSections(answer: answer, title: "His last answer")
                    }
                    Section("Offer") {
                        if let term = career.initialRookieTerm(for: player, club: club), !extending {
                            LabeledContent("First rookie contract", value: "\(term) years")
                        } else { Stepper("Years · \(years)", value: $years, in: 1...7) }
                        // Each amount can be typed or stepped. The steppers give way to the label at accessibility text sizes.
                        LabeledContent("Annual salary ($M)") {
                            HStack(spacing: 8) {
                                TextField("Salary", value: $annual, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityIdentifier("annual-offer")
                                if !typeSize.isAccessibilitySize {
                                    Stepper("Annual salary", value: $annual, in: 0...Double(market.cap) / 1_000, step: 0.25).labelsHidden()
                                }
                            }
                        }
                        LabeledContent("Total guarantee ($M)") {
                            HStack(spacing: 8) {
                                TextField("Guarantee", value: $guarantee, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                if !typeSize.isAccessibilitySize {
                                    Stepper("Total guarantee", value: $guarantee, in: 0...Double(market.cap) * 7 / 1_000, step: 0.5).labelsHidden()
                                }
                            }
                        }
                        Picker("Salary loading", selection: $shape) {
                            ForEach(SalaryShape.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        if !extending && market.offers.contains(where: { offer in
                            market.freeAgents.contains { $0.id == offer.playerID && $0.id != player.id && $0.position == player.position }
                        }) {
                            Toggle("Only if earlier \(player.position.rawValue) offers fall through", isOn: $fallback)
                        }
                    }
                    if !extending && market.freeAgents.contains(where: { $0.id == player.id }) {
                        ConditionalReleaseSection(career: career, club: club, incoming: player, releasing: $releasing)
                    }
                    if let counter = career.agentCounter(for: player.id, extending: extending) {
                        Section("Agent counteroffer") {
                            Text(counter.reason)
                            LabeledContent("Annual salary", value: money(counter.terms.originalAnnual))
                            LabeledContent("Term", value: "\(counter.terms.years) yr · \(counter.terms.shape.rawValue)")
                            LabeledContent("Guarantee", value: money(counter.terms.guaranteed))
                            Button("Use counteroffer terms") { setTerms(counter.terms) }
                        }
                    }
                    if let preview {
                        switch preview {
                        case .success(let outlook):
                            Section {
                                if let first = outlook.seasons.first {
                                    capRow(first, weeks: outlook.remainingSalaryWeeks)
                                    let later = Array(outlook.seasons.dropFirst())
                                    if !later.isEmpty {
                                        if let short = later.first(where: { $0.room < 0 }) {
                                            LabeledContent("Cap shortfall in \(String(short.year))", value: short.roomLabel)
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
                    } else { Text("Enter a valid salary and a guarantee within the total contract value.") }
                    if let outcome { Text(outcome) }
                    Section {
                        DisclosureGroup("Valuation details") {
                            let band = "\(player.position.rawValue)-\(Int(value.projectedGrade) / 8)"
                            if let sample = market.comparables?[band], sample.count >= 4,
                               let low = sample.lowerQuartile, let high = sample.upperQuartile {
                                LabeledContent("Middle half of comparable deals", value: "\(money(low))–\(money(high))/yr")
                            }
                            Text(value.fit)
                            Text(value.evidence).foregroundStyle(.secondary)
                        }
                    }
                    let receivingJob = career.receivingJob(for: player.position, at: club)
                    if extending || (value.receiving != nil && receivingJob != nil) {
                        Section("Agent’s view") {
                            if extending { LabeledContent("Projected job", value: value.roleIncludingReturns) }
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
        }.navigationTitle(extending ? "Extension" : "Contract offer")
            .navigationBarTitleDisplayMode(.inline)
            .screenHelp(.staffValuation, .guarantee, .salaryLoading, .biddingRound, .fallbackOffer)
            .task {
                guard !initialized, let career = store.career else { return }
                let value = career.evaluation(of: player, for: club, extensionMarket: extending ? career.market : nil)
                annual = Double(value.estimate) / 1000
                guarantee = annual
                if let rookie = value.undraftedOffer { setTerms(rookie) }
                if let offer = career.market?.offers.first(where: { $0.playerID == player.id && $0.clubID == club }) {
                    setTerms(offer.deal)
                    fallback = offer.fallbackAtPosition == true
                    releasing = offer.releasing
                } else if !extending {
                    releasing = career.agentCounter(for: player.id, extending: false)?.releasing
                }
                initialized = true
            }
    }

    private func signingStatus(in market: LeagueMarket) -> String? {
        if extending {
            if let deal = market.extensions[player.id] { return "Extension signed for \(deal.years) years." }
            if market.phase == .retention && market.renewedDuringRetention?.contains(player.id) == true {
                return "The player is under contract for the coming season."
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
        return VStack(spacing: 4) {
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
                store.edit(feedback: extending ? .signing : nil) {
                    if extending { try $0.negotiateExtension(player.id, deal: deal) }
                    else { try $0.makeOffer(to: player.id, deal: deal, fallback: fallback, releasing: releasing) }
                }
            } label: {
                Text(extending ? "Offer extension" : (pending ? "Update offer" : "Submit offer"))
                    .fontWeight(.semibold).prominentLabel().frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(OfferButtonStyle())
            .disabled(deal == nil || !initialized)
            if pending {
                Button("Withdraw offer") { store.edit { $0.withdrawOffer(to: player.id) } }
                    .frame(minHeight: 44)
            }
          }
          // In season and at camp an offer waits for the week or the next game. The GM can ask for the answer now.
          if pending, !extending, [.season, .camp].contains(market.phase) {
              Button {
                  store.edit(feedback: .signing) { try $0.resolveMarketRound() }
              } label: {
                  Text("Get his answer now").frame(maxWidth: .infinity, minHeight: 44)
              }
              .buttonStyle(.bordered)
              .accessibilityIdentifier("offer-answer-now")
          }
        }
        .disabled(store.busy)
        .padding(.horizontal).padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }

    private func capRow(_ season: ContractSeason, weeks: Int? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            LabeledContent(weeks.map { $0 == 0 ? "Postseason signing pay" : "\(season.year) · \($0) salary \($0 == 1 ? "week" : "weeks")" } ?? String(season.year),
                           value: contractDollars(season.salary))
            LabeledContent("Room after deal", value: season.roomLabel)
                .font(.subheadline)
                .accessibilityIdentifier("contract-room-\(season.year)")
            LabeledContent("Owed if cut afterward", value: contractDollars(season.guaranteeAfterSeason))
                .font(.caption).foregroundStyle(.secondary)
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
            .foregroundStyle(enabled ? Color(uiColor: .systemBackground) : Color.primary)
            .background(enabled ? Color("PitchAccent") : Color(uiColor: .systemGray5), in: shape)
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

private enum DraftBoardOrder: String, CaseIterable {
    case publicBoard = "Public board"
    case staff = "Staff projection"
    case confidence = "Staff confidence"
    case boardFit = "Board role grade"
}

private struct DraftBoardRow: Identifiable {
    let prospect: Prospect
    let estimate: ScoutingEstimate?

    var id: Int { prospect.id }
}

private enum DraftBoardList: String, CaseIterable {
    case all = "All", pinned = "Pinned", scouted = "Scouted"

    func includes(_ prospect: Prospect) -> Bool {
        switch self {
        case .all: true
        case .pinned: prospect.pinned
        case .scouted: !prospect.visits.isEmpty
        }
    }
}

private struct DraftBoardRankingRequest: Equatable {
    let career: UUID
    let revision: UUID
    let club: Int
    let order: DraftBoardOrder
    let position: Position?
    let role: String?
    let list: DraftBoardList
    let term: String

    var focus: PlayerRole? {
        position.flatMap { pos in PlayerRole.options(at: pos).first { $0.name == role } }
    }

    func includes(_ prospect: Prospect, plan: StaffPlan) -> Bool {
        guard prospect.teamID == nil, list.includes(prospect),
              position == nil || prospect.athlete.position == position else { return false }
        if term.isEmpty { return true }
        return [prospect.athlete.name, prospect.school, prospect.athlete.position.rawValue,
                prospect.evaluationRole(in: plan).name].contains { $0.localizedStandardContains(term) }
    }
}

private actor DraftBoardRanker {
    func rows(for board: DraftOffice, in career: Career, request: DraftBoardRankingRequest) -> [DraftBoardRow]? {
        let plan = career.clubs[request.club].plan
        let focus = request.focus
        var ranked: [(prospect: Prospect, estimate: ScoutingEstimate)] = []
        for prospect in board.board {
            guard !Task.isCancelled else { return nil }
            guard request.includes(prospect, plan: plan) else { continue }
            let role = request.order == .boardFit ? prospect.evaluationRole(in: plan) : focus
            let estimate = career.prospectEstimate(for: prospect, observer: request.club, role: role)
            ranked.append((prospect, estimate))
        }
        return ranked.sorted { a, b in
            if request.order == .confidence && a.estimate.uncertainty != b.estimate.uncertainty {
                return a.estimate.uncertainty < b.estimate.uncertainty
            }
            if a.estimate.midpoint != b.estimate.midpoint { return a.estimate.midpoint > b.estimate.midpoint }
            return a.prospect.id < b.prospect.id
        }.map { DraftBoardRow(prospect: $0.prospect, estimate: $0.estimate) }
    }
}

struct DraftRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var position: Position? = nil
    @State private var boardRole: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var boardList = DraftBoardList.all
    @State private var order = DraftBoardOrder.publicBoard
    @State private var revision = UUID()
    @State private var ranker = DraftBoardRanker()
    @State private var ranked: (request: DraftBoardRankingRequest, rows: [DraftBoardRow])?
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
                ForEach(DraftBoardList.allCases, id: \.self) { list in
                    Button(list.rawValue) { boardList = list }
                }
            }.accessibilityIdentifier("board-list")
        } else {
            Picker("Show prospects", selection: $boardList) {
                ForEach(DraftBoardList.allCases, id: \.self) { list in Text(list.rawValue).tag(list) }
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
                ForEach(DraftBoardOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.inline)
        }.accessibilityIdentifier("board-order")
    }

    private func boardControls(_ board: DraftOffice, phase: LeaguePhase?) -> some View {
        Section {
            let assignments = board.remainingVisits == 1 ? "1 scouting assignment left" : "\(board.remainingVisits) scouting assignments left"
            if let pick = board.onClock {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Round \(pick.round) · Pick \(board.cursor + 1)").font(.headline)
                    let picks = board.remainingPicks(for: club)
                    if let current = picks.first, current.slot == board.cursor + 1 {
                        Text(current.terms).font(.subheadline)
                        Text(picks.dropFirst().first.map { "Next pick · #\($0.slot) in round \($0.round)" } ?? "Final club pick")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text(assignments).font(.subheadline).foregroundStyle(.secondary)
                    if let trade = store.career?.latestDraftTradeNote(for: club) {
                        Text(trade).font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("draft-trade-header")
                    }
                }
                if pick.owner == club {
                    if let career = store.career, let bid = career.currentClockBid {
                        Button { reviewingClockBid = true } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Offer from " + career.clubs[bid.buyer].name.replacingOccurrences(of: " ", with: "\u{00A0}"))
                                    .font(.headline)
                                Text(career.draftBidSummary(bid)).font(.subheadline).foregroundStyle(Color.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityIdentifier("trade-live-pick")
                    } else {
                        Button("Trade this pick") { tradingPick = pick }
                            .accessibilityIdentifier("trade-live-pick")
                    }
                }
            } else if !board.order.isEmpty {
                Text(store.career?.campRecruitingNotice ?? "Draft complete").font(.headline).accessibilityIdentifier("draft-complete")
            } else {
                Text(assignments).font(.body).fixedSize(horizontal: false, vertical: true)
            }
            if !board.order.isEmpty {
                if let notice = board.tradedPinNotice(for: club) {
                    NavigationLink(notice) { DraftTrackerRoom(club: club, tradePinsOnly: true) }
                }
                NavigationLink("Draft tracker") { DraftTrackerRoom(club: club) }
            }
            if phase != .draft { listPicker }
            RowDisclosure(isExpanded: $filtersOpen, headerIdentifier: "draft-board-filters") {
                if phase == .draft { listPicker }
                filters
            } label: {
                let subset = phase == .draft && boardList != .all ? boardList.rawValue : nil
                LabeledContent("Board filters", value: [position?.rawValue, boardRole, subset, order.rawValue].compactMap { $0 }.joined(separator: " · "))
            }
        }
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
                Text(career.campRecruitingNotice ?? "Draft complete").font(.headline).accessibilityIdentifier("draft-complete")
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

    var body: some View {
        let career = store.career
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = career.map {
            DraftBoardRankingRequest(career: $0.id, revision: revision, club: club, order: order,
                                     position: position, role: boardRole, list: boardList, term: term)
        }
        let staffRequest = order == .publicBoard || career?.market?.phase == .camp ? nil : request
        List {
            if let career, career.market?.phase == .camp {
                campRookies(career)
            } else if let career, let board = career.draft, let request {
                let showingResults = searching || !term.isEmpty
                if !showingResults {
                    boardControls(board, phase: career.market?.phase)
                } else if position != nil || boardList != .all {
                    Text([position?.rawValue, boardList == .all ? nil : boardList.rawValue].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                let focus = request.focus
                let projectionRole: (Prospect) -> PlayerRole? = { p in
                    if order == .boardFit || (order == .publicBoard && focus == nil && p.boardRole != nil) {
                        return p.evaluationRole(in: career.clubs[club].plan)
                    }
                    return focus
                }
                if let position, !showingResults {
                    LabeledContent("\(position.rawValue) draft supply", value: (board.remainingSupply[position] ?? DraftSupply()).summary)
                }
                let plan = career.clubs[club].plan
                let available: [DraftBoardRow]? = order == .publicBoard
                    ? board.board.filter { request.includes($0, plan: plan) }
                        .sorted { ($0.publicRank ?? $0.id) < ($1.publicRank ?? $1.id) }
                        .map { DraftBoardRow(prospect: $0, estimate: nil) }
                    : ranked.flatMap { $0.request == request ? $0.rows : nil }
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
                    Button { searchFocused = false; selectedProspect = p } label: {
                        HStack {
                            PlayerHeadshot(athlete: p.athlete, career: career, affiliation: p.school)
                            VStack(alignment: .leading) {
                                HStack(spacing: 4) {
                                    MarketLineText(line: career.marketLine(for: p, observer: club))
                                    if p.pinned { Image(systemName: "pin.fill").font(.caption).accessibilityLabel("Pinned") }
                                }
                                // Named colors: inside a button, the hierarchical styles are shades of the tint.
                                Text(p.school).font(.subheadline).foregroundStyle(Color.secondary)
                                Text([p.publicRank.map { "#\($0)" }, p.projectedRound].compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(Color.secondary)
                                let boardRole = p.evaluationRole(in: plan)
                                let matchesRole = !term.isEmpty && boardRole.name.localizedStandardContains(term)
                                if matchesRole || focus != nil || order != .publicBoard || p.boardRole != nil || !p.visits.isEmpty {
                                    let role = matchesRole ? boardRole : projectionRole(p)
                                    let estimate = role?.name == projectionRole(p)?.name
                                        ? row.estimate ?? career.prospectEstimate(for: p, observer: club, role: role)
                                        : career.prospectEstimate(for: p, observer: club, role: role)
                                    Text(role.map { "\($0.name) \(estimate.low)–\(estimate.high) · \(estimate.confidence)" } ?? "Overall · \(estimate.confidence)")
                                        .font(.caption).foregroundStyle(Color.primary)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary).accessibilityHidden(true)
                        }.contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("prospect-\(p.id)")
                }
            }
        }.navigationTitle(store.career?.market?.phase == .camp ? "Undrafted rookies" : "Draft board").navigationBarTitleDisplayMode(.inline)
            .screenHelp(.prospectRange, .confidence, .publicBoard, .pinnedProspect, .potential)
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
            .onReceive(store.$career.dropFirst()) { _ in
                revision = UUID()
                ranked = nil
            }
            .task(id: staffRequest) {
                guard let staffRequest, let career, let board = career.draft, ranked?.request != staffRequest,
                      let rows = await ranker.rows(for: board, in: career, request: staffRequest),
                      !Task.isCancelled, revision == staffRequest.revision else { return }
                ranked = (staffRequest, rows)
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
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back to board") { selectedProspect = nil } } }
                }
            }
            .onChange(of: store.career?.draft?.cursor) { _, cursor in
                guard let cursor, let board = store.career?.draft else { return }
                if let pick = tradingPick, pick.id != board.onClock?.id { tradingPick = nil }
                if let player = selectedProspect, board.board.first(where: { $0.id == player.id })?.teamID != nil { selectedProspect = nil }
                guard UIAccessibility.isVoiceOverRunning else { return }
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
        let ratings = drafted ? prospect.originalSkillRatings(observer: observer) : prospect.boardSkillRatings(observer: observer)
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
                    let estimate = if let low = rating.low, let high = rating.high { "\(low)–\(high)" } else { "Unscouted" }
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
        }.navigationTitle("Individual ratings").navigationBarTitleDisplayMode(.inline)
    }
}

struct ProspectCard: View {
    @EnvironmentObject var store: FrontOffice
    let club, prospectID: Int
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var rationale = ""
    @State private var question = ""
    var body: some View {
        VStack(spacing: 0) {
            report
            draftAction
        }.navigationTitle("Scouting report").navigationBarTitleDisplayMode(.inline)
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
                    FootballPlayerCard(face: PlayerCardFace(prospect: p, career: career, observer: club, draftYear: board.year))
                    LabeledContent("Potential", value: career.potentialRead(of: p, observer: club).text)
                        .accessibilityIdentifier("prospect-potential")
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
                            Text(room.details).font(.subheadline)
                        } label: {
                            Text(room.title)
                        }
                    }
                    if let owner = p.teamID, let slot = p.draftSlot {
                        LabeledContent("Pick #\(slot)", value: career.clubs[owner].name)
                        if let trade = p.draftTradeNote { Text(trade).font(.subheadline).accessibilityIdentifier("draft-trade-note") }
                        if let call = p.selectionProjection { Text(call.summary).accessibilityIdentifier("draft-role-projection") }
                        else if let role = p.boardRole { LabeledContent("Our board role", value: role) }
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
                    DisclosureGroup("Scout’s evidence") {
                        if let strength = brief.strength { Text("Strength · " + strength) }
                        if let concern = brief.concern { Text("Concern · " + concern) }
                        if let question = brief.question { Text("Open question · " + question) }
                        Text(brief.source).font(.caption).foregroundStyle(.secondary)
                        LabeledContent("Role confidence", value: career.prospectEstimate(for: p, observer: club, role: boardRole).confidence)
                    }.font(.subheadline)
                    if p.athlete.position == .qb && career.market?.phase != .camp {
                        NavigationLink("Project in our offense") {
                            QuarterbackFitRoom(career: career, club: club, prospect: p)
                        }.accessibilityIdentifier("project-passer")
                    }
                    if openFile {
                        Button(p.pinned ? "Remove pin" : "Pin to board") { store.edit { $0.pinProspect(p.id) } }
                            .buttonStyle(.borderless)
                    }
                    DisclosureGroup("College production · \(String(p.collegeSnaps)) snaps") {
                        if let production = p.collegeProduction { Text(production) }
                        Text(p.collegeNote)
                    }
                }
                let drafted = p.draftSlot != nil
                let ratings = drafted ? p.originalSkillRatings(observer: club) : p.boardSkillRatings(observer: club)
                if !ratings.isEmpty {
                    // Every scouted rating on the report itself (#459). Sources and growth stay one tap away.
                    Section {
                        ForEach(ratings) { rating in
                            let estimate = if let low = rating.low, let high = rating.high { "\(low)–\(high)" } else { "Unscouted" }
                            LabeledContent(rating.label, value: estimate)
                                .monospacedDigit()
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("prospect-rating-\(rating.id)")
                        }
                    } header: {
                        Text(drafted ? "Ratings · draft day read" : "Ratings · staff read")
                    }
                }
                Section("Projected football roles") {
                    ForEach(roles.sorted { $0.name == boardRole.name && $1.name != boardRole.name }, id: \.name) { role in
                        let projection = career.prospectEstimate(for: p, observer: club, role: role)
                        let tape = p.assignment(for: role)
                        let filed = p.visits.first { $0.method == .film && $0.roleName == role.name }
                        VStack(alignment: .leading) {
                            LabeledContent(role.name, value: "\(projection.low)–\(projection.high)")
                            Text(role.assignment).font(.caption).foregroundStyle(.secondary)
                            if let tape { Text(tape.inventory).font(.subheadline) }
                            Text(role.name == scheme.name ? "Club scheme · \(projection.confidence)" : projection.confidence).font(.caption)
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
                                    store.edit { try $0.scout(p.id, method: .film, roleName: role.name) }
                                } label: {
                                    Text("Study \(role.name.lowercased()) film")
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                .accessibilityIdentifier("study-film-\(role.name)")
                                .disabled(store.busy || board.remainingVisits == 0)
                            }
                        }
                    }
                    if let scout = career.staffMember(.scouting, club: club), scout.scoutingRegion == p.region {
                        Text("\(scout.name) covers this school's region.").font(.caption)
                    }
                }
                Section("Scouting file") {
                    if openFile {
                        LabeledContent("Visits available", value: String(board.remainingVisits))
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
                            Button("Assign \(visit.method.rawValue.lowercased())") {
                                store.edit { try $0.scout(p.id, method: visit.method) }
                            }
                            .buttonStyle(.borderless)
                            .disabled(store.busy || board.remainingVisits == 0)
                            ScoutCoverage(visit: visit)
                        }
                    }
                }
                if p.teamID != nil {
                    if let note = p.selectionRationale { LabeledContent("Draft-day note", value: note) }
                    if let question = p.openQuestion { LabeledContent("Camp question", value: question) }
                }
            }
        }
    }

    @ViewBuilder private var draftAction: some View {
        if let career = store.career, career.market?.phase == .draft, let board = career.draft,
           board.cursor < board.order.count, board.order[board.cursor].owner == club,
           let p = board.board.first(where: { $0.id == prospectID }), p.teamID == nil,
           let pick = board.remainingPicks(for: club).first {
            let role = p.evaluationRole(in: career.clubs[club].plan)
            let grade = career.prospectEstimate(for: p, observer: club, role: role)
            VStack(alignment: .leading, spacing: 4) {
                Text("Pick #\(pick.slot) · \(pick.terms)").font(.subheadline)
                Text("\(role.name) · \(grade.low)–\(grade.high)").font(.subheadline).foregroundStyle(.secondary)
                Button {
                    store.edit(feedback: .draft) { try $0.chooseProspect(p.id, rationale: rationale, openQuestion: question) }
                } label: {
                    Text("Draft \(p.athlete.name)").fontWeight(.bold).prominentLabel()
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.busy)
                .accessibilityIdentifier("draft-player")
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
