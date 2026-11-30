import XCTest
@testable import PersonnelCore

final class QuarterbackCompetitionTests: XCTestCase {
    private func camp() throws -> (Career, Int, [Int]) {
        var game = Career(seed: 713)
        try game.acceptJob(game.openings[0])
        let club = 3
        let order = game.clubs[club].depth(at: .qb).map(\.id)
        for index in game.clubs[club].players.indices where game.clubs[club].players[index].position == .qb {
            var player = game.clubs[club].players[index]
            let waitsForWindow = player.id == order[0]
            player.skills = Skills(power: 78, speed: 68, technique: 78, awareness: 75, hands: 65, stamina: 85)
            player.style = Tendencies(vertical: 0.65, risk: waitsForWindow ? 0.98 : 0.02, patience: waitsForWindow ? 0.95 : 0.05)
            if player.id == order[1] { player.weeksOut = 3 }
            game.clubs[club].players[index] = player
        }
        return (game, club, order)
    }

    func testRivalsCompareHealthyPassersOnTheSameScriptAndPreserveOtherAssignments() throws {
        let (original, club, order) = try camp()
        var game = original
        let practice = game.passingEnvironment(for: club)
        let incumbent = try XCTUnwrap(practice.startingProjection())
        let challenger = try XCTUnwrap(practice.rosterProjection(for: order[2]))
        XCTAssertNil(practice.rosterProjection(for: order[1]))
        XCTAssertGreaterThan(challenger.turnoverAdjustedPracticeYards - incumbent.turnoverAdjustedPracticeYards, 0.75)
        XCTAssertLessThan(challenger.pickRate, incumbent.pickRate)
        let otherPositions = game.clubs[club].players.filter { $0.position != .qb }
        let closed = OpeningDepthDecision(year: game.year, starter: order[0], reserve: order[2], detail: "Prior QB decision", basis: .role)
        let unrelated = OpeningDepthDecision(year: game.year, starter: otherPositions[0].id, reserve: otherPositions[1].id,
                                             detail: "Other camp position", basis: .preseason)
        game.openingDepthReports = [club: [closed, unrelated]]
        game.finishRivalQuarterbackCompetitions()
        XCTAssertEqual(game.clubs[club].depth(at: .qb).map(\.id), [order[2], order[1], order[0]])
        XCTAssertEqual(game.clubs[club].players.filter { $0.position != .qb }, otherPositions)
        let decisions = try XCTUnwrap(game.openingDepthReports?[club])
        XCTAssertEqual(decisions.count, 2)
        XCTAssertEqual(decisions.last, unrelated)
        XCTAssertEqual(decisions.first?.basis, .practice)
        XCTAssertEqual(decisions.first?.starter, order[2])
        XCTAssertEqual(decisions.first?.reserve, order[0])
        XCTAssertTrue(decisions.first?.detail.contains(challenger.campComparison(with: incumbent)) == true)
        let starter = try XCTUnwrap(game.clubs[club].depth(at: .qb).first)
        let context = ["Role", "Contract"]
        XCTAssertEqual(game.openingDepthFile(for: starter, club: club, with: context).first, decisions.first?.detail)
        game.week = 2
        XCTAssertNil(game.openingWeekQuarterbackDecision(for: starter, club: club))
        XCTAssertEqual(Array(game.openingDepthFile(for: starter, club: club, with: context).prefix(2)), context)
    }

    func testGMOrderAndCompetitionWithoutAHealthyReceivingUnitStayAsSet() throws {
        let (original, club, order) = try camp()
        var gm = original
        gm.userClub = club
        gm.finishRivalQuarterbackCompetitions()
        XCTAssertEqual(gm.clubs[club].depth(at: .qb).map(\.id), order)
        XCTAssertNil(gm.openingDepthReports?[club])
        var depleted = original
        for index in depleted.clubs[club].players.indices where depleted.clubs[club].players[index].position == .wr {
            depleted.clubs[club].players[index].weeksOut = 2
        }
        XCTAssertEqual(depleted.passingEnvironment(for: club).callCount, 0)
        depleted.finishRivalQuarterbackCompetitions()
        XCTAssertEqual(depleted.clubs[club].depth(at: .qb).map(\.id), order)
        XCTAssertNil(depleted.openingDepthReports?[club])
    }
}
