import XCTest
@testable import PersonnelCore

final class ScrambleSlideTests: XCTestCase {
    func testQuarterbackNeedsRoomAndCanFightForTheMarkerOrClock() throws {
        let club = Career(seed: 72251).clubs[22]
        let quarterback = try XCTUnwrap(club.depth(at: .qb).first)
        let defender = try XCTUnwrap(club.depth(at: .lb).first)
        func spots(_ down: Int, _ needed: Int, _ before: Int, _ goal: Int = 50, clock: Bool = false) -> [Int] {
            let situation = ScrambleSituation(down: down, distance: needed, mustKeepGoing: clock)
            return (0..<256).compactMap {
                situation.slideSpot(before: before, goal: goal, quarterback: quarterback, defender: defender, seed: UInt64($0))
            }
        }
        let converted = spots(3, 6, 8), earlyDown = spots(1, 10, 8), wellShort = spots(3, 12, 8)
        XCTAssertEqual(Set(converted), [7]); XCTAssertGreaterThan(converted.count, earlyDown.count)
        XCTAssertGreaterThan(earlyDown.count, wellShort.count); XCTAssertGreaterThan(wellShort.count, 0)
        XCTAssertTrue(spots(3, 8, 8).isEmpty); XCTAssertTrue(spots(4, 12, 8).isEmpty)
        XCTAssertFalse(spots(4, 6, 8).isEmpty)
        XCTAssertTrue(spots(1, 10, 3).isEmpty); XCTAssertTrue(spots(1, 10, 8, 9).isEmpty)
        XCTAssertTrue(spots(1, 10, 8, clock: true).isEmpty)
    }

    func testActualScrambleSlideIsAnInboundsRushWithoutATackleAfterReload() throws {
        let career = Career(seed: 72251)
        var slides = 0, tackles = 0, sideline = 0
        for fixture in career.schedule.prefix(36) {
            var match = try FootballGame(home: career.clubs[fixture.home], away: career.clubs[fixture.away], seed: UInt64(9256 + fixture.id))
            let book = match.finish()
            for play in book.events where play.kind == .scramble {
                guard play.pass?.scrambleSlide == true else {
                    if play.tackle != nil { tackles += 1 }
                    if play.ranOutOfBounds == true { sideline += 1 }
                    continue
                }
                let restored = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(play))
                XCTAssertEqual(restored, play)
                XCTAssertNil(restored.ranOutOfBounds); XCTAssertNil(restored.tackle); XCTAssertNil(restored.pass?.scrambleTacklerID)
                XCTAssertEqual(restored.points, 0); XCTAssertEqual(restored.rushingType, .scramble)
                XCTAssertTrue(restored.pass?.pressured == true); XCTAssertEqual(restored.carrierID, restored.passerID)
                XCTAssertEqual(restored.firstDown, restored.yards >= restored.toGo)
                XCTAssertEqual(restored.film(name: career.filmNameLookup()).result, "QB scramble · \(restored.yards) yards · slide")
                let id = try XCTUnwrap(play.carrierID)
                let offense = career.clubs[play.offenseID]
                let players = play.offensiveUnit.compactMap { slot in offense.players.first { $0.id == slot } }
                func carrierExposure(_ event: PlayEvent) -> Int {
                    (0..<100).filter { InGameInjury.player(in: players, offense: true, passer: id, play: event, draw: Double($0)/100).id == id }.count
                }
                var old = restored
                old.pass?.scrambleSlide = nil
                XCTAssertGreaterThan(carrierExposure(old), carrierExposure(restored))
                let decodedOld = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(old))
                XCTAssertFalse(decodedOld.film(name: career.filmNameLookup()).result.contains("slide"))
                slides += 1
            }
        }
        XCTAssertGreaterThan(slides, 0); XCTAssertGreaterThan(tackles, 0); XCTAssertGreaterThan(sideline, 0)
    }
}
