import Foundation

public struct CareerDisk {
    public let directory: URL
    public init(directory: URL) { self.directory = directory }

    public func ids() throws -> [UUID] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return [] }
        let files = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let saves = files.filter { ["career", "backup"].contains($0.pathExtension) }
        return Set(saves.compactMap { UUID(uuidString: $0.deletingPathExtension().lastPathComponent) })
            .sorted { $0.uuidString < $1.uuidString }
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
