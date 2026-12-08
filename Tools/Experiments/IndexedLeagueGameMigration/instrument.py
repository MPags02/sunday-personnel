"""Insert first-save timers into a disposable copy of the exact V9 review."""

from pathlib import Path
import sys


def replace_once(source, before, after):
    assert source.count(before) == 1, before
    return source.replace(before, after)


def instrument_logs(path):
    source = path.read_text()
    source = replace_once(
        source,
        "    func readCounts() -> [String: [Int: Int]]? { read() }",
        """    func readCounts() -> [String: [Int: Int]]? { read() }

    fileprivate func migrationCounts() -> [String: [Int: Int]]? {
        if MigrationProbe.enabled, MigrationProbe.usesDirectReader {
            if let decoded = MigrationProbe.readLegacyCounts(counts) { return decoded }
            MigrationProbe.fallbacks += 1
        }
        return readCounts()
    }""",
    )
    source = replace_once(
        source,
        """        guard !hasIndexedCounts, count > 0, let games = read(), games.count == count else { return self }
        let values = games.compactMap { $0.readCounts() }
        guard values.count == count else { return self }
        let names = Set(values.flatMap { $0.keys }).sorted()
        let statIndices = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) })
        var indexed: [LeagueGameStats] = []
        indexed.reserveCapacity(count)
        for (game, counts) in zip(games, values) {
            guard let filed = game.filingCounts(counts, statIndices: statIndices) else { return self }
            indexed.append(filed)
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(IndexedPage(statNames: names, games: indexed)),
              data.count < (page.expandedSize ?? page.bytes.count) else { return self }
        return Self(data, count: count, indexedChecksum: Self.signature(data, count: count))""",
        """        guard !hasIndexedCounts, count > 0,
              let games = MigrationProbe.measure("openSeasonPage", { read() }),
              games.count == count else { return self }
        if MigrationProbe.enabled {
            MigrationProbe.pages += 1
            MigrationProbe.games += count
        }
        let values = MigrationProbe.measure("decodeCountPlists") { games.compactMap { $0.migrationCounts() } }
        guard values.count == count else { return self }
        let (names, statIndices) = MigrationProbe.measure("indexStatNames") {
            let names = Set(values.flatMap { $0.keys }).sorted()
            return (names, Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) }))
        }
        let indexed = MigrationProbe.measure("writeCountStreams") { () -> [LeagueGameStats]? in
            var indexed: [LeagueGameStats] = []
            indexed.reserveCapacity(count)
            for (game, counts) in zip(games, values) {
                guard let filed = game.filingCounts(counts, statIndices: statIndices) else { return nil }
                indexed.append(filed)
            }
            return indexed
        }
        guard let indexed else { return self }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = MigrationProbe.measure("encodeIndexedSeason") {
            try? encoder.encode(IndexedPage(statNames: names, games: indexed))
        }
        guard let data, data.count < (page.expandedSize ?? page.bytes.count) else { return self }
        return MigrationProbe.measure("packIndexedSeason") {
            Self(data, count: count, indexedChecksum: Self.signature(data, count: count))
        }""",
    )
    path.write_text(source)


def instrument_vault(path):
    source = replace_once(
        path.read_text(),
        "                    vaultPage = CareerArchivePage.storing(try encoder.encode(stored))",
        """                    let encodedVault = try MigrationProbe.measure("encodeOuterVault") { try encoder.encode(stored) }
                    vaultPage = MigrationProbe.measure("packOuterVault") { CareerArchivePage.storing(encodedVault) }""",
    )
    path.write_text(source)


if __name__ == "__main__":
    league = Path(sys.argv[1]) / "Sources" / "PersonnelCore" / "League"
    instrument_logs(league / "LeaderGameLog.swift")
    instrument_vault(league / "CareerDisk.swift")
