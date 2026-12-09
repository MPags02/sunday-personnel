import Foundation

/// An offer for the pick on the clock, funded by later current or next-year rights.
public struct DraftClockBid: Codable, Equatable {
    public let slot, buyer, seller: Int
    public let offered: [Int]
    let currentRight, target: Int
    var sellerInitiated: Bool? = nil
    public var key: String { "\(currentRight)/\(buyer)" }
}

/// Draft-day calls for the pick on the clock. Every club reads the board with its own staff: the college scouting read
/// for prospects and its staff read of its own roster. Picks are priced on the live chart (#103).
///
/// A buyer calls when the player it wants most is likely gone by its next turn and the player it expects there instead
/// is worth clearly less than the chart charges to move up: its own board falls off faster than the league's.
/// A rival seller agrees only when the extra right is worth more than what it expects to lose by waiting.
/// Both sides must clear the same margin the trade desk keeps for uncertainty.
struct DraftClockMarket {
    /// The share of the on-clock price that each side must gain beyond an even chart exchange.
    static let margin = 0.05

    let prices: [Int: Double]
    let unit: Double
    var rooms: [Int: [Int: Double]] = [:]
    private(set) var veteransByClub: [Int: [Position: Int]]

    init(game: Career, veteransByClub: [Int: [Position: Int]] = [:]) {
        self.veteransByClub = veteransByClub
        prices = Dictionary((game.pickRights ?? []).map { ($0.id, game.livePickPrice($0)) }, uniquingKeysWith: { first, _ in first })
        let capScale = Double(game.market?.cap ?? LeagueMarket.standardCap) / Double(LeagueMarket.standardCap)
        unit = 29_000 * capScale
    }

    /// The veteran pool and contract terms stay fixed on the clock. Revisit the club's fits after it adds a rookie.
    mutating func veteranAlternatives(for club: GameClub, game: Career, incumbents: [Position: Int]) -> [Position: Int] {
        if let cached = veteransByClub[club.id] { return cached }
        let alternatives = game.affordableDraftAlternatives(for: club, incumbents: incumbents)
        veteransByClub[club.id] = alternatives
        return alternatives
    }

    mutating func rosterChanged(for owner: Int) {
        rooms[owner] = nil
        veteransByClub[owner] = nil
    }

    /// The club's score for each available prospect. It changes only when the club itself selects.
    mutating func room(_ owner: Int, game: Career, draft: DraftOffice) -> [Int: Double] {
        if let cached = rooms[owner] { return cached }
        let club = game.clubs[owner]
        let scout = game.staffMember(.scouting, club: owner)
        let depth = Dictionary(grouping: club.includingInjuredReserve(game.market?.reserves) { game.staffGrade(of: $0, for: owner) }.players,
                               by: \.position)
        let quarterbacks = game.draftQuarterbackRoom(on: depth[.qb] ?? [], for: club, selected: draft.selected, scout: scout)
        let floor = game.draftJobFloors(for: club, depth: depth, quarterbacks: quarterbacks)
        let seated = game.draftRooms(depth, for: owner)
        let taken = draft.classCount(for: owner)
        var scores: [Int: Double] = [:]
        let veteran = veteranAlternatives(for: club, game: game, incumbents: floor)
        for prospect in draft.board where prospect.teamID == nil {
            let position = prospect.athlete.position
            let seats = position.startingJobs(in: club.plan)
            let report = prospect.rivalDraftEstimate(for: PlayerRole.preferred(at: position, in: club.plan), club: owner, scout: scout)
            let job = DraftCapital.competition(grade: report.midpoint, at: position, seats: seats,
                                               incumbent: floor[position] ?? 43, veteran: veteran[position])
            let reserve = position == .qb ? DraftCapital.quarterbackReserveCompetition(report, rankedRoom: quarterbacks) : 0
            let crowding = DraftCapital.crowding(grade: report.midpoint, room: seated[position] ?? [], at: position, seats: seats)
                + DraftCapital.classCrowding(taken: taken[position] ?? 0, at: position)
            scores[prospect.id] = DraftCapital.talent(report.midpoint, at: position) + job - reserve - crowding
        }
        rooms[owner] = scores
        return scores
    }

