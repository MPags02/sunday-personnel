import Foundation

struct ShortCatchTrace: Encodable {
    let marker: Int
    let position: String
    let room, draw, ownDropRate, contestedDropRate: Double
    let contested: Bool
    let arrival: Int?

    static var measuring = false
    static var sample: Self?

    var contestDecidedCatch: Bool { contested && draw >= ownDropRate && draw < contestedDropRate }
    var markerInReach: Bool { room < FieldCatchPoint.contestReach }
}

struct Finding: Encodable {
    let career: UInt64
    let seed: UInt64
    let fixture, home, away, snap, receiver, depth: Int
    let trace: ShortCatchTrace
}

struct Audit: Encodable {
    var games = 0
    var catchableIncompletions = 0
    var drops = 0
    var shortIndependentDrops = 0
    var shortContestWithoutReach = 0
    var catchPointBreakups = 0
    var missedCredits: [Finding] = []
}

let careers = CommandLine.arguments.dropFirst().map { UInt64($0)! }
precondition(!careers.isEmpty && Set(careers).count == careers.count)
var audit = Audit()
for career in careers {
    let league = Career(seed: career)
    for fixture in league.schedule {
        let seed = career &* 1_000 &+ UInt64(fixture.id)
        var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                     seed: seed, roof: StadiumRoof.of(club: fixture.home))
        var matchups: [Int: (offense: Int, matchup: PassMatchup, draw: UInt64)] = [:]
        match.observePass = { offense, play, matchup, draw in matchups[play] = (offense, matchup, draw) }
        let record = match.finish()
        audit.games += 1
        for snap in record.events where snap.kind == .incompletion {
            guard let pass = snap.pass, pass.catchable == true else { continue }
            audit.catchableIncompletions += 1
            if pass.drop == true { audit.drops += 1 }
            if pass.breakupContact == .receiver { audit.catchPointBreakups += 1 }
            guard pass.drop == true, let depth = pass.targetAirYards,
                  (6..<FieldCatchPoint.markerChartDepth).contains(depth), let receiver = snap.targetID else { continue }
            let context = "career \(career), fixture \(fixture.id), snap \(snap.id)"
            guard let original = matchups[snap.id], original.offense == snap.offenseID else {
                fatalError("Missing live matchup for \(context)")
            }
            ShortCatchTrace.sample = nil
            ShortCatchTrace.measuring = true
            let replay = Passing.resolve(original.matchup, seed: original.draw)
            ShortCatchTrace.measuring = false
            precondition(replay.result == pass.result && replay.targetAirYards == depth && replay.catchable == true &&
                         replay.drop == true && replay.breakupByID == nil &&
                         replay.catchPointDefenderID == pass.catchPointDefenderID, "Replay diverged for \(context)")
            guard let trace = ShortCatchTrace.sample, trace.arrival == nil else { continue }
            guard trace.contestDecidedCatch else {
                audit.shortIndependentDrops += 1
                continue
            }
            guard trace.markerInReach else {
                audit.shortContestWithoutReach += 1
                continue
            }
            precondition(snap.targetDefender == trace.marker && snap.defensiveUnit.contains(trace.marker),
                         "Wrong marker for \(context)")
            audit.missedCredits.append(Finding(career: career, seed: seed, fixture: fixture.id, home: fixture.home,
                                               away: fixture.away, snap: snap.id, receiver: receiver, depth: depth, trace: trace))
        }
    }
}
precondition(audit.games == 272 * careers.count && !audit.missedCredits.isEmpty && audit.shortIndependentDrops > 0 &&
             audit.shortContestWithoutReach > 0, "No reproducible short contest or drop controls")
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
print(String(decoding: try encoder.encode(audit), as: UTF8.self))
