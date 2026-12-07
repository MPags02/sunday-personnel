import Foundation

public struct TradeAssets: Codable, Equatable {
    public var players: [Int] = []
    public var picks: [Int] = []
    public init(players: [Int] = [], picks: [Int] = []) { self.players = players; self.picks = picks }
    public var empty: Bool { players.isEmpty && picks.isEmpty }
}

public struct TradeProposal: Codable, Equatable, Identifiable {
    public var id: UInt64
    public var buyer, seller: Int
    public var offered, wanted: TradeAssets
    public var year, week: Int
    public var reason: String?
    var pricedExtensions: [Int: Deal]?
    public init(id: UInt64, buyer: Int, seller: Int, offered: TradeAssets, wanted: TradeAssets, year: Int, week: Int) {
        self.id = id; self.buyer = buyer; self.seller = seller
        self.offered = offered; self.wanted = wanted; self.year = year; self.week = week
    }
}

public struct TradeAssessment: Equatable {
    public var acceptable: Bool
    public var reason: String
    public var difference: Int
    public var feasible = true
}

/// How one club values both sides of a package. Another club can value the same assets differently.
public struct TradeValues: Equatable {
    public let observer: Int
    public let offered, wanted: Int
    public let players, picks: [Int: Int]
}

/// The seller's price for a proposal. Its shortfall is the same one that decides the trade.
public struct TradePrice: Equatable {
    public let values: TradeValues
    /// The seller's margin, including any rounding of the individual values.
    public let margin: Int
    public let cover: Int
    /// What the seller adds for a core starter (#467).
    public let premium: Int
    public let shortfall: Int
    public var asking: Int { values.wanted + premium + margin + cover }

    /// The buyer's view of the price, in the order it adds up.
    public var rows: [(label: String, value: Int)] {
        var rows = [("Your offer", values.offered), ("Their assets", values.wanted)]
        if premium > 0 { rows.append(("Core or franchise premium", premium)) }
        if margin != 0 { rows.append(("Negotiating margin", margin)) }
        if cover > 0 { rows.append(("Replacing a starter", cover)) }
        rows.append(("Asking price", asking))
        rows.append(shortfall > 0 ? ("Still needed", shortfall) : ("Above asking price", values.offered - asking))
        return rows.map { (label: $0.0, value: $0.1) }
    }
}

/// A proposal's price, and the roster or cap limit that blocks it when there is one.
public struct TradeQuote: Equatable {
    public let price: TradePrice
    public let blocker: String?
}

struct TradeArrivalRecord: Codable, Equatable {
    let club, year, week, number: Int
    let phase: LeaguePhase
    let players: [Int]
}

public enum TradeError: String, LocalizedError {
    case deadline = "The regular-season trade deadline has passed."
    case ownership = "One of these assets is no longer available."
    case package = "Each side must receive an asset in the exchange."
    case refused = "The other front office declined the package."
    public var errorDescription: String? { rawValue }
}

extension Deal {
    public var tradeExtensionLabel: String {
        let pay = String(format: "$%.2fM", Double(originalAnnual) / 1_000)
        return "Extension · \(years) yr · \(pay)/yr"
    }

    /// Value of the remaining cap schedule for a club that acquires the player this season.
    /// At each later offseason it can keep him or release him and pay all outstanding guarantees.
    func tradeSurplus(annualValue: Int, extension agreed: Deal?, firstSeasonShare: Double = 1) -> Double {
        let pay = salaries + (agreed?.salaries ?? [])
        let guaranteedPay = releaseCharges + (agreed?.releaseCharges ?? [])
        var remainingValue = 0.0, releaseCost = 0.0
        for year in pay.indices.reversed() {
            // The first four seasons use the established control premium. Distant seasons carry less weight.
            let weight = pow(0.65, Double(max(0, year - 3)))
            let value = Double(annualValue) * (year == 0 ? firstSeasonShare : 1)
            let keep = (value - Double(pay[year])) * weight + remainingValue
            releaseCost += Double(guaranteedPay[year]) * weight
            remainingValue = year == 0 ? keep : max(keep, -releaseCost)
        }
        return remainingValue * 0.38
    }
}

public extension Career {
    var recentTradeArrivals: [Athlete] {
        guard let club = userClub, staffOffice?.retired != true, let last = lastTradeArrival,
              last.club == club, last.year == year, last.week == week, last.phase == market?.phase else { return [] }
        return clubs[club].players.filter { last.players.contains($0.id) }
    }

    func tradeDepth(for playerID: Int) -> SigningDepth? {
        guard let record = lastTradeArrival,
              let player = recentTradeArrivals.first(where: { $0.id == playerID }) else { return nil }
        return newcomerDepth(for: player, at: record.club, context: "trade/\(record.number)") {
            staffGrade(of: $0, for: record.club)
        }
    }

    mutating func placeTradeArrival(_ playerID: Int, placementKey: String) throws {
        guard let club = userClub, let placement = tradeDepth(for: playerID)?.placement,
              placement.key == placementKey else { throw DealError.notEligible }
        moveOnDepthChart(playerID, to: placement.rank, for: club)
    }

    fileprivate func extensionsInTrade(_ trade: TradeProposal) -> [Int: Deal]? {
        var terms: [Int: Deal] = [:]
        for id in trade.offered.players + trade.wanted.players {
            if let deal = market?.extensions[id] { terms[id] = deal }
        }
        return terms.isEmpty ? nil : terms
    }

