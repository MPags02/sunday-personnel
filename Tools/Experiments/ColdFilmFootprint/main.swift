import Foundation

let checkpoint = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!

func folder(_ name: String) -> URL {
    URL(fileURLWithPath: name, isDirectory: true)
}

func memory() throws -> (rss: Int, peak: Int) {
    let status = try String(contentsOfFile: "/proc/self/status", encoding: .utf8)
    let fields: [String: Int] = Dictionary(uniqueKeysWithValues: status.split(separator: "\n").compactMap { line in
        let parts = line.split(whereSeparator: \.isWhitespace)
        guard let field = parts.first, parts.count >= 2, let amount = Int(parts[1]) else { return nil }
        return (String(field), amount)
    })
    return (fields["VmRSS:"]!, fields["VmHWM:"]!)
}

struct Opening: Encodable {
    let variant: String
    let year: Int
    let seconds: Double
    let residentKiB: Int
    let peakKiB: Int
    let archiveBytes: Int
    let completedGames: Int
    let samplePlays: Int
    let sampleSeconds: Double
}

let modes = CommandLine.arguments
if modes.count == 4 && modes[1] == "repack" {
    let disk = CareerDisk(directory: folder(modes[2]))
    let source = try disk.resume(checkpoint)
    guard source.notice == nil else { fatalError("The reference archive opened from backup") }
    try CareerDisk(directory: folder(modes[3])).save(source.career)
    let reopened = try CareerDisk(directory: folder(modes[3])).resume(checkpoint)
    guard reopened.notice == nil, reopened.career == source.career else {
        fatalError("Filing completed film changed the career")
    }
} else if modes.count == 4 && modes[1] == "measure" {
    let directory = folder(modes[2])
    let disk = CareerDisk(directory: directory)
    let start = ProcessInfo.processInfo.systemUptime
    let opened = try disk.resume(checkpoint)
    let time = ProcessInfo.processInfo.systemUptime - start
    guard opened.notice == nil else { fatalError("The measured save opened from backup") }
    let measured = try withExtendedLifetime(opened.career) { try memory() }
    let games = (opened.career.filmArchive ?? []).filter { $0.year < opened.career.year }
    guard games.count > 50 else { fatalError("The archive has too few completed games") }
    let sample = stride(from: 0, to: games.count, by: max(1, games.count / 10))
    let startedSample = ProcessInfo.processInfo.systemUptime
    let plays = sample.reduce(0) { $0 + games[$1].keyPlays.count }
    let sampled = ProcessInfo.processInfo.systemUptime - startedSample
    let file = directory.appendingPathComponent(checkpoint.uuidString).appendingPathExtension("career")
    let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    let value = Opening(variant: modes[3], year: opened.career.year, seconds: time, residentKiB: measured.rss,
                        peakKiB: measured.peak, archiveBytes: size, completedGames: games.count,
                        samplePlays: plays, sampleSeconds: sampled)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    FileHandle.standardOutput.write(try encoder.encode(value))
    FileHandle.standardOutput.write(Data([10]))
} else {
    struct SeasonTiming: Encodable {
        let season: Int
        let year: Int
        let regularWeeks: [Double]
        let retention: Double
        let biddingRounds: [Double]
        let openDraft: Double
        let gmPicks: [Double]
        let camp: Double
        let freeAgentsAtDraft: Int
    }

    func elapsed(_ step: () throws -> Void) rethrows -> Double {
        let start = ProcessInfo.processInfo.systemUptime
        try step()
        return ProcessInfo.processInfo.systemUptime - start
    }

    let arguments = CommandLine.arguments
    guard arguments.count == 4, let seasons = Int(arguments[1]), seasons > 0,
          let seed = UInt64(arguments[2]) else {
        fputs("Usage: career-latency SEASONS SEED SNAPSHOT\n", stderr)
        exit(2)
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
    var career = Career(seed: seed, id: id)
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true

    for season in 1...seasons {
        let year = career.year
        var weeks: [Double] = []
        while !career.seasonEnded {
            let regularSeason = career.week <= 18
            let duration = try elapsed { try career.advanceWeek() }
            if regularSeason { weeks.append(duration) }
        }
        let retention = try elapsed {
            try career.openRetention()
            try career.openFreeAgency()
        }
        var bidding: [Double] = []
        for _ in 1...6 {
            bidding.append(try elapsed { try career.resolveMarketRound() })
        }
        let freeAgents = career.market?.freeAgents.count ?? 0
        let draft = try elapsed { try career.beginDraft() }
        var picks: [Double] = []
        while career.market?.phase == .draft {
            guard let choice = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }) else { preconditionFailure("No prospect on the board") }
            picks.append(try elapsed { try career.chooseProspect(choice.id) })
        }
        let camp = try elapsed {
            try career.completeCampRoster(for: club)
            try career.startNextSeason()
        }
        let sample = SeasonTiming(season: season, year: year, regularWeeks: weeks, retention: retention,
                                  biddingRounds: bidding, openDraft: draft, gmPicks: picks, camp: camp,
                                  freeAgentsAtDraft: freeAgents)
        FileHandle.standardOutput.write(try encoder.encode(sample))
        FileHandle.standardOutput.write(Data([10]))
    }
    // Serialize once, outside all timed paths. The job publishes only the digest and timings.
    try CareerDisk(directory: folder(arguments[3])).save(career)
}
