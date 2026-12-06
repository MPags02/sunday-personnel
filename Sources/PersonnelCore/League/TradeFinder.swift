import Foundation

private typealias PricedPick = (right: PickRight, value: Double)

/// One rival club's best return for the assets the GM is shopping (#464). The GM is the proposal's buyer, so the
/// club decides it exactly as it would a proposal built by hand.
public struct TradeFinderOffer: Equatable, Identifiable {
    public let club: Int
    public let proposal: TradeProposal
    /// The club's opinion of what the GM sends.
    public let theirValue: Int
    /// The GM's own opinion of what comes back.
    public let returnValue: Int
    public var id: Int { club }
}

/// A club that made no offer, and why.
public struct TradeFinderPass: Equatable, Identifiable {
    public let club: Int
    public let reason: String
    public var id: Int { club }
}

public struct TradeFinderReplies: Equatable {
    public let offers: [TradeFinderOffer]
    public let passes: [TradeFinderPass]
}

/// A rival player the GM could ask about, with the price his club puts on him.
public struct TradeTarget: Equatable, Identifiable {
    public let club: Int
    public let player: Athlete
    /// The owning club's asking price in trade value, including its margin and the cost of replacing a starter.
    public let asking: Int
    /// True when his club has put him up for sale and asks less than its full value.
    public let listed: Bool
    /// Whether his club would move him at all, and on what terms (#467).
    public let availability: TradeAvailability
    public let capHit, years: Int
    public var id: Int { player.id }
}

/// The club's answer to "what would it take?".
public struct TradeCounter: Equatable {
    /// `blocked`: the price is agreed, but a roster or cap limit stops the deal until the GM makes room.
    public enum Kind: Equatable { case accepted, add, sweetened, blocked, refused }
    public let kind: Kind
    /// The proposal the club would sign, when there is one.
    public let proposal: TradeProposal?
    public let note: String
}

/// One club's books on either side of a proposal.
public struct TradeClubBooks: Equatable, Identifiable {
    public let club: Int
    public let season: Int
    public let roomBefore, roomAfter, nextRoomBefore, nextRoomAfter: Int
    public let rosterBefore, rosterAfter, rosterLimit: Int
    /// The reserves this club waives to make room for the players it receives.
    public let waived: [Athlete]
    public var id: Int { club }
}

/// A possible trade partner as the GM's office sees it.
public struct TradePartnerLine: Equatable, Identifiable {
    public let club: Int
    public let record: String
    public let capRoom: Int
    public let picks: Int
    /// The starting job the GM's staff reads as the club's weakest, and that read.
    public let weakest: Position?
    public let weakestRead: Int?
    public var id: Int { club }
}

public extension Career {
    /// The roster limit trades must respect in the current phase.
    var tradeRosterLimit: Int { market?.rosterLimit ?? LeagueMarket.offseasonRoster }

    /// A trade value as the nearest draft round at the middle of next year's order: "R2" for about 12,000.
    func pickEquivalent(_ value: Int) -> String {
        let capScale = Double(market?.cap ?? LeagueMarket.standardCap) / Double(LeagueMarket.standardCap)
        guard value > 0 else { return "–" }
        let rounds = (1...7).map { ($0, 29_000 * capScale / pow(Double($0), 1.25)) }
        // Above a first-round pick the price is counted in first-round picks, to the nearest half.
        let firsts = (Double(value) / rounds[0].1 * 2).rounded() / 2
        if firsts >= 1.5 { return (firsts == firsts.rounded() ? String(Int(firsts)) : String(firsts)) + "×R1" }
        if Double(value) < rounds[6].1 * 0.6 { return "<R7" }
        return "R\(rounds.min { abs($0.1 - Double(value)) < abs($1.1 - Double(value)) }!.0)"
    }

