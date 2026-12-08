import CryptoKit
import Foundation

private struct Rebuild: Encodable {
    let step, remainingPlayers, convertedPlayers, sourceBytes, bytes: Int
    let migrationSeconds, encodeSeconds, reopenSeconds: Double
    let compactChecksums: [String]
}

private func measure<T>(_ operation: () throws -> T) rethrows -> (T, Double) {
    let start = DispatchTime.now().uptimeNanoseconds
    let result = try autoreleasepool { try operation() }
    return (result, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9)
}

private func hash(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

func measureBoundedRetiredHistory(_ checkpoint: URL, age: Int, oldFirst: Bool) throws {
    let source = try Data(contentsOf: checkpoint)
    guard let envelope = try PropertyListSerialization.propertyList(from: source, format: nil) as? [String: Any],
          envelope["version"] as? Int == 8, let dynasty = envelope["dynasty"] as? [String: Any],
          let stored = dynasty["retiredHistory"] as? [String: Any], let payload = stored["payload"] as? Data,
          let checksum = (stored["checksum"] as? NSNumber)?.uint64Value,
          CareerArchivePage.checksum(of: payload) == checksum else {
        throw CocoaError(.fileReadCorruptFile)
    }
    let raw = try CareerArchivePage(payload, expandedSize: stored["expandedSize"] as? Int).read()
    let files = try PropertyListDecoder().decode([Int: FiledPlayerSeasons].self, from: raw)
    guard let original = try PropertyListSerialization.propertyList(from: raw, format: nil) as? BoundedRetiredHistory.Entries,
          Set(files.keys.map(String.init)) == Set(original.keys) else {
        throw CocoaError(.fileReadCorruptFile)
    }

    func rebuildV8() throws -> (bytes: Int, checksum: UInt64, seconds: Double) {
        let (built, elapsed) = try measure {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            let page = CareerArchivePage.storing(try encoder.encode(files))
            return (page, CareerArchivePage.checksum(of: page.bytes))
        }
        return (built.0.bytes.count, built.1, elapsed)
    }

    func verify(_ archive: BoundedRetiredHistory) throws -> Int {
        guard archive.count == files.count else { throw CocoaError(.fileReadCorruptFile) }
        var total = 0
        for (id, file) in files {
            try autoreleasepool {
                let key = String(id)
                guard let expected = file.read(), var originalEntry = original[key] else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let seasonRows = try archive.decodeRows([PlayerSeason].self, for: key)
                var restored = try archive.restoredEntry(for: key)
                let before = try IndexedRetiredHistory.rows(in: originalEntry)
                let after = try IndexedRetiredHistory.rows(in: restored)
                originalEntry["data"] = nil
                restored["data"] = nil
                guard seasonRows == expected, NSArray(array: before).isEqual(to: after),
                      NSDictionary(dictionary: originalEntry).isEqual(to: restored) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                total += expected.count
            }
        }
        return total
    }

    let firstBaseline = oldFirst ? try rebuildV8() : nil
    let playerLimit = 128
    let byteLimit = 512 * 1024
    var section = BoundedRetiredHistory(legacy: original)
    var rounds: [Rebuild] = []
    var expectedRows: Int?
    for step in 1...12 {
        let prior = section.compactPayloads
        let playersBefore = section.remainingCount
        let (change, migrationTime) = try measure { try section.migrate(playerLimit: playerLimit, sourceByteLimit: byteLimit) }
        guard change.players != 0 else { break }
        precondition(change.players <= playerLimit && change.sourceBytes <= byteLimit)
        let (encoded, writeTime) = try measure { try section.encoded() }
        let (recovered, readTime) = try measure { try BoundedRetiredHistory(encoded: encoded) }
        precondition(recovered.count == files.count && recovered.remainingCount == playersBefore - change.players)
        precondition(recovered.compactPayloads.count == prior.count + 1)
        precondition(recovered.compactPayloads.prefix(prior.count).elementsEqual(prior))
        rounds.append(Rebuild(step: step, remainingPlayers: recovered.remainingCount, convertedPlayers: change.players,
                              sourceBytes: change.sourceBytes, bytes: encoded.count,
                              migrationSeconds: migrationTime, encodeSeconds: writeTime, reopenSeconds: readTime,
                              compactChecksums: recovered.compactPayloads.map(hash)))
        section = recovered
        if step == 1 { expectedRows = try verify(section) }
    }
    let rows = try verify(section)
    precondition(expectedRows == rows && !rounds.isEmpty)
    let baseline = try firstBaseline ?? rebuildV8()
    let encodedRounds = try JSONEncoder().encode(rounds)
    let result: [String: Any] = [
        "age": age, "baselineFirst": oldFirst, "sourceSHA256": hash(source), "sourceBytes": source.count,
        "players": files.count, "seasons": rows, "playerLimit": playerLimit, "byteLimit": byteLimit,
        "v8SectionBytes": payload.count, "v8RebuiltBytes": baseline.bytes, "v8Checksum": String(baseline.checksum),
        "v8RebuildSeconds": baseline.seconds,
        "rounds": try JSONSerialization.jsonObject(with: encodedRounds),
    ]
    let json = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
    print(String(decoding: json, as: UTF8.self))
}

func verifyBoundedRetiredHistory() throws {
    let first = ["year": 2028, "name": "A. Example"] as [String: Any]
    let second = ["year": 2026, "name": "B. Example"] as [String: Any]
    let large = ["year": 2024, "name": String(repeating: "Z", count: 2000)] as [String: Any]
    let original = try ["10": first, "20": second, "30": large].mapValues {
        guard let name = $0["name"] as? String else { throw CocoaError(.fileReadCorruptFile) }
        return ["data": try IndexedRetiredHistory.plist([$0]), "name": name]
    }
    guard let data = original["10"]?["data"] as? Data, let secondData = original["20"]?["data"] as? Data else {
        throw CocoaError(.fileReadCorruptFile)
    }
    var section = BoundedRetiredHistory(legacy: original)
    let noWork = try section.migrate(playerLimit: 2, sourceByteLimit: min(data.count, secondData.count) - 1)
    precondition(noWork.players == 0 && section.remainingCount == 3)
    let firstStep = try section.migrate(playerLimit: 1, sourceByteLimit: data.count + secondData.count)
    precondition(firstStep.players == 1 && firstStep.sourceBytes == data.count)
    let prior = section.compactPayloads
    section = try BoundedRetiredHistory(encoded: section.encoded())
    let secondStep = try section.migrate(playerLimit: 4, sourceByteLimit: secondData.count)
    precondition(secondStep.players == 1 && secondStep.sourceBytes == secondData.count && section.remainingCount == 1)
    precondition(section.compactPayloads.prefix(1).elementsEqual(prior))
    let encoded = try section.encoded()
    let reopened = try BoundedRetiredHistory(encoded: encoded)
    for (id, entry) in original {
        let restored = try reopened.restoredEntry(for: id)
        let rows = try IndexedRetiredHistory.rows(in: restored)
        let reference = try IndexedRetiredHistory.rows(in: entry)
        precondition(NSArray(array: rows).isEqual(to: reference))
        precondition(restored["name"] as? String == entry["name"] as? String)
    }
    guard var envelope = try PropertyListSerialization.propertyList(from: encoded, format: nil) as? [String: Any],
          var batches = envelope["compact"] as? [[String: Any]], var payload = batches.first?["payload"] as? Data,
          !payload.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    payload[payload.startIndex] ^= 0xff
    batches[0]["payload"] = payload
    envelope["compact"] = batches
    do {
        _ = try BoundedRetiredHistory(encoded: IndexedRetiredHistory.plist(envelope))
        fatalError("Accepted a damaged compact payload")
    } catch {}
    print("Verified both migration limits, exact reuse and mixed history recovery.")
}
