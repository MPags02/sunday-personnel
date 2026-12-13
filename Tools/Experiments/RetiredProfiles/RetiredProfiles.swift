import Foundation

struct ProbePage: Codable, Equatable {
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

struct RetiredProfileIdentity: Equatable, Codable {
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

struct ProfileGroup: Codable, Equatable {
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

enum ProfileLayout: String, Codable {
    case indexed
    case packed
}

struct IndexedProfiles: Codable, Equatable {
    static let groupSize = 32
    let identities: [RetiredProfileIdentity]
    let groups: [ProfileGroup]
    let layout: ProfileLayout
    let directorySignature: UInt64

    init(_ retirees: [RetiredPlayer], layout: ProfileLayout, using encoder: PropertyListEncoder) throws {
        self.layout = layout
        identities = retirees.map(RetiredProfileIdentity.init)
        directorySignature = Self.signature(of: identities)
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
        guard !identities.isEmpty, directorySignature == Self.signature(of: identities),
              groups.count == (identities.count + Self.groupSize - 1) / Self.groupSize else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for (index, group) in groups.enumerated() {
            let start = index * Self.groupSize
            try group.validate(startingAt: start)
            if layout == .packed {
                try autoreleasepool {
                    try PackedProfiles.validate(group.payload.read(), count: min(Self.groupSize, identities.count - start))
                }
            }
        }
    }

    private static func signature(of rows: [RetiredProfileIdentity]) -> UInt64 {
        var signature: UInt64 = 14_695_981_039_346_656_037
        func add(_ bytes: some Sequence<UInt8>) {
            for byte in bytes { signature = (signature ^ UInt64(byte)) &* 1_099_511_628_211 }
        }
        func addNumber(_ value: Int) {
            var bits = UInt64(bitPattern: Int64(value)).littleEndian
            withUnsafeBytes(of: &bits) { add($0) }
        }
        for row in rows {
            addNumber(row.player)
            addNumber(row.club)
            addNumber(row.year)
            addNumber(row.name.utf8.count)
            add(row.name.utf8)
            addNumber(row.position.rawValue.utf8.count)
            add(row.position.rawValue.utf8)
        }
        return signature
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

/// Experimental lossless payload. Names and positions are already stored with the ordered directory.
enum PackedProfiles {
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

    static func validate(_ data: Data, count: Int) throws {
        try data.withUnsafeBytes { bytes in
            var cursor = try Cursor(bytes)
            for _ in 0..<count { try cursor.skip() }
            guard cursor.position == bytes.count else { throw CocoaError(.fileReadCorruptFile) }
        }
    }

    static func read(_ data: Data, for identities: ArraySlice<RetiredProfileIdentity>) throws -> [RetiredPlayer] {
        try data.withUnsafeBytes { bytes in
            var cursor = try Cursor(bytes)
            let players = try identities.map { try cursor.read(for: $0) }
            guard cursor.position == bytes.count else { throw CocoaError(.fileReadCorruptFile) }
            return players
        }
    }

    static func read(_ data: Data, offset: Int, for identity: RetiredProfileIdentity) throws -> RetiredPlayer {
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
        let rowIDs = [RetiredProfileIdentity(row)][...]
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

        mutating func read(for identity: RetiredProfileIdentity) throws -> RetiredPlayer {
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
