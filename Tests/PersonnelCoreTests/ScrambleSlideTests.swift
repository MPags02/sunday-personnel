import XCTest
@testable import PersonnelCore

final class ScrambleSlideTests: XCTestCase {
    func testClearingTheFirstDefenderPreservesTheOpenRunway() throws {
        let clubs = Career(seed: 72251).clubs
        let qb = try XCTUnwrap(clubs[22].depth(at: .qb).first)
        let cover = try XCTUnwrap(clubs[15].depth(at: .lb).first)
        let look = PassMatchup(quarterback: qb, receiver: clubs[22].depth(at: .wr)[0], outlet: clubs[22].depth(at: .rb)[0],
                               protection: 70, rush: 75, coverage: 70, attack: .spread, shell: .quarters)
        let path = QuarterbackEscape(interiorFirst: true, edge: 3.9, inside: 2.0, extra: .infinity, pressure: 2.0,
                                     matchup: look, firstRusher: nil)
        let situation = ScrambleSituation(down: 1, distance: 10, mustKeepGoing: false)
        var cleared = 0, avoided = 0, hit = 0
        for seed in UInt64(0)..<600 {
            var priorContact: Int?, contact: Int?
            let prior = path.gain(qb: qb, cover: cover, safety: nil, shell: .quarters, distanceToGoal: 70, seed: seed) { priorContact = $0 }
            let run = path.gain(qb: qb, cover: cover, safety: nil, shell: .quarters, distanceToGoal: 70, situation: situation, seed: seed) { contact = $0 }
            if priorContact == nil {
                cleared += 1; XCTAssertFalse(run.slid); XCTAssertEqual(run.yards, prior.yards)
            } else if run.slid {
                avoided += 1; XCTAssertEqual(run.yards, prior.yards - 1); XCTAssertNil(contact)
            } else {
                hit += 1; XCTAssertEqual(contact, cover.id); XCTAssertEqual(run.yards, prior.yards)
            }
        }
        XCTAssertGreaterThan(cleared, 0); XCTAssertGreaterThan(avoided, 0); XCTAssertGreaterThan(hit, 0)
    }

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
        var guest = defender
        guest.id = -1
        let practice = ScrambleSituation(down: 1, distance: 5, mustKeepGoing: false)
        let safeSpots = (0..<128).compactMap { practice.slideSpot(before: 8, goal: 50, quarterback: quarterback, defender: guest, seed: UInt64($0)) }
        XCTAssertEqual(Set(safeSpots), [7])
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
                XCTAssertTrue(restored.pass?.pressured == true || restored.pass?.ranFromCleanPocket == true)
                XCTAssertEqual(restored.carrierID, restored.passerID)
                XCTAssertEqual(restored.firstDown, restored.yards >= restored.toGo)
                let finish = restored.pass?.ranFromCleanPocket == true ? "Clean-pocket scramble" : "QB scramble"
                let distance = "\(abs(restored.yards)) " + (abs(restored.yards) == 1 ? "yard" : "yards")
                let call = play.pass?.screen.map { " · " + $0.rawValue.lowercased() } ?? ""
                XCTAssertEqual(restored.film(name: career.filmNameLookup()).result, "\(finish) · \(distance) · slide" + call)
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
