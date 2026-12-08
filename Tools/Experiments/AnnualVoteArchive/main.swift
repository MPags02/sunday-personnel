import Darwin
import Foundation

enum VoteHistoryTrace {
    static var reads = 0
    static var honorArchiveReads = 0
}

struct Sample: Encodable {
    let elapsedMilliseconds: Double
    let eligibilityReads, honorArchiveReads: Int
    let ballot: HallOfFameClass
    let processPeakRSSBytes: Int64
}

func fixture() -> Career {
    var career = Career(seed: 515)
    career.year = 2056
    let standings = Standings.table(career.schedule)
    career.history = (2026...2056).map { SeasonFinish(year: $0, champion: 7, runnerUp: 8, standings: standings) }
    let dates = [2045, 2050, 2051, 2052, 2053, 2054, 2055, 2056]
    let templates = dates.map { end in
        FiledPlayerSeasons((end - 6...end).map {
            PlayerSeason(year: $0, club: 2, line: PlayerLine(), name: "Retired Player", position: .wr)
        })!
    }
    var files: [Int: FiledPlayerSeasons] = [:]
    for index in 0..<8_000 {
        files[900_000 + index] = templates[index % templates.count]
    }
    career.historyArchive.filed = files
    let finalists = [900_000, 900_001, 900_002, 900_003]
    career.honorRolls = (2026...2056).map { year in
        let selections = finalists.enumerated().compactMap { index, player -> HonorSelection? in
            let end = dates[index]
            guard (end - 6...end).contains(year) else { return nil }
            return HonorSelection(player: player, name: "Retired Player", slot: .wr, club: 2, score: 1)
        }
        return SeasonHonorRoll(year: year, firstTeam: selections, secondTeam: [], proBowl: selections, firstTeamBar: [:])
    }
    return career
}

let arguments = CommandLine.arguments
precondition(arguments.count == 2)
let checkpoint = fixture()
let samples = (0..<5).map { _ -> Sample in
    var career = checkpoint
    VoteHistoryTrace.reads = 0
    VoteHistoryTrace.honorArchiveReads = 0
    let started = DispatchTime.now().uptimeNanoseconds
    autoreleasepool { career.voteHallOfFame() }
    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e6
    let ballot = career.hallOfFame!.last!
    precondition(Set(ballot.inductees.map(\.player)) == [900_000, 900_001, 900_002])
    var usage = rusage()
    precondition(getrusage(RUSAGE_SELF, &usage) == 0)
    let honorsReads = VoteHistoryTrace.honorArchiveReads
    return Sample(elapsedMilliseconds: elapsed, eligibilityReads: VoteHistoryTrace.reads - honorsReads,
                  honorArchiveReads: honorsReads, ballot: ballot, processPeakRSSBytes: Int64(usage.ru_maxrss))
}
try JSONEncoder().encode(samples).write(to: URL(fileURLWithPath: arguments[1]))
