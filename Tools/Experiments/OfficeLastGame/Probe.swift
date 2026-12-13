import Foundation

private struct Leader: Equatable {
    let id: Int
    let name, affiliation, line: String
    let position, range: String?
    let away: Bool

    init(_ person: BroadcastPerson) {
        id = person.id
        name = person.name
        affiliation = person.affiliation
        line = person.line
        position = person.position
        range = person.range
        away = person.away
    }
}

private struct Scenario {
    let name: String
    let career: Career
    let source: GameSource
}

private struct Measurement: Encodable {
    let scenario: String
    let pairs: Int
    let leaders: [Int]
    let originalScoutingReads, previewScoutingReads: Int
    let originalMedianMilliseconds, previewMedianMilliseconds, pairedMedianReductionMilliseconds: Double
}

@main
struct OfficeLastGameProbe {
    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let current = try load("week2-918", from: root)
        let archive = try load("review-731", from: root)
        let live = current.latestGame!
        let saved = archive.filmArchive!.first { $0.gameBook != nil && $0.scoringSummary != nil }!
        let book = saved.gameBook!
        var legacy = saved
        legacy.scoringSummary = nil
        var scoreOnly = saved
        scoreOnly.gameBook = nil
        var oldScoreOnly = legacy
        oldScoreOnly.gameBook = nil
        var overtime = live
        overtime.events[overtime.events.count - 1].quarter = 6

        let scenarios: [Scenario] = [
            .init(name: "Current game", career: current, source: .live(live)),
            .init(name: "Current game with overtime", career: current, source: .live(overtime)),
            .init(name: "Archived film and box score", career: archive, source: .film(saved)),
            .init(name: "Legacy film without a scoring header", career: archive, source: .film(legacy)),
            .init(name: "Saved score without a box score", career: archive, source: .film(scoreOnly)),
            .init(name: "Legacy film without a box score", career: archive, source: .film(oldScoreOnly)),
            .init(name: "Saved box score alone", career: archive, source: .book(saved, book)),
        ]
        let results = await compare(scenarios)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(results), as: UTF8.self))
    }

    private static func load(_ fixture: String, from root: URL) throws -> Career {
        let data = try Data(contentsOf: root.appendingPathComponent("\(fixture).career"))
        let disk = CareerDisk(directory: root.appendingPathComponent(fixture))
        let career = try disk.install(disk.previewImport(data))
        return try disk.resume(career.id).career
    }

    private static func compare(_ scenarios: [Scenario]) async -> [Measurement] {
        var report: [Measurement] = []
        for scenario in scenarios {
            var originalTimes: [Double] = []
            var previewTimes: [Double] = []
            var leaders: [Int] = []
            var originalScoutingReads = 0
            var previewScoutingReads = 0
            let pairs = 24
            for index in 0..<pairs {
                let original: PreviousGameSheet
                let preview: LastGamePreview
                let originalTime, previewTime: Double
                if index.isMultiple(of: 2) {
                    (original, originalTime) = await timed {
                        await PreviousGameSheetReader.shared.sheet(for: scenario.source, in: scenario.career)!
                    }
                    (preview, previewTime) = await timed {
                        await GameSheetReader.shared.lastGame(for: scenario.source, in: scenario.career)!
                    }
                } else {
                    (preview, previewTime) = await timed {
                        await GameSheetReader.shared.lastGame(for: scenario.source, in: scenario.career)!
                    }
                    (original, originalTime) = await timed {
                        await PreviousGameSheetReader.shared.sheet(for: scenario.source, in: scenario.career)!
                    }
                }
                originalTimes.append(originalTime)
                previewTimes.append(previewTime)
                let originalLeaders = original.topPerformers.map { Leader(original.person($0.id, in: scenario.career)) }
                precondition(preview.leaders.map(Leader.init) == originalLeaders, scenario.name)
                precondition(preview.quarterLabels == original.quarterLabels &&
                             preview.awayQuarters == original.quarterPoints(for: original.awayID) &&
                             preview.homeQuarters == original.quarterPoints(for: original.homeID), scenario.name)
                if scenario.name == "Current game with overtime" { precondition(preview.quarterLabels.last == "OT") }
                leaders = preview.leaders.map(\.id)
                originalScoutingReads = (original.away + original.home).filter { $0.range != nil }.count
                previewScoutingReads = preview.leaders.filter { $0.range != nil }.count
            }
            report.append(Measurement(scenario: scenario.name, pairs: pairs, leaders: leaders,
                                      originalScoutingReads: originalScoutingReads, previewScoutingReads: previewScoutingReads,
                                      originalMedianMilliseconds: median(originalTimes), previewMedianMilliseconds: median(previewTimes),
                                      pairedMedianReductionMilliseconds: median(zip(originalTimes, previewTimes).map { $0.0 - $0.1 })))
        }
        precondition(report[0].leaders.count > 1 && report[0].originalScoutingReads > report[0].previewScoutingReads)
        precondition(report[2].leaders.count > 1 && report[4].leaders.isEmpty && report[5].leaders.isEmpty)
        return report
    }

    private static func timed<T>(_ load: () async -> T) async -> (T, Double) {
        let started = DispatchTime.now().uptimeNanoseconds
        let value = await load()
        return (value, Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000)
    }

    private static func median(_ numbers: [Double]) -> Double {
        let ordered = numbers.sorted()
        return (ordered[(ordered.count - 1) / 2] + ordered[ordered.count / 2]) / 2
    }
}
