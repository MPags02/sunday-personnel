import CoreFoundation
import CryptoKit
import Foundation

private func timed<T>(_ action: () throws -> T) rethrows -> (T, Double) {
    let start = DispatchTime.now().uptimeNanoseconds
    let result = try autoreleasepool { try action() }
    return (result, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9)
}

enum RetiredHistoryWriter: String {
    case frequency, singlePass = "single-pass"

    func encode(_ entries: IndexedRetiredHistory.Entries) throws -> Data {
        switch self {
        case .frequency: return try FrequencyIndexedRetiredHistory.encode(entries)
        case .singlePass: return try IndexedRetiredHistory.encode(entries)
        }
    }
}

private enum RetiredHistoryReader {
    case v8, reconstructed, direct
}

func measureNativeRetiredHistory(_ checkpoint: URL, age: Int, writer: RetiredHistoryWriter) throws {
    let file = try Data(contentsOf: checkpoint)
    let object = try PropertyListSerialization.propertyList(from: file, format: nil)
    guard let envelope = object as? [String: Any], envelope["version"] as? Int == 8,
          let dynasty = envelope["dynasty"] as? [String: Any],
          let page = dynasty["retiredHistory"] as? [String: Any],
          let payload = page["payload"] as? Data,
          let checksum = (page["checksum"] as? NSNumber)?.uint64Value,
          CareerArchivePage.checksum(of: payload) == checksum else {
        fatalError("Expected the verified V8 retired-player page")
    }
    let legacyPage = CareerArchivePage(payload, expandedSize: page["expandedSize"] as? Int)
    let decoder = PropertyListDecoder()
    let (legacy, oldOpen) = try timed { try decoder.decode([Int: FiledPlayerSeasons].self, from: legacyPage.read()) }
    guard let original = try PropertyListSerialization.propertyList(from: legacyPage.read(), format: nil)
            as? IndexedRetiredHistory.Entries else { fatalError("Expected archived player files") }
    let (indexedBytes, conversion) = try timed { try writer.encode(original) }
    let (indexedPage, compression) = timed { CareerArchivePage.storing(indexedBytes) }
    let (indexed, newOpen) = try timed { try IndexedRetiredHistory(indexedPage.read()) }
    precondition(indexed.count == legacy.count && !legacy.isEmpty && original.count == legacy.count)

    var seasonCount = 0
    let ids = legacy.keys.sorted()
    for id in ids {
        try autoreleasepool {
            guard let legacyFile = legacy[id], let old = legacyFile.read(),
                  var oldEntry = original[String(id)] else { fatalError("Could not read legacy player \(id)") }
            var newEntry = try indexed.restoredEntry(for: String(id))
            guard let recoveredData = newEntry["data"] as? Data else { fatalError("Missing the reconstructed player") }
            let restored = try decoder.decode([PlayerSeason].self, from: recoveredData)
            let direct = try indexed.decodeRows([PlayerSeason].self, for: String(id))
            let oldRows = try IndexedRetiredHistory.rows(in: oldEntry)
            let newRows = try IndexedRetiredHistory.rows(in: newEntry)
            oldEntry["data"] = nil
            newEntry["data"] = nil
            guard old == restored, old == direct, NSArray(array: oldRows).isEqual(to: newRows),
                  NSDictionary(dictionary: oldEntry).isEqual(to: newEntry) else {
                fatalError("Player history or metadata changed for \(id)")
            }
            seasonCount += old.count
        }
    }

    let step = max(1, ids.count / 32)
    let selected = Array(stride(from: 0, to: ids.count, by: step).prefix(32)).map { ids[$0] }
    let selectedRows = selected.reduce(0) { count, id in count + legacy[id]!.read()!.count }
    let readOrder: [[RetiredHistoryReader]] = [
        [.v8, .reconstructed, .direct],
        [.reconstructed, .direct, .v8],
        [.direct, .v8, .reconstructed],
        [.v8, .direct, .reconstructed],
        [.reconstructed, .v8, .direct],
        [.direct, .reconstructed, .v8],
    ]
    var times: [RetiredHistoryReader: [Double]] = [:]
    for order in readOrder {
        for reader in order {
            let (rows, seconds) = try timed {
                try selected.reduce(0) { count, id in
                    let seasons: [PlayerSeason]
                    switch reader {
                    case .v8:
                        guard let original = legacy[id]?.read() else { fatalError("Missing the selected player") }
                        seasons = original
                    case .reconstructed:
                        let entry = try indexed.restoredEntry(for: String(id))
                        guard let raw = entry["data"] as? Data else { fatalError("Missing the selected player") }
                        seasons = try decoder.decode([PlayerSeason].self, from: raw)
                    case .direct:
                        seasons = try indexed.decodeRows([PlayerSeason].self, for: String(id))
                    }
                    return count + seasons.count
                }
            }
            precondition(rows == selectedRows)
            times[reader, default: []].append(seconds)
        }
    }

    let report: [String: Any] = [
        "age": age, "writer": writer.rawValue, "players": legacy.count, "seasons": seasonCount,
        "sourceBytes": file.count, "sourceSHA256": SHA256.hash(data: file).map { String(format: "%02x", $0) }.joined(),
        "legacyRetiredBytes": payload.count, "indexedRetiredBytes": indexedPage.bytes.count,
        "legacyRawBytes": legacyPage.expandedSize ?? legacyPage.bytes.count, "indexedRawBytes": indexedBytes.count,
        "conversionSeconds": conversion, "compressionSeconds": compression,
        "legacyOpenSeconds": oldOpen, "indexedOpenSeconds": newOpen,
        "selectedPlayers": selected.count, "selectedRows": selectedRows,
        "indexedSHA256": SHA256.hash(data: indexedBytes).map { String(format: "%02x", $0) }.joined(),
        "selectedLegacySeconds": times[.v8]!, "selectedIndexedSeconds": times[.reconstructed]!,
        "selectedDirectSeconds": times[.direct]!,
    ]
    let json = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
    print(String(decoding: json, as: UTF8.self))
}

