import Foundation

private struct ActiveShardPack: Codable {
    let pages: [Data]
    let expandedPages: [Int: Int]?

    init(pages: [CareerArchivePage]) {
        self.pages = pages.map(\.bytes)
        expandedPages = Dictionary(uniqueKeysWithValues: pages.enumerated().compactMap { index, page in
            page.expandedSize.map { (index, $0) }
        })
    }

    func decode<Shard: Decodable>(_: Shard.Type) throws -> [Shard] {
        precondition(pages.count == 4)
        precondition(expandedPages?.keys.allSatisfy(pages.indices.contains) != false)
        let reads = ShardReads<Shard>()
        DispatchQueue.concurrentPerform(iterations: pages.count) { index in
            let result = Result {
                try autoreleasepool {
                    let page = CareerArchivePage(pages[index], expandedSize: expandedPages?[index])
                    return try PropertyListDecoder().decode(Shard.self, from: page.read())
                }
            }
            reads.lock.withLock { reads.results[index] = result }
        }
        return try pages.indices.map { try reads.results[$0]!.get() }
    }
}

private final class ShardReads<Shard>: @unchecked Sendable {
    let lock = NSLock()
    var results: [Int: Result<Shard, Error>] = [:]
}

private struct ActiveHistoryEnvelope: Decodable {
    let version: Int
    let dynasty: ActiveShardPack
}

private typealias HistoryShard = [Int: [PlayerSeason]]

/// Keep the existing compressed binary plist for each player, with its size alongside it.
/// Decoding the shard only exposes these bytes. The player lookup expands the selected page.
private struct OlderPlayerPage: Codable {
    let bytes: Data
    let expandedSize: Int?

    init(_ seasons: ArraySlice<PlayerSeason>, encoder: PropertyListEncoder) throws {
        let page = CareerArchivePage.storing(try encoder.encode(Array(seasons)), trimBackingStorage: true)
        bytes = page.bytes
        expandedSize = page.expandedSize
    }

    func read() throws -> [PlayerSeason] {
        let page = CareerArchivePage(bytes, expandedSize: expandedSize)
        return try PropertyListDecoder().decode([PlayerSeason].self, from: page.read())
    }
}

private struct SplitHistoryShard: Codable {
    let recent: HistoryShard
    let earlier: [Int: OlderPlayerPage]

    init(_ rows: HistoryShard, before cutoff: Int, encoder: PropertyListEncoder) throws {
        var recent: HistoryShard = [:]
        var earlier: [Int: OlderPlayerPage] = [:]
        for (player, seasons) in rows {
            // Only move a prefix, so out-of-order imported rows still reopen in their original order.
            let prefix = seasons.prefix { $0.year < cutoff }
            if !prefix.isEmpty { earlier[player] = try OlderPlayerPage(prefix, encoder: encoder) }
            recent[player] = Array(seasons.dropFirst(prefix.count))
        }
        self.recent = recent
        self.earlier = earlier
    }

    func history(for player: Int) -> [PlayerSeason]? {
        guard let rows = recent[player] else { return nil }
        guard let earlier = earlier[player] else { return rows }
        guard let older = try? earlier.read() else { fatalError("Unreadable staged active-player page") }
        return older + rows
    }
}

private struct ActiveStageResult: Encodable {
    let completedSeasons, cutoff, players, rows, earlierPlayers, earlierRows, exactMatches, legacyOrderChecks: Int
    let originalBytes, splitBytes, inlineRowStride: Int
    let splitBuildSeconds: Double
}

private struct ActiveReadResult: Encodable {
    let layout: String
    let residentBefore, residentAfter, peakAfter: UInt64
    let decodeSeconds, recentSeconds, historySeconds, fullScanSeconds: Double
    let players, sampledPlayers, allRows, valueCheck: Int
}