    private func currentCallTerms(_ call: TradeProposal) -> Bool {
        guard let user = userClub, call.seller == user, call.pricedExtensions == extensionsInTrade(call) else { return false }
        // Rival-initiated calls for reinforcements require the requested player to be healthy.
        return call.reason == nil || !clubs[user].players.contains { call.wanted.players.contains($0.id) && $0.weeksOut > 0 }
    }

    var availableTradeCalls: [TradeProposal] {
        guard tradeWindowOpen else { return [] }
        return (tradeInbox ?? []).filter { currentCallTerms($0) && (try? assess($0))?.feasible == true }
    }

    internal mutating func refreshTradeCalls() {
        if tradeInbox?.isEmpty == false { tradeInbox = availableTradeCalls }
    }

    /// Populate the inherited pick ledger with completed, cap-legal transactions.
    /// The pick round a buyer offers for a veteran clearly better than its last player at the position, or nil.
    /// The buying club judges both players by its staff's read, never their true overalls.
    func inheritedTradeRound(veteran: Athlete, developing: Athlete, buyer: Int) -> Int? {
        let veteranRead = staffGrade(of: veteran, for: buyer)
        guard veteranRead >= staffGrade(of: developing, for: buyer) + 8 else { return nil }
        return veteranRead >= 82 ? 1 : 2
    }

    mutating func inheritRecentDeals() {
        var completed = 0
        for _ in 0..<24 where completed < 5 {
            let buyer = random.integer(0...31), seller = random.integer(0...31)
            guard buyer != seller else { continue }
            let positions: [Position] = [.ot,.wr,.cb,.lb,.edge]
            let position = positions[random.integer(0...(positions.count - 1))]
            guard let veteran = clubs[seller].depth(at: position).first,
                  let developing = clubs[buyer].depth(at: position).last else { continue }
            guard let round = inheritedTradeRound(veteran: veteran, developing: developing, buyer: buyer),
                  let right = availablePicks(buyer).first(where: { $0.round == round && $0.original == buyer && $0.compensatory == nil }) else { continue }
            let offer = TradeProposal(id: random.next(), buyer: buyer, seller: seller,
                                      offered: TradeAssets(players: [developing.id], picks: [right.id]),
                                      wanted: TradeAssets(players: [veteran.id]), year: year, week: 1)
            // League history from before the GM arrived keeps its original prices, so new careers are unchanged.
            if (try? assess(offer, pricingCore: false))?.acceptable == true {
                transferAssets(offer, generatingHistory: true)
                clubs[buyer].move(veteran.id, to: 0)
                completed += 1
            }
        }
    }

    private static var lastTradeWeek: Int { 9 }

    /// The last week a trade can be made. A multiweek advance always stops when it reaches this week.
    static var tradeDeadlineWeek: Int { lastTradeWeek }

    var tradeDeadlineNotice: String? {
        guard market?.phase == .season, week == Self.lastTradeWeek, userClub != nil, staffOffice?.retired != true else { return nil }
        let count = availableTradeCalls.count
        return count == 0 ? "Trade deadline this week" : "Trade deadline this week · \(count) \(count == 1 ? "offer" : "offers")"
    }

    var tradeWindowOpen: Bool {
        guard let phase = market?.phase else { return false }
        return (phase == .season && week <= Self.lastTradeWeek) || [.retention,.freeAgency,.draft,.camp].contains(phase)
    }

    func availablePicks(_ club: Int) -> [PickRight] {
        let spent = Set((draft?.order.prefix(draft?.cursor ?? 0) ?? []).map(\.id))
        return (pickRights ?? []).filter { $0.owner == club && !spent.contains($0.id) }
    }

    func knownDraftSlot(_ pick: PickRight) -> DraftPickQuote? {
        guard let draft, draft.year == pick.year else { return nil }
        if !draft.order.isEmpty {
            guard let index = draft.order.firstIndex(where: { $0.id == pick.id }) else { return nil }
            return draft.quote(at: index)
        }
        guard let slot = draft.settledSlot(for: pick) else { return nil }
        let annual = RookieScale.annual(slot: slot, cap: market?.cap ?? LeagueMarket.standardCap)
        return DraftPickQuote(slot: slot, round: pick.round, annual: annual)
    }

    func pickLabel(_ pick: PickRight) -> String {
        let round = "\(pick.year) R\(pick.round)" + (pick.compensatory == nil ? "" : " comp")
        return knownDraftSlot(pick).map { round + " · #\($0.slot)" } ?? round
    }

    func tradeOfferPickLabel(_ pick: PickRight) -> String {
        let round = "\(pick.year) round \(pick.round)" + (pick.compensatory == nil ? "" : " compensatory")
        let label = knownDraftSlot(pick).map { "\(round) · #\($0.slot)" } ?? round
        let needsOrigin = pick.original != pick.owner || availablePicks(pick.owner).contains {
            $0.id != pick.id && $0.year == pick.year && $0.round == pick.round
        }
        return needsOrigin ? "\(label) (\(clubs[pick.original].name))" : label
    }

    private struct PickForecast {
        var played = 0, wins = 0, ties = 0

        mutating func record(_ winner: Int?, for club: Int) {
            played += 1
            wins += winner == club ? 1 : 0
            ties += winner == nil ? 1 : 0
        }

        // Four prior wins and losses keep neighboring projected picks close early in the season.
        var winRate: Double { (4 + Double(wins) + Double(ties) / 2) / Double(8 + played) }
    }

    private var pickValueCapScale: Double {
        Double(market?.cap ?? LeagueMarket.standardCap) / Double(LeagueMarket.standardCap)
    }

