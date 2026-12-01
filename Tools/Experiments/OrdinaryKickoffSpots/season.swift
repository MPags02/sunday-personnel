import Foundation

@testable import PersonnelCore

struct Opening: Codable {
  let kind: String
  let start: Int
  let scrimmageSnaps: Int
  let td, fg, punt, reached20: Bool
}
struct FixtureAnswer: Codable {
  let fixture, week, away, home, awayPts, homePts, spot: Int
  let kicksWithFollowingDrive: [Opening]
  let openingDrive: Opening?
  let fgAttempts, fg, punts, rushingTD, passingTD, interceptions, turnovers, madePAT: Int
  let normalKicks, returnTouchdowns: Int
}
func rows(_ game: GameRecord, match: Fixture, touchback: Int) -> FixtureAnswer {
  let events = game.events
  var drives = [Opening]()
  var opener: Opening?
  var kicks = 0
  var returnTD = 0
  for i in events.indices where events[i].kind == .kickoff {
    let kick = events[i]
    guard kick.onside == nil, kick.safetyKick == nil else { continue }
    kicks += 1
    if kick.points > 0 {
      returnTD += 1
      continue
    }
    let type =
      kick.returnerID == nil && kick.detail.contains("touchback") ? "touchback" : "returned"
    var snaps = 0
    var rz = false
    var touchdown = false
    var fg = false
    var punt = false
    var first: Int?
    var lastQuarter = kick.quarter
    for p in events.dropFirst(i + 1) {
      guard p.kind != .kickoff && p.offenseID == kick.offenseID else { break }
      if (lastQuarter == 2 && p.quarter == 3) || (lastQuarter == 4 && p.quarter > 4) { break }
      lastQuarter = p.quarter
      if first == nil { first = p.spot }
      if p.spot >= 80 { rz = true }
      if [.completion, .incompletion, .run, .scramble, .kneel, .sack, .interception, .fumble]
        .contains(p.kind)
      {
        snaps += 1
      }
      if p.points >= 6 && p.scoringTeam == kick.offenseID { touchdown = true }
      if p.kind == .fieldGoal { fg = true }
      if p.kind == .punt { punt = true }
      if p.points > 0 || [.punt, .fieldGoal, .missedKick, .interception, .fumble].contains(p.kind) {
        break
      }
    }
    if let first {
      let drive = Opening(
        kind: type, start: first, scrimmageSnaps: snaps, td: touchdown, fg: fg, punt: punt,
        reached20: rz)
      drives.append(drive)
      if i == 0 { opener = drive }
    }
  }
  let p = Array(game.players.values)
  return FixtureAnswer(
    fixture: match.id, week: match.week, away: match.away, home: match.home,
    awayPts: game.awayPoints, homePts: game.homePoints, spot: touchback,
    kicksWithFollowingDrive: drives, openingDrive: opener,
    fgAttempts: p.reduce(0) { $0 + $1.fieldGoalAttempts }, fg: p.reduce(0) { $0 + $1.fieldGoals },
    punts: p.reduce(0) { $0 + ($1.punting?.punts ?? 0) }, rushingTD: p.reduce(0) { $0 + $1.rushTD },
    passingTD: p.reduce(0) { $0 + $1.passTD },
    interceptions: p.reduce(0) { $0 + $1.interceptions },
    turnovers: p.reduce(0) { $0 + $1.takeaways },
    madePAT: p.reduce(0) { $0 + ($1.kickScoring?.extraPoints ?? 0) },
    normalKicks: kicks, returnTouchdowns: returnTD)
}

let seed = UInt64(CommandLine.arguments[1])!
let dest = URL(fileURLWithPath: CommandLine.arguments[2])
var league = Career(seed: seed)
try league.acceptJob(league.openings[0])
var stats = [FixtureAnswer]()
for week in 1...18 {
  // Replay exactly the real game-day squads and fixture seeds. Reconcile every original score after advancing the authoritative career.
  var w = league
  w.settleWaivers()
  let pending = w.openingPracticeRecruitment ? try w.fillRivalPracticeSquads() : []
  let vacant = try w.prepareRivalRosters()
  if week.isMultiple(of: 2) && week <= 9 { w.runTradeDesk() }
  if vacant || w.dueForUpgradeReview || w.market?.offers.isEmpty == false {
    try w.resolveMarketRound(settlingWaivers: false)
  }
  try w.finishPracticeInvitations(pending)
  if week == 9 { w.reviewRivalQuarterbackRooms() }
  w.market?.recordTrainingWeek(year: w.year, clubs: w.clubs)
  w.recordInstructionWeek()
  var expected = [(Int, Int, Int)]()
  for fixture in w.schedule where fixture.week == week && !fixture.played {
    let home = w.weeklyPlan(for: fixture.home, against: fixture.away).team
    let away = w.weeklyPlan(for: fixture.away, against: fixture.home).team
    let gameSeed = w.random.next()
    for spot in [25, 30, 35] {
      var trial = try FootballGame(home: home, away: away, seed: gameSeed)
      trial.ordinaryKickTouchbackSpot = spot
      let record = trial.finish()
      if spot == 25 { expected.append((fixture.id, record.homePoints, record.awayPoints)) }
      stats.append(rows(record, match: fixture, touchback: spot))
    }
  }
  try league.advanceWeek()
  for (id, h, a) in expected {
    let actual = league.schedule.first { $0.id == id }!
    precondition(
      actual.homeScore == h && actual.awayScore == a,
      "Mismatched week " + String(week) + " fixture " + String(id))
  }
}
precondition(stats.count == 3 * 272)
try JSONEncoder().encode(stats).write(to: dest, options: .atomic)
print("seed", seed, "Matched 272 actual scores, 544 alternative results.")
