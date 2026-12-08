import Foundation

// Linked only into the timing executable.
enum ReplacementFilmProbe {
    static var calls = 0
    static var reads = 0
    static var nanoseconds: UInt64 = 0
}

struct Sample: Encodable {
    let year, week, calls, reads: Int
    let replacementNS, advanceNS: UInt64
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]

func prepare(age: Int, directory: URL) throws {
    let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
    var career = Career(seed: 64511, id: id)
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true
    for season in 1...age {
        while !career.seasonEnded {
            if season == age, career.week == 5 {
                precondition(career.scheduledUpgradeReview)
                try encoder.encode(career).write(to: directory.appendingPathComponent("scheduled.json"))
            }
            if season == age, (6...18).contains(career.week), !career.scheduledUpgradeReview,
               !career.lostStarterReviews.isEmpty {
                try encoder.encode(career).write(to: directory.appendingPathComponent("injury.json"))
                return
            }
            try autoreleasepool { try career.advanceWeek() }
        }
        guard season < age else { break }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 1...6 { try autoreleasepool { try career.resolveMarketRound() } }
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let choice = career.draft?.board.lazy.filter({ $0.teamID == nil }).min(by: {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }) else { fatalError("Expected a draft selection") }
            try autoreleasepool { try career.chooseProspect(choice.id) }
        }
        try career.finishPreseason()
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
    }
    fatalError("No natural injury-only checkpoint in this season")
}

func advance(phase: String, input: URL, output: URL) throws {
    var career = try JSONDecoder().decode(Career.self, from: Data(contentsOf: input))
    precondition(!career.seasonEnded && career.market?.phase == .season)
    let year = career.year, week = career.week
    if phase == "scheduled" {
        precondition(week == 5 && career.scheduledUpgradeReview)
    } else {
        precondition(!career.scheduledUpgradeReview && !career.lostStarterReviews.isEmpty)
    }
    let started = DispatchTime.now().uptimeNanoseconds
    try autoreleasepool { try career.advanceWeek() }
    let advanced = DispatchTime.now().uptimeNanoseconds - started
    precondition(career.year == year && career.week == week + 1 && ReplacementFilmProbe.calls > 0)
    precondition(ReplacementFilmProbe.nanoseconds > 0 && ReplacementFilmProbe.nanoseconds <= advanced)
    try encoder.encode(career).write(to: output)
    let sample = Sample(year: year, week: week, calls: ReplacementFilmProbe.calls, reads: ReplacementFilmProbe.reads,
                        replacementNS: ReplacementFilmProbe.nanoseconds, advanceNS: advanced)
    print(String(decoding: try encoder.encode(sample), as: UTF8.self))
}

let arguments = CommandLine.arguments
if arguments.count == 4, arguments[1] == "prepare", let age = Int(arguments[2]), age > 0 {
    try prepare(age: age, directory: URL(fileURLWithPath: arguments[3], isDirectory: true))
} else if arguments.count == 5, ["scheduled", "injury"].contains(arguments[2]), arguments[1] == "advance" {
    try advance(phase: arguments[2], input: URL(fileURLWithPath: arguments[3]), output: URL(fileURLWithPath: arguments[4]))
} else {
    fatalError("Expected prepare AGE DIRECTORY or advance scheduled|injury INPUT OUTPUT")
}
