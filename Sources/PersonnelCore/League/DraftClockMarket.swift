import Foundation

public struct DraftClockBid: Codable, Equatable {
    public let slot, buyer, seller: Int
    public let offered: [Int]
    let currentRight, target: Int
    public var key: String { "\(currentRight)/\(buyer)" }
}

/// Scouting reads and chart prices are reusable between consecutive picks. Roster opportunity changes when a club selects.
struct DraftClockMarket {
    struct PlayerValue {
        let id: Int
        let score: Double
        let uncertainty: Int
    }

    let prices: [Int: Double]
    var rooms: [Int: [PlayerValue]] = [:]

    init(game: Career) {
        prices = Dictionary(uniqueKeysWithValues: (game.pickRights ?? []).map { ($0.id, game.expectedPickValue($0)) })
    }

    private mutating func room(_ club: GameClub, game: Career, draft: DraftOffice) -> [PlayerValue] {
        if let cached = rooms[club.id] { return cached }
        let scout = game.staffMember(.scouting, club: club.id)
        let quality = scout?.evaluation ?? 65
        let depth = Dictionary(grouping: club.includingInjuredReserve(game.market?.reserves).players, by: \.position)
        let qbs = game.draftQuarterbackRoom(on: depth[.qb] ?? [], for: club, selected: draft.selected, scout: scout)
        let veteran = game.affordableDraftAlternatives(for: club, quality: quality)
        let roles = Dictionary(uniqueKeysWithValues: Position.allCases.map { ($0, PlayerRole.preferred(at: $0, in: club.plan)) })
        let floors = Dictionary(uniqueKeysWithValues: Position.allCases.map { position -> (Position, Int) in
            if position == .qb { return (position, qbs.first ?? 43) }
            let grades = (depth[position] ?? []).map { player in
                let years = (game.market?.contracts[player.id]?.years ?? 0) + (game.market?.extensions[player.id]?.years ?? 0)
                let grade = Evaluation.grade(player, observer: club.id, scoutQuality: quality)
                return DraftCapital.incumbent(grade: grade, age: player.age, control: years, at: position)
            }.sorted(by: >)
            let seats = position.startingJobs(in: club.plan)
            return (position, grades.count < seats ? 43 : grades[seats - 1])
        })
        var ranked: [PlayerValue] = []
        for prospect in draft.board where prospect.teamID == nil {
            let position = prospect.athlete.position
            let report = prospect.rivalDraftEstimate(for: roles[position]!, club: club.id, scout: scout)
            let job = DraftCapital.competition(grade: report.midpoint, at: position, seats: position.startingJobs(in: club.plan),
                                               incumbent: floors[position]!, veteran: veteran[position])
            let reserve = position == .qb ? DraftCapital.quarterbackReserveCompetition(report, rankedRoom: qbs) : 0
            let score = DraftCapital.talent(report.midpoint, at: position) + job - reserve
            ranked.append(PlayerValue(id: prospect.id, score: score, uncertainty: report.uncertainty))
        }
        ranked.sort { $0.score == $1.score ? $0.id < $1.id : $0.score > $1.score }
        rooms[club.id] = ranked
        return ranked
    }

    private func lossIfWaiting(_ target: PlayerValue, board: [PlayerValue], rank: [Int: Int], distance: Int,
                               taking: Int? = nil) -> Double {
        guard let publicRank = rank[target.id] else { return 0 }
        let risk = target.id == taking ? 1 : max(0, Double(distance + 1 - publicRank) / Double(distance + 1))
        guard risk > 0, let alternative = board.first(where: {
            $0.id != target.id && $0.id != taking && (rank[$0.id] ?? -1) > distance
        }) else { return 0 }
        return risk * max(0, target.score - alternative.score) / Double(2 * target.uncertainty)
    }

