import CoreFoundation
import Foundation

/// Sparse counts refer to the archived season's stat names and the game's existing roster.
enum LeagueGameStatStream {
    typealias Counts = [String: [Int: Int]]

    /// The old writer used binary plists keyed by decimal player IDs. Read that shape directly when filing a season.
    static func decodeLegacyCounts(_ data: Data) -> Counts? {
        guard data.starts(with: Data("bplist00".utf8)),
              let object = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let source = object as? [String: [String: NSNumber]] else { return nil }
        var counts: Counts = [:]
        counts.reserveCapacity(source.count)
        for (stat, values) in source {
            var players: [Int: Int] = [:]
            players.reserveCapacity(values.count)
            for (key, number) in values {
                let type = UInt8(bitPattern: number.objCType.pointee)
                guard CFGetTypeID(number) != CFBooleanGetTypeID(),
                      type != UInt8(ascii: "f"), type != UInt8(ascii: "d"),
                      let player = Int(key), let count = Int(exactly: number),
                      players.updateValue(count, forKey: player) == nil else { return nil }
            }
            counts[stat] = players
        }
        return counts
    }

    static func encode(_ counts: Counts, statIndices: [String: Int], playerIndices: [Int: Int]) -> Data? {
        var data = Data()
        append(UInt64(counts.count), to: &data)
        for (stat, entries) in counts.sorted(by: { $0.key < $1.key }) {
            guard let statIndex = statIndices[stat] else { return nil }
            append(UInt64(statIndex), to: &data)
            append(UInt64(entries.count), to: &data)
            var ordered: [(index: Int, value: Int)] = []
            ordered.reserveCapacity(entries.count)
            for (player, value) in entries {
                guard let index = playerIndices[player] else { return nil }
                ordered.append((index, value))
            }
            ordered.sort { $0.index < $1.index }
            var previous = 0
            for entry in ordered {
                append(UInt64(entry.index - previous), to: &data)
                append(entry.value >= 0 ? UInt64(entry.value) * 2 : UInt64(-(entry.value + 1)) * 2 + 1, to: &data)
                previous = entry.index
            }
        }
        return data
    }

    static func decode(_ data: Data, statNames: [String], players: [Int]) -> Counts? {
        var bytes = data.makeIterator()
        guard let statCount = read(&bytes), statCount <= UInt64(statNames.count) else { return nil }
        var result: Counts = [:]
        var firstUnusedStat = 0
        for _ in 0..<Int(statCount) {
            guard let rawStat = read(&bytes), rawStat >= UInt64(firstUnusedStat), rawStat < UInt64(statNames.count),
                  let entryCount = read(&bytes), entryCount <= UInt64(players.count) else { return nil }
            let stat = Int(rawStat)
            firstUnusedStat = stat + 1
            var entries: [Int: Int] = [:]
            var player = 0
            for entry in 0..<Int(entryCount) {
                guard let delta = read(&bytes), delta < UInt64(players.count - player), entry == 0 || delta > 0,
                      let rawValue = read(&bytes), let magnitude = Int(exactly: rawValue >> 1) else { return nil }
                player += Int(delta)
                let value = rawValue & 1 == 0 ? magnitude : -magnitude - 1
                guard entries.updateValue(value, forKey: players[player]) == nil else { return nil }
            }
            result[statNames[stat]] = entries
        }
        return bytes.next() == nil ? result : nil
    }

    private static func append(_ value: UInt64, to data: inout Data) {
        var remaining = value
        while remaining >= 128 {
            data.append(UInt8(remaining & 127) | 128)
            remaining >>= 7
        }
        data.append(UInt8(remaining))
    }

    private static func read(_ bytes: inout Data.Iterator) -> UInt64? {
        var result: UInt64 = 0
        for shift in stride(from: 0, to: 64, by: 7) {
            guard let byte = bytes.next() else { return nil }
            let value = UInt64(byte & 127)
            guard value <= UInt64.max >> shift else { return nil }
            result |= value << shift
            if byte < 128 { return result }
        }
        return nil
    }
}
