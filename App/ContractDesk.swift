import SwiftUI
import UIKit

/// What a release would do, priced once per change to the club's books rather than on every redraw.
private struct ContractPricing: Equatable {
    let key: Int
    let quote: ReleaseQuote?
    let block: String?
}

private enum ContractRoute: Hashable {
    case extend, shop, tradeDesk
}

/// One of the GM's players and his money (#496): the cap figures that decide a move on top, pay and cap by
/// year as tables, a restructure he can size with a slider, and the moves pinned to the bottom of the screen.
struct PlayerContract: View {
    @EnvironmentObject var store: FrontOffice
    let club, playerID: Int
    @State private var release = false
    @State private var pendingTag: MoveConfirmation?
    @State private var restructuring = false
    @State private var amount = 0
    @State private var submitted = false
    @State private var pricing: ContractPricing?
    @State private var route: ContractRoute?

    private var pricingKey: Int {
        guard let career = store.career, let market = career.market else { return 0 }
        return market.capRoom(for: career.clubs[club]) &+ career.clubs[club].players.count &* 31
            &+ market.remainingBonus(for: playerID) &* 7 &+ (market.extensions[playerID]?.guaranteed ?? 0)
    }

    var body: some View {
        let career = store.career
        let market = career?.market
        let player = career?.clubs[club].players.first { $0.id == playerID }
        let priced = pricing?.key == pricingKey ? pricing : nil
        List {
            if let career, let m = market, let p = player, let deal = m.contracts[p.id] {
                Section { top(p, deal: deal, career: career, market: m, quote: priced?.quote, loading: priced == nil) }
                status(p, career: career, market: m)
                Section("Pay by year") {
                    ContractTermsRows(career: career, playerID: p.id)
                    if let next = m.extensions[p.id] {
                        Text("Extension agreed · \(next.years) yr · \(money(next.originalAnnual))/yr · \(money(next.guaranteed)) guaranteed")
                            .font(.subheadline)
                    }
                }
                if let quote = priced?.quote, !quote.years.isEmpty {
                    Section("Cap by year") {
                        FigureTable(columns: ["Year", "Cap hit", "Dead if cut", "Cut saves"], rows: quote.years.map {
                            [String($0.year), money($0.capNumber), money($0.deadCap), money($0.savings)]
                        })
                        .accessibilityIdentifier("contract-cap-years")
                    }
                }
                let limit = career.contractRestructureLimit(p.id)
                if limit > 0 { restructure(p, limit: limit, career: career, capYears: priced?.quote?.years ?? []) }
                if let read = career.resignRead(of: p, club: club) {
                    Section("Re-sign read") {
                        Text(read.outlook.rawValue).font(.headline)
                        ForEach(read.reasons, id: \.self) { Text($0) }
                        Text(read.agentNote).foregroundStyle(.secondary)
                        Text("Priorities · " + career.contractPriorities(of: p).summary).font(.subheadline)
                    }.accessibilityIdentifier("resign-read")
                } else if let closed = career.extensionStatus(for: p.id).reason {
                    // Say why there is no Extend button (#539).
                    Section("Extension") {
                        Text(closed).foregroundStyle(Color.secondary).accessibilityIdentifier("extension-closed")
                    }
                }
                if let report = m.signingReport(for: p.id) {
                    Section("Last free agency") {
                        Text(report.reason)
                        Text(report.bidderSummary).foregroundStyle(.secondary)
                    }
                }
                if career.tradeWindowOpen && deal.years > 0 {
                    Section {
                        Button("Trade desk") { route = .tradeDesk }
                    }
                }
                if releaseOpen(m), let reason = priced?.block {
                    Section {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Release unavailable")
                            Text(reason).font(.caption).foregroundStyle(Color.secondary)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("release-unavailable")
                    }
                }
            } else { Text("Player has left the roster.") }
        }
        .navigationTitle("Contract").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if let career, let m = market, let p = player, let deal = m.contracts[p.id] {
                bar(p, deal: deal, career: career, market: m, priced: priced)
            }
        }
        .task(id: pricingKey) {
            guard let career else { return }
            let key = pricingKey
            pricing = ContractPricing(key: key, quote: career.releaseQuote(for: playerID), block: career.releaseBlock(for: playerID))
        }
        .onChange(of: market?.remainingBonus(for: playerID)) { _, _ in
            if submitted {
                submitted = false
                restructuring = false
            }
        }
        .navigationDestination(item: $route) { route in
            switch route {
            case .extend:
                if let p = store.career?.clubs[club].players.first(where: { $0.id == playerID }) {
                    DealEditor(player: p, club: club, extending: true)
                } else {
                    Text("Player has left the roster.")
                }
            case .shop: ShopOffersRoom(club: club, assets: TradeAssets(players: [playerID]))
            case .tradeDesk: TradeDesk(club: club)
            }
        }
        // The release sheet shows the cap consequences before the GM confirms (#453).
        .sheet(isPresented: $release) { ReleaseSheet(playerID: playerID) }
    }

    private func releaseOpen(_ market: LeagueMarket) -> Bool {
        [.season, .camp, .freeAgency, .retention].contains(market.phase)
    }

    /// His face, name and overall on the club's green, with the three cap figures that decide a move.
    private func top(_ p: Athlete, deal: Deal, career: Career, market m: LeagueMarket, quote: ReleaseQuote?, loading: Bool) -> some View {
        let line = career.marketLine(for: p, observer: career.userClub ?? club)
        let expiring = m.rights[p.id] == club
        let through = career.personnelYear + deal.years + (m.extensions[p.id]?.years ?? 0) - 1
        let first = quote?.years.first
        let missing = loading ? "…" : "–"
        let soft = Color.white.opacity(0.75)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PlayerHeadshot(athlete: p, career: career, affiliation: career.clubs[club].name)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: p.name).font(.system(.title2, design: .serif).weight(.bold))
                        .lineLimit(1).minimumScaleFactor(0.6).opensPlayerFile(.athlete(p))
                    Text(verbatim: "\(p.position.rawValue) · \(p.age) · " + (expiring ? "Expiring" : "Signed through \(through)"))
                        .font(.footnote).foregroundStyle(soft)
                    if let option = m.fifthYearDecisions?[p.id], option.outcome == .exercised, deal.fifthYearDraftClass != nil {
                        Text(verbatim: "\(option.optionYear) fifth-year option").font(.footnote).foregroundStyle(soft)
                    }
                }
                Spacer(minLength: 4)
                RatingChip(range: line.range)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: line.text))
            HStack(alignment: .top, spacing: 8) {
                CapFigure(title: "Cap hit", value: capHit(of: p.id, club: club, in: m).map(money) ?? "–", tint: .white, caption: soft)
                CapFigure(title: "Dead if cut", value: first.map { money($0.deadCap) } ?? missing, tint: .white, caption: soft)
                CapFigure(title: "Cut saves", value: first.map { money($0.savings) } ?? missing,
                           tint: (first?.savings ?? 0) < 0 ? Palette.alertOnGreen : Palette.lime, caption: soft)
            }
        }
        .foregroundStyle(Color.white)
        .padding(14)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Palette.clubGreen)
    }

    @ViewBuilder
    private func status(_ p: Athlete, career: Career, market m: LeagueMarket) -> some View {
        let holdout = career.holdoutStatus(of: p.id)
        let morale = career.morale(of: p)
        let tagged = m.phase == .retention && m.taggedPlayers?[club] == p.id
        if holdout != nil || morale != nil || tagged {
            Section {
                if let holdout {
                    Text(holdout.text).font(.subheadline).accessibilityIdentifier("contract-holdout")
                }
                if let morale {
                    Text("Morale · " + morale.summary).font(.subheadline).accessibilityIdentifier("contract-morale")
                }
                if tagged {
                    Text("Playing on franchise tag · \(FranchiseTagQuote.extensionDeadline)").font(.subheadline)
                }
            }
        }
    }

    /// Salary to bonus. Closed, it is one button. Open, a slider sizes the conversion and the tables show each
    /// season before and after; the pinned bar then carries the convert button.
    @ViewBuilder
    private func restructure(_ p: Athlete, limit: Int, career: Career, capYears: [ReleaseQuote.Year]) -> some View {
        if !restructuring {
            Section {
                Button("Restructure contract") {
                    amount = min(1_000, limit)
                    restructuring = true
                }
                LabeledContent("Most he can convert", value: money(limit))
            }
        } else {
            let quote = try? career.restructureQuote(for: p.id, amount: amount)
            Section("Restructure · salary to bonus") {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Convert").font(.subheadline)
                        Spacer()
                        Text(verbatim: money(amount)).font(.system(.title2, design: .serif).weight(.bold)).monospacedDigit()
                    }
                    Slider(value: Binding(get: { Double(amount) }, set: { amount = min(limit, max(0, Int(($0 / 50).rounded()) * 50)) }),
                           in: 0...Double(limit)) {
                        Text("Salary to convert")
                    } minimumValueLabel: {
                        Text("$0").font(.caption2)
                    } maximumValueLabel: {
                        Text(verbatim: money(limit)).font(.caption2)
                    }
                    .tint(Palette.lime)
                    .accessibilityIdentifier("restructure-amount")
                    .accessibilityValue(money(amount))
                }
                if let quote {
                    HStack(alignment: .top, spacing: 8) {
                        CapFigure(title: "Room created", value: money(quote.roomCreated), tint: Palette.gain)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Cap room created")
                            .accessibilityValue(money(quote.roomCreated))
                            .accessibilityIdentifier("restructure-room-created")
                        CapFigure(title: "Bonus paid now", value: money(quote.bonus))
                        CapFigure(title: "New guarantee", value: money(quote.newGuarantee))
                    }
                    let now = Dictionary(capYears.map { ($0.year, $0.capNumber) }, uniquingKeysWith: { first, _ in first })
                    FigureTable(columns: ["Year", "Hit now", "Hit after", "Club room", "Dead after"], rows: quote.seasons.map { season in
                        [String(season.year), now[season.year].map(money) ?? "–", money(season.capCharge),
                         season.room < 0 ? "Short " + money(-season.room) : money(season.room), money(season.deadIfReleased)]
                    })
                    .font(.footnote)
                    .accessibilityIdentifier("restructure-seasons")
                    if !quote.accepted {
                        Text("The player declined this amount.").foregroundStyle(.secondary)
                    } else if !quote.fitsCap {
                        Text("A later season would be over the cap.").foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    /// The moves, pinned where the thumb is: extend, tag, trade and release, or the conversion while a
    /// restructure is open.
    @ViewBuilder
    private func bar(_ p: Athlete, deal: Deal, career: Career, market m: LeagueMarket, priced: ContractPricing?) -> some View {
        let tag = career.franchiseTagQuote(for: p)
        let canExtend = career.canExtend(p.id)
        let canTrade = career.tradeWindowOpen && deal.years > 0
        let canRelease = releaseOpen(m) && priced != nil && priced?.block == nil
        if restructuring {
            let quote = try? career.restructureQuote(for: p.id, amount: amount)
            HStack(spacing: 8) {
                Button("Cancel") { restructuring = false }
                    .buttonStyle(DeskButtonStyle())
                    .frame(maxWidth: 96)
                Button("Convert \(money(amount)) to bonus") {
                    let conversion = amount
                    submitted = true
                    let created = quote.map { ": \(money($0.roomCreated)) cap room this season" } ?? ""
                    store.edit(done: "Restructured \(p.name)\(created)") {
                        try $0.restructure(p.id, amount: conversion)
                    }
                }
                .buttonStyle(DeskButtonStyle(kind: .primary))
                .disabled(amount <= 0 || quote?.accepted != true || quote?.fitsCap != true || store.busy)
                .accessibilityIdentifier("confirm-restructure")
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.bar)
        } else if canExtend || tag != nil || canTrade || canRelease {
            HStack(spacing: 8) {
                if canExtend {
                    Button { route = .extend } label: { Text("Extend") }
                        .buttonStyle(DeskButtonStyle(kind: .primary))
                        .accessibilityLabel(career.isHoldingOut(p.id) ? "Negotiate a new contract" : "Negotiate extension")
                }
                if let tag {
                    Button {
                        pendingTag = career.tagConfirmation(for: p) {
                            store.edit(done: "Franchise tag applied to \(p.name)") { try $0.useTag(on: p.id) }
                        }
                    } label: { Text("Tag") }
                        .buttonStyle(DeskButtonStyle())
                        .disabled(tag.roomAfter < 0 || store.busy)
                        .accessibilityLabel("Franchise tag · \(money(tag.price))")
                        .accessibilityValue(tag.budget)
                        .confirmsMove($pendingTag)
                }
                if canTrade {
                    Button { route = .shop } label: { Text("Trade") }
                        .buttonStyle(DeskButtonStyle())
                        .accessibilityLabel("Shop to the league")
                        .accessibilityIdentifier("contract-shop-player")
                }
                if canRelease {
                    Button { release = true } label: { Text("Release") }
                        .buttonStyle(DeskButtonStyle(kind: .warning))
                        .accessibilityLabel("Release player")
                        .accessibilityIdentifier("release-player")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.bar)
        }
    }
}