    private func pickForecast(for club: Int) -> PickForecast {
        var forecast = PickForecast()
        for game in schedule where game.week <= 18 && game.played && game.includes(club) {
            forecast.record(game.winner, for: club)
        }
        return forecast
    }

    func expectedPickValue(_ pick: PickRight) -> Double {
        let capScale = pickValueCapScale
        if let quote = knownDraftSlot(pick) {
            // Preserve the existing value at the midpoint of each 32-pick round.
            let roundEquivalent = 0.5 + (Double(quote.slot) - 0.5) / 32
            return 29_000 * capScale / pow(roundEquivalent, 1.25)
        }
        return projectedPickValue(pick, capScale: capScale, forecast: pickForecast(for: pick.original))
    }

    private func projectedPickValue(_ pick: PickRight, capScale: Double, forecast: PickForecast) -> Double {
        let yearsAway = max(0, pick.year - year - 1)
        let uncertainty = 1 / Double(1 + yearsAway)
        let slotFactor = 1.0 + (0.5 - forecast.winRate) * 1.15 * uncertainty
        return 29_000 * capScale * slotFactor / pow(Double(pick.round), 1.25) / (1 + Double(yearsAway) * 0.14)
    }

    /// The live chart's price at a slot relative to the first-round midpoint.
    internal static func livePickRelative(slot: Double) -> Double {
        pow((16 + slot) / 32, -0.425) * exp(-0.02 * (slot - 16))
    }

    internal func livePickPrice(_ pick: PickRight) -> Double {
        livePickPrice(pick, knownSlot: knownDraftSlot(pick)?.slot, capScale: pickValueCapScale) {
            pickForecast(for: pick.original)
        }
    }

    /// A clock session shares one draft order and one set of regular-season results across all rights.
    internal func liveDraftPickPrices() -> [Int: Double] {
        let rights = pickRights ?? []
        guard !rights.isEmpty else { return [:] }
        guard let board = draft, !board.order.isEmpty else {
            return Dictionary(rights.map { ($0.id, livePickPrice($0)) }, uniquingKeysWith: { first, _ in first })
        }
        let slots = Dictionary(board.order.enumerated().map { ($0.element.id, $0.offset + 1) },
                               uniquingKeysWith: { first, _ in first })
        var forecasts: [Int: PickForecast] = [:]
        for game in schedule where game.week <= 18 && game.played {
            let winner = game.winner
            forecasts[game.home, default: PickForecast()].record(winner, for: game.home)
            if game.away != game.home {
                forecasts[game.away, default: PickForecast()].record(winner, for: game.away)
            }
        }
        let capScale = pickValueCapScale
        return Dictionary(rights.map { right in
            let slot = right.year == board.year ? slots[right.id] : nil
            let price = livePickPrice(right, knownSlot: slot, capScale: capScale) {
                forecasts[right.original] ?? PickForecast()
            }
            return (right.id, price)
        }, uniquingKeysWith: { first, _ in first })
    }

    private func livePickPrice(_ pick: PickRight, knownSlot: Int?, capScale: Double, forecast: () -> PickForecast) -> Double {
        // Exact current-year one-for-two exchanges in the 2022–25 NFL draft trackers.
        // The first-round midpoint keeps the same unit as the general trade market.
        let slot = Double(knownSlot ?? ((pick.round - 1) * 32 + 16))
        let relative = Self.livePickRelative(slot: slot)
        if knownSlot != nil { return 29_000 * capScale * relative }
        // No slot is settled. Retain the ordinary timing and original club's standings forecast.
        let roundMidpoint = 29_000 / pow(Double(pick.round), 1.25)
        return 29_000 * relative * projectedPickValue(pick, capScale: capScale, forecast: forecast()) / roundMidpoint
    }

    private func tradingLivePicks(_ trade: TradeProposal) -> Bool {
        guard market?.phase == .draft, let right = draft?.onClock?.id,
              !trade.offered.picks.isEmpty, !trade.wanted.picks.isEmpty else { return false }
        return trade.offered.picks.contains(right) || trade.wanted.picks.contains(right)
    }

    internal func tradeValue(_ assets: TradeAssets, from owner: Int, for observer: Int, livePicks: Bool = false) throws -> Double {
        guard Set(assets.players).count == assets.players.count, Set(assets.picks).count == assets.picks.count else { throw TradeError.ownership }
        let rights = availablePicks(owner)
        var value = 0.0
        for id in assets.players { value += try playerTradeValue(id, from: owner, for: observer) }
        for id in assets.picks {
            guard let right = rights.first(where: { $0.id == id }) else { throw TradeError.ownership }
            value += pickTradeValue(right, live: livePicks)
        }
        return value
    }

    private func playerTradeValue(_ id: Int, from owner: Int, for observer: Int) throws -> Double {
        guard let market, let p = clubs[owner].players.first(where: { $0.id == id }),
              let deal = market.contracts[id], deal.years > 0 else { throw TradeError.ownership }
        let projection = evaluation(of: p, for: observer)
        let share = market.phase == .season ? Double(max(0, 19 - week)) / 18 : 1
        let extensionDeal = market.extensions[id]
        let control = deal.tradeSurplus(annualValue: projection.estimate, extension: extensionDeal, firstSeasonShare: share)
        // A one-year signing gives the buyer the value above the remaining salary in that season.
        if observer != owner, deal.years == 1, extensionDeal == nil,
           let signing = market.signings?[id], signing.terms.years == 1, deal.matchesSigning(signing.terms) {
            let signingSeason = signing.year + (signing.week > 22 ? 1 : 0)
            if signingSeason == personnelYear { return control }
        }
        let youth = max(0, 28 - p.age)
        return Double(projection.estimate) * 0.68 + control + Double(youth) * 450
    }

