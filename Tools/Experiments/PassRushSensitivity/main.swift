import Foundation

struct Duel {
    let protection, rush: Double
}

struct Measurement: Encodable {
    let attack: Attack
    let protection, rush: Double
    var plays = 0, threatsByTwoAndAHalf = 0, pressured = 0, chartedPressure = 0, sacks = 0
    var engagementSeconds = 0.0, threatSeconds = 0.0

    mutating func record(draw: Double, pass: PassEvidence) {
        plays += 1
        engagementSeconds += Passing.rushEngagement(protection: protection, rush: rush, draw: draw)
        threatSeconds += pass.pressureTime
        if pass.pressureTime <= 2.5 { threatsByTwoAndAHalf += 1 }
        if pass.pressured { pressured += 1 }
        if pass.chartedPressure { chartedPressure += 1 }
        if pass.result == .sacked { sacks += 1 }
    }
}

struct Study: Encodable {
    let engineRevision: String
    let firstSeed, seedsPerMatchup: Int
    let measurements: [Measurement]
}

func athlete(id: Int, position: Position) -> Athlete {
    Athlete(id: id, name: position.rawValue, position: position, age: 25,
            skills: Skills(power: 70, speed: 70, technique: 70, awareness: 70, hands: 70, stamina: 70),
            style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5))
}

func measure(_ duel: Duel, attack: Attack, seeds: Range<Int>) -> Measurement {
    let matchup = PassMatchup(quarterback: athlete(id: 1, position: .qb),
                              receiver: athlete(id: 2, position: .wr),
                              outlet: athlete(id: 3, position: .rb),
                              protection: duel.protection, rush: duel.rush,
                              coverage: 70, attack: attack, shell: .quarters, holdsOutlet: false)
    var measurement = Measurement(attack: attack, protection: duel.protection, rush: duel.rush)
    for sample in seeds {
        let seed = UInt64(sample)
        var random = RandomSource(seed: seed)
        _ = random.unit() // The first draw selects the receiver's depth in Passing.resolve.
        let contactDraw = random.unit()
        let pass = Passing.resolve(matchup, seed: seed)
        // The isolated matchup has one rush, no protection help, and the default edge width.
        let expected = Passing.rushArrival(protection: duel.protection, rush: duel.rush, draw: contactDraw)
        precondition(abs(pass.pressureTime - expected) < 0.000001, "The recorded threat clock must match the duel.")
        measurement.record(draw: contactDraw, pass: pass)
    }
    return measurement
}

@main
enum PassRushSensitivity {
    static func main() throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 2 else {
            fputs("Usage: pass-rush-sensitivity ENGINE_REVISION > results.json\n", stderr)
            exit(2)
        }
        let seeds = 326_001..<342_385
        let levels = [50.0, 60.0, 70.0, 80.0, 90.0]
        let duels = levels.map { Duel(protection: $0, rush: 70) }
            + levels.filter { $0 != 70 }.map { Duel(protection: 70, rush: $0) }
        let measurements = [Attack.quick, .spread].flatMap { attack in
            duels.map { measure($0, attack: attack, seeds: seeds) }
        }
        let study = Study(engineRevision: arguments[1], firstSeed: seeds.lowerBound,
                          seedsPerMatchup: seeds.count, measurements: measurements)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        FileHandle.standardOutput.write(try encoder.encode(study))
        FileHandle.standardOutput.write(Data([10]))
    }
}
