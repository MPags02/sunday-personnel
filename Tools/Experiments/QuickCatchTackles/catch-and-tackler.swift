import Foundation
@testable import PersonnelCore

struct Witness: Encodable {
    let seed, week, snap, toGo, air, gain: Int
    let receiver, position, target: String
    let defender, tackler, screen, backRead, leverage: String?
    let first, open, helpTackle, beatFirst: Bool
}
let args=CommandLine.arguments
var rows=[Witness]()
for i in 0..<Int(args[1])! {
    let seed=Int(args[2])!+157*i
    var game=Career(seed:UInt64(seed))
    let job=game.openings[i%3]
    try game.acceptJob(job)
    while game.week<=18 {
        let week=game.week
        let played=game.schedule.contains{$0.week==week && $0.includes(job)}
        let who=Dictionary(uniqueKeysWithValues:game.clubs.flatMap(\.players).map{($0.id,$0)})
        try game.advanceWeek()
        guard played,let event=game.latestGame else {continue}
        for play in event.events where play.down==2 && (6...9).contains(play.toGo) && play.kind == .completion {
            guard let pass=play.pass,let air=pass.targetAirYards,(1...3).contains(play.toGo-air),
                  let receiverID=play.targetID,let receiver=who[receiverID] else {continue}
            rows.append(Witness(seed:seed,week:week,snap:play.id,toGo:play.toGo,air:air,gain:play.yards,
                receiver:receiver.name,position:receiver.position.rawValue,target:pass.target?.rawValue ?? "unfiled",
                defender:pass.catchPointDefenderID.flatMap{who[$0]?.name},tackler:(play.tackle?.playerID).flatMap{who[$0]?.name},
                screen:pass.screen?.rawValue,backRead:pass.backReadAlignment?.rawValue,leverage:pass.catchLeverage?.rawValue,
                first:play.firstDown || (play.points>=6 && play.scoringTeam==play.offenseID),open:pass.separated,
                helpTackle:pass.catchPursuit?.supportTacklerID != nil,beatFirst:pass.catchPursuit?.beatenDefenderID != nil))
        }
    }
}
try JSONEncoder().encode(rows).write(to:URL(fileURLWithPath:args[3]))
