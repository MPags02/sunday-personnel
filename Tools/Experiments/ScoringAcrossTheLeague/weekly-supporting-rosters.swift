

private enum WeeklySupportingGroup: Int {
    case line = 1
    case runningBacks = 2
    case defenseAndSpecialTeams = 4
    case staff = 8
    case wideReceivers = 16
    case tightEnds = 32

    static func rosterGroup(for position: Position) -> Self? {
        switch position {
        case .qb: return nil
        case .ot, .og, .c: return .line
        case .rb: return .runningBacks
        case .wr: return .wideReceivers
        case .te: return .tightEnds
        case .edge, .dt, .lb, .cb, .s, .k, .p: return .defenseAndSpecialTeams
        }
    }
}

private func supportingClub(current: GameClub, previous: GameClub, mask: Int) -> GameClub {
    func takesEarlier(_ group: WeeklySupportingGroup) -> Bool { mask & group.rawValue != 0 }
    let templateIsEarlier = takesEarlier(.defenseAndSpecialTeams)
    var assembled = templateIsEarlier ? previous : current
    for position in Position.allCases {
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
    if mask == 63 { precondition(assembled == exchangingQuarterbacks(on: previous, from: current)) }
    return assembled
}

private struct SupportingGame: Encodable {
    let result: ReplayOffenseFixture
    let dropbacks, pressuredDropbacks, sacks: Int

    init(_ final: GameRecord, fixture: ScoringFixture, club: Int) {
        let passing = final.events.filter { $0.offenseID == club && $0.pass != nil && $0.spike != true }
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

    let arms = try ScoringRelease.allCases.flatMap { anchor in
        try (0..<64).map { mask in
            var games: [SupportingGame] = []
            var omitted: [Int] = []
            for pair in pairs {
                let fixture = pair.fixture
                let original = pair.input(anchor)
                let atHome = selection.club == fixture.home
                let current = atHome ? pair.latest.home : pair.latest.away
                let previous = atHome ? pair.earlier.home : pair.earlier.away
                let selected = supportingClub(current: current, previous: previous, mask: mask)
                let opponent = atHome ? original.away : original.home
                let selectedIDs = Set(selected.players.map(\.id))
                let exactControl = engine == .latest && anchor == .latest && mask == 0
                guard selectedIDs.count == selected.players.count, selectedIDs.isDisjoint(with: opponent.players.map(\.id)) else {
                    precondition(!exactControl, "An original fixture contains a duplicate player")
                    omitted.append(fixture.id)
                    continue
                }
                var match = try FootballGame(home: atHome ? selected : opponent, away: atHome ? opponent : selected, seed: original.seed)
                let final = match.finish()
                precondition(final.final && final.homeID == fixture.home && final.awayID == fixture.away)
                if exactControl { precondition(ScoringFinal(final) == original.observed, "Later original score differed") }
                games.append(SupportingGame(final, fixture: fixture, club: selection.club))
            }
            return SupportingArm(anchor: anchor, mask: mask, games: games, omittedFixtures: omitted)
        }
    }
    return SupportingComparison(selection: selection, engine: engine, arms: arms)
}
