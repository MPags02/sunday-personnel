import XCTest
@testable import PersonnelCore

final class DefensiveInterferenceSpotTests: XCTestCase {
    func testDeepInterferenceAwardsTheChartedDepthAndTheNextFirstDown() throws {
        // The published referee awarded 19 yards for this 33-yard target.
        var game = try fixture(career: 39067, fixture: 93)
        let penalty = try play(111, in: &game)
        XCTAssertEqual(penalty.offenseID, 31)
        XCTAssertEqual(penalty.spot, 59)
        XCTAssertEqual(penalty.kind, .defensivePenalty)
        XCTAssertEqual(penalty.yards, 33)
        XCTAssertTrue(penalty.firstDown)
        XCTAssertNil(penalty.pass)
        XCTAssertNil(penalty.passerID)
        XCTAssertEqual(BoxStat.passing.contribution(penalty, for: 31), nil)

        let next = try XCTUnwrap(game.advance())
        XCTAssertEqual(next.offenseID, 31)
        XCTAssertEqual(next.spot, 92)
        XCTAssertEqual(next.down, 1)
        XCTAssertEqual(next.toGo, 8)
    }

    func testEndZoneInterferencePlacesTheBallAtTheOne() throws {
        var game = try fixture(career: 39067, fixture: 15)
        let penalty = try play(11, in: &game)
        XCTAssertEqual(penalty.offenseID, 31)
        XCTAssertEqual(penalty.spot, 91)
        XCTAssertEqual(penalty.kind, .defensivePenalty)
        XCTAssertEqual(penalty.yards, 8)
        XCTAssertTrue(penalty.firstDown)
        XCTAssertTrue(penalty.detail.hasPrefix("Pass interference on "))
    }

    func testALineTipKeepsTheIncompletionAndTheDefendersBreakup() throws {
        var game = try fixture(career: 39067, fixture: 195)
        let snap = try play(67, in: &game)
        XCTAssertEqual(snap.spot, 24)
        XCTAssertEqual(snap.kind, .incompletion)
        XCTAssertEqual(snap.pass?.lineDeflection?.batterID, 734)
        XCTAssertEqual(snap.pass?.breakupByID, 734)
        XCTAssertEqual(snap.pass?.breakupContact, .line)
        XCTAssertEqual(BoxStat.passesDefended.contribution(snap, for: 7), 1)
        XCTAssertFalse(snap.firstDown)
    }

    func testShortTargetsKeepTheirOriginalIncompletePasses() throws {
        var behind = try fixture(career: 39067, fixture: 56)
        let behindLine = try play(64, in: &behind)
        XCTAssertEqual(behindLine.kind, .incompletion)
        XCTAssertEqual(behindLine.pass?.targetAirYards, -1)
        XCTAssertFalse(behindLine.firstDown)

        var ahead = try fixture(career: 64513, fixture: 102)
        let oneYardPast = try play(70, in: &ahead)
        XCTAssertEqual(oneYardPast.kind, .incompletion)
        XCTAssertEqual(oneYardPast.pass?.targetAirYards, 1)
        XCTAssertFalse(oneYardPast.firstDown)
    }

    private func fixture(career seed: UInt64, fixture id: Int) throws -> FootballGame {
        let career = Career(seed: seed)
        let fixture = try XCTUnwrap(career.schedule.first { $0.id == id })
        return try FootballGame(home: career.clubs[fixture.home], away: career.clubs[fixture.away],
                                seed: seed * 1_000 + UInt64(id), roof: StadiumRoof.of(club: fixture.home))
    }

    private func play(_ id: Int, in game: inout FootballGame) throws -> PlayEvent {
        while let play = game.advance() {
            if play.id == id { return play }
        }
        return try XCTUnwrap(nil as PlayEvent?, "The game ended before play \(id).")
    }
}
