import Foundation

let arguments = CommandLine.arguments
let id = UUID(uuidString: "00000000-0000-4000-8000-000000000444")!

func folder(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }

guard arguments.count >= 2 else { fatalError("Supply an archive audit command") }
switch arguments[1] {
case "prepare":
    guard (arguments.count == 4 || arguments.count == 5), let targetAge = Int(arguments[3]) else {
        fatalError("Use prepare DIRECTORY TARGET_AGE [PREVIOUS_AGE]")
    }
    let previousAge: Int
    if arguments.count == 5 {
        guard let age = Int(arguments[4]), age > 0 else { fatalError("Invalid checkpoint age") }
        previousAge = age
    } else {
        previousAge = 0
    }
    guard targetAge > previousAge else { fatalError("The target must follow the checkpoint") }

    let root = folder(arguments[2])
    var career: Career
    let club: Int
    if previousAge > 0 {
        let previous = root.appendingPathComponent(String(previousAge), isDirectory: true)
        let resumed = try CareerDisk(directory: previous).resume(id)
        guard resumed.notice == nil, resumed.career.history.count >= previousAge, let savedClub = resumed.career.userClub else {
            fatalError("Could not resume the preceding checkpoint")
        }
        career = resumed.career
        club = savedClub
    } else {
        career = Career(seed: 64511, id: id)
        club = career.openings[1]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
    }
    for age in (previousAge + 1)...targetAge {
        let started = ProcessInfo.processInfo.systemUptime
        while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 1...6 { try autoreleasepool { try career.resolveMarketRound() } }
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let choice = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }) else { fatalError("No prospect on the board") }
            try autoreleasepool { try career.chooseProspect(choice.id) }
        }
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
        print("Generated season \(age) in \(ProcessInfo.processInfo.systemUptime - started) seconds.")
        fflush(stdout)
    }

    let checkpoint = root.appendingPathComponent(String(targetAge), isDirectory: true)
    let disk = CareerDisk(directory: checkpoint)
    try autoreleasepool {
        try disk.save(career)
        let restored = try disk.resume(id)
        guard restored.notice == nil, restored.career == career else {
            fatalError("The saved checkpoint changed the generated career")
        }
    }
    print("Verified season \(targetAge) checkpoint.")

case "inspect":
    guard arguments.count == 4, let age = Int(arguments[3]), age > 0 else {
        fatalError("Use inspect CHECKPOINT_DIRECTORY AGE")
    }
    try describeArchive(in: folder(arguments[2]), age: age)

case "simulator-fixture":
    guard arguments.count == 5, let age = Int(arguments[3]), [1, 30].contains(age) else {
        fatalError("Use simulator-fixture CHECKPOINT_DIRECTORY AGE FIXTURE_DIRECTORY")
    }
    let disk = CareerDisk(directory: folder(arguments[2]))
    let saved = try disk.resume(id)
    let exported = try disk.export(id)
    let completed = saved.career.history.filter { $0.beforeFirstAppointment != true }.count
    guard saved.notice == nil, !exported.fromBackup, completed == age,
          saved.career.week == 1, saved.career.userClub != nil else {
        fatalError("Expected a verified opening-week fixture for age \(age)")
    }
    let destination = folder(arguments[4]).appendingPathComponent("archive-memory-\(age).career.lzma")
    let compressed = try (exported.data as NSData).compressed(using: .lzma) as Data
    try compressed.write(to: destination, options: .atomic)

default:
    fatalError("Unknown archive audit command")
}

private struct VaultComponentSize: Encodable {
    let category: String
    let entries: Int
    let unit: String
    let rawBytesRemoved: Int
    let packedBytesRemoved: Int
}

private struct ArchiveSize: Encodable {
    let age, version, fileBytes, liveBytes, activePlayerPagesBytes, retiredPlayerPageBytes: Int
    let vaultBytes, envelopeBytes, expandedVaultBytes, reencodedVaultBytes: Int
    let vaultComponents: [VaultComponentSize]
}

