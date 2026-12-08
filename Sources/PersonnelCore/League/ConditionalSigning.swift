import Foundation

/// The roster and outstanding guarantees that will exist if this offer wins.
struct SigningOpening {
    let club: GameClub
    var releaseCharges: [Int] = []
    var released: Athlete?

    func capExpense(in ledger: LeagueMarket, year: Int) -> Int {
        let guarantee = releaseCharges.indices.contains(year) ? releaseCharges[year] : 0
        return guarantee + (released.map { ledger.bonusDifferenceOnDeparture(for: $0.id, year: year) } ?? 0)
    }
}

struct ContractSeason: Identifiable {
    let year, salary, room, guaranteeAfterSeason: Int
    var id: Int { year }
    var roomLabel: String { room < 0 ? "Short " + contractDollars(-room) : contractDollars(room) }
}

func contractDollars(_ thousands: Int) -> String {
    "$" + (Decimal(thousands) * 1_000).formatted(.number.locale(Locale(identifier: "en_US")))
}

struct ContractOutlook {
    let seasons: [ContractSeason]
    let needsRosterSpot: Bool
    var remainingSalaryWeeks: Int?
    var fitsCap: Bool { seasons.allSatisfy { $0.room >= 0 } }
    var partialPaySummary: String? {
        guard let weeks = remainingSalaryWeeks, let first = seasons.first else { return nil }
        let cash = contractDollars(first.salary)
        if weeks == 0 {
            if seasons.count == 1, first.salary == 0 { return "Postseason · $0 payable to the player" }
            let future = seasons.dropFirst().first.map { " · Next season \(contractDollars($0.salary))" } ?? ""
            return "Postseason signing pay \(cash)" + future
        }
        return "\(cash) this season · \(weeks) salary \(weeks == 1 ? "week" : "weeks")"
    }
}

struct ReleaseTerms: Codable, Equatable {
    let current: Deal
    let extensionDeal: Deal?
    let remainingBonus: Int?

    static func == (lhs: Self, rhs: Self) -> Bool {
        // Weekly pay changes the balance of an agreed contract while a claim or offer is pending.
        lhs.extensionDeal == rhs.extensionDeal && lhs.remainingBonus == rhs.remainingBonus && (lhs.current.matchesSigning(rhs.current)
            || rhs.current.matchesSigning(lhs.current) || lhs.current.atSigning == rhs.current.atSigning)
    }

    init?(_ player: Int?, ledger: LeagueMarket) {
        guard let player, let current = ledger.contracts[player] else { return nil }
        self.current = current
        extensionDeal = ledger.extensions[player]
        remainingBonus = ledger.bonusProration?[player]?.remaining
    }
}

public struct ReleaseOption: Identifiable {
    public let player: Athlete
    public let rank, healthyAfter: Int
    public let charges: [Int]
    public let overall: String
    public var id: Int { player.id }
    public var label: String { "\(player.position.rawValue)\(rank) · \(player.name) · \(overall)" }
    public var summary: String {
        let guarantee = String(format: "$%.2fM", Double(charges.reduce(0, +)) / 1_000)
        return "\(guarantee) still guaranteed. \(healthyAfter) healthy at \(player.position.rawValue) after the move."
    }
}

extension Career {
    func contractOutlook(for player: Athlete, club id: Int, deal: Deal, extending: Bool, releasing: Int? = nil) throws -> ContractOutlook {
        guard var ledger = market, clubs.indices.contains(id) else { throw DealError.notEligible }
        if !extending, let term = initialRookieTerm(for: player, club: id), deal.years != term { throw DealError.rookieTerm }
        let club = clubs[id]
        let needsSpot = !extending && releasing == nil && club.players.count >= (ledger.phase == .season ? 53 : 90)
        var offset = 0
        let room: [Int]
        if extending {
            guard let current = ledger.contracts[player.id], ledger.canExtend(player.id) else { throw DealError.notEligible }
            if (ledger.phase == .retention && ledger.taggedPlayers?[id] == player.id) || ledger.isHoldingOut(player.id) {
                ledger.contracts[player.id] = nil
            } else { offset = current.years }
            room = (0..<deal.years).map { signingRoom(ledger, club: club, signing: player.position, offset: offset + $0) }
        } else {
            guard ledger.freeAgents.contains(where: { $0.id == player.id }) else { throw DealError.notEligible }
            // A full club can price the offer before it chooses the player who would leave.
            let opening = needsSpot ? SigningOpening(club: club) : try signingOpening(in: ledger, club: club, for: player, releasing: releasing)
            room = offerRoom(in: ledger, opening: opening, position: player.position, years: deal.years)
        }
        let payable = extending ? deal : try deal.starting(in: regularSigningWeek, guaranteeIsCash: true)
        var guarantee = payable.guaranteed
        let start = personnelYear + offset
        let seasons = payable.salaries.enumerated().map { index, salary in
            guarantee = max(0, guarantee - salary)
            return ContractSeason(year: start + index, salary: salary, room: room[index] - salary, guaranteeAfterSeason: guarantee)
        }
        return ContractOutlook(seasons: seasons, needsRosterSpot: needsSpot,
                               remainingSalaryWeeks: payable.activeSalary.map { max(0, 19 - $0.firstWeek) })
    }

