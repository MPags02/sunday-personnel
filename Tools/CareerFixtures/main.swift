import Foundation

// Builds the frozen careers the iPhone UI tests start from. Compile this driver with the game's
// sources (see generate.sh). Each recipe repeats what the test used to do by hand from a seed.

struct Recipe {
    let name: String
    let id: String
    let summary: String
    let build: (UUID) throws -> Career
}

enum FixtureError: Error, CustomStringConvertible {
    case missing(String)
    var description: String {
        switch self { case .missing(let what): return what }
    }
}

/// The first offer on the job board, as `firstJob(in:)` taps it.
func firstJob(_ career: Career) -> Int { career.openings[0] }

/// The offer with the most cap room, as `roomiestJob(in:)` taps it.
func roomiestJob(_ career: Career) throws -> Int {
    guard let market = career.market else { throw FixtureError.missing("No market for the job board.") }
    return career.openings.max { market.cap - market.committed(career.clubs[$0]) < market.cap - market.committed(career.clubs[$1]) }!
}

func hired(seed: UInt64, id: UUID, job: (Career) throws -> Int = { firstJob($0) }) throws -> Career {
    var career = try Career.firstAppointment(seed: seed, id: id)
    try career.acceptJob(try job(career))
    return career
}

let recipes: [Recipe] = [
    Recipe(name: "week1-31", id: "5D0E0001-0000-4000-8000-000000000031",
           summary: "Seed 31, first offer accepted, week 1.") { try hired(seed: 31, id: $0) },
    Recipe(name: "week1-650", id: "5D0E0001-0000-4000-8000-000000000650",
           summary: "Seed 650, first offer accepted, week 1.") { try hired(seed: 650, id: $0) },
    Recipe(name: "week1-918", id: "5D0E0001-0000-4000-8000-000000000918",
           summary: "Seed 918, offer with the most cap room accepted, week 1.") { try hired(seed: 918, id: $0, job: roomiestJob) },
    Recipe(name: "week1-72431", id: "5D0E0001-0000-4000-8000-000000072431",
           summary: "Seed 72431, first offer accepted, week 1 with a game to watch.") { id in
        let career = try hired(seed: 72431, id: id)
        guard career.schedule.contains(where: { $0.week == 1 && $0.includes(career.userClub!) }) else {
            throw FixtureError.missing("The club has a bye in week 1.")
        }
        return career
    },
    Recipe(name: "week1-111428", id: "5D0E0001-0000-4000-8000-000000111428",
           summary: "Seed 111428, first offer accepted, week 1.") { try hired(seed: 111428, id: $0) },
    Recipe(name: "week2-918", id: "5D0E0002-0000-4000-8000-000000000918",
           summary: "Seed 918, offer with the most cap room accepted, week 1 played.") { id in
        var career = try hired(seed: 918, id: id, job: roomiestJob)
        try career.advanceWeek()
        return career
    },
    Recipe(name: "injury-26901", id: "5D0E0003-0000-4000-8000-000000026901",
           summary: "Seed 26901, first offer accepted, played until a week with a new starter injury.") { id in
        var career = try hired(seed: 26901, id: id)
        for _ in 1...17 {
            try career.advanceWeek()
            if career.weeklyStarterInjuries(for: career.userClub!) != nil { return career }
        }
        throw FixtureError.missing("No starter injury in the first 17 weeks.")
    },
    Recipe(name: "review-731", id: "5D0E0004-0000-4000-8000-000000000731",
           summary: "Seed 731, first offer accepted, regular season and playoffs played to the season review.") { id in
        var career = try hired(seed: 731, id: id)
        // The office repeats "To season review" through each calendar pause.
        for _ in 0..<40 where !career.seasonEnded { try career.advance(to: 23) }
        guard career.seasonEnded, career.market?.phase == .review else { throw FixtureError.missing("The season did not reach its review.") }
        return career
    }
]

let arguments = Array(CommandLine.arguments.dropFirst())
guard let output = arguments.first else {
    print("usage: career-fixtures OUTPUT_DIRECTORY [fixture ...]")
    print(recipes.map { "  \($0.name) · \($0.summary)" }.joined(separator: "\n"))
    exit(2)
}
let wanted = Set(arguments.dropFirst())
let unknown = wanted.subtracting(recipes.map(\.name))
guard unknown.isEmpty else {
    print("Unknown fixtures: \(unknown.sorted().joined(separator: ", "))")
    exit(2)
}
let destination = URL(fileURLWithPath: output, isDirectory: true)
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("career-fixtures-\(UUID().uuidString)", isDirectory: true)
defer { try? FileManager.default.removeItem(at: scratch) }

for recipe in recipes where wanted.isEmpty || wanted.contains(recipe.name) {
    let started = Date()
    let id = UUID(uuidString: recipe.id)!
    let career = try recipe.build(id)
    // Write through the same save path a player's device uses, then store those exact bytes compressed.
    let disk = CareerDisk(directory: scratch)
    try disk.save(career)
    let saved = try Data(contentsOf: scratch.appendingPathComponent(id.uuidString).appendingPathExtension("career"))
    let packed = try (saved as NSData).compressed(using: .lzma) as Data
    let file = destination.appendingPathComponent("\(recipe.name).career.lzma")
    try packed.write(to: file, options: .atomic)
    let seconds = String(format: "%.1f", Date().timeIntervalSince(started))
    print("\(recipe.name): \(saved.count / 1_000) KB saved, \(packed.count / 1_000) KB packed, \(seconds) s")
}
