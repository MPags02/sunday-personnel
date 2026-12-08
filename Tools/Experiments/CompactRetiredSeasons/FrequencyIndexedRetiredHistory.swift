import CoreFoundation
import Foundation

/// The retired-player index keeps each player's metadata and stores their season rows in an independent slice.
struct FrequencyIndexedRetiredHistory {
    typealias Entries = [String: [String: Any]]

    private enum FormatError: Error { case invalidPage, invalidValue }

    private let fields: [String]
    private let players: Entries

    var count: Int { players.count }

    init(_ data: Data) throws {
        let object = try PropertyListSerialization.propertyList(from: data, format: nil)
        guard let page = object as? [String: Any], let fields = page["fields"] as? [String],
              Set(fields).count == fields.count,
              let players = page["players"] as? Entries, !players.isEmpty else { throw FormatError.invalidPage }
        self.fields = fields
        self.players = players
    }

    static func encode(_ legacy: Entries) throws -> Data {
        guard !legacy.isEmpty else { throw FormatError.invalidPage }
        var occurrences: [String: Int] = [:]
        for entry in legacy.values {
            try autoreleasepool { try countFields(in: rows(in: entry), at: 0, into: &occurrences) }
        }
        let names = occurrences.keys.sorted { left, right in
            let a = occurrences[left, default: 0], b = occurrences[right, default: 0]
            return a == b ? left < right : a > b
        }
        let indices = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($0.element, $0.offset) })
        var indexed: Entries = [:]
        indexed.reserveCapacity(legacy.count)
        for (id, original) in legacy {
            indexed[id] = try autoreleasepool {
                var entry = original
                var slice = SliceWriter(indices: indices)
                try slice.write(rows(in: original), at: 0)
                entry["data"] = Data(slice.bytes)
                return entry
            }
        }
        return try plist(["fields": names, "players": indexed])
    }

    func restoredEntry(for id: String) throws -> [String: Any] {
        guard var entry = players[id], let slice = entry["data"] as? Data else { throw FormatError.invalidPage }
        var reader = SliceReader(fields: fields, bytes: Array(slice))
        guard let rows = try reader.value(at: 0) as? [[String: Any]],
              !rows.isEmpty, reader.remaining == 0 else { throw FormatError.invalidPage }
        entry["data"] = try Self.plist(rows)
        return entry
    }

    static func rows(in entry: [String: Any]) throws -> [[String: Any]] {
        guard let data = entry["data"] as? Data,
              let rows = try PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Any]],
              !rows.isEmpty else { throw FormatError.invalidPage }
        return rows
    }

    static func plist(_ value: Any) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
    }

    private static func countFields(in value: Any, at depth: Int, into counts: inout [String: Int]) throws {
        guard depth < 128 else { throw FormatError.invalidValue }
        if let dictionary = value as? [String: Any] {
            for (key, item) in dictionary {
                counts[key, default: 0] += 1
                try countFields(in: item, at: depth + 1, into: &counts)
            }
        } else if let array = value as? [Any] {
            for item in array { try countFields(in: item, at: depth + 1, into: &counts) }
        }
    }

    private enum Tag: UInt8 {
        case off, on, integer, floating, string, data, list, dictionary, date, unsigned
    }

    private struct SliceWriter {
        let indices: [String: Int]
        var bytes: [UInt8] = []

        mutating func write(_ value: Any, at depth: Int) throws {
            guard depth < 128 else { throw FormatError.invalidValue }
            switch value {
            case let number as NSNumber:
                writeNumber(number)
            case let text as String:
                bytes.append(Tag.string.rawValue)
                integer(UInt64(text.utf8.count))
                bytes.append(contentsOf: text.utf8)
            case let data as Data:
                bytes.append(Tag.data.rawValue)
                integer(UInt64(data.count))
                bytes.append(contentsOf: data)
            case let date as Date:
                bytes.append(Tag.date.rawValue)
                floating(date.timeIntervalSinceReferenceDate)
            case let list as [Any]:
                bytes.append(Tag.list.rawValue)
                integer(UInt64(list.count))
                for child in list { try write(child, at: depth + 1) }
            case let object as [String: Any]:
                bytes.append(Tag.dictionary.rawValue)
                integer(UInt64(object.count))
                for key in object.keys.sorted() {
                    guard let index = indices[key], let child = object[key] else { throw FormatError.invalidValue }
                    integer(UInt64(index))
                    try write(child, at: depth + 1)
                }
            default:
                throw FormatError.invalidValue
            }
        }

        private mutating func writeNumber(_ value: NSNumber) {
            if CFGetTypeID(value) == CFBooleanGetTypeID() {
                bytes.append((value.boolValue ? Tag.on : Tag.off).rawValue)
                return
            }
            let type = UInt8(bitPattern: value.objCType.pointee)
            if type == UInt8(ascii: "d") || type == UInt8(ascii: "f") {
                bytes.append(Tag.floating.rawValue)
                floating(value.doubleValue)
            } else if (type == UInt8(ascii: "Q") || type == UInt8(ascii: "L")), value.uint64Value > UInt64(Int64.max) {
                bytes.append(Tag.unsigned.rawValue)
                integer(value.uint64Value)
            } else {
                let signed = value.int64Value
                bytes.append(Tag.integer.rawValue)
                integer(signed < 0 ? UInt64(-(signed + 1)) * 2 + 1 : UInt64(signed) * 2)
            }
        }

        private mutating func integer(_ value: UInt64) {
            var rest = value
            while rest >= 128 {
                bytes.append(UInt8(rest & 127) | 128)
                rest >>= 7
            }
            bytes.append(UInt8(rest))
        }

        private mutating func floating(_ value: Double) {
            var bits = value.bitPattern.littleEndian
            withUnsafeBytes(of: &bits) { bytes.append(contentsOf: $0) }
        }
    }

    private struct SliceReader {
        let fields: [String]
        let bytes: [UInt8]
        private var cursor = 0
        var remaining: Int { bytes.count - cursor }

        init(fields: [String], bytes: [UInt8]) {
            self.fields = fields
            self.bytes = bytes
        }

        mutating func value(at depth: Int) throws -> Any {
            guard depth < 128, let kind = Tag(rawValue: try octet()) else { throw FormatError.invalidValue }
            switch kind {
            case .off: return false
            case .on: return true
            case .integer:
                let coded = try integer()
                let magnitude = Int64(coded >> 1)
                return NSNumber(value: coded & 1 == 0 ? magnitude : -magnitude - 1)
            case .floating: return try floating()
            case .string:
                let utf8 = try take(length())
                guard let string = String(bytes: utf8, encoding: .utf8) else { throw FormatError.invalidValue }
                return string
            case .data: return try Data(take(length()))
            case .list:
                let count = try length()
                var children: [Any] = []
                children.reserveCapacity(count)
                for _ in 0..<count { children.append(try value(at: depth + 1)) }
                return children
            case .dictionary:
                let count = try length()
                guard count <= fields.count, count <= remaining / 2 else { throw FormatError.invalidValue }
                var result: [String: Any] = [:]
                for _ in 0..<count {
                    guard let index = Int(exactly: try integer()), fields.indices.contains(index),
                          result[fields[index]] == nil else { throw FormatError.invalidValue }
                    result[fields[index]] = try value(at: depth + 1)
                }
                return result
            case .date: return Date(timeIntervalSinceReferenceDate: try floating())
            case .unsigned: return try NSNumber(value: integer())
            }
        }

        private mutating func octet() throws -> UInt8 {
            guard remaining > 0 else { throw FormatError.invalidValue }
            defer { cursor += 1 }
            return bytes[cursor]
        }

        private mutating func integer() throws -> UInt64 {
            var value: UInt64 = 0
            for shift in stride(from: 0, to: 64, by: 7) {
                let byte = try octet()
                let digit = UInt64(byte & 127)
                guard digit <= UInt64.max >> shift else { throw FormatError.invalidValue }
                value |= digit << shift
                if byte < 128 { return value }
            }
            throw FormatError.invalidValue
        }

        private mutating func length() throws -> Int {
            guard let length = Int(exactly: try integer()), length <= remaining else { throw FormatError.invalidValue }
            return length
        }

        private mutating func take(_ count: Int) throws -> ArraySlice<UInt8> {
            guard count <= remaining else { throw FormatError.invalidValue }
            defer { cursor += count }
            return bytes[cursor..<(cursor + count)]
        }

        private mutating func floating() throws -> Double {
            let data = try take(8)
            var bits: UInt64 = 0
            for (index, byte) in data.enumerated() { bits |= UInt64(byte) << (index * 8) }
            return Double(bitPattern: bits)
        }
    }
}
