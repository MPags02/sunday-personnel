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
struct WeekResult: Encodable {
  let week, opponent, player, officialPunts, officialNet, officialScore, officialAllowed: Int
  let football: Totals
  let spot: [String: Totals]
}
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let samples = Int(CommandLine.arguments[2])!
let actual = 2953

let club = 29
let choices = [2953, 1553, 3_027_091, 153]
var result: [WeekResult] = []
let fixtures = try JSONDecoder().decode([SavedWeek].self, from: Data(contentsOf: input))
for f in fixtures {
  let w = f.week
  let roster = f.alternatives
  let home = f.home.id == club
  let offense = home ? f.home : f.away
  let opponent = home ? f.away : f.home
  guard let ix = offense.players.firstIndex(where: { $0.id == actual }),
    offense.players[ix].weeksOut == 0
  else { continue }
  var replay = try FootballGame(home: f.home, away: f.away, seed: f.seed)
  let original = replay.finish()
  precondition(
    original.homePoints == f.game.homePoints && original.awayPoints == f.game.awayPoints
      && original.events == f.game.events)
  let real = original.events.filter {
    $0.kind == .punt && $0.offenseID == club && $0.carrierID == actual
  }
  let official = original.players[actual]?.punting ?? PuntingLine()
  precondition(official.punts == real.count)
  for id in choices {
    guard let p = roster.first(where: { $0.id == id }), p.weeksOut == 0,
      !opponent.players.contains(where: { $0.id == id })
    else { continue }
    var team = offense
    team.players[ix] = p
    var complete = Totals()
    var origin: [String: Totals] = [:]
    for i in 0..<samples {
      let seed = UInt64(11_000_000 + w * 100_000 + i * 37)
      var match = try FootballGame(
        home: home ? team : opponent, away: home ? opponent : team, seed: seed)
      let game = match.finish()
      complete.games += 1
      complete.teamPoints += home ? game.homePoints : game.awayPoints
      complete.opposition += home ? game.awayPoints : game.homePoints
      for e in game.events where e.kind == .punt && e.offenseID == club { complete.add(e) }
    }
    for (playIndex, e) in real.enumerated() {
      guard let chart = e.puntChart else { continue }
      // Hold the actual spot, down, clock, score margin, opponent and weekly staff plan fixed.
      for i in 0..<(samples * 2) {
        let seed = UInt64(33_000_000 + w * 1_000_000 + playIndex * 1000 + i)
        var play = try FootballGame(
          home: team, away: opponent, seed: seed, regulationQuarter: e.quarter, seconds: e.seconds,
          homeDriveAt: e.spot, homeTimeouts: 3,
          homeDeficit: chart.receivingScore - chart.kickingScore, homeDown: e.down,
          yardsToGo: e.toGo)
        guard let choice = play.advance(), choice.kind == .punt, choice.carrierID == id else {
          continue
        }
        origin[e.spot < 45 ? "longField" : "shortField", default: Totals()].add(choice)
      }
    }
    result.append(
      WeekResult(
        week: w, opponent: opponent.id, player: id, officialPunts: official.punts,
        officialNet: official.net, officialScore: home ? original.homePoints : original.awayPoints,
        officialAllowed: home ? original.awayPoints : original.homePoints, football: complete,
        spot: origin))
  }
}
let output = try JSONEncoder().encode(result)
try output.write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
