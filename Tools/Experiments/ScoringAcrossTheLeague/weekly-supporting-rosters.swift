

private enum WeeklySupportingGroup: Int {
    case line = 1
    case runningBacks = 2
    case defenseAndSpecialTeams = 4
    case staff = 8
    case receiverMembership = 16
    case tightEnds = 32
    case receiverRatings = 64
    case receiverHealth = 128
    case receiverOrder = 256

    static func rosterGroup(for position: Position) -> Self? {
        switch position {
        case .qb, .wr: return nil
        case .ot, .og, .c: return .line
        case .rb: return .runningBacks
        case .te: return .tightEnds
        case .edge, .dt, .lb, .cb, .s, .k, .p: return .defenseAndSpecialTeams
        }
    }
}

private let receiverSources = WeeklySupportingGroup.receiverMembership.rawValue
    | WeeklySupportingGroup.receiverRatings.rawValue | WeeklySupportingGroup.receiverHealth.rawValue
    | WeeklySupportingGroup.receiverOrder.rawValue

private struct ReceiverDepthInputs {
    let current, previous: [Athlete]
    let currentByID, previousByID: [Int: Athlete]
    let shared: Set<Int>

    init(current: GameClub, previous: GameClub) {
        let later = current.depth(at: .wr)
        let earlier = previous.depth(at: .wr)
        let earlierByID = Dictionary(uniqueKeysWithValues: earlier.map { ($0.id, $0) })
        self.current = later
        self.previous = earlier
        currentByID = Dictionary(uniqueKeysWithValues: later.map { ($0.id, $0) })
        previousByID = earlierByID
        shared = Set(later.compactMap { now in
            guard let before = earlierByID[now.id], now.name == before.name, now.age == before.age else { return nil }
            return now.id
        })
    }

    func depth(mask: Int) -> [Athlete] {
        func takesEarlier(_ input: WeeklySupportingGroup) -> Bool { mask & input.rawValue != 0 }
        let members = takesEarlier(.receiverMembership) ? previous : current
        let order = takesEarlier(.receiverOrder) ? previous : current
        let talent = takesEarlier(.receiverRatings) ? previousByID : currentByID
        let health = takesEarlier(.receiverHealth) ? previousByID : currentByID
        var sharedOrder = order.filter { shared.contains($0.id) }[...]
        let result = members.map { member in
            guard shared.contains(member.id) else { return member }
            let identity = sharedOrder.popFirst()!
            var chosen = talent[identity.id]!
            chosen.weeksOut = health[identity.id]!.weeksOut
            return chosen
        }
        precondition(sharedOrder.isEmpty)
        if mask & receiverSources == 0 { precondition(result == current) }
        if mask & receiverSources == receiverSources { precondition(result == previous) }
        return result
    }
}

private func supportingClub(current: GameClub, previous: GameClub, receivers: [Athlete], mask: Int) -> GameClub {
    func takesEarlier(_ group: WeeklySupportingGroup) -> Bool { mask & group.rawValue != 0 }
    let templateIsEarlier = takesEarlier(.defenseAndSpecialTeams)
    var assembled = templateIsEarlier ? previous : current
    for position in Position.allCases {
        if position == .wr {
            assembled = exchangingDepth(at: position, on: assembled, with: receivers)
            precondition(assembled.depth(at: .wr) == receivers)
            continue
        }
        let fromEarlier = WeeklySupportingGroup.rosterGroup(for: position).map(takesEarlier) ?? false
        let donor = fromEarlier ? previous : current
        if fromEarlier != templateIsEarlier {
            assembled = exchangingDepth(at: position, on: assembled, from: donor)
        }
        precondition(assembled.depth(at: position) == donor.depth(at: position))
    }
    let sourceOfPlan = takesEarlier(.staff) ? previous : current
    assembled.plan = sourceOfPlan.plan
    assembled.kickReturnerID = sourceOfPlan.kickReturnerID
    assembled.puntReturnerID = sourceOfPlan.puntReturnerID
    if mask == 0 { precondition(assembled == current) }
    if mask == 511 { precondition(assembled == exchangingQuarterbacks(on: previous, from: current)) }
    return assembled
}

private struct ReceiverUsage: Encodable {
    let rostered, healthy, topThreeHealthyGradeSum: Int
    let firstReads, targets, chartedTargets, openTargets, pressuredTargets: Int
    let catches, yards, touchdowns: Int

    init(on club: GameClub, passing: [PlayEvent], final: GameRecord) {
        let receivers = club.depth(at: .wr)
        let receiverIDs = Set(receivers.map(\.id))
        let available = receivers.filter { $0.weeksOut == 0 }
        rostered = receivers.count
        healthy = available.count
        topThreeHealthyGradeSum = available.prefix(3).reduce(0) { $0 + $1.grade }
        firstReads = passing.filter { $0.firstReadID.map(receiverIDs.contains) == true }.count
        let thrown = passing.filter {
            ($0.kind == .completion || $0.kind == .incompletion || $0.kind == .interception)
                && $0.targetID.map(receiverIDs.contains) == true
        }
        targets = thrown.count
        chartedTargets = thrown.filter { $0.pass?.targetOpen != nil }.count
        openTargets = thrown.filter { $0.pass?.targetOpen == true }.count
        pressuredTargets = thrown.filter { $0.pass?.pressured == true }.count
        let lines = receivers.compactMap { final.players[$0.id] }
        catches = lines.reduce(0) { $0 + $1.catches }
        yards = lines.reduce(0) { $0 + $1.receivingYards }
        touchdowns = lines.reduce(0) { $0 + $1.receivingTD }
    }
}

