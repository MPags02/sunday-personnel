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
    }
}
let output = try JSONSerialization.data(withJSONObject: stats, options: [.prettyPrinted, .sortedKeys])
print(String(decoding: output, as: UTF8.self))
