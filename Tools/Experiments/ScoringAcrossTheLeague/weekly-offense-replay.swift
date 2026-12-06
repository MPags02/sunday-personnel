
enum ScoringRelease: String, CaseIterable, Codable {
    case earlier
    case latest

    func calendarPoints(for selection: FrozenRosterSelection) -> Int {
        switch self {
        case .earlier: return selection.previousPoints
        case .latest: return selection.latestPoints
        }
    }
}

struct ScoringFixture: Codable, Equatable {
    let id, week, home, away: Int

    init(_ fixture: Fixture) {
        id = fixture.id
        week = fixture.week
        home = fixture.home
        away = fixture.away
    }
}

struct ScoringFinal: Codable, Equatable {
    let home, away: Int

    init(_ game: GameRecord) {
        home = game.homePoints
        away = game.awayPoints
    }

    func points(for club: Int, in fixture: ScoringFixture) -> Int {
        precondition([fixture.home, fixture.away].contains(club))
        return fixture.home == club ? home : away
    }
}

struct WeeklyScoringInput: Codable {
    let fixture: ScoringFixture
    let home, away: GameClub
    let seed: UInt64
    let observed: ScoringFinal
}

struct WeeklyScoringSeason: Codable {
    let selection: FrozenRosterSelection
    let fixtures: [WeeklyScoringInput]
}

enum ScoringInputsAudit {
    static var club: Int?
    static var fixtures: [WeeklyScoringInput] = []

    static func record(fixture: Fixture, home: GameClub, away: GameClub, seed: UInt64, final: GameRecord) {
        guard let club, fixture.week <= 18, fixture.includes(club) else { return }
        precondition(home.id == fixture.home && away.id == fixture.away && final.final)
        fixtures.append(.init(fixture: ScoringFixture(fixture), home: home, away: away, seed: seed, observed: ScoringFinal(final)))
    }

    static func capture(_ selection: FrozenRosterSelection, release: ScoringRelease) throws -> WeeklyScoringSeason {
        var career = Career(seed: selection.seed)
        try career.acceptJob(career.openings[selection.job])
        let team = career.clubs[selection.club]
        precondition(team.name == selection.name && openingOffenseGradeSum(team, in: career) == selection.openingGradeSum)
        club = selection.club
        fixtures.removeAll(keepingCapacity: true)
        defer { club = nil }
        while career.week <= 18 { try career.advanceWeek() }
        let captured = fixtures.sorted { $0.fixture.week < $1.fixture.week }
        precondition(captured.count == 17 && Set(captured.map(\.fixture.week)).count == 17)
        let points = captured.reduce(0) { $0 + $1.observed.points(for: selection.club, in: $1.fixture) }
        precondition(points == release.calendarPoints(for: selection),
                     "\(team.name), \(release.rawValue): expected \(release.calendarPoints(for: selection)), captured \(points)")
        return WeeklyScoringSeason(selection: selection, fixtures: captured)
    }
}

struct WeeklyScoringArm: Encodable {
    let selectedClub, opponent, draws: ScoringRelease
    let fixtures: [ReplayOffenseFixture]
}

struct KickoffDepthProfile: Encodable {
    struct Player: Encodable {
        let id, grade: Int
    }

    let offense, defense: String
    let unavailable: Int
    let depth: [String: [Player]]

    init(_ club: GameClub) {
        offense = String(describing: club.plan.offense)
        defense = String(describing: club.plan.defense)
        unavailable = club.players.filter { $0.weeksOut > 0 }.count
        depth = Dictionary(uniqueKeysWithValues: Position.allCases.map { position in
            let starters = club.depth(at: position).filter { $0.weeksOut == 0 }
                .prefix(position.startingJobs(in: club.plan))
            return (position.rawValue, starters.map { Player(id: $0.id, grade: $0.grade) })
        })
    }
}

struct WeeklyScoringFixture: Encodable {
    let fixture: ScoringFixture
    let selectedEarlier, selectedLatest, opponentEarlier, opponentLatest: KickoffDepthProfile
    let crossClubConflicts: [Int]
}

struct WeeklyScoringComparison: Encodable {
    let selection: FrozenRosterSelection
    let engine: ScoringRelease
    let kickoff: [WeeklyScoringFixture]
    let arms: [WeeklyScoringArm]
}

private struct WeeklyFixturePair {
    let earlier, latest: WeeklyScoringInput

    var fixture: ScoringFixture { earlier.fixture }

    func input(_ release: ScoringRelease) -> WeeklyScoringInput { release == .earlier ? earlier : latest }

    func teams(for club: Int, selected: ScoringRelease, opponent: ScoringRelease) -> (home: GameClub, away: GameClub) {
        if fixture.home == club {
            return (input(selected).home, input(opponent).away)
        }
        return (input(opponent).home, input(selected).away)
    }

