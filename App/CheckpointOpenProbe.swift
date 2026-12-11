import CryptoKit
import Darwin
import Foundation

/// Hosted study instrumentation used by both revisions.
enum CheckpointOpenProbe {
    static let fixtureKey = "SUNDAY_CHECKPOINT_PROBE_FIXTURE"
    private static let id = "00000000-0000-4000-8000-000000000444"
    private static let header = Data("SUNDAY-CHECKPOINT-1\n".utf8)
    private static let chunkSize = 1_048_576

    struct Result: Encodable {
        let checkpointDigest: String
        let pid: Int32
        let year, week, completedSeasons: Int
        let seconds: Double
        let footprintBefore, footprintAfter: UInt64
        let peakBefore, peakThroughOpen: Int64
    }

    static func stage(_ path: String, in directory: URL) throws {
        let source = URL(fileURLWithPath: path)
        let primary = directory.appendingPathComponent(id).appendingPathExtension("career")
        let library = FileManager.default
        guard !library.fileExists(atPath: primary.path) else { return }
        try library.createDirectory(at: directory, withIntermediateDirectories: true)
        let staged = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension("staging")
        defer { try? library.removeItem(at: staged) }
        try unpack(source, to: staged)
        try library.moveItem(at: staged, to: primary)

        // Keep the real precomputed shelf row matched to the installed primary's file metadata.
        let summary = source.deletingPathExtension().appendingPathExtension("summary")
        let data = try Data(contentsOf: summary)
        let values = try primary.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        guard var entry = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let size = values.fileSize, let modified = values.contentModificationDate else {
            throw CocoaError(.fileReadCorruptFile)
        }
        entry["size"] = size
        entry["modified"] = modified
        let installedSummary = try PropertyListSerialization.data(fromPropertyList: entry, format: .binary, options: 0)
        try installedSummary.write(to: primary.deletingPathExtension().appendingPathExtension("summary"), options: .atomic)
    }

    static func open(_ id: UUID, from disk: CareerDisk) throws -> (career: Career, notice: String?) {
        let primary = disk.directory.appendingPathComponent(id.uuidString).appendingPathExtension("career")
        let digest = try fingerprint(primary)
        guard digest == ProcessInfo.processInfo.environment["SUNDAY_CHECKPOINT_PROBE_SHA256"] else {
            throw CocoaError(.fileReadCorruptFile,
                             userInfo: [NSLocalizedDescriptionKey: "The staged checkpoint has SHA-256 \(digest)."])
        }
        let before = footprint()
        let started = DispatchTime.now().uptimeNanoseconds
        let result = try disk.resume(id)
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9
        let after = footprint()
        guard result.notice == nil, result.career.history.count == 30, id.uuidString == Self.id else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let evidence = Result(checkpointDigest: digest, pid: getpid(), year: result.career.year, week: result.career.week,
                              completedSeasons: result.career.history.count, seconds: elapsed,
                              footprintBefore: before.phys_footprint, footprintAfter: after.phys_footprint,
                              peakBefore: before.ledger_phys_footprint_peak,
                              peakThroughOpen: after.ledger_phys_footprint_peak)
        try JSONEncoder().encode(evidence).write(to: report(in: disk.directory), options: .atomic)
        return result
    }

    static func report(in directory: URL) -> URL {
        directory.deletingLastPathComponent().appendingPathComponent("checkpoint-open.json")
    }

    private static func unpack(_ source: URL, to destination: URL) throws {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        guard try input.read(upToCount: header.count) == header else { throw CocoaError(.fileReadCorruptFile) }
        try Data().write(to: destination, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        while let chunk = try autoreleasepool(invoking: { try input.read(upToCount: chunkSize) }), !chunk.isEmpty {
            try output.write(contentsOf: chunk)
        }
    }

    private static func fingerprint(_ file: URL) throws -> String {
        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }
        var hash = SHA256()
        while let chunk = try autoreleasepool(invoking: { try input.read(upToCount: chunkSize) }), !chunk.isEmpty {
            hash.update(data: chunk)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func footprint() -> task_vm_info_data_t {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let capacity = Int(count)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        precondition(status == KERN_SUCCESS)
        return info
    }
}
