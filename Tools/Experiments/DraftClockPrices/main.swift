import Foundation
@testable import PersonnelCore

guard CommandLine.arguments.count == 4 else {
    print("Usage: DraftClockPrices SAVES CAREER_UUID ARM")
    exit(2)
}
let arm = CommandLine.arguments[3]
let variant = arm.hasPrefix("chart-") ? String(arm.dropFirst(6)) : arm

func leaguePrice(_ pick: PickRight, game: Career) -> Double {
    let baseline = game.expectedPickValue(pick)
    guard arm.hasPrefix("chart-"), let draft = game.draft else { return baseline }
    func value(_ slot: Double) -> Double {
        return 29_000 * pow((16 + slot) / 32, -0.41) * exp(-0.02 * (slot - 16))
    }
    if let index = draft.order.firstIndex(where: { $0.id == pick.id }) {
        return value(Double(index + 1))
    }
    // Apply the inherited standings and time adjustments to the trial round price.
    let oldMidpoint = 29_000 / pow(Double(pick.round), 1.25)
    return value(Double((pick.round-1)*32 + 16)) * baseline / oldMidpoint
}

struct TrialDesk {
    struct PlayerValue {
        let id: Int
        let score: Double
        let uncertainty: Int
    }

    let prices: [Int: Double]
    var rooms: [Int: [PlayerValue]] = [:]

    init(game: Career) {
        prices = Dictionary(uniqueKeysWithValues: (game.pickRights ?? []).map { ($0.id, leaguePrice($0, game: game)) })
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
                               remaining: Int, taking: Int? = nil) -> Double {
        guard let publicRank = rank[target.id] else { return 0 }
        let risk = target.id == taking ? 1 : max(0, Double(distance + 1 - publicRank) / Double(distance + 1))

        if variant == "replacement" || variant == "paired" {
            guard let alternative = board.first(where: {
                $0.id != target.id && $0.id != taking && (rank[$0.id] ?? -1) > distance
            }) else { return 0 }
            return risk * max(0, target.score - alternative.score)
        }
        guard risk > 0, let alternative = board.first(where: {
            $0.id != target.id && $0.id != taking && (rank[$0.id] ?? -1) > distance
        }) else { return 0 }
        
        let withNoPick = board.first(where: {
            $0.id != target.id && $0.id != taking && (rank[$0.id] ?? -1) > remaining
        })
        let spread = withNoPick.map { max(0, target.score - $0.score) } ?? 0
        let range = Double(target.uncertainty)
        let scale: Double
        switch variant {
        case "udfa": scale = hypot(spread, range)
        case "udfaHalf": scale = hypot(spread, range / 2)
        case "udfaSE": scale = hypot(spread, range / 1.5)
        case "udfaPairedSE": scale = hypot(spread, hypot(range, Double(alternative.uncertainty))/1.5)
        default: scale = 2 * range
        }
        return risk * max(0, target.score - alternative.score) / scale
    }


    private func cost(_ right: PickRight, for board: [PlayerValue], rank: [Int:Int], draft: DraftOffice,
                      taking: Int) -> Double {
        let remaining = draft.order.count - draft.cursor
        let expected: Int
        if let actual = draft.order.firstIndex(where: { $0.id == right.id }) {
            expected = actual - draft.cursor
        } else {
            expected = max(1, (right.round - 1) * 32 + 16)
        }
        let today = board.first { $0.id != taking && (rank[$0.id] ?? -1) > min(remaining - 1, expected) }
        let undrafted = board.first { $0.id != taking && (rank[$0.id] ?? -1) > remaining }
        guard let today, let undrafted else { return 0 }
        if variant == "paired" {
            // A club can prefer that move yet keep its option to select a second player.
            let expectedGain = max(0, today.score - undrafted.score)
            let option = Double(today.uncertainty + undrafted.uncertainty) / 4
            return hypot(expectedGain, option)
        }
        return max(0, today.score - undrafted.score)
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
            let loss = lossIfWaiting(target, board: buyerBoard, rank: rank, distance: distance, remaining: draft.order.count - draft.cursor)
            let clubValuations = variant == "replacement" || variant == "paired"
            let buyerLimit = clubValuations ? loss : spotPrice * loss
            let slotGap = spotPrice - backPrice
            guard buyerLimit > 0, clubValuations || buyerLimit >= slotGap else { continue }
            let sellerLoss = (clubValuations ? 1 : spotPrice) * lossIfWaiting(sellerTarget, board: sellerBoard, rank: rank, distance: distance, remaining: draft.order.count - draft.cursor, taking: target.id)
            
            let sellerMinimum = clubValuations ? (current.owner == game.userClub ? 0 : sellerLoss) : (current.owner == game.userClub ? slotGap : max(slotGap, sellerLoss))
            let extras = game.availablePicks(back.owner).filter {
                $0.id != back.id && $0.year <= draft.year + 1 
                 && (clubValuations ? ((prices[$0.id] ?? 0) >= slotGap &&
                         cost($0, for: buyerBoard, rank: rank, draft: draft, taking: target.id) < buyerLimit &&
                         cost($0, for: sellerBoard, rank: rank, draft: draft, taking: target.id) > sellerMinimum)
                         : ((prices[$0.id] ?? 0) >= sellerMinimum && (prices[$0.id] ?? .infinity) <= buyerLimit))
            }.sorted { (prices[$0.id] ?? 0, $0.id) < (prices[$1.id] ?? 0, $1.id) }
            for extra in extras {
                let bid = DraftClockBid(slot: draft.cursor + 1, buyer: back.owner, seller: current.owner,
                                        offered: [back.id, extra.id], currentRight: current.id, target: target.id)
                guard let review = try? game.assess(game.proposal(for: bid)), review.feasible && review.acceptable else { continue }
                
                let gain = (clubValuations ? cost(extra, for: sellerBoard, rank: rank, draft: draft, taking: target.id) : prices[extra.id] ?? 0) - sellerMinimum
                if gain > (best?.gain ?? -.infinity) { best = (bid, gain) }
                break
            }
        }
        return best?.bid
    }
}

