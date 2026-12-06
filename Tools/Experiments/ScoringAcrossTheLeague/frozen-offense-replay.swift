import Foundation
@testable import PersonnelCore

struct ClubScoring: Codable {
    let club: String
    let clubID: Int
    let openingOffenseGradeSum: Int
    var points = 0, passTD = 0, rushTD = 0, passYards = 0, rushYards = 0
    var attempts = 0, completions = 0, carries = 0, interceptions = 0, sacks = 0
    var fg = 0, fgAttempts = 0, pat = 0, patAttempts = 0, punts = 0
    mutating func record(_ p: PlayerLine) {
        passTD += p.passTD; rushTD += p.rushTD
        passYards += p.passYards; rushYards += p.rushYards
        attempts += p.attempts; completions += p.completions
        carries += p.rushes; interceptions += p.interceptions; sacks += p.sacksTaken
        fg += p.fieldGoals; fgAttempts += p.fieldGoalAttempts
        pat += p.kickScoring?.extraPoints ?? 0; patAttempts += p.kickScoring?.extraPointAttempts ?? 0
        punts += p.punting?.punts ?? 0
    }
}

struct Possession: Codable {
    var club: Int
    var firstSpot: Int
    var reachedTwenty = false
    var snappedInsideTwenty = false
    var outcome = "end of period or possession"
}

private extension PlayEvent {
    var isOffensiveSnap: Bool {
        switch kind {
        case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble, .kneel:
            return true
        case .kickoff, .punt, .fieldGoal, .missedKick, .offensivePenalty, .defensivePenalty:
            return false
        }
    }

    var scoredOffensiveTouchdown: Bool { points >= 6 && scoringTeam == offenseID }
}

struct DownResult: Codable {
    var attempts = 0
    var converted = 0

    mutating func record(_ play: PlayEvent) {
        attempts += 1
        if play.firstDown || play.scoredOffensiveTouchdown { converted += 1 }
    }
}

struct FeaturedFlow: Codable {
    var games = 0
    var earlyDownSnaps = 0, earlyDownYards = 0, gainsOfTwenty = 0
    var possessions = 0, punts = 0, touchdowns = 0
    var redZonePossessions = 0, redZoneTouchdowns = 0
    var startSpots = [String: Int]()
    var third = [String: DownResult](), fourth = [String: DownResult]()

    mutating func record(_ play: PlayEvent) {
        guard play.isOffensiveSnap else { return }
        if play.yards >= 20 { gainsOfTwenty += 1 }
        switch play.down {
        case 1, 2:
            earlyDownSnaps += 1
            earlyDownYards += play.yards
        case 3: third[distanceBand(play.toGo), default: DownResult()].record(play)
        case 4: fourth[distanceBand(play.toGo), default: DownResult()].record(play)
        default: break
        }
    }

    mutating func record(_ drive: Possession) {
        possessions += 1
        if drive.outcome == "punt" { punts += 1 }
        let touchdown = drive.outcome == "offensive touchdown"
        if touchdown { touchdowns += 1 }
        if drive.snappedInsideTwenty {
            redZonePossessions += 1
            if touchdown { redZoneTouchdowns += 1 }
        }
        let band: String
        switch drive.firstSpot {
        case ...20: band = "own 20 or deeper"
        case 21...40: band = "own 21-40"
        case 41...59: band = "midfield"
        case 60...79: band = "opponent 21-40"
        default: band = "opponent 20 or closer"
        }
        startSpots[band, default: 0] += 1
    }

    private func distanceBand(_ yards: Int) -> String {
        switch yards {
        case ...1: return "1 or less"
        case 2...3: return "2-3"
        case 4...6: return "4-6"
        case 7...10: return "7-10"
        default: return "11+"
        }
    }
}

func possessions(_ game: GameRecord) -> [Possession] {
    var result = [Possession]()
    var drive: Possession?
    var previousQuarter = 1
    func end(_ outcome: String? = nil) {
        guard var finished = drive else { return }
        if let outcome { finished.outcome = outcome }
        result.append(finished)
        drive = nil
    }
    for play in game.events {
        if (previousQuarter == 2 && play.quarter >= 3) || (previousQuarter <= 4 && play.quarter > 4) { end() }
        previousQuarter = play.quarter
        if play.kind == .kickoff { end(); continue }
        if let d = drive, d.club != play.offenseID { end() }
        if drive == nil { drive = Possession(club: play.offenseID, firstSpot: play.spot) }
        if play.spot >= 80 {
            drive?.reachedTwenty = true
            if play.isOffensiveSnap { drive?.snappedInsideTwenty = true }
        }
        if play.kind == .fieldGoal { end("field goal") }
        else if play.kind == .missedKick { end("missed field goal") }
        else if play.kind == .punt { end("punt") }
        else if play.scoredOffensiveTouchdown { end("offensive touchdown") }
        else if play.turnoverLostBy == play.offenseID { end("turnover") }
        else if play.points > 0 { end("opponent score") }
        else if play.down == 4 && !play.firstDown && ![.offensivePenalty,.defensivePenalty].contains(play.kind) {
            end("fourth down stopped")
        }
    }
    end()
    return result
}

