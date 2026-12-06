import Foundation

let arguments = CommandLine.arguments
let id = UUID(uuidString: "00000000-0000-4000-8000-000000000444")!

func folder(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }

struct Walkthrough: Encodable {
    let career: UUID
    let game: Int
    let gameYear: Int
    let boxTitle: String
    let boxPlayer: Int
    let boxPlayerName: String
    let retiree: Int
    let retireeName: String
    let statYear: Int
    let statHeadline: String
}

guard arguments.count >= 2 else { fatalError("Supply a fixture command") }
switch arguments[1] {
case "prepare":
    guard (arguments.count == 4 || arguments.count == 5), let targetAge = Int(arguments[3]) else {
        fatalError("Use prepare DIRECTORY TARGET_AGE [PREVIOUS_AGE]")
    }
    let previousAge: Int
    if arguments.count == 5 {
        guard let age = Int(arguments[4]), age > 0 else { fatalError("Invalid checkpoint age") }
        previousAge = age
    } else {
        previousAge = 0
    }
    guard targetAge > previousAge else { fatalError("The target must follow the checkpoint") }

    let root = folder(arguments[2])
    var career: Career
    let club: Int
    if previousAge > 0 {
        let previous = root.appendingPathComponent(String(previousAge), isDirectory: true)
        let resumed = try CareerDisk(directory: previous).resume(id)
        guard resumed.notice == nil, resumed.career.history.count >= previousAge, let savedClub = resumed.career.userClub else {
            fatalError("Could not resume the preceding checkpoint")
        }
        career = resumed.career
        club = savedClub
    } else {
        career = Career(seed: 64511, id: id)
        club = career.openings[1]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
    }
    for age in (previousAge + 1)...targetAge {
        let started = ProcessInfo.processInfo.systemUptime
        while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 1...6 { try autoreleasepool { try career.resolveMarketRound() } }
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let choice = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }) else { fatalError("No prospect on the board") }
            try autoreleasepool { try career.chooseProspect(choice.id) }
        }
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
        print("Generated season \(age) in \(ProcessInfo.processInfo.systemUptime - started) seconds.")
        fflush(stdout)
    }

    let checkpoint = root.appendingPathComponent(String(targetAge), isDirectory: true)
    let disk = CareerDisk(directory: checkpoint)
    try autoreleasepool {
        try disk.save(career)
        let restored = try disk.resume(id)
        guard restored.notice == nil, restored.career == career else {
            fatalError("The saved checkpoint changed the generated career")
        }
    }
    print("Verified season \(targetAge) checkpoint.")

case "fixture":
    precondition(arguments.count == 4)
    let disk = CareerDisk(directory: folder(arguments[2]))
    let saved = try disk.resume(id)
    let career = saved.career
    let exported = try disk.export(id)
    let document = try PropertyListSerialization.propertyList(from: exported.data, format: nil)
    let years = career.history.filter { $0.beforeFirstAppointment != true }
    precondition(saved.notice == nil && !exported.fromBackup && years.count == 30 && career.week == 1)
    precondition((document as? [String: Any])?["version"] as? Int == 8)
    let cutoff = career.year - 20
    guard let game = career.clubFilmArchive.first(where: { $0.year <= cutoff && $0.week == 5 && $0.gameBook != nil }),
          let book = game.gameBook?.read() else { fatalError("The original Week 5 box is required") }
    let team = game.home == career.userClub ? book.home : book.away
    guard let player = team.first(where: { $0.position == .qb && $0.line.snaps > 0 }) ?? team.first
    else { fatalError("The original box needs a player line") }

    let retired = career.retirementDirectory
    let filed = career.historyArchive.filed
    let result = retired.lazy.compactMap { player -> (RetiredPlayer, Int, String)? in
        guard let stat = career.latestStatSeason(for: player.id), stat.year <= cutoff,
              stat.line.snaps > 0, filed[player.id]?.contains(stat.year) == true,
              !StatGroup.groups(for: player.athlete.position, lines: [stat.line]).isEmpty,
              career.exhibitionWorkIfOnlyGameFilm(for: player.athlete) == nil else { return nil }
        return (player, stat.year, stat.line.headline(at: player.athlete.position))
    }.first
    guard let (retiree, statYear, statHeadline) = result else {
        fatalError("The walkthrough needs an old filed regular-season line")
    }
    let manifest = Walkthrough(career: id, game: game.id, gameYear: game.year,
                               boxTitle: "\(game.year) · \(Career.weekName(game.week))",
                               boxPlayer: player.id, boxPlayerName: player.name, retiree: retiree.id,
                               retireeName: retiree.athlete.name, statYear: statYear, statHeadline: statHeadline)
    let directory = folder(arguments[3])
    let fixture = directory.appendingPathComponent("career-thirty.career.lzma")
    let info = directory.appendingPathComponent("career-thirty.json")
    let compressed = try (exported.data as NSData).compressed(using: .lzma) as Data
    try compressed.write(to: fixture, options: .atomic)
    try JSONEncoder().encode(manifest).write(to: info, options: .atomic)
    print("Verified packed V8 career with \(years.count) completed seasons and \(filed.count) filed players (\(exported.data.count) bytes).")

default:
    fatalError("Unknown fixture command")
}
