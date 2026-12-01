import Foundation
@testable import PersonnelCore
let store = CareerDisk(directory: URL(fileURLWithPath: CommandLine.arguments[1]))
let g = try store.load(UUID(uuidString: CommandLine.arguments[2])!)
let m = g.market!, player = Int(CommandLine.arguments[3])!
let c = g.clubs.first { $0.players.contains { $0.id == player } }!
let camp = g.preseasonStatistics ?? [:], protected: Set<Int> = c.id == g.userClub ? g.campProtected ?? [] : []
var base: [Int: Double] = [:]
for a in c.players { base[a.id] = g.campReturnMerit(a, for: c, ledger: m) }
var baseline = Set<Int>()
for a in c.depth(at: .wr) {
    print(a.name, CampDepth.score(a, club: c, film: camp[a.id]), m.contracts[a.id]?.current ?? 0, m.contracts[a.id]?.releaseCharges.first ?? 0)
}
for merit in [0.0,1,2,3,3.2,4,5,5.6,7,8,9,10,12,16,20] {
    var effects = base
    effects[player,default: 0] += merit
    var plan = try CampDepth(club: c, film: camp, protected: protected, returnMerit: effects)
    let kept = try plan.affordableRoster(for: c, ledger: m, protected: protected)
    if merit == 0 { baseline = kept }
    let diff = c.players.filter { baseline.contains($0.id) != kept.contains($0.id) }
    print(merit, plan.slots[.wr] ?? 0, kept.contains(player), diff.map { $0.name }.joined(separator: " / "))
}