    mutating func offer(for game: Career, draft: DraftOffice) -> DraftClockBid? {
        guard let current = draft.onClock, let spot = prices[current.id], draft.lastTradedSlot != draft.cursor + 1 else { return nil }
        // Clubs expect the public board's order to decide who is gone by their next turn.
        let available = draft.board.filter { $0.teamID == nil }.sorted {
            ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
        }.map(\.id)
        guard available.count > 1 else { return nil }
        let user = game.userClub
        let rivals = game.clubs.indices.filter { $0 != user }

        // The league's expected best player after k more selections, averaged over the rival boards.
        var curve = [Double](repeating: 0, count: available.count)
        for club in rivals {
            let scores = room(club, game: game, draft: draft)
            var best = -Double.infinity
            for k in available.indices.reversed() {
                best = max(best, scores[available[k]] ?? -.infinity)
                curve[k] += best / Double(rivals.count)
            }
        }
        // A player is worth the chart price of the slot where the league expects to find a player that good.
        // No player is worth more than the pick on the clock, which could take any of them.
        func value(_ score: Double) -> Double {
            let k: Double
            if score >= curve[0] {
                k = 0
            } else if let after = curve.firstIndex(where: { $0 <= score }) {
                let before = after - 1
                k = Double(before) + (curve[before] - score) / max(1e-9, curve[before] - curve[after])
            } else {
                k = Double(curve.count - 1)
            }
            return unit * Career.livePickRelative(slot: max(1, Double(draft.cursor + 1) + k))
        }
        func top(_ scores: [Int: Double], among ids: [Int]) -> (id: Int, score: Double)? {
            var best: (id: Int, score: Double)?
            for id in ids {
                guard let score = scores[id] else { continue }
                if best == nil || score > best!.score || (score == best!.score && id < best!.id) { best = (id, score) }
            }
            return best
        }
        // The chance a player is gone after `picks` selections, from his place on the public board.
        func risk(_ id: Int, among ids: [Int], picks: Int) -> Double {
            guard picks > 0, let place = ids.firstIndex(of: id) else { return 0 }
            return max(0, Double(picks - place) / Double(picks + 1))
        }

        let sellerScores = current.owner == user ? nil : room(current.owner, game: game, draft: draft)
        let sellerTarget = sellerScores.flatMap { top($0, among: available) }
        var nextTurn: [(club: Int, index: Int)] = []
        var seen = Set([current.owner])
        for index in draft.order.indices.dropFirst(draft.cursor + 1) where seen.insert(draft.order[index].owner).inserted {
            nextTurn.append((draft.order[index].owner, index))
        }
        let margin = Self.margin * spot
        var best: (bid: DraftClockBid, gain: Double)?
        for (buyer, index) in nextTurn where buyer != user {
            let back = draft.order[index]
            guard let backPrice = prices[back.id] else { continue }
            let picks = index - draft.cursor
            let scores = room(buyer, game: game, draft: draft)
            guard let target = top(scores, among: available),
                  let fallback = top(scores, among: available.dropFirst(picks).filter { $0 != target.id }) else { continue }
            // The buyer never pays more than its expected loss from waiting for its next turn.
            let buyerGain = risk(target.id, among: available, picks: picks) * (value(target.score) - value(fallback.score))
            let chartGap = spot - backPrice
            guard buyerGain >= chartGap else { continue }
            let callingLimit = buyerGain - margin
            var floor = chartGap
            var sellerCanCall = false
            if let sellerScores, let sellerTarget {
                // After the trade the buyer takes its player at once, and the seller waits through the remaining picks.
                let remaining = available.filter { $0 != target.id }
                let cost: Double
                if sellerTarget.id == target.id {
                    cost = value(sellerTarget.score) - (top(sellerScores, among: Array(remaining.dropFirst(picks - 1))).map { value($0.score) } ?? 0)
                } else {
                    let instead = top(sellerScores, among: remaining.dropFirst(picks - 1).filter { $0 != sellerTarget.id }).map { value($0.score) } ?? 0
                    cost = risk(sellerTarget.id, among: remaining, picks: picks - 1) * (value(sellerTarget.score) - instead)
                }
                floor = max(chartGap, cost + margin)
                // A club with comparable prospects later can call a buyer that prefers moving up
                // but would not have paid the additional margin required to start a negotiation.
                sellerCanCall = current.round >= 4 && cost <= margin / 2
            }
            let limit = sellerCanCall ? buyerGain - margin / 2 : callingLimit
            guard limit >= floor else { continue }
            let rights = game.availablePicks(buyer).filter { $0.id != back.id && $0.year <= draft.year + 1 }
            for extra in extraPicks(from: rights, price: floor...limit, canCombine: current.round >= 4) {
                let bid = DraftClockBid(slot: draft.cursor + 1, buyer: buyer, seller: current.owner,
                                        offered: [back.id] + extra.ids, currentRight: current.id, target: target.id,
                                        sellerInitiated: extra.cost > callingLimit ? true : nil)
                // Each rival side must still fit its rookie pool and the 53-man floor under the cap after the trade.
                guard game.draftTradeFits(bid, draft: draft, user: user) else { continue }
                guard let review = try? game.assess(game.proposal(for: bid)), review.feasible && review.acceptable else { continue }
                let gain = extra.cost - floor
                if gain > (best?.gain ?? -.infinity) { best = (bid, gain) }
                break
            }
        }
        return best?.bid
    }