    /// Every rival's best return for these assets of the GM's, best first. With a position, a club leads its
    /// return with the player there the GM's staff reads highest among those it can afford to move; picks fill
    /// the rest. Reading offers changes nothing and draws no random numbers.
    func tradeOffers(for assets: TradeAssets, wanting position: Position? = nil) -> TradeFinderReplies {
        guard let user = userClub, tradeWindowOpen, let market, !assets.empty else { return TradeFinderReplies(offers: [], passes: []) }
        var offers: [TradeFinderOffer] = [], passes: [TradeFinderPass] = []
        for club in clubs.indices where club != user {
            guard let incoming = try? tradeValue(assets, from: user, for: club) else { continue }
            guard incoming > 0 else {
                passes.append(TradeFinderPass(club: club, reason: "Sees no value in the package"))
                continue
            }
            var wanted = TradeAssets()
            // What the club can part with before its 5% margin.
            var budget = incoming / 1.05
            if let position {
                // The player there the GM's staff reads highest, among those the club would move for this.
                let room = clubs[club].depth(at: position).filter { (market.contracts[$0.id]?.years ?? 0) > 0 }
                    .map { (player: $0, read: staffGrade(of: $0, for: user)) }
                    .sorted { first, second in
                        if first.read != second.read { return first.read > second.read }
                        return first.player.id < second.player.id
                    }
                    .map(\.player)
                for candidate in room {
                    let proposal = TradeProposal(id: 0, buyer: user, seller: club, offered: assets,
                                                 wanted: TradeAssets(players: [candidate.id]), year: year, week: week)
                    guard let review = try? assess(proposal, ignoringLimits: true), review.acceptable else { continue }
                    wanted.players = [candidate.id]
                    budget = Double(-review.difference) / 1.05
                    break
                }
                guard !wanted.players.isEmpty else {
                    passes.append(TradeFinderPass(club: club, reason: "No \(position.rawValue) it would move for this"))
                    continue
                }
            }
            for pick in pricedPicks(of: club, richestFirst: true) where wanted.picks.count < 3 && pick.value <= budget {
                wanted.picks.append(pick.right.id)
                budget -= pick.value
            }
            guard !wanted.empty else {
                passes.append(TradeFinderPass(club: club, reason: "No pick small enough to match"))
                continue
            }
            var proposal = TradeProposal(id: 0, buyer: user, seller: club, offered: assets, wanted: wanted, year: year, week: week)
            var review = try? assess(proposal)
            // Rounding or a pick on the clock can leave the package a shade short: drop the smallest pick.
            while let current = review, current.feasible, !current.acceptable, !proposal.wanted.picks.isEmpty {
                proposal.wanted.picks.removeLast()
                review = proposal.wanted.empty ? nil : try? assess(proposal)
            }
            guard let review, !proposal.wanted.empty else {
                passes.append(TradeFinderPass(club: club, reason: "No pick small enough to match"))
                continue
            }
            guard review.feasible else {
                let mine = review.reason.hasPrefix(clubs[user].name)
                passes.append(TradeFinderPass(club: club, reason: review.reason.contains("cap room")
                    ? (mine ? "You need cap room" : "Needs cap room") : (mine ? "You need a roster spot" : "Needs a roster spot")))
                continue
            }
            guard review.acceptable else {
                passes.append(TradeFinderPass(club: club, reason: "Values its assets above this"))
                continue
            }
            let back = (try? tradeValue(proposal.wanted, from: club, for: user)) ?? 0
            offers.append(TradeFinderOffer(club: club, proposal: proposal, theirValue: Int(incoming.rounded()),
                                           returnValue: Int(back.rounded())))
        }
        offers.sort { first, second in
            if first.returnValue != second.returnValue { return first.returnValue > second.returnValue }
            return first.club < second.club
        }
        return TradeFinderReplies(offers: offers, passes: passes)
    }

