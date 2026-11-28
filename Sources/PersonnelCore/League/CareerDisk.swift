import Foundation

public struct CareerDisk {
    public let directory: URL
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
    }

    public func label(for id: UUID) throws -> String {
        let values = try? url(id, "career").resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        if let data = try? Data(contentsOf: url(id, "summary")),
           let cached = try? PropertyListDecoder().decode(SaveSummary.self, from: data),
           cached.id == id, cached.size == values?.fileSize, cached.modified == values?.contentModificationDate { return cached.label }
        return title(try load(id))
    }

    private func title(_ game: Career) -> String {
        let club = game.userClub.map { game.clubs[$0].name } ?? "Job interviews"
        let phase = game.staffOffice?.retired == true ? "Retired" : (game.seasonEnded ? game.market?.phase.rawValue ?? game.weekName : game.weekName)
        return "\(club) · \(game.year) · \(phase)"
    }

    public func load(_ id: UUID) throws -> Career {
        let target = url(id, "career")
        do { return try decode(Data(contentsOf: target), expectedID: id) }
        catch { return try decode(Data(contentsOf: url(id, "backup")), expectedID: id) }
    }

    public func save(_ career: Career) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(Envelope(version: 1, career: career))
        let current = url(career.id, "career")
        if let prior = try? Data(contentsOf: current), (try? decode(prior, expectedID: career.id)) != nil {
            try prior.write(to: url(career.id, "backup"), options: .atomic)
        }
        try data.write(to: current, options: .atomic)
        // The summary accelerates the career menu. The actual save remains authoritative.
        if let values = try? current.resourceValues(forKeys: [.contentModificationDateKey]), let date = values.contentModificationDate {
            let summary = SaveSummary(id: career.id, label: title(career), size: data.count, modified: date)
            if let cached = try? encoder.encode(summary) { try? cached.write(to: url(career.id, "summary"), options: .atomic) }
        }
    }

    private struct Envelope: Codable {
        var version: Int
        var career: Career
    }

    private func decode(_ data: Data, expectedID: UUID) throws -> Career {
        let envelope: Envelope
        if data.starts(with: Data("bplist00".utf8)) {
            envelope = try PropertyListDecoder().decode(Envelope.self, from: data)
        } else {
            envelope = try JSONDecoder().decode(Envelope.self, from: data)
        }
        guard envelope.version == 1, envelope.career.id == expectedID else { throw CocoaError(.fileReadCorruptFile) }
        var career = envelope.career
        career.prepareManagement()
        return career
    }

    private func url(_ id: UUID, _ suffix: String) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension(suffix)
    }
}
