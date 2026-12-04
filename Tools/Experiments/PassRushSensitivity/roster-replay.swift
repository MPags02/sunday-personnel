import Foundation
@testable import PersonnelCore

struct Outcome: Encodable {
    var plays = 0, earlyThreats = 0, pressures = 0, sacks = 0, scrambles = 0, interiorAssists = 0
    var totalThreatTime = 0.0

    mutating func record(_ pass: PassEvidence) {
        plays += 1
        totalThreatTime += pass.pressureTime
        if pass.pressureTime <= 2.5 { earlyThreats += 1 }
        if pass.pressured { pressures += 1 }
        if pass.result == .sacked { sacks += 1 }
        if pass.result == .scrambled { scrambles += 1 }
        if pass.interiorSupport != nil { interiorAssists += 1 }
    }
}

struct Cell: Encodable {
    let attack: Attack
    let sensitivity: Double
    let protectionOffset: Double
    var byOffense: [Outcome]
    var byDefense: [Outcome]

    init(attack: Attack, sensitivity: Double, trialOffset: Double, clubs: Int) {
        self.attack = attack
        self.sensitivity = sensitivity
        protectionOffset = sensitivity == 1 ? 0 : trialOffset
        byOffense = Array(repeating: Outcome(), count: clubs)
        byDefense = byOffense
    }

    mutating func sample(_ matchup: PassMatchup, offense: Int, defense: Int, seed: UInt64) {
        var trial = matchup
        trial.attack = attack
        // In Passing.resolve these two scores only enter the respective rush clocks.
        // Stretching the gap changes the engagement exponent while retaining the rusher's approach time.
        trial.protection += (trial.protection - trial.rush) * (sensitivity - 1) + protectionOffset
        if let inside = trial.interiorRush {
            let adjusted = inside.protection + (inside.protection - inside.rush) * (sensitivity - 1) + protectionOffset
            trial.interiorRush = (adjusted, inside.rush)
        }
        let pass = Passing.resolve(trial, seed: seed)
        byOffense[offense].record(pass)
        byDefense[defense].record(pass)
    }
}

struct RatingGaps: Encodable {
    var samples = 0
    var gapSum = 0.0, squaredGapSum = 0.0

    mutating func record(protection: Double, rush: Double) {
        let gap = protection - rush
        samples += 1
        gapSum += gap
        squaredGapSum += gap * gap
    }
}

struct League: Encodable {
    let seed: UInt64
    let edgeGaps, interiorGaps: RatingGaps
    let cells: [Cell]
}

struct Report: Encodable {
    let engineRevision: String
    let drawsPerPair: Int
    let trialProtectionOffset: Double
    let leagues: [League]
}

func neutralPlayer(_ id: Int, at position: Position) -> Athlete {
    Athlete(id: id, name: position.rawValue, position: position, age: 25,
            skills: Skills(power: 70, speed: 70, technique: 70, awareness: 70, hands: 70, stamina: 70),
            style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5))
}

func sampleMatchup(_ group: Formation, seed: UInt64) -> PassMatchup {
    var draw = RandomSource(seed: seed ^ 0x66e5d046e23493cd)
    let interior = group.interiorMatchup(overCenter: draw.unit() < 0.25)
    let edge = group.edgeMatchup
    var matchup = PassMatchup(quarterback: neutralPlayer(99_001, at: .qb),
                              receiver: neutralPlayer(99_002, at: .wr),
                              outlet: neutralPlayer(99_003, at: .rb),
                              protection: edge.protection, rush: edge.rush, coverage: 70,
                              attack: .quick, shell: .quarters, yardsToGoal: 65, holdsOutlet: false)
    matchup.interiorRush = (protection: interior.protection, rush: interior.rush)
    matchup.rushPersonnel = (edge: edge.rusher, inside: interior.rusher)
    matchup.interiorShade = draw.unit() < (interior.blocker.position == .c ? 0.49 : 0.34)
    matchup.edgeWidth = edge.rusher.style.vertical
    var support = RandomSource(seed: seed ^ 0xc1e5792b8222591d)
    matchup.lineSupport = group.lineSupport(for: interior, blitz: nil, staffInside: false, draw: &support)
    return matchup
}

func replay(_ leagueSeed: UInt64, drawsPerPair: Int, trialOffset: Double) throws -> League {
    let rosters = try Career(seed: leagueSeed).clubs.map(AvailableRoster.init)
    let attacks: [Attack] = [.quick, .spread]
    var cells = attacks.flatMap { attack in
        [1.0, 1.5, 2.0].map { Cell(attack: attack, sensitivity: $0, trialOffset: trialOffset, clubs: rosters.count) }
    }
    var edgeGaps = RatingGaps()
    var interiorGaps = RatingGaps()
    for offense in rosters.indices {
        for defense in rosters.indices where offense != defense {
            let formations = [false, true].map { leftEdge in
                Formation(attackers: rosters[offense], defenders: rosters[defense],
                          nickel: true, heavy: false, targetDraw: 0.4, leftEdge: leftEdge,
                          offensiveWear: [:], defensiveWear: [:])
            }
            for offset in 0..<drawsPerPair {
                let seed = leagueSeed * 65_536 + UInt64(offset)
                let matchup = sampleMatchup(formations[offset % formations.count], seed: seed)
                edgeGaps.record(protection: matchup.protection, rush: matchup.rush)
                if let inside = matchup.interiorRush {
                    interiorGaps.record(protection: inside.protection, rush: inside.rush)
                }
                for index in cells.indices {
                    cells[index].sample(matchup, offense: offense, defense: defense, seed: seed)
                }
            }
        }
    }
    return League(seed: leagueSeed, edgeGaps: edgeGaps, interiorGaps: interiorGaps, cells: cells)
}

@main
enum RosterReplay {
    static func main() throws {
        let arguments = CommandLine.arguments
        let trialOffset = arguments.count == 3 ? Double(arguments[2]) : 0
        guard (2...3).contains(arguments.count), let trialOffset, trialOffset.isFinite else {
            fputs("Usage: pass-rush-roster-replay ENGINE_REVISION [TRIAL_PROTECTION_OFFSET] > roster-results.json\n", stderr)
            exit(2)
        }
        let drawsPerPair = 32
        let leagues = try [UInt64(32601), 32602, 32603, 32611, 32612, 32613].map {
            try replay($0, drawsPerPair: drawsPerPair, trialOffset: trialOffset)
        }
        let report = Report(engineRevision: arguments[1], drawsPerPair: drawsPerPair,
                            trialProtectionOffset: trialOffset, leagues: leagues)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        FileHandle.standardOutput.write(try encoder.encode(report))
        FileHandle.standardOutput.write(Data([10]))
    }
}
