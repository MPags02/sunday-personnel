import Foundation
@testable import PersonnelCore

// Change the actual first/second/outlet marker's hands, keeping the play, QB and release the same.
// Exclude other arriving defenders and named brackets so another player's catching never changes.
func markerHands(_ hands: Double, player id: Int, in match: PassMatchup) -> PassMatchup {
    var altered = match
    if altered.duties?.short.id == id { altered.duties?.short.skills.hands = hands }
    if altered.duties?.deep.id == id { altered.duties?.deep.skills.hands = hands }
    if altered.duties?.outlet.id == id { altered.duties?.outlet.skills.hands = hands }
    if let second = altered.secondRoute, second.defender.id == id {
        var defender = second.defender
        defender.skills.hands = hands
        altered.secondRoute = SecondRoute(receiver: second.receiver, defender: defender, deep: second.deep)
    }
    return altered
}

let source = Career(seed: 51272)
var stats: [String: Int] = [:]
var exactCalls: [String: [String]] = [:]
let saveNamedArrivals = CommandLine.arguments.count > 2
// Do not depend on a process-randomized Swift Hashable seed when matching two engine builds.
func signature(_ value: String) -> String {
    let hash = value.utf8.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
    return String(hash, radix: 16)
}
for fixture in source.schedule where fixture.week <= 18 {
    var fixtureSeed = UInt64(714073) + UInt64(fixture.id) * 53
    if let argument = CommandLine.arguments.dropFirst().first, let offset = UInt64(argument) { fixtureSeed += offset }
    var game = try FootballGame(home: source.clubs[fixture.home], away: source.clubs[fixture.away], seed: fixtureSeed)
    var matched: (PassMatchup, UInt64)?
    game.observePass = { _, _, match, draw in matched = (match, draw) }
    while !game.record.final {
        matched = nil
        guard let snap = game.advance(), let pass = snap.pass, let (match, ball) = matched,
              ["caught", "incomplete", "intercepted"].contains(pass.result.rawValue),
              let id = snap.targetDefender, match.screen == nil, match.bracket == nil,
              pass.catchPointDefenderID == nil || pass.catchPointDefenderID == id else { continue }
        guard [match.duties?.short.id, match.duties?.deep.id, match.duties?.outlet.id,
               match.secondRoute?.defender.id].contains(id) else { continue }
        let weak = Passing.resolve(markerHands(45, player: id, in: match), seed: ball)
        let strong = Passing.resolve(markerHands(90, player: id, in: match), seed: ball)
        precondition(weak.target == strong.target && weak.targetAirYards == strong.targetAirYards
            && weak.pressureTime == strong.pressureTime && weak.actionTime == strong.actionTime
            && weak.targetOpen == strong.targetOpen)
        let read = pass.target == .outlet ? "outlet" : pass.secondRead?.targeted == true ? "second" : "first"
        stats["throws", default: 0] += 1
        stats[read + " throws", default: 0] += 1
        stats["weak " + weak.result.rawValue, default: 0] += 1
        stats["strong " + strong.result.rawValue, default: 0] += 1
        if weak.result == .intercepted { stats[read + " weak interceptions", default: 0] += 1 }
        if strong.result == .intercepted { stats[read + " strong interceptions", default: 0] += 1 }
        if pass.catchPointDefenderID == id { stats["named arrival", default: 0] += 1 }
        if weak.breakupContact != strong.breakupContact { stats["breakup contact changed", default: 0] += 1 }
        if weak.result != strong.result { stats["result changed", default: 0] += 1 }
        if saveNamedArrivals && pass.catchPointDefenderID == id {
            let key = signature("\(match) · \(ball)")
            let value = [String(id), String(match.quarterback.id), read, String(pass.targetAirYards ?? 0),
                         weak.result.rawValue, strong.result.rawValue, pass.result.rawValue]
            var observed = value
            #if SECURE_SWEEP
            if pass.interceptionAttemptID == id {
                let marker = [match.duties?.short, match.duties?.deep, match.duties?.outlet,
                              match.secondRoute?.defender].compactMap { $0 }.first { $0.id == id }!
                observed.append(String(marker.skills.hands))
                for delta in [0, 4, 8, 12, 16, 20] {
                    let alternative = markerHands(marker.skills.hands - Double(delta), player: id, in: match)
                    observed.append(Passing.resolve(alternative, seed: ball).result.rawValue)
                }
            }
            #endif
            precondition(exactCalls[key] == nil || exactCalls[key] == observed)
            exactCalls[key] = observed
        }
    }
    for event in game.record.events {
        guard event.targetID != nil, let pass = event.pass, let air = pass.targetAirYards,
              [.caught, .intercepted, .incomplete].contains(pass.result) else { continue }
        let band = air < 0 ? "behind line" : air <= 5 ? "0-5" : air <= 12 ? "6-12" : air <= 19 ? "13-19" : "20+"
        let groups = air < 100 - event.spot ? ["depth ", "field depth "] : ["depth "]
        for group in groups {
            let prefix = group + band
            stats[prefix + " targets", default: 0] += 1
            if pass.result == .caught { stats[prefix + " catches", default: 0] += 1 }
            if pass.result == .intercepted { stats[prefix + " interceptions", default: 0] += 1 }
            if pass.breakupByID != nil { stats[prefix + " breakups", default: 0] += 1 }
        }
    }
    stats["fixtures", default: 0] += 1
    stats["league points", default: 0] += game.record.homePoints + game.record.awayPoints
    for line in game.record.players.values {
        stats["league INT", default: 0] += line.interceptionsMade ?? 0
        stats["league PBU", default: 0] += line.passBreakups ?? 0
        stats["league attempts", default: 0] += line.attempts
        stats["league passing TD", default: 0] += line.passTD
        stats["league passing yards", default: 0] += line.passYards
    }
}
if saveNamedArrivals {
    let encoded = try JSONSerialization.data(withJSONObject: exactCalls, options: [.sortedKeys])
    try encoded.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
}
let output = try JSONSerialization.data(withJSONObject: stats, options: [.prettyPrinted, .sortedKeys])
print(String(decoding: output, as: UTF8.self))
