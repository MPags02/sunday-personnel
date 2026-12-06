import Darwin
import Foundation

let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
let args = CommandLine.arguments
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]

func folder(_ path: String) -> URL {
    URL(fileURLWithPath: path, isDirectory: true)
}

func measure(_ work: () throws -> Void) rethrows -> Double {
    let started = ProcessInfo.processInfo.systemUptime
    try work()
    return ProcessInfo.processInfo.systemUptime - started
}


struct OpeningMeasurement: Encodable {
    let variant: String
    let completedSeasons: Int
    let coldOpenSeconds: Double
    let footprintBeforeOpen: UInt64
    let footprintAfterOpen: UInt64
    let peakFootprintAtOpen: Int64
    let peakFootprintAfterWeek: Int64
    let selectedTransactionSeconds: Double
    let selectedTransactionRows: Int
}

func footprint() -> (bytes: UInt64, peak: Int64) {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let capacity = Int(count)
    let status = withUnsafeMutablePointer(to: &info) { buffer in
        buffer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    precondition(status == KERN_SUCCESS && info.ledger_phys_footprint_peak > 0)
    return (info.phys_footprint, info.ledger_phys_footprint_peak)
}

struct ArchiveMeasurement: Encodable {
    let variant: String
    let completedSeasons: Int
    let version: Int
    let initialBytes: Int
    let currentBytes: Int
    let backupBytes: Int
    let firstSaveSeconds: Double
    let reopenSeconds: Double
    let warmSaveSeconds: Double
}


// This representation is only used by the benchmark. Both arms use the same native vault
// encoder and keep the film, player history, market and other vault data the save already held.
struct MedicalVaultProbe: Codable {
    var vault: CareerDisk.SeasonVault
    var retiredMedical: [Int: Data]? = nil
    let samplePlayer: Int

    func records(for player: Int, decoder: PropertyListDecoder) throws -> [InjuryRecord] {
        if let file = retiredMedical?[player] {
            return try decoder.decode([InjuryRecord].self, from: file)
        }
        return vault.injuries[player] ?? []
    }
}

struct MedicalVaultBlock: Codable {
    let bytes: Data
    let expandedSize: Int?

    init(_ probe: MedicalVaultProbe, encoder: PropertyListEncoder) throws {
        let page = CareerArchivePage.storing(try encoder.encode(probe))
        bytes = page.bytes
        expandedSize = page.expandedSize
    }

    func open(with decoder: PropertyListDecoder) throws -> MedicalVaultProbe {
        let raw = try CareerArchivePage(bytes, expandedSize: expandedSize).read()
        return try decoder.decode(MedicalVaultProbe.self, from: raw)
    }
}

struct MedicalVaultSample: Encodable {
    let variant: String
    let seasons: Int
    let vaultBytes: Int
    let retainedBytes: UInt64
    let peakFootprint: Int64
    let openSeconds: Double
    let selectedReadSeconds: Double
    let selectedRecords: Int
}

func medicalVaults(from source: URL, to destination: URL, age: Int) throws {
    let opened = try CareerDisk(directory: source).resume(id)
    guard opened.notice == nil, opened.career.history.count >= age else {
        fatalError("The original checkpoint could not reopen")
    }
    let career = opened.career
    var live = career
    let stock = CareerDisk.SeasonVault.split(&live)
    let inactiveRetirees = Set((career.retirees ?? []).map(\.id)).subtracting(career.currentPersonnel().keys)
    let oldPlayers = stock.injuries.filter { inactiveRetirees.contains($0.key) && !$0.value.isEmpty }
        .sorted { ($0.value.count, $0.key) < ($1.value.count, $1.key) }
    guard !oldPlayers.isEmpty else { fatalError("Expected completed medical history for retired players") }
    let samplePlayer = oldPlayers[oldPlayers.count / 2].key
    let inline = MedicalVaultProbe(vault: stock, samplePlayer: samplePlayer)
    let plist = PropertyListEncoder()
    plist.outputFormat = .binary
    let decoder = PropertyListDecoder()
    var filed = inline
    var files: [Int: Data] = [:]
    for (player, records) in oldPlayers {
        files[player] = try plist.encode(records)
        filed.vault.injuries[player] = nil
    }
    filed.retiredMedical = files

    for (variant, probe) in [("inline", inline), ("filed", filed)] {
        let block = try MedicalVaultBlock(probe, encoder: plist)
        let data = try plist.encode(block)
        let output = destination.appendingPathComponent(variant + ".plist")
        try data.write(to: output, options: .atomic)
        let restored = try decoder.decode(MedicalVaultBlock.self, from: Data(contentsOf: output)).open(with: decoder)
        var reconstructed = restored.vault
        for player in restored.retiredMedical?.keys.sorted() ?? [] {
            guard reconstructed.injuries[player] == nil else { fatalError("Medical history was stored twice") }
            reconstructed.injuries[player] = try restored.records(for: player, decoder: decoder)
        }
        guard reconstructed == stock, restored.samplePlayer == samplePlayer else {
            fatalError("A medical layout changed a record in the complete season vault")
        }
    }
    let retiredRecordCount = oldPlayers.reduce(0) { $0 + $1.value.count }
    let totalRecordCount = stock.injuries.values.reduce(0) { $0 + $1.count }
    print("Season \(age): \(retiredRecordCount) of \(totalRecordCount) archived medical reports are for \(oldPlayers.count) retired players.")
    print("Sample player \(samplePlayer) has \(oldPlayers[oldPlayers.count / 2].value.count) archived reports.")
}

func inspectMedicalVault(_ path: URL, variant: String, age: Int) throws {
    let decoder = PropertyListDecoder()
    let before = footprint()
    let started = ProcessInfo.processInfo.systemUptime
    let blockSize = try path.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    let probe = try autoreleasepool {
        let block = try decoder.decode(MedicalVaultBlock.self, from: Data(contentsOf: path))
        return try block.open(with: decoder)
    }
    let seconds = ProcessInfo.processInfo.systemUptime - started
    let opened = withExtendedLifetime(probe) { footprint() }
    var selectedCount = 0
    let repeatCount = 20
    let selected = try measure {
        for _ in 0..<repeatCount {
            selectedCount += try autoreleasepool { try probe.records(for: probe.samplePlayer, decoder: decoder).count }
        }
    }
    guard selectedCount > 0, selectedCount.isMultiple(of: repeatCount) else {
        fatalError("The selected medical file had no consistent records")
    }
    let sample = MedicalVaultSample(variant: variant, seasons: age, vaultBytes: blockSize,
                                   retainedBytes: opened.bytes - min(opened.bytes, before.bytes),
                                   peakFootprint: opened.peak, openSeconds: seconds,
                                   selectedReadSeconds: selected / Double(repeatCount),
                                   selectedRecords: selectedCount / repeatCount)
    FileHandle.standardOutput.write(try encoder.encode(sample))
    FileHandle.standardOutput.write(Data([10]))
}

if args.count == 5 && args[1] == "stage-medical", let age = Int(args[2]) {
    try medicalVaults(from: folder(args[3]), to: folder(args[4]), age: age)
} else if args.count == 5 && args[1] == "inspect-medical", let age = Int(args[3]) {
    try inspectMedicalVault(URL(fileURLWithPath: args[4]), variant: args[2], age: age)
} else if args.count == 3 && args[1] == "prepare" {
    let ages = [15, 30]
    var career = Career(seed: 64511, id: id)
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true
    for age in 1...ages.last! {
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
        if ages.contains(age) {
            let checkpoint = folder(args[2]).appendingPathComponent(String(age), isDirectory: true)
            try autoreleasepool { try CareerDisk(directory: checkpoint).save(career) }
        }
        print("Generated season \(age)")
        fflush(stdout)
    }
} else if args.count == 5 && args[1] == "inspect", let age = Int(args[3]) {
    let disk = CareerDisk(directory: folder(args[4]))
    let before = footprint()
    let start = ProcessInfo.processInfo.systemUptime
    var career = try autoreleasepool {
        let opened = try disk.resume(id)
        guard opened.notice == nil, opened.career.history.count >= age, opened.career.week == 1 else {
            fatalError("Expected the original Week 1 checkpoint")
        }
        return opened.career
    }
    let elapsed = ProcessInfo.processInfo.systemUptime - start
    let opened = withExtendedLifetime(career) { footprint() }
    try autoreleasepool { try career.advanceWeek() }
    guard career.week == 2 else { fatalError("The regular week did not advance") }
    let afterWeek = withExtendedLifetime(career) { footprint() }
    let selectedYear = career.year - age / 2
    var rows = 0
    let transactionSeconds = measure {
        #if FILED_TRANSACTIONS
        rows = career.market?.transactions(in: selectedYear)?.count ?? 0
        #else
        rows = career.market?.transactionSeasons?[selectedYear]?.count ?? 0
        #endif
    }
    guard rows > 0 else { fatalError("The selected year has no archived transactions") }
    let row = OpeningMeasurement(variant: args[2], completedSeasons: age, coldOpenSeconds: elapsed,
                                 footprintBeforeOpen: before.bytes, footprintAfterOpen: opened.bytes,
                                 peakFootprintAtOpen: opened.peak, peakFootprintAfterWeek: afterWeek.peak,
                                 selectedTransactionSeconds: transactionSeconds, selectedTransactionRows: rows)
    print(String(decoding: try encoder.encode(row), as: UTF8.self))
} else if args.count == 4 && args[1] == "verify" {
    let first = try CareerDisk(directory: folder(args[2])).resume(id)
    let second = try CareerDisk(directory: folder(args[3])).resume(id)
    guard first.notice == nil, second.notice == nil, first.career == second.career else {
        fatalError("The updated archives reopened with different career data")
    }
    print("Both updated archives reopened with equal complete career state.")
} else if args.count == 6 && args[1] == "measure", let age = Int(args[3]) {
    let predecessor = try CareerDisk(directory: folder(args[4])).resume(id)
    guard predecessor.notice == nil else { fatalError("The reference checkpoint required backup recovery") }
    let directory = folder(args[5])
    let writer = CareerDisk(directory: directory)
    let current = directory.appendingPathComponent(id.uuidString + ".career")
    let backup = directory.appendingPathComponent(id.uuidString + ".backup")

    let firstSave = try measure { try writer.save(predecessor.career) }
    let firstData = try Data(contentsOf: current)
    let firstBytes = firstData.count
    let reader = CareerDisk(directory: directory)
    var opened: (career: Career, notice: String?)?
    let open = try measure { opened = try reader.resume(id) }
    guard let opened, opened.notice == nil, opened.career == predecessor.career else {
        fatalError("The initial save did not reopen to the complete reference career")
    }
    var advanced = predecessor.career
    try advanced.advanceWeek()
    let warmSave = try measure { try writer.save(advanced) }
    let currentBytes = try current.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    let backupBytes = try backup.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    let final = try CareerDisk(directory: directory).resume(id)
    guard final.notice == nil, final.career == advanced, try Data(contentsOf: backup) == firstData else {
        fatalError("The autosave failed to preserve the current and previous checkpoints")
    }
    let document = try PropertyListSerialization.propertyList(from: Data(contentsOf: current), format: nil)
    let shape = document as? [String: Any]
    guard let version = shape?["version"] as? Int else { fatalError("Missing save version") }
    let row = ArchiveMeasurement(variant: args[2], completedSeasons: age, version: version,
                                 initialBytes: firstBytes, currentBytes: currentBytes, backupBytes: backupBytes,
                                 firstSaveSeconds: firstSave, reopenSeconds: open, warmSaveSeconds: warmSave)
    FileHandle.standardOutput.write(try encoder.encode(row))
    FileHandle.standardOutput.write(Data([10]))
} else {
    fatalError("Use prepare DIRECTORY, inspect VARIANT YEARS SOURCE, measure VARIANT YEARS SOURCE OUTPUT, verify BASELINE CANDIDATE, stage-medical YEARS SOURCE OUTPUT, or inspect-medical VARIANT YEARS FILE")
}
