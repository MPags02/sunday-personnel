import Foundation

struct HeldCatchCounts: Encodable {
    var catches = 0
    var actualAssists = 0
    var targetBracketAssists = 0
    var withChaseSafety = 0
    var withFreeSafety = 0
    var wouldHelpFromFreeLandmark = 0
    var wouldHelpFromAnyLandmark = 0
    var allRoles: [String: Int] = [:]
    var earliestRole: [String: Int] = [:]
}

struct GamebookCounts: Encodable {
    var tackled = 0
    var assisted = 0
}

enum DeepSafetyAudit {
    static var held: [String: HeldCatchCounts] = [:]
    static var activeEvent: Int?
    static var observations: [Int: () -> Void] = [:]

    static func record(air: Int, receiver: Athlete, primary: Athlete, targetMarker: Int, assignedSafety: Int?,
                       bracketSafety: Int?, bracketOnTarget: Bool, carrying: Int?, rotating: Int?, chase: OpenFieldChase?,
                       help: ReceptionHelpAssignments?, singleHigh: Bool, geometry: ThrowGeometry,
                       flight: Double, gain: Int, alignment: ReceiverAlignment?, shell: Coverage,
                       release: Double, seed: UInt64, goal: Int, pace: Double?,
                       contact: ReceptionHelpAssignments.HeldContact?, assister: Int?) {
        guard let event = activeEvent else { return }
        precondition(observations[event] == nil)
        observations[event] = {
            let depth = air < 30 ? "20–29" : "30+"
            let key = [depth, shell.rawValue, singleHigh ? "box safety down" : "box safety back",
                       assignedSafety == nil ? "no route safety" : "route safety"].joined(separator: " | ")
            held[key, default: HeldCatchCounts()].catches += 1
            if let assister {
                held[key, default: HeldCatchCounts()].actualAssists += 1
                if bracketOnTarget && assister == bracketSafety {
                    held[key, default: HeldCatchCounts()].targetBracketAssists += 1
                }
            }
            guard assignedSafety == nil, let chase, let help else { return }
            func role(of id: Int) -> String {
                if id == primary.id { return "primary tackler" }
                if id == targetMarker { return "target marker" }
                if id == bracketSafety { return bracketOnTarget ? "target bracket" : "another receiver's bracket" }
                if id == carrying { return "first route's marker" }
                if id == rotating { return "rotating underneath" }
                return "free deep safety"
            }
            let landmarks = chase.landmarks(shell: shell, release: release, seed: seed, yardsToGoal: goal).map(\.pursuer)
            if !landmarks.isEmpty { held[key, default: HeldCatchCounts()].withChaseSafety += 1 }
            let free = landmarks.filter { role(of: $0.defender.id) == "free deep safety" }
            if !free.isEmpty { held[key, default: HeldCatchCounts()].withFreeSafety += 1 }
            for spot in landmarks {
                held[key, default: HeldCatchCounts()].allRoles[role(of: spot.defender.id), default: 0] += 1
            }
            func possible(_ spots: [ReceptionPursuer]) -> Int? {
                ReceptionHelpAssignments(pursuers: spots, leftReceivers: help.leftReceivers, backID: help.backID)
                    .helper(receiver: receiver, primary: primary, geometry: geometry, flight: flight,
                            yardsAfterCatch: gain, safety: nil, alignment: alignment, shell: shell, release: release,
                            seed: seed, yardsToGoal: goal, deep: true, catchPace: pace, contact: contact)?.id
            }
            if possible(free) != nil { held[key, default: HeldCatchCounts()].wouldHelpFromFreeLandmark += 1 }
            if let any = possible(landmarks) {
                held[key, default: HeldCatchCounts()].wouldHelpFromAnyLandmark += 1
                held[key, default: HeldCatchCounts()].earliestRole[role(of: any), default: 0] += 1
            }
        }
    }
}

struct LeagueSummary: Encodable {
    let seed: UInt64
    let games: Int
    let held: [String: HeldCatchCounts]
    let gamebook: [String: GamebookCounts]
}

let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for seed in CommandLine.arguments.dropFirst().compactMap(UInt64.init) {
    DeepSafetyAudit.held = [:]
    let clubs = Career(seed: seed).clubs
    var gamebook: [String: GamebookCounts] = [:]
    for fixture in 0..<272 {
        let home = fixture % clubs.count
        let away = (home + 1 + fixture / clubs.count) % clubs.count
        var game = try FootballGame(home: clubs[home], away: clubs[away], seed: seed &* 1000 &+ UInt64(fixture))
        DeepSafetyAudit.observations.removeAll(keepingCapacity: true)
        for play in game.finish().events {
            guard play.kind == .completion, play.scoringTeam == nil, play.contactFumble == nil,
                  let air = play.pass?.targetAirYards, air >= 20, let tackle = play.tackle else { continue }
            DeepSafetyAudit.observations[play.id]?()
            let band = air < 30 ? "20–29" : "30+"
            gamebook[band, default: GamebookCounts()].tackled += 1
            if tackle.assistID != nil { gamebook[band, default: GamebookCounts()].assisted += 1 }
        }
    }
    let summary = LeagueSummary(seed: seed, games: 272, held: DeepSafetyAudit.held, gamebook: gamebook)
    print(String(decoding: try encoder.encode(summary), as: UTF8.self))
}
