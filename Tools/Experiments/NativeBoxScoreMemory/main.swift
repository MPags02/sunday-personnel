import Darwin
import Foundation

let arguments = CommandLine.arguments
let id = UUID(uuidString: "00000000-0000-4000-8000-000000000444")!

func folder(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }

func timed<T>(_ work: () throws -> T) rethrows -> (T, Double) {
    let start = ProcessInfo.processInfo.systemUptime
    let result = try work()
    return (result, ProcessInfo.processInfo.systemUptime - start)
}

func footprint() -> (bytes: UInt64, peak: Int64) {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let capacity = Int(count)
    let status = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    precondition(status == KERN_SUCCESS)
    return (info.phys_footprint, info.ledger_phys_footprint_peak)
}

func books(_ career: Career) -> [ArchivedGameBook] {
    (career.filmArchive ?? []).compactMap(\.gameBook) + (career.otherPlayoffBooks ?? []).map(\.book)
}

struct LegacyArchivedBox: Codable {
    let data: Data
}

func load(_ path: String) throws -> Career {
    let loaded = try CareerDisk(directory: folder(path)).resume(id)
    precondition(loaded.notice == nil)
    return loaded.career
}

struct OpenResult: Encodable {
    let label: String
    let books: Int
    let openSeconds, readSeconds: Double
    let retainedBefore, retainedAfter: UInt64
    let peakAtOpen: Int64
}

struct SaveResult: Encodable {
    let label: String
    let firstSaveSeconds, cachedSaveSeconds: Double
    let rawBookBytes, estimatedPackedBytes: Int
}

func output<Value: Encodable>(_ value: Value) throws {
    print(String(decoding: try JSONEncoder().encode(value), as: UTF8.self))
}

guard arguments.count >= 2 else { fatalError("Use stage, inspect or verify") }
switch arguments[1] {
case "stage":
    precondition(arguments.count == 4)
    let source = URL(fileURLWithPath: arguments[2])
    let incoming = try (Data(contentsOf: source) as NSData).decompressed(using: .lzma) as Data
    let disk = CareerDisk(directory: folder(arguments[3]))
    var career = try disk.install(disk.previewImport(incoming))
    career.id = id
    precondition(!books(career).isEmpty)
    try disk.save(career)

case "inspect":
    precondition(arguments.count == 4)
    let before = footprint()
    let (career, openSeconds) = try timed { try autoreleasepool { try load(arguments[3]) } }
    let opened = withExtendedLifetime(career) { footprint() }
    let archived = books(career)
    precondition(!archived.isEmpty)
    let indices = [0, archived.count / 2, archived.count - 1]
    let (decoded, readSeconds) = timed { indices.compactMap { archived[$0].read() } }
    precondition(decoded.count == indices.count)
    try output(OpenResult(label: arguments[2], books: archived.count, openSeconds: openSeconds,
                          readSeconds: readSeconds, retainedBefore: before.bytes,
                          retainedAfter: opened.bytes, peakAtOpen: opened.peak))

case "verify":
    precondition(arguments.count == 5)
    let career = try load(arguments[3])
    let directory = folder(arguments[4])
    let writer = CareerDisk(directory: directory)
    let (_, firstSave) = try timed { try writer.save(career) }
    let (_, cachedSave) = try timed { try writer.save(career) }
    let reopened = try load(arguments[4])
    precondition(reopened == career)
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    let decoder = PropertyListDecoder()
    let archive = try books(career).map { game -> Data in
        let wire = try encoder.encode(game)
        let legacy = try decoder.decode(LegacyArchivedBox.self, from: wire)
        precondition(game.read() == (try? decoder.decode(GameBook.self, from: legacy.data)))
        return legacy.data
    }
    let raw = archive.reduce(0) { $0 + $1.count }
    let packed = archive.reduce(0) { $0 + CareerArchivePage.storing($1).bytes.count }
    try encoder.encode(archive).write(to: directory.appendingPathComponent("box-score-wire.plist"))
    try output(SaveResult(label: arguments[2], firstSaveSeconds: firstSave, cachedSaveSeconds: cachedSave,
                          rawBookBytes: raw, estimatedPackedBytes: packed))

default:
    fatalError("Use stage, inspect or verify")
}
