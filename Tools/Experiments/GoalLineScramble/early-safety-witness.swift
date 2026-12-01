import Foundation
@testable import PersonnelCore
let calendar = 616121
let league = Career(seed: UInt64(calendar))
let selected = [27:81,194:41]
func describe(_ player: Athlete?) -> String {
    guard let p = player else { return "unavailable" }
    return "\(p.name) (\(p.id), \(p.position.rawValue))"
}
for fixture in league.schedule where selected[fixture.id] != nil {
    var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                seed: UInt64(calendar * 1000 + fixture.id))
    var calls: [Int:(PassMatchup,UInt64)] = [:]
    game.observePass = { _, id, look, seed in calls[id] = (look,seed) }
    let book = game.finish()
    guard let event = book.events.first(where: { $0.id == selected[fixture.id] }), event.pass?.result == .scrambled else { continue }
    guard let pass = event.pass, let (look,seed) = calls[event.id] else { continue }
    let middle = look.scrambleSupport?.middle, edge = look.scrambleSupport?.edge
    let cover = pass.scrambleLane == .edge ? edge : middle
    let high = look.highSafeties.first { $0.id != look.duties?.short.id && $0.id != look.duties?.outlet.id && $0.id != look.blitz?.rusher.id }
    var finishDraw = RandomSource(seed: seed ^ 0x2c1d9aa97d438a33)
    let ground = finishDraw.unit(), beats = finishDraw.unit()
    let cushion = look.shell == .quarters ? 3.1 : look.shell == .disguise ? 2.2 : 1.6
    let rally = ((cover?.skills.awareness ?? 68)-68)*0.027
    let lowerBoundFirst = max(1,Int(floor(cushion + ground*5.2-rally)))
    let upperBoundFirst = max(1,Int(floor(cushion + 1.7 + ground*5.2-rally)))
    let overtake = chance(0.28 + (look.quarterback.skills.speed - (cover?.skills.speed ?? 70))*0.005 + (pass.scrambleLane == .edge ? 0.065 : 0))
    var former = look
    former.highSafeties = []
    let formerPlay = Passing.resolve(former,seed:seed)
    print("Game \(fixture.id) play \(event.id) \(event.downAndSpot), Q\(event.quarter) \(event.seconds), \(describe(look.quarterback)), \(event.yards) yd / \(event.points) points. Prior \(formerPlay.result.rawValue) \(formerPlay.yards) yd.")
    print("  \(look.shell) \(pass.scrambleLane?.rawValue ?? "Unknown") lane, \(pass.actionTime)s, \(pass.cleanPocketRunDepth ?? ThrowGeometry.pocket(airYards:0, alignment:.slot, releaseTime:Passing.releaseTime(look.quarterback,window:pass.routeTime), seed:seed).depthBehindLine) yd deep. Underneath \(describe(cover)). High \(describe(high)).")
    print("  Beat underneath defender? \(beats<overtake). Geometric range of estimated first-meeting spot \(lowerBoundFirst)–\(upperBoundFirst), goal \(look.yardsToGoal); tackle \(String(describing: event.tackle)), slide \(pass.scrambleSlide == true), exit \(event.ranOutOfBounds == true)")
}
