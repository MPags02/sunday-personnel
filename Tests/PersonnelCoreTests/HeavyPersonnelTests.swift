import XCTest
@testable import PersonnelCore

/// #420: 13 personnel (a third tight end on the wing) and 22 personnel (two tight ends and two backs).
final class HeavyPersonnelTests: XCTestCase {
    private func clubWithThreeEnds(_ career: Career) throws -> GameClub {
        let found = career.clubs.first { (club: GameClub) -> Bool in
            let ends = club.depth(at: .te).filter { $0.weeksOut == 0 }
            let backs = club.depth(at: .rb).filter { $0.weeksOut == 0 }
            return ends.count >= 3 && backs.count >= 3
        }
        return try XCTUnwrap(found)
    }

    func testThirteenAndTwentyTwoTakeTheDepthChartsEndsAndKeepOneReceiver() throws {
        var club = try clubWithThreeEnds(Career(seed: 64511))
        club.plan.gmLineup = true
        let roster = try AvailableRoster(club)
        let ends = club.depth(at: .te).filter { $0.weeksOut == 0 }

        let thirteen = roster.offensiveUnit(twoEnds: true, wear: [:], wing: true)
        XCTAssertEqual(thirteen.count, 11)
        XCTAssertEqual(Set(thirteen.map(\.id)).count, 11)
        XCTAssertEqual(thirteen.filter { $0.position == .wr }.map(\.id), [thirteen[7].id])
        XCTAssertEqual([thirteen[9].id, thirteen[10].id, thirteen[8].id], ends.prefix(3).map(\.id),
                       "The GM's ends line up in his depth chart's order, the third on the wing.")

        let twentyTwo = roster.offensiveUnit(twoEnds: true, wear: [:], secondBack: true, wing: true)
        XCTAssertEqual(Set(twentyTwo.map(\.id)).count, 11)
        XCTAssertEqual([twentyTwo[9].id, twentyTwo[8].id], ends.prefix(2).map(\.id))
        XCTAssertEqual(twentyTwo[10].position, .rb)
        XCTAssertNotEqual(twentyTwo[10].id, twentyTwo[1].id)
        XCTAssertEqual(twentyTwo.filter { $0.position == .wr }.count, 1)

        let personnel = ScrimmagePersonnel.offense(heavy: true, secondBack: true, wing: true, nickel: false)
        XCTAssertEqual(personnel.offenseSlots[8], .te)
        XCTAssertEqual(personnel.offenseSlots[10], .rb)
        XCTAssertEqual(personnel.leadBackSlot, 10)
        XCTAssertNil(ScrimmagePersonnel.offense(heavy: true, secondBack: false, wing: true, nickel: false).leadBackSlot)
        XCTAssertNil(ScrimmagePersonnel.offense(heavy: true, secondBack: true, wing: false, nickel: false).secondBack,
                     "Without the wing a second back cannot join two tight ends.")
    }

