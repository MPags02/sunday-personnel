import XCTest
@testable import PersonnelCore

/// #420: 21 personnel, a second back in the third receiver's place.
final class SecondBackTests: XCTestCase {
    func testTheSecondBackIsAnotherBackChosenByDepthForTheGMAndByBlockingForRivals() throws {
        let clubs = Career(seed: 64511).clubs
        var club = try XCTUnwrap(clubs.first { $0.depth(at: .rb).filter { $0.weeksOut == 0 }.count >= 3 })
        let rival = try AvailableRoster(club)
        let unit = rival.offensiveUnit(twoEnds: false, wear: [:], secondBack: true)
        XCTAssertEqual(unit[10].position, .rb)
        XCTAssertNotEqual(unit[10].id, unit[1].id)
        XCTAssertEqual(unit.filter { $0.position == .wr }.count, 2)
        XCTAssertEqual(Set(unit.map(\.id)).count, 11)
        let others = (rival.club.depth(at: .rb).filter { $0.weeksOut == 0 }).filter { $0.id != unit[1].id }
        XCTAssertEqual(unit[10].leadBlock, others.map(\.leadBlock).max(), "A rival leads with his best blocking back.")

        club.plan.gmLineup = true
        let gm = try AvailableRoster(club)
        let gmUnit = gm.offensiveUnit(twoEnds: false, wear: [:], secondBack: true)
        let order = club.depth(at: .rb).filter { $0.weeksOut == 0 }.filter { $0.id != gmUnit[1].id }
        XCTAssertEqual(gmUnit[10].id, order.first?.id, "The GM's second back is the next back on his depth chart.")
        XCTAssertEqual(gm.club.players, club.players)
    }

    func testDefensesAnswerTwentyOneAsTheyAnswerTwoTightEnds() throws {
        let clubs = Career(seed: 64511).clubs
        let offense = try AvailableRoster(clubs[0])
        var plan = clubs[1].plan
        plan.nickelRate = 0.6
        let ends = offense.offensiveUnit(twoEnds: true, wear: [:])
        let backs = offense.offensiveUnit(twoEnds: false, wear: [:], secondBack: true)
        let wide = offense.offensiveUnit(twoEnds: false, wear: [:])
        for (down, distance) in [(1, 10), (2, 4), (3, 8)] {
            func rate(_ unit: [Athlete]) -> Double {
                plan.nickelRate(against: unit, quarter: 1, seconds: 760, margin: 0, down: down, distance: distance, spot: 40)
            }
            XCTAssertEqual(rate(backs), rate(ends))
            XCTAssertLessThan(rate(backs), rate(wide))
        }
    }

    func testTheCallerSpreadsTheFieldOnConversionDownsAndLeansOnTheRun() throws {
        var plan = Career(seed: 64511).clubs[0].plan
        plan.offense = .zone
        func rate(down: Int = 1, distance: Int = 10, quarter: Int = 1, seconds: Int = 700, margin: Int = 0, spot: Int = 40,
                  fit: Double = 1) -> Double {
            plan.secondBackRate(quarter: quarter, seconds: seconds, margin: margin, down: down, distance: distance, spot: spot, leadFit: fit)
        }
        XCTAssertGreaterThan(rate(), rate(down: 3, distance: 8))
        XCTAssertGreaterThan(rate(), rate(quarter: 4, seconds: 90, margin: -3))
        XCTAssertGreaterThan(rate(quarter: 4, seconds: 240, margin: 7), rate())
        XCTAssertGreaterThan(rate(fit: 1.6), rate(fit: 0.5))
        XCTAssertEqual(rate(fit: 0), 0)
        plan.offense = .spread
        let spread = rate()
        plan.offense = .zone
        XCTAssertGreaterThan(rate(), spread)

        let roster = try AvailableRoster(Career(seed: 64511).clubs[0])
        let tells = roster.personnelTells(plan: plan, carrier: roster.byPosition[.rb]?.first)
        XCTAssertLessThan(try XCTUnwrap(tells[.twentyOne]), 0, "A lead back tells the defense run.")
        let shares: [PersonnelGroupCall: Double] = [.eleven: 0.8, .twentyOne: 0.2]
        let withBacks = plan.personnelPassRate(0.6, group: .twentyOne, shares: shares, tells: tells)
        let without = plan.personnelPassRate(0.6, group: .eleven, shares: shares, tells: tells)
        XCTAssertLessThan(withBacks, 0.6)
        XCTAssertGreaterThan(without, 0.6)
        XCTAssertEqual(0.2 * withBacks + 0.8 * without, 0.6, accuracy: 1e-9, "The situation's pass rate holds across the mix.")

        // A caller's own lean toward a second back stays with him and averages ordinary across callers.
        let leans = (1...400).map { StaffMember(id: $0, name: "", role: .offense, attack: .zone, defense: .press, teaching: 60,
                                                 adaptation: 60, evaluation: 60, specialty: .rb, callsOffense: true,
                                                 directionalPunts: false).backfieldLean }
        XCTAssertEqual(leans.reduce(0, +) / 400, 1, accuracy: 0.25)
        XCTAssertGreaterThan(leans.filter { $0 > 2.5 }.count, 10, "A few callers build around a second back.")
        plan.backfieldLean = 3
        let fullback = rate()
        plan.backfieldLean = 0.3
        XCTAssertGreaterThan(fullback, rate())
    }

    func testAWideZoneClubUsesTwentyOneAndItsLeadBackBlocksOnRuns() throws {
        let league = Career(seed: 64511)
        var home = league.clubs[2], away = league.clubs[5]
        home.plan.offense = .zone
        var twoBack = 0, leads = 0
        for seed in UInt64(1)...6 {
            var game = try FootballGame(home: home, away: away, seed: seed)
            for play in game.finish().events where play.offenseID == home.id && play.personnel?.secondBack == true {
                twoBack += 1
                XCTAssertEqual(play.personnel?.offenseSlots[10], .rb)
                XCTAssertEqual(play.offensiveUnit.count, 11)
                guard let blocks = play.runBlocks else { continue }
                let lead = blocks.filter { $0.kind == .lead }
                XCTAssertLessThanOrEqual(lead.count, 1)
                if let block = lead.first {
                    leads += 1
                    XCTAssertEqual(block.blockerID, play.offensiveUnit[10])
                    XCTAssertNotEqual(block.blockerID, play.carrierID)
                    XCTAssertTrue(play.defensiveUnit.contains(block.defenderID))
                }
            }
        }
        XCTAssertGreaterThan(twoBack, 20)
        XCTAssertGreaterThan(leads, 5)
    }

    func testOlderGamebooksReadAsElevenOrTwelvePersonnel() throws {
        let old = #"{"twoTightEnds":false,"nickel":true}"#
        let personnel = try JSONDecoder().decode(ScrimmagePersonnel.self, from: Data(old.utf8))
        XCTAssertNil(personnel.secondBack)
        XCTAssertEqual(personnel.offenseSlots[10], .wr)
        XCTAssertFalse(personnel.twoReceivers)
    }
}
