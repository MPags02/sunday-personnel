import CryptoKit
import Foundation

private struct RetiredSection: Decodable {
    struct Page: Decodable, Equatable {
        let payload: Data
        let checksum: UInt64
        let expandedSize: Int?
        let compactBatches: [CompactRetiredSeasonBatch]?
    }

    struct Dynasty: Decodable {
        let retiredHistory: Page
        let compactBaseVersion: Int?
    }

    let dynasty: Dynasty
    let version: Int

    var batches: [CompactRetiredSeasonBatch] { dynasty.retiredHistory.compactBatches ?? [] }

    static func read(_ path: URL) throws -> Self {
        try PropertyListDecoder().decode(Self.self, from: Data(contentsOf: path))
    }
}

private struct CareerRetiredSample: Encodable {
    let age, retired, seasonRows, convertedInitially, firstBatchSourceBytes, convertedOnRollover: Int
    let priorBytes, firstControlBytes, firstTrialBytes, rolloverControlBytes, rolloverTrialBytes: Int
    let firstControlSeconds, firstTrialSeconds, rolloverControlSeconds, rolloverTrialSeconds: Double
    let openControlSeconds, openTrialSeconds, readsControlSeconds, readsTrialSeconds: [Double]
    let firstWeekControlSeconds, firstWeekTrialSeconds: Double
    let warmControlSeconds, warmTrialSeconds: [Double]
    let validatedRecoveryCases: Int
}