    func profile(for club: Int) -> WeeklyScoringFixture {
        let selectedAtHome = fixture.home == club
        let selectedEarlier = selectedAtHome ? earlier.home : earlier.away
        let selectedLatest = selectedAtHome ? latest.home : latest.away
        let opponentEarlier = selectedAtHome ? earlier.away : earlier.home
        let opponentLatest = selectedAtHome ? latest.away : latest.home
        let conflicts = Set(selectedEarlier.players.map(\.id)).intersection(opponentLatest.players.map(\.id))
            .union(Set(selectedLatest.players.map(\.id)).intersection(opponentEarlier.players.map(\.id)))
        return .init(fixture: fixture, selectedEarlier: KickoffDepthProfile(selectedEarlier),
                     selectedLatest: KickoffDepthProfile(selectedLatest), opponentEarlier: KickoffDepthProfile(opponentEarlier),
                     opponentLatest: KickoffDepthProfile(opponentLatest), crossClubConflicts: conflicts.sorted())
    }
}

func replayWeeklyScoring(_ earlier: WeeklyScoringSeason, _ latest: WeeklyScoringSeason,
                         engine: ScoringRelease) throws -> WeeklyScoringComparison {
    let selection = earlier.selection
    precondition(selection.seed == latest.selection.seed && selection.club == latest.selection.club
                 && selection.job == latest.selection.job)
    precondition(earlier.fixtures.count == 17 && earlier.fixtures.map(\.fixture) == latest.fixtures.map(\.fixture))
    let pairs = zip(earlier.fixtures, latest.fixtures).map { WeeklyFixturePair(earlier: $0, latest: $1) }
    let kickoff = pairs.map { $0.profile(for: selection.club) }
    let sharedRosterConflicts = Set(kickoff.filter { !$0.crossClubConflicts.isEmpty }.map(\.fixture.id))
    var arms: [WeeklyScoringArm] = []
    for selected in ScoringRelease.allCases {
        for opponent in ScoringRelease.allCases {
            let playable = selected == opponent ? pairs : pairs.filter { !sharedRosterConflicts.contains($0.fixture.id) }
            for draws in ScoringRelease.allCases {
                let matches = try playable.map { pair -> ReplayOffenseFixture in
                    let fixture = pair.fixture
                    let teams = pair.teams(for: selection.club, selected: selected, opponent: opponent)
                    precondition(Set(teams.home.players.map(\.id)).isDisjoint(with: teams.away.players.map(\.id)))
                    var game = try FootballGame(home: teams.home, away: teams.away, seed: pair.input(draws).seed)
                    let final = game.finish()
                    precondition(final.final && final.homeID == fixture.home && final.awayID == fixture.away)
                    let rival = selection.club == fixture.home ? fixture.away : fixture.home
                    if selected == engine && opponent == engine && draws == engine {
                        precondition(ScoringFinal(final) == pair.input(engine).observed,
                                     "Original score failed to reproduce for \(selection.name), week \(fixture.week)")
                    }
                    var sample = UnitArm()
                    sample.record(final, club: selection.club)
                    return ReplayOffenseFixture(id: fixture.id, opponent: rival,
                        pointsAllowed: ScoringFinal(final).points(for: rival, in: fixture), team: sample)
                }
                arms.append(.init(selectedClub: selected, opponent: opponent, draws: draws, fixtures: matches))
            }
        }
    }
    return .init(selection: selection, engine: engine, kickoff: kickoff, arms: arms)
}

let arguments = CommandLine.arguments
guard arguments.count >= 3, let release = ScoringRelease(rawValue: arguments[2]) else {
    fatalError("Supply the command and engine release")
}
let decoder = JSONDecoder()
let outputEncoder = JSONEncoder()
outputEncoder.outputFormatting = [.sortedKeys]
func input<T: Decodable>(_ type: T.Type, at path: String) throws -> T {
    try decoder.decode(type, from: Data(contentsOf: URL(fileURLWithPath: path)))
}
func write<T: Encodable>(_ value: T, to path: String) throws {
    try outputEncoder.encode(value).write(to: URL(fileURLWithPath: path))
}

switch arguments[1] {
case "capture":
    precondition(arguments.count == 5, "Use capture RELEASE SELECTION.json CAPTURE.json")
    let selection = try input([FrozenRosterSelection].self, at: arguments[3])
    precondition(selection.count == 4)
    try write(selection.map { try ScoringInputsAudit.capture($0, release: release) }, to: arguments[4])
case "replay":
    precondition(arguments.count == 6, "Use replay RELEASE EARLIER.json LATEST.json RESULTS.json")
    let earlier = try input([WeeklyScoringSeason].self, at: arguments[3])
    let latest = try input([WeeklyScoringSeason].self, at: arguments[4])
    precondition(earlier.count == 4 && earlier.count == latest.count)
    let comparison = try zip(earlier, latest).map { try replayWeeklyScoring($0, $1, engine: release) }
    try write(comparison, to: arguments[5])
default:
    fatalError("Unknown comparison command")
}
