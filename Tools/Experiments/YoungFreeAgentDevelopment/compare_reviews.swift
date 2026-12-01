import Foundation
@testable import PersonnelCore

func loadSnapshot(_ path: String) throws -> Career {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    // The two paths start from the same published save, whose identity is preserved on every replay.
    let id = UUID(uuidString: "37C0A4B5-15C2-4D5C-9E4E-78A38A90348C")!
    try FileManager.default.copyItem(at: URL(fileURLWithPath: path),
        to: directory.appendingPathComponent(id.uuidString + ".career"))
    return try CareerDisk(directory: directory).load(id)
}
let original = try loadSnapshot(CommandLine.arguments[1])
var trial = try loadSnapshot(CommandLine.arguments[2])
let notes = trial.quarterbackSigningNotes(for: 3_026_188)
guard notes.count == 1 else { throw NSError(domain: "Missing signed comparison", code: 1) }
print(notes[0])
trial.market?.quarterbackSigningComparisons = nil
let checks = [
    ("all regular-season schedules", original.schedule == trial.schedule),
    ("every club roster, ranked player, coach plan and record", original.clubs == trial.clubs),
    ("league market, all money and signings", original.market == trial.market),
    ("full player histories and private development", original.playerHistory == trial.playerHistory),
    ("regular-season statistics", original.statistics == trial.statistics),
    ("archived weekly player boxes", original.leagueGameSeasons == trial.leagueGameSeasons),
    ("career random state", original.random == trial.random),
    ("entire career", original == trial)
]
for (label, passed) in checks { print("\(passed ? "MATCH" : "DIFF") · \(label)") }
func equal<T: Equatable>(_ a: T, _ b: Any) -> Bool { (b as? T).map { $0 == a } ?? false }
for (a,b) in zip(Mirror(reflecting: original).children, Mirror(reflecting: trial).children) {
    if let value=a.value as? any Equatable, !equal(value,b.value) { print("DIFFERENT FIELD", a.label ?? "(unknown)") }
}
if !checks.allSatisfy(\.1) { exit(1) }
