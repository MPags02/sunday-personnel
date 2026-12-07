import Foundation

enum SkillLevel: String, Codable, CaseIterable {
    case baseline, elite

    var skills: Skills {
        let grade: Double = self == .baseline ? 75 : 92
        return Skills(power: grade, speed: grade, technique: grade, awareness: grade, hands: grade, stamina: 80)
    }
}

enum ReadVariant: String, CaseIterable {
    case baseline, window, otherExecution, full

    var window: SkillLevel { self == .window || self == .full ? .elite : .baseline }
    var execution: SkillLevel { self == .otherExecution || self == .full ? .elite : .baseline }

    func resolve(_ matchup: PassMatchup, seed: UInt64) -> PassEvidence {
        var snap = matchup
        snap.receiver.skills = execution.skills
        return Passing.resolve(snap, seed: seed, firstWindowSkills: window.skills, onTackle: { _ in })
    }
}

struct ReadCounts: Codable {
    var open = 0
    var firstTargets = 0
    var firstCatches = 0
    var receivingYards = 0
    var sacks = 0
    var depthChanges = 0
    var hotChanges = 0

    mutating func add(_ read: PassEvidence, comparedWith recorded: PassEvidence) {
        if read.separated { open += 1 }
        if read.result == .sacked { sacks += 1 }
        if read.lookedDeep != recorded.lookedDeep { depthChanges += 1 }
        if read.hotAnswer != recorded.hotAnswer { hotChanges += 1 }
        let primary = read.target != nil && read.target != .outlet && read.secondRead?.targeted != true
        if primary {
            firstTargets += 1
            if read.result == .caught {
                firstCatches += 1
                receivingYards += read.yards
            }
        }
    }
}

struct ReadBand: Codable {
    var reads = 0
    var variants: [String: ReadCounts] = [:]

    mutating func file(_ evidence: [ReadVariant: PassEvidence], comparedWith recorded: PassEvidence) {
        reads += 1
        for variant in ReadVariant.allCases {
            variants[variant.rawValue, default: ReadCounts()].add(evidence[variant]!, comparedWith: recorded)
        }
    }
}

struct FixtureResult: Codable {
    let id, starter, homePoints, awayPoints: Int
    let tape: String?
}

struct CalendarResult: Codable {
    let seed: UInt64
    let audience: String
    let liveSkill: SkillLevel
    var fixtures: [FixtureResult] = []
    var observed = 0
    var verified = 0
    var penalties = 0
    var scrimmageTries = 0
    var bands: [String: ReadBand] = [:]

    mutating func file(_ game: GameRecord, starter: Int, fixture: Int, tape: String?, liveReads: [Int: [ReadVariant: PassEvidence]]) {
        fixtures.append(FixtureResult(id: fixture, starter: starter, homePoints: game.homePoints, awayPoints: game.awayPoints, tape: tape))
        let events = Dictionary(uniqueKeysWithValues: game.events.map { ($0.id, $0) })
        for (id, variants) in liveReads {
            observed += 1
            guard let play = events[id] else { fatalError("Missing recorded event \(fixture)/\(id)") }
            if play.scrimmageTry != nil { scrimmageTries += 1; continue }
            guard let recorded = play.pass else {
                precondition(play.kind == .defensivePenalty || play.kind == .offensivePenalty,
                             "Unmatched resolver call \(fixture)/\(id): \(play.kind)")
                penalties += 1
                continue
            }
            let original = variants[liveSkill == .elite ? .full : .baseline]!
            precondition(play.firstReadID == starter && sameRead(original, recorded), "Replayed read differs for \(fixture)/\(id)")
            let depth = recorded.lookedDeep ? "deep" : "short"
            guard let slots = play.personnel?.offenseSlots, slots.count == play.offensiveUnit.count else {
                fatalError("Missing personnel assignments for \(fixture)/\(id)")
            }
            let attached = zip(play.offensiveUnit, slots).contains { player, slot in player == starter && slot == .te }
            let alignment = attached ? "attached" : "detached"
            bands["all", default: ReadBand()].file(variants, comparedWith: recorded)
            bands["\(alignment)-\(depth)", default: ReadBand()].file(variants, comparedWith: recorded)
            verified += 1
        }
        precondition(observed == verified + penalties + scrimmageTries)
    }
}

// The game adds attribution fields and flags after resolving. Compare the values
// determined by the resolver before those gamebook edits.
func sameRead(_ a: PassEvidence, _ b: PassEvidence) -> Bool {
    a.lookedDeep == b.lookedDeep && a.target == b.target && a.routeTime == b.routeTime &&
        a.pressureTime == b.pressureTime && a.actionTime == b.actionTime && a.separated == b.separated &&
        a.pressured == b.pressured && a.result == b.result && a.yards == b.yards &&
        a.targetAirYards == b.targetAirYards && a.secondRead?.targeted == b.secondRead?.targeted
}

let args = CommandLine.arguments
guard args.count == 3 || args.count == 4,
      let seed = UInt64(args[1]), let games = Int(args[2]), (1...17).contains(games),
      args.count == 3 || args[3] == "control" else {
    fatalError("Usage: frozen-reads SEED GAMES [control]")
}
let control = args.count == 4
let rival = Career(seed: seed, id: UUID(uuidString: "00000000-0000-4000-8000-000000000327")!)
precondition(!rival.openings.isEmpty)
let clubID = rival.openings[Int(seed % UInt64(rival.openings.count))]
var hired = rival
try hired.acceptJob(clubID)
let fixtures = rival.schedule.filter { $0.includes(clubID) }.prefix(games)
precondition(fixtures.count == games)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]

for (audience, career) in [("rival", rival), ("gm", hired)] {
    for level in SkillLevel.allCases {
        var calendar = CalendarResult(seed: seed, audience: audience, liveSkill: level)
        for fixture in fixtures {
            let home = fixture.home == clubID
            var team = career.weeklyPlan(for: clubID, against: home ? fixture.away : fixture.home).team
            let opponent = career.weeklyPlan(for: home ? fixture.away : fixture.home, against: clubID).team
            let starter = team.depth(at: .te).first { $0.weeksOut == 0 }!
            let slot = team.players.firstIndex { $0.id == starter.id }!
            team.players[slot].skills = level.skills
            let gameSeed = seed &* 65_537 &+ UInt64(fixture.id) &* 1_009
            var match = try FootballGame(home: home ? team : opponent, away: home ? opponent : team, seed: gameSeed,
                                         roof: StadiumRoof.of(club: fixture.home))
            var observed: [Int: [ReadVariant: PassEvidence]] = [:]
            if !control {
                match.observePass = { offense, id, matchup, draw in
                    guard offense == clubID, matchup.receiver.id == starter.id else { return }
                    let variants = Dictionary(uniqueKeysWithValues: ReadVariant.allCases.map { ($0, $0.resolve(matchup, seed: draw)) })
                    precondition(observed.updateValue(variants, forKey: id) == nil, "Duplicate resolver event \(fixture.id)/\(id)")
                }
            }
            let record = match.finish()
            precondition(record.final)
            let tape: String?
            if games <= 2 {
                let data = try encoder.encode(record.events)
                let hash = data.reduce(14_695_981_039_346_656_037 as UInt64) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
                tape = String(hash, radix: 16)
            } else { tape = nil }
            calendar.file(record, starter: starter.id, fixture: fixture.id, tape: tape, liveReads: observed)
        }
        print(String(decoding: try encoder.encode(calendar), as: UTF8.self))
    }
}
