import XCTest
@testable import PersonnelCore

final class CareerTests: XCTestCase {
    func testHiringThroughChampionship() throws {
        var career = Career(seed: 482)
        XCTAssertEqual(career.openings.count, 3)
        XCTAssertThrowsError(try career.advanceWeek())
        try career.acceptJob(career.openings[1])
        XCTAssertThrowsError(try career.acceptJob(1))
        let team = try XCTUnwrap(career.userClub)
        for _ in 1...22 { try career.advanceWeek() }
        XCTAssertTrue(career.seasonEnded)
        XCTAssertEqual(career.history.count, 1)
        XCTAssertEqual(career.schedule.filter(\.played).count, 285)
        XCTAssertEqual(career.schedule.filter { $0.week == 19 }.count, 6)
        XCTAssertEqual(career.schedule.filter { $0.week == 20 }.count, 4)
        XCTAssertNotNil(career.latestGame)
        XCTAssertTrue(career.latestGame?.homeID == team || career.latestGame?.awayID == team)
        XCTAssertEqual(career.history.first?.champion, career.schedule.last?.winner)
        for club in career.history[0].standings { XCTAssertEqual(club.wins + club.losses + club.ties, 17) }
    }

    func testSaveResumeAndRecovery() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let disk = CareerDisk(directory: dir)
        var career = Career(seed: 99)
        try career.acceptJob(career.openings[0])
        try disk.save(career)
        let previous = career
        let primary = dir.appendingPathComponent(career.id.uuidString).appendingPathExtension("career")
        let summary = primary.deletingPathExtension().appendingPathExtension("summary")
        let firstBytes = try Data(contentsOf: primary)
        try FileManager.default.removeItem(at: summary)
        let shelf = CareerDisk(directory: dir)
        let firstOverview = try shelf.shelfOverview(for: career.id)
        XCTAssertTrue(firstOverview.checkpoint.contains("Week 1"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: summary.path))
        XCTAssertEqual(try Data(contentsOf: primary), firstBytes)
        XCTAssertEqual(try CareerDisk(directory: dir).shelfOverview(for: career.id), firstOverview)
        XCTAssertNotNil(firstOverview.record)
        try career.advanceWeek()
        try disk.save(career)
        XCTAssertEqual(try disk.load(career.id), career)
        disk.closeSession()
        let nextOverview = try disk.shelfOverview(for: career.id)
        XCTAssertTrue(nextOverview.checkpoint.contains("Week 2"))
        XCTAssertEqual(nextOverview.club, firstOverview.club)
        XCTAssertNotEqual(nextOverview.spokenRecord, firstOverview.spokenRecord)
        XCTAssertTrue(try disk.label(for: career.id).contains("Week 2"))
        let alternate = Career(seed: 98)
        try disk.save(alternate)
        XCTAssertEqual(Set(try disk.ids()), [career.id, alternate.id])
        try Data([0]).write(to: primary)
        try FileManager.default.removeItem(at: summary)
        XCTAssertEqual(try shelf.shelfOverview(for: career.id), firstOverview)
        XCTAssertFalse(FileManager.default.fileExists(atPath: summary.path))
        XCTAssertEqual(try disk.load(career.id), previous)
        XCTAssertTrue(try disk.label(for: career.id).contains("Week 1"))
        try disk.save(previous)
        var a = try disk.load(career.id), b = previous
        try a.advanceWeek()
        try b.advanceWeek()
        XCTAssertEqual(a, b)
    }

    func testSameSizeCorruptionCannotReplaceTheLastGoodBackup() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let disk = CareerDisk(directory: dir)
        var game = Career(seed: 1844)
        try game.acceptJob(game.openings[0])
        try disk.save(game)
        let first = game
        try game.advanceWeek()
        try disk.save(game)
        XCTAssertEqual(try disk.load(game.id), game)
        let current = dir.appendingPathComponent(game.id.uuidString).appendingPathExtension("career")
        let backup = dir.appendingPathComponent(game.id.uuidString).appendingPathExtension("backup")
        let lastGood = try Data(contentsOf: backup)
        let date = try current.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        var damaged = try Data(contentsOf: current)
        damaged.replaceSubrange(0..<8, with: Array(repeating: UInt8(0), count: 8))
        try damaged.write(to: current, options: .atomic)
        if let date { try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: current.path) }
        try game.advanceWeek()
        try disk.save(game)
        XCTAssertEqual(try Data(contentsOf: backup), lastGood)
        try damaged.write(to: current, options: .atomic)
        XCTAssertEqual(try disk.load(game.id), first)
    }

    func testOlderJSONCareerOpensAndMigratesOnNextSave() throws {
        struct LegacyEnvelope: Encodable {
            let version: Int
            let career: Career
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let disk = CareerDisk(directory: dir)
        var original = Career(seed: UInt64.max)
        try original.acceptJob(original.openings[0])
        let market = try XCTUnwrap(original.market)
        let encodedMarket = try JSONEncoder().encode(market)
        var priorMarket = try XCTUnwrap(JSONSerialization.jsonObject(with: encodedMarket) as? [String: Any])
        priorMarket["cap"] = 265_200  // The former 4% rule after one season.
        original.market = try JSONDecoder().decode(LeagueMarket.self, from: JSONSerialization.data(withJSONObject: priorMarket))
        original.random = RandomSource(seed: UInt64.max)
        let file = dir.appendingPathComponent(original.id.uuidString).appendingPathExtension("career")
        let legacy = try JSONEncoder().encode(LegacyEnvelope(version: 1, career: original))
        try legacy.write(to: file)
        var restored = try disk.load(original.id)
        XCTAssertEqual(restored, original)
        try restored.advanceWeek()
        try disk.save(restored)
        XCTAssertTrue(try Data(contentsOf: file).starts(with: Data("bplist00".utf8)))
        XCTAssertEqual(try disk.load(original.id), restored)
        try Data([0]).write(to: file)
        XCTAssertEqual(try disk.load(original.id), original)
        for _ in restored.week...22 { try restored.advanceWeek() }
        try restored.openRetention()
        XCTAssertEqual(restored.market?.cap, 265_200)
        try disk.save(restored)
        XCTAssertEqual(try disk.load(original.id).market?.cap, 265_200)
    }

    func testResumeReportsRollbackAndProtectsANewerFormat() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        var game = Career(seed: 542)
        try game.acceptJob(game.openings[0])
        let previous = game
        try disk.save(game)
        try game.advanceWeek()
        try disk.save(game)
        let primary = directory.appendingPathComponent(game.id.uuidString).appendingPathExtension("career")
        let backup = primary.deletingPathExtension().appendingPathExtension("backup")
        let backupBytes = try Data(contentsOf: backup)
        XCTAssertNil(try disk.resume(game.id).notice)

        let future: [String: Any] = ["version": 99, "career": "a different representation"]
        let formats = [try PropertyListSerialization.data(fromPropertyList: future, format: .binary, options: 0),
                       try JSONSerialization.data(withJSONObject: future)]
        for bytes in formats {
            try bytes.write(to: primary)
            XCTAssertThrowsError(try disk.load(game.id)) { XCTAssertTrue($0.localizedDescription.contains("newer version")) }
            XCTAssertThrowsError(try disk.save(game)) { XCTAssertTrue($0.localizedDescription.contains("newer version")) }
            XCTAssertEqual(try Data(contentsOf: primary), bytes)
            XCTAssertEqual(try Data(contentsOf: backup), backupBytes)
        }
        try Data([0]).write(to: primary)
        let resumed = try disk.resume(game.id)
        XCTAssertEqual(resumed.career, previous)
        XCTAssertTrue(try XCTUnwrap(resumed.notice).contains(previous.calendarPeriod))
        try disk.save(resumed.career)
        XCTAssertEqual(try Data(contentsOf: backup), backupBytes)
        XCTAssertNil(try disk.resume(game.id).notice)
    }

    func testLargeCareerMigratesWithAllSplitsAndRecoversFromDamagedHistory() throws {
        struct Legacy: Encodable { let version = 1; let career: Career }
        struct Packed: Codable {
            struct Dynasty: Codable {
                var live: Data
                var pages: [Data]
                var players: Int
                var vault: Data?
                var expandedPages: [Int: Int]?
                var expandedVault: Int?
                var hasCompressedArchive: Bool { expandedPages != nil || expandedVault != nil }
            }
            var version: Int
            var dynasty: Dynasty
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let disk = CareerDisk(directory: dir)
        var original = Career(seed: 2004)
        try original.acceptJob(original.openings[0])
        var first = PlayerLine(), second = PlayerLine(), total = PlayerLine()
        first.snaps = 75; second.snaps = 40; total.snaps = 115
        let season = PlayerSeason(year: 2025, club: 6, line: total, splits: [6: first, 19: second])
        original.playerHistory = Dictionary(uniqueKeysWithValues: (20_000..<22_010).map { ($0, [season]) })
        let file = dir.appendingPathComponent(original.id.uuidString).appendingPathExtension("career")
        let backup = file.deletingPathExtension().appendingPathExtension("backup")
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let oldBytes = try encoder.encode(Legacy(career: original))
        try oldBytes.write(to: file)
        var next = try disk.load(original.id)
        try next.advanceWeek()
        try disk.save(next)
        let decoder = PropertyListDecoder()
        let migrated = try decoder.decode(Packed.self, from: Data(contentsOf: file))
        XCTAssertEqual(migrated.version, migrated.dynasty.hasCompressedArchive ? 5 : (migrated.dynasty.vault == nil ? 2 : 3))
        XCTAssertEqual(migrated.dynasty.players, 2_010)
        XCTAssertEqual(try Data(contentsOf: backup), oldBytes)
        let reopened = CareerDisk(directory: dir)
        var updated = try reopened.load(original.id)
        XCTAssertEqual(updated, next)
        try next.advanceWeek()
        try updated.advanceWeek()
        XCTAssertEqual(updated, next)
        try reopened.save(updated)
        let unchanged = try decoder.decode(Packed.self, from: Data(contentsOf: file))
        XCTAssertEqual(unchanged.dynasty.pages, migrated.dynasty.pages)
        let goodBackup = try Data(contentsOf: file)
        updated.playerHistory?[20_001]?.append(PlayerSeason(year: 2026, club: 19, line: second))
        try reopened.save(updated)
        XCTAssertEqual(try CareerDisk(directory: dir).load(original.id), updated)
        var damaged = try decoder.decode(Packed.self, from: Data(contentsOf: file))
        damaged.dynasty.pages.swapAt(0, 1)
        if var sizes = damaged.dynasty.expandedPages {
            let first = sizes[0], second = sizes[1]
            sizes[0] = second
            sizes[1] = first
            damaged.dynasty.expandedPages = sizes
        }
        try encoder.encode(damaged).write(to: file)
        XCTAssertEqual(try reopened.load(original.id), next)
        try reopened.save(updated)
        XCTAssertEqual(try Data(contentsOf: backup), goodBackup)
        XCTAssertEqual(try reopened.load(original.id), updated)
    }
    func testRetiredHistoriesStayFiledAcrossOpenAndRecoverAfterDamage() throws {
        struct Legacy: Encodable { let version = 1; let career: Career }
        struct File: Codable {
            struct Dynasty: Codable {
                struct RetiredHistory: Codable, Equatable {
                    var payload: Data
                    let checksum: UInt64
                    var expandedSize: Int?
                }
                var live: Data
                var pages: [Data]
                var players: Int
                var vault: Data?
                var retiredHistory: RetiredHistory?
                var expandedPages: [Int: Int]?
                var expandedVault: Int?
                var hasCompressedArchive: Bool {
                    expandedPages != nil || expandedVault != nil || retiredHistory?.expandedSize != nil
                }
            }
            var version: Int
            var dynasty: Dynasty
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let disk = CareerDisk(directory: folder)
        var game = Career(seed: 64511)
        try game.acceptJob(game.openings[1])
        let club = try XCTUnwrap(game.userClub)
        var retired = try XCTUnwrap(game.clubs[club].depth(at: .qb).last)
        game.clubs[club].players.removeAll { $0.id == retired.id }
        game.market?.contracts[retired.id] = nil
        retired.age = 38
        let player = try XCTUnwrap(game.clubs[club].depth(at: .qb).first)
        let year = game.year - 1
        var excellent = PlayerLine(), ordinary = PlayerLine(), late = PlayerLine()
        excellent.snaps = 512; excellent.passYards = 4_500
        ordinary.snaps = 300; ordinary.passYards = 2_500
        late.snaps = 22; late.passYards = 300
        let oldSeasons = [
            PlayerSeason(year: year - 1, club: club, line: excellent, name: retired.name, position: .qb),
            PlayerSeason(year: year, club: club, line: late, name: retired.name, position: .qb,
                         splits: [club: late])
        ]
        game.retirees = [.init(athlete: retired, clubID: club, year: year)]
        game.playerHistory = [retired.id: oldSeasons, player.id: [
            PlayerSeason(year: year, club: club, line: ordinary, name: player.name, position: .qb)
        ]]
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let decoder = PropertyListDecoder()
        let primary = folder.appendingPathComponent(game.id.uuidString).appendingPathExtension("career")
        try encoder.encode(Legacy(career: game)).write(to: primary)
        XCTAssertEqual(try disk.load(game.id).priorSeasons(retired.id), oldSeasons)

        try disk.save(game)
        let first = try decoder.decode(File.self, from: Data(contentsOf: primary))
        XCTAssertEqual(first.version, first.dynasty.hasCompressedArchive ? 5 : 4)
        XCTAssertEqual(first.dynasty.players, 2)
        let restored = try disk.load(game.id)
        XCTAssertNil(restored.historyArchive.active?[retired.id])
        XCTAssertNotNil(restored.historyArchive.active?[player.id])
        XCTAssertEqual(restored.historyArchive.filed.count, 1)
        XCTAssertEqual(restored.playerHistory, game.playerHistory)
        XCTAssertEqual(restored.priorSeasons(retired.id), oldSeasons)
        XCTAssertEqual(restored.filmNameLookup()(retired.id), retired.name)
        XCTAssertEqual(restored.recordBook(.passYards, span: .career), game.recordBook(.passYards, span: .career))
        XCTAssertEqual(restored.leagueLeaders(in: year, for: .passing).map(\.total),
                       game.leagueLeaders(in: year, for: .passing).map(\.total))

        // A caller can continue saving its original in-memory career after migration.
        var legacyInput = game
        try legacyInput.advanceWeek()
        try disk.save(legacyInput)
        let warm = try decoder.decode(File.self, from: Data(contentsOf: primary))
        XCTAssertEqual(warm.dynasty.retiredHistory, first.dynasty.retiredHistory)

        var revised = legacyInput
        var revisedSeasons = oldSeasons
        revisedSeasons[0].name = "Corrected film name"
        revised.playerHistory?[retired.id] = revisedSeasons
        try disk.save(revised)
        XCTAssertEqual(try disk.load(game.id).priorSeasons(retired.id), revisedSeasons)

        var damaged = try decoder.decode(File.self, from: Data(contentsOf: primary))
        XCTAssertNotEqual(damaged.dynasty.retiredHistory, warm.dynasty.retiredHistory)
        let originalByte = try XCTUnwrap(damaged.dynasty.retiredHistory?.payload.first)
        damaged.dynasty.retiredHistory?.payload[0] = originalByte ^ 1
        try encoder.encode(damaged).write(to: primary)
        let recovered = try disk.resume(game.id)
        XCTAssertNotNil(recovered.notice)
        XCTAssertEqual(recovered.career.priorSeasons(retired.id), oldSeasons)
        XCTAssertEqual(recovered.career.week, legacyInput.week)
    }

    func testRetiredMedicalReportsRestoreInOrderAndRecoverFromDamage() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        var game = Career(seed: 64511)
        try game.acceptJob(game.openings[1])
        let club = try XCTUnwrap(game.userClub)
        let retired = try XCTUnwrap(game.clubs[club].depth(at: .qb).last)
        game.clubs[club].players.removeAll { $0.id == retired.id }
        game.market?.contracts[retired.id] = nil
        let active = try XCTUnwrap(game.clubs[club].depth(at: .qb).first)
        let year = game.year
        game.retirees = [.init(athlete: retired, clubID: club, year: year - 1)]
        game.playerHistory = [:]
        let closed = InjuryRecord(year: year - 2, week: 5, club: club, expectedWeeks: 3, preseason: false,
                                  followUp: .init(position: .qb, otherStarters: nil, adjustment: 0, clearance: "Week 8"))
        let pending = InjuryRecord(year: year - 1, week: 15, club: club, expectedWeeks: 8, preseason: false,
                                   followUp: .init(position: .qb, otherStarters: nil, adjustment: 0))
        let records = [retired.id: [closed, pending], active.id: [closed]]
        game.injuriesByPlayer = records
        game.market?.transactionSeasons = [year - 1: [.init(phase: .season, week: 1, summary: "Signed a reserve.",
                                                            clubIDs: [club], playerIDs: [active.id])]]
        let originalMedicalFile = game.medicalHistory(for: retired.id)

        func document(_ data: Data) throws -> [String: Any] {
            try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        }
        func binary(_ fields: [String: Any]) throws -> Data {
            try PropertyListSerialization.data(fromPropertyList: fields, format: .binary, options: 0)
        }

        let file = folder.appendingPathComponent(game.id.uuidString).appendingPathExtension("career")
        let backup = file.deletingPathExtension().appendingPathExtension("backup")
        try disk.save(game)
        var envelope = try document(Data(contentsOf: file))
        XCTAssertEqual(envelope["version"] as? Int, 8)
        var dynasty = try XCTUnwrap(envelope["dynasty"] as? [String: Any])
        let page = try XCTUnwrap(dynasty["vault"] as? Data)
        let vaultBytes = try CareerArchivePage(page, expandedSize: dynasty["expandedVault"] as? Int).read()
        var archive = try document(vaultBytes)
        let files = try XCTUnwrap(archive["filedMedical"] as? [String: [String: Any]])
        XCTAssertEqual(Set(files.keys), [String(retired.id)])
        var reopened = try disk.load(game.id)
        XCTAssertTrue(reopened.hasMedicalHistory(for: retired.id))
        XCTAssertTrue(reopened.hasMedicalHistory(for: active.id))
        XCTAssertFalse(reopened.hasMedicalHistory(for: Int.max))
        XCTAssertEqual(reopened.medicalArchive.live?[retired.id], [pending])
        XCTAssertEqual(reopened.medicalArchive.live?[active.id], [closed])
        XCTAssertEqual(try reopened.medicalArchive.filed[retired.id]?.read(), [closed])
        XCTAssertEqual(reopened.medicalHistory(for: retired.id), originalMedicalFile)
        XCTAssertEqual(reopened.injuriesByPlayer, records)
        let publicJSON = try JSONEncoder().encode(reopened)
        XCTAssertEqual(try JSONDecoder().decode(Career.self, from: publicJSON).injuriesByPlayer, records)

        // Open the old transaction format, where the closed reports were still decoded in the vault.
        var oldVault = try PropertyListDecoder().decode(CareerDisk.SeasonVault.self, from: vaultBytes)
        oldVault.filedMedical = nil
        oldVault.injuries[retired.id] = [closed]
        var oldDynasty = dynasty
        oldDynasty["vault"] = try PropertyListEncoder().encode(oldVault)
        oldDynasty["expandedVault"] = nil
        var oldEnvelope = envelope
        oldEnvelope["version"] = 7
        oldEnvelope["dynasty"] = oldDynasty
        let previous = try binary(oldEnvelope)
        try previous.write(to: file)
        let migration = CareerDisk(directory: folder)
        reopened = try migration.load(game.id)
        XCTAssertTrue(reopened.medicalArchive.filed.isEmpty)
        XCTAssertEqual(reopened.injuriesByPlayer, records)
        try migration.save(reopened)
        XCTAssertEqual(try Data(contentsOf: backup), previous)

        let migrated = try Data(contentsOf: file)
        envelope = try document(migrated)
        XCTAssertEqual(envelope["version"] as? Int, 8)
        dynasty = try XCTUnwrap(envelope["dynasty"] as? [String: Any])
        let migratedVault = try XCTUnwrap(dynasty["vault"] as? Data)
        reopened = try migration.load(game.id)
        reopened.week += 1
        try migration.save(reopened)
        let warmEnvelope = try document(Data(contentsOf: file))
        let warmDynasty = try XCTUnwrap(warmEnvelope["dynasty"] as? [String: Any])
        XCTAssertEqual(warmDynasty["vault"] as? Data, migratedVault)
        XCTAssertEqual(try Data(contentsOf: backup), migrated)

        // A damaged retired player's page invalidates the entire primary before the player is viewed.
        let migratedRaw = try CareerArchivePage(migratedVault, expandedSize: dynasty["expandedVault"] as? Int).read()
        archive = try document(migratedRaw)
        var damaged = try XCTUnwrap(archive["filedMedical"] as? [String: [String: Any]])
        damaged[String(retired.id)]?["count"] = 2
        archive["filedMedical"] = damaged
        dynasty["vault"] = try binary(archive)
        dynasty["expandedVault"] = nil
        envelope["dynasty"] = dynasty
        try binary(envelope).write(to: file)
        let recovery = try migration.resume(game.id)
        XCTAssertNotNil(recovery.notice)
        XCTAssertEqual(recovery.career.medicalHistory(for: retired.id), originalMedicalFile)
    }

    func testCompletedTransactionYearsRestoreIndependentlyAndRecoverFromDamage() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var game = Career(seed: 64511)
        try game.acceptJob(game.openings[1])
        game.playerHistory = [:]
        let year = game.year
        let earlier = LeagueTransaction(phase: .season, week: 20, summary: "The previous club signed a reserve.",
                                        clubIDs: [1], playerIDs: [23])
        let later = LeagueTransaction(phase: .retention, week: 0, summary: "The club renewed the contract.",
                                      clubIDs: [1], playerIDs: [23])
        let current = LeagueTransaction(phase: .season, week: 1, summary: "The current club placed a waiver claim.",
                                        clubIDs: [2], playerIDs: [25])
        let oldYears = [year - 2: [earlier, later], year - 1: [later], year: [current]]
        game.market?.transactionSeasons = oldYears

        let disk = CareerDisk(directory: directory)
        try disk.save(game)
        let primary = directory.appendingPathComponent(game.id.uuidString).appendingPathExtension("career")
        let backup = primary.deletingPathExtension().appendingPathExtension("backup")
        let filedSave = try Data(contentsOf: primary)
        func document(_ bytes: Data) throws -> [String: Any] {
            try XCTUnwrap(PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any])
        }
        func binary(_ fields: [String: Any]) throws -> Data {
            try PropertyListSerialization.data(fromPropertyList: fields, format: .binary, options: 0)
        }
        var envelope = try document(filedSave)
        XCTAssertEqual(envelope["version"] as? Int, 7)
        var dynasty = try XCTUnwrap(envelope["dynasty"] as? [String: Any])
        let storedVault = try XCTUnwrap(dynasty["vault"] as? Data)
        let vault = try CareerArchivePage(storedVault, expandedSize: dynasty["expandedVault"] as? Int).read()
        var archive = try document(vault)
        var files = try XCTUnwrap(archive["filedTransactions"] as? [String: [String: Any]])
        XCTAssertEqual(Set(files.keys), [String(year - 2), String(year - 1)])

        var reopened = try disk.load(game.id)
        XCTAssertEqual(reopened.market?.transactionSeasons, oldYears)
        XCTAssertEqual(reopened.market?.transactions(in: year - 2), [earlier, later])
        XCTAssertEqual(reopened.market?.transactionCount(in: year - 2), 2)
        XCTAssertEqual(reopened.market?.transactions(in: year), [current])
        let attributedMoves = [
            "\(year - 1) · Retention · The club renewed the contract.",
            "\(year - 2) · Retention · The club renewed the contract.",
            "\(year - 2) · Week 20 · The previous club signed a reserve."
        ]
        XCTAssertEqual(game.playerMoves(23), attributedMoves)
        XCTAssertEqual(reopened.playerMoves(23), attributedMoves)
        XCTAssertEqual(reopened.playerMoves(23, limit: 1), Array(attributedMoves.prefix(1)))
        XCTAssertEqual(reopened.playerMoves(25).count, 1)
        XCTAssertTrue(reopened.playerMoves(24).isEmpty)
        var cancellationChecks = 0
        XCTAssertThrowsError(try reopened.playerMoves(23, checkingCancellation: {
            cancellationChecks += 1
            if cancellationChecks == 3 { throw CancellationError() }
        })) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(cancellationChecks, 3)
        XCTAssertEqual(reopened.playerMoves(23), attributedMoves)
        var ledger = try XCTUnwrap(reopened.market)
        let retiredYear = ledger.removeTransactionYears([year - 2])
        XCTAssertTrue(retiredYear.inline.isEmpty)
        XCTAssertEqual(retiredYear.filed[year - 2]?.read(), [earlier, later])
        XCTAssertEqual(ledger.transactionYears, [year - 1, year])

        // A consumer of the original standalone JSON still gets the historical dictionary.
        let publicLedger = try JSONEncoder().encode(XCTUnwrap(reopened.market))
        let decodedLedger = try JSONDecoder().decode(LeagueMarket.self, from: publicLedger)
        XCTAssertEqual(decodedLedger.transactionSeasons, oldYears)

        // Recreate the previous vault shape, then check the first successful save upgrades it.
        var legacyVault = try PropertyListDecoder().decode(CareerDisk.SeasonVault.self, from: vault)
        legacyVault.filedTransactions = nil
        legacyVault.transactions = oldYears.filter { $0.key < year }
        var previousDynasty = dynasty
        previousDynasty["vault"] = try PropertyListEncoder().encode(legacyVault)
        previousDynasty["expandedVault"] = nil
        let otherCompression = ((dynasty["expandedPages"] as? [String: Int])?.isEmpty == false)
            || (dynasty["retiredHistory"] as? [String: Any])?["expandedSize"] != nil
        var previous = envelope
        previous["version"] = otherCompression ? 5 : (dynasty["retiredHistory"] == nil ? 3 : 4)
        previous["dynasty"] = previousDynasty
        let previousFile = try binary(previous)
        try previousFile.write(to: primary)
        let migration = CareerDisk(directory: directory)
        XCTAssertEqual(try migration.load(game.id).market?.transactionSeasons, oldYears)
        try migration.save(try migration.load(game.id))
        let migrated = try Data(contentsOf: primary)
        XCTAssertEqual(try document(migrated)["version"] as? Int, 7)
        XCTAssertEqual(try Data(contentsOf: backup), previousFile)

        reopened = try migration.load(game.id)
        reopened.market?.newsYear = year
        reopened.market?.appendNews("The current club withdrew the waiver claim.")
        try migration.save(reopened)
        XCTAssertEqual(try migration.load(game.id).market?.transactionCount(in: year), 2)
        XCTAssertEqual(try Data(contentsOf: backup), migrated)
        let fresh = try document(Data(contentsOf: primary))
        let freshDynasty = try XCTUnwrap(fresh["dynasty"] as? [String: Any])
        let migratedDynasty = try XCTUnwrap(document(migrated)["dynasty"] as? [String: Any])
        XCTAssertEqual(freshDynasty["vault"] as? Data, migratedDynasty["vault"] as? Data)

        // Damage to one completed year invalidates the primary before an old page is requested.
        let oldKey = String(year - 2)
        files[oldKey]?["count"] = 3
        archive["filedTransactions"] = files
        dynasty["vault"] = try binary(archive)
        dynasty["expandedVault"] = nil
        envelope["dynasty"] = dynasty
        try binary(envelope).write(to: primary)
        let recovered = try migration.resume(game.id)
        XCTAssertNotNil(recovered.notice)
        XCTAssertEqual(recovered.career.market?.transactionSeasons, oldYears)
    }

    func testCompletedSeasonsSaveOnceAndReloadExactly() throws {
        struct Packed: Codable {
            struct Dynasty: Codable {
                struct RetiredHistory: Codable { let payload: Data; let checksum: UInt64; var expandedSize: Int? }
                var live: Data
                var pages: [Data]
                var players: Int
                var vault: Data?
                var retiredHistory: RetiredHistory?
                var expandedPages: [Int: Int]?
                var expandedVault: Int?
                var vaultBlocks: SeasonVaultBlocks?
            }
            var version: Int
            var dynasty: Dynasty
            var savedAt: Date?
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        var game = try Career.firstAppointment(seed: 2205)
        try game.acceptJob(game.openings[0])
        let liveYear = game.year
        var transactionSeasons = game.market?.transactionSeasons ?? [:]
        transactionSeasons[liveYear - 1, default: []].append(
            LeagueTransaction(phase: .season, week: 22, summary: "A title-game transaction."))
        game.market?.transactionSeasons = transactionSeasons
        // The season before the first appointment is complete, so its film and league logs leave the live save.
        XCTAssertTrue(game.filmArchive?.contains { $0.year < game.year } == true)
        let disk = CareerDisk(directory: dir, fileCompletedFilm: false)
        try disk.save(game)
        let file = dir.appendingPathComponent(game.id.uuidString).appendingPathExtension("career")
        let decoder = PropertyListDecoder()
        let first = try decoder.decode(Packed.self, from: Data(contentsOf: file))
        XCTAssertEqual(first.version, 9)
        let vault = try XCTUnwrap(first.dynasty.vault)
        let reopenedCareer = try CareerDisk(directory: dir).load(game.id)
        XCTAssertEqual(reopenedCareer, game)
        let priorFilm = try XCTUnwrap(game.clubFilmArchive.first { $0.year < game.year && !$0.plays.isEmpty })
        let filedFilm = try XCTUnwrap(reopenedCareer.clubFilmArchive.first { $0.id == priorFilm.id })
        XCTAssertFalse(filedFilm.hasFiledPlays)
        XCTAssertEqual(filedFilm.keyPlays, priorFilm.keyPlays)
        let exportedFilm = try JSONEncoder().encode(filedFilm)
        let plainFilm = try JSONDecoder().decode(FilmEntry.self, from: exportedFilm)
        XCTAssertFalse(plainFilm.hasFiledPlays)
        XCTAssertEqual(plainFilm, priorFilm)
        let playback = filedFilm.loadPlayback()
        XCTAssertEqual(playback.clips, priorFilm.plays)
        XCTAssertEqual(playback.keyPlays, priorFilm.keyPlays)
        XCTAssertEqual(playback.summary, priorFilm.recordedScoringSummary)

        // Also accept saves from the earlier on-demand-film review, then keep the inline film layout.
        let archiveData = try CareerArchivePage(vault, expandedSize: first.dynasty.expandedVault).read()
        let indexedVault = try decoder.decode(CareerDisk.SeasonVault.self, from: archiveData)
        XCTAssertTrue(indexedVault.hasIndexedGameLogs)
        var earlierVault = indexedVault
        earlierVault.leagueGames = try indexedVault.leagueGames.mapValues { page in
            try XCTUnwrap(ArchivedLeagueGames(try XCTUnwrap(page.read())))
        }
        XCTAssertFalse(earlierVault.hasIndexedGameLogs)

        // A routine save retains the V8 history bytes until a vault rebuild is needed.
        let legacyEightPage = CareerArchivePage.storing(try PropertyListEncoder().encode(earlierVault))
        var legacyEight = first
        legacyEight.version = 8
        legacyEight.dynasty.vault = legacyEightPage.bytes
        legacyEight.dynasty.expandedVault = legacyEightPage.expandedSize
        let v8Directory = dir.appendingPathComponent("version-eight")
        try FileManager.default.createDirectory(at: v8Directory, withIntermediateDirectories: true)
        let v8File = v8Directory.appendingPathComponent(file.lastPathComponent)
        let v8Backup = v8File.deletingPathExtension().appendingPathExtension("backup")
        let v8Bytes = try PropertyListEncoder().encode(legacyEight)
        try v8Bytes.write(to: v8File)
        let v8Disk = CareerDisk(directory: v8Directory, fileCompletedFilm: false)
        let v8Career = try v8Disk.load(game.id)
        XCTAssertEqual(v8Career, game)
        try v8Disk.save(v8Career)
        XCTAssertEqual(try Data(contentsOf: v8Backup), v8Bytes)
        let unchangedV8 = try Data(contentsOf: v8File)
        let roundTripV8 = try decoder.decode(Packed.self, from: unchangedV8)
        XCTAssertEqual(roundTripV8.version, 8)
        XCTAssertEqual(roundTripV8.dynasty.vault, legacyEight.dynasty.vault)

        var edited = v8Career
        let filmIndex = try XCTUnwrap(edited.filmArchive?.firstIndex { $0.year < edited.year })
        edited.filmArchive?[filmIndex].reviewNote = "Updated an old game."
        try v8Disk.save(edited)
        XCTAssertEqual(try Data(contentsOf: v8Backup), unchangedV8)
        var v9 = try decoder.decode(Packed.self, from: Data(contentsOf: v8File))
        XCTAssertEqual(v9.version, 9)
        let v9Disk = CareerDisk(directory: v8Directory)
        XCTAssertEqual(try v9Disk.load(game.id), edited)

        let storedVault = try XCTUnwrap(v9.dynasty.vault)
        let storedBytes = try CareerArchivePage(storedVault, expandedSize: v9.dynasty.expandedVault).read()
        var mixedVault = try decoder.decode(CareerDisk.SeasonVault.self, from: storedBytes)
        let olderYear = mixedVault.cutoff - 2
        let olderFixture = Fixture(id: 1, week: 1, home: 0, away: 1)
        var olderGame = GameRecord(homeID: 0, awayID: 1)
        var oldLine = PlayerLine()
        oldLine.snaps = 1
        oldLine.passYards = 19
        olderGame.players[10] = oldLine
        let olderLine = try XCTUnwrap(LeagueGameStats(olderGame, year: olderYear, fixture: olderFixture, homeRoster: [10]))
        mixedVault.leagueGames[olderYear] = try XCTUnwrap(ArchivedLeagueGames([olderLine]))
        XCTAssertEqual(mixedVault.leagueGames.values.filter(\.hasIndexedCounts).count, 1)
        XCTAssertEqual(mixedVault.leagueGames.values.filter { !$0.hasIndexedCounts }.count, 1)
        let mixedPage = CareerArchivePage.storing(try PropertyListEncoder().encode(mixedVault))
        var mixed = v9
        mixed.dynasty.vault = mixedPage.bytes
        mixed.dynasty.expandedVault = mixedPage.expandedSize

        // Import a save containing both kinds of game log. Its first autosave must keep the exact vault.
        let incoming = try PropertyListEncoder().encode(mixed)
        let importDirectory = dir.appendingPathComponent("mixed-version-nine")
        let importDisk = CareerDisk(directory: importDirectory, fileCompletedFilm: false)
        var imported = try importDisk.install(importDisk.previewImport(incoming))
        let userClub = try XCTUnwrap(imported.userClub)
        imported.clubs[userClub].plan.aggression = 0.25
        try importDisk.save(imported)
        let primary = importDirectory.appendingPathComponent(file.lastPathComponent)
        let importBackup = primary.deletingPathExtension().appendingPathExtension("backup")
        let savedBytes = try Data(contentsOf: primary)
        let savedMixed = try decoder.decode(Packed.self, from: savedBytes)
        XCTAssertEqual(savedMixed.version, 9)
        XCTAssertEqual(savedMixed.dynasty.vault, mixedPage.bytes)
        XCTAssertEqual(try Data(contentsOf: importBackup), incoming)
        XCTAssertEqual(try CareerDisk(directory: importDirectory).load(game.id), imported)
        importDisk.closeSession()
        let exported = try importDisk.export(game.id)
        XCTAssertEqual(exported.data, savedBytes)
        XCTAssertFalse(exported.fromBackup)

        let v10Directory = dir.appendingPathComponent("blocked-vault")
        try FileManager.default.createDirectory(at: v10Directory, withIntermediateDirectories: true)
        let v10File = v10Directory.appendingPathComponent(file.lastPathComponent)
        let v10Backup = v10File.deletingPathExtension().appendingPathExtension("backup")
        var v10 = v9
        v10.version = 10
        v10.dynasty.vault = nil
        v10.dynasty.expandedVault = nil
        let blocks = SeasonVaultBlocks.split(archiveData, blockBytes: min(archiveData.count / 2, SeasonVaultBlocks.blockSize))
        v10.dynasty.vaultBlocks = blocks
        let v10Bytes = try PropertyListEncoder().encode(v10)
        try v10Bytes.write(to: v10File)

        let v10Disk = CareerDisk(directory: v10Directory, fileCompletedFilm: false)
        let reopenedV10 = try v10Disk.load(game.id)
        XCTAssertEqual(reopenedV10, game)
        try v10Disk.save(reopenedV10)
        let warm = try decoder.decode(Packed.self, from: Data(contentsOf: v10File))
        XCTAssertEqual(warm.version, 10)
        XCTAssertEqual(warm.dynasty.vaultBlocks, blocks)
        XCTAssertEqual(try Data(contentsOf: v10Backup), v10Bytes)

        // Block storage is independent of which season log representation the vault holds.
        let blockedLegacyData = try PropertyListEncoder().encode(earlierVault)
        let blockedLegacy = SeasonVaultBlocks.split(blockedLegacyData,
                                                     blockBytes: min(blockedLegacyData.count / 2, SeasonVaultBlocks.blockSize))
        let legacyBlockDirectory = dir.appendingPathComponent("blocked-legacy-vault")
        try FileManager.default.createDirectory(at: legacyBlockDirectory, withIntermediateDirectories: true)
        let legacyBlockFile = legacyBlockDirectory.appendingPathComponent(file.lastPathComponent)
        var legacyBlockEnvelope = v10
        legacyBlockEnvelope.dynasty.vaultBlocks = blockedLegacy
        let legacyBlockBytes = try PropertyListEncoder().encode(legacyBlockEnvelope)
        try legacyBlockBytes.write(to: legacyBlockFile)
        let legacyBlockDisk = CareerDisk(directory: legacyBlockDirectory, fileCompletedFilm: false)
        let legacyInBlocks = try legacyBlockDisk.load(game.id)
        XCTAssertEqual(legacyInBlocks, game)
        try legacyBlockDisk.save(legacyInBlocks)
        let warmLegacyBlocks = try decoder.decode(Packed.self, from: Data(contentsOf: legacyBlockFile))
        XCTAssertEqual(warmLegacyBlocks.version, 10)
        XCTAssertEqual(warmLegacyBlocks.dynasty.vaultBlocks, blockedLegacy)
        XCTAssertEqual(try Data(contentsOf: legacyBlockFile.deletingPathExtension().appendingPathExtension("backup")),
                       legacyBlockBytes)

        // Even a complete set of individually valid blocks must open in its original order.
        v10.dynasty.vaultBlocks = SeasonVaultBlocks(blocks: Array(blocks.blocks.reversed()))
        try PropertyListEncoder().encode(v10).write(to: v10File)
        let recoveredBlocks = try CareerDisk(directory: v10Directory).resume(game.id)
        XCTAssertNotNil(recoveredBlocks.notice)
        XCTAssertEqual(recoveredBlocks.career, game)

        // A blocked vault can also mix indexed and legacy game pages through the import workflow.
        let mixedBlockDirectory = dir.appendingPathComponent("blocked-mixed-vault")
        let mixedBlockDisk = CareerDisk(directory: mixedBlockDirectory, fileCompletedFilm: false)
        let mixedRaw = try PropertyListEncoder().encode(mixedVault)
        let mixedBlocks = SeasonVaultBlocks.split(mixedRaw, blockBytes: min(mixedRaw.count / 2, SeasonVaultBlocks.blockSize))
        var blockedMixed = mixed
        blockedMixed.version = 10
        blockedMixed.dynasty.vault = nil
        blockedMixed.dynasty.expandedVault = nil
        blockedMixed.dynasty.vaultBlocks = mixedBlocks
        let mixedBlockBytes = try PropertyListEncoder().encode(blockedMixed)
        let initialMixedBlocks = try mixedBlockDisk.install(mixedBlockDisk.previewImport(mixedBlockBytes))
        XCTAssertTrue(try mixedBlockDisk.previewImport(mixedBlockBytes).matchesLocal)
        var editedMixedBlocks = initialMixedBlocks
        editedMixedBlocks.clubs[userClub].plan.aggression = 0.25
        XCTAssertEqual(editedMixedBlocks, imported)
        try mixedBlockDisk.save(editedMixedBlocks)
        let mixedBlockFile = mixedBlockDirectory.appendingPathComponent(file.lastPathComponent)
        let mixedBlockBackup = mixedBlockFile.deletingPathExtension().appendingPathExtension("backup")
        let warmMixedBlocks = try decoder.decode(Packed.self, from: Data(contentsOf: mixedBlockFile))
        XCTAssertEqual(warmMixedBlocks.version, 10)
        XCTAssertEqual(warmMixedBlocks.dynasty.vaultBlocks, mixedBlocks)
        XCTAssertEqual(try Data(contentsOf: mixedBlockBackup), mixedBlockBytes)
        XCTAssertEqual(try CareerDisk(directory: mixedBlockDirectory).load(game.id), editedMixedBlocks)

        // An identical backup can be restored after the current local copy becomes unreadable.
        try Data("Unreadable career".utf8).write(to: mixedBlockFile)
        mixedBlockDisk.closeSession()
        let restoreFromBackup = try mixedBlockDisk.previewImport(mixedBlockBytes)
        XCTAssertTrue(restoreFromBackup.replacesLocal)
        XCTAssertThrowsError(try mixedBlockDisk.install(restoreFromBackup))
        XCTAssertEqual(try mixedBlockDisk.install(restoreFromBackup, replacing: true), initialMixedBlocks)
        XCTAssertEqual(try mixedBlockDisk.export(game.id).data, mixedBlockBytes)
        XCTAssertEqual(try Data(contentsOf: mixedBlockBackup), mixedBlockBytes)

        // The indexed page is sealed and a damaged payload falls back before opening its game log.
        var damagedIndexedVault = try XCTUnwrap(PropertyListSerialization.propertyList(from: storedBytes, format: nil) as? [String: Any])
        var logs = try XCTUnwrap(damagedIndexedVault["leagueGames"] as? [String: [String: Any]])
        let damagedYear = try XCTUnwrap(logs.keys.first { logs[$0]?["indexedChecksum"] != nil })
        var indexedBytes = try XCTUnwrap(logs[damagedYear]?["data"] as? Data)
        indexedBytes[indexedBytes.startIndex] ^= 1
        logs[damagedYear]?["data"] = indexedBytes
        damagedIndexedVault["leagueGames"] = logs
        v9.dynasty.vault = try PropertyListSerialization.data(fromPropertyList: damagedIndexedVault, format: .binary, options: 0)
        v9.dynasty.expandedVault = nil
        try PropertyListEncoder().encode(v9).write(to: v8File)
        let recoveredV8 = try CareerDisk(directory: v8Directory).resume(game.id)
        XCTAssertNotNil(recoveredV8.notice)
        XCTAssertEqual(recoveredV8.career, game)

        earlierVault.transactions = transactionSeasons.filter { $0.key < liveYear }
        earlierVault.filedTransactions = nil
        for (player, page) in try XCTUnwrap(earlierVault.filedMedical) {
            earlierVault.injuries[player] = try page.read()
        }
        earlierVault.filedMedical = nil
        earlierVault.filedFilm = try earlierVault.film.map(FilmEntry.Filed.init)
        earlierVault.film = []
        let earlierPage = CareerArchivePage.storing(try PropertyListEncoder().encode(earlierVault))
        var previous = first
        previous.dynasty.vault = earlierPage.bytes
        previous.dynasty.expandedVault = earlierPage.expandedSize
        previous.version = 6

        let migrationDirectory = dir.appendingPathComponent("migration")
        try FileManager.default.createDirectory(at: migrationDirectory, withIntermediateDirectories: true)
        let oldFile = migrationDirectory.appendingPathComponent(file.lastPathComponent)
        let previousBytes = try PropertyListEncoder().encode(previous)
        try previousBytes.write(to: oldFile)
        let migrationDisk = CareerDisk(directory: migrationDirectory, fileCompletedFilm: false)
        let legacy = try migrationDisk.load(game.id)
        XCTAssertEqual(legacy, game)
        XCTAssertTrue(try XCTUnwrap(legacy.clubFilmArchive.first { $0.id == priorFilm.id }).hasFiledPlays)
        try migrationDisk.save(legacy)
        let upgraded = try decoder.decode(Packed.self, from: Data(contentsOf: oldFile))
        XCTAssertEqual(upgraded.version, 9)
        let backup = oldFile.deletingPathExtension().appendingPathExtension("backup")
        XCTAssertEqual(try Data(contentsOf: backup), previousBytes)
        let restored = try migrationDisk.load(game.id)
        XCTAssertEqual(restored, game)
        XCTAssertFalse(try XCTUnwrap(restored.clubFilmArchive.first { $0.id == priorFilm.id }).hasFiledPlays)

        try game.advanceWeek()
        try disk.save(game)
        var afterWeek = try decoder.decode(Packed.self, from: Data(contentsOf: file))
        XCTAssertEqual(afterWeek.dynasty.vault, vault)
        XCTAssertEqual(try CareerDisk(directory: dir).load(game.id), game)

        // Inner corruption must be found before serving an archive row.
        let uncompressed = try earlierPage.read()
        var archive = try XCTUnwrap(PropertyListSerialization.propertyList(from: uncompressed, format: nil) as? [String: Any])
        var film = try XCTUnwrap(archive["filedFilm"] as? [[String: Any]])
        let index = try XCTUnwrap(film.firstIndex { $0["keyPlays"] != nil })
        var page = try XCTUnwrap(film[index]["keyPlays"] as? [String: Any])
        var bytes = try XCTUnwrap(page["bytes"] as? Data)
        bytes[bytes.startIndex] ^= 1
        page["bytes"] = bytes
        film[index]["keyPlays"] = page
        archive["filedFilm"] = film
        let damaged = try PropertyListSerialization.data(fromPropertyList: archive, format: .binary, options: 0)
        let stored = CareerArchivePage.storing(damaged)
        afterWeek.version = 6
        afterWeek.dynasty.vault = stored.bytes
        afterWeek.dynasty.expandedVault = stored.expandedSize
        try PropertyListEncoder().encode(afterWeek).write(to: file)
        let recovery = try CareerDisk(directory: dir).resume(game.id)
        XCTAssertNotNil(recovery.notice)
        XCTAssertEqual(recovery.career, reopenedCareer)
        try disk.save(game)

        // A change to a completed season is saved too, from a fresh session as well as the open one.
        game.filmArchive?.removeFirst()
        try disk.save(game)
        XCTAssertNotEqual(try decoder.decode(Packed.self, from: Data(contentsOf: file)).dynasty.vault, vault)
        let reopened = CareerDisk(directory: dir, fileCompletedFilm: false)
        var resumed = try reopened.load(game.id)
        XCTAssertEqual(resumed, game)
        try resumed.advanceWeek()
        try game.advanceWeek()
        try reopened.save(resumed)
        XCTAssertEqual(try CareerDisk(directory: dir).load(game.id), game)
    }
}
