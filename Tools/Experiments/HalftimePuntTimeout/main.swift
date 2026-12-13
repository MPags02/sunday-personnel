import Foundation

private enum FourthDownResponse: String, Encodable {
    case punt, offense, fieldGoal, other
}

private struct TimeoutPlay: Encodable, Equatable {
    let fixture, play, offense, receivingClub, at, spot, toGo: Int
    let outcome: FourthDownResponse
    let receivingReply: Bool
}

private struct TimeoutCalendar: Encodable, Equatable {
    let seed: UInt64
    var games = 0
    var plays = 0
    var timeouts: [TimeoutPlay] = []
}

private func response(for play: PlayEvent, next: PlayEvent?) -> FourthDownResponse {
    guard let next, next.quarter == 2, next.down == 4, next.offenseID == play.offenseID else { return .other }
    switch next.kind {
    case .punt: return .punt
    case .fieldGoal, .missedKick: return .fieldGoal
    case .run, .scramble, .sack, .completion, .incompletion, .interception, .fumble: return .offense
    case .offensivePenalty, .defensivePenalty:
        // Kick penalties can precede a re-kick. A scrimmage formation's flag still shows intent to run a play.
        return next.kickSnapFoul == nil ? .offense : .other
    default: return .other
    }
}

private func calendar(_ seed: UInt64, checkingRepeat: Bool) throws -> TimeoutCalendar {
    var result = TimeoutCalendar(seed: seed)
    let career = Career(seed: seed)
    for fixture in career.schedule {
        let gameSeed = seed &* 1000 &+ UInt64(fixture.id)
        func play() throws -> GameRecord {
            var game = try FootballGame(home: career.clubs[fixture.home], away: career.clubs[fixture.away],
                                        seed: gameSeed, roof: StadiumRoof.of(club: fixture.home))
            return game.finish()
        }
        let game = try play()
        if checkingRepeat && result.games == 0 {
            let repeated = try play()
            precondition(repeated == game)
        }
        result.games += 1
        result.plays += game.events.count
        for (index, prior) in game.events.enumerated() where prior.quarter == 2 {
            guard let at = prior.receivingTimeoutAt, let receiver = prior.timeoutTeam else { continue }
            precondition(prior.offenseID != receiver && prior.down == 3 && at <= prior.seconds)
            let following = game.events.dropFirst(index + 1)
            let next = following.first
            let call = response(for: prior, next: next)
            let reply = call == .punt && following.dropFirst().prefix(while: { $0.quarter == 2 }).contains {
                $0.offenseID == receiver && $0.offensiveUnit.count == 11 &&
                [.run, .completion, .incompletion, .scramble, .sack, .interception, .fumble, .fieldGoal, .missedKick].contains($0.kind)
            }
            result.timeouts.append(TimeoutPlay(fixture: fixture.id, play: prior.id, offense: prior.offenseID,
                receivingClub: receiver, at: at, spot: next?.spot ?? -1, toGo: next?.toGo ?? -1, outcome: call, receivingReply: reply))
        }
    }
    precondition(result.games == 272)
    return result
}

private struct ControlledTrial: Encodable, Equatable {
    let trial: Int
    let thirdSpot, fourthSpot, fourthDistance, nextSeconds: Int
    let spentAt: Int?
    let kind: PlayKind
    let outcome: FourthDownResponse
}

private func controlled() throws -> [ControlledTrial] {
    let clubs = Career(seed: 69504).clubs
    var home = clubs[19], away = clubs[20]
    home.plan.fourthDownWillingness = 1
    away.plan.aggression = 1
    for index in home.players.indices {
        if home.players[index].position == .qb {
            home.players[index].skills.technique = 99
            home.players[index].skills.awareness = 99
        }
        if home.players[index].position == .p { home.players[index].skills.power = 35 }
    }
    for index in away.players.indices where away.players[index].position == .cb {
        away.players[index].skills.technique = 35
    }
    var trials: [ControlledTrial] = []
    for trial in 0..<512 {
        var game = try FootballGame(home: home, away: away, seed: UInt64(441_000 + trial),
                                    regulationQuarter: 2, seconds: 111, homeDriveAt: 43,
                                    homeTimeouts: 2, homeDown: 3, yardsToGo: 5, awayTimeouts: 3)
        guard let prior = game.advance(), let next = game.advance(),
              [.run, .completion, .sack, .scramble].contains(prior.kind),
              prior.ranOutOfBounds != true, prior.injuredID == nil,
              next.quarter == 2, next.down == 4, next.offenseID == home.id,
              next.spot == 45, next.toGo == 3 else { continue }
        trials.append(ControlledTrial(trial: trial, thirdSpot: prior.spot, fourthSpot: next.spot,
            fourthDistance: next.toGo, nextSeconds: next.seconds, spentAt: prior.receivingTimeoutAt,
            kind: next.kind, outcome: response(for: prior, next: next)))
    }
    return trials
}

private struct TimeoutAudit: Encodable {
    let calendars: [TimeoutCalendar]
    let controlled: [ControlledTrial]
}

let seeds = CommandLine.arguments.dropFirst().map { UInt64($0)! }
precondition(!seeds.isEmpty && Set(seeds).count == seeds.count)
private let report = TimeoutAudit(calendars: try seeds.enumerated().map { try calendar($0.element, checkingRepeat: $0.offset == 0) },
                          controlled: try controlled())
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
print(String(decoding: try encoder.encode(report), as: UTF8.self))