func verifyCompactValues(writer: RetiredHistoryWriter) throws {
    let date = Date(timeIntervalSinceReferenceDate: 300_756.125)
    let values: [String: Any] = [
        "signed": NSNumber(value: Int64.min), "unsigned": NSNumber(value: UInt64.max),
        "integer": NSNumber(value: 1), "flag": true, "decimal": 2.375,
        "text": "Étoile 🏈", "data": Data([0, 128, 255]), "date": date,
        "nested": ["empty": [Int](), "ordered": [12, -2, 11]],
    ]
    let entry = ["metadata": "original", "data": try IndexedRetiredHistory.plist([values])] as [String: Any]
    let packed = try writer.encode(["19": entry])
    let indexed = try IndexedRetiredHistory(packed)
    let restored = try indexed.restoredEntry(for: "19")
    let rows = try IndexedRetiredHistory.rows(in: restored)
    guard rows.count == 1, let flag = rows[0]["flag"] as? NSNumber, let integer = rows[0]["integer"] as? NSNumber,
          CFGetTypeID(flag) == CFBooleanGetTypeID(), CFGetTypeID(integer) != CFBooleanGetTypeID(),
          (rows[0]["signed"] as? NSNumber)?.int64Value == Int64.min,
          (rows[0]["unsigned"] as? NSNumber)?.uint64Value == UInt64.max,
          (rows[0]["decimal"] as? Double)?.bitPattern == Double(2.375).bitPattern,
          NSDictionary(dictionary: rows[0]).isEqual(to: values), restored["metadata"] as? String == "original" else {
        fatalError("The compact codec changed a property-list value or metadata field")
    }
    let root = try PropertyListSerialization.propertyList(from: packed, format: nil)
    guard var damaged = root as? [String: Any], var players = damaged["players"] as? IndexedRetiredHistory.Entries,
          let bytes = players["19"]?["data"] as? Data else { fatalError("Expected the indexed player slice") }
    players["19"]?["data"] = Data(bytes.dropLast())
    damaged["players"] = players
    let broken = try IndexedRetiredHistory(IndexedRetiredHistory.plist(damaged))
    do {
        _ = try broken.restoredEntry(for: "19")
        fatalError("The compact decoder accepted a truncated player slice")
    } catch {
        print("Verified scalar types, nested rows, metadata and truncated-slice rejection.")
    }
    do {
        _ = try broken.decodeRows([RetiredDecoderFixture].self, for: "19")
        fatalError("The direct reader accepted a truncated slice")
    } catch {}
    try verifyDirectDecoder()
}

private struct RetiredDecoderFixture: Codable, Equatable {
    let year: Int
    let clubSplits: [Int: Int]
    let count: UInt64
    let number: Double
    let flag: Bool
    let name: String?
    let payload: Data
    let date: Date
}

private func verifyDirectDecoder() throws {
    let fixture = RetiredDecoderFixture(year: Int.min, clubSplits: [-4: -91, 6: 2], count: UInt64.max, number: -2.75,
                                       flag: true, name: nil, payload: Data([255, 1, 0]),
                                       date: Date(timeIntervalSinceReferenceDate: 300_756.125))
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    let entry: [String: Any] = ["data": try encoder.encode([fixture])]
    let index = try IndexedRetiredHistory(IndexedRetiredHistory.encode(["19": entry]))
    let recovered = try index.decodeRows([RetiredDecoderFixture].self, for: "19")
    precondition(recovered == [fixture])

    let optionalNames: [String?] = [nil, "$null", "A. Example"]
    let rawNames = try encoder.encode(optionalNames)
    let nativeNames = try PropertyListDecoder().decode([String?].self, from: rawNames)
    let decodedValues = try PropertyListSerialization.propertyList(from: rawNames, format: nil)
    let directNames = try RetiredHistoryDecoder(decodedValues).decode([String?].self)
    precondition(directNames == nativeNames)

    let badRows = [
        ["year": true],
        ["year": false, "clubSplits": fixture.clubSplits, "count": fixture.count, "number": fixture.number,
         "flag": fixture.flag, "payload": fixture.payload, "date": fixture.date],
        ["year": 42, "clubSplits": ["other": "invalid"]],
    ]
    for row in badRows {
        do {
            _ = try RetiredHistoryDecoder(row).decode(RetiredDecoderFixture.self)
            fatalError("Accepted an invalid retired-season row")
        } catch is DecodingError {}
    }
}
