import XCTest
@testable import PersonnelCore

final class ReserveTests: XCTestCase {
    func testRecoveryFollowsACutPlayerThroughWaiversFreeAgencyAndThePracticeSquad() throws {
        var game = Career(seed: 733)
        let user = game.openings[0]
        try game.acceptJob(user)
        game.market?.phase = .camp
        let rival = try XCTUnwrap(game.clubs.first { club in
            club.id != user && club.players.contains { $0.age <= 25 && $0.grade < 65 }
        })
        let index = try XCTUnwrap(rival.players.firstIndex { $0.age <= 25 && $0.grade < 65 })
        let id = rival.players[index].id
        game.clubs[rival.id].players[index].weeksOut = 4
        let follow = MedicalFollowUp(position: rival.players[index].position, otherStarters: nil, adjustment: 0)
        game.injuriesByPlayer = [id: [.init(year: game.year + 1, week: 1, club: rival.id, expectedWeeks: 4, preseason: true, followUp: follow)]]
        try game.release(id, from: rival.id)
        try game.playPreseason()
        XCTAssertEqual(game.market?.reserves?.waivers.first { $0.id == id }?.athlete.weeksOut, 3)
        game.settleWaivers()
        try game.playPreseason()
        XCTAssertEqual(game.market?.freeAgents.first { $0.id == id }?.weeksOut, 2)
        try game.signPracticePlayer(id)
        try game.playPreseason()
        XCTAssertEqual(game.market?.reserves?.practice[user]?.first { $0.id == id }?.weeksOut, 1)
        game.market?.phase = .season
        try game.advanceWeek()
        XCTAssertEqual(game.market?.reserves?.practice[user]?.first { $0.id == id }?.weeksOut, 0)
        let cleared = try XCTUnwrap(game.injuriesByPlayer?[id]?.last)
        XCTAssertEqual(cleared.club, rival.id)
        XCTAssertEqual(cleared.followUp?.elapsed, 4)
        XCTAssertEqual(cleared.followUp?.clearance, "After \(game.year) Week 1")
        XCTAssertTrue(cleared.followUp?.cover.isEmpty == true)
        try game.release(try XCTUnwrap(game.clubs[user].players.last).id)
        try game.activateReserve(id)
        XCTAssertEqual(game.clubs[user].players.first { $0.id == id }?.weeksOut, 0)
    }

    func testReserveSalaryCountsAndPlayerReturns() throws {
        var game = Career(seed: 448)
        let user = game.openings[2]
        try game.acceptJob(user)
        let starter = game.clubs[user].depth(at: .wr)[0].id
        let index = try XCTUnwrap(game.clubs[user].players.firstIndex { $0.id == starter })
        game.clubs[user].players[index].weeksOut = 2
        let cap = game.market!.committed(game.clubs[user])
        try game.placeOnIR(starter)
        XCTAssertEqual(game.market!.committed(game.clubs[user]), cap)
        XCTAssertEqual(game.clubs[user].players.count, 52)
        XCTAssertThrowsError(try game.activateReserve(starter))
        try game.advanceWeek(); try game.advanceWeek()
        try game.activateReserve(starter)
        XCTAssertTrue(game.clubs[user].players.contains { $0.id == starter })
        XCTAssertEqual(game.clubs[user].depth(at: .wr).first?.id, starter)
        XCTAssertEqual(game.clubs[user].players.count, 53)
    }

    func testPracticePromotionAndWaiverSettlement() throws {
        var game = Career(seed: 733)
        let user = game.openings[0]
        try game.acceptJob(user)
        let rookie = try XCTUnwrap(game.clubs[user].players.first { $0.age <= 25 })
        let developmental = try XCTUnwrap(game.market!.freeAgents.first { game.considersPracticeJob($0, club: user) })
        try game.release(rookie.id)
        XCTAssertTrue(game.market!.reserves!.waivers.contains { $0.id == rookie.id })
        try game.signPracticePlayer(developmental.id)
        XCTAssertFalse(game.clubs[user].players.contains { $0.id == developmental.id })
        try game.activateReserve(developmental.id)
        try game.advanceWeek()
        XCTAssertFalse(game.market!.reserves!.waivers.contains { $0.id == rookie.id })
        XCTAssertTrue(game.clubs[user].players.contains { $0.id == developmental.id })
    }

    func testRivalSearchesForAnInjuryReplacementWithoutAHumanBid() throws {
        var game = Career(seed: 919)
        let user = game.openings[0]
        try game.acceptJob(user)
        let rival = (user + 1) % 32
        let starter = try XCTUnwrap(game.clubs[rival].depth(at: .k).first)
        let i = try XCTUnwrap(game.clubs[rival].players.firstIndex { $0.id == starter.id })
        game.clubs[rival].players[i].weeksOut = 4
        try game.advanceWeek()
        XCTAssertTrue(game.market?.reserves?.injured[rival]?.contains { $0.id == starter.id } == true)
        XCTAssertTrue(game.clubs[rival].depth(at: .k).contains { $0.id != starter.id && $0.weeksOut == 0 })
        XCTAssertLessThanOrEqual(game.market!.committed(game.clubs[rival]), game.market!.cap)
    }
}