    private func pickTradeValue(_ right: PickRight, live: Bool) -> Double {
        live ? livePickPrice(right) : expectedPickValue(right)
    }

    /// What the observing club thinks a player is worth, whichever club owns him.
    func tradeValue(ofPlayer id: Int, from owner: Int, for observer: Int) -> Int? {
        guard clubs.indices.contains(owner), clubs.indices.contains(observer) else { return nil }
        return (try? playerTradeValue(id, from: owner, for: observer)).map { Int($0.rounded()) }
    }

    /// A pick's value as part of this package. Adding a pick on the clock can change how every pick is priced.
    func tradeValue(ofPick right: PickRight, in trade: TradeProposal) -> Int {
        var package = trade
        if right.owner == trade.buyer, !package.offered.picks.contains(right.id) { package.offered.picks.append(right.id) }
        if right.owner == trade.seller, !package.wanted.picks.contains(right.id) { package.wanted.picks.append(right.id) }
        return Int(pickTradeValue(right, live: tradingLivePicks(package)).rounded())
    }

    /// Values both sides of a package for one of the two clubs. Either side can still be empty.
    func tradeValues(_ trade: TradeProposal, for observer: Int) -> TradeValues? {
        guard clubs.indices.contains(trade.buyer), clubs.indices.contains(trade.seller),
              observer == trade.buyer || observer == trade.seller else { return nil }
        let live = tradingLivePicks(trade)
        var players: [Int: Int] = [:], picks: [Int: Int] = [:]
        func total(_ assets: TradeAssets, from owner: Int) -> Int? {
            let rights = availablePicks(owner)
            var sum = 0
            for id in assets.players {
                guard let value = tradeValue(ofPlayer: id, from: owner, for: observer) else { return nil }
                players[id] = value
                sum += value
            }
            for id in assets.picks {
                guard let right = rights.first(where: { $0.id == id }) else { return nil }
                let value = Int(pickTradeValue(right, live: live).rounded())
                picks[id] = value
                sum += value
            }
            return sum
        }
        guard let offered = total(trade.offered, from: trade.buyer),
              let wanted = total(trade.wanted, from: trade.seller) else { return nil }
        return TradeValues(observer: observer, offered: offered, wanted: wanted, players: players, picks: picks)
    }

    /// The seller's price, or nil when the package is incomplete or cannot fit its rosters and cap.
    func tradePrice(_ trade: TradeProposal) -> TradePrice? {
        guard let review = try? assess(trade), review.feasible else { return nil }
        return tradePrice(trade, review: review)
    }

    /// The seller's price whether or not the rosters and caps allow the deal, with whatever blocks it.
    func tradeQuote(_ trade: TradeProposal) -> TradeQuote? {
        guard let review = try? assess(trade), let priced = try? assess(trade, ignoringLimits: true),
              let price = tradePrice(trade, review: priced) else { return nil }
        return TradeQuote(price: price, blocker: review.feasible ? nil : review.reason)
    }

    private func tradePrice(_ trade: TradeProposal, review: TradeAssessment) -> TradePrice? {
        guard let values = tradeValues(trade, for: trade.seller) else { return nil }
        let cover = Int(coverCosts(trade).costs.reduce(0, +).rounded())
        let premium = Int(corePremium(trade.wanted.players, seller: trade.seller).rounded())
        return TradePrice(values: values, margin: values.offered + review.difference - values.wanted - cover - premium,
                          cover: cover, premium: premium, shortfall: max(0, review.difference))
    }

    internal func tradeRoster(_ club: Int, sending: TradeAssets, receiving: TradeAssets, from other: Int,
                              waiving waived: [Athlete] = []) -> GameClub {
        var projected = clubs[club]
        projected.players.removeAll { player in sending.players.contains(player.id) || waived.contains { $0.id == player.id } }
        projected.players.append(contentsOf: clubs[other].players.filter { receiving.players.contains($0.id) })
        return projected
    }

    internal func tradeCapRoom(_ ledger: LeagueMarket, roster: GameClub, departures: [Int],
                               waived: [Athlete], year: Int) -> Int {
        let acceleration = departures.reduce(0) { $0 + ledger.bonusDifferenceOnDeparture(for: $1, year: year) }
        let releaseCost = waived.reduce(0) { total, player in
            let charges = ledger.releaseCharges(for: player.id)
            let guarantee = charges.indices.contains(year) ? charges[year] : 0
            return total + guarantee + ledger.bonusDifferenceOnDeparture(for: player.id, year: year)
        }
        return ledger.capRoom(for: roster, year: year) - acceleration - releaseCost
    }

    /// The human manager's chart preserves the order of retained players and appends arrivals.
    func tradeArrivalSlots(_ trade: TradeProposal, for club: Int) -> [Int: String] {
        guard club == userClub, clubs.indices.contains(trade.buyer), clubs.indices.contains(trade.seller),
              club == trade.buyer || club == trade.seller else { return [:] }
        let buying = club == trade.buyer
        let arrivals = buying ? trade.wanted : trade.offered
        guard !arrivals.players.isEmpty else { return [:] }
        let roster = tradeRoster(club, sending: buying ? trade.offered : trade.wanted, receiving: arrivals,
                                 from: buying ? trade.seller : trade.buyer)
        var slots: [Int: String] = [:]
        for player in roster.players where arrivals.players.contains(player.id) {
            if let rank = roster.depth(at: player.position).firstIndex(where: { $0.id == player.id }) {
                slots[player.id] = "\(player.position.rawValue)\(rank + 1)"
            }
        }
        return slots
    }

