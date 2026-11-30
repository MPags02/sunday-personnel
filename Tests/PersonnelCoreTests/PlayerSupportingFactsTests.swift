import XCTest
@testable import PersonnelCore

final class PlayerSupportingFactsTests: XCTestCase {
    func testQBAndReceiversKeepSupportingEvidenceWithoutRepeatingTheHeadline() {
        var qb = PlayerLine()
        qb.snaps = 47
        qb.attempts = 16; qb.completions = 10; qb.passYards = 92; qb.passTD = 1; qb.sacksTaken = 3
        qb.rushes = 4; qb.rushYards = 19; qb.rushTD = 1
        var film = FilmCounts()
        film.deepLooks = 6; film.deepAttempts = 2; film.pressuredDropbacks = 5
        qb.film = film
        XCTAssertTrue(qb.headline(at: .qb).contains("10/16 comp/att"))
        XCTAssertEqual(qb.supportingFacts(at: .qb), ["47 snaps", "4 carries · 19 rush yd",
                                                      "Downfield looks / throws · 6/2", "5 pressured dropbacks"])
        var receiver = PlayerLine()
        receiver.snaps = 47; receiver.specialSnaps = 33
        receiver.targets = 5; receiver.catches = 3; receiver.receivingYards = 71; receiver.receivingTD = 1
        film = FilmCounts(); film.firstReads = 7; film.wonWindow = 4; film.catchableTargets = 4; film.drops = 1
        receiver.film = film
        let facts = receiver.supportingFacts(at: .wr)
        XCTAssertEqual(facts, ["14 offense · 33 special teams snaps", "Catches/targets · 5 targets uncharted",
                               "Open on first read · 4/7", "4 catchable targets · 1 drop"])
        XCTAssertTrue(receiver.headline(at: .wr).contains("3/5 rec/tgt"))
        receiver.rushes = 1; receiver.rushYards = 10; receiver.rushTD = 1
        XCTAssertTrue(receiver.headline(at: .wr).contains("2 scrimmage TD"))
        XCTAssertTrue(receiver.supportingFacts(at: .wr).contains("1 rush TD · 1 rec TD"))
        receiver.attempts = 1
        let trickPlay = receiver.supportingFacts(at: .wr)
        XCTAssertTrue(trickPlay.contains { $0.contains("0/1 comp/att") })
        XCTAssertEqual(trickPlay.filter { $0.contains("rush TD") }.count, 1)

    }

    func testProtectionCoverageAndMixedSpecialTeamsRemainLegible() {
        var blocker = PlayerLine()
        blocker.snaps = 17; blocker.specialSnaps = 3
        var film = FilmCounts()
        film.passBlocks = 7; film.pressuresAllowed = 2
        var sample = SackProtection()
        sample.record(sack: true); sample.record(sack: false)
        film.sackProtection = sample
        let compare = PressureReference(deep: true, helped: false, manPressure: true, pressured: true, lane: .edge)
        film.blockingReference = compare
        blocker.film = film
        XCTAssertTrue(blocker.headline(at: .ot).contains("5 uncharted"))
        let protection = blocker.supportingFacts(at: .ot)
        XCTAssertEqual(protection.count, 2)
        XCTAssertEqual(protection[0], "14 offense · 3 special teams snaps")
        XCTAssertTrue(protection[1].contains("2 pressures allowed on 7 charted pass blocks"))
        XCTAssertTrue(protection[1].contains("comparable"))
        XCTAssertTrue(protection[1].contains("Earlier blocks chart first pressure only"))
        var back = PlayerLine()
        back.snaps = 21; back.specialSnaps = 4; back.coverageCharted = true
        back.passBreakups = 2; back.interceptionsMade = 1; back.takeaways = 2; back.defensiveSacks = 1; back.pressures = 2
        back.returns = 4; back.returnYards = 62
        var split = ReturnBreakdown()
        split.kickoffs = ReturnLine(attempts: 1, yards: 25, touchdowns: 0)
        split.punts = ReturnLine(attempts: 1, yards: 4, touchdowns: 0)
        split.interceptions = ReturnLine(attempts: 1, yards: 12, touchdowns: 0)
        back.returnBreakdown = split
        let details = back.supportingFacts(at: .cb)
        XCTAssertTrue(back.headline(at: .cb).contains("1 INT · 3 PD"))
        for fact in ["2 pressures", "2 pass breakups", "1 fumble recovery", "Interception returns · 1 for 12 yd"] {
            XCTAssertTrue(details.contains(fact), fact)
        }
        XCTAssertTrue(details.contains { $0.contains("Kick returns · 1 for 25 yd") && $0.contains("Punt returns · 1 for 4 yd") && $0.contains("unclassified") })
        XCTAssertFalse(details.contains { $0.contains("defensive INT") || $0.contains("1 sack") })
    }

    func testSnapOnlyAndReturnSpecialistHeadlinesAreNotRepeated() {
        var line = PlayerLine()
        line.snaps = 7; line.specialSnaps = 7
        XCTAssertEqual(line.headline(at: .wr), "0 offense · 7 special teams snaps")
        XCTAssertTrue(line.supportingFacts(at: .wr).isEmpty)
        line.returns = 1; line.returnYards = 18
        XCTAssertEqual(line.headline(at: .wr), "All returns · 1 for 18 yd")
        XCTAssertEqual(line.supportingFacts(at: .wr), ["0 offense · 7 special teams snaps"])
        line.puntStops = 1
        XCTAssertTrue(line.supportingFacts(at: nil).contains("1 punt coverage stop under 10 yards"))
    }
}
