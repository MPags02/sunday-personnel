import Foundation

struct RawPenalty: Encodable, Equatable {
    let play, offense, spot, awarded: Int
    let target, defender, depth, replacementYards: Int?
    let result, route, catchability: String
    let lineTip: LineDeflection?

    init(_ event: PlayEvent, original: PlayKind, spot: Int) {
        guard let pass = event.pass, let route = pass.target, pass.targetOpen == true else {
            fatalError("Missing the released referee's required pass evidence")
        }
        precondition(original == .incompletion || original == .interception)
        precondition(event.spot == spot)
        play = event.id
        offense = event.offenseID
        self.spot = spot
        awarded = event.yards
        target = event.targetID
        defender = event.targetDefender
        depth = pass.targetAirYards
        replacementYards = depth.flatMap { $0 > 0 ? min(99 - spot, $0) : nil }
        result = original.rawValue
        self.route = route.rawValue
        catchability = pass.catchable.map { $0 ? "catchable" : "uncatchable" } ?? "unknown"
        lineTip = pass.lineDeflection
    }
}

enum InterferenceAudit {
    static var enabled = true
    static var current: [RawPenalty] = []

    static func record(_ event: PlayEvent, original: PlayKind, preEnforcementSpot: Int) {
        current.append(RawPenalty(event, original: original, spot: preEnforcementSpot))
    }
}

struct CalledPenalty: Encodable {
    let league, gameSeed: UInt64
    let fixture, home, away: Int
    let penalty: RawPenalty
}

struct CalendarResult: Encodable {
    let league: UInt64
    var games = 0
    var plays = 0
    var regularAttempts = 0
    var lineTipsAlreadyCounted = 0
    var repeatMatches = 0
    var flags: [CalledPenalty] = []
}

func audit(_ seed: UInt64, verifyRepeat: Bool) throws -> CalendarResult {
    var report = CalendarResult(league: seed)
    let league = Career(seed: seed)
    for fixture in league.schedule {
        let gameSeed = seed &* 1_000 &+ UInt64(fixture.id)
        func replay() throws -> GameRecord {
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                        seed: gameSeed, roof: StadiumRoof.of(club: fixture.home))
            return game.finish()
        }
        InterferenceAudit.current.removeAll(keepingCapacity: true)
        InterferenceAudit.enabled = true
        let game = try replay()
        let penalties = game.events.filter { $0.kind == .defensivePenalty && $0.detail.hasPrefix("Pass interference on ") }
        precondition(penalties.map(\.id) == InterferenceAudit.current.map(\.play))
        for (play, row) in zip(penalties, InterferenceAudit.current) {
            precondition(play.yards == row.awarded && play.spot == row.spot && play.offenseID == row.offense)
            precondition(play.firstDown && play.pass == nil && play.targetID == nil && play.defenderID == nil)
            report.flags.append(CalledPenalty(league: seed, gameSeed: gameSeed, fixture: fixture.id,
                                             home: fixture.home, away: fixture.away, penalty: row))
        }
        report.games += 1
        report.plays += game.events.count
        report.regularAttempts += game.players.values.reduce(0) { $0 + $1.attempts }
        report.lineTipsAlreadyCounted += game.events.filter { $0.pass?.lineDeflection != nil }.count
        if verifyRepeat {
            InterferenceAudit.enabled = false
            let repeated = try replay()
            precondition(repeated == game, "Read-only observation changed game \(fixture.id) in \(seed)")
            report.repeatMatches += 1
        }
    }
    precondition(report.games == 272 && !report.flags.isEmpty)
    return report
}

let seeds = CommandLine.arguments.dropFirst().compactMap { UInt64($0) }
precondition(seeds.count == 2)
let results = try seeds.enumerated().map { try audit($0.element, verifyRepeat: $0.offset == 0) }
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
print(String(decoding: try encoder.encode(results), as: UTF8.self))