    private func extraPicks(from rights: [PickRight], price: ClosedRange<Double>, canCombine: Bool) -> [(ids: [Int], cost: Double)] {
        let quotes = rights.compactMap { right -> (right: PickRight, cost: Double)? in
            guard let cost = prices[right.id], cost <= price.upperBound else { return nil }
            return (right, cost)
        }.sorted { ($0.cost, $0.right.id) < ($1.cost, $1.right.id) }
        var packages = quotes.filter { price.contains($0.cost) }.map { (ids: [$0.right.id], cost: $0.cost) }
        if canCombine {
            let late = quotes.filter { $0.right.round >= 4 }
            for first in late.indices {
                for second in late.indices.dropFirst(first + 1) {
                    let cost = late[first].cost + late[second].cost
                    if cost > price.upperBound { break }
                    if price.contains(cost) { packages.append(([late[first].right.id, late[second].right.id], cost)) }
                }
            }
        }
        return packages.sorted {
            if $0.ids.count != $1.ids.count { return $0.ids.count < $1.ids.count }
            return $0.cost == $1.cost ? $0.ids.lexicographicallyPrecedes($1.ids) : $0.cost < $1.cost
        }
    }
}

/// Reuses the veteran alternatives between saved steps of one visible draft.
final class DraftPickSession: @unchecked Sendable {
    private let lock = NSLock()
    private var previous: (career: Career, veterans: [Int: [Position: Int]])?

    func advance(_ career: inout Career) throws {
        try lock.withLock {
            // A failed save, a different career or another edit starts the next step with fresh quotes.
            var veterans: [Int: [Position: Int]] = [:]
            if let previous, previous.career.id == career.id,
               previous.career.draft?.cursor == career.draft?.cursor, previous.career == career {
                veterans = previous.veterans
            }
            previous = nil
            try career.advanceDraftOnePick(reusing: &veterans)
            if career.market?.phase == .draft {
                previous = (career, veterans)
            }
        }
    }
}

extension Career {
    /// A draft-day call changes both clubs' rookie classes. A rival takes it only if, afterward, camp can still field a
    /// legal 53-man roster under the cap: its committed pay, the rookies it will sign and the 53-man floor, less what camp
    /// cuts could save, fit under the cap, or, already short, the trade does not leave it shorter (#265). The GM's own
    /// club makes its own choice.
    func draftTradeFits(_ bid: DraftClockBid, draft board: DraftOffice, user: Int?) -> Bool {
        guard let ledger = market else { return true }
        let index = Dictionary(board.order.indices.dropFirst(board.cursor).map { (board.order[$0].id, $0) }, uniquingKeysWith: { a, _ in a })
        let current = board.cursor
        let given = Set(bid.offered.compactMap { index[$0] })
        for club in [bid.buyer, bid.seller] where club != user {
            let before = remainingDraftSelections(of: club)
            let after = club == bid.buyer ? before.filter { !given.contains($0) } + [current]
                                          : before.filter { $0 != current } + Array(given)
            let savings = campCutSavings(ledger, club: clubs[club])
            let roomAfter = draftPoolRoom(ledger, club: clubs[club], holding: after) + savings
            if roomAfter < min(0, draftPoolRoom(ledger, club: clubs[club], holding: before) + savings) { return false }
        }
        return true
    }

    func proposal(for bid: DraftClockBid) -> TradeProposal {
        TradeProposal(id: UInt64(bid.currentRight) &* 97 &+ UInt64(bid.buyer), buyer: bid.buyer, seller: bid.seller,
                      offered: TradeAssets(picks: bid.offered), wanted: TradeAssets(picks: [bid.currentRight]), year: year, week: week)
    }

    /// The standing offer for the GM's pick on the clock, while its terms can still be met.
    public var currentClockBid: DraftClockBid? {
        guard let board = draft, let bid = board.clockOffer, market?.phase == .draft, let userClub,
              board.cursor + 1 == bid.slot, board.onClock?.owner == userClub, bid.seller == userClub, board.onClock?.id == bid.currentRight,
              board.board.contains(where: { $0.id == bid.target && $0.teamID == nil }),
              Set(bid.offered).isSubset(of: Set(availablePicks(bid.buyer).map(\.id))) else { return nil }
        return bid
    }