enum ActivePlayerHistoryProbe {
    static func stage(checkpoint: URL, directory: URL, completedSeasons: Int, year: Int) throws {
        let original = try PropertyListDecoder().decode(ActiveHistoryEnvelope.self, from: Data(contentsOf: checkpoint))
        precondition(original.version == 8)
        let rows = try original.dynasty.decode(HistoryShard.self)
        let cutoff = year - 2
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let (split, seconds) = try timed {
            let pages = try rows.map { rows in
                try autoreleasepool {
                    let shard = try SplitHistoryShard(rows, before: cutoff, encoder: encoder)
                    return CareerArchivePage.storing(try encoder.encode(shard))
                }
            }
            return ActiveShardPack(pages: pages)
        }
        let recent = try split.decode(SplitHistoryShard.self)
        var players = 0, allRows = 0, earlierRows = 0, earlierPlayers = 0, exactMatches = 0
        for (index, group) in rows.enumerated() {
            let staged = recent[index]
            precondition(Set(group.keys) == Set(staged.recent.keys))
            for (player, seasons) in group {
                precondition(player & 3 == index && staged.history(for: player) == seasons)
                let moved = seasons.prefix { $0.year < cutoff }.count
                precondition(staged.recent[player] == Array(seasons.dropFirst(moved)))
                players += 1
                allRows += seasons.count
                earlierRows += moved
                earlierPlayers += moved > 0 ? 1 : 0
                exactMatches += 1
            }
        }
        precondition(players > 0 && allRows >= earlierRows && players == exactMatches)
        if completedSeasons == 2 { precondition(earlierRows == 0) }
        if completedSeasons == 30 { precondition(earlierRows > 0) }

        guard let sample = rows.lazy.flatMap({ $0.values }).first(where: { !$0.isEmpty })?.first else {
            fatalError("The fixture has no player-season record")
        }
        let old = PlayerSeason(year: cutoff - 2, club: sample.club, line: sample.line)
        let newer = PlayerSeason(year: cutoff, club: sample.club, line: sample.line)
        let outOfOrder = PlayerSeason(year: cutoff - 1, club: sample.club, line: sample.line)
        let legacyRows = [old, newer, outOfOrder, old]
        let legacyShard = try SplitHistoryShard([1: legacyRows, 5: []], before: cutoff, encoder: encoder)
        precondition(legacyShard.history(for: 1) == legacyRows)
        precondition(legacyShard.recent[1] == [newer, outOfOrder, old])
        precondition(legacyShard.history(for: 5) == [])
        precondition(legacyShard.history(for: 9) == nil)

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let unpackedBytes = try encoder.encode(original.dynasty)
        let splitBytes = try encoder.encode(split)
        try unpackedBytes.write(to: directory.appendingPathComponent("inline"))
        try splitBytes.write(to: directory.appendingPathComponent("split"))
        try output(ActiveStageResult(completedSeasons: completedSeasons, cutoff: cutoff,
                                     players: players, rows: allRows, earlierPlayers: earlierPlayers,
                                     earlierRows: earlierRows, exactMatches: exactMatches, legacyOrderChecks: 4,
                                     originalBytes: unpackedBytes.count, splitBytes: splitBytes.count,
                                     inlineRowStride: MemoryLayout<PlayerSeason>.stride, splitBuildSeconds: seconds))
    }

    static func inspect(_ layout: String, directory: URL, cutoff: Int) throws {
        let pack = try PropertyListDecoder().decode(ActiveShardPack.self, from: Data(contentsOf: directory.appendingPathComponent(layout)))
        let before = footprint()
        if layout == "inline" {
            let (shards, seconds) = try timed { try pack.decode(HistoryShard.self) }
            let after = footprint()
            try withExtendedLifetime((pack, shards)) {
                try measure(layout, groups: shards, decodeSeconds: seconds, cutoff: cutoff, before: before, after: after) { player in
                    shards[player & 3][player]
                }
            }
        } else {
            precondition(layout == "split")
            let (shards, seconds) = try timed { try pack.decode(SplitHistoryShard.self) }
            let after = footprint()
            try withExtendedLifetime((pack, shards)) {
                try measure(layout, groups: shards.map(\.recent), decodeSeconds: seconds, cutoff: cutoff, before: before, after: after) { player in
                    shards[player & 3].history(for: player)
                }
            }
        }
    }

    private static func measure(_ layout: String, groups: [HistoryShard], decodeSeconds: Double, cutoff: Int,
                                before: (bytes: UInt64, peak: Int64), after: (bytes: UInt64, peak: Int64),
                                history: (Int) -> [PlayerSeason]?) throws {
        let players = groups.flatMap { $0.keys }.sorted()
        let sample = stride(from: 0, to: players.count, by: max(1, (players.count + 63) / 64)).map { players[$0] }
        let (recentCheck, recentSeconds) = timed {
            var sum = 0
            for _ in 0..<128 {
                for player in sample {
                    sum += groups[player & 3][player]?.last(where: { $0.year >= cutoff })?.year ?? 0
                }
            }
            return sum
        }
        let (historyCheck, historySeconds) = timed {
            var sum = 0
            for _ in 0..<4 {
                for player in sample {
                    sum += history(player)?.reduce(0) { $0 + $1.year + $1.line.snaps } ?? 0
                }
            }
            return sum
        }
        let (totalRows, fullScanSeconds) = timed {
            players.reduce(0) { $0 + (history($1)?.count ?? 0) }
        }
        try output(ActiveReadResult(layout: layout, residentBefore: before.bytes, residentAfter: after.bytes,
                                    peakAfter: UInt64(after.peak), decodeSeconds: decodeSeconds, recentSeconds: recentSeconds,
                                    historySeconds: historySeconds, fullScanSeconds: fullScanSeconds,
                                    players: players.count, sampledPlayers: sample.count, allRows: totalRows,
                                    valueCheck: recentCheck &+ historyCheck))
    }
}
