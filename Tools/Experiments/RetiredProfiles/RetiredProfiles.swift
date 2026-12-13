import Foundation

private struct SavedEnvelope: Decodable {
    struct Dynasty: Decodable {
        let vault: Data
        let expandedVault: Int?
    }
    let version: Int
    let dynasty: Dynasty
}

private struct ProbePage: Codable {
    let bytes: Data
    let expandedSize: Int?

    init(_ raw: Data) {
        let page = CareerArchivePage.storing(raw, trimBackingStorage: true)
        bytes = page.bytes
        expandedSize = page.expandedSize
    }

    init(bytes: Data, expandedSize: Int?) {
        self.bytes = bytes
        self.expandedSize = expandedSize
    }

    func read() throws -> Data {
        try CareerArchivePage(bytes, expandedSize: expandedSize).read()
    }
}

private struct InlineVault: Decodable {
    let retirees: [RetiredPlayer]
}

private struct IndexedVault: Decodable {
    let retiredProfiles: IndexedProfiles
}

private struct Identity: Equatable, Codable {
    let player, club, year: Int
    let name: String
    let position: Position

    init(_ retired: RetiredPlayer) {
        player = retired.id
        club = retired.clubID
        year = retired.year
        name = retired.athlete.name
        position = retired.athlete.position
    }

    func retirement(with athlete: Athlete) throws -> RetiredPlayer {
        guard athlete.id == player, athlete.name == name, athlete.position == position else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return RetiredPlayer(athlete: athlete, clubID: club, year: year)
    }
}

private struct ProfileGroup: Codable {
    let payload: ProbePage
    let signature: UInt64

    init(_ payload: ProbePage, startingAt start: Int) {
        self.payload = payload
        signature = Self.signature(of: payload, startingAt: start)
    }

    private static func signature(of payload: ProbePage, startingAt start: Int) -> UInt64 {
        let offset = UInt64(truncatingIfNeeded: start)
        let size = UInt64(truncatingIfNeeded: payload.expandedSize ?? 0)
        return (CareerArchivePage.checksum(of: payload.bytes) ^ offset ^ (size &* 1_099_511_628_211)) &* 1_099_511_628_211
    }

    func validate(startingAt start: Int) throws {
        guard !payload.bytes.isEmpty, signature == Self.signature(of: payload, startingAt: start) else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    func read() throws -> [Athlete] {
        try PropertyListDecoder().decode([Athlete].self, from: payload.read())
    }
}

private struct IndexedProfiles: Codable {
    static let groupSize = 32
    let identities: [Identity]
    let groups: [ProfileGroup]

    init(_ retirees: [RetiredPlayer], using encoder: PropertyListEncoder) throws {
        identities = retirees.map(Identity.init)
        groups = try stride(from: 0, to: retirees.count, by: Self.groupSize).map { offset in
            try autoreleasepool {
                let end = min(retirees.count, offset + Self.groupSize)
                let athletes = retirees[offset..<end].map(\.athlete)
                return ProfileGroup(ProbePage(try encoder.encode(athletes)), startingAt: offset)
            }
        }
    }

    func validate() throws {
        guard groups.count == (identities.count + Self.groupSize - 1) / Self.groupSize else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for (index, group) in groups.enumerated() {
            try group.validate(startingAt: index * Self.groupSize)
        }
    }

    func group(_ index: Int) throws -> [RetiredPlayer] {
        let athletes = try groups[index].read()
        let start = index * Self.groupSize
        let metadata = identities[start..<min(identities.count, start + Self.groupSize)]
        guard metadata.count == athletes.count else { throw CocoaError(.fileReadCorruptFile) }
        return try zip(metadata, athletes).map { try $0.retirement(with: $1) }
    }