enum WholeCareerRetiredSeasonProbe {
    static func run(baseline: URL, trial: URL, age: Int, id: UUID) throws {
        let baselineDisk = CareerDisk(directory: baseline)
        let trialDisk = CareerDisk(directory: trial)
        let baselineFile = file(id, in: baseline)
        let trialFile = file(id, in: trial)
        let sourceDigest = try digest(baselineFile)
        let initialBytes = try bytes(baselineFile)
        let original = try resume(baselineDisk, id)
        let oldSection = try RetiredSection.read(baselineFile)
        precondition(original.history.count == age && oldSection.version == 8 && oldSection.batches.isEmpty)
        require(sourceDigest == (try digest(trialFile)))
        baselineDisk.closeSession()

        let firstControl = try save(original, disk: baselineDisk, compact: false)
        let firstTrial = try save(original, disk: trialDisk, compact: true)
        require(sourceDigest == (try digest(file(id, in: baseline, suffix: "backup"))))
        require(sourceDigest == (try digest(file(id, in: trial, suffix: "backup"))))
        let firstSection = try RetiredSection.read(trialFile)
        precondition(firstSection.version == CompactRetiredSeasonTrial.version && firstSection.dynasty.compactBaseVersion == 8)
        precondition(firstSection.batches.count == 1)
        let first = firstSection.batches[0]
        let firstControlBytes = try bytes(baselineFile), firstTrialBytes = try bytes(trialFile)
        let readControl = try resume(baselineDisk, id)
        let readTrial = try resume(trialDisk, id)
        let rows = verifyAllHistories(control: readControl, trial: readTrial)
        precondition(readTrial == readControl && readControl == original)
        let legacyIDs = readControl.historyArchive.filed.keys.sorted()
        let selected = Array(first.ids.prefix(12)) + Array(legacyIDs.lazy.filter { !first.ids.contains($0) }.prefix(12))

        let referenceSeasons = selected.map { readControl.playerStatSeasons($0) }
        var openControl: [Double] = [], openTrial: [Double] = []
        var readControlTimes: [Double] = [], readTrialTimes: [Double] = []
        for pair in 0..<12 {
            let order = pair.isMultiple(of: 2) ? [false, true] : [true, false]
            for packed in order {
                let directory = packed ? trial : baseline
                let (open, read) = try autoreleasepool { () throws -> (Double, Double) in
                    let disk = CareerDisk(directory: directory)
                    let (career, open) = try timed { try resume(disk, id) }
                    let (history, read) = timed { selected.map { career.playerStatSeasons($0) } }
                    precondition(zip(history, referenceSeasons).allSatisfy { seasons, reference in
                        seasons.count == reference.count && zip(seasons, reference).allSatisfy { row, previous in
                            row.year == previous.year && row.clubs == previous.clubs && row.line == previous.line
                        }
                    })
                    return (open, read)
                }
                if packed {
                    openTrial.append(open)
                    readTrialTimes.append(read)
                } else {
                    openControl.append(open)
                    readControlTimes.append(read)
                }
            }
        }
        var liveControl = readControl, liveTrial = readTrial
        try autoreleasepool { try liveControl.advanceWeek() }
        try autoreleasepool { try liveTrial.advanceWeek() }
        precondition(liveControl == liveTrial && liveTrial.week == 2)
        let measuredControl = try save(liveControl, disk: baselineDisk, compact: false)
        let measuredTrial = try save(liveTrial, disk: trialDisk, compact: true)
        let warmControlPage = try RetiredSection.read(baselineFile).dynasty.retiredHistory
        let warmTrialPage = try RetiredSection.read(trialFile).dynasty.retiredHistory
        precondition(warmTrialPage == firstSection.dynasty.retiredHistory)
        var warmControl: [Double] = [], warmTrial: [Double] = []
        for block in 0..<8 {
            let order = block.isMultiple(of: 2) ? [false, true, true, false] : [true, false, false, true]
            for packed in order {
                if packed {
                    warmTrial.append(try save(liveTrial, disk: trialDisk, compact: true))
                    let section = try RetiredSection.read(trialFile)
                    precondition(section.dynasty.retiredHistory == warmTrialPage)
                } else {
                    warmControl.append(try save(liveControl, disk: baselineDisk, compact: false))
                    let section = try RetiredSection.read(baselineFile)
                    precondition(section.dynasty.retiredHistory == warmControlPage)
                }
            }
        }
        let priorTrial = try digest(trialFile)
        let beforeRollover = liveTrial
        try finishSeason(&liveControl)
        try finishSeason(&liveTrial)
        precondition(liveControl == liveTrial && liveTrial.history.count == age + 1)
        let rolledControl = try save(liveControl, disk: baselineDisk, compact: false)
        let rolledTrial = try save(liveTrial, disk: trialDisk, compact: true)
        require(priorTrial == (try digest(file(id, in: trial, suffix: "backup"))))
        let rolledSection = try RetiredSection.read(trialFile)
        // The same group survives the rollover or is the only group if there was nothing else to migrate.
        precondition(rolledSection.batches.starts(with: firstSection.batches) && rolledSection.batches.count <= 2)
        let newCount = rolledSection.batches.dropFirst().reduce(0) { $0 + $1.ids.count }
        precondition(newCount > 0 && newCount <= CompactRetiredSeasonTrial.playerLimit)
        let rolloverControlBytes = try bytes(baselineFile), rolloverTrialBytes = try bytes(trialFile)
        let rolledCareer = try resume(trialDisk, id)
        let other = try resume(baselineDisk, id)
        require(rolledCareer == liveTrial && rolledCareer == other)
        try checkRecovery(directory: trial, expected: rolledCareer, prior: beforeRollover, id: id)

        try output(CareerRetiredSample(age: age, retired: legacyIDs.count, seasonRows: rows, convertedInitially: first.ids.count,
                                       firstBatchSourceBytes: first.sourceBytes, convertedOnRollover: newCount,
                                       priorBytes: initialBytes, firstControlBytes: firstControlBytes, firstTrialBytes: firstTrialBytes,
                                       rolloverControlBytes: rolloverControlBytes, rolloverTrialBytes: rolloverTrialBytes,
                                       firstControlSeconds: firstControl, firstTrialSeconds: firstTrial,
                                       rolloverControlSeconds: rolledControl, rolloverTrialSeconds: rolledTrial,
                                       openControlSeconds: openControl, openTrialSeconds: openTrial,
                                       readsControlSeconds: readControlTimes, readsTrialSeconds: readTrialTimes,
                                       firstWeekControlSeconds: measuredControl, firstWeekTrialSeconds: measuredTrial,
                                       warmControlSeconds: warmControl, warmTrialSeconds: warmTrial, validatedRecoveryCases: 2))
    }

