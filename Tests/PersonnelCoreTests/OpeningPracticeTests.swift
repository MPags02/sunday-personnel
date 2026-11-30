import Foundation
import XCTest
@testable import PersonnelCore

final class OpeningPracticeTests: XCTestCase {
    private func skills(_ grade: Double) -> Skills {
        Skills(power: grade, speed: grade, technique: grade, awareness: grade, hands: grade, stamina: grade)
    }

    private func opening(at position: Position) throws -> (Career, Athlete, Int, Int) {
        var game = Career(seed: 6_026)
        let user = game.openings[0]
        try game.acceptJob(user)
        let practice = try XCTUnwrap(game.clubs.first { $0.id != user }?.id)
        let buyer = try XCTUnwrap(game.clubs.first { $0.id != user && $0.id != practice }?.id)
        var player = try XCTUnwrap(game.market?.freeAgents.first { $0.position == position })
        player.age = 23
        player.weeksOut = 0
        player.skills = skills(63)
        game.draftArchive = [:]
        game.market?.freeAgents = [player]
        for team in game.clubs {
            for index in team.players.indices where team.players[index].position == position {
                game.clubs[team.id].players[index].skills = skills(85)
            }
            for p in team.players {
                game.market?.contracts[p.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
            }
            game.market?.dead[team.id] = team.id == user || team.id == practice || team.id == buyer ? [] : [215_250]
        }
        return (game, player, practice, buyer)
    }

    func testOpeningStarterBidsComeBeforePracticeAndTheNextInviteStillGetsHisSpot() throws {
        var (game, target, practice, buyer) = try opening(at: .dt)
        for index in game.clubs[buyer].players.indices where game.clubs[buyer].players[index].position == .dt {
            game.clubs[buyer].players[index].skills = skills(43)
        }
        var other = target
        other.id += 1_000_000
        other.skills = skills(41)
        game.market?.freeAgents.append(other)
        let user = try XCTUnwrap(game.userClub), order = game.clubs[user].players.map(\.id)
        let before = game
        XCTAssertTrue(game.practiceRecruitment(for: user).waiting.contains(target.id))
        XCTAssertThrowsError(try game.signPracticePlayer(target.id)) { XCTAssertEqual($0 as? DealError, .activeOffer) }
        XCTAssertEqual(game, before)

        // A new or older save can have a manual practice offer but no returning draft class to recruit automatically.
        var inaugural = before
        inaugural.draftArchive = nil
        XCTAssertFalse(inaugural.openingPracticeRecruitment)
        XCTAssertTrue(inaugural.practiceRecruitment(for: user).waiting.contains(target.id))
        XCTAssertThrowsError(try inaugural.signPracticePlayer(target.id)) { XCTAssertEqual($0 as? DealError, .activeOffer) }
        try inaugural.advanceWeek()
        XCTAssertEqual(inaugural.market?.signings?[target.id]?.club, buyer)
        XCTAssertTrue(inaugural.market?.reserves?.practice.values.joined().isEmpty ?? true)

        try game.advanceWeek()
        XCTAssertEqual(game.market?.signings?[target.id]?.club, buyer)
        let squads = game.market?.reserves?.practice ?? [:]
        XCTAssertFalse(squads.values.joined().contains { $0.id == target.id })
        XCTAssertTrue(squads.values.joined().contains { $0.id == other.id })
        XCTAssertEqual(game.market?.contracts[other.id]?.developmentalPay, .practice)
        XCTAssertEqual(game.clubs[user].players.map(\.id), order)
        XCTAssertTrue(game.clubs.allSatisfy { game.market!.committed($0) <= game.market!.cap })
        XCTAssertEqual(squads[practice]?.filter { $0.id == other.id }.count ?? 0, 1)
        let reopened = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(reopened, game)

        var explicit = before
        try explicit.resolveMarketRound()
        let terms = try XCTUnwrap(explicit.market?.contracts[target.id])
        try explicit.advanceWeek()
        let paid = try XCTUnwrap(explicit.market?.contracts[target.id])
        let firstCheck = terms.current / 18
        XCTAssertTrue(paid.matchesSigning(terms))
        XCTAssertEqual(paid.current, terms.current - firstCheck)
        XCTAssertEqual(explicit.market?.activePayroll?.earnedByClub[buyer]?[target.id], firstCheck)
        XCTAssertEqual(explicit.clubs[buyer].players.filter { $0.id == target.id }.count, 1)
        XCTAssertFalse(explicit.market!.reserves!.practice.values.joined().contains { $0.id == target.id })
    }

    func testPracticeInvitationSurvivesADeclinedActiveOffer() throws {
        var (game, target, practice, _) = try opening(at: .qb)
        let user = try XCTUnwrap(game.userClub)
        for index in game.clubs[user].players.indices where game.clubs[user].players[index].position == .qb {
            game.clubs[user].players[index].skills = skills(44)
        }
        let outgoing = try XCTUnwrap(game.clubs[user].depth(at: .qb).last)
        let offer = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        let value = game.evaluation(of: target, for: user, releasing: outgoing.id)
        XCTAssertLessThan(Evaluation.appeal(of: offer, to: target, club: game.clubs[user], value: value), game.market!.acceptanceTarget(for: value))
        try game.makeOffer(to: target.id, deal: offer, releasing: outgoing.id)
        XCTAssertTrue(game.practiceRecruitment(for: user).waiting.contains(target.id))
        try game.advanceWeek()
        XCTAssertNil(game.market?.signings?[target.id])
        XCTAssertTrue(game.market?.reserves?.practice[practice]?.contains { $0.id == target.id } == true)
        XCTAssertEqual(game.market?.contracts[target.id]?.developmentalPay, .practice)
        XCTAssertTrue(game.clubs[user].players.contains { $0.id == outgoing.id })
    }
}
