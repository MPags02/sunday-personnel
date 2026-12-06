import Foundation

struct FrozenRosterSelection: Codable {
    let seed: UInt64
    let job, club, previousPoints, latestPoints, openingGradeSum: Int
    let name: String
}

struct ReceiverFixtureControl: Codable, Equatable {
    let fixture, opponent, points, pointsAllowed: Int
}

struct ReceiverRosterEntry: Codable {
    let id, age, grade, weeksOut: Int
    let name: String

    init(_ athlete: Athlete) {
        id = athlete.id
        age = athlete.age
        grade = athlete.grade
        weeksOut = athlete.weeksOut
        name = athlete.name
    }
}

struct ReceiverRosterSnapshot: Encodable {
    let week: Int
    let stage: String
    let active, injured, practice, waivers: [ReceiverRosterEntry]
}

struct ReceiverKickoff: Encodable {
    let week: Int
    let result: ReceiverFixtureControl
    let receivers: [ReceiverRosterEntry]
}

struct ReceiverRosterSeason: Encodable {
    let engine: String
    let selection: FrozenRosterSelection
    let year, managedClub: Int
    let snapshots: [ReceiverRosterSnapshot]
    let kickoff: [ReceiverKickoff]
    let transactions: [LeagueTransaction]
}

enum ReceiverRosterAudit {
    private static var club: Int?
    private static var snapshots: [ReceiverRosterSnapshot] = []
    private static var kickoff: [ReceiverKickoff] = []

    private static func receivers(_ players: [Athlete]) -> [ReceiverRosterEntry] {
        players.lazy.filter { $0.position == .wr }.map(ReceiverRosterEntry.init)
    }

    static func record(_ game: Career, _ stage: String) {
        guard let club, game.week <= 18 else { return }
        let reserves = game.market?.reserves
        let waived = reserves?.waivers.filter { $0.formerClub == club }.map(\.athlete) ?? []
        snapshots.append(ReceiverRosterSnapshot(week: game.week, stage: stage,
            active: receivers(game.clubs[club].players), injured: receivers(reserves?.injured[club] ?? []),
            practice: receivers(reserves?.practice[club] ?? []), waivers: receivers(waived)))
    }

    static func recordGame(_ fixture: Fixture, home: GameClub, away: GameClub, final: GameRecord) {
        guard let club, fixture.week <= 18, fixture.includes(club) else { return }
        precondition(home.id == fixture.home && away.id == fixture.away && final.final)
        let atHome = fixture.home == club
        let result = ReceiverFixtureControl(fixture: fixture.id, opponent: atHome ? away.id : home.id,
            points: atHome ? final.homePoints : final.awayPoints, pointsAllowed: atHome ? final.awayPoints : final.homePoints)
        kickoff.append(ReceiverKickoff(week: fixture.week, result: result,
                                       receivers: receivers(atHome ? home.players : away.players)))
    }

    static func capture(_ selection: FrozenRosterSelection, engine: String,
                        expected: [ReceiverFixtureControl]) throws -> ReceiverRosterSeason {
        var career = Career(seed: selection.seed)
        try career.acceptJob(career.openings[selection.job])
        let team = career.clubs[selection.club]
        let positions: [Position] = [.qb, .rb, .wr, .te, .ot, .og, .c]
        let starters = positions.flatMap { team.depth(at: $0).prefix($0.startingJobs(in: team.plan)) }
        precondition(team.name == selection.name && starters.count == 11)
        let gradeSum = starters.reduce(0) { $0 + career.staffGrade(of: $1, for: team.id) }
        precondition(gradeSum == selection.openingGradeSum)
        guard let managedClub = career.userClub else { throw CareerError.chooseJob }
        club = selection.club
        snapshots = []
        kickoff = []
        defer { club = nil }
        record(career, "opening")
        while career.week <= 18 { try career.advanceWeek() }

        let gameRows = kickoff.sorted { $0.result.fixture < $1.result.fixture }
        guard gameRows.map(\.result) == expected, gameRows.count == 17, Set(gameRows.map(\.week)).count == 17 else {
            fatalError("Original fixtures differed for \(selection.name) on the \(engine) engine")
        }
        let total = gameRows.reduce(0) { $0 + $1.result.points }
        precondition(total == (engine == "earlier" ? selection.previousPoints : selection.latestPoints))

        var rosterIDs = Set<Int>()
        for stage in snapshots {
            rosterIDs.formUnion(stage.active.lazy.map(\.id))
            rosterIDs.formUnion(stage.injured.lazy.map(\.id))
            rosterIDs.formUnion(stage.practice.lazy.map(\.id))
            rosterIDs.formUnion(stage.waivers.lazy.map(\.id))
        }
        for game in kickoff { rosterIDs.formUnion(game.receivers.lazy.map(\.id)) }

        let transactions = (career.market?.transactionSeasons?[career.year] ?? []).filter { move in
            let involvesClub = move.clubIDs?.contains(team.id) ?? false
            let involvesReceiver = move.playerIDs?.contains(where: rosterIDs.contains) ?? false
            return involvesClub || involvesReceiver
        }
        return ReceiverRosterSeason(engine: engine, selection: selection, year: career.year,
                                    managedClub: managedClub, snapshots: snapshots, kickoff: kickoff,
                                    transactions: transactions)
    }

}

let arguments = CommandLine.arguments
guard arguments.count == 5 && ["earlier", "latest"].contains(arguments[1]) else {
    fatalError("Use receiver-roster ENGINE SELECTORS.json FIXTURE-CONTROLS.json OUTPUT.json")
}
let decoder = JSONDecoder()
let selectors = try decoder.decode([FrozenRosterSelection].self,
    from: Data(contentsOf: URL(fileURLWithPath: arguments[2])))
let controls = try decoder.decode([String: [String: [ReceiverFixtureControl]]].self,
    from: Data(contentsOf: URL(fileURLWithPath: arguments[3])))
let results = try selectors.map { selection in
    guard let expected = controls[arguments[1]]?[String(selection.seed)] else {
        fatalError("No fixture control for \(selection.seed)")
    }
    return try ReceiverRosterAudit.capture(selection, engine: arguments[1], expected: expected)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
try encoder.encode(results).write(to: URL(fileURLWithPath: arguments[4]))
