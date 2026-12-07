import Foundation

let buyer = 0
let veteran = 1053
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let decoder = PropertyListDecoder()
var failures = 0

for week in [16, 17] {
    let input = directory.appendingPathComponent("week-\(week).plist")
    var career = try decoder.decode(Career.self, from: Data(contentsOf: input))
    guard career.week == week, career.lostStarterReviews[buyer]?.contains(.p) == true,
          let ledger = career.market, let player = ledger.freeAgents.first(where: { $0.id == veteran }) else {
        fatalError("Missing the recorded lost starter or replacement in Week \(week)")
    }
    let club = career.clubs[buyer]
    let signing = try career.signingOpening(in: ledger, club: club, for: player, releasing: nil)
    let room = career.offerRoom(in: ledger, opening: signing, position: .p, years: 1)[0]
    let original = (ledger.bonusProration ?? [:]).filter { $0.value.club == buyer }
    try career.advanceWeek()
    guard let settled = career.market else { fatalError("Missing the settled control market in Week \(week)") }
    let posted = settled.signings?[veteran]
    let currentWinner = posted.flatMap { $0.week == week ? $0.club : nil }
    let final = (settled.bonusProration ?? [:]).filter { $0.value.club == buyer }
    print("Control Week \(week) · initial room \(room), fresh winner \(currentWinner.map(String.init) ?? "none"), added conversions \(final.count - original.count)")
    if currentWinner == buyer || final != original {
        failures += 1
        print("Control Week \(week) unexpectedly found a way to fund the buyer")
    }
}
print("Before Payroll replay failures \(failures)")
exit(failures == 0 ? 0 : 1)
