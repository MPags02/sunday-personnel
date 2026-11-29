import XCTest
@testable import PersonnelCore

final class CareerPlayerFileTests: XCTestCase {
    func testFiledRoleComparedWithChartedWorkForDraftedAndUndraftedPlayers() throws {
        var game = Career(seed: 523965)
        try game.acceptJob(22)
        var runner = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .rb })
        var line = PlayerLine()
        var duties = ProAssignments()
        duties.carries = 20
        line.film = FilmCounts()
        line.film?.assignments = duties
        runner.boardRole = "Zone runner"
        XCTAssertEqual(runner.filedBoardRole, "Our board role · Zone runner")
        XCTAssertEqual(runner.professionalRoleSample(in: line), "Zone runner · 0/20 charted carries in wide zone")
        runner.selectionProjection = DraftRoleProjection(year: 2027, low: 54, high: 68, role: "Zone runner")
        runner.boardRole = "Power runner"
        XCTAssertNil(runner.filedBoardRole)
        line.film?.assignments?.wideZone = 17
        XCTAssertEqual(runner.professionalRoleSample(in: line), "Zone runner · 17/20 charted carries in wide zone")
        line.film?.assignments?.blocks = 2
        XCTAssertNil(runner.professionalRoleSample(in: line))
        line.film = nil
        line.rushes = 20
        XCTAssertNil(runner.professionalRoleSample(in: line))

        var receiver = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .wr })
        receiver.boardRole = "Field stretcher"
        var depth = ReceivingDepth()
        depth.record(airYards: 20, caught: false)
        depth.record(airYards: 19, caught: true)
        line.film = FilmCounts()
        line.film?.receivingDepth = depth
        line.targets = 5
        XCTAssertEqual(receiver.professionalRoleSample(in: line), "Field stretcher · 1/2 charted targets at 20+ air yards")
    }

    func testDirectoryKeepsOrdinaryPlayersAndUnknownLastClub() throws {
        var game = Career(seed: 523965)
        let first = try XCTUnwrap(game.clubs[1].players.first)
        let second = try XCTUnwrap(game.clubs[0].players.first)
        game.retirees = [RetiredPlayer(athlete: first, clubID: 1, year: 2027),
                         RetiredPlayer(athlete: second, clubID: -1, year: 2028)]
        let directory = game.retirementDirectory
        XCTAssertEqual(directory.map(\.id), [second.id, first.id])
        XCTAssertEqual(game.retirementClub(directory[0]), "Club unrecorded")
        XCTAssertEqual(game.retirementClub(directory[1]), game.clubs[1].name)
    }
}