    func signingOpening(in ledger: LeagueMarket, club: GameClub, for incoming: Athlete, releasing id: Int?) throws -> SigningOpening {
        let limit = ledger.phase == .season ? 53 : 90
        var remaining = club
        var charges: [Int] = []
        var released: Athlete?
        if let id {
            guard let index = remaining.players.firstIndex(where: { $0.id == id }),
                  ledger.contracts[id] != nil else { throw DealError.replacementUnavailable }
            let outgoing = remaining.players.remove(at: index)
            released = outgoing
            if outgoing.weeksOut == 0 && (outgoing.position != incoming.position || incoming.weeksOut > 0) {
                let healthy = remaining.players.filter { $0.position == outgoing.position && $0.weeksOut == 0 }.count
                guard healthy >= outgoing.position.startingJobs(in: club.plan) else { throw DealError.replacementUnavailable }
            }
            charges = ledger.releaseCharges(for: id)
        }
        guard remaining.players.count < limit else { throw DealError.fullRoster }
        return SigningOpening(club: remaining, releaseCharges: charges, released: released)
    }

    func offerRoom(in ledger: LeagueMarket, opening: SigningOpening, position: Position, years: Int) -> [Int] {
        (0..<years).map { year in
            signingRoom(ledger, club: opening.club, signing: position, offset: year)
                - opening.capExpense(in: ledger, year: year)
        }
    }

    public func releaseOptions(for incoming: Athlete, club id: Int) -> [ReleaseOption] {
        guard let ledger = market else { return [] }
        let club = clubs[id]
        let positions = [incoming.position] + Position.allCases.filter { $0 != incoming.position }
        return positions.flatMap { position in
            club.depth(at: position).enumerated().reversed().compactMap { rank, player -> ReleaseOption? in
                guard let opening = try? signingOpening(in: ledger, club: club, for: incoming, releasing: player.id) else { return nil }
                let remaining = opening.club.players.filter { $0.position == position && $0.weeksOut == 0 }.count
                return ReleaseOption(player: player, rank: rank + 1, healthyAfter: remaining + (incoming.position == position && incoming.weeksOut == 0 ? 1 : 0),
                                     charges: opening.releaseCharges, overall: marketLine(for: player, observer: id).overall)
            }
        }
    }

    func canReleaseReserve(_ player: Athlete, club: GameClub, ledger: LeagueMarket) -> Bool {
        guard let contract = ledger.contracts[player.id], contract.years > 0, ledger.extensions[player.id] == nil else { return false }
        if let pick = draftArchive?[player.id], pick.teamID == club.id, (pick.draftSlot ?? Int.max) <= 64,
           let draftYear = pick.selectionProjection?.year, draftYear >= year - 1 { return false }
        if let signed = ledger.signings?[player.id], signed.club == club.id, contract.matchesSigning(signed.terms),
           signed.year == year || (signed.year == year - 1 && signed.week > 22) { return false }
        return true
    }

    func expendableReserve(at pos: Position, healthy: [Athlete], seats: Int, club: GameClub, ledger: LeagueMarket) -> Athlete? {
        let reserves = pos == .k || pos == .p ? healthy : Array(healthy.dropFirst(seats))
        let expendable = reserves.filter { canReleaseReserve($0, club: club, ledger: ledger) }
        // The club weighs each reserve by its staff's read, built on the film and practice it has of him.
        let retention = Dictionary(uniqueKeysWithValues: expendable.map { player -> (Int, Double) in
            let contract = ledger.contracts[player.id]!
            let savings = ledger.releaseSavings(for: player.id)
            let yearsToDevelop = player.age <= 25 ? min(3, contract.years - 1) : 0
            return (player.id, Double(staffGrade(of: player, for: club.id) + yearsToDevelop)
                - min(4, 4 * Double(savings) / Double(pos.starterSalary)))
        })
        return expendable.min { a, b in
            let left = retention[a.id]!, right = retention[b.id]!
            return left == right ? a.id < b.id : left < right
        }
    }

