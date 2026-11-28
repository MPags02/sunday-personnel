import Foundation

// Compile this driver against the historical game's sources in the compatibility job.
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let disk = CareerDisk(directory: directory)
var game = Career(seed: 8_821, id: UUID(uuidString: "E7B772DA-375B-4909-A9F2-4603F37F6145")!)
try game.acceptJob(game.openings[1])
game.staffOffice?.secureJob = true
for _ in 1...22 { try game.advanceWeek() }
try disk.save(game)
try game.openRetention()
try disk.save(game)
precondition(game.market?.cap == 265_200)