extension Career {
    mutating func trialBeginDraft() throws {
        guard let ledger = market, ledger.phase == .freeAgency, var office = draft else { throw DealError.wrongPhase }
        if ledger.round <= 1 || !ledger.offers.isEmpty { try resolveMarketRound() }
        let sequence = upcomingDraftPriority
        let rights = pickRights ?? []
        office.usesSlotPricing = true
        office.order = (1...7).flatMap { round in sequence.map { original in
            rights.first { $0.year == office.year && $0.round == round && $0.original == original }
                ?? PickRight(year: office.year, round: round, original: original, owner: original)
        } }
        draft = office
        if let ledger = market {
            market?.unsignedSpringMarket = UnsignedSpringMarket(year: year + 1, round: ledger.round,
                                                                players: Set(ledger.freeAgents.map(\.id)))
        }
        market?.phase = .draft
        recoverMedicalTime(weeks: MedicalCalendar.toDraft, ending: "Spring \(year + 1) · before the draft")
        try trialAdvanceDraft()
    }

    mutating func trialChooseProspect(_ id: Int, rationale: String? = nil, openQuestion: String? = nil) throws {
        guard let club = userClub, let office = draft, office.cursor < office.order.count,
              office.order[office.cursor].owner == club else { throw DraftError.wrongPick }
        if let i = office.board.firstIndex(where: { $0.id == id && $0.teamID == nil }) {
            func note(_ input: String?) -> String? {
                let trimmed = (input ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : String(trimmed.prefix(280))
            }
            draft?.board[i].selectionRationale = note(rationale)
            draft?.board[i].openQuestion = note(openQuestion)
            let prospect = office.board[i]
            let role = prospect.evaluationRole(in: clubs[club].plan)
            let grade = prospect.scoutingEstimate(observer: club, role: role)
            draft?.board[i].selectionProjection = DraftRoleProjection(year: office.year, low: grade.low, high: grade.high, role: role.name)
            let read = prospect.scoutingBrief(for: role, observer: club)
            draft?.board[i].selectionProjection?.takeaway = read.takeaway
            draft?.board[i].selectionProjection?.takeawaySource = read.source
            if prospect.athlete.position == .qb {
                let room = passingEnvironment(for: club)
                if let read = room.projection(for: prospect) {
                    let notes = room.notes.prefix(2).joined(separator: " ")
                    let decisions = String(format: "%.1f second-read throws · %.1f late pressures", read.secondTargetRate, read.latePressureRate)
                    draft?.board[i].selectionProjection?.passingOutlook = "Draft-night passing outlook · \(read.readings[1]) net yards per passing play"
                        + "\nPer 100 dropbacks · \(read.readings[3]) sacks · \(decisions)"
                        + "\n\(room.callCount) practice calls · \(notes)"
                }
            }
        }
        try recordPick(id)
        draft?.lastTradedSlot = nil
        try trialAdvanceDraft()
    }

    mutating func trialAdvanceDraft() throws {
        guard market?.phase == .draft else { throw DealError.wrongPhase }
        var desk = TrialDesk(game: self)
        while let board = draft, board.cursor < board.order.count {
            let owner = board.order[board.cursor].owner
            if owner == userClub {
                if board.clockCheckedSlot != board.cursor + 1 {
                    let bid = desk.offer(for: self, draft: board)
                    draft?.clockOffer = bid
                    draft?.clockCheckedSlot = board.cursor + 1
                }
                return
            }
            if let bid = desk.offer(for: self, draft: board) {
                try settleDraftClockBid(bid)
                desk.rooms[bid.buyer] = nil
                continue
            }
            let club = clubs[owner]
            let evaluator = staffMember(.scouting, club: owner)
            let quality = evaluator?.evaluation ?? 65
            let depth = Dictionary(grouping: club.includingInjuredReserve(market?.reserves).players, by: \.position)
            let veteran = affordableDraftAlternatives(for: club, quality: quality)
            let nextSlot = board.order.indices.dropFirst(board.cursor + 1).first { board.order[$0].owner == owner }
            let later = board.board.filter { $0.teamID == nil && ($0.publicRank ?? 0) >= (nextSlot.map { $0 + 1 } ?? 225) }
            var laterGrades: [Position: [(id: Int, grade: Int)]] = [:]
            for peer in later {
                let grade = Evaluation.grade(peer.athlete, observer: owner, scoutQuality: quality)
                laterGrades[peer.athlete.position, default: []].append((id: peer.id, grade: grade))
            }
            for position in Position.allCases {
                laterGrades[position]?.sort { a, b in a.grade == b.grade ? a.id < b.id : a.grade > b.grade }
            }
            let schemeRoles = Dictionary(uniqueKeysWithValues: Position.allCases.map { ($0, PlayerRole.preferred(at: $0, in: club.plan)) })
            let fundedQuarterbacks = draftQuarterbackRoom(on: depth[.qb] ?? [], for: club, selected: board.selected, scout: evaluator)
            let floor = Dictionary(uniqueKeysWithValues: Position.allCases.map { position in
                if position == .qb { return (position, fundedQuarterbacks.first ?? 43) }
                let seats = position.startingJobs(in: club.plan)
                let grades = (depth[position] ?? []).map {
                    let control = (market?.contracts[$0.id]?.years ?? 0) + (market?.extensions[$0.id]?.years ?? 0)
                    let grade = Evaluation.grade($0, observer: owner, scoutQuality: quality)
                    return DraftCapital.incumbent(grade: grade, age: $0.age, control: control, at: position)
                }.sorted(by: >)
                return (position, grades.count < seats ? 43 : grades[seats - 1])
            })
            let pool = board.board.filter { $0.teamID == nil }
            var best: (id: Int, score: Double)?
            for p in pool {
                let pos = p.athlete.position
                let role = schemeRoles[pos]!
                let report = p.rivalDraftEstimate(for: role, club: owner, scout: evaluator)
                let estimated = report.midpoint
                let later = laterGrades[pos]?.first { $0.id != p.id }?.grade
                let roleValue = DraftCapital.competition(grade: estimated, at: pos, seats: pos.startingJobs(in: club.plan),
                                                        incumbent: floor[pos] ?? 43, veteran: veteran[pos], later: later)
                let reserveCompetition = pos == .qb ? DraftCapital.quarterbackReserveCompetition(report, rankedRoom: fundedQuarterbacks) : 0
                let score = DraftCapital.talent(estimated, at: pos) + roleValue - reserveCompetition
                    + DraftCapital.scarcity(grade: estimated, alternative: later) + random.unit() * 4
                if score > (best?.score ?? -.infinity) { best = (p.id, score) }
            }
            guard let best else { throw DraftError.unavailable }
            try recordPick(best.id)
            desk.rooms[owner] = nil
        }
        guard let board = draft else { throw DraftError.unavailable }
        market?.freeAgents.append(contentsOf: board.board.filter { $0.teamID == nil }.map(\.athlete))
        market?.phase = .camp
        recoverMedicalTime(weeks: MedicalCalendar.toCamp, ending: "Summer \(year + 1) · before camp")
    }
}

let source = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let id = UUID(uuidString: CommandLine.arguments[2])!
var game = try CareerDisk(directory: source).load(id)
let start = Date()
try game.trialBeginDraft()
print("OPEN", Date().timeIntervalSince(start), "slot", game.draft!.cursor + 1)
while game.market?.phase == .draft {
    if let bid = game.currentClockBid {
        print("HUMAN", bid.slot, game.clubs[bid.buyer].name, "offers", game.draftBidReturn(bid), "target", bid.target)
    }
    let available = game.draft!.board.filter { $0.teamID == nil }.sorted { ($0.publicRank ?? $0.id) < ($1.publicRank ?? $1.id) }
    let pick = available.first { [.ot, .edge, .wr, .cb].contains($0.athlete.position) } ?? available[0]
    let before = Date()
    try game.trialChooseProspect(pick.id)
    print("PICK", pick.athlete.name, "elapsed", Date().timeIntervalSince(before))
}
let board = game.draft!
for bid in board.clockTransactions ?? [] {
    let prospect = board.selected.first { $0.id == bid.target }!
    let back = board.order.firstIndex { $0.id == bid.offered[0] }! + 1
    print("MOVE", bid.slot, "=>", back, "from", game.clubs[bid.seller].name, "to", game.clubs[bid.buyer].name,
          prospect.athlete.position.rawValue, prospect.athlete.name, "rank", prospect.publicRank ?? -1, "paid", game.draftBidReturn(bid))
}
print("DONE", board.clockTransactions?.count ?? 0, "seconds", Date().timeIntervalSince(start))