    /// The asking price a club puts on one of its players before any offer is on the table.
    func tradeAsk(for playerID: Int, from club: Int) -> Int? {
        guard clubs.indices.contains(club), let own = tradeValue(ofPlayer: playerID, from: club, for: club) else { return nil }
        let trade = TradeProposal(id: 0, buyer: userClub ?? club, seller: club, offered: TradeAssets(),
                                  wanted: TradeAssets(players: [playerID]), year: year, week: week)
        let cover = coverCosts(trade).costs.reduce(0, +)
        // A club that has put the player up for sale asks only part of its value (#367).
        let price = (own > 0 ? Double(own) * saleAskingShare(trade) : Double(own)) + corePremium([playerID], seller: club)
        return Int((price + abs(price) * 0.05 + cover).rounded(.up))
    }

    /// True when the club has put the player up for sale and asks less than its full value for him.
    func tradeListed(_ playerID: Int, by club: Int) -> Bool {
        let trade = TradeProposal(id: 0, buyer: userClub ?? club, seller: club, offered: TradeAssets(),
                                  wanted: TradeAssets(players: [playerID]), year: year, week: week)
        return saleAskingShare(trade) < 1
    }

    /// Every rival player under contract at a position, with his club's asking price. The screens show each one
    /// by the GM staff's read.
    func tradeTargets(at position: Position) -> [TradeTarget] {
        guard let user = userClub, let market else { return [] }
        var targets: [TradeTarget] = []
        for club in clubs where club.id != user {
            for player in club.depth(at: position) {
                guard let deal = market.contracts[player.id], deal.years > 0,
                      let asking = tradeAsk(for: player.id, from: club.id) else { continue }
                targets.append(TradeTarget(club: club.id, player: player, asking: asking,
                                           listed: tradeListed(player.id, by: club.id),
                                           availability: tradeAvailability(of: player.id, from: club.id), capHit: deal.current,
                                           years: deal.years + (market.extensions[player.id]?.years ?? 0)))
            }
        }
        return targets
    }

