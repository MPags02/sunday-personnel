import CryptoKit
import Foundation

private let careerID = UUID(uuidString: "00000000-0000-4000-8000-000000005445")!

private struct PickTiming: Encodable {
    let slot, owner, selected: Int
    let rival, final: Bool
    let simulationNS, saveNS: UInt64
}

private struct Sample: Encodable {
    let age: Int
    let arm: String
    let checkpoint: String
    let final: String
    let picks: [PickTiming]
}

private func digest(_ bytes: Data) -> String {
    SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
}

private func folder(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }

private func canonical(_ career: Career) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(career)
}

private func publicChoice(_ career: Career) -> Int {
    guard let board = career.draft, let choice = board.board.lazy.filter({ $0.teamID == nil }).min(by: {
        ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
    }) else { fatalError("No prospect on the board") }
    return choice.id
}

private func prepare(in directory: URL) throws {
    var career = Career(seed: 64511, id: careerID)
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true
    for season in 1...30 {
        while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 1...6 { try autoreleasepool { try career.resolveMarketRound() } }
        if season == 1 || season == 30 {
            var watched = career
            try watched.beginDraft(live: true)
            let disk = CareerDisk(directory: directory.appendingPathComponent(String(season), isDirectory: true))
            try disk.save(watched)
            let restored = try disk.resume(careerID)
            precondition(restored.notice == nil && restored.career == watched)
            print("Verified the saved live draft at season \(season).")
            fflush(stdout)
        }
        if season == 30 { break }
        try career.beginDraft()
        while career.market?.phase == .draft { try autoreleasepool { try career.chooseProspect(publicChoice(career)) } }
        try career.finishPreseason()
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
        if season % 5 == 0 {
            print("Completed preparation for season \(season).")
            fflush(stdout)
        }
    }
}

private func measure(checkpoint: URL, scratch: URL, age: Int, arm: String) throws {
    let restored = try CareerDisk(directory: checkpoint).resume(careerID)
    var career = restored.career
    guard restored.notice == nil, let user = career.userClub, career.draft?.live == true,
          career.market?.phase == .draft else { fatalError("Expected a saved live draft.") }
    let input = try digest(canonical(career))
    let disk = CareerDisk(directory: scratch)
    try disk.save(career)
    let session = DraftPickSession()
    var picks: [PickTiming] = []
    while career.market?.phase == .draft {
        guard let board = career.draft, let owner = board.onClock?.owner else { fatalError("Missing the live clock.") }
        let rival = owner != user
        let started = DispatchTime.now().uptimeNanoseconds
        var next = career
        try autoreleasepool {
            if !rival {
                try next.chooseProspect(publicChoice(next))
            } else if arm == "cached" {
                try session.advance(&next)
            } else {
                try next.advanceDraftOnePick()
            }
        }
        let savedStart = DispatchTime.now().uptimeNanoseconds
        try autoreleasepool { try disk.save(next) }
        let savedEnd = DispatchTime.now().uptimeNanoseconds
        guard let result = next.draft, result.cursor == board.cursor + 1, let selected = result.selected.last?.id
        else { fatalError("The watched clock must advance by exactly one selection.") }
        picks.append(.init(slot: result.cursor, owner: owner, selected: selected, rival: rival,
                           final: next.market?.phase == .camp, simulationNS: savedStart - started, saveNS: savedEnd - savedStart))
        career = next
    }
    let settled = try disk.resume(careerID)
    precondition(settled.notice == nil && settled.career == career && career.market?.phase == .camp)
    precondition(picks.last?.final == true && picks.filter(\.rival).count > 100)
    let sample = Sample(age: age, arm: arm, checkpoint: input, final: try digest(canonical(career)), picks: picks)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    print(String(decoding: try encoder.encode(sample), as: UTF8.self))
}

let args = CommandLine.arguments
if args.count == 3, args[1] == "prepare" {
    try prepare(in: folder(args[2]))
} else if args.count == 6, args[1] == "measure", let age = Int(args[4]), ["cold", "cached"].contains(args[5]) {
    try measure(checkpoint: folder(args[2]), scratch: folder(args[3]), age: age, arm: args[5])
} else {
    fatalError("Expected prepare DIRECTORY or measure CHECKPOINT SCRATCH AGE cold|cached.")
}