    func testHeavierGroupsLeanToShortYardageAndLateLeadsAndToTheRun() throws {
        let career = Career(seed: 64511)
        var plan = career.clubs[0].plan
        plan.offense = .protected
        func rates(down: Int = 1, distance: Int = 10, quarter: Int = 1, seconds: Int = 700, margin: Int = 0, spot: Int = 40,
                   ends: Double = 1, lead: Double = 1) -> (threeEnds: Double, twoBacks: Double) {
            plan.heavyGroupRates(quarter: quarter, seconds: seconds, margin: margin, down: down, distance: distance,
                                 spot: spot, thirdEndFit: ends, leadFit: lead)
        }
        let usual = rates()
        for heavier in [rates(distance: 1), rates(spot: 97), rates(quarter: 4, seconds: 200, margin: 4)] {
            XCTAssertGreaterThan(heavier.threeEnds, usual.threeEnds)
            XCTAssertGreaterThan(heavier.twoBacks, usual.twoBacks)
        }
        XCTAssertLessThan(rates(down: 3, distance: 8).threeEnds, usual.threeEnds)
        XCTAssertEqual(rates(ends: 0).threeEnds, 0)
        XCTAssertEqual(rates(lead: 0).twoBacks, 0)

        let roster = try AvailableRoster(try clubWithThreeEnds(career))
        plan.offense = .spread
        let tells = roster.personnelTells(plan: plan, carrier: roster.byPosition[.rb]?.first)
        // A third end tells run unless he catches better than the third receiver.
        XCTAssertLessThanOrEqual(try XCTUnwrap(tells[.thirteen]), try XCTUnwrap(tells[.twelve]))
        XCTAssertLessThanOrEqual(try XCTUnwrap(tells[.twentyTwo]), try XCTUnwrap(tells[.twelve]))
        let shares: [PersonnelGroupCall: Double] = [.eleven: 0.5, .twelve: 0.4, .thirteen: 0.07, .twentyTwo: 0.03]
        func pass(_ group: PersonnelGroupCall) -> Double { plan.personnelPassRate(0.5, group: group, shares: shares, tells: tells) }
        XCTAssertLessThanOrEqual(pass(.thirteen), pass(.twelve))
        XCTAssertLessThanOrEqual(pass(.twentyTwo), pass(.twelve))
        XCTAssertLessThanOrEqual(pass(.twelve), pass(.eleven))
        // With the usual tells (each end -0.30, a lead back -0.43) the heavier group always throws less.
        let usualTells: [PersonnelGroupCall: Double] = [.twelve: -0.30, .thirteen: -0.60, .twentyTwo: -0.73]
        let usual12 = plan.personnelPassRate(0.5, group: .twelve, shares: shares, tells: usualTells)
        XCTAssertLessThan(plan.personnelPassRate(0.5, group: .thirteen, shares: shares, tells: usualTells), usual12)
        XCTAssertLessThan(plan.personnelPassRate(0.5, group: .twentyTwo, shares: shares, tells: usualTells),
                          plan.personnelPassRate(0.5, group: .thirteen, shares: shares, tells: usualTells))
        XCTAssertLessThan(usual12, plan.personnelPassRate(0.5, group: .eleven, shares: shares, tells: usualTells))
        XCTAssertEqual(shares.reduce(0) { $0 + $1.value * pass($1.key) }, 0.5, accuracy: 1e-9,
                       "The situation's pass rate holds across the mix.")
    }

    func testAHeavyClubPlaysThirteenAndTwentyTwoAndItsExtraMenBlock() throws {
        let league = Career(seed: 64511)
        var home = try clubWithThreeEnds(league)
        let away = try XCTUnwrap(league.clubs.first { $0.id != home.id })
        home.plan.offense = .protected
        var thirteen = 0, twentyTwo = 0, wingBlocks = 0, leads = 0
        for seed in UInt64(1)...8 {
            var game = try FootballGame(home: home, away: away, seed: seed)
            for play in game.finish().events where play.offenseID == home.id && play.personnel?.wingEnd == true {
                let slots = try XCTUnwrap(play.personnel?.offenseSlots)
                XCTAssertEqual(slots[8], .te)
                XCTAssertEqual(play.offensiveUnit.count, 11)
                let blocks = play.runBlocks ?? []
                if play.personnel?.secondBack == true {
                    twentyTwo += 1
                    XCTAssertEqual(slots[10], .rb)
                    if let lead = blocks.first(where: { $0.kind == .lead }) {
                        leads += 1
                        XCTAssertEqual(lead.blockerID, play.offensiveUnit[10])
                    }
                } else {
                    thirteen += 1
                    if blocks.contains(where: { $0.blockerID == play.offensiveUnit[8] }) { wingBlocks += 1 }
                }
            }
        }
        XCTAssertGreaterThan(thirteen, 15)
        XCTAssertGreaterThan(twentyTwo, 4)
        XCTAssertGreaterThan(wingBlocks, 3)
        XCTAssertGreaterThan(leads, 1)
    }

    func testOlderGamebooksReadTwoTightEndsAsTwelvePersonnel() throws {
        let old = #"{"twoTightEnds":true,"nickel":false}"#
        let personnel = try JSONDecoder().decode(ScrimmagePersonnel.self, from: Data(old.utf8))
        XCTAssertNil(personnel.wingEnd)
        XCTAssertEqual(personnel.offenseSlots[8], .wr)
        XCTAssertEqual(personnel.offenseSlots[10], .te)
        XCTAssertNil(personnel.leadBackSlot)
    }
}
