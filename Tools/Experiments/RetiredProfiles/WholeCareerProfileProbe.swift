import CryptoKit
import Foundation

private struct ArchiveSnapshot: Decodable {
    struct Dynasty: Decodable {
        let vault: Data
        let expandedVault: Int?
    }
    let version: Int
    let dynasty: Dynasty

    static func open(_ path: URL) throws -> ArchiveSnapshot {
        try PropertyListDecoder().decode(Self.self, from: Data(contentsOf: path, options: .mappedIfSafe))
    }
}

private struct OpenSample: Encodable {
    let arm: String
    let age, retireeCount, filedCount, firstVersion, secondVersion, checkpointBytes: Int
    let openSeconds, identitySeconds, selectedReadSeconds, weekSeconds, saveSeconds, warmSaveSeconds: Double
    let initialFootprint, openedFootprint: UInt64
    let openPeak, weekPeak, savePeak: Int64
    let identicalWarmVault: Bool
}

enum WholeCareerProfileProbe {
    static func migrate(_ directory: URL, id: UUID) throws {
        let disk = CareerDisk(directory: directory)
        let checkpoint = file(id, in: directory, type: "career")
        let backup = file(id, in: directory, type: "backup")
        let previous = try digest(checkpoint)
        let start = try intact(disk, id: id)
        precondition(start.retiredProfiles.files.isEmpty && RetiredProfileExperiment.writePacked)
        let (_, seconds) = try timed { try autoreleasepool { try disk.save(start) } }
        let migrated = try intact(disk, id: id)
        let verifiedBackup = try digest(backup) == previous
        let version = try ArchiveSnapshot.open(checkpoint).version
        precondition(verifiedBackup && migrated == start && version == RetiredProfileExperiment.version)
        let filed = migrated.retiredProfiles.files.reduce(0) { $0 + $1.identities.count }
        precondition(filed > 0)
        try output(Migration(age: migrated.history.count, seconds: seconds, profiles: filed,
                             bytes: try length(checkpoint), exactBackup: verifiedBackup))
    }

    static func measure(_ directory: URL, arm: String, id: UUID) throws {
        precondition(arm == "control" || arm == "packed")
        let packed = arm == "packed"
        let disk = CareerDisk(directory: directory)
        let checkpoint = file(id, in: directory, type: "career")
        let backup = file(id, in: directory, type: "backup")
        let initialFootprint = footprint()
        let (opened, openSeconds) = try timed { try autoreleasepool { try intact(disk, id: id) } }
        let atOpen = withExtendedLifetime(opened) { footprint() }
        let age = opened.history.count
        let profileCount = opened.retiredProfiles.count
        let filed = opened.retiredProfiles.files.reduce(0) { $0 + $1.identities.count }
        precondition(opened.week == 1 && profileCount >= 12 && (filed > 0) == packed)
        let (identities, identitySeconds) = timed { opened.retiredProfiles.identities }
        let sampleIndices = (0..<12).map { profileCount * $0 / 12 }
        let (selected, selectedReadSeconds) = try timed {
            try sampleIndices.map { try opened.retiredProfiles.record(at: $0) }
        }
        precondition(selected.map { $0.map(RetiredProfileIdentity.init) } ==
                     sampleIndices.map { Optional(identities[$0]) })

        let originalDigest = try digest(checkpoint)
        var playing = opened
        let (_, weekSeconds) = try timed { try autoreleasepool { try playing.advanceWeek() } }
        let afterWeek = withExtendedLifetime(playing) { footprint() }
        precondition(playing.week == 2)
        let (_, saveSeconds) = try timed { try autoreleasepool { try disk.save(playing) } }
        let afterSave = withExtendedLifetime(playing) { footprint() }
        precondition(tryEqualsDigest(backup, originalDigest))
        let (firstVersion, savedVault) = try vaultDigest(checkpoint)
        let weekTwoDigest = try digest(checkpoint)
        let (_, warmSaveSeconds) = try timed { try autoreleasepool { try disk.save(playing) } }
        let (secondVersion, warmVault) = try vaultDigest(checkpoint)
        let sameVault = savedVault == warmVault
        precondition(sameVault && tryEqualsDigest(backup, weekTwoDigest))
        let expectedVersion = packed ? RetiredProfileExperiment.version : 8
        precondition(firstVersion == expectedVersion && secondVersion == expectedVersion)
        let verified = try intact(disk, id: id)
        precondition(verified == playing)
        try output(OpenSample(arm: arm, age: age, retireeCount: profileCount, filedCount: filed,
                              firstVersion: firstVersion, secondVersion: secondVersion,
                              checkpointBytes: try length(checkpoint), openSeconds: openSeconds,
                              identitySeconds: identitySeconds, selectedReadSeconds: selectedReadSeconds,
                              weekSeconds: weekSeconds, saveSeconds: saveSeconds, warmSaveSeconds: warmSaveSeconds,
                              initialFootprint: initialFootprint.bytes, openedFootprint: atOpen.bytes,
                              openPeak: atOpen.peak, weekPeak: afterWeek.peak, savePeak: afterSave.peak,
                              identicalWarmVault: sameVault))
    }