    /// Keep every healthy starter and the same draft, contract and extension protections as a positional search.
    func surplusReserve(covering position: Position, club: GameClub, ledger: LeagueMarket) -> Athlete? {
        let spares = Position.allCases.filter { $0 != position }.compactMap { other -> Athlete? in
            let active = club.depth(at: other).filter { $0.weeksOut == 0 }
            let backups = active.dropFirst(other.startingJobs(in: club.plan))
            return expendableReserve(at: other, healthy: Array(backups), seats: 0, club: club, ledger: ledger)
        }
        let reads = Dictionary(uniqueKeysWithValues: spares.map { ($0.id, staffGrade(of: $0, for: club.id)) })
        return spares.min {
            let left = reads[$0.id]!, right = reads[$1.id]!
            return left == right ? $0.id < $1.id : left < right
        }
    }

    /// The club roster review has not yet run this week.
    private var upgradeReviewOpen: Bool {
        guard let ledger = market, ledger.phase == .season else { return false }
        return ledger.lastUpgradeReviewYear != year || ledger.lastUpgradeReviewWeek != week
    }

    /// Every club looks over its whole roster at four regular-season checkpoints.
    var scheduledUpgradeReview: Bool { upgradeReviewOpen && [1, 5, 9, 13].contains(week) }

    /// A club that is playing a stand-in because a starter will miss more than the coming game looks for a replacement
    /// at that position every week it still has games to play, late in the season and in the playoffs included (#240).
    var lostStarterReviews: [Int: Set<Position>] {
        guard upgradeReviewOpen else { return [:] }
        var reviews: [Int: Set<Position>] = [:]
        for club in clubs where club.id != userClub {
            if week > 18 && !schedule.contains(where: { $0.week == week && !$0.played && ($0.home == club.id || $0.away == club.id) }) { continue }
            let reserved = market?.reserves?.injured[club.id]?.filter { $0.weeksOut >= 2 } ?? []
            let lost = Position.allCases.filter { position in
                let seats = position.startingJobs(in: club.plan), depth = club.depth(at: position)
                if depth.prefix(seats).contains(where: { $0.weeksOut >= 2 }) { return true }
                // A starter moved to injured reserve is as lost as one still on the roster (#570). He was a starter
                // if the staff reads him above a man now holding one of the starting seats.
                let absent = reserved.filter { $0.position == position }
                guard !absent.isEmpty else { return false }
                let standIns = depth.filter { $0.weeksOut == 0 }.prefix(seats).map { staffGrade(of: $0, for: club.id) }
                guard standIns.count == seats, let weakest = standIns.min() else { return true }
                return absent.contains { staffGrade(of: $0, for: club.id) > weakest }
            }
            if !lost.isEmpty { reviews[club.id] = Set(lost) }
        }
        return reviews
    }

    var dueForUpgradeReview: Bool { scheduledUpgradeReview || !lostStarterReviews.isEmpty }

    /// Ranked choices a club keeps for its one in-season upgrade.
    static let upgradeChoices = 3

    /// Estimate field-goal accuracy from the club's scouting read.
    private func scoutedFieldGoalAccuracy(_ kicker: Athlete, for club: Int) -> Double {
        var scouted = kicker
        scouted.skills = staffSkills(of: kicker, for: club)
        let kicks = Placekicking(scouted)
        return (kicks.accuracy(from: 35) + kicks.accuracy(from: 45) + kicks.accuracy(from: 55)) / 3
    }

