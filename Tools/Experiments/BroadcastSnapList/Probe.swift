import Foundation

private struct Report: Encodable {
    let age, events, windows, pairs, rowsPerPair, originalScoutingReads, previewScoutingReads: Int
    let originalNS, previewNS: [UInt64]
}

private struct PersonKey: Equatable {
    let career: UUID
    let id: Int
    let name, affiliation: String
    let position: String?
    let away: Bool

    init(_ person: BroadcastPerson) {
        career = person.career
        id = person.id
        name = person.name
        affiliation = person.affiliation
        position = person.position
        away = person.away
    }
}

@main
struct BroadcastSnapListProbe {
    static func main() throws {
        let id = UUID(uuidString: "00000000-0000-4000-8000-000000000443")!
        var career = Career(seed: 64_511, id: id)
        let club = career.openings[1]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
        let limit = CommandLine.arguments.contains("--opening-only") ? 1 : 30
        var report: [Report] = []
        for age in 1...limit {
            if age == 1 || age == limit {
                while career.latestGame == nil { try career.advanceWeek() }
                report.append(try measure(career, game: career.latestGame!, age: age))
            }
            if age == limit { break }
            while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
            try career.openRetention()
            try career.openFreeAgency()
            for _ in 1...6 { try autoreleasepool { try career.resolveMarketRound() } }
            try career.beginDraft()
            while career.market?.phase == .draft {
                let draft = career.draft!
                let prospect = draft.board.lazy.filter { $0.teamID == nil }.min {
                    ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
                }!.id
                try autoreleasepool { try career.chooseProspect(prospect) }
                precondition(career.market?.phase != .draft || career.draft?.cursor != draft.cursor)
            }
            try career.finishPreseason()
            try career.completeCampRoster(for: club)
            try career.startNextSeason()
            FileHandle.standardError.write(Data("Completed career season \(age).\n".utf8))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(report), as: UTF8.self))
    }

    private static func measure(_ career: Career, game: GameRecord, age: Int) throws -> Report {
        let cast = career.currentPersonnel()
        let names = career.filmNameLookup()
        let snapshots = makeSnapshots(career, game: game, cast: cast, names: names)
        let windows = snapshots.map(\.featuredIDs)
        let expected = snapshots.indices.map { i in windows[i].map { snapshots[i].original($0) } }
        let repeated = snapshots.indices.map { i in windows[i].map { snapshots[i].original($0) } }
        precondition(zip(expected, repeated).allSatisfy { sameDetails($0.0, $0.1) })
        let detail = snapshots.indices.map { i in windows[i].map { snapshots[i].preview($0) } }
        precondition(zip(expected, detail).allSatisfy { sameDetails($0.0, $0.1) })
        let candidates = snapshots.indices.map { i in windows[i].map { snapshots[i].preview($0, includesDetails: false) } }
        precondition(expected.map { $0.map(PersonKey.init) } == candidates.map { $0.map(PersonKey.init) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var verifiedPortraits = Set<Int>()
        for (left, right) in zip(expected.flatMap({ $0 }), candidates.flatMap({ $0 })) {
            if verifiedPortraits.insert(left.id).inserted {
                let first = try encoder.encode(left.portrait)
                let second = try encoder.encode(right.portrait)
                precondition(first == second)
            }
        }
        precondition(windows.count == game.events.count && windows.last?.isEmpty == false)
        let originalScoutingReads = expected.flatMap { $0 }.filter { $0.range != nil }.count
        let previewScoutingReads = candidates.flatMap { $0 }.filter { $0.range != nil }.count
        precondition(originalScoutingReads > 0 && previewScoutingReads == 0)
        precondition(candidates.joined().allSatisfy { $0.line.isEmpty })
        checkFallbacks(career, game: game, cast: cast, names: names, ids: verifiedPortraits)

        let selected = snapshots.indices.filter { $0.isMultiple(of: 5) || $0 == snapshots.count - 1 }
        let sample = selected.map { snapshots[$0] }
        let ids = selected.map { windows[$0] }
        let keys = selected.flatMap { expected[$0].map(PersonKey.init) }
        var original: [UInt64] = []
        var preview: [UInt64] = []
        for pair in 0..<24 {
            func run(_ previous: Bool) -> UInt64 {
                let started = DispatchTime.now().uptimeNanoseconds
                let people = sample.indices.flatMap { i in
                    ids[i].map { id in
                        previous ? sample[i].original(id) : sample[i].preview(id, includesDetails: false)
                    }
                }
                let elapsed = DispatchTime.now().uptimeNanoseconds - started
                precondition(people.map(PersonKey.init) == keys)
                precondition(people.contains { $0.range != nil } == previous)
                return elapsed
            }
            if pair.isMultiple(of: 2) {
                original.append(run(true))
                preview.append(run(false))
            } else {
                preview.append(run(false))
                original.append(run(true))
            }
        }
        return Report(age: age, events: game.events.count, windows: sample.count, pairs: original.count,
                      rowsPerPair: ids.reduce(0) { $0 + $1.count }, originalScoutingReads: originalScoutingReads,
                      previewScoutingReads: previewScoutingReads, originalNS: original, previewNS: preview)
    }

    private static func makeSnapshots(_ career: Career, game: GameRecord, cast: [Int: (player: Athlete, club: Int)],
                                      names: @escaping (Int) -> String) -> [Snapshot] {
        var score = BroadcastBoxScore(game: game)
        return game.events.indices.map { i in
            score.reveal(through: i + 1)
            return Snapshot(career: career, game: game, boxScore: score, cast: cast, filmNames: names)
        }
    }

    private static func sameDetails(_ first: [BroadcastPerson], _ second: [BroadcastPerson]) -> Bool {
        guard first.count == second.count else { return false }
        return zip(first, second).allSatisfy {
            PersonKey($0.0) == PersonKey($0.1) && $0.0.range == $0.1.range && $0.0.line == $0.1.line
        }
    }

    private static func checkFallbacks(_ original: Career, game: GameRecord, cast: [Int: (player: Athlete, club: Int)],
                                       names: @escaping (Int) -> String, ids: Set<Int>) {
        let removed = ids.sorted().first { cast[$0] != nil }!
        var career = original
        career.userClub = nil
        var partial = cast
        partial.removeValue(forKey: removed)
        let score = BroadcastBoxScore(game: game)
        let filed = Snapshot(career: career, game: game, boxScore: score, cast: partial, filmNames: names)
        let missing = Snapshot(career: career, game: game, boxScore: score, cast: partial, filmNames: nil)
        precondition(filed.preview(removed, includesDetails: false).name == names(removed))
        precondition(missing.preview(removed, includesDetails: false).name == "Player #\(removed)")
        for snapshot in [filed, missing] {
            for id in ids {
                let original = snapshot.original(id)
                let preview = snapshot.preview(id, includesDetails: false)
                precondition(PersonKey(original) == PersonKey(preview) && original.range == nil && preview.range == nil)
            }
        }
    }
}