    static func verify(control: URL, packed: URL, id: UUID) throws {
        let ordinary = CareerDisk(directory: control)
        let disk = CareerDisk(directory: packed)
        let base = try intact(ordinary, id: id)
        let current = try intact(disk, id: id)
        precondition(base.week == 2 && base == current)
        precondition(base.retiredProfiles.identities == current.retiredProfiles.identities)
        if let player = current.retiredProfiles.wrappedValue?.first {
            try PackedProfiles.checkBoundaries(using: player)
        }
        let payload = try disk.export(id)
        precondition(!payload.fromBackup && SHA256.hash(data: payload.data) == digestExisting(file(id, in: packed, type: "career")))
        let incoming = CareerDisk(directory: packed.appendingPathComponent("imported", isDirectory: true))
        let transferred = try incoming.install(incoming.previewImport(payload.data))
        let openedImport = try intact(incoming, id: id)
        precondition(transferred == base && openedImport == base)

        let prior = file(id, in: packed, type: "backup")
        let priorDigest = try digest(prior)
        let primary = file(id, in: packed, type: "career")
        let validBytes = try Data(contentsOf: primary)
        for location in [Damage.payload, .directory] {
            let damaged = try damage(validBytes, location: location)
            try damaged.write(to: primary, options: .atomic)
            let recovered = try disk.resume(id)
            precondition(recovered.notice?.contains("Resumed the previous save") == true && recovered.career == base)
            try disk.save(recovered.career)
            precondition(tryEqualsDigest(prior, priorDigest))
            let repaired = try intact(disk, id: id)
            precondition(repaired == base)
        }

        var newer = try PropertyListSerialization.propertyList(from: validBytes, format: nil) as! [String: Any]
        newer["version"] = RetiredProfileExperiment.version + 1
        let future = try PropertyListSerialization.data(fromPropertyList: newer, format: .binary, options: 0)
        try future.write(to: primary, options: .atomic)
        do {
            _ = try disk.resume(id)
            preconditionFailure("A newer save fell through to the backup")
        } catch {
            precondition(error.localizedDescription.contains("newer version"))
        }
        precondition(tryEqualsDigest(prior, priorDigest))
        try validBytes.write(to: primary, options: .atomic)
        try output(Verified(age: current.history.count, equalCareer: true, exportAndImport: true,
                            damagedProfileGroups: 1, damagedDirectories: 1, futureRejected: true))
    }

    static func rollover(control: URL, packed: URL, id: UUID) throws {
        let originalDisk = CareerDisk(directory: control)
        let packedDisk = CareerDisk(directory: packed)
        var original = try intact(originalDisk, id: id)
        var indexed = try intact(packedDisk, id: id)
        precondition(original == indexed && !indexed.retiredProfiles.files.isEmpty)
        let prior = indexed.retiredProfiles.files
        try finishSeason(&original)
        try finishSeason(&indexed)
        precondition(original == indexed)
        try originalDisk.save(original)
        try packedDisk.save(indexed)
        let newOriginal = try intact(originalDisk, id: id)
        let newIndexed = try intact(packedDisk, id: id)
        precondition(newOriginal == newIndexed && newIndexed == indexed)
        let after = newIndexed.retiredProfiles.files
        precondition(after.starts(with: prior) && after.count == prior.count + 1)
        let moved = after.last!.identities.count
        precondition(moved > 0)
        try output(Rollover(oldYears: original.history.count - 1, newYears: indexed.history.count,
                            reusedSegments: prior.count, newProfiles: moved))
    }

