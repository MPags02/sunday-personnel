import Foundation

func document(_ bytes: Data) throws -> [String: Any] {
    guard let fields = try PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any] else {
        fatalError("Expected a saved career envelope")
    }
    return fields
}

func archive(_ bytes: Data) throws -> [String: Any] {
    guard let fields = try document(bytes)["dynasty"] as? [String: Any], fields["vault"] as? Data != nil else {
        fatalError("This measurement requires a saved completed-season vault")
    }
    return fields
}

let args = CommandLine.arguments
guard args.count == 5 else { fatalError("Use prepare|measure FIXTURE DIRECTORY OUTPUT_OR_LABEL") }
let input = URL(fileURLWithPath: args[2])
let disk = CareerDisk(directory: URL(fileURLWithPath: args[3], isDirectory: true))
let data = try Data(contentsOf: input)
let action = args[1]

if action == "prepare" {
    let expanded = try (data as NSData).decompressed(using: .lzma) as Data
    let career = try disk.install(disk.previewImport(expanded))
    try disk.save(career)
    let exported = try disk.export(career.id)
    guard !exported.fromBackup, try disk.load(career.id) == career else { fatalError("Packed fixture changed the career") }
    _ = try archive(exported.data)
    try exported.data.write(to: URL(fileURLWithPath: args[4]), options: .atomic)
} else if action == "measure" {
    let initial = try archive(data)
    let importStart = ProcessInfo.processInfo.systemUptime
    var career = try disk.install(disk.previewImport(data))
    let installSeconds = ProcessInfo.processInfo.systemUptime - importStart
    guard let club = career.userClub else { fatalError("Expected a playable imported save") }
    career.clubs[club].plan.aggression = 0.61
    let saveStart = ProcessInfo.processInfo.systemUptime
    try disk.save(career)
    let firstSaveSeconds = ProcessInfo.processInfo.systemUptime - saveStart
    let primary = disk.directory.appendingPathComponent(career.id.uuidString).appendingPathExtension("career")
    let backup = primary.deletingPathExtension().appendingPathExtension("backup")
    let first = try archive(Data(contentsOf: primary))
    guard try Data(contentsOf: backup) == data else { fatalError("First save did not keep the exact imported backup") }
    career.clubs[club].plan.aggression = 0.62
    let warmStart = ProcessInfo.processInfo.systemUptime
    try disk.save(career)
    let cachedSaveSeconds = ProcessInfo.processInfo.systemUptime - warmStart
    let reopened = try CareerDisk(directory: disk.directory).resume(career.id)
    guard reopened.notice == nil, reopened.career == career else { fatalError("The saved career did not reopen identically") }

    let result: [String: Any] = [
        "fixture": args[4], "file_bytes": data.count, "preview_and_install_seconds": installSeconds,
        "first_save_seconds": firstSaveSeconds, "cached_save_seconds": cachedSaveSeconds,
        "same_vault_bytes": initial["vault"] as? Data == first["vault"] as? Data,
        "same_player_pages": initial["pages"] as? [Data] == first["pages"] as? [Data],
    ]
    let report = try JSONSerialization.data(withJSONObject: result, options: .sortedKeys)
    print(String(decoding: report, as: UTF8.self))
} else {
    fatalError("Unknown import measurement: \(action)")
}