    mutating func offer(for game: Career, draft: DraftOffice) -> DraftClockBid? {
        guard let current = draft.onClock, let spotPrice = prices[current.id],
              draft.lastTradedSlot != draft.cursor + 1 else { return nil }
        let available = draft.board.filter { $0.teamID == nil }.sorted {
            ($0.publicRank ?? $0.id, $0.id) < ($1.publicRank ?? $1.id, $1.id)
        }
        let rank = Dictionary(uniqueKeysWithValues: available.enumerated().map { ($0.element.id, $0.offset + 1) })
        let sellerBoard = room(game.clubs[current.owner], game: game, draft: draft)
        guard let sellerTarget = sellerBoard.first(where: { rank[$0.id] != nil }) else { return nil }
        var visited = Set([current.owner])
        var best: (bid: DraftClockBid, gain: Double)?
        for index in draft.order.indices.dropFirst(draft.cursor + 1) {
            let back = draft.order[index]
            guard back.owner != game.userClub, visited.insert(back.owner).inserted, let backPrice = prices[back.id] else { continue }
            let buyerBoard = room(game.clubs[back.owner], game: game, draft: draft)
            let distance = index - draft.cursor
            guard let target = buyerBoard.first(where: { rank[$0.id] != nil }) else { continue }
            let buyerLimit = spotPrice * lossIfWaiting(target, board: buyerBoard, rank: rank, distance: distance)
            let slotGap = spotPrice - backPrice
            guard buyerLimit >= slotGap else { continue }
            let sellerLoss = spotPrice * lossIfWaiting(sellerTarget, board: sellerBoard, rank: rank, distance: distance, taking: target.id)
            let sellerMinimum = current.owner == game.userClub ? slotGap : max(slotGap, sellerLoss)
            let extras = game.availablePicks(back.owner).filter {
                $0.id != back.id && $0.year <= draft.year + 1 && (prices[$0.id] ?? 0) >= sellerMinimum && (prices[$0.id] ?? .infinity) <= buyerLimit
            }.sorted { (prices[$0.id] ?? 0, $0.id) < (prices[$1.id] ?? 0, $1.id) }
            for extra in extras {
                let bid = DraftClockBid(slot: draft.cursor + 1, buyer: back.owner, seller: current.owner,
                                        offered: [back.id, extra.id], currentRight: current.id, target: target.id)
                guard let review = try? game.assess(game.proposal(for: bid)), review.feasible && review.acceptable else { continue }
                let gain = (prices[extra.id] ?? 0) - sellerMinimum
                if gain > (best?.gain ?? -.infinity) { best = (bid, gain) }
                break
            }
        }
        return best?.bid
    }
}

extension Career {
    mutating func restoreDraftClock() {
        guard market?.phase == .draft, let board = draft, let userClub, board.onClock?.owner == userClub,
              board.clockCheckedSlot == nil else { return }
        var desk = DraftClockMarket(game: self)
        let bid = desk.offer(for: self, draft: board)
        draft?.clockOffer = bid
        draft?.clockCheckedSlot = board.cursor + 1
    }

    func proposal(for bid: DraftClockBid) -> TradeProposal {
        TradeProposal(id: UInt64(bid.currentRight) &* 97 &+ UInt64(bid.buyer), buyer: bid.buyer, seller: bid.seller,
                      offered: TradeAssets(picks: bid.offered), wanted: TradeAssets(picks: [bid.currentRight]), year: year, week: week)
    }

    public var currentClockBid: DraftClockBid? {
        guard let board = draft, let bid = board.clockOffer, market?.phase == .draft,
              board.cursor + 1 == bid.slot, board.onClock?.owner == userClub, board.onClock?.id == bid.currentRight,
              board.board.contains(where: { $0.id == bid.target && $0.teamID == nil }),
              Set(bid.offered).isSubset(of: Set(availablePicks(bid.buyer).map(\.id))) else { return nil }
        return bid
    }

    public func draftBidReturn(_ bid: DraftClockBid) -> String {
        let rights = bid.offered.compactMap { id in pickRights?.first { $0.id == id } }
        return rights.map(tradeOfferPickLabel).joined(separator: " + ")
    }

    public func draftBidWait(_ bid: DraftClockBid) -> String? {
        draftWaitAfterTrade(proposal(for: bid), for: bid.seller)
    }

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
        try next.advanceDraft()
        self = next
    }

    mutating func settleDraftClockBid(_ bid: DraftClockBid) throws {
        guard market?.phase == .draft, let board = draft, board.cursor + 1 == bid.slot,
              board.onClock?.id == bid.currentRight, board.onClock?.owner == bid.seller,
              let index = board.board.firstIndex(where: { $0.id == bid.target && $0.teamID == nil }) else { throw TradeError.refused }
        let target = board.board[index]
        var proposal = proposal(for: bid)
        let assessment = try assess(proposal)
        guard assessment.feasible && assessment.acceptable else { throw TradeError.refused }
        proposal.reason = "Moved up to select \(target.athlete.name) at #\(bid.slot)."
        let terms = draftBidReturn(bid)
        draft?.board[index].draftTradeNote = "\(clubs[bid.buyer].name) gave \(terms) to \(clubs[bid.seller].name) for #\(bid.slot)."
        transferAssets(proposal)
        try recordPick(target.id)
        if draft?.clockTransactions == nil { draft?.clockTransactions = [] }
        draft?.clockTransactions?.append(bid)
    }
}