    private static func finishSeason(_ career: inout Career) throws {
        let club = career.userClub!
        while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 1...LeagueMarket.springMarketRounds { try autoreleasepool { try career.resolveMarketRound() } }
        try career.beginDraft()
        while career.market?.phase == .draft {
            let player = career.draft!.board.lazy.filter { $0.teamID == nil }.min {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }!.id
            try autoreleasepool { try career.chooseProspect(player) }
        }
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
    }

    private enum Damage { case payload, directory }

    private static func damage(_ checkpoint: Data, location: Damage) throws -> Data {
        var envelope = try PropertyListSerialization.propertyList(from: checkpoint, format: nil) as! [String: Any]
        var dynasty = envelope["dynasty"] as! [String: Any]
        let page = CareerArchivePage(dynasty["vault"] as! Data, expandedSize: dynasty["expandedVault"] as? Int)
        var vault = try PropertyListSerialization.propertyList(from: page.read(), format: nil) as! [String: Any]
        var segments = vault["retiredProfiles"] as! [[String: Any]]
        switch location {
        case .payload:
            var groups = segments[0]["groups"] as! [[String: Any]]
            var payload = groups[0]["payload"] as! [String: Any]
            var bytes = payload["bytes"] as! Data
            bytes[bytes.startIndex] ^= 1
            payload["bytes"] = bytes
            groups[0]["payload"] = payload
            segments[0]["groups"] = groups
        case .directory:
            var rows = segments[0]["identities"] as! [[String: Any]]
            rows[0]["name"] = "Damaged directory"
            segments[0]["identities"] = rows
        }
        vault["retiredProfiles"] = segments
        let changed = CareerArchivePage.storing(try PropertyListSerialization.data(fromPropertyList: vault, format: .binary, options: 0))
        dynasty["vault"] = changed.bytes
        dynasty["expandedVault"] = changed.expandedSize
        envelope["dynasty"] = dynasty
        return try PropertyListSerialization.data(fromPropertyList: envelope, format: .binary, options: 0)
    }

    private static func intact(_ disk: CareerDisk, id: UUID) throws -> Career {
        let opened = try disk.resume(id)
        precondition(opened.notice == nil)
        return opened.career
    }

    private static func file(_ id: UUID, in directory: URL, type: String) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension(type)
    }

    private static func digest(_ url: URL) throws -> SHA256.Digest {
        var state = SHA256()
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        while let data = try file.read(upToCount: 1_048_576), !data.isEmpty { state.update(data: data) }
        return state.finalize()
    }

    private static func digestExisting(_ url: URL) -> SHA256.Digest {
        guard let result = try? digest(url) else { preconditionFailure("Cannot read checkpoint") }
        return result
    }

    private static func tryEqualsDigest(_ url: URL, _ expected: SHA256.Digest) -> Bool {
        digestExisting(url) == expected
    }

    private static func vaultDigest(_ checkpoint: URL) throws -> (Int, SHA256.Digest) {
        try autoreleasepool {
            let saved = try ArchiveSnapshot.open(checkpoint)
            return (saved.version, SHA256.hash(data: saved.dynasty.vault))
        }
    }

    private static func length(_ url: URL) throws -> Int {
        try url.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    }

    private struct Migration: Encodable {
        let age: Int
        let seconds: Double
        let profiles, bytes: Int
        let exactBackup: Bool
    }

    private struct Verified: Encodable {
        let age: Int
        let equalCareer, exportAndImport: Bool
        let damagedProfileGroups, damagedDirectories: Int
        let futureRejected: Bool
    }

    private struct Rollover: Encodable {
        let oldYears, newYears, reusedSegments, newProfiles: Int
    }
}
