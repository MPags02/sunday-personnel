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
            let oldRows = try IndexedRetiredHistory.rows(in: oldEntry)
            let newRows = try IndexedRetiredHistory.rows(in: newEntry)
            oldEntry["data"] = nil
            newEntry["data"] = nil
            guard old == restored, NSArray(array: oldRows).isEqual(to: newRows),
                  NSDictionary(dictionary: oldEntry).isEqual(to: newEntry) else {
                fatalError("Player history or metadata changed for \(id)")
            }
            seasonCount += old.count
        }
    }

    let step = max(1, ids.count / 32)
    let selected = Array(stride(from: 0, to: ids.count, by: step).prefix(32)).map { ids[$0] }
    var legacyTimes: [Double] = [], indexedTimes: [Double] = []
    for trial in 0..<6 {
        for compact in trial.isMultiple(of: 2) ? [false, true] : [true, false] {
            let (rows, seconds) = try timed {
                try selected.reduce(0) { count, id in
                    if compact {
                        let entry = try indexed.restoredEntry(for: String(id))
                        guard let raw = entry["data"] as? Data else { fatalError("Missing the selected player") }
                        return count + (try decoder.decode([PlayerSeason].self, from: raw)).count
                    }
                    guard let expected = legacy[id]?.read() else { fatalError("Missing the selected player") }
                    return count + expected.count
                }
            }
            precondition(rows >= selected.count)
            if compact { indexedTimes.append(seconds) } else { legacyTimes.append(seconds) }
        }
    }

    let report: [String: Any] = [
        "age": age, "writer": writer.rawValue, "players": legacy.count, "seasons": seasonCount,
        "sourceBytes": file.count, "sourceSHA256": SHA256.hash(data: file).map { String(format: "%02x", $0) }.joined(),
        "legacyRetiredBytes": payload.count, "indexedRetiredBytes": indexedPage.bytes.count,
        "legacyRawBytes": legacyPage.expandedSize ?? legacyPage.bytes.count, "indexedRawBytes": indexedBytes.count,
        "conversionSeconds": conversion, "compressionSeconds": compression,
        "legacyOpenSeconds": oldOpen, "indexedOpenSeconds": newOpen,
        "selectedPlayers": selected.count, "selectedLegacySeconds": legacyTimes, "selectedIndexedSeconds": indexedTimes,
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
}
