import XCTest
@testable import PersonnelCore

final class GoalLineScrambleTests: XCTestCase {
    func testHeldOutletAndAnOccupiedSafetyChangeWhoCanReachTheLane() throws {
        let league = Career(seed: 72251)
        let offense = league.clubs[22], defense = league.clubs[15]
        let qb = try XCTUnwrap(offense.depth(at: .qb).first)
        let end = try XCTUnwrap(offense.depth(at: .te).first)
        let receiver = try XCTUnwrap(offense.depth(at: .wr).first)
        let cover = try XCTUnwrap(defense.depth(at: .lb).first)
        let corner = try XCTUnwrap(defense.depth(at: .cb).first)
        let safety = try XCTUnwrap(defense.depth(at: .s).first)
        var look = PassMatchup(quarterback: qb, receiver: receiver, outlet: end, protection: 75,
                               rush: 70, coverage: 75, attack: .protected, shell: .quarters,
                               yardsToGoal: 5, holdsOutlet: true)
        look.duties = CoverageDuties(short: corner, deep: corner, outlet: cover)
        look.scrambleSide = ScrambleCoverageSide(receiverIDs: [], safetyID: safety.id, backfieldID: end.id)
        var released = look
        released.holdsOutlet = false
        released.outletAlignment = .outside
        released.outlet.id = -101
        var bracketed = look
        bracketed.bracket = ReceiverBracket(receiver: receiver, safety: safety, cushion: 10, insideOffset: 3)
        var shallowCushionFits = look
        shallowCushionFits.yardsToGoal = 11
        var openField = look
        openField.yardsToGoal = 32

        func pursuit(_ source: PassMatchup, _ seed: UInt64) -> GoalLineScramblePursuit? {
            GoalLineScramblePursuit(matchup: source, lane: .interior, qbDepth: 5.5, firstRead: corner,
                                    firstDeep: false, cover: cover, safety: safety, seed: seed)
        }
        var withHeldBack = 0, coveringOutside = 0, arrivingSafeties = 0
        for seed in 0..<128 {
            let pull = UInt64(seed)
            if let spot = pursuit(look, pull)?.underneath {
                XCTAssertTrue((1..<look.yardsToGoal).contains(spot))
                withHeldBack += 1
            }
            if pursuit(released, pull)?.underneath != nil { coveringOutside += 1 }
            if pursuit(look, pull)?.high != nil { arrivingSafeties += 1 }
            XCTAssertNil(pursuit(bracketed, pull)?.high)
            XCTAssertNil(pursuit(shallowCushionFits, pull)?.underneath)
            XCTAssertNil(pursuit(openField, pull))
        }
        XCTAssertGreaterThan(withHeldBack, coveringOutside)
        XCTAssertGreaterThan(arrivingSafeties, 0)
        XCTAssertLessThan(arrivingSafeties, 128)
    }

    func testGoalLineFinishesStayOnTheRecordedRunAndRoundTrip() throws {
        var pressureStops = 0, cleanStops = 0, stillScores = 0, unchanged = 0
        var slides = 0, namedTackles = 0
        calendars: for calendar in [616121, 72251, 19842, 40417, 88903, 53129, 30307, 61949, 12763, 47221, 31337, 27182, 14142, 17320, 22360, 26457] {
            let league = Career(seed: UInt64(calendar))
            for fixture in league.schedule {
                var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                            seed: UInt64(calendar * 1000 + fixture.id))
                var calls = [Int:(PassMatchup,UInt64)]()
                game.observePass = { _, id, look, seed in calls[id] = (look,seed) }
                let book = game.finish()
                for event in book.events {
                    guard let run = event.pass, run.result == .scrambled, let (look,seed) = calls[event.id] else { continue }
                    let replay = Passing.resolve(look, seed: seed)
                    var original = look
                    original.scrambleSide = nil
                    let former = Passing.resolve(original, seed: seed)
                    XCTAssertEqual(replay.result, former.result)
                    XCTAssertEqual(replay.actionTime, former.actionTime)
                    XCTAssertEqual(replay.scrambleLane, former.scrambleLane)
                    XCTAssertEqual(replay.pressured, former.pressured)
                    if look.yardsToGoal >= 18 {
                        XCTAssertEqual(replay, former)
                        unchanged += 1
                    } else if former.yards == look.yardsToGoal && replay.yards < look.yardsToGoal {
                        XCTAssertEqual(event.yards, replay.yards)
                        XCTAssertEqual(event.points, 0)
                        let filed = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(event))
                        XCTAssertEqual(filed, event)
                        if filed.pass?.scrambleSlide == true {
                            XCTAssertNil(filed.tackle)
                            XCTAssertNotEqual(filed.ranOutOfBounds, true)
                            slides += 1
                        } else if let finisher = filed.tackle {
                            XCTAssertTrue(filed.defensiveUnit.contains(finisher.playerID))
                            namedTackles += 1
                        }
                        if replay.pressured { pressureStops += 1 } else { cleanStops += 1 }
                    } else if replay.yards == look.yardsToGoal {
                        XCTAssertNil(event.tackle)
                        stillScores += 1
                    }
                }
                if pressureStops > 0, cleanStops > 0, stillScores > 0, namedTackles > 0, slides > 0, unchanged > 100 { break calendars }
            }
        }
        XCTAssertGreaterThan(pressureStops, 0)
        XCTAssertGreaterThan(cleanStops, 0)
        XCTAssertGreaterThan(stillScores, 0)
        XCTAssertGreaterThan(unchanged, 100)
        XCTAssertGreaterThan(namedTackles, 0)
        XCTAssertGreaterThan(slides, 0)
    }
}
