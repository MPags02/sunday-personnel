import CoreFoundation
import Foundation

/// Reads the property-list values already reconstructed from a retired player's indexed slice.
struct RetiredHistoryDecoder: Decoder, SingleValueDecodingContainer {
    private let value: Any
    let codingPath: [any CodingKey]

    var userInfo: [CodingUserInfoKey: Any] { [:] }

    init(_ value: Any, codingPath: [any CodingKey] = []) {
        self.value = value
        self.codingPath = codingPath
    }

    func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        guard let values = value as? [String: Any] else { throw mismatch([String: Any].self) }
        return KeyedDecodingContainer(Keyed<Key>(values: values, codingPath: codingPath))
    }

    func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
        guard let values = value as? [Any] else { throw mismatch([Any].self) }
        return Unkeyed(values: values, codingPath: codingPath)
    }

    func singleValueContainer() -> any SingleValueDecodingContainer { self }

    // Binary property lists encode Codable's null placeholder as this sentinel string.
    func decodeNil() -> Bool { (value as? String) == "$null" }

    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        if type == Bool.self {
            guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { throw mismatch(type) }
            return try scalar(type)
        }
        if type is any BinaryInteger.Type || type is any BinaryFloatingPoint.Type {
            guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { throw mismatch(type) }
            return try scalar(type)
        }
        if type == String.self || type == Data.self || type == Date.self {
            return try scalar(type)
        }
        return try T(from: self)
    }

    private func scalar<T>(_ type: T.Type) throws -> T {
        guard !decodeNil() else {
            throw DecodingError.valueNotFound(type, .init(codingPath: codingPath, debugDescription: "Null property-list value."))
        }
        guard let result = value as? T else { throw mismatch(type) }
        return result
    }

    private func mismatch(_ type: Any.Type) -> DecodingError {
        .typeMismatch(type, .init(codingPath: codingPath, debugDescription: "Unexpected property-list value."))
    }

    private struct Keyed<Key: CodingKey>: KeyedDecodingContainerProtocol {
        let values: [String: Any]
        let codingPath: [any CodingKey]

        var allKeys: [Key] { values.keys.compactMap { Key(stringValue: $0) } }

        func contains(_ key: Key) -> Bool { values[key.stringValue] != nil }

        func decodeNil(forKey key: Key) throws -> Bool { try entry(for: key).decodeNil() }

        func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
            try entry(for: key).decode(type)
        }

        func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type,
                                                   forKey key: Key) throws -> KeyedDecodingContainer<NestedKey> {
            try entry(for: key).container(keyedBy: type)
        }

        func nestedUnkeyedContainer(forKey key: Key) throws -> any UnkeyedDecodingContainer {
            try entry(for: key).unkeyedContainer()
        }

        func superDecoder() throws -> any Decoder {
            let key = PathKey(stringValue: "super")
            guard let value = values[key.stringValue] else { throw missing(key) }
            return RetiredHistoryDecoder(value, codingPath: codingPath + [key])
        }

        func superDecoder(forKey key: Key) throws -> any Decoder { try entry(for: key) }

        private func entry(for key: Key) throws -> RetiredHistoryDecoder {
            guard let value = values[key.stringValue] else { throw missing(key) }
            return RetiredHistoryDecoder(value, codingPath: codingPath + [key])
        }

        private func missing(_ key: any CodingKey) -> DecodingError {
            .keyNotFound(key, .init(codingPath: codingPath, debugDescription: "Missing property-list key."))
        }
    }

    private struct Unkeyed: UnkeyedDecodingContainer {
        let values: [Any]
        let codingPath: [any CodingKey]
        private(set) var currentIndex = 0

        var count: Int? { values.count }
        var isAtEnd: Bool { currentIndex >= values.count }

        mutating func decodeNil() throws -> Bool {
            guard try entry().decodeNil() else { return false }
            currentIndex += 1
            return true
        }

        mutating func decode<T: Decodable>(_ type: T.Type) throws -> T {
            let result = try entry().decode(type)
            currentIndex += 1
            return result
        }

        mutating func nestedContainer<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
            let result = try entry().container(keyedBy: type)
            currentIndex += 1
            return result
        }

        mutating func nestedUnkeyedContainer() throws -> any UnkeyedDecodingContainer {
            let result = try entry().unkeyedContainer()
            currentIndex += 1
            return result
        }

        mutating func superDecoder() throws -> any Decoder {
            let result = try entry()
            currentIndex += 1
            return result
        }

        private func entry() throws -> RetiredHistoryDecoder {
            let path = codingPath + [PathKey(intValue: currentIndex)]
            guard !isAtEnd else {
                throw DecodingError.valueNotFound(Any.self, .init(codingPath: path, debugDescription: "End of property-list array."))
            }
            return RetiredHistoryDecoder(values[currentIndex], codingPath: path)
        }
    }

    private struct PathKey: CodingKey {
        let stringValue: String
        let intValue: Int?

        init(stringValue: String) {
            self.stringValue = stringValue
            self.intValue = nil
        }

        init(intValue: Int) {
            self.stringValue = String(intValue)
            self.intValue = intValue
        }
    }
}