    func draftWaitAfterTrade(_ trade: TradeProposal, for club: Int) -> String? {
        guard market?.phase == .draft, let draft, let current = draft.onClock, current.owner == club,
              trade.buyer == club || trade.seller == club else { return nil }
        let sending = club == trade.buyer ? trade.offered.picks : trade.wanted.picks
        let taking = club == trade.buyer ? trade.wanted.picks : trade.offered.picks
        let partner = club == trade.buyer ? trade.seller : trade.buyer
        guard sending.contains(current.id) else { return nil }
        for index in draft.order.indices.dropFirst(draft.cursor + 1) {
            let pick = draft.order[index]
            if (pick.owner == club && !sending.contains(pick.id)) || (pick.owner == partner && taking.contains(pick.id)) {
                let wait = index - draft.cursor
                return "Next turn #\(index + 1) · \(wait) \(wait == 1 ? "pick" : "picks") before you"
            }
        }
        return "No picks remaining in this draft"
    }

    func tradeImpact(_ trade: TradeProposal, for club: Int) -> [String] {
        guard let m = market, clubs.indices.contains(trade.buyer), clubs.indices.contains(trade.seller),
              club == trade.buyer || club == trade.seller else { return [] }
        let buying = club == trade.buyer
        let sent = buying ? trade.offered : trade.wanted
        let received = buying ? trade.wanted : trade.offered
        let other = buying ? trade.seller : trade.buyer
        let departing = clubs[club].players.filter { sent.players.contains($0.id) }
        let arriving = clubs[other].players.filter { received.players.contains($0.id) }
        func money(_ amount: Int) -> String { String(format: "$%.2fM", Double(amount) / 1000) }
        var reserve: [String] = []
        if let draft, !sent.picks.isEmpty || !received.picks.isEmpty {
            var before = 0, delta = 0, changed = false
            func include(_ pick: PickRight, salary: Int) {
                if pick.owner == club {
                    before += salary
                    if sent.picks.contains(pick.id) { delta -= salary; changed = true }
                } else if pick.owner == other, received.picks.contains(pick.id) {
                    delta += salary; changed = true
                }
            }
            if draft.order.isEmpty {
                for pick in pickRights ?? [] where pick.owner == club || received.picks.contains(pick.id) {
                    if let slot = draft.settledSlot(for: pick) { include(pick, salary: RookieScale.annual(slot: slot, cap: m.cap)) }
                }
            } else {
                for index in draft.order.indices.dropFirst(draft.cursor) {
                    include(draft.order[index], salary: draft.quote(at: index).annual)
                }
            }
            if changed { reserve = ["\(draft.year) unsigned rookie salaries · \(money(before)) → \(money(before + delta))"] }
        }
        if let wait = draftWaitAfterTrade(trade, for: club) { reserve.insert(wait, at: 0) }
        guard !departing.isEmpty || !arriving.isEmpty else { return reserve }
        let waived = buying ? [] : tradeRoomReleases(trade) ?? []
        let projected = tradeRoster(club, sending: sent, receiving: received, from: other, waiving: waived)
        let room = m.capRoom(for: clubs[club])
        let after = tradeCapRoom(m, roster: projected, departures: sent.players, waived: waived, year: 0)
        let later = tradeCapRoom(m, roster: projected, departures: sent.players, waived: waived, year: 1)
        let season = [.season, .review].contains(m.phase) ? year : year + 1
        var lines = ["\(season) cap room · \(money(room)) → \(money(after))",
                     "\(season + 1) cap room after trade · \(money(later))"] + reserve
        for player in departing + arriving {
            guard let deal = m.contracts[player.id] else { continue }
            let years = deal.years + (m.extensions[player.id]?.years ?? 0)
            let guaranteed = deal.guaranteed + (m.extensions[player.id]?.guaranteed ?? 0)
            let extensionPay = m.extensions[player.id].map { "\n" + $0.tradeExtensionLabel } ?? ""
            let bonus = m.remainingBonus(for: player.id)
            let bonusNote = bonus > 0 ? "\n\(money(bonus)) in bonus cap charges stays with the sending club." : ""
            lines.append("\(player.name) · \(money(deal.current)) cap hit for the receiving club, \(years) \(years == 1 ? "year" : "years") under contract, \(money(guaranteed)) guaranteed remaining." + extensionPay + bonusNote)
        }
        let positions = Set((departing + arriving).map(\.position))
        for pos in Position.allCases where positions.contains(pos) {
            let healthy = projected.depth(at: pos).filter { $0.weeksOut == 0 }
            let jobs = pos.startingJobs(in: projected.plan)
            let starters = healthy.prefix(jobs).map { nameWithOverall($0, observer: club) }
            let open = jobs - starters.count
            let top = starters + (open > 0 ? ["\(open) open \(open == 1 ? "job" : "jobs")"] : [])
            let cover = healthy.dropFirst(jobs).first.map { "Next up · " + nameWithOverall($0, observer: club) } ?? "No healthy reserve."
            lines.append("\(pos.rawValue) after trade · \(top.joined(separator: ", ")). \(cover)")
        }
        return lines
    }

