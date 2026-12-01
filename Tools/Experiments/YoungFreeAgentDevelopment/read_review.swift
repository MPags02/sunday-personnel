import Foundation
@testable import PersonnelCore

let disk = CareerDisk(directory: URL(fileURLWithPath: CommandLine.arguments[1]))
let career = try disk.load(try disk.ids()[0])
let id = Int(CommandLine.arguments[2])!
let position: Position = [3_026_164, 3_026_188].contains(id) ? .qb : .wr
struct Evidence: Codable {
    let year, club, snaps, attempts, targets: Int
    let employerView, outsideView: [String]
}
let reports = career.priorSeasons(id).compactMap { season -> Evidence? in
    guard let review = season.development, season.year >= 2030 else { return nil }
    let outside = review.observations(at: position, observer: review.club == 0 ? 1 : 0)
    precondition(outside.isEmpty)
    return Evidence(year: season.year, club: review.club, snaps: season.line.snaps,
                    attempts: season.line.attempts, targets: season.line.targets,
                    employerView: review.observations(at: position, observer: review.club),
                    outsideView: outside)
}
print(String(decoding: try JSONEncoder().encode(reports), as: UTF8.self))
