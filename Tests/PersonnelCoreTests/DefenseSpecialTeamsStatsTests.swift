import XCTest
@testable import PersonnelCore

final class DefenseSpecialTeamsStatsTests: XCTestCase {
    func testGameTotalsTraceToNamedDefendersKickersAndReturners() throws {
        let career = Career(seed: 523965)
        var season: [Int: PlayerLine] = [:]
        var observedContact = false, observedPAT = false, observedPuntReturn = false
        var sweepContacts = Set<Bool>()
        let original = [11, 31, 379]
        for (index, seed) in (original + Array(380...420)).enumerated() {
            var engine = try FootballGame(home: career.clubs[0], away: career.clubs[1], seed: UInt64(seed))
            let game = engine.finish()
            for (id, line) in game.players {
                let contacts = game.events.compactMap { play -> (PlayEvent, RunRead.Contact)? in
                    guard play.kind == .run || play.kind == .fumble,
                          let contact = play.runRead?.firstContact ?? play.readOption?.firstContact ?? play.sneak?.firstContact ?? play.receiverMotion?.firstContact,
                          contact.defenderID == id else { return nil }
                    return (play, contact)
                }
                XCTAssertEqual(line.runContacts?.contacts ?? 0, contacts.count)
                for (play, contact) in contacts where play.receiverMotion?.handoff == true {
                    sweepContacts.insert(contact.escaped)
                }
                let stops = contacts.filter { play, contact in
                    let forcedByFirst = play.runRead?.openStop?.forcedOut == true && play.runRead?.openStop?.defenderID == contact.defenderID
                    return play.kind == .run && play.points == 0 && (play.ranOutOfBounds != true || forcedByFirst)
                        && play.readOption?.slid != true && !contact.escaped
                }
                XCTAssertEqual(line.runContacts?.stops ?? 0, stops.count)
                observedContact = observedContact || !contacts.isEmpty
                let picks = game.events.filter { $0.kind == .interception && $0.defenderID == id }
                let defended = game.events.filter { $0.kind == .incompletion && $0.pass?.breakupByID == id }
                // A rusher who tipped a ball a teammate intercepted defended that pass too.
                let tipped = game.events.filter { $0.kind == .interception && $0.pass?.lineDeflection?.batterID == id && $0.defenderID != id }
                if let pd = line.passesDefended { XCTAssertEqual(pd, picks.count + defended.count + tipped.count) }
                XCTAssertEqual(LeaderStat.defensiveInterceptions.count(line), Double(picks.count))
                let tries = game.events.filter { $0.extraPointKickerID == id }
                let returnedPicks = picks.filter { $0.returnerID == id }
                XCTAssertEqual(line.returnBreakdown?.interceptions.attempts ?? 0, returnedPicks.count)
                XCTAssertEqual(line.returnBreakdown?.interceptions.yards ?? 0, returnedPicks.reduce(0) { $0 + ($1.returnYards ?? 0) })
                observedPAT = observedPAT || !tries.isEmpty
                XCTAssertEqual(line.kickScoring?.extraPointAttempts ?? 0, tries.count)
                XCTAssertEqual(line.kickScoring?.extraPoints ?? 0, tries.filter { $0.points == 7 }.count)
                let fieldGoals = game.events.filter { $0.carrierID == id && $0.kind == .fieldGoal }
                XCTAssertEqual(line.kickScoring?.longestFieldGoal, fieldGoals.map { 117 - $0.spot }.max())
                for (kind, returns) in [(PlayKind.kickoff, line.returnBreakdown?.kickoffs), (.punt, line.returnBreakdown?.punts)] {
                    let plays = game.events.filter { $0.returnerID == id && $0.kind == kind }
                    XCTAssertEqual(returns?.attempts ?? 0, plays.count)
                    XCTAssertEqual(returns?.yards ?? 0, plays.reduce(0) { $0 + ($1.returnYards ?? 0) })
                    XCTAssertEqual(returns?.touchdowns ?? 0, plays.filter { $0.points >= 6 }.count)
                    if kind == .punt && !plays.isEmpty { observedPuntReturn = true }
                }
                season[id, default: PlayerLine()].add(line)
            }
            if index + 1 >= original.count && sweepContacts.count == 2 { break }
        }
        XCTAssertTrue(observedContact && observedPAT && observedPuntReturn)
        XCTAssertEqual(sweepContacts, [false, true])
        let kicker = try XCTUnwrap(season.values.first { $0.fieldGoalAttempts > 0 && ($0.kickScoring?.extraPointAttempts ?? 0) > 0 })
        XCTAssertTrue(kicker.defenseOrSpecialTeamsHeadline(at: .k)?.contains("XP") == true)
        let linebacker = try XCTUnwrap(season.values.first { ($0.runContacts?.contacts ?? 0) > 0 })
        XCTAssertTrue(linebacker.defenseOrSpecialTeamsHeadline(at: .lb)?.contains("first-contact stops") == true)
    }

    func testLegacyTotalsAndPassingInterceptionsCannotSupplyMissingCoverageOrReturnTypes() {
        var legacy = PlayerLine()
        legacy.interceptions = 4
        legacy.takeaways = 2
        legacy.snaps = 50
        legacy.returns = 1
        legacy.returnYards = 22
        XCTAssertNil(legacy.passesDefended)
        XCTAssertEqual(legacy.defenseOrSpecialTeamsHeadline(at: .cb), "2 takeaways")
        XCTAssertEqual(legacy.specialTeamsReturnSummary, "All returns · 1 for 22 yd")
        XCTAssertEqual(LeaderStat.defensiveInterceptions.count(legacy), 0)
        XCTAssertEqual(LeaderStat.kickReturnYards.count(legacy), 0)
        var mixedReturns = legacy
        mixedReturns.returns = 4
        mixedReturns.returnYards = 94
        mixedReturns.returnTD = 2
        var categories = ReturnBreakdown()
        categories.kickoffs = ReturnLine(attempts: 1, yards: 18, touchdowns: 0)
        categories.interceptions = ReturnLine(attempts: 1, yards: 33, touchdowns: 1)
        mixedReturns.returnBreakdown = categories
        XCTAssertEqual(mixedReturns.specialTeamsReturnSummary, "Kick returns · 1 for 18 yd · 2 earlier returns unclassified · 43 yd · 1 TD")
        var modern = PlayerLine()
        modern.coverageCharted = true
        modern.snaps = 6
        XCTAssertEqual(modern.defenseOrSpecialTeamsHeadline(at: .s), "0 INT · 0 PD")
        legacy.add(modern)
        XCTAssertNil(legacy.passesDefended)
        modern.interceptionsMade = 1
        modern.passBreakups = 2
        XCTAssertEqual(modern.defenseOrSpecialTeamsHeadline(at: .cb), "1 INT · 3 PD")
        legacy.add(modern)
        XCTAssertNil(legacy.passesDefended)
        XCTAssertEqual(legacy.defenseOrSpecialTeamsHeadline(at: .cb), "1 charted INT · 2 charted breakups")
        XCTAssertNil(PlayerLine().defenseOrSpecialTeamsHeadline(at: .k))
    }
}
