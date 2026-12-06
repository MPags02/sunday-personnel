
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

enum WeeklyQuarterbackArm: String, CaseIterable, Encodable {
    case latestRoster
    case earlierQuarterbacks
    case earlierOtherPersonnel
    case earlierRoster
    case restoredAvailability
}

struct KickoffQuarterback: Encodable {
    let id, grade, weeksOut: Int
    let name: String

    init(_ player: Athlete) {
        id = player.id
        grade = player.grade
        weeksOut = player.weeksOut
        name = player.name
    }
}

struct WeeklyQuarterbackGame: Encodable {
    let result: ReplayOffenseFixture
    let quarterbackDepth: [KickoffQuarterback]
    let quarterbackDropbacks: [Int: Int]
}

struct WeeklyQuarterbackResult: Encodable {
    let anchor: ScoringRelease
    let arm: WeeklyQuarterbackArm
    let games: [WeeklyQuarterbackGame]
    let omittedFixtures: [Int]
}

struct WeeklyQuarterbackComparison: Encodable {
    let selection: FrozenRosterSelection
    let engine: ScoringRelease
    let arms: [WeeklyQuarterbackResult]
}

private struct WeeklyFixturePair {
    let earlier, latest: WeeklyScoringInput

    var fixture: ScoringFixture { earlier.fixture }

    func input(_ release: ScoringRelease) -> WeeklyScoringInput { release == .earlier ? earlier : latest }

    func teams(for club: Int, arm: WeeklyQuarterbackArm, anchor: ScoringRelease) -> (home: GameClub, away: GameClub) {
        let atHome = fixture.home == club
        let current = atHome ? latest.home : latest.away
        let previous = atHome ? earlier.home : earlier.away
        let rival = atHome ? input(anchor).away : input(anchor).home
        let selected: GameClub
        switch arm {
        case .latestRoster: selected = current
        case .earlierQuarterbacks: selected = exchangingQuarterbacks(on: current, from: previous)
        case .earlierOtherPersonnel: selected = exchangingQuarterbacks(on: previous, from: current)
        case .earlierRoster: selected = previous
        case .restoredAvailability: selected = restoringQuarterbackAvailability(on: current, from: previous)
        }
        return atHome ? (selected, rival) : (rival, selected)
    }
}

private func exchangingQuarterbacks(on club: GameClub, from donor: GameClub) -> GameClub {
    exchangingDepth(at: .qb, on: club, from: donor)
}

private func exchangingDepth(at position: Position, on club: GameClub, from donor: GameClub) -> GameClub {
    exchangingDepth(at: position, on: club, with: donor.depth(at: position))
}

private func exchangingDepth(at position: Position, on club: GameClub, with replacements: [Athlete]) -> GameClub {
    var team = club
    guard let lastSlot = club.players.lastIndex(where: { $0.position == position }) else {
        team.players += replacements
        return team
    }

    var remaining = replacements[...]
    team.players = []
    for (index, player) in club.players.enumerated() {
        if player.position == position {
            if let replacement = remaining.popFirst() { team.players.append(replacement) }
            if index == lastSlot { team.players.append(contentsOf: remaining) }
        } else {
            team.players.append(player)
        }
    }
    return team
}

private func restoringQuarterbackAvailability(on club: GameClub, from donor: GameClub) -> GameClub {
    let previouslyHealthy = Set(donor.depth(at: .qb).filter { $0.weeksOut == 0 }.map(\.id))
    var team = club
    for index in team.players.indices where team.players[index].position == .qb
        && previouslyHealthy.contains(team.players[index].id) {
        team.players[index].weeksOut = 0
    }
    return team
}

func replayWeeklyScoring(_ earlier: WeeklyScoringSeason, _ latest: WeeklyScoringSeason,
                         engine: ScoringRelease) throws -> WeeklyQuarterbackComparison {
    let selection = earlier.selection
    precondition(selection.seed == latest.selection.seed && selection.club == latest.selection.club
                 && selection.job == latest.selection.job)
    precondition(earlier.fixtures.count == 17 && earlier.fixtures.map(\.fixture) == latest.fixtures.map(\.fixture))
    let pairs = zip(earlier.fixtures, latest.fixtures).map { WeeklyFixturePair(earlier: $0, latest: $1) }
    var arms: [WeeklyQuarterbackResult] = []
    for anchor in ScoringRelease.allCases {
        for arm in WeeklyQuarterbackArm.allCases {
            var games: [WeeklyQuarterbackGame] = []
            var omitted: [Int] = []
            for pair in pairs {
                let fixture = pair.fixture
                let teams = pair.teams(for: selection.club, arm: arm, anchor: anchor)
                let homeIDs = Set(teams.home.players.map(\.id))
                let awayIDs = Set(teams.away.players.map(\.id))
                let actual = engine == anchor && ((anchor == .latest && arm == .latestRoster)
                                                  || (anchor == .earlier && arm == .earlierRoster))
                guard homeIDs.count == teams.home.players.count, awayIDs.count == teams.away.players.count,
                      homeIDs.isDisjoint(with: awayIDs) else {
                    precondition(!actual, "An original fixture contains duplicate player identities")
                    omitted.append(fixture.id)
                    continue
                }
                let setup = pair.input(anchor)
                var game = try FootballGame(home: teams.home, away: teams.away, seed: setup.seed)
                let final = game.finish()
                precondition(final.final && final.homeID == fixture.home && final.awayID == fixture.away)
                if actual {
                    precondition(ScoringFinal(final) == setup.observed,
                                 "Original score failed to reproduce for \(selection.name), week \(fixture.week)")
                }

                let atHome = selection.club == fixture.home
                let rival = atHome ? fixture.away : fixture.home
                let selected = atHome ? teams.home : teams.away
                var sample = UnitArm()
                sample.record(final, club: selection.club)
                var dropbacks: [Int: Int] = [:]
                for play in final.events where play.offenseID == selection.club && play.pass != nil {
                    if let id = play.passerID { dropbacks[id, default: 0] += 1 }
                }
                let result = ReplayOffenseFixture(id: fixture.id, opponent: rival,
                    pointsAllowed: ScoringFinal(final).points(for: rival, in: fixture), team: sample)
                games.append(.init(result: result, quarterbackDepth: selected.depth(at: .qb).map(KickoffQuarterback.init),
                                   quarterbackDropbacks: dropbacks))
            }
            arms.append(.init(anchor: anchor, arm: arm, games: games, omittedFixtures: omitted))
        }
    }
    return .init(selection: selection, engine: engine, arms: arms)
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
case "support":
    precondition(arguments.count == 6, "Use support RELEASE EARLIER.json LATEST.json RESULTS.json")
    let earlier = try input([WeeklyScoringSeason].self, at: arguments[3])
    let latest = try input([WeeklyScoringSeason].self, at: arguments[4])
    precondition(earlier.count == 4 && latest.count == earlier.count)
    let comparison = try zip(earlier, latest).map { try replaySupportingScoring($0, $1, engine: release) }
    try write(comparison, to: arguments[5])
case "acquisitions":
    precondition(arguments.count == 6, "Use acquisitions RELEASE EARLIER.json LATEST.json RESULTS.json")
    let earlier = try input([WeeklyScoringSeason].self, at: arguments[3])
    let latest = try input([WeeklyScoringSeason].self, at: arguments[4])
    precondition(earlier.count == 4 && latest.count == earlier.count)
    let comparison = try zip(earlier, latest).map { try replayReceiverAcquisitions($0, $1, engine: release) }
    try write(comparison, to: arguments[5])
default:
    fatalError("Unknown comparison command")
}
