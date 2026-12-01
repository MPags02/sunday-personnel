import Foundation
import PersonnelCore

let disk = CareerDisk(directory: URL(fileURLWithPath: CommandLine.arguments[1]))
guard let id = try disk.ids().first else { throw CocoaError(.fileReadNoSuchFile) }
let game = try disk.load(id)
let player = Int(CommandLine.arguments[2])!
let expected = CommandLine.arguments.dropFirst(3).compactMap(Int.init)
let found = game.clubs.compactMap { game.wasOnRosterLastSeason(player, club: $0.id) ? $0.id : nil }
precondition(found == expected.sorted(), "Expected \(expected), found \(found)")
print("Player \(player) · known to \(found) · checked \(game.clubs.count) clubs")
