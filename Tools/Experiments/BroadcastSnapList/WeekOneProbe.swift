import Foundation

private struct Sample: Encodable {
    let pair: Int
    let year, advanceFrom, reopenedWeek, awayPoints, homePoints, playedFixtures: Int
    let resumeMS, advanceMS, saveMS, shelfMS: Double
}

@main
struct WeekOneProbe {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let bytes = try Data(contentsOf: root.appendingPathComponent("week1.career"))
        let samples = try (1...3).map { trial in
            try sample(trial, bytes: bytes, directory: root.appendingPathComponent("trial-\(trial)"))
        }
        let expected = samples[0]
        precondition(samples.allSatisfy {
            ($0.year, $0.advanceFrom, $0.reopenedWeek, $0.playedFixtures, $0.awayPoints, $0.homePoints)
                == (expected.year, expected.advanceFrom, expected.reopenedWeek, expected.playedFixtures,
                    expected.awayPoints, expected.homePoints)
        })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(samples), as: UTF8.self))
    }

    private static func sample(_ trial: Int, bytes: Data, directory: URL) throws -> Sample {
        let disk = CareerDisk(directory: directory)
        let installed = try disk.install(disk.previewImport(bytes))
        let (loaded, resume) = try timed { try disk.resume(installed.id).career }
        precondition(loaded.week == 1 && loaded.userClub != nil)
        var career = loaded
        let (_, advance) = try timed { try career.advanceWeek() }
        let (_, save) = try timed { try disk.save(career) }
        let (listing, shelf) = try timed { try disk.ids() }
        precondition(listing.contains(career.id))
        let result = try disk.resume(career.id).career
        guard let played = career.latestGame else { preconditionFailure("Broadcast has no week-one game") }
        precondition(result.latestGame == played && result.week == 2 && result.schedule == career.schedule)
        return .init(pair: trial, year: result.year, advanceFrom: loaded.week, reopenedWeek: result.week,
                     awayPoints: played.awayPoints, homePoints: played.homePoints,
                     playedFixtures: result.schedule.filter { $0.week == loaded.week && $0.played }.count,
                     resumeMS: resume, advanceMS: advance, saveMS: save, shelfMS: shelf)
    }

    private static func timed<T>(_ body: () throws -> T) rethrows -> (T, Double) {
        let start = DispatchTime.now().uptimeNanoseconds
        let result = try body()
        return (result, Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
    }
}