    /// The club's answer to a proposal that may be short, over or incomplete. When the GM is short it names the
    /// smallest set of his picks (three at most) that closes the gap; when he overpays it adds picks of its own.
    func tradeCounter(to trade: TradeProposal) -> TradeCounter {
        guard tradeWindowOpen else { return TradeCounter(kind: .refused, proposal: nil, note: TradeError.deadline.rawValue) }
        guard !trade.wanted.empty || !trade.offered.empty else {
            return TradeCounter(kind: .refused, proposal: nil, note: "Choose an asset on either side first.")
        }
        let seller = clubs[trade.seller].name
        if let kept = notForSale(trade.wanted.players, seller: trade.seller) {
            return TradeCounter(kind: .refused, proposal: nil,
                                note: "\(seller) will not trade \(kept.name), its starting quarterback, for any package.")
        }
        let mine = pricedPicks(of: trade.buyer, excluding: trade.offered.picks, richestFirst: false)
        let theirs = pricedPicks(of: trade.seller, excluding: trade.wanted.picks, richestFirst: true)
        var probe = trade
        var seeded: Int?
        if probe.offered.empty {
            guard let cheapest = mine.first else {
                return TradeCounter(kind: .refused, proposal: nil, note: "You have no picks to offer. Add a player.")
            }
            probe.offered.picks = [cheapest.right.id]
            seeded = cheapest.right.id
        }
        if probe.wanted.empty {
            // Nothing asked for yet: the club names the picks it would give for the offer.
            guard let incoming = try? tradeValue(probe.offered, from: trade.buyer, for: trade.seller) else {
                return TradeCounter(kind: .refused, proposal: nil, note: TradeError.ownership.rawValue)
            }
            var budget = incoming / 1.05
            for pick in theirs where probe.wanted.picks.count < 3 && pick.value <= budget {
                probe.wanted.picks.append(pick.right.id)
                budget -= pick.value
            }
            while !probe.wanted.picks.isEmpty, let review = try? assess(probe, ignoringLimits: true), !review.acceptable {
                probe.wanted.picks.removeLast()
            }
            guard !probe.wanted.empty else {
                return TradeCounter(kind: .refused, proposal: nil, note: "\(seller) has no pick small enough to match this offer.")
            }
            return named(probe, kind: .sweetened, note: "\(seller) would give this for your offer.")
        }
        guard let review = try? assess(probe, ignoringLimits: true) else {
            return TradeCounter(kind: .refused, proposal: nil, note: TradeError.ownership.rawValue)
        }
        if review.acceptable && seeded == nil {
            // The GM is over the price. The club adds what the surplus covers.
            var budget = Double(-review.difference) / 1.05
            var richer = trade
            for pick in theirs where richer.wanted.picks.count - trade.wanted.picks.count < 3 && pick.value <= budget {
                richer.wanted.picks.append(pick.right.id)
                budget -= pick.value
            }
            while richer != trade, (try? assess(richer, ignoringLimits: true))?.acceptable != true { richer.wanted.picks.removeLast() }
            if richer != trade {
                return named(richer, kind: .sweetened, note: "\(seller) adds to its side to even the deal.")
            }
            return named(trade, kind: .accepted, note: "\(seller) accepts this as it stands.")
        }
        // Short with the probe's offer. Find the cheapest picks whose value closes the gap. The decision truncates
        // its gap to a whole number, so a positive gap needs one more point to be safe.
        var base = trade
        var needed = Double(review.difference > 0 ? review.difference + 1 : review.difference)
        if seeded != nil {
            // The seeded pick is part of the search, not of the GM's offer.
            base.offered.picks = []
            needed += mine[0].value
        }
        var sets: [(ids: [Int], sum: Double)] = []
        func consider(_ picks: [PricedPick]) {
            var sum = 0.0
            for pick in picks { sum += pick.value }
            if sum >= needed { sets.append((ids: picks.map(\.right.id), sum: sum)) }
        }
        for i in mine.indices {
            consider([mine[i]])
            for j in mine.indices.dropFirst(i + 1) {
                consider([mine[i], mine[j]])
                for k in mine.indices.dropFirst(j + 1) { consider([mine[i], mine[j], mine[k]]) }
            }
        }
        sets.sort { first, second in
            if first.sum != second.sum { return first.sum < second.sum }
            return first.ids.lexicographicallyPrecedes(second.ids)
        }
        // A pick on the clock reprices the package, so confirm each candidate with the club's own decision.
        for choice in sets.prefix(6) {
            var counter = base
            counter.offered.picks += choice.ids
            if (try? assess(counter, ignoringLimits: true))?.acceptable == true {
                return named(counter, kind: .add, note: "\(seller) would do it if you add this.")
            }
        }
        // Picks alone cannot close it. The club names the player of the GM's it would take, with up to two picks:
        // the package it values least that still gets the deal done.
        var packages: [(player: Int, picks: [Int], sum: Double)] = []
        for player in clubs[trade.buyer].players where !base.offered.players.contains(player.id) {
            guard let worth = tradeValue(ofPlayer: player.id, from: trade.buyer, for: trade.seller), worth > 0 else { continue }
            let rest = needed - Double(worth)
            var best: (picks: [Int], sum: Double)? = rest <= 0 ? (picks: [], sum: 0) : nil
            if best == nil {
                for i in mine.indices {
                    if mine[i].value >= rest, mine[i].value < (best?.sum ?? .infinity) { best = (picks: [mine[i].right.id], sum: mine[i].value) }
                    for j in mine.indices.dropFirst(i + 1) {
                        let pair = mine[i].value + mine[j].value
                        if pair >= rest, pair < (best?.sum ?? .infinity) { best = (picks: [mine[i].right.id, mine[j].right.id], sum: pair) }
                    }
                }
            }
            if let best { packages.append((player: player.id, picks: best.picks, sum: Double(worth) + best.sum)) }
        }
        packages.sort { first, second in
            if first.sum != second.sum { return first.sum < second.sum }
            return first.player < second.player
        }
        for choice in packages.prefix(8) {
            var counter = base
            counter.offered.players.append(choice.player)
            counter.offered.picks += choice.picks
            if (try? assess(counter, ignoringLimits: true))?.acceptable == true {
                return named(counter, kind: .add, note: "Your picks cannot close the gap. \(seller) would do it for this player.")
            }
        }
        return TradeCounter(kind: .refused, proposal: nil,
                            note: "Nothing on your roster closes the gap. \(review.reason)")
    }

