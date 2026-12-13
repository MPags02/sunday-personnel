import Foundation

enum FilmFitProbe {
    static var computations = 0
}

private struct Trial {
    let career: Career
    let milliseconds: Double
    let fits: Int
}

private struct Pair: Encodable {
    let pair, originalFits, preparedFits: Int
    let originalMS, preparedMS: Double
    let identicalCareers, identicalGame: Bool
}

@main
struct WeekOneFilmFitProbe {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let disk = CareerDisk(directory: root.appendingPathComponent("fixture"))
        let bytes = try Data(contentsOf: root.appendingPathComponent("week1.career"))
        let installed = try disk.install(disk.previewImport(bytes))
        let career = try disk.resume(installed.id).career
        precondition(career.week == 1 && career.filmBaselines == nil)
        var results: [Pair] = []
        var earlier: Career?
        for index in 0..<3 {
            let original: Trial
            let prepared: Trial
            if index.isMultiple(of: 2) {
                original = try advance(career, prepare: false)
                prepared = try advance(career, prepare: true)
            } else {
                prepared = try advance(career, prepare: true)
                original = try advance(career, prepare: false)
            }
            if let earlier { precondition(earlier == original.career) }
            earlier = original.career
            precondition(original.career.week == 2 && prepared.career.week == 2)
            results.append(.init(pair: index + 1, originalFits: original.fits, preparedFits: prepared.fits,
                                 originalMS: original.milliseconds, preparedMS: prepared.milliseconds,
                                 identicalCareers: original.career == prepared.career,
                                 identicalGame: original.career.latestGame == prepared.career.latestGame))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(results), as: UTF8.self))
    }

    private static func advance(_ initial: Career, prepare: Bool) throws -> Trial {
        var career = initial
        FilmFitProbe.computations = 0
        let start = DispatchTime.now().uptimeNanoseconds
        if prepare { career.refreshFilmBaselines() }
        try career.advanceWeek()
        let milliseconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
        return Trial(career: career, milliseconds: milliseconds, fits: FilmFitProbe.computations)
    }
}
