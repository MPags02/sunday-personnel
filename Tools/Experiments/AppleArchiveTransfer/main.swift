import Foundation

let id = UUID(uuidString: "00000000-0000-4000-8000-000000000442")!
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
var career = Career(seed: 64_511, id: id)
let club = career.openings[1]
try career.acceptJob(club)
career.staffOffice?.secureJob = true

while !career.seasonEnded { try career.advanceWeek() }
try career.openRetention()
try career.openFreeAgency()
for _ in 1...6 { try career.resolveMarketRound() }
try career.beginDraft()
while career.market?.phase == .draft {
    guard let choice = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
        ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
    }) else { preconditionFailure("No prospect on the board") }
    try career.chooseProspect(choice.id)
}
try career.completeCampRoster(for: club)
try career.startNextSeason()
precondition(career.week == 1 && career.userClub == club)
try CareerDisk(directory: directory).save(career)