    /// The rights the calling club would send. A pick in this draft is named by its slot alone; later picks keep
    /// the trade desk's label with the year.
    public func draftBidReturn(_ bid: DraftClockBid) -> String {
        draftBidRights(bid).joined(separator: " + ")
    }

    /// Each right the calling club would send, named as in `draftBidReturn`. A right's name keeps its words on one
    /// line (non-breaking spaces), so a wrapped line never splits "2028 round 4".
    public func draftBidRights(_ bid: DraftClockBid) -> [String] {
        let rights = bid.offered.compactMap { id in pickRights?.first { $0.id == id } }
        return rights.map { right in
            if right.year == draft?.year, let slot = knownDraftSlot(right)?.slot { return "#\(slot)" }
            return tradeOfferPickLabel(right).replacingOccurrences(of: " ", with: "\u{00A0}")
        }
    }

    /// One line under the offer's title, which already names the calling club.
    public func draftBidSummary(_ bid: DraftClockBid) -> String {
        "\(draftBidReturn(bid)) for\u{00A0}pick\u{00A0}#\(bid.slot)"
    }

    /// The GM's most recent draft-day trade in this draft, for the pick header on his board.
    public func latestDraftTradeNote(for club: Int) -> String? {
        guard let board = draft,
              let bid = board.clockTransactions?.last(where: { $0.buyer == club || $0.seller == club }) else { return nil }
        return board.board.first { $0.id == bid.target }?.draftTradeNote
    }

    public func draftBidWait(_ bid: DraftClockBid) -> String? {
        draftWaitAfterTrade(proposal(for: bid), for: bid.seller)
    }

    /// A trade built by hand with exactly the offered rights takes the standing offer.
    func matchingClockBid(for trade: TradeProposal) -> DraftClockBid? {
        guard let bid = currentClockBid, trade.buyer == bid.seller, trade.seller == bid.buyer,
              trade.year == year, trade.week == week, trade.offered.players.isEmpty, trade.wanted.players.isEmpty,
              trade.offered.picks == [bid.currentRight], trade.wanted.picks.count == bid.offered.count,
              Set(trade.wanted.picks) == Set(bid.offered) else { return nil }
        return bid
    }

    public mutating func declineDraftClockBid(_ key: String) throws {
        guard currentClockBid?.key == key else { throw TradeError.refused }
        draft?.clockOffer = nil
    }

    public mutating func acceptDraftClockBid(_ key: String) throws {
        guard let bid = currentClockBid, bid.key == key else { throw TradeError.refused }
        var next = self
        next.draft?.lastTradedSlot = bid.slot
        try next.settleDraftClockBid(bid)
        try next.continueDraft()
        self = next
    }

    /// The buyer takes the player it called about at once. The clock then moves on.
    mutating func settleDraftClockBid(_ bid: DraftClockBid) throws {
        guard market?.phase == .draft, let board = draft, board.cursor + 1 == bid.slot,
              board.onClock?.id == bid.currentRight, board.onClock?.owner == bid.seller,
              let index = board.board.firstIndex(where: { $0.id == bid.target && $0.teamID == nil }) else { throw TradeError.refused }
        var trade = proposal(for: bid)
        let review = try assess(trade)
        guard review.feasible && review.acceptable else { throw TradeError.refused }
        let terms = draftBidReturn(bid)
        let player = board.board[index]
        // The GM reads the news with his own staff's scouted overall beside the name.
        let name = userClub.map { player.athlete.name + " · " + marketLine(for: player, observer: $0).overall } ?? player.athlete.name
        trade.reason = bid.sellerInitiated == true ? "Traded down to add draft capital. \(name) went at #\(bid.slot)." :
            "Moved up to select \(name) at #\(bid.slot)."
        // The note is read on the GM's screens, so a trade his club made is told from his side.
        let note: String
        if bid.seller == userClub { note = "You traded #\(bid.slot) to \(clubs[bid.buyer].name) for \(terms)." }
        else if bid.buyer == userClub { note = "You traded \(terms) to \(clubs[bid.seller].name) for #\(bid.slot)." }
        else { note = "\(clubs[bid.buyer].name) gave \(terms) to \(clubs[bid.seller].name) for #\(bid.slot)." }
        draft?.board[index].draftTradeNote = note
        transferAssets(trade)
        try recordPick(bid.target)
        let settled = (draft?.clockTransactions ?? []) + [bid]
        draft?.clockTransactions = settled
    }
}
