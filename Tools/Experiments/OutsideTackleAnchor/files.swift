import Foundation
@testable import PersonnelCore

struct File: Encodable {
    let seed, id, rank: Int
    let name, read, strength, concern, source: String
    let anchor, feet: [Int]
    let soloSets: Int
    let few: Bool
}
var files: [File] = []
for seed in [106724, 106753, 106801, 106859] {
    var base = Career(seed: UInt64(seed))
    let club = base.openings.first!
    try base.acceptJob(club)
    let role = PlayerRole.options(at: .ot)[0]
    for prospect in base.draft!.board where prospect.athlete.position == .ot {
        var career = base
        try career.scout(prospect.id, method: .film, roleName: role.name)
        try career.scout(prospect.id, method: .workout)
        let filed = career.draft!.board.first { $0.id == prospect.id }!
        let readings = filed.individualRatings(observer: club)
        let report = filed.scoutingBrief(for: role, observer: club)
        func range(_ skill: PersonnelSkill) -> [Int] {
            let rating = readings.first { $0.id == skill.rawValue }!
            return [rating.low!, rating.high!]
        }
        let tape = filed.assignment(for: role)!
        files.append(File(seed:seed,id:prospect.id,rank:prospect.publicRank!,name:prospect.athlete.name,
                          read:report.takeaway,strength:report.strength ?? "",concern:report.concern ?? "",
                          source:report.source,anchor:range(.power),feet:range(.speed),soloSets:tape.reps,few:tape.limitedSoloSets))
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(files).write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
