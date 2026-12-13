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

private enum ProfileLayout: String, Codable {
    case indexed
    case packed
}

private struct IndexedProfiles: Codable {
    static let groupSize = 32
    let identities: [Identity]
    let groups: [ProfileGroup]
    let layout: ProfileLayout

    init(_ retirees: [RetiredPlayer], layout: ProfileLayout, using encoder: PropertyListEncoder) throws {
        self.layout = layout
        identities = retirees.map(Identity.init)
        groups = try stride(from: 0, to: retirees.count, by: Self.groupSize).map { offset in
            try autoreleasepool {
                let end = min(retirees.count, offset + Self.groupSize)
                let athletes = retirees[offset..<end].map(\.athlete)
                let bytes = layout == .indexed ? try encoder.encode(athletes) : PackedProfiles.encode(athletes)
                return ProfileGroup(ProbePage(bytes), startingAt: offset)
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
        let start = index * Self.groupSize
        let metadata = identities[start..<min(identities.count, start + Self.groupSize)]
        if layout == .packed {
            let bytes = try groups[index].payload.read()
            return try PackedProfiles.read(bytes, for: metadata)
        }
        let athletes = try groups[index].read()
        guard metadata.count == athletes.count else { throw CocoaError(.fileReadCorruptFile) }
        return try zip(metadata, athletes).map { try $0.retirement(with: $1) }
    }

    func read(at index: Int) throws -> RetiredPlayer {
        let groupIndex = index / Self.groupSize
        if layout == .packed {
            let bytes = try groups[groupIndex].payload.read()
            return try PackedProfiles.read(bytes, offset: index % Self.groupSize, for: identities[index])
        }
        return try group(groupIndex)[index % Self.groupSize]
    }
}

private struct Stage: Encodable {
    let seasons, retirees, groups, originalFileBytes, originalVaultBytes, indexedVaultBytes, estimatedFileBytes: Int
    let packedVaultBytes, packedEstimatedFileBytes: Int
    let indexedBuildSeconds, packedBuildSeconds: Double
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
        let (indexedPage, indexedSeconds) = try prepare(.indexed, from: originalVault, retirees: baseline, encoder: encoder)
        let (packedPage, packedSeconds) = try prepare(.packed, from: originalVault, retirees: baseline, encoder: encoder)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try encoder.encode(savedPage).write(to: output.appendingPathComponent("inline.vault"))
        try encoder.encode(indexedPage).write(to: output.appendingPathComponent("indexed.vault"))
        try encoder.encode(packedPage).write(to: output.appendingPathComponent("packed.vault"))
        try self.emit(Stage(seasons: career.history.count, retirees: baseline.count,
                            groups: (baseline.count + IndexedProfiles.groupSize - 1) / IndexedProfiles.groupSize,
                            originalFileBytes: source.count, originalVaultBytes: savedPage.bytes.count,
                            indexedVaultBytes: indexedPage.bytes.count,
                            estimatedFileBytes: source.count - savedPage.bytes.count + indexedPage.bytes.count,
                            packedVaultBytes: packedPage.bytes.count,
                            packedEstimatedFileBytes: source.count - savedPage.bytes.count + packedPage.bytes.count,
                            indexedBuildSeconds: indexedSeconds, packedBuildSeconds: packedSeconds))
    }

    private static func prepare(_ layout: ProfileLayout, from originalVault: [String: Any], retirees: [RetiredPlayer],
                                encoder: PropertyListEncoder) throws -> (ProbePage, Double) {
        let (page, buildSeconds) = try timed {
            let indexed = try IndexedProfiles(retirees, layout: layout, using: encoder)
            var vault = originalVault
            vault["retirees"] = nil
            vault["retiredProfiles"] = try PropertyListSerialization.propertyList(from: encoder.encode(indexed), format: nil)
            return ProbePage(try PropertyListSerialization.data(fromPropertyList: vault, format: .binary, options: 0))
        }
        let vaultBytes = try page.read()
        let restored = try PropertyListDecoder().decode(IndexedVault.self, from: vaultBytes).retiredProfiles
        precondition(restored.layout == layout)
        try restored.validate()
        for index in restored.groups.indices {
            try autoreleasepool {
                let retired = try restored.group(index)
                let start = index * IndexedProfiles.groupSize
                precondition(retired.elementsEqual(retirees[start..<(start + retired.count)]))
            }
        }
        for index in selections(retirees.count) {
            let actual = try restored.read(at: index)
            precondition(actual == retirees[index])
        }
        precondition(restored.identities == retirees.map(Identity.init))

        var originalShared = originalVault
        originalShared["retirees"] = nil
        var indexedShared = try PropertyListSerialization.propertyList(from: vaultBytes, format: nil) as! [String: Any]
        indexedShared["retiredProfiles"] = nil
        precondition((originalShared as NSDictionary).isEqual(to: indexedShared))

        // Corrupt payloads and misplaced groups must fail validation before serving a directory.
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
        if layout == .packed {
            try PackedProfiles.checkBoundaries(using: retirees[0])
        }
        return (page, buildSeconds)
    }

    static func inspect(arm: String, in directory: URL) throws {
        precondition(arm == "inline" || ProfileLayout(rawValue: arm) != nil)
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
                    precondition(archive.layout.rawValue == arm)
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

/// Experimental lossless payload. Names and positions are already stored with the ordered directory.
private enum PackedProfiles {
    private static let version: UInt8 = 1

    private struct ExtraFields: OptionSet {
        let rawValue: UInt8
        static let gapAttack = Self(rawValue: 1)
        static let pocketPatience = Self(rawValue: 2)
        static let ceiling = Self(rawValue: 4)
        static let known: Self = [.gapAttack, .pocketPatience, .ceiling]

        var recordWords: Int {
            let optional = (contains(.gapAttack) ? 1 : 0) + (contains(.pocketPatience) ? 1 : 0)
            return 11 + optional + (contains(.ceiling) ? 6 : 0)
        }
    }

    static func encode(_ athletes: [Athlete]) -> Data {
        var data = Data([version])
        data.reserveCapacity(1 + athletes.count * 113)
        func write(_ bits: UInt64) {
            var little = bits.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        func writeSkills(_ skills: Skills) {
            write(skills.power.bitPattern)
            write(skills.speed.bitPattern)
            write(skills.technique.bitPattern)
            write(skills.awareness.bitPattern)
            write(skills.hands.bitPattern)
            write(skills.stamina.bitPattern)
        }
        for athlete in athletes {
            var fields: ExtraFields = []
            if athlete.style.gapAttack != nil { fields.insert(.gapAttack) }
            if athlete.originalPocketPatience != nil { fields.insert(.pocketPatience) }
            if athlete.ceiling != nil { fields.insert(.ceiling) }
            data.append(fields.rawValue)
            write(UInt64(bitPattern: Int64(athlete.age)))
            write(UInt64(bitPattern: Int64(athlete.weeksOut)))
            writeSkills(athlete.skills)
            write(athlete.style.vertical.bitPattern)
            write(athlete.style.risk.bitPattern)
            write(athlete.style.patience.bitPattern)
            if let gapAttack = athlete.style.gapAttack { write(gapAttack.bitPattern) }
            if let patience = athlete.originalPocketPatience { write(patience.bitPattern) }
            if let ceiling = athlete.ceiling { writeSkills(ceiling) }
        }
        return data
    }

    static func read(_ data: Data, for identities: ArraySlice<Identity>) throws -> [RetiredPlayer] {
        try data.withUnsafeBytes { bytes in
            var cursor = try Cursor(bytes)
            let players = try identities.map { try cursor.read(for: $0) }
            guard cursor.position == bytes.count else { throw CocoaError(.fileReadCorruptFile) }
            return players
        }
    }

    static func read(_ data: Data, offset: Int, for identity: Identity) throws -> RetiredPlayer {
        try data.withUnsafeBytes { bytes in
            var cursor = try Cursor(bytes)
            for _ in 0..<offset { try cursor.skip() }
            return try cursor.read(for: identity)
        }
    }

    static func checkBoundaries(using model: RetiredPlayer) throws {
        var player = model.athlete
        player.age = Int.min
        player.weeksOut = Int.max
        player.style.gapAttack = -0.0
        player.originalPocketPatience = Double.leastNonzeroMagnitude
        player.ceiling = player.skills
        let row = RetiredPlayer(athlete: player, clubID: model.clubID, year: model.year)
        let payload = encode([player])
        let rowIDs = [Identity(row)][...]
        let recovered = try read(payload, for: rowIDs)
        precondition(recovered == [row] && recovered[0].athlete.style.gapAttack?.bitPattern == (-0.0 as Double).bitPattern)
        precondition((try? read(Data(payload.dropLast()), for: rowIDs)) == nil)
        precondition((try? read(payload + Data([0]), for: rowIDs)) == nil)
        var invalid = payload
        invalid[0] = 0
        precondition((try? read(invalid, for: rowIDs)) == nil)
        invalid = payload
        invalid[1] = 0x80
        precondition((try? read(invalid, for: rowIDs)) == nil)
    }

    private struct Cursor {
        let bytes: UnsafeRawBufferPointer
        var position = 1

        init(_ bytes: UnsafeRawBufferPointer) throws {
            guard bytes.first == version else { throw CocoaError(.fileReadCorruptFile) }
            self.bytes = bytes
        }

        mutating func skip() throws {
            let extra = try nextFields()
            position += extra.recordWords * MemoryLayout<UInt64>.size
        }

        mutating func read(for identity: Identity) throws -> RetiredPlayer {
            let fields = try nextFields()
            let age = Int(Int64(bitPattern: word()))
            let weeksOut = Int(Int64(bitPattern: word()))
            let skills = readSkills()
            var style = Tendencies(vertical: decimal(), risk: decimal(), patience: decimal())
            if fields.contains(.gapAttack) { style.gapAttack = decimal() }
            var athlete = Athlete(id: identity.player, name: identity.name, position: identity.position, age: age,
                                  skills: skills, style: style, weeksOut: weeksOut)
            if fields.contains(.pocketPatience) { athlete.originalPocketPatience = decimal() }
            if fields.contains(.ceiling) { athlete.ceiling = readSkills() }
            return RetiredPlayer(athlete: athlete, clubID: identity.club, year: identity.year)
        }

        private mutating func nextFields() throws -> ExtraFields {
            guard position < bytes.count else { throw CocoaError(.fileReadCorruptFile) }
            let fields = ExtraFields(rawValue: bytes[position])
            position += 1
            guard fields.isSubset(of: .known), fields.recordWords * MemoryLayout<UInt64>.size <= bytes.count - position else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return fields
        }

        private mutating func word() -> UInt64 {
            let bits = bytes.loadUnaligned(fromByteOffset: position, as: UInt64.self)
            position += MemoryLayout<UInt64>.size
            return UInt64(littleEndian: bits)
        }

        private mutating func decimal() -> Double { Double(bitPattern: word()) }

        private mutating func readSkills() -> Skills {
            Skills(power: decimal(), speed: decimal(), technique: decimal(), awareness: decimal(),
                   hands: decimal(), stamina: decimal())
        }
    }
}
