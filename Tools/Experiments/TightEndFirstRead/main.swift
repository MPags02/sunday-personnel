import Foundation

enum TightEndStudyArm: String, CaseIterable, Encodable {
    case live, routeCallHeld, firstWindowHeld, bothHeld

    var holdsCall: Bool { self == .routeCallHeld || self == .bothHeld }
    var holdsWindow: Bool { self == .firstWindowHeld || self == .bothHeld }
}

enum TightEndStudyRating: String, CaseIterable, Encodable {
    case baseline, technique, power, powerAndTechnique, elite

    var skills: Skills {
        let elite = self == .elite
        return Skills(power: elite || self == .power || self == .powerAndTechnique ? 92 : 75,
                      speed: elite ? 92 : 75,
                      technique: elite || self == .technique || self == .powerAndTechnique ? 92 : 75,
                      awareness: elite ? 92 : 75, hands: elite ? 92 : 75, stamina: 80)
    }
}

enum TightEndStudy {
    static var player = -1
    static var arm = TightEndStudyArm.live
    static var calls = 0
    static var windows = 0

    static func callTechnique(_ receiver: Athlete, attached: Bool) -> Double {
        guard attached, receiver.id == player, arm.holdsCall, receiver.skills.technique != 75 else {
            return receiver.skills.technique
        }
        calls += 1
        return 75
    }

    static func windowSkills(_ receiver: Athlete) -> Skills {
        guard receiver.id == player, arm.holdsWindow, receiver.skills.technique != 75 else { return receiver.skills }
        windows += 1
        var skills = receiver.skills
        skills.technique = 75
        return skills
    }
}

struct TightEndPasses: Encodable {
    var called = 0
    var onField = 0
    var attached = 0
    var teamTightEndFirstReads = 0
    var playerFirstReads = 0
    var playerOpenFirstReads = 0
    var targetedPasses = 0
    var playerFirstTargets = 0

    mutating func file(_ snap: PlayEvent, pass: PassRecord, ends: [Int], player: Int) {
        called += 1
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

struct TightEndCalendar: Encodable {
    let seed: UInt64
    let player: Int
    let arm: TightEndStudyArm
    let rating: TightEndStudyRating
    var fixtures: [Int] = []
    var passes: [String: TightEndPasses] = [:]
    var heldCalls = 0
    var heldWindows = 0

    mutating func file(_ snap: PlayEvent) {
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
let career = Career(seed: seed, id: UUID(uuidString: "00000000-0000-4000-8000-000000000327")!)
let clubID = Int(seed % UInt64(career.clubs.count))
let fixtures = career.schedule.filter { $0.includes(clubID) }.prefix(maximum)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]

for arm in TightEndStudyArm.allCases {
    for rating in TightEndStudyRating.allCases {
        var calendar: TightEndCalendar?
        for fixture in fixtures {
            let home = fixture.home == clubID
            let opponentID = home ? fixture.away : fixture.home
            var club = career.weeklyPlan(for: clubID, against: opponentID).team
            let opponent = career.weeklyPlan(for: opponentID, against: clubID).team
            guard let starter = club.depth(at: .te).first(where: { $0.weeksOut == 0 }),
                  let index = club.players.firstIndex(where: { $0.id == starter.id }) else {
                fatalError("No healthy tight end in the scheduled lineup")
            }
            if calendar == nil { calendar = TightEndCalendar(seed: seed, player: starter.id, arm: arm, rating: rating) }
            guard var row = calendar, row.player == starter.id else { fatalError("The starter changed across fixtures") }
            row.fixtures.append(fixture.id)
            club.players[index].skills = rating.skills
            TightEndStudy.player = starter.id
            TightEndStudy.arm = arm
            TightEndStudy.calls = 0
            TightEndStudy.windows = 0
            let gameSeed = seed &* 65_537 &+ UInt64(fixture.id) &* 1_009
            var game = try FootballGame(home: home ? club : opponent, away: home ? opponent : club, seed: gameSeed)
            let record = game.finish()
            precondition(record.final)
            for snap in record.events where snap.offenseID == clubID { row.file(snap) }
            row.heldCalls += TightEndStudy.calls
            row.heldWindows += TightEndStudy.windows
            calendar = row
        }
        guard let calendar else { fatalError("No scheduled game was replayed") }
        print(String(decoding: try encoder.encode(calendar), as: UTF8.self))
    }
}
