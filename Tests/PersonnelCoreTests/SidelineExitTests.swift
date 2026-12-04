import XCTest
@testable import PersonnelCore

final class SidelineExitTests: XCTestCase {
    func testOnlyAPlayRecordedOnThePerimeterCanEndOutOfBounds() throws {
        let career = Career(seed: 75210)
        var exits = Set<String>(), insideStays = 0
        // A scramble out of bounds is the rarest exit; keep playing past 40 games until each kind appears.
        for (played, fixture) in career.schedule.prefix(200).enumerated() {
            if played >= 40 && exits.count == 3 { break }
            var match = try FootballGame(home: career.clubs[fixture.home], away: career.clubs[fixture.away],
                                         seed: 75_210_000 + UInt64(fixture.id))
            for play in match.finish().events where [.run, .scramble, .completion].contains(play.kind) {
                // A tracked breakaway or a motion sweep records its own sideline finish.
                guard play.runRead?.openStop == nil, play.receiverMotion?.handoff != true else { continue }
                if play.ranOutOfBounds == true {
                    XCTAssertTrue(play.recordedOnPerimeter, "\(play.kind) \(play.yards) yd left the field from inside: \(play.detail)")
                    exits.insert(play.kind.rawValue)
                } else if !play.recordedOnPerimeter {
                    insideStays += 1
                }
            }
        }
        XCTAssertEqual(exits, ["run", "scramble", "completion"])
        XCTAssertGreaterThan(insideStays, 1_000)
    }

    func testThePerimeterComesFromTheTrackLaneOrReceiverAlignmentOnTheRecord() {
        var run = PlayEvent(id: 1, quarter: 1, seconds: 900, offenseID: 0, down: 1, toGo: 10, spot: 25, kind: .run, yards: 6)
        XCTAssertFalse(run.recordedOnPerimeter, "An uncharted run stays inside.")
        var read = RunRead(space: 0.6, zone: true, back: Career(seed: 1).clubs[0].players[0], draw: 0.5)
        read.fitTrack = .inside
        run.runRead = read
        XCTAssertFalse(run.recordedOnPerimeter)
        run.runRead?.fitTrack = .cutback
        XCTAssertFalse(run.recordedOnPerimeter)
        run.runRead?.fitTrack = .outside
        XCTAssertTrue(run.recordedOnPerimeter)

        var catchPlay = run
        catchPlay.kind = .completion
        catchPlay.runRead = nil
        catchPlay.offensiveUnit = Array(100...110)
        for (slot, outside) in [(1, false), (7, true), (8, true), (9, false), (10, false)] {
            catchPlay.targetID = 100 + slot
            XCTAssertEqual(catchPlay.recordedOnPerimeter, outside, "slot \(slot)")
        }
        catchPlay.targetID = nil
        XCTAssertFalse(catchPlay.recordedOnPerimeter)
    }
}
