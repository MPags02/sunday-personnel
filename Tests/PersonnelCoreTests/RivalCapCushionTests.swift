import XCTest
@testable import PersonnelCore

final class RivalCapCushionTests: XCTestCase {
    func testRivalsHoldBackRoomByMandateWhileTheGMDecidesHisOwn() throws {
        var career = Career(seed: 918)
        let user = career.openings[0]
        try career.acceptJob(user)
        while !career.seasonEnded { try career.advanceWeek() }
        try career.openRetention()
        let market = try XCTUnwrap(career.market)
        XCTAssertTrue(market.phase.preparesNextSeason)

        XCTAssertEqual(career.rivalCapCushion(for: career.clubs[user], in: market), 0)
        let rivals = career.clubs.filter { $0.id != user }
        for club in rivals {
            let banked = max(0, 12 - career.offices[club.id].targetWins)
            XCTAssertEqual(career.rivalCapCushion(for: club, in: market), market.cap * (40 + 10 * banked) / 2_000)
        }
        // A title mandate keeps the smallest reserve; a rebuild keeps the largest.
        var contender = career, rebuilder = career
        let rival = try XCTUnwrap(rivals.first)
        contender.offices[rival.id].targetWins = 13
        rebuilder.offices[rival.id].targetWins = 5
        XCTAssertEqual(contender.rivalCapCushion(for: rival, in: market), market.cap / 50)
        XCTAssertGreaterThan(rebuilder.rivalCapCushion(for: rival, in: market), contender.rivalCapCushion(for: rival, in: market))

        // In spring the reserve trims a rival's plans, never the room a deal it agrees must fit, so veterans still sign.
        let position = Position.lb
        XCTAssertEqual(rebuilder.signingRoom(market, club: rival, signing: position),
                       contender.signingRoom(market, club: rival, signing: position))
    }

    func testInSeasonTheReserveOnlyPaysForALostStarter() throws {
        var career = Career(seed: 918)
        let user = career.openings[0]
        try career.acceptJob(user)
        try career.advanceWeek()
        let market = try XCTUnwrap(career.market)
        XCTAssertEqual(market.phase, .season)
        let rival = try XCTUnwrap(career.clubs.first { club in
            club.id != user && Position.allCases.contains { position in
                club.players.filter { $0.position == position && $0.weeksOut == 0 }.count > position.startingJobs(in: club.plan)
            }
        })
        let position = try XCTUnwrap(Position.allCases.first { position in
            rival.players.filter { $0.position == position && $0.weeksOut == 0 }.count > position.startingJobs(in: rival.plan)
        })
        let reserve = career.rivalCapCushion(for: rival, signing: position, in: market)
        XCTAssertGreaterThan(reserve, 0)
        XCTAssertEqual(career.rivalCapCushion(for: rival, in: market), 0, "A club-wide in-season budget keeps no reserve.")

        // Injure every healthy player at the position: the club is short of starters and may spend the reserve.
        var injured = rival
        for index in injured.players.indices where injured.players[index].position == position {
            injured.players[index].weeksOut = 3
        }
        XCTAssertEqual(career.rivalCapCushion(for: injured, signing: position, in: market), 0)
        XCTAssertEqual(career.rivalCapCushion(for: career.clubs[user], signing: position, in: market), 0)

        // The reserve comes out of a depth signing's room, but a minimum deal always fits a club that could pay one.
        var contender = career, rebuilder = career
        contender.offices[rival.id].targetWins = 13
        rebuilder.offices[rival.id].targetWins = 0
        let open = contender.signingRoom(market, club: rival, signing: position)
        let banked = rebuilder.signingRoom(market, club: rival, signing: position)
        let extra = rebuilder.rivalCapCushion(for: rival, signing: position, in: market) - contender.rivalCapCushion(for: rival, signing: position, in: market)
        XCTAssertGreaterThan(extra, 0)
        XCTAssertLessThanOrEqual(banked, open)
        let minimum = LeagueMarket.minimumSalary - LeagueMarket.minimumSalary * (career.week - 1) / 18
        XCTAssertTrue(open - banked == extra || banked == min(open, minimum) || banked >= minimum,
                      "room \(open) with the title reserve, \(banked) with the rebuild reserve")
        XCTAssertEqual(rebuilder.signingRoom(market, club: injured, signing: position),
                       contender.signingRoom(market, club: injured, signing: position), "A lost starter may use the whole reserve.")
    }
}
