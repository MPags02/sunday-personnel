import Foundation

#if canImport(PersonnelCore)
@testable import PersonnelCore
#endif

enum Ratings: String, CaseIterable, Encodable {
    case baseline, elite, awareness, speed, powerAndTechnique, hands

    var skills: Skills {
        let elite = self == .elite
        return Skills(power: elite || self == .powerAndTechnique ? 92 : 75,
                      speed: elite || self == .speed ? 92 : 75,
                      technique: elite || self == .powerAndTechnique ? 92 : 75,
                      awareness: elite || self == .awareness ? 92 : 75,
                      hands: elite || self == .hands ? 92 : 75,
                      stamina: 80)
    }
}

struct Receiving: Encodable {
    var playerSnaps = 0
    var calledPasses = 0
    var playerFirstReads = 0
    var throwsWithTarget = 0
    var totalPassYards = 0
    var playerTargets = 0
    var playerFirstTargets = 0
    var playerSecondTargets = 0
    var playerOutletTargets = 0
    var playerCatches = 0
    var playerYards = 0
    var playerAirYards = 0
    var chartedPlayerTargets = 0

    mutating func file(_ snap: PlayEvent, player: Int) {
        if snap.offensiveUnit.contains(player) { playerSnaps += 1 }
        guard let pass = snap.pass, snap.spike != true,
              [.completion, .incompletion, .interception, .sack, .scramble].contains(snap.kind) else { return }
        calledPasses += 1
        if snap.firstReadID == player { playerFirstReads += 1 }
        guard let target = snap.targetID, [.completion, .incompletion, .interception].contains(snap.kind) else { return }
        throwsWithTarget += 1
        if snap.kind == .completion { totalPassYards += snap.yards }
        guard target == player else { return }
        playerTargets += 1
        if pass.target == .outlet { playerOutletTargets += 1 }
        else if pass.secondRead?.targeted == true { playerSecondTargets += 1 }
        else { playerFirstTargets += 1 }
        if let airYards = pass.targetAirYards {
            playerAirYards += airYards
            chartedPlayerTargets += 1
        }
        if snap.kind == .completion {
            playerCatches += 1
            playerYards += snap.yards
        }
    }
}

struct Rushing: Encodable {
    var carries = 0
    var yards = 0
    var selectedPlayerCarries = 0
    var selectedPlayerYards = 0
    var selectedContactMarks = 0
    var selectedYardsAfterContact = 0
    var firstContactMarks = 0
    var yardsToFirstContact = 0
    var yardsAfterFirstContact = 0
    var selectedFirstContacts = 0
    var selectedMissedFirstContacts = 0
    var selectedClimbs = 0
    var selectedClimbsSealed = 0
    var selectedTackleFinishes = 0

    mutating func file(_ snap: PlayEvent, player: Int) {
        guard snap.handoffConcept != nil, snap.kind == .run || snap.kind == .fumble else { return }
        carries += 1
        yards += snap.yards
        if snap.carrierID == player {
            selectedPlayerCarries += 1
            selectedPlayerYards += snap.yards
        }
        if let first = snap.firstRunContact {
            if let depth = first.yardsFromLine {
                firstContactMarks += 1
                yardsToFirstContact += depth
                yardsAfterFirstContact += snap.yards - depth
                if snap.carrierID == player {
                    selectedContactMarks += 1
                    selectedYardsAfterContact += snap.yards - depth
                }
            }
            if first.defenderID == player {
                selectedFirstContacts += 1
                if first.escaped { selectedMissedFirstContacts += 1 }
            }
        }
        if let climb = snap.runRead?.climbingBlock, climb.linebackerID == player {
            selectedClimbs += 1
            if climb.blockerSealed { selectedClimbsSealed += 1 }
        }
        if let tackle = snap.tackle, tackle.playerID == player || tackle.assistID == player {
            selectedTackleFinishes += 1
        }
    }
}

struct GameSample: Encodable {
    let seed: UInt64
    let fixture, club, opponent, player: Int
    let home: Bool
    let position: Position
    let ratings: Ratings
    let pointsFor, pointsAgainst: Int
    var receiving = Receiving()
    var offense = Rushing()
    var defense = Rushing()
    var passingYardsAllowed = 0
    var defensiveSnaps = 0
}

let arguments = CommandLine.arguments.dropFirst()
guard arguments.count == 1 || arguments.count == 2,
      let seed = arguments.first.flatMap(UInt64.init) else {
    fputs("Usage: position-impact SEED [GAMES_PER_SEASON]\n", stderr)
    exit(2)
}
let maximum = arguments.count == 2 ? arguments.last.flatMap(Int.init) ?? 0 : 17
guard (1...17).contains(maximum) else {
    fputs("Choose 1 to 17 fixtures.\n", stderr)
    exit(2)
}

let career = Career(seed: seed, id: UUID(uuidString: "00000000-0000-4000-8000-000000000327")!)
let clubID = Int(seed % UInt64(career.clubs.count))
let fixtures = career.schedule.filter { $0.includes(clubID) }.prefix(maximum)
let positions: [Position] = [.lb]
let output = FileHandle.standardOutput
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]

for fixture in fixtures {
    let home = fixture.home == clubID
    let opponentID = home ? fixture.away : fixture.home
    let own = career.weeklyPlan(for: clubID, against: opponentID).team
    let opponent = career.weeklyPlan(for: opponentID, against: clubID).team
    let gameSeed = seed &* 65_537 &+ UInt64(fixture.id) &* 1_009
    for position in positions {
        guard let starter = own.depth(at: position).first(where: { $0.weeksOut == 0 }),
              let index = own.players.firstIndex(where: { $0.id == starter.id }) else {
            fatalError("\(own.name) has no healthy \(position.rawValue) starter")
        }
        let player = own.players[index].id
        for ratings in [Ratings.baseline, .awareness, .powerAndTechnique, .elite] {
            var club = own
            club.players[index].skills = ratings.skills
            var game = try FootballGame(home: home ? club : opponent, away: home ? opponent : club, seed: gameSeed)
            let record = game.finish()
            precondition(record.final)
            var row = GameSample(seed: seed, fixture: fixture.id, club: clubID, opponent: opponentID, player: player,
                                 home: home, position: position, ratings: ratings,
                                 pointsFor: home ? record.homePoints : record.awayPoints,
                                 pointsAgainst: home ? record.awayPoints : record.homePoints)
            for snap in record.events where snap.personnel != nil && snap.scrimmageTry == nil {
                if snap.offenseID == clubID {
                    row.receiving.file(snap, player: player)
                    row.offense.file(snap, player: player)
                } else {
                    if snap.defensiveUnit.contains(player) { row.defensiveSnaps += 1 }
                    if snap.kind == .completion { row.passingYardsAllowed += snap.yards }
                    row.defense.file(snap, player: player)
                }
            }
            output.write(try encoder.encode(row))
            output.write(Data([10]))
        }
    }
}