func openingOffenseGradeSum(_ team: GameClub, in career: Career) -> Int {
    let positions: [Position] = [.qb, .rb, .wr, .te, .ot, .og, .c]
    let starters = positions.flatMap { position in
        team.depth(at: position).prefix(position.startingJobs(in: team.plan))
    }
    precondition(starters.count == 11, "\(team.name) began without eleven offensive starters")
    return starters.reduce(0) { $0 + career.staffGrade(of: $1, for: team.id) }
}

struct UnitArm: Encodable {
    var points = 0
    var flow = FeaturedFlow()

    mutating func record(_ book: GameRecord, club: Int) {
        points += book.homeID == club ? book.homePoints : book.awayPoints
        flow.games += 1
        for play in book.events where play.offenseID == club { flow.record(play) }
        for drive in possessions(book) where drive.club == club { flow.record(drive) }
    }
}

struct FrozenRosterSelection: Codable {
    let seed: UInt64
    let job, club, previousPoints, latestPoints, openingGradeSum: Int
    let name: String
}

struct FrozenOffenseCase: Codable {
    let selection: FrozenRosterSelection
    let clubs: [GameClub]
    let fixtures: [Fixture]
}

struct ReplayOffenseFixture: Encodable {
    let id, opponent, pointsAllowed: Int
    let team: UnitArm
}

struct ReplayOffenseCase: Encodable {
    let selection: FrozenRosterSelection
    let fixtures: [ReplayOffenseFixture]
}

func snapshot(_ selection: FrozenRosterSelection) throws -> FrozenOffenseCase {
    var career = Career(seed: selection.seed)
    try career.acceptJob(career.openings[selection.job])
    let team = career.clubs[selection.club]
    precondition(team.name == selection.name)
    precondition(openingOffenseGradeSum(team, in: career) == selection.openingGradeSum)
    let fixtures = career.schedule.filter { $0.week <= 18 && $0.includes(selection.club) }
    precondition(fixtures.count == 17 && Set(fixtures.map(\.id)).count == fixtures.count)
    let involved = Set(fixtures.flatMap { [$0.home, $0.away] })
    return FrozenOffenseCase(selection: selection, clubs: career.clubs.filter { involved.contains($0.id) }, fixtures: fixtures)
}

func replay(_ entry: FrozenOffenseCase) throws -> ReplayOffenseCase {
    let selection = entry.selection
    let clubs = Dictionary(uniqueKeysWithValues: entry.clubs.map { ($0.id, $0) })
    let fixtures = try entry.fixtures.map { game -> ReplayOffenseFixture in
        guard let home = clubs[game.home], let away = clubs[game.away] else {
            fatalError("A fixture is missing its opening roster")
        }
        let homeClub = game.home == selection.club
        assert(homeClub || game.away == selection.club)
        let opponent = homeClub ? game.away : game.home
        precondition(Set(home.players.map(\.id)).isDisjoint(with: away.players.map(\.id)))
        var pointsAllowed = 0
        var sample = UnitArm()
        for draw in 0..<8 {
            let seed = selection.seed &* 65_537 &+ UInt64(game.id) &* 1_009 &+ UInt64(draw)
            var match = try FootballGame(home: home, away: away, seed: seed)
            let finished = match.finish()
            precondition(finished.final && finished.homeID == home.id && finished.awayID == away.id)
            sample.record(finished, club: selection.club)
            pointsAllowed += homeClub ? finished.awayPoints : finished.homePoints
        }
        precondition(sample.flow.games == 8)
        return ReplayOffenseFixture(id: game.id, opponent: opponent, pointsAllowed: pointsAllowed, team: sample)
    }
    precondition(fixtures.count == 17)
    return ReplayOffenseCase(selection: selection, fixtures: fixtures)
}

let args = CommandLine.arguments
guard args.count == 4 else { fatalError("Use freeze SELECTION.json OUTPUT.json or replay FROZEN.json OUTPUT.json") }
let input = try Data(contentsOf: URL(fileURLWithPath: args[2]))
let output = URL(fileURLWithPath: args[3])
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
switch args[1] {
case "freeze":
    let selectors = try JSONDecoder().decode([FrozenRosterSelection].self, from: input)
    try encoder.encode(selectors.map(snapshot)).write(to: output)
case "replay":
    let fixtures = try JSONDecoder().decode([FrozenOffenseCase].self, from: input)
    try encoder.encode(fixtures.map(replay)).write(to: output)
default:
    fatalError("Unrecognized frozen-roster command")
}