    /// A club's tradable picks with their expected values, in a stable order.
    private func pricedPicks(of club: Int, excluding: [Int] = [], richestFirst: Bool) -> [PricedPick] {
        var priced: [PricedPick] = []
        for right in availablePicks(club) where !excluding.contains(right.id) {
            priced.append((right: right, value: expectedPickValue(right)))
        }
        priced.sort { first, second in
            if first.value != second.value { return richestFirst ? first.value > second.value : first.value < second.value }
            return first.right.id < second.right.id
        }
        return priced
    }

    /// A package the club agreed to on price. A roster or cap limit that still stands in the way is said with it.
    private func named(_ deal: TradeProposal, kind: TradeCounter.Kind, note: String) -> TradeCounter {
        guard let review = try? assess(deal) else {
            return TradeCounter(kind: .refused, proposal: nil, note: TradeError.ownership.rawValue)
        }
        if review.feasible { return TradeCounter(kind: kind, proposal: deal, note: note) }
        return TradeCounter(kind: .blocked, proposal: deal, note: "\(note) First: \(review.reason)")
    }

    /// Cap room and roster count for both clubs before and after a proposal, the GM's club first.
    func tradeBooks(_ trade: TradeProposal) -> [TradeClubBooks] {
        guard let market, clubs.indices.contains(trade.buyer), clubs.indices.contains(trade.seller) else { return [] }
        let season = [.season, .review].contains(market.phase) ? year : year + 1
        let sides = [(trade.buyer, trade.offered, trade.wanted, trade.seller), (trade.seller, trade.wanted, trade.offered, trade.buyer)]
        let books = sides.map { club, sent, received, other -> TradeClubBooks in
            var projected = clubs[club]
            let waived = club == trade.seller ? tradeRoomReleases(trade) ?? [] : []
            projected.players.removeAll { player in sent.players.contains(player.id) || waived.contains { $0.id == player.id } }
            projected.players.append(contentsOf: clubs[other].players.filter { received.players.contains($0.id) })
            return TradeClubBooks(club: club, season: season,
                                  roomBefore: market.capRoom(for: clubs[club]), roomAfter: market.capRoom(for: projected),
                                  nextRoomBefore: market.capRoom(for: clubs[club], year: 1),
                                  nextRoomAfter: market.capRoom(for: projected, year: 1),
                                  rosterBefore: clubs[club].players.count, rosterAfter: projected.players.count,
                                  rosterLimit: tradeRosterLimit, waived: waived)
        }
        return trade.seller == userClub ? [books[1], books[0]] : books
    }

    /// Every other club as a trade partner: record, cap room, picks, and the starting job the GM's staff reads
    /// as its weakest.
    func tradePartnerLines() -> [TradePartnerLine] {
        guard let user = userClub, let market else { return [] }
        return clubs.filter { $0.id != user }.map { club in
            let played = schedule.filter { $0.week <= regularSeasonWeeks && $0.played && $0.includes(club.id) }
            let wins = played.filter { $0.winner == club.id }.count
            let ties = played.filter { $0.winner == nil }.count
            let losses = played.count - wins - ties
            var weakest: (Position, Int)?
            for position in Position.allCases where position != .k && position != .p {
                let starters = club.depth(at: position).filter { $0.weeksOut == 0 }.prefix(position.startingJobs(in: club.plan))
                guard let low = starters.map({ staffGrade(of: $0, for: user) }).min() else { continue }
                if low < (weakest?.1 ?? .max) { weakest = (position, low) }
            }
            return TradePartnerLine(club: club.id, record: ties == 0 ? "\(wins)–\(losses)" : "\(wins)–\(losses)–\(ties)",
                                    capRoom: market.capRoom(for: club), picks: availablePicks(club.id).count,
                                    weakest: weakest?.0, weakestRead: weakest?.1)
        }
    }
}