    /// At four regular-season checkpoints, a club can pursue one clear upgrade. In other weeks a club that has lost a
    /// starter reviews only that position. Compare the actual starter, reserve, contract and cap before a bid goes to the agent.
    /// A club with an open roster spot can fill it without a release, or still release a reserve to fund the move (#317).
    func rivalReplacementSearches(in ledger: LeagueMarket, priority: [Athlete], user: Int?) throws -> [RivalMarketSearch] {
        let available = Dictionary(grouping: priority.filter { $0.weeksOut == 0 }, by: \.position)
        let scheduled = scheduledUpgradeReview
        let missingStarters = lostStarterReviews
        let scope: [Int: Set<Position>]? = scheduled ? nil : missingStarters
        typealias RankedOffer = (score: Double, order: Int, position: Position, offer: MarketOffer)
        // A club does not call a player it cut since spring an upgrade over the roster it kept (#308).
        let releasedBy = ledger.activeReleasesSinceSpring(clubs: clubs)
        let film = Dictionary(uniqueKeysWithValues: available.values.joined().lazy.map { player in
            (player.id, proScoutingFilm(for: player))
        })
        var searches: [RivalMarketSearch] = []
        for club in clubs where club.id != user && club.players.count <= 53 && (scope == nil || scope?[club.id] != nil) {
            // A trade offer already promised this roster and its cap room to another club.
            if tradeInbox?.contains(where: { $0.buyer == club.id && $0.seller == user && $0.reason != nil }) == true { continue }
            var evaluations: [Int: Valuation] = [:]
            func currentAssessment(_ player: Athlete) -> Valuation {
                if let existing = evaluations[player.id] { return existing }
                let value = evaluation(of: player, for: club.id)
                evaluations[player.id] = value
                return value
            }
            let spares = surplusForStartingUpgrade(club: club, ledger: ledger, assessment: currentAssessment)
            // Give an optional kicking improvement room to compete after the club has healthy starters.
            let reviewKicker = scheduled && missingStarters[club.id]?.contains(where: { $0 != .k }) != true
                && !Position.allCases.contains { position in
                    position != .k && club.depth(at: position).filter { $0.weeksOut == 0 }.count < position.startingJobs(in: club.plan)
                }
            var options: [RankedOffer] = []
            for pos in Position.allCases where scope?[club.id]?.contains(pos) ?? true {
                let healthy = club.depth(at: pos).filter { $0.weeksOut == 0 }
                let seats = pos.startingJobs(in: club.plan)
                // The club's own starters get the staff read built on the film and practice it has of them.
                let incumbent = weakestStarterRead(club, at: pos, ledger: ledger) ?? 50
                // Each club ranks and screens the free agents by its own scouting read, never their true overalls.
                let reads = (available[pos] ?? []).filter { releasedBy[$0.id] != club.id }
                    .map { (player: $0, read: overallRead(of: $0, by: club.id, film: film[$0.id])) }
                let pool = reads.filter { $0.read + 8 >= incumbent + 6 }
                    .sorted { $0.read == $1.read ? $0.player.id < $1.player.id : $0.read > $1.read }.map(\.player)
                guard let first = pool.first else { continue }
                let same = expendableReserve(at: pos, healthy: healthy, seats: seats, club: club, ledger: ledger)
                let positionalSavings = same.map { ledger.releaseSavings(for: $0.id) } ?? 0
                // `nil` is the club's open roster spot, filled without a release.
                var exits: [UpgradeReserve?] = club.players.count < 53 ? [nil] : []
                exits += same.map { [UpgradeReserve(player: $0, savings: positionalSavings, cost: 0, samePositionCost: 0)] } ?? []
                exits += spares.filter { $0.savings > positionalSavings }.map { Optional($0) }
                guard !exits.isEmpty else { continue }
                let incumbentKicker = reviewKicker && pos == .k ? healthy.first : nil
                let kickingGain: [Int: Double]
                if let incumbentKicker {
                    let accuracy = scoutedFieldGoalAccuracy(incumbentKicker, for: club.id)
                    kickingGain = Dictionary(uniqueKeysWithValues: pool.map {
                        ($0.id, scoutedFieldGoalAccuracy($0, for: club.id) - accuracy)
                    })
                } else {
                    kickingGain = [:]
                }
                // A move in another room also has to improve on an available teammate who could take this job.
                let internalCandidates = healthy.map { currentAssessment($0).projectedGrade }.sorted(by: >)
                let internalStarter = internalCandidates.count >= seats ? internalCandidates[seats - 1] : Double(incumbent)
                var fundedAtPosition = Set<Int>()
                var needsConversion: [RankedOffer] = []
                let firstOption = options.count
                for exit in exits {
                    let outgoing = exit?.player
                    guard let opening = try? signingOpening(in: ledger, club: club, for: first, releasing: outgoing?.id) else { continue }
                    let payableRoom = offerRoom(in: ledger, opening: opening, position: pos, years: RookieScale.undraftedYears)
                    let funds = annualOfferRoom(payableRoom)
                    let canConsiderConversion = outgoing == nil && week <= 18 && missingStarters[club.id]?.contains(pos) == true
                    guard funds[0] >= LeagueMarket.minimumSalary || canConsiderConversion else { continue }
                    let standardExit = outgoing == nil || outgoing?.id == same?.id
                    let inHouse = standardExit ? Double(incumbent) : max(Double(incumbent), internalStarter)
                    let cost = exit.map { $0.player.position == pos ? $0.samePositionCost : $0.cost } ?? 0
                    var adjustedIncumbent = inHouse + cost / sqrt(Double(pos.starterSalary) / 14_500)
                    if !standardExit, let outgoing, outgoing.position == pos {
                        adjustedIncumbent = max(adjustedIncumbent, currentAssessment(outgoing).projectedGrade)
                    }
                    let requiredRole = standardExit ? 0.6 : 0.8
                    for player in pool where !fundedAtPosition.contains(player.id) {
                        // A receiving forecast includes the rest of the offense. Other positions price the
                        // same job when the roster opening comes from a different position.
                        let recalculate = outgoing?.position == pos || pos == .wr || pos == .te
                        let value = recalculate ? evaluation(of: player, for: club.id, releasing: outgoing?.id) : currentAssessment(player)
                        guard value.projectedGrade >= adjustedIncumbent + 6, value.expectedRole >= requiredRole else { continue }
                        let salary = min(funds[0], value.estimate)
                        let personal = agentEvaluation(of: player, for: club.id, releasing: outgoing?.id)
                        let initial: Deal
                        let funding: [Int]
                        var convertsSalary = false
                        if let rookie = value.undraftedOffer {
                            initial = rookie
                            funding = funds
                        } else if salary >= LeagueMarket.minimumSalary,
                                  let maximum = try? Deal(annual: salary, years: 1, guaranteed: salary, shape: .even),
                                  Evaluation.appeal(of: maximum, to: player, club: opening.club, value: personal)
                                    >= ledger.acceptanceTarget(for: personal) {
                            initial = try Deal(annual: salary, years: 1, guaranteed: salary / 2, shape: .even)
                            funding = [funds[0]]
                        } else if canConsiderConversion,
                                  let terms = RivalMarketSearch.restructureTerms(maximum: value.estimate, room: funds[0],
                                      guaranteePercent: 100, player: player, club: opening.club, value: personal, market: ledger),
                                  let payable = try? terms.starting(in: regularSigningWeek, guaranteeIsCash: false),
                                  rivalSalaryConversion(for: club, signing: pos, shortfall: payable.current - payableRoom[0],
                                                        ledger: ledger) != nil {
                            initial = terms
                            funding = [terms.originalAnnual]
                            convertsSalary = true
                        } else { continue }
                        let proposal = RivalMarketSearch.startingOffer(initial, player: player, club: opening.club,
                            gradeOfIncumbent: adjustedIncumbent, value: value, agent: personal, funding: funding, market: ledger)
                        guard proposal.priority > 0 else { continue }
                        // An ordinary funded kicker bid keeps its projected scoring gain.
                        let gain = kickingGain[player.id] ?? 0
                        let kickingPoints = outgoing?.id == incumbentKicker?.id && gain >= 0.04 ? 6 * gain : 0
                        let score = proposal.priority + kickingPoints
                        let offer = MarketOffer(playerID: player.id, clubID: club.id, deal: proposal.deal, releasing: outgoing?.id,
                                                releaseTerms: ReleaseTerms(outgoing?.id, ledger: ledger), negotiationNote: proposal.note,
                                                mayRestructure: convertsSalary ? true : nil)
                        if convertsSalary {
                            needsConversion.append((score, firstOption + needsConversion.count, pos, offer))
                        } else {
                            if standardExit { fundedAtPosition.insert(player.id) }
                            options.append((score, options.count, pos, offer))
                        }
                    }
                }
                // Use a retained starter's salary only if this vacancy has no funded replacement.
                if options.count == firstOption { options += needsConversion }
            }
            // The club still makes one upgrade. It ranks every acceptable proposal, keeps each player's best one,
            // and turns to the next of its top choices when an earlier one is unaffordable or signs elsewhere.
            let ranked = options.sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                if a.offer.playerID != b.offer.playerID { return a.offer.playerID < b.offer.playerID }
                return a.order < b.order
            }
            var listed = Set<Int>()
            let choices = ranked.filter { listed.insert($0.offer.playerID).inserted }.prefix(Self.upgradeChoices)
            if let first = choices.first {
                searches.append(RivalMarketSearch(club: club.id, position: first.position, candidates: choices.map(\.offer), openings: 1))
            }
        }
        return searches
    }
}
