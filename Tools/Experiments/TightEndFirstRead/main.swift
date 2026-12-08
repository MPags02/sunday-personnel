import Foundation

enum TightEndStudyRating: String, Encodable {
    case baseline, elite

    var skills: Skills {
        let value: Double = self == .elite ? 92 : 75
        return Skills(power: value, speed: value, technique: value, awareness: value, hands: value, stamina: 80)
    }
}

struct TightEndPasses: Encodable {
    var called = 0
    var sacks = 0
    var onField = 0
    var attached = 0
    var teamTightEndFirstReads = 0
    var playerFirstReads = 0
    var playerOpenFirstReads = 0
    var targetedPasses = 0
    var playerFirstTargets = 0

    mutating func file(_ snap: PlayEvent, pass: PassEvidence, ends: [Int], player: Int) {
        called += 1
        if snap.kind == .sack { sacks += 1 }
        if snap.offensiveUnit.contains(player) { onField += 1 }
        if ends.contains(player) { attached += 1 }
        if let first = snap.firstReadID, ends.contains(first) { teamTightEndFirstReads += 1 }
        let firstRead = snap.firstReadID == player
        if firstRead {
            playerFirstReads += 1
            if pass.separated { playerOpenFirstReads += 1 }
        }
        guard snap.targetID != nil, [.completion, .incompletion, .interception].contains(snap.kind) else { return }
        targetedPasses += 1
        if firstRead, snap.targetID == player, pass.target != .outlet, pass.secondRead?.targeted != true {
            playerFirstTargets += 1
        }
    }
}

struct TightEndFixture: Encodable {
    let id, player: Int
}

struct TightEndOutcome: Encodable {
    var teamPoints = 0
    var opponentPoints = 0
    var wins = 0
    var ties = 0
    var targets = 0
    var catches = 0
    var receivingYards = 0
    var touchdowns = 0

    mutating func file(_ game: GameRecord, home: Bool, player: Int) {
        let scored = home ? game.homePoints : game.awayPoints
        let allowed = home ? game.awayPoints : game.homePoints
        teamPoints += scored
        opponentPoints += allowed
        if scored > allowed { wins += 1 }
        if scored == allowed { ties += 1 }
        if let line = game.players[player] {
            targets += line.targets
            catches += line.catches
            receivingYards += line.receivingYards
            touchdowns += line.receivingTD
        }
    }
}

struct TightEndCalendar: Encodable {
    let seed: UInt64
    let audience: String
    let rating: TightEndStudyRating
    var fixtures: [TightEndFixture] = []
    var passes: [String: TightEndPasses] = [:]
    var outcome = TightEndOutcome()

    mutating func file(_ snap: PlayEvent, player: Int) {
        guard let pass = snap.pass, snap.spike != true, snap.scrimmageTry == nil,
              [.completion, .incompletion, .interception, .sack, .scramble].contains(snap.kind),
              let slots = snap.personnel?.offenseSlots, slots.count == snap.offensiveUnit.count else { return }
        let ends = zip(slots, snap.offensiveUnit).compactMap { $0 == .te ? $1 : nil }
        let band = ends.count == 1 ? "one" : (ends.count >= 2 ? "twoOrMore" : "none")
        passes[band, default: TightEndPasses()].file(snap, pass: pass, ends: ends, player: player)
    }
}

let args = CommandLine.arguments
guard args.count == 3, let seed = UInt64(args[1]), let maximum = Int(args[2]), (1...17).contains(maximum) else {
    fatalError("Use tight-end-reads SEED GAMES_PER_SEASON")
}
let rival = Career(seed: seed, id: UUID(uuidString: "00000000-0000-4000-8000-000000000327")!)
precondition(!rival.openings.isEmpty)
let clubID = rival.openings[Int(seed % UInt64(rival.openings.count))]
var hired = rival
try hired.acceptJob(clubID)
let fixtures = rival.schedule.filter { $0.includes(clubID) }.prefix(maximum)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]

for (audience, career) in [("rival", rival), ("gm", hired)] {
    for rating: TightEndStudyRating in [.baseline, .elite] {
        var calendar = TightEndCalendar(seed: seed, audience: audience, rating: rating)
        for fixture in fixtures {
            let home = fixture.home == clubID
            let opponentID = home ? fixture.away : fixture.home
            var club = career.weeklyPlan(for: clubID, against: opponentID).team
            let opponent = career.weeklyPlan(for: opponentID, against: clubID).team
            guard let starter = club.depth(at: .te).first(where: { $0.weeksOut == 0 }),
                  let index = club.players.firstIndex(where: { $0.id == starter.id }) else {
                fatalError("No healthy tight end in the scheduled lineup")
            }
            calendar.fixtures.append(TightEndFixture(id: fixture.id, player: starter.id))
            club.players[index].skills = rating.skills
            let gameSeed = seed &* 65_537 &+ UInt64(fixture.id) &* 1_009
            var game = try FootballGame(home: home ? club : opponent, away: home ? opponent : club, seed: gameSeed,
                                        roof: StadiumRoof.of(club: fixture.home))
            let record = game.finish()
            precondition(record.final)
            for snap in record.events where snap.offenseID == clubID { calendar.file(snap, player: starter.id) }
            calendar.outcome.file(record, home: home, player: starter.id)
        }
        precondition(!calendar.fixtures.isEmpty)
        print(String(decoding: try encoder.encode(calendar), as: UTF8.self))
    }
}
