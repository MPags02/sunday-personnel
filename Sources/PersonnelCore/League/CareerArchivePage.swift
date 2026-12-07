import Foundation
#if canImport(Compression)
import Compression
#endif

/// A raw plist page or a portable LZ4 block. The disk envelope records the decoded length
/// only for compressed pages, so historical raw pages keep their original representation.
struct CareerArchivePage: Equatable {
    static let maximumBlockSize = 128 * 1_024 * 1_024
    let bytes: Data
    let expandedSize: Int?

    init(_ bytes: Data, expandedSize: Int? = nil) {
        self.bytes = bytes
        self.expandedSize = expandedSize
    }

    /// Finished archives are usually large enough to benefit from a single block. Keep a raw
    /// page when the platform has no system encoder or the data does not become smaller.
    static func storing(_ raw: Data, trimBackingStorage: Bool = false) -> Self {
        #if canImport(Compression)
        if raw.count >= 4_096, raw.count <= Self.maximumBlockSize {
            var packed = Data(count: raw.count - 16)
            let used = packed.withUnsafeMutableBytes { destination in
                raw.withUnsafeBytes { source in
                    guard let target = destination.bindMemory(to: UInt8.self).baseAddress,
                          let start = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                    return compression_encode_buffer(target, destination.count, start, source.count, nil, COMPRESSION_LZ4_RAW)
                }
            }
            if used > 0 {
                packed.count = used
                // Per-book readers keep many small buffers alive for the entire career.
                let bytes = trimBackingStorage ? packed.withUnsafeBytes { Data($0) } : packed
                return Self(bytes, expandedSize: raw.count)
            }
        }
        #endif
        return Self(raw)
    }

    func read() throws -> Data {
        guard let size = expandedSize else { return bytes }
        // A match extension consumes one byte for each additional 255 decoded bytes.
        guard !bytes.isEmpty, size > bytes.count, size <= Self.maximumBlockSize,
              size <= bytes.count * 255 else { throw CocoaError(.fileReadCorruptFile) }
        var raw = Data(count: size)
        let valid = bytes.withUnsafeBytes { packed in
            raw.withUnsafeMutableBytes { output in
                Self.decodeBlock(packed.bindMemory(to: UInt8.self), into: output.bindMemory(to: UInt8.self))
            }
        }
        guard valid else { throw CocoaError(.fileReadCorruptFile) }
        return raw
    }

    static func checksum(of bytes: Data) -> UInt64 {
        // FNV-1a detects damage to the archived bytes.
        bytes.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }

    /// Raw LZ4 block sequences are literals followed by an optional overlapping back-reference.
    /// Keep this reader portable so a career written on an Apple device retains its archives
    /// when opened by the shared engine elsewhere.
    private static func decodeBlock(_ source: UnsafeBufferPointer<UInt8>,
                                    into output: UnsafeMutableBufferPointer<UInt8>) -> Bool {
        guard let input = source.baseAddress, let destination = output.baseAddress else { return false }
        var read = 0, written = 0

        func length(_ nibble: Int) -> Int? {
            guard nibble == 15 else { return nibble }
            var size = nibble
            while read < source.count {
                let extra = Int(input[read])
                read += 1
                size += extra
                if extra < 255 { return size }
            }
            return nil
        }

        while read < source.count {
            let token = Int(input[read])
            read += 1
            guard let literals = length(token >> 4), literals <= source.count - read,
                  literals <= output.count - written else { return false }
            destination.advanced(by: written).update(from: input.advanced(by: read), count: literals)
            read += literals
            written += literals
            if read == source.count { return written == output.count }

            guard source.count - read >= 2 else { return false }
            let distance = Int(input[read]) | (Int(input[read + 1]) << 8)
            read += 2
            guard distance > 0, distance <= written, let match = length(token & 15),
                  match + 4 <= output.count - written else { return false }
            for index in 0..<(match + 4) {
                destination[written + index] = destination[written + index - distance]
            }
            written += match + 4
        }
        return false
    }
}

/// A large season vault split into independently validated raw LZ4 blocks.
struct SeasonVaultBlocks: Codable, Equatable {
    static let blockSize = 16 * 1_024 * 1_024
    private static let maximumBlocks = 32

    struct Block: Codable, Equatable {
        let bytes: Data
        let expandedSize: Int?
        let checksum: UInt64
    }

    let blocks: [Block]

    static func shouldAttempt(_ size: Int) -> Bool {
        #if canImport(Compression)
        return size > CareerArchivePage.maximumBlockSize && size <= blockSize * maximumBlocks
        #else
        return false
        #endif
    }

    static func storing(_ raw: Data) -> Self? {
        guard shouldAttempt(raw.count) else { return nil }
        let encoded = split(raw)
        // Leave incompressible vaults in the original envelope.
        let storedSize = encoded.blocks.reduce(0) { $0 + $1.bytes.count + 64 }
        return storedSize < raw.count ? encoded : nil
    }

    static func split(_ raw: Data, blockBytes: Int = blockSize) -> Self {
        precondition((1...blockSize).contains(blockBytes))
        let blocks = stride(from: raw.startIndex, to: raw.endIndex, by: blockBytes).enumerated().map { index, start in
            let bytes = raw[start..<min(start + blockBytes, raw.endIndex)]
            let page = CareerArchivePage.storing(bytes, trimBackingStorage: true)
            // An uncompressed slice must not retain the complete expanded vault.
            let stored = page.expandedSize == nil ? bytes.withUnsafeBytes { Data($0) } : page.bytes
            return Block(bytes: stored, expandedSize: page.expandedSize, checksum: checksum(stored, at: index))
        }
        return Self(blocks: blocks)
    }

    func read() throws -> Data {
        guard (2...Self.maximumBlocks).contains(blocks.count) else { throw CocoaError(.fileReadCorruptFile) }
        let size = try blocks.enumerated().reduce(0) { total, entry in
            let (index, block) = entry
            let expanded = block.expandedSize ?? block.bytes.count
            guard !block.bytes.isEmpty, (1...Self.blockSize).contains(expanded),
                  block.expandedSize == nil || (expanded > block.bytes.count && expanded <= block.bytes.count * 255),
                  block.checksum == Self.checksum(block.bytes, at: index) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return total + expanded
        }
        var raw = Data()
        raw.reserveCapacity(size)
        for block in blocks {
            raw.append(try CareerArchivePage(block.bytes, expandedSize: block.expandedSize).read())
        }
        return raw
    }

    private static func checksum(_ bytes: Data, at index: Int) -> UInt64 {
        // Include the position so each block must be restored to its original place.
        (CareerArchivePage.checksum(of: bytes) ^ UInt64(index)) &* 1_099_511_628_211
    }
}
