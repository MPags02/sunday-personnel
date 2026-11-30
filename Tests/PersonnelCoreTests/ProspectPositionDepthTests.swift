import XCTest
@testable import PersonnelCore

final class ProspectPositionDepthTests: XCTestCase {
    func testProspectNamesTheActualStarterAndShowsContractControlAfterAManualDepthChange() throws {
        var career = Career(seed: 92_867)
        try career.acceptJob(career.openings[0])
        var club = career.clubs[try XCTUnwrap(career.userClub)]
        var market = try XCTUnwrap(career.market)
        let qbs = club.depth(at: .qb)
        let backup = try XCTUnwrap(qbs.dropFirst().first)
        club.move(backup.id, to: 0)
        for quarterback in qbs {
            market.contracts[quarterback.id] = try Deal(annual: 1_500, years: 1, guaranteed: 750, shape: .even)
            market.extensions[quarterback.id] = nil
        }
        market.extensions[backup.id] = try Deal(annual: 2_000, years: 2, guaranteed: 1_000, shape: .even)
        var supply = DraftSupply()
        supply.total = 4
        supply.early = 1
        let room = ProspectPositionDepth(position: .qb, club: club, market: market, supply: supply)
        XCTAssertEqual(room.title, "QB depth · " + backup.name)
        XCTAssertTrue(room.details.contains("QB1 · \(backup.name), age \(backup.age)"))
        XCTAssertTrue(room.details.contains("1 of \(qbs.count) active signed beyond this season"))
        XCTAssertTrue(room.details.contains("Draft supply · 4 available · 1 in public top 96"))
    }

    func testProspectShowsBothActiveGuardsAndAVacantRoom() throws {
        var career = Career(seed: 92_867)
        try career.acceptJob(career.openings[0])
        var club = career.clubs[try XCTUnwrap(career.userClub)]
        let market = try XCTUnwrap(career.market)
        let guards = club.depth(at: .og)
        XCTAssertGreaterThanOrEqual(guards.count, 2)
        let room = ProspectPositionDepth(position: .og, club: club, market: market, supply: DraftSupply())
        XCTAssertEqual(room.title, "OG depth · \(guards.count) active")
        XCTAssertTrue(room.details.contains("OG1 · " + guards[0].name))
        XCTAssertTrue(room.details.contains("OG2 · " + guards[1].name))
        club.players.removeAll { $0.position == .og }
        let empty = ProspectPositionDepth(position: .og, club: club, market: market, supply: DraftSupply())
        XCTAssertEqual(empty.title, "OG depth · No active player")
        XCTAssertEqual(empty.details, "Draft supply · " + DraftSupply().summary)
    }
}