private struct SupportingGame: Encodable {
    let result: ReplayOffenseFixture
    let dropbacks, pressuredDropbacks, sacks: Int
    let receivers: ReceiverUsage

    init(_ final: GameRecord, fixture: ScoringFixture, selected: GameClub) {
        let club = selected.id
        let passing = final.events.filter { $0.offenseID == club && $0.pass != nil && $0.spike != true }
        receivers = ReceiverUsage(on: selected, passing: passing, final: final)
        dropbacks = passing.count
        pressuredDropbacks = passing.filter { $0.pass?.pressured == true }.count
        sacks = passing.filter { $0.kind == .sack }.count
        var sample = UnitArm()
        sample.record(final, club: club)
        let opponent = fixture.home == club ? fixture.away : fixture.home
        result = ReplayOffenseFixture(id: fixture.id, opponent: opponent,
                                      pointsAllowed: ScoringFinal(final).points(for: opponent, in: fixture), team: sample)
    }
}

private struct SupportingArm: Encodable {
    let anchor: ScoringRelease
    let mask: Int
    let games: [SupportingGame]
    let omittedFixtures: [Int]
}

struct SupportingComparison: Encodable {
    let selection: FrozenRosterSelection
    let engine: ScoringRelease
    private let arms: [SupportingArm]

    fileprivate init(selection: FrozenRosterSelection, engine: ScoringRelease, arms: [SupportingArm]) {
        self.selection = selection
        self.engine = engine
        self.arms = arms
    }
}

func replaySupportingScoring(_ earlier: WeeklyScoringSeason, _ latest: WeeklyScoringSeason,
                            engine: ScoringRelease) throws -> SupportingComparison {
    let selection = earlier.selection
    precondition(selection.seed == latest.selection.seed && selection.club == latest.selection.club
                 && selection.job == latest.selection.job)
    precondition(earlier.fixtures.count == 17 && earlier.fixtures.map(\.fixture) == latest.fixtures.map(\.fixture))
    let pairs = zip(earlier.fixtures, latest.fixtures).map { WeeklyFixturePair(earlier: $0, latest: $1) }

    if engine == .earlier {
        for pair in pairs {
            let input = pair.earlier
            var match = try FootballGame(home: input.home, away: input.away, seed: input.seed)
            precondition(ScoringFinal(match.finish()) == input.observed, "Earlier original score differed")
        }
    }

    let receivers = pairs.map { pair in
        let atHome = selection.club == pair.fixture.home
        return ReceiverDepthInputs(current: atHome ? pair.latest.home : pair.latest.away,
                                   previous: atHome ? pair.earlier.home : pair.earlier.away)
    }
    let receiverMasks = (0..<512).filter { $0 & ~receiverSources == 0 }
    let receiverDepth = receivers.map { input in
        Dictionary(uniqueKeysWithValues: receiverMasks.map { ($0, input.depth(mask: $0)) })
    }
    let arms = try ScoringRelease.allCases.flatMap { anchor in
        var cached: [Int: [Int: [(setup: GameClub, game: SupportingGame)]]] = [:]
        return try (0..<512).map { mask in
            let supportingMask = mask & ~receiverSources
            var games: [SupportingGame] = []
            var omitted: [Int] = []
            for (index, pair) in pairs.enumerated() {
                let fixture = pair.fixture
                let original = pair.input(anchor)
                let atHome = selection.club == fixture.home
                let current = atHome ? pair.latest.home : pair.latest.away
                let previous = atHome ? pair.earlier.home : pair.earlier.away
                let selected = supportingClub(current: current, previous: previous,
                                              receivers: receiverDepth[index][mask & receiverSources]!, mask: mask)
                let opponent = atHome ? original.away : original.home
                let selectedIDs = Set(selected.players.map(\.id))
                let exactControl = engine == .latest && anchor == .latest && mask == 0
                guard selectedIDs.count == selected.players.count, selectedIDs.isDisjoint(with: opponent.players.map(\.id)) else {
                    precondition(!exactControl, "An original fixture contains a duplicate player")
                    omitted.append(fixture.id)
                    continue
                }
                // Two injury/rating/order switches can yield the very same kickoff team in a week.
                if let prior = cached[supportingMask]?[fixture.id]?.first(where: { $0.setup == selected }) {
                    precondition(!exactControl) // The all-later arm is always first.
                    games.append(prior.game)
                    continue
                }
                var match = try FootballGame(home: atHome ? selected : opponent, away: atHome ? opponent : selected, seed: original.seed)
                let final = match.finish()
                precondition(final.final && final.homeID == fixture.home && final.awayID == fixture.away)
                if exactControl { precondition(ScoringFinal(final) == original.observed, "Later original score differed") }
                let outcome = SupportingGame(final, fixture: fixture, selected: selected)
                cached[supportingMask, default: [:]][fixture.id, default: []].append((selected, outcome))
                games.append(outcome)
            }
            return SupportingArm(anchor: anchor, mask: mask, games: games, omittedFixtures: omitted)
        }
    }
    return SupportingComparison(selection: selection, engine: engine, arms: arms)
}