    /// The seller charges for each player whose departure leaves his position short of healthy starters.
    internal func coverCosts(_ trade: TradeProposal) -> (costs: [Double], vacancy: String?) {
        let seller = clubs[trade.seller], sentPlayers = trade.wanted.players
        var costs: [Double] = []
        var vacancy: String?
        for id in sentPlayers {
            guard let p = seller.players.first(where: { $0.id == id }) else { continue }
            let left = seller.depth(at: p.position).filter { !sentPlayers.contains($0.id) && $0.weeksOut == 0 }.count
            let additions = clubs[trade.buyer].players.filter { trade.offered.players.contains($0.id) && $0.position == p.position && $0.weeksOut == 0 }.count
            let healthy = left + additions
            let jobs = p.position.startingJobs(in: seller.plan)
            if healthy < jobs {
                costs.append(Double(p.position.starterSalary) * 0.8)
                vacancy = "Moving \(p.name) leaves \(healthy) healthy \(p.position.rawValue) for \(jobs) starting job(s)."
            }
        }
        return (costs, vacancy)
    }

    /// The reserves a rival waives to take the players the GM sends it, when the trade would put it over the roster
    /// limit: its least valued cheap reserves, as when rivals deal with each other (#367). Empty when it has room,
    /// nil when it cannot make room. Only a deal the GM proposes is cleared this way.
    func tradeRoomReleases(_ trade: TradeProposal) -> [Athlete]? {
        guard let m = market, let user = userClub, trade.buyer == user, trade.seller != user,
              clubs.indices.contains(trade.seller) else { return [] }
        let arriving = clubs[user].players.filter { trade.offered.players.contains($0.id) }
        let over = clubs[trade.seller].players.count - trade.wanted.players.count + arriving.count - (m.phase == .season ? 53 : 90)
        guard over > 0 else { return [] }
        guard over <= arriving.count, [.season, .retention, .freeAgency, .camp].contains(m.phase) else { return nil }
        var trial = self
        trial.clubs[trade.seller].players.removeAll { trade.wanted.players.contains($0.id) }
        var waived: [Athlete] = []
        for position in arriving.map(\.position).prefix(over) {
            guard let spot = trial.saleRosterSpot(for: trade.seller, receiving: position),
                  (try? trial.release(spot.id, from: trade.seller)) != nil else { return nil }
            waived.append(spot)
        }
        return waived
    }

    /// The seller's decision on a proposal. `ignoringLimits` prices it without the roster and cap checks, so the
    /// trade desk can show a price beside whatever still blocks the deal (#464).
    func assess(_ trade: TradeProposal, ignoringLimits: Bool = false, pricingCore: Bool = true) throws -> TradeAssessment {
        guard tradeWindowOpen else { throw TradeError.deadline }
        guard let m = market, clubs.indices.contains(trade.buyer), clubs.indices.contains(trade.seller),
              trade.buyer != trade.seller, trade.year == year, !trade.offered.empty, !trade.wanted.empty else { throw TradeError.package }
        let onClock = tradingLivePicks(trade)
        let incoming = try tradeValue(trade.offered, from: trade.buyer, for: trade.seller, livePicks: onClock)
        let fullPrice = try tradeValue(trade.wanted, from: trade.seller, for: trade.seller, livePicks: onClock)
        // A rival listening on a veteran it has decided to sell asks only part of its value (#367).
        // A club asks a premium for a core starter, on top of its value (#467).
        let outgoing = (fullPrice > 0 ? fullPrice * saleAskingShare(trade) : fullPrice)
            + (pricingCore ? corePremium(trade.wanted.players, seller: trade.seller) : 0)
        let capYears = max(7, m.extensions.map { id, extensionDeal in (m.contracts[id]?.years ?? 0) + extensionDeal.years }.max() ?? 0)
        for (id, sent, received) in [(trade.buyer, trade.offered, trade.wanted), (trade.seller, trade.wanted, trade.offered)] where !ignoringLimits {
            let roster = clubs[id]
            // A rival the GM sends players to waives its cheapest reserves when the trade would put it over the limit.
            let waived = id == trade.seller ? tradeRoomReleases(trade) : []
            let total = roster.players.count - sent.players.count + received.players.count - (waived?.count ?? 0)
            guard let waived, total <= (m.phase == .season ? 53 : 90), total >= 11 else {
                return TradeAssessment(acceptable: false, reason: "\(roster.name) needs a roster spot.", difference: 0, feasible: false)
            }
            let other = id == trade.seller ? trade.buyer : trade.seller
            let projected = tradeRoster(id, sending: sent, receiving: received, from: other, waiving: waived)
            guard (0..<capYears).allSatisfy({
                tradeCapRoom(m, roster: projected, departures: sent.players, waived: waived, year: $0) >= 0
            }) else {
                return TradeAssessment(acceptable: false, reason: "\(roster.name) needs cap room.", difference: 0, feasible: false)
            }
        }
        if let bid = matchingClockBid(for: trade) {
            return TradeAssessment(acceptable: true, reason: "\(clubs[bid.buyer].name) has offered these terms for pick #\(bid.slot).", difference: 0)
        }
        let sentPlayers = trade.wanted.players
        let seller = clubs[trade.seller]
        // The negotiation margin prices uncertainty in players and future picks.
        var cost = outgoing + abs(outgoing) * 0.05
        if onClock, let board = draft {
            let outgoingRights = Set(trade.wanted.picks)
            let settled = board.order.dropFirst(board.cursor).filter { outgoingRights.contains($0.id) }
            let knownValue = settled.reduce(0) { $0 + livePickPrice($1) }
            cost = outgoing + abs(outgoing - knownValue) * 0.05
        } else if sentPlayers.isEmpty, trade.offered.players.isEmpty, let rights = pickRights {
            // tradeValue already verified ownership and excluded spent rights.
            let allSettled = (trade.offered.picks + trade.wanted.picks).allSatisfy { id in
                guard let pick = rights.first(where: { $0.id == id }) else { return false }
                return knownDraftSlot(pick) != nil
            }
            if allSettled { cost = outgoing }
        }
        let (coverage, vacancy) = coverCosts(trade)
        for charge in coverage { cost += charge }
        let gap = Int(cost - incoming)
        let reason: String
        if gap <= 0 { reason = "\(seller.name) sees enough value in the incoming assets." }
        else if let vacancy { reason = "\(seller.name) needs cover. " + vacancy }
        else if let right = availablePicks(trade.seller).first(where: { trade.wanted.picks.contains($0.id) }) {
            reason = "\(seller.name) values its \(pickLabel(right)) pick above this return."
        } else { reason = "\(seller.name) wants more for the player's production and remaining contract." }
        return TradeAssessment(acceptable: gap <= 0, reason: reason, difference: gap)
    }