private func describeArchive(in directory: URL, age: Int) throws {
    let file = directory.appendingPathComponent(id.uuidString).appendingPathExtension("career")
    let data = try Data(contentsOf: file)
    let propertyList = try PropertyListSerialization.propertyList(from: data, format: nil)
    guard let envelope = propertyList as? [String: Any],
          let version = envelope["version"] as? Int, (2...8).contains(version),
          let dynasty = envelope["dynasty"] as? [String: Any],
          let live = dynasty["live"] as? Data,
          let pages = dynasty["pages"] as? [Data], pages.count == 4,
          let vaultBytes = dynasty["vault"] as? Data else {
        fatalError("Expected a packed-career envelope at age \(age)")
    }
    let retired = (dynasty["retiredHistory"] as? [String: Any])?["payload"] as? Data
    let liveBytes = live.count
    let activeBytes = pages.reduce(0) { $0 + $1.count }
    let retiredBytes = retired?.count ?? 0
    let envelopeBytes = data.count - liveBytes - activeBytes - retiredBytes - vaultBytes.count
    precondition(envelopeBytes >= 0, "The recorded payloads do not reconcile to the career envelope")

    let bytes = try CareerArchivePage(vaultBytes, expandedSize: dynasty["expandedVault"] as? Int).read()
    let decoder = PropertyListDecoder()
    let vault = try decoder.decode(CareerDisk.SeasonVault.self, from: bytes)
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    let normalized = try encoder.encode(vault)
    let normalizedVault = try decoder.decode(CareerDisk.SeasonVault.self, from: normalized)
    precondition(normalizedVault == vault)
    let normalizedPackedBytes = CareerArchivePage.storing(normalized).bytes.count

    let transactionYears = Set(vault.transactions.keys).union((vault.filedTransactions ?? [:]).keys)
    let medicalPlayers = Set(vault.injuries.keys).union((vault.filedMedical ?? [:]).keys)
    let components: [(name: String, count: Int, unit: String, clear: (inout CareerDisk.SeasonVault) -> Void)] = [
        ("featured film", vault.film.count + (vault.filedFilm?.count ?? 0), "games",
         { vault in
            vault.film = []
            vault.filedFilm = nil
         }),
        ("other playoff books", vault.playoffBooks.count, "games", { $0.playoffBooks = [] }),
        ("league game logs", vault.leagueGames.count, "seasons", { $0.leagueGames = [:] }),
        ("transactions", transactionYears.count, "seasons", { vault in
            vault.transactions = [:]
            vault.filedTransactions = nil
         }),
        ("medical records", medicalPlayers.count, "players", { vault in
            vault.injuries = [:]
            vault.filedMedical = nil
         }),
        ("retired athlete files", vault.retirees.count, "players", { $0.retirees = [] }),
        ("draft files", vault.draftClasses.count, "players", { $0.draftClasses = [:] })
    ]
    let sizes = try components.map { component -> VaultComponentSize in
        try autoreleasepool {
            var reduced = vault
            component.clear(&reduced)
            let reducedBytes = try encoder.encode(reduced)
            return VaultComponentSize(category: component.name, entries: component.count, unit: component.unit,
                rawBytesRemoved: normalized.count - reducedBytes.count,
                packedBytesRemoved: normalizedPackedBytes - CareerArchivePage.storing(reducedBytes).bytes.count)
        }
    }
    let result = ArchiveSize(age: age, version: version, fileBytes: data.count, liveBytes: liveBytes,
        activePlayerPagesBytes: activeBytes, retiredPlayerPageBytes: retiredBytes,
        vaultBytes: vaultBytes.count, envelopeBytes: envelopeBytes, expandedVaultBytes: bytes.count,
        reencodedVaultBytes: normalizedPackedBytes, vaultComponents: sizes)
    let json = JSONEncoder()
    json.outputFormatting = [.sortedKeys]
    print(String(decoding: try json.encode(result), as: UTF8.self))
}
