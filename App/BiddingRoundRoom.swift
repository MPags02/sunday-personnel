import SwiftUI

struct BiddingRoundRoom: View {
    let round: SpringBiddingRound
    let career: Career
    let club: Int
    @State private var search = ""

    var body: some View {
        List { BiddingRoundRows(round: round, career: career, club: club, search: search) }
            .searchable(text: $search, prompt: "Player, position or club")
            .navigationTitle("Bidding results")
            .playerFiles()
    }
}

/// One bidding round as a table (#496): the GM's own bids with how each ended, then the league's signings.
/// A row opens the player's card, the terms side by side and the bidding report.
struct BiddingRoundRows: View {
    @EnvironmentObject private var store: FrontOffice
    let round: SpringBiddingRound
    let career: Career
    let club: Int
    let search: String
    private var ours: Bool { round.managedClub == club }

    private var currentRoundCareer: Career? {
        guard let live = store.career, live.id == career.id, live.userClub == club,
              round.hasCurrentActions(in: live) else { return nil }
        return live
    }

    var body: some View {
        let matches = round.entries.filter { entry in
            guard ours || entry.signing != nil else { return false }
            let team = entry.signing.map { career.clubs[$0.club].name } ?? ""
            return search.isEmpty || [entry.player.name, entry.player.position.rawValue, team]
                .contains { $0.localizedCaseInsensitiveContains(search) }
        }
        let ownOffers = matches.filter { ours && $0.bid != nil }
        let signings = matches.filter { !ours || $0.bid == nil }
        Section {
            Text(round.title).font(.headline)
            HStack(alignment: .top, spacing: 8) {
                CapFigure(title: "Signed", value: String(round.signingCount))
                CapFigure(title: "Multiple bids", value: String(round.contestedCount))
                CapFigure(title: "Your bids", value: String(round.entries.filter { ours && $0.bid != nil }.count))
            }
        }
        if !ownOffers.isEmpty { Section("Your offers") { ForEach(ownOffers) { row($0) } } }
        if !signings.isEmpty { Section("League signings") { ForEach(signings) { row($0) } } }
        if matches.isEmpty {
            Section { Text(search.isEmpty ? "No players signed in this round." : "No matching results.") }
        }
    }

    private func short(_ deal: Deal) -> String {
        deal.partialSeasonPay ?? "\(deal.years) yr · \(money(deal.originalAnnual))"
    }

    /// One word for how the GM's bid ended.
    private func verdict(_ outcome: BidOutcome) -> (word: String, ink: Color) {
        switch outcome {
        case .signed: ("SIGNED", Palette.gain)
        case .elsewhere: ("LOST", Palette.alert)
        case .countered: ("COUNTER", Palette.marker)
        case .declined: ("DECLINED", Palette.alert)
        case .waiting: ("WAITING", Color.secondary)
        case .cap: ("NO CAP ROOM", Palette.alert)
        case .full: ("ROSTER FULL", Palette.alert)
        case .fallback: ("WITHDRAWN", Color.secondary)
        case .replacementUnavailable: ("MOVE UNAVAILABLE", Palette.alert)
        }
    }

    private func terms(_ entry: SpringMarketEntry) -> [[String]] {
        var rows: [[String]] = []
        func line(_ title: String, _ deal: Deal) -> [String] {
            [title, deal.partialSeasonPay == nil ? String(deal.years) : "–", deal.partialSeasonPay ?? money(deal.originalAnnual), money(deal.guaranteed)]
        }
        if ours, let bid = entry.bid {
            rows.append(line("Our bid", bid.terms))
            if let counter = bid.counter { rows.append(line("Counter", counter)) }
        }
        if let signing = entry.signing { rows.append(line(career.clubs[signing.club].name, signing.terms)) }
        return rows
    }

    private func row(_ entry: SpringMarketEntry) -> some View {
        let destination = entry.signing.map { career.clubs[$0.club].name } ?? "Free agent"
        let bid = ours ? entry.bid : nil
        let result = bid.map { verdict($0.outcome) }
        let signed = entry.signing.map { "\(destination) · \(short($0.terms))" }
        return NavigationLink {
            List {
                FootballPlayerCard(face: entry.card(in: career, year: round.year, observer: club, showBid: ours))
                NavigationLink("Player file") { PlayerFileRoom(target: .player(entry.id)) }
                    .accessibilityIdentifier("market-result-player-file")
                let table = terms(entry)
                if !table.isEmpty {
                    Section("Terms") {
                        FigureTable(columns: ["Deal", "Years", "Per year", "Guaranteed"], rows: table)
                            .font(.subheadline)
                            .accessibilityIdentifier("bidding-terms")
                    }
                }
                if let live = currentRoundCareer, let depth = live.signingDepth(for: entry.id) {
                    Section("Depth chart") {
                        Text(depth.current)
                        if let placement = depth.placement {
                            Button(placement.action) {
                                store.edit(feedback: .depthChart) { try $0.placeSigning(entry.id, placementKey: placement.key) }
                            }
                            .disabled(store.busy)
                        }
                    }
                }
                Section("Bidding report") {
                    ForEach(entry.report(clubs: career.clubs, showBid: ours), id: \.self) { Text($0) }
                    if let live = currentRoundCareer, entry.bid?.outcome == .countered, live.agentCounter(for: entry.id, extending: false) != nil {
                        NavigationLink("Review agent's counter") { DealEditor(player: entry.player, club: club, extending: false) }
                    }
                    if let live = currentRoundCareer, entry.canRevisitInterest(in: live.market) {
                        NavigationLink("Review offer terms") { DealEditor(player: entry.player, club: club, extending: false) }
                    }
                }
                // The agent's reasons for this round's answer, in his own figures (#468).
                if ours, let answer = (currentRoundCareer ?? career).offerAnswer(for: entry.id),
                   answer.phase == .freeAgency, answer.round == round.number, answer.leagueYear == round.year {
                    OfferAnswerSections(answer: answer)
                }
            }.navigationTitle(entry.player.name).playerFiles().navigationBarTitleDisplayMode(.inline)
        } label: {
            HStack {
                PlayerHeadshot(athlete: entry.player, career: career, affiliation: destination)
                VStack(alignment: .leading, spacing: 2) {
                    MarketLineText(line: entry.marketLine(in: career, observer: club), file: .player(entry.id))
                    if let bid {
                        HStack(alignment: .firstTextBaseline) {
                            Text(verbatim: "Our bid \(short(bid.terms))").font(.footnote).monospacedDigit().foregroundStyle(Color.primary)
                            Spacer(minLength: 6)
                            if let result {
                                Text(verbatim: result.word).font(.footnote.weight(.heavy)).foregroundStyle(result.ink)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: "\(bid.outcome.rawValue). Our bid \(short(bid.terms))"))
                    }
                    Text(verbatim: signed ?? destination).font(.footnote).monospacedDigit().foregroundStyle(Color.secondary)
                }
            }
        }
        .accessibilityIdentifier("market-result-\(entry.id)")
    }
}