    private static func verifyAllHistories(control: Career, trial: Career) -> Int {
        let first = control.historyArchive.filed, second = trial.historyArchive.filed
        precondition(Set(first.keys) == Set(second.keys))
        return first.reduce(into: 0) { count, item in
            autoreleasepool {
                let (id, legacy) = item
                guard let filed = second[id], let decoded = legacy.read() else { preconditionFailure("Missing history \(id)") }
                precondition(legacy.firstYear == filed.firstYear && legacy.lastYear == filed.lastYear
                             && legacy.lastName == filed.lastName && legacy.lastNamedPosition == filed.lastNamedPosition
                             && decoded == filed.read(), "History differs for \(id)")
                count += decoded.count
            }
        }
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

    private static func checkRecovery(directory: URL, expected: Career, prior: Career, id: UUID) throws {
        let disk = CareerDisk(directory: directory)
        let primary = file(id, in: directory)
        let priorFile = file(id, in: directory, suffix: "backup")
        let primaryData = try Data(contentsOf: primary)
        let priorData = try Data(contentsOf: priorFile)
        // The backup is the exact live week-two career before the rollover.
        for damageBytes in [true, false] {
            var envelope = try object(primaryData)
            var dynasty = envelope["dynasty"] as! [String: Any]
            var retired = dynasty["retiredHistory"] as! [String: Any]
            var batches = retired["compactBatches"] as! [[String: Any]]
            if damageBytes {
                var damaged = batches[0]["bytes"] as! Data
                damaged[damaged.startIndex] ^= 1
                batches[0]["bytes"] = damaged
            } else {
                var ids = batches[0]["ids"] as! [Int]
                ids[0] = Int.min
                batches[0]["ids"] = ids
            }
            retired["compactBatches"] = batches
            dynasty["retiredHistory"] = retired
            envelope["dynasty"] = dynasty
            try plist(envelope).write(to: primary, options: .atomic)
            let recovered = try disk.resume(id)
            precondition(recovered.notice != nil && recovered.career.week == 2 && recovered.career == prior)
            try save(expected, disk: disk, compact: true)
            require(priorData == (try Data(contentsOf: priorFile)))
            require(expected == (try resume(disk, id)))
            try primaryData.write(to: primary, options: .atomic)
        }
        let exported = try disk.export(id)
        precondition(!exported.fromBackup && exported.data == primaryData)
        let installed = CareerDisk(directory: directory.appendingPathComponent("transfer", isDirectory: true))
        require(expected == (try installed.install(installed.previewImport(exported.data))))
        require(expected == (try resume(installed, id)))
        var unknown = try object(primaryData)
        unknown["version"] = CompactRetiredSeasonTrial.version + 1
        try plist(unknown).write(to: primary, options: .atomic)
        do {
            _ = try disk.resume(id)
            preconditionFailure("Opened a future version or fell back silently")
        } catch {
            precondition(error.localizedDescription.localizedCaseInsensitiveContains("newer"))
        }
        try primaryData.write(to: primary, options: .atomic)
    }

    private static func require(_ condition: Bool, line: UInt = #line) {
        precondition(condition, "Retired-record verification failed", line: line)
    }

    @discardableResult
    private static func save(_ career: Career, disk: CareerDisk, compact: Bool) throws -> Double {
        CompactRetiredSeasonTrial.writeCompact = compact
        defer { CompactRetiredSeasonTrial.writeCompact = false }
        return try timed { try autoreleasepool { try disk.save(career) } }.1
    }

    private static func resume(_ disk: CareerDisk, _ id: UUID) throws -> Career {
        let result = try disk.resume(id)
        precondition(result.notice == nil)
        return result.career
    }

    private static func file(_ id: UUID, in directory: URL, suffix: String = "career") -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension(suffix)
    }

    private static func digest(_ path: URL) throws -> SHA256.Digest { SHA256.hash(data: try Data(contentsOf: path)) }
    private static func bytes(_ path: URL) throws -> Int {
        // The same URL instance can cache its resource values across an atomic replacement.
        let fresh = try FileHandle(forReadingFrom: path)
        defer { try? fresh.close() }
        let length = try fresh.seekToEnd()
        guard length > 0, let signedLength = Int(exactly: length) else { throw CocoaError(.fileReadCorruptFile) }
        return signedLength
    }
    private static func object(_ data: Data) throws -> [String: Any] {
        try PropertyListSerialization.propertyList(from: data, format: nil) as! [String: Any]
    }
    private static func plist(_ data: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: data, format: .binary, options: 0)
    }
}
