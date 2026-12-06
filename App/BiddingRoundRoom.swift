import SwiftUI

struct BiddingRoundRoom: View {
    @EnvironmentObject private var store: FrontOffice
    let round: SpringBiddingRound
    let career: Career
    let club: Int
    @State private var search = ""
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
        List {
            Section {
                Text(round.title).font(.headline)
                Text(round.summary).foregroundStyle(.secondary)
            }
            if !ownOffers.isEmpty { Section("Your offers") { ForEach(ownOffers) { row($0) } } }
            if !signings.isEmpty { Section("League signings") { ForEach(signings) { row($0) } } }
            if matches.isEmpty { Text(search.isEmpty ? "No players signed in this round." : "No matching results.") }
        }
        .searchable(text: $search, prompt: "Player, position or club")
        .navigationTitle("Bidding results")
    }

    private func row(_ entry: SpringMarketEntry) -> some View {
        let destination = entry.signing.map { career.clubs[$0.club].name } ?? "Free agent"
        return NavigationLink {
            List {
                FootballPlayerCard(face: entry.card(in: career, year: round.year, observer: club, showBid: ours))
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
                    OfferAnswerSections(answer: answer, regularSeasonWeeks: career.regularSeasonWeeks)
                }
            }.navigationTitle(entry.player.name).navigationBarTitleDisplayMode(.inline)
        } label: {
            HStack {
                PlayerHeadshot(athlete: entry.player, career: career, affiliation: destination)
                VStack(alignment: .leading) {
                    MarketLineText(line: career.marketLine(for: entry.player, observer: club))
                    if ours, let bid = entry.bid { Text(bid.outcome.rawValue).font(.subheadline) }
                    Text(destination).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityIdentifier("market-result-\(entry.id)")
    }
}
