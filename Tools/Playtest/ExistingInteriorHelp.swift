import Foundation

@testable import PersonnelCore

struct Fixture: Decodable { let seed: UInt64, week, fixture: Int, home, away: GameClub }
struct Comparison: Codable {
  var games = 0, calls = 0, plans = 0, lostBeforeArrival = 0, missedHands = 0, afterDecision = 0,
    contacts = 0
  var reservedSets = 0, mismatches = 0, unearned = 0, early = 0, firstIdentityChanged = 0,
    chipAndHelp = 0
  var expectedAssignments = 0, recordedAssignments = 0, assignmentsChanged = 0
  var helperBeforePrimary = 0
  var roleExpected = [String: Double](), roleBefore = [String: Int](), roleAfter = [String: Int](),
    roleSets = [String: Int]()
  var passCalls = [String: Int](), support = [String: Int](), roles = [String: Int]()
  var controlPressure = 0, actualPressure = 0, controlSacks = 0, actualSacks = 0, yardsBefore = 0,
    yardsAfter = 0
  var chargedOld = [String: Int](), chargedNew = [String: Int]()
  var delay = [Double](), examples = [String]()
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
  .filter { $0.lastPathComponent.contains("-match-") && $0.pathExtension == "json" }.sorted {
    $0.lastPathComponent < $1.lastPathComponent
  }
var out = Comparison()
for url in files {
  let f = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
  let roster = Dictionary(
    uniqueKeysWithValues: (f.home.players + f.away.players).map { ($0.id, $0) })
  var game = try FootballGame(home: f.home, away: f.away, seed: f.seed)
  var calls = [Int: (PassMatchup, UInt64)]()
  game.observePass = { _, id, match, seed in calls[id] = (match, seed) }
  let book = game.finish()
  out.games += 1
  for e in book.events where e.quarter <= 4 {
    guard let p = e.pass, let (m, seed) = calls[e.id], e.spike != true else { continue }
    let family = m.screen != nil ? "screen" : m.blitz == nil ? "four" : "five"
    out.calls += 1
    out.passCalls[family, default: 0] += 1
    var control = m
    control.lineSupport = nil
    let before = Passing.resolve(control, seed: seed)
    if before.pressured { out.controlPressure += 1 }
    if p.pressured { out.actualPressure += 1 }
    if before.result == .sacked { out.controlSacks += 1 }
    if p.result == .sacked { out.actualSacks += 1 }
    if before.result == .caught { out.yardsBefore += before.yards }
    if p.result == .caught { out.yardsAfter += p.yards }
    guard let plan = m.lineSupport, let lane = m.interiorRush else {
      if p.interiorSupport != nil || abs(p.pressureTime - before.pressureTime) > 0.0000001 {
        out.mismatches += 1
      }
      continue
    }
    out.plans += 1
    let role = plan.primary.blocker.position.rawValue
    let helped = e.extraBlocker == true && m.blitz?.helperPicksUp != true
    let reference = PressureReference(
      deep: p.lookedDeep, helped: helped, manPressure: e.coverage == .press,
      pressured: false, lane: .interior, helpLane: m.frontHelpLane)
    out.roleSets[role, default: 0] += 1
    out.roleExpected[role, default: 0] += reference.expected
    if before.pressured && before.rushLane == .interior && before.blitz?.arrivedFirst != true {
      out.roleBefore[role, default: 0] += 1
    }
    if p.pressured && p.rushLane == .interior && p.blitz?.arrivedFirst != true {
      out.roleAfter[role, default: 0] += 1
    }
    if let front = m.rushPersonnel {
      let leftEdge = front.edge.id == e.defensiveUnit[3]
      var expected = [
        front.edge.id: e.offensiveUnit[leftEdge ? 2 : 6],
        plan.primary.rusher.id: plan.primary.blocker.id,
      ]
      if let blitz = m.blitz, let blocker = blitz.blocker { expected[blitz.rusher.id] = blocker.id }
      var actual = [Int: Int]()
      if let blocker = e.blockerID, let rusher = e.rusherID { actual[rusher] = blocker }
      if let other = p.otherRush { actual[other.rusherID] = other.blockerID }
      if let blitz = p.blitz {
        if let moved = blitz.displaced {
          actual[moved.rusherID] = moved.blockerID
        } else if let b = blitz.blockerID {
          actual[blitz.rusherID] = b
        }
      }
      out.expectedAssignments += expected.count
      out.recordedAssignments += actual.count
      if actual != expected { out.assignmentsChanged += 1 }
    }
    var random = RandomSource(seed: seed)
    _ = random.unit()
    let duration = Passing.rushEngagement(
      protection: lane.protection, rush: lane.rush, draw: random.unit())
    let cleared = plan.primaryContact + duration
    let touch = plan.engage(duration: duration, seed: seed)
    if plan.helpArrival >= cleared {
      out.lostBeforeArrival += 1
    } else if touch == nil {
      out.missedHands += 1
    } else if touch!.fact.arrival > p.decisionTime {
      out.afterDecision += 1
    }
    if before.sackTiming == .beforeFirstRelease {
      let slot =
        before.blitz?.arrivedFirst == true
        ? "blitz" : before.rushLane == .interior ? plan.primary.blocker.position.rawValue : "OT"
      out.chargedOld[slot, default: 0] += 1
    }
    if p.sackTiming == .beforeFirstRelease {
      let slot =
        p.blitz?.arrivedFirst == true
        ? "blitz" : p.rushLane == .interior ? plan.primary.blocker.position.rawValue : "OT"
      out.chargedNew[slot, default: 0] += 1
    }
    guard let fact = p.interiorSupport else { continue }
    out.contacts += 1
    if fact.arrival < plan.primaryContact { out.helperBeforePrimary += 1 }
    if fact != touch?.fact || fact.arrival >= cleared || fact.arrival > p.decisionTime
      || p.screen != nil
    {
      out.unearned += 1
    }
    if e.sackAllowedBy == fact.helperID { out.unearned += 1 }
    out.support[family, default: 0] += 1
    out.roles[
      "\(roster[fact.helperID]!.position.rawValue) helps \(roster[fact.blockerID]!.position.rawValue)",
      default: 0] += 1
    let originalDuelWasPresent =
      (e.blockerID == fact.blockerID && e.rusherID == fact.rusherID)
      || (p.otherRush?.blockerID == fact.blockerID && p.otherRush?.rusherID == fact.rusherID)
      || (p.blitz?.displaced?.blockerID == fact.blockerID
        && p.blitz?.displaced?.rusherID == fact.rusherID)
    if !originalDuelWasPresent { out.mismatches += 1 }
    if e.offensiveUnit.contains(fact.oppositeGuardID)
      && e.defensiveUnit.contains(fact.oppositeRusherID)
    {
      out.reservedSets += 1
    }
    if p.pickup?.madeContact == true && p.pickup?.opponentID == fact.rusherID {
      out.chipAndHelp += 1
    }
    let shift = p.pressureTime - before.pressureTime
    if shift > 0.0000001 {
      out.early += 1
      out.delay.append(shift)
    }
    if before.rushLane != p.rushLane { out.firstIdentityChanged += 1 }
    if before.result == .sacked && p.result != .sacked && out.examples.count < 10 {
      out.examples.append(
        "Week \(f.week), fixture \(f.fixture), Q\(e.quarter) \(e.seconds)s, play \(e.id), \(m.quarterback.name), \(roster[fact.helperID]!.name) helped \(roster[fact.blockerID]!.name) vs \(roster[fact.rusherID]!.name) at \(fact.arrival)s; \(roster[fact.oppositeGuardID]!.name) held assignment vs \(roster[fact.oppositeRusherID]!.name). Sack to \(p.result.rawValue) on seed \(seed)."
      )
    }
  }
}
out.delay.sort()
if !out.delay.isEmpty {
  out.delay = [
    out.delay[out.delay.count / 4], out.delay[out.delay.count / 2],
    out.delay[3 * out.delay.count / 4],
  ]
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
print(String(decoding: try encoder.encode(out), as: UTF8.self))