    mutating func submitTrade(_ trade: TradeProposal) throws {
        if let bid = matchingClockBid(for: trade) {
            try acceptDraftClockBid(bid.key)
            return
        }
        let assessment = try assess(trade)
        if trade.seller == userClub {
            guard tradeInbox?.contains(trade) == true, currentCallTerms(trade) else { throw TradeError.refused }
        } else if !assessment.acceptable { throw TradeError.refused }
        guard assessment.feasible else { throw TradeError.refused }
        var next = self
        if let club = userClub, let board = draft, draftWaitAfterTrade(trade, for: club) != nil {
            next.draft?.lastTradedSlot = board.cursor + 1
        }
        // The feasible package already includes each waiver charge and the outgoing contracts.
        for player in tradeRoomReleases(trade) ?? [] {
            try next.release(player.id, from: trade.seller, capCheckedWithTrade: true)
        }
        next.transferAssets(trade)
        if next.market?.phase == .draft { try next.continueDraft() }
        if let club = userClub, club == trade.buyer || club == trade.seller, let phase = next.market?.phase {
            let arrivals = club == trade.buyer ? trade.wanted.players : trade.offered.players
            next.lastTradeArrival = TradeArrivalRecord(club: club, year: next.year, week: next.week,
                number: (lastTradeArrival?.number ?? 0) + 1, phase: phase, players: arrivals)
        }
        self = next
    }

    /// Deals generated as league history before the GM arrives keep the original chart placement, so new careers are unchanged.
    internal mutating func transferAssets(_ trade: TradeProposal, generatingHistory: Bool = false) {
        let sent = clubs[trade.buyer].players.filter { trade.offered.players.contains($0.id) }
        let acquired = clubs[trade.seller].players.filter { trade.wanted.players.contains($0.id) }
        for player in sent {
            market?.recordActiveDeparture(player.id, from: trade.buyer)
            market?.accelerateBonus(for: player.id, from: trade.buyer)
            clubs[trade.buyer].vacateReturns(player.id)
        }
        for player in acquired {
            market?.recordActiveDeparture(player.id, from: trade.seller)
            market?.accelerateBonus(for: player.id, from: trade.seller)
            clubs[trade.seller].vacateReturns(player.id)
        }
        clubs[trade.buyer].players.removeAll { trade.offered.players.contains($0.id) }
        clubs[trade.seller].players.removeAll { trade.wanted.players.contains($0.id) }
        clubs[trade.buyer].players.append(contentsOf: acquired)
        clubs[trade.seller].players.append(contentsOf: sent)
        for (club, players) in [(trade.buyer, acquired), (trade.seller, sent)] where club != userClub {
            for player in players {
                // A rival places an arrival on its chart by its own staff's read.
                func read(_ p: Athlete) -> Int { generatingHistory ? p.grade : staffGrade(of: p, for: club) }
                let grade = read(player)
                let rank = clubs[club].depth(at: player.position).filter { $0.id != player.id && read($0) >= grade }.count
                clubs[club].move(player.id, to: rank)
            }
        }
        let newOwners = Dictionary(uniqueKeysWithValues: trade.offered.picks.map { ($0,trade.seller) } + trade.wanted.picks.map { ($0,trade.buyer) })
        for i in pickRights?.indices ?? 0..<0 {
            if let id = pickRights?[i].id, let owner = newOwners[id] { pickRights?[i].owner = owner }
        }
        for i in draft?.order.indices ?? 0..<0 {
            if let id = draft?.order[i].id, let owner = newOwners[id] { draft?.order[i].owner = owner }
        }
        func package(_ players: [Athlete], _ picks: [Int]) -> String {
            let labels = (pickRights ?? []).filter { picks.contains($0.id) }.map {
                "\(pickLabel($0)) (\(clubs[$0.original].name))"
            }
            return (players.map(\.name) + labels).joined(separator: ", ")
        }
        let give = package(sent, trade.offered.picks), get = package(acquired, trade.wanted.picks)
        let context = trade.reason.map { " " + $0 } ?? ""
        market?.appendNews("\(clubs[trade.buyer].name) traded \(give) to \(clubs[trade.seller].name) for \(get)." + context,
                           clubs: [trade.buyer,trade.seller], players: (sent + acquired).map(\.id))
        tradeInbox?.removeAll { $0.id == trade.id }
        refreshTradeCalls()
    }

