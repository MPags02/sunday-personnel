import Foundation
@testable import PersonnelCore

struct OptionOutcome: Encodable {
    let seed: UInt64
    let draft, slot: Int
    let position: String
    let tier: String?
    let salary: Int?
    let outcome: String
}

let arguments = CommandLine.arguments
guard arguments.count == 3, let seasons = Int(arguments[1]), seasons > 0, let seed = UInt64(arguments[2]) else {
    fputs("Usage: option-study SEASONS SEED\n", stderr)
    exit(2)
}

let encoder = JSONEncoder()
var career = Career(seed: seed)
for _ in 0..<seasons {
    while !career.seasonEnded { try career.playWeek() }
    try career.openRetention()
    let draft = career.personnelYear - 3
    let picks = (career.draftArchive ?? [:]).values.filter {
        guard let slot = $0.draftSlot else { return false }
        return $0.collegeClassYear == draft && (1...32).contains(slot)
    }.sorted { ($0.draftSlot ?? 0) < ($1.draftSlot ?? 0) }
    try career.openFreeAgency()
    for _ in 0..<6 { try career.resolveMarketRound(settlingWaivers: true) }
    try career.beginDraft()
    try career.rollCalendar()
    for pick in picks {
        let option = career.fifthYearDecision(for: pick.id)
        let row = OptionOutcome(seed: seed, draft: draft, slot: pick.draftSlot!,
                                position: (option?.position ?? pick.athlete.position).rawValue,
                                tier: option?.tier.rawValue, salary: option?.salary,
                                outcome: option?.outcome.rawValue ?? "Unavailable")
        FileHandle.standardOutput.write(try encoder.encode(row))
        FileHandle.standardOutput.write(Data([10]))
    }
}
