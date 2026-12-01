import Foundation

@testable import PersonnelCore

struct SavedWeek: Decodable {
  let week: Int
  let fixture: Fixture
  let seed: UInt64
  let home, away: GameClub
  let alternatives: [Athlete]
  let game: GameRecord
}
struct Totals: Encodable {
  var games = 0, teamPoints = 0, opposition = 0
  var punts = 0, gross = 0, net = 0, starting = 0, inside = 0, out = 0, touchbacks = 0, returned = 0
  mutating func add(_ punt: PlayEvent) {
    guard let pos = punt.puntFieldPosition else { return }
    punts += 1
    gross += punt.yards
    net += pos.netYards
    starting += pos.receivingSpot
    if pos.receivingSpot < 20 { inside += 1 }
    if punt.puntChart?.placement?.outOfBounds == true { out += 1 }
    if punt.puntChart?.muff == nil && punt.spot + punt.yards >= 100 { touchbacks += 1 }
    if punt.returnerID != nil && punt.puntFairCatch == nil && punt.puntChart?.muff == nil {
      returned += 1
    }
  }
}
struct Pair: Encodable {
  let week, player: Int
  var original = [String: Totals](), replacement = [String: Totals]()
  var firstOnly = 0, secondOnly = 0, neither = 0
}
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let samples = Int(CommandLine.arguments[2])!
let actual = 2953

let club = 29
var result: [Pair] = []
let fixtures = try JSONDecoder().decode([SavedWeek].self, from: Data(contentsOf: input))
for f in fixtures {
  let w = f.week
  let roster = f.alternatives
  let offense = f.home.id == club ? f.home : f.away
  let opponent = f.home.id == club ? f.away : f.home
  guard let ix = offense.players.firstIndex(where: { $0.id == actual }),
    offense.players[ix].weeksOut == 0
  else { continue }
  let real = f.game.events.filter {
    $0.kind == .punt && $0.offenseID == club && $0.carrierID == actual
  }
  for id in [1553, 3_027_091, 153] {
    guard let p = roster.first(where: { $0.id == id }), p.weeksOut == 0,
      !opponent.players.contains(where: { $0.id == id })
    else { continue }
    var team = offense
    team.players[ix] = p
    var pair = Pair(week: w, player: id)
    for (j, e) in real.enumerated() {
      guard let chart = e.puntChart else { continue }
      for i in 0..<samples {
        let seed = UInt64(33_000_000 + w * 1_000_000 + j * 1000 + i)
        func punt(_ team: GameClub, _ who: Int) throws -> PlayEvent? {
          var game = try FootballGame(
            home: team, away: opponent, seed: seed, regulationQuarter: e.quarter,
            seconds: e.seconds, homeDriveAt: e.spot, homeTimeouts: 3,
            homeDeficit: chart.receivingScore - chart.kickingScore, homeDown: e.down,
            yardsToGo: e.toGo)
          guard let play = game.advance(), play.kind == .punt, play.carrierID == who else {
            return nil
          }
          return play
        }
        let first = try punt(offense, actual)
        let second = try punt(team, id)
        if let first, let second {
          let group = e.spot < 45 ? "longField" : "shortField"
          pair.original[group, default: Totals()].add(first)
          pair.replacement[group, default: Totals()].add(second)
        } else if first != nil {
          pair.firstOnly += 1
        } else if second != nil {
          pair.secondOnly += 1
        } else {
          pair.neither += 1
        }
      }
    }
    result.append(pair)
  }
}
try JSONEncoder().encode(result).write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
