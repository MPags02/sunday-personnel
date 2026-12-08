import CryptoKit
import Foundation

enum SplitTrace {
    static var calls = 0
    static var elapsed: UInt64 = 0

    static func measure<T>(_ work: () -> T) -> T {
        let started = DispatchTime.now().uptimeNanoseconds
        defer {
            calls += 1
            elapsed += DispatchTime.now().uptimeNanoseconds - started
        }
        return work()
    }
}

struct Sample: Encodable {
    let saveMs: Double
    let splitMs: Double
}

struct Result: Encodable {
    let film, playoff, retirees: Int
    let samples: [Sample]
    let original, edited: String
}

func vault(_ bytes: Data) throws -> Data {
    let plist = try PropertyListSerialization.propertyList(from: bytes, format: nil)
    guard let fields = plist as? [String: Any], fields["version"] as? Int == 8,
          let dynasty = fields["dynasty"] as? [String: Any], let data = dynasty["vault"] as? Data else {
        throw CocoaError(.fileReadCorruptFile)
    }
    return data
}

func digest(_ bytes: Data) -> String {
    SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
}

func run(fixture: URL, directory: URL) throws -> Result {
    let disk = CareerDisk(directory: directory)
    let compressed = try Data(contentsOf: fixture)
    let bytes = try (compressed as NSData).decompressed(using: .lzma) as Data
    let imported = try autoreleasepool { try disk.install(disk.previewImport(bytes)) }
    try autoreleasepool { try disk.save(imported) }
    var game = try autoreleasepool { try disk.resume(imported.id).career }
    guard let club = game.userClub else { fatalError("Missing active GM") }
    let primary = directory.appendingPathComponent(game.id.uuidString).appendingPathExtension("career")
    let backup = primary.deletingPathExtension().appendingPathExtension("backup")
    var previous = try Data(contentsOf: primary)
    let original = try vault(previous)
    let film = game.filmArchive?.prefix { $0.year < game.year }.count ?? 0
    let playoff = game.otherPlayoffBooks?.prefix { $0.year < game.year }.count ?? 0
    let retirees = game.retirees?.prefix { $0.year < game.year }.count ?? 0
    precondition(film > 0, "The checkpoint must have historical film")
    var samples: [Sample] = []
    for turn in 0..<8 {
        game.clubs[club].plan.aggression = turn.isMultiple(of: 2) ? 0.25 : 0.75
        SplitTrace.calls = 0
        SplitTrace.elapsed = 0
        let start = DispatchTime.now().uptimeNanoseconds
        try autoreleasepool { try disk.save(game) }
        let saveMs = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        let splitMs = Double(SplitTrace.elapsed) / 1e6
        precondition(SplitTrace.calls == 1, "Warm save rebuilt its archive")
        let saved = try Data(contentsOf: primary)
        let recovered = try Data(contentsOf: backup)
        let savedVault = try vault(saved)
        precondition(recovered == previous && savedVault == original)
        previous = saved
        samples.append(.init(saveMs: saveMs, splitMs: splitMs))
    }
    let reopened = try autoreleasepool { try CareerDisk(directory: directory).load(game.id) }
    precondition(reopened == game)
    game.filmArchive?[0].reviewNote = "Updated a past game after a warm save."
    SplitTrace.calls = 0
    try autoreleasepool { try disk.save(game) }
    precondition(SplitTrace.calls == 2, "An edited historical entry did not rebuild the archive")
    let edited = try vault(Data(contentsOf: primary))
    let recovered = try Data(contentsOf: backup)
    let restored = try autoreleasepool { try CareerDisk(directory: directory).load(game.id) }
    precondition(edited != original && recovered == previous && restored == game)
    return Result(film: film, playoff: playoff, retirees: retirees, samples: samples,
                  original: digest(original), edited: digest(edited))
}

let arguments = CommandLine.arguments
precondition(arguments.count == 4)
let result = try run(fixture: URL(fileURLWithPath: arguments[1]),
                     directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
try JSONEncoder().encode(result).write(to: URL(fileURLWithPath: arguments[3]))
