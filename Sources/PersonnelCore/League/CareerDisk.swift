import Foundation
import Dispatch

public struct CareerDisk {
    private typealias PlayerHistory = [Int: [PlayerSeason]]

    private struct HistoryCache {
        let records: PlayerHistory
        let pages: [Data]
    }

    private final class Session {
        let lock = NSLock()
        var id: UUID?
        var validBytes: Data?
        var history: HistoryCache?
    }

    public let directory: URL
    private let session = Session()
    public init(directory: URL) { self.directory = directory }

    public func ids() throws -> [UUID] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return [] }
        let files = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
        let saves = files.filter { ["career", "backup"].contains($0.pathExtension) }
        var modified: [UUID: Date] = [:]
        for file in saves {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else { continue }
            let date = try file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? .distantPast
            modified[id] = max(modified[id] ?? .distantPast, date)
        }
        return modified.keys.sorted { modified[$0] == modified[$1] ? $0.uuidString < $1.uuidString : modified[$0]! > modified[$1]! }
    }

    private struct SaveSummary: Codable {
        let id: UUID
        let label: String
        let size: Int
        let modified: Date
        var usesPersonnelYear: Bool?
    }

    public func label(for id: UUID) throws -> String {
        let values = try? url(id, "career").resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        if let data = try? Data(contentsOf: url(id, "summary")),
           let cached = try? PropertyListDecoder().decode(SaveSummary.self, from: data),
           cached.id == id, cached.size == values?.fileSize, cached.modified == values?.contentModificationDate {
            if cached.usesPersonnelYear != true {
                let fields = cached.label.components(separatedBy: " · ")
                if fields.count == 3, let year = Int(fields[1]), LeaguePhase(rawValue: fields[2])?.preparesNextSeason == true {
                    return "\(fields[0]) · \(year + 1) · \(fields[2])"
                }
            }
            return cached.label
        }
        return title(try load(id))
    }

    private func title(_ game: Career) -> String {
        let club = game.userClub.map { game.clubs[$0].name } ?? "Job interviews"
        let phase = game.staffOffice?.retired == true ? "Retired" : game.calendarPeriod
        return "\(club) · \(game.personnelYear) · \(phase)"
    }

    public func load(_ id: UUID) throws -> Career {
        let target = url(id, "career")
        let result: (career: Career, history: HistoryCache?)
        let validatedPrimary: Data?
        do {
            let bytes = try Data(contentsOf: target)
            result = try decode(bytes, expectedID: id)
            validatedPrimary = bytes
        }
        catch {
            result = try decode(Data(contentsOf: url(id, "backup")), expectedID: id)
            validatedPrimary = nil
        }
        session.lock.withLock {
            session.id = id
            session.validBytes = validatedPrimary
            session.history = result.history
        }
        return result.career
    }

    public func save(_ career: Career) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let current = url(career.id, "career")
        try session.lock.withLock {
            var history: HistoryCache?
            let envelope: Envelope
            if let records = career.playerHistory, records.count >= 2_000 {
                let archived: HistoryCache
                if session.id == career.id, let cached = session.history, cached.records == records {
                    archived = cached
                } else {
                    var groups = Array(repeating: PlayerHistory(), count: 4)
                    for (id, seasons) in records { groups[id & 3][id] = seasons }
                    archived = HistoryCache(records: records, pages: try groups.map(encoder.encode))
                }
                var live = career
                live.playerHistory = nil
                let dynasty = Dynasty(live: try encoder.encode(live), pages: archived.pages, players: records.count)
                envelope = Envelope(version: 2, dynasty: dynasty)
                history = archived
            } else {
                envelope = Envelope(version: 1, career: career)
            }
            let data = try encoder.encode(envelope)
            if let prior = try? Data(contentsOf: current) {
                // Only an exact match can skip decoding a file before it becomes the recovery copy.
                let known = session.id == career.id && session.validBytes == prior
                if known || (try? decode(prior, expectedID: career.id)) != nil {
                    try prior.write(to: url(career.id, "backup"), options: .atomic)
                }
            }
            try data.write(to: current, options: .atomic)
            session.id = career.id
            session.validBytes = data
            session.history = history
            if let values = try? current.resourceValues(forKeys: [.contentModificationDateKey]), let date = values.contentModificationDate {
                let summary = SaveSummary(id: career.id, label: title(career), size: data.count, modified: date, usesPersonnelYear: true)
                if let cached = try? encoder.encode(summary) { try? cached.write(to: url(career.id, "summary"), options: .atomic) }
            }
        }
    }

    private struct Envelope: Codable {
        var version: Int
        var career: Career?
        var dynasty: Dynasty?
    }

    private struct Dynasty: Codable {
        let live: Data
        let pages: [Data]
        let players: Int
    }

    private final class Restore: @unchecked Sendable {
        let lock = NSLock()
        var live: Career?
        var records: PlayerHistory = [:]
        var failure: Error?
    }

    private func decode(_ data: Data, expectedID: UUID) throws -> (career: Career, history: HistoryCache?) {
        let envelope: Envelope
        if data.starts(with: Data("bplist00".utf8)) {
            envelope = try PropertyListDecoder().decode(Envelope.self, from: data)
        } else {
            envelope = try JSONDecoder().decode(Envelope.self, from: data)
        }
        var career: Career
        var history: HistoryCache?
        switch envelope.version {
        case 1:
            guard let live = envelope.career, envelope.dynasty == nil else { throw CocoaError(.fileReadCorruptFile) }
            career = live
        case 2:
            guard let dynasty = envelope.dynasty, envelope.career == nil, dynasty.pages.count == 4 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let restored = Restore()
            DispatchQueue.concurrentPerform(iterations: dynasty.pages.count + 1) { index in
                do {
                    let decoder = PropertyListDecoder()
                    if index == dynasty.pages.count {
                        let live = try decoder.decode(Career.self, from: dynasty.live)
                        guard live.playerHistory == nil else { throw CocoaError(.fileReadCorruptFile) }
                        restored.lock.withLock { restored.live = live }
                    } else {
                        let page = try decoder.decode(PlayerHistory.self, from: dynasty.pages[index])
                        guard page.keys.allSatisfy({ ($0 & 3) == index }) else { throw CocoaError(.fileReadCorruptFile) }
                        restored.lock.withLock { restored.records.merge(page) { existing, _ in existing } }
                    }
                } catch { restored.lock.withLock { restored.failure = error } }
            }
            if let failure = restored.failure { throw failure }
            guard let live = restored.live, restored.records.count == dynasty.players else { throw CocoaError(.fileReadCorruptFile) }
            career = live
            career.playerHistory = restored.records
            history = HistoryCache(records: restored.records, pages: dynasty.pages)
        default: throw CocoaError(.fileReadCorruptFile)
        }
        guard career.id == expectedID else { throw CocoaError(.fileReadCorruptFile) }
        career.prepareManagement()
        return (career, history)
    }

    private func url(_ id: UUID, _ suffix: String) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension(suffix)
    }
}
