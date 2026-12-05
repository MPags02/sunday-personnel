import Foundation

struct ExpectedHoldout: Codable {
    let headlineID: String
    let playerName: String
    let clubName: String
    let period: String
}

enum FixtureError: Error {
    case missingRivalHoldout
    case importChangedHoldout
}

let id = UUID(uuidString: "5D0E0010-0000-4000-8000-000000000387")!
var career = Career(seed: 387, id: id)
let user = career.openings[0]
try career.acceptJob(user)
career.week = 23
career.market?.phase = .camp
career.history = [SeasonFinish(year: career.year, champion: 1, runnerUp: 2, standings: Standings.table(career.schedule))]
try career.completeCampRoster(for: user)

guard var market = career.market else { throw FixtureError.missingRivalHoldout }
market.newsYear = career.year + 1
market.newsWeek = 0
let contract = try Deal(annual: 750, years: 3, guaranteed: 0, shape: .even)
var starter = PlayerLine()
starter.snaps = 950
for club in career.clubs {
    for player in club.players {
        market.contracts[player.id] = contract
        market.extensions[player.id] = nil
        market.lastSeason[player.id] = starter
    }
}
career.market = market
career.openCampHoldouts()

guard let headline = career.leagueFeed.first(where: { $0.kind == .holdout && $0.clubID != user }),
      let clubID = headline.clubID, let playerID = headline.playerID,
      let player = career.clubs[clubID].players.first(where: { $0.id == playerID }),
      career.isHoldingOut(playerID) else { throw FixtureError.missingRivalHoldout }

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
defer { try? FileManager.default.removeItem(at: scratch) }
let original = CareerDisk(directory: scratch.appendingPathComponent("original"))
try original.save(career)
let saved = try Data(contentsOf: original.directory.appendingPathComponent(id.uuidString).appendingPathExtension("career"))
let imported = CareerDisk(directory: scratch.appendingPathComponent("imported"))
_ = try imported.install(imported.previewImport(saved))
let (reopened, _) = try imported.resume(id)
guard reopened.leagueFeed.contains(headline), reopened.isHoldingOut(playerID) else {
    throw FixtureError.importChangedHoldout
}
let expected = ExpectedHoldout(headlineID: headline.id, playerName: player.name,
                               clubName: career.clubs[clubID].name, period: headline.period)
try saved.write(to: output.appendingPathComponent("camp-holdout-387.career"))
try JSONEncoder().encode(expected).write(to: output.appendingPathComponent("camp-holdout-387.json"))
print("\(expected.period) · \(expected.playerName) · \(expected.clubName)")