    func counteroffer(to trade: TradeProposal) -> TradeProposal? {
        guard let review = try? assess(trade), review.difference > 0 else { return nil }
        let onClock = tradingLivePicks(trade)
        let ordered = availablePicks(trade.buyer).map {
            ($0, onClock ? livePickPrice($0) : expectedPickValue($0))
        }.sorted { $0.1 < $1.1 }
        for (pick, _) in ordered
        where !trade.offered.picks.contains(pick.id) {
            var counter = trade
            counter.offered.picks.append(pick.id)
            if (try? assess(counter))?.acceptable == true { return counter }
        }
        return nil
    }

    mutating func shop(_ id: Int) throws {
        guard tradeWindowOpen else { throw TradeError.deadline }
        guard let user = userClub, let p = clubs[user].players.first(where: { $0.id == id }),
              (market?.contracts[id]?.years ?? 0) > 0 else { throw TradeError.ownership }
        let otherCalls = availableTradeCalls.filter { !$0.wanted.players.contains(id) }
        var options: [(Double,TradeProposal)] = []
        for buyer in clubs.indices where buyer != user {
            let wanted = TradeAssets(players: [id])
            let ceiling = try tradeValue(wanted, from: user, for: buyer)
            let reserves = clubs[buyer].depth(at: p.position)
            let replacement = reserves.last
            var base = TradeAssets()
            if clubs[buyer].players.count >= (market?.phase == .season ? 53 : 90), let replacement {
                base.players = [replacement.id]
            }
            let salaryCost = try tradeValue(base, from: buyer, for: buyer)
            let budget = ceiling * 0.95 - salaryCost
            guard budget > 0 else { continue }
            let available = availablePicks(buyer).map { ($0, expectedPickValue($0)) }
            if let pick = available.filter({ $0.1 <= budget }).max(by: { $0.1 < $1.1 }) { base.picks = [pick.0.id] }
            guard !base.empty else { continue }
            var proposal = TradeProposal(id: random.next(), buyer: buyer, seller: user, offered: base, wanted: wanted, year: year, week: week)
            proposal.pricedExtensions = extensionsInTrade(proposal)
            guard let check = try? assess(proposal), check.feasible else { continue }
            let returned = try tradeValue(base, from: buyer, for: user)
            options.append((returned, proposal))
        }
        let best = options.sorted { $0.0 > $1.0 }.prefix(3)
        tradeInbox = best.map { $0.1 } + otherCalls
        market?.appendNews(best.isEmpty ? "No club offered a viable return for \(p.name)." :
                            "\(best.count) club(s) called about \(p.name). Offers are in the trade desk.")
    }

    /// Preserve draft and camp funding for both sides of a spring trade.
    internal func rivalTradePreservesDraftFunding(_ trade: TradeProposal) -> Bool {
        guard let ledger = market, ledger.phase == .freeAgency, let board = draft, !board.order.isEmpty else { return true }
        for (club, partner, sent, received) in [(trade.buyer, trade.seller, trade.offered, trade.wanted),
                                                  (trade.seller, trade.buyer, trade.wanted, trade.offered)] {
            let current = clubs[club]
            let projected = tradeRoster(club, sending: sent, receiving: received, from: partner)
            let previous = remainingDraftSelections(of: club)
            let after = previous.filter { !sent.picks.contains(board.order[$0].id) } +
                board.order.indices.dropFirst(board.cursor).filter { received.picks.contains(board.order[$0].id) }
            let oldRoom = draftPoolRoom(ledger, club: current, holding: previous) + campCutSavings(ledger, club: current)
            let newRoom = draftPoolRoom(ledger, club: projected, holding: after) + campCutSavings(ledger, club: projected)
            if newRoom < min(0, oldRoom) { return false }
        }
        return true
    }

    mutating func runTradeDesk() {
        guard tradeWindowOpen else { tradeInbox = []; return }
        let user = userClub
        let spring = market?.phase == .freeAgency
        if spring {
            guard draft?.order.isEmpty == false else { return }
        } else { tradeInbox = [] }
        let first = (year + week * 5) % clubs.count
        let needs = clubs.indices.filter { $0 != user }.compactMap { rivalTradeNeed(for: $0) }
            .sorted { a, b in
                if a.priority != b.priority { return a.priority > b.priority }
                return (a.club + clubs.count - first) % clubs.count < (b.club + clubs.count - first) % clubs.count
            }
        var committed = Set<Int>()
        if spring, let user { committed.insert(user) }
        func pursue(_ need: RivalTradeNeed) {
            guard !committed.contains(need.club), var proposal = rivalOffer(for: need, excluding: committed) else { return }
            proposal.id = random.next()
            committed.insert(proposal.buyer)
            committed.insert(proposal.seller)
            if proposal.seller == user {
                proposal.pricedExtensions = extensionsInTrade(proposal)
                tradeInbox?.append(proposal)
            } else { transferAssets(proposal) }
        }
        for need in needs.prefix(spring ? needs.count : 8) {
            pursue(need)
            if !spring && committed.count >= 6 { break }
        }
        if spring {
            // Once starting needs have been reviewed, consider late-pick deals for clubs still short of a reserve.
            let rotation = clubs.indices.map { ($0 + first) % clubs.count }
            for id in rotation where !committed.contains(id) {
                if let need = rivalSpringReserveNeed(for: id) { pursue(need) }
            }
        }
    }
}
