import XCTest
@testable import PersonnelCore

final class QuarterbackCompetitionTests: XCTestCase {
    private func camp(club: Int = 3, seed: UInt64 = 713) throws -> (Career, Int, [Int]) {
        var game = Career(seed: seed)
        try game.acceptJob(game.openings[0])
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

    private func closeCompetition(promotion: Bool) throws -> (Career, Int, [Int]) {
        // Risk shifts rather than sets how often a passer throws into coverage (#357), so the margin between a
        // bold incumbent and a careful challenger is narrower; search more leagues for each side of it.
        for seed in UInt64(713)...724 {
            for club in [2, 3, 8, 18, 4, 7, 19, 20, 21, 24, 27, 28] {
                let (game, _, order) = try camp(club: club, seed: seed)
                guard game.userClub != club, order.count >= 3 else { continue }
                let lab = game.passingEnvironment(for: club)
                guard let starter = lab.startingProjection(), let challenger = lab.rosterProjection(for: order[2]),
                      challenger.pickRate < starter.pickRate else { continue }
                let edge = challenger.turnoverAdjustedPracticeYards - starter.turnoverAdjustedPracticeYards
                if edge > 0 && (promotion ? edge > 0.75 : edge < 0.75) { return (game, club, order) }
            }
        }
        return try XCTUnwrap(nil, "Could not locate the required side of the camp margin in the matched practices.")
    }

    func testRivalsCompareHealthyPassersOnTheSameScriptAndPreserveOtherAssignments() throws {
        let (original, club, order) = try closeCompetition(promotion: true)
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
        XCTAssertEqual(game.openingDepthFile(for: starter, club: club, with: context).first, decisions.first.map(game.openingDepthNote))
        game.week = 2
        XCTAssertNil(game.openingWeekQuarterbackDecision(for: starter, club: club))
        XCTAssertEqual(Array(game.openingDepthFile(for: starter, club: club, with: context).prefix(2)), context)
    }

    func testSmallPracticeAdvantagePreservesAnIncumbent() throws {
        let (original, club, order) = try closeCompetition(promotion: false)
        var game = original
        let practice = game.passingEnvironment(for: club)
        let starter = try XCTUnwrap(practice.startingProjection())
        let challenger = try XCTUnwrap(practice.rosterProjection(for: order[2]))
        let edge = challenger.turnoverAdjustedPracticeYards - starter.turnoverAdjustedPracticeYards
        XCTAssertGreaterThan(edge, 0)
        XCTAssertLessThan(edge, 0.75)
        game.finishRivalQuarterbackCompetitions()
        XCTAssertEqual(game.clubs[club].players.map(\.id), original.clubs[club].players.map(\.id))
        XCTAssertNil(game.openingDepthReports?[club])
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