    func read(at index: Int) throws -> RetiredPlayer {
        let players = try group(index / Self.groupSize)
        return players[index % Self.groupSize]
    }
}

private struct Stage: Encodable {
    let seasons, retirees, groups, originalFileBytes, originalVaultBytes, indexedVaultBytes, estimatedFileBytes: Int
    let indexedBuildSeconds: Double
}

private struct Sample: Encodable {
    let arm: String
    let retireeCount: Int
    let metadataSignature, lookupSignature, scanSignature: String
    let before, retained: UInt64
    let peak: Int64
    let openSeconds, metadataSeconds, lookupSeconds, scanSeconds: Double
}

enum RetiredProfileProbe {
    static func stage(checkpoint: URL, career: Career, output: URL) throws {
        let source = try Data(contentsOf: checkpoint)
        let decoded = try PropertyListDecoder().decode(SavedEnvelope.self, from: source)
        precondition(decoded.version == 8)
        let savedPage = ProbePage(bytes: decoded.dynasty.vault, expandedSize: decoded.dynasty.expandedVault)
        let original = try savedPage.read()
        let baseline = try PropertyListDecoder().decode(InlineVault.self, from: original).retirees
        precondition(!baseline.isEmpty && career.retirees?.starts(with: baseline) == true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let originalVault = try PropertyListSerialization.propertyList(from: original, format: nil) as! [String: Any]
        let (indexedPage, buildSeconds) = try timed {
            let indexed = try IndexedProfiles(baseline, using: encoder)
            var vault = originalVault
            vault["retirees"] = nil
            vault["retiredProfiles"] = try PropertyListSerialization.propertyList(from: encoder.encode(indexed), format: nil)
            return ProbePage(try PropertyListSerialization.data(fromPropertyList: vault, format: .binary, options: 0))
        }
        let indexedBytes = try indexedPage.read()
        let restored = try PropertyListDecoder().decode(IndexedVault.self, from: indexedBytes).retiredProfiles
        try restored.validate()
        for index in restored.groups.indices {
            try autoreleasepool {
                let retired = try restored.group(index)
                let start = index * IndexedProfiles.groupSize
                precondition(retired.elementsEqual(baseline[start..<(start + retired.count)]))
            }
        }
        precondition(restored.identities == baseline.map(Identity.init))

        var originalShared = originalVault
        originalShared["retirees"] = nil
        var indexedShared = try PropertyListSerialization.propertyList(from: indexedBytes, format: nil) as! [String: Any]
        indexedShared["retiredProfiles"] = nil
        precondition((originalShared as NSDictionary).isEqual(to: indexedShared))

        // A damaged page or a group paired with the wrong rows must fail before it is exposed.
        let first = restored.groups[0]
        var invalid = try PropertyListSerialization.propertyList(from: encoder.encode(first), format: nil) as! [String: Any]
        var invalidPayload = invalid["payload"] as! [String: Any]
        var damaged = first.payload.bytes
        damaged[damaged.startIndex] ^= 1
        invalidPayload["bytes"] = damaged
        invalid["payload"] = invalidPayload
        let corrupt = try PropertyListDecoder().decode(ProfileGroup.self, from:
            PropertyListSerialization.data(fromPropertyList: invalid, format: .binary, options: 0))
        precondition((try? corrupt.validate(startingAt: 0)) == nil)
        precondition((try? first.validate(startingAt: IndexedProfiles.groupSize)) == nil)

        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try encoder.encode(savedPage).write(to: output.appendingPathComponent("inline.vault"))
        try encoder.encode(indexedPage).write(to: output.appendingPathComponent("indexed.vault"))
        try self.emit(Stage(seasons: career.history.count, retirees: baseline.count, groups: restored.groups.count,
                            originalFileBytes: source.count, originalVaultBytes: savedPage.bytes.count,
                            indexedVaultBytes: indexedPage.bytes.count,
                            estimatedFileBytes: source.count - savedPage.bytes.count + indexedPage.bytes.count,
                            indexedBuildSeconds: buildSeconds))
    }

    static func inspect(arm: String, in directory: URL) throws {
        precondition(arm == "inline" || arm == "indexed")
        let before = footprint()
        let file = directory.appendingPathComponent(arm + ".vault")
        if arm == "inline" {
            let (inline, seconds) = try timed {
                try autoreleasepool {
                    try PropertyListDecoder().decode(InlineVault.self, from: open(file)).retirees
                }
            }
            let opened = withExtendedLifetime(inline) { footprint() }
            let (identities, metadata) = timed { inline.map(Identity.init) }
            let (lookups, lookup) = timed { selections(inline.count).map { inline[$0] } }
            let (all, scan) = timed { inline.reduce(UInt64(0), profileSignature) }
            try emit(Sample(arm: arm, retireeCount: inline.count, metadataSignature: try signature(identities),
                            lookupSignature: try signature(lookups), scanSignature: String(all),
                            before: before.bytes, retained: opened.bytes, peak: opened.peak, openSeconds: seconds,
                            metadataSeconds: metadata, lookupSeconds: lookup, scanSeconds: scan))
        } else {
            let (indexed, seconds) = try timed {
                try autoreleasepool {
                    let archive = try PropertyListDecoder().decode(IndexedVault.self, from: open(file)).retiredProfiles
                    try archive.validate()
                    return archive
                }
            }
            let opened = withExtendedLifetime(indexed) { footprint() }
            let (identities, metadata) = timed { indexed.identities }
            let (lookups, lookup) = try timed { try selections(identities.count).map { try indexed.read(at: $0) } }
            let (all, scan) = try timed {
                try indexed.groups.indices.reduce(UInt64(0)) { signature, index in
                    try autoreleasepool { try indexed.group(index).reduce(signature, profileSignature) }
                }
            }
            try emit(Sample(arm: arm, retireeCount: identities.count, metadataSignature: try signature(identities),
                            lookupSignature: try signature(lookups), scanSignature: String(all),
                            before: before.bytes, retained: opened.bytes, peak: opened.peak, openSeconds: seconds,
                            metadataSeconds: metadata, lookupSeconds: lookup, scanSeconds: scan))
        }
    }

    private static func open(_ file: URL) throws -> Data {
        let bytes = try Data(contentsOf: file, options: .mappedIfSafe)
        return try PropertyListDecoder().decode(ProbePage.self, from: bytes).read()
    }

    private static func selections(_ count: Int) -> [Int] {
        let samples = min(count, 12)
        return (0..<samples).map { $0 * count / samples }
    }

    private static func signature<Value: Encodable>(_ rows: Value) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(CareerArchivePage.checksum(of: try encoder.encode(rows)))
    }

    private static func profileSignature(_ signature: UInt64, _ row: RetiredPlayer) -> UInt64 {
        (signature ^ UInt64(row.id) ^ UInt64(row.athlete.age)) &* 1_099_511_628_211
    }

    private static func emit<V: Encodable>(_ value: V) throws {
        print(String(decoding: try JSONEncoder().encode(value), as: UTF8.self))
    }
}
