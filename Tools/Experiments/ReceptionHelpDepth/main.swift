import Foundation

struct HoldObservation {
    let duration: Double
    let uncappedDuration: Double
    let square: Double?
    let pace: Double?
    let safetyGap: Double?
    let safetyStartGap: Double?
    let safetyContactGap: Double?
    let usedDeepGeometry: Bool
    let assist: Int?
    let assistWithoutCap: Int?
    let supportingSafety: Int?
}

struct Counts: Encodable {
    var completions = 0
    var tackled = 0
    var assisted = 0
    var wentOut = 0
    var supported = 0
    var deepGeometry = 0
    var withHold = 0
    var withContact = 0
    var capShortened = 0
    var controlledAssists = 0
    var uncappedAssists = 0
    var supportingAssists = 0
    var heldSeconds = 0.0
    var uncappedSeconds = 0.0
    var safetyYards = 0.0
    var safetyStartYards = 0.0
    var safetyContactYards = 0.0
    var square = 0.0
    var pace = 0.0

    mutating func add(_ play: PlayEvent, hold: HoldObservation?) {
        completions += 1
        if play.ranOutOfBounds == true { wentOut += 1 }
        guard let tackle = play.tackle else { return }
        tackled += 1
        if tackle.assistID != nil { assisted += 1 }
        guard let hold else { return }
        withHold += 1
        if let leverage = hold.square, let speed = hold.pace {
            withContact += 1
            square += leverage
            pace += speed
        }
        heldSeconds += hold.duration
        uncappedSeconds += hold.uncappedDuration
        if hold.duration < hold.uncappedDuration - 0.000001 { capShortened += 1 }
        if hold.assist != nil { controlledAssists += 1 }
        if hold.assistWithoutCap != nil { uncappedAssists += 1 }
        if let gap = hold.safetyGap, let start = hold.safetyStartGap, let contact = hold.safetyContactGap,
           let safety = hold.supportingSafety {
            supported += 1
            safetyYards += gap
            safetyStartYards += start
            safetyContactYards += contact
            if hold.usedDeepGeometry { deepGeometry += 1 }
            if tackle.assistID == safety { supportingAssists += 1 }
        }
    }
}

enum ReceptionDepthAudit {
    static var activeEvent: Int?
    static var observations: [Int: HoldObservation] = [:]
    static var duplicates = 0

    static func record(_ trace: HoldObservation) {
        guard let id = activeEvent else { return }
        if observations[id] != nil { duplicates += 1 }
        observations[id] = trace
    }
}

func band(_ air: Int) -> String {
    switch air {
    case ..<0: return "behind line"
    case 0..<5: return "0–4"
    case 5..<10: return "5–9"
    case 10..<15: return "10–14"
    case 15..<20: return "15–19"
    case 20..<25: return "20–24"
    case 25..<30: return "25–29"
    case 30..<40: return "30–39"
    default: return "40+"
    }
}

struct Season: Encodable {
    let seed: UInt64
    let games: Int
    let duplicateObservations: Int
    let bands, yards, shells, angles, routes: [String: Counts]
}

let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for argument in CommandLine.arguments.dropFirst() {
    guard let seed = UInt64(argument) else { fatalError("Invalid career seed") }
    let clubs = Career(seed: seed).clubs
    var bands: [String: Counts] = [:]
    var yards: [String: Counts] = [:]
    var shells: [String: Counts] = [:]
    var angles: [String: Counts] = [:]
    var routes: [String: Counts] = [:]
    ReceptionDepthAudit.duplicates = 0
    for fixture in 0..<272 {
        let home = fixture % clubs.count
        let away = (home + 1 + fixture / clubs.count) % clubs.count
        var game = try FootballGame(home: clubs[home], away: clubs[away], seed: seed &* 1000 &+ UInt64(fixture))
        ReceptionDepthAudit.observations.removeAll(keepingCapacity: true)
        for play in game.finish().events {
            guard play.kind == .completion, play.scoringTeam == nil, play.contactFumble == nil,
                  let pass = play.pass, let air = pass.targetAirYards else { continue }
            let depth = band(air)
            let hold = ReceptionDepthAudit.observations[play.id]
            bands[depth, default: Counts()].add(play, hold: hold)
            if (15...34).contains(air) { yards[String(air), default: Counts()].add(play, hold: hold) }
            if let shell = play.coverage?.rawValue {
                let source = hold?.supportingSafety != nil ? "safety available" : "no safety observed"
                shells["\(depth) | \(shell) | \(source)", default: Counts()].add(play, hold: hold)
            }
            let angle: String
            if let square = hold?.square {
                angle = square < 1.0 / 3 ? "trailing" : square < 2.0 / 3 ? "side" : "square"
            } else {
                angle = "contact unobserved"
            }
            angles["\(depth) | \(angle)", default: Counts()].add(play, hold: hold)
            let route = pass.screen != nil ? "screen" : pass.target == .outlet ? "outlet" : pass.lookedDeep ? "deep read" : "underneath read"
            routes["\(depth) | \(route)", default: Counts()].add(play, hold: hold)
        }
    }
    let summary = Season(seed: seed, games: 272, duplicateObservations: ReceptionDepthAudit.duplicates,
                         bands: bands, yards: yards, shells: shells, angles: angles, routes: routes)
    print(String(decoding: try encoder.encode(summary), as: UTF8.self))
}
