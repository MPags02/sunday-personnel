private struct AcquiredReceiver: Encodable {
    let id: Int
    let name: String
    let week: Int

    static func forClub(_ selection: FrozenRosterSelection) -> Self? {
        switch selection.seed {
        case 814355: return .init(id: 2013, name: "Kwame Nelson", week: 4)
        case 815140: return .init(id: 1411, name: "Edgar Morales", week: 6)
        case 913256: return .init(id: 2411, name: "Charles Foster", week: 4)
        case 914198: return nil
        default: fatalError("Unreviewed receiver acquisition for seed \(selection.seed)")
        }
    }

    func matches(_ player: Athlete) -> Bool { player.id == id && player.name == name }
}

private struct AcquisitionSwap: Encodable {
    let insertedID, replacedID: Int
    let insertedGrade, replacedGrade: Int
    let earlierHealthyRank, laterHealthyRank: Int
}

private struct AcquisitionDepth {
    let club: GameClub
    let swap: AcquisitionSwap?
}

private func insertingAvailableReceiver(_ acquisition: AcquiredReceiver?, later: GameClub,
                                        earlier: GameClub, week: Int) -> AcquisitionDepth? {
    let unchanged = AcquisitionDepth(club: later, swap: nil)
    guard let acquisition, week >= acquisition.week else { return unchanged }
    let donorDepth = earlier.depth(at: .wr).filter { $0.weeksOut == 0 }
    guard let rank = donorDepth.firstIndex(where: acquisition.matches) else { return unchanged }

    let slots = later.players.indices.filter { index in
        later.players[index].position == .wr && later.players[index].weeksOut == 0
    }
    guard !slots.isEmpty else { return nil }
    let slotRank = min(rank, slots.count - 1)
    let slot = slots[slotRank]
    let incumbent = later.players[slot]
    let incoming = donorDepth[rank]
    precondition(incumbent.id != incoming.id)
    var revised = later
    revised.players[slot] = incoming
    let swap = AcquisitionSwap(insertedID: incoming.id, replacedID: incumbent.id,
                               insertedGrade: incoming.grade, replacedGrade: incumbent.grade,
                               earlierHealthyRank: rank + 1, laterHealthyRank: slotRank + 1)
    return AcquisitionDepth(club: revised, swap: swap)
}

private func containsRosterConflict(_ selected: GameClub, against opponent: GameClub) -> Bool {
    let ids = Set(selected.players.map(\.id))
    return ids.count != selected.players.count || !ids.isDisjoint(with: opponent.players.map(\.id))
}

private struct AcquisitionFixture: Encodable {
    let week, fixture: Int
    var swap: AcquisitionSwap?
    var omitted: [String] = []
    var laterRoster, acquisitionOnly, earlierReceivers: SupportingGame?
}

private struct AcquisitionContext: Encodable {
    let anchor: ScoringRelease
    let games: [AcquisitionFixture]
}

struct AcquisitionComparison: Encodable {
    let selection: FrozenRosterSelection
    let engine: ScoringRelease
    private let acquisition: AcquiredReceiver?
    private let contexts: [AcquisitionContext]

    fileprivate init(selection: FrozenRosterSelection, engine: ScoringRelease,
                     acquisition: AcquiredReceiver?, contexts: [AcquisitionContext]) {
        self.selection = selection
        self.engine = engine
        self.acquisition = acquisition
        self.contexts = contexts
    }
}

func replayReceiverAcquisitions(_ earlier: WeeklyScoringSeason, _ later: WeeklyScoringSeason,
                                engine: ScoringRelease) throws -> AcquisitionComparison {
    let selection = earlier.selection
    precondition(selection.seed == later.selection.seed && selection.club == later.selection.club
                 && selection.job == later.selection.job)
    precondition(earlier.fixtures.count == 17 && earlier.fixtures.map(\.fixture) == later.fixtures.map(\.fixture))
    let pairs = zip(earlier.fixtures, later.fixtures).map { WeeklyFixturePair(earlier: $0, latest: $1) }

    for pair in pairs {
        let actual = pair.input(engine)
        var match = try FootballGame(home: actual.home, away: actual.away, seed: actual.seed)
        precondition(ScoringFinal(match.finish()) == actual.observed)
    }

    let acquisition = AcquiredReceiver.forClub(selection)
    if let acquisition {
        let firstAppearance = earlier.fixtures.first { input in
            let staff = selection.club == input.fixture.home ? input.home : input.away
            return staff.depth(at: .wr).contains(where: acquisition.matches)
        }
        precondition(firstAppearance?.fixture.week == acquisition.week)
        precondition(later.fixtures.allSatisfy { input in
            let staff = selection.club == input.fixture.home ? input.home : input.away
            return !staff.depth(at: .wr).contains(where: acquisition.matches)
        })
    }

    let contexts = try ScoringRelease.allCases.map { anchor in
        let fixtures = try pairs.map { pair in
            let fixture = pair.fixture
            let atHome = selection.club == fixture.home
            let original = pair.input(anchor)
            let rival = atHome ? original.away : original.home
            let current = atHome ? pair.latest.home : pair.latest.away
            let previous = atHome ? pair.earlier.home : pair.earlier.away
            let revised = insertingAvailableReceiver(acquisition, later: current, earlier: previous, week: fixture.week)
            let earlierReceivers = exchangingDepth(at: .wr, on: current, from: previous)
            var result = AcquisitionFixture(week: fixture.week, fixture: fixture.id, swap: revised?.swap)

            func play(_ selected: GameClub, arm: String) throws -> SupportingGame? {
                guard !containsRosterConflict(selected, against: rival) else {
                    result.omitted.append(arm + " roster identity conflict")
                    return nil
                }
                var match = try FootballGame(home: atHome ? selected : rival, away: atHome ? rival : selected, seed: original.seed)
                let final = match.finish()
                precondition(final.final && final.homeID == fixture.home && final.awayID == fixture.away)
                if arm == "later roster" && engine == .latest && anchor == .latest {
                    precondition(ScoringFinal(final) == original.observed)
                }
                return SupportingGame(final, fixture: fixture, selected: selected)
            }

            let originalResult = try play(current, arm: "later roster")
            result.laterRoster = originalResult
            if let revised {
                let treated = revised.club == current ? originalResult : try play(revised.club, arm: "single acquisition")
                result.acquisitionOnly = treated
            } else {
                result.omitted.append("single acquisition had no healthy slot")
            }
            let fullGroup = earlierReceivers == current ? originalResult : try play(earlierReceivers, arm: "earlier receivers")
            result.earlierReceivers = fullGroup
            return result
        }
        return AcquisitionContext(anchor: anchor, games: fixtures)
    }
    return AcquisitionComparison(selection: selection, engine: engine, acquisition: acquisition, contexts: contexts)
}
