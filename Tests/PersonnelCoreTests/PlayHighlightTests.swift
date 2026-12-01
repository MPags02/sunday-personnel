import XCTest
@testable import PersonnelCore

final class PlayHighlightTests: XCTestCase {
    private func play(_ kind: PlayKind, yards: Int, returned: Int? = nil, points: Int = 0) -> PlayEvent {
        var event = PlayEvent(id: 0, quarter: 1, seconds: 600, offenseID: 0, down: 1, toGo: 10, spot: 30, kind: kind, yards: yards)
        event.returnYards = returned
        event.points = points
        return event
    }

    func testKicksNeedALongReturnWhileScrimmagePlaysKeepTheirCutoff() {
        XCTAssertFalse(play(.punt, yards: 55).isHighlight)
        XCTAssertFalse(play(.punt, yards: 10, returned: 39).isHighlight)
        XCTAssertTrue(play(.punt, yards: 5, returned: 40).isHighlight)
        XCTAssertFalse(play(.kickoff, yards: 39, returned: 39).isHighlight)
        XCTAssertTrue(play(.kickoff, yards: 40, returned: 40).isHighlight)
        XCTAssertTrue(play(.kickoff, yards: 12, returned: 12, points: 6).isHighlight)
        XCTAssertFalse(play(.completion, yards: 19).isHighlight)
        XCTAssertTrue(play(.completion, yards: 20).isHighlight)
        XCTAssertTrue(play(.run, yards: 20).isHighlight)
        XCTAssertTrue(play(.interception, yards: 0).isHighlight)
        XCTAssertTrue(play(.fumble, yards: 0).isHighlight)
    }

    func testFullGamesDropOnlyRoutineKicksAndKeepEveryScoreTurnoverAndOnsideKick() throws {
        var before = 0, after = 0, kicksBefore = 0, kicksAfter = 0, muffs = 0, addedStrips = 0
        for seed: UInt64 in [72431, 918, 31] {
            let league = Career(seed: seed)
            for fixture in league.schedule.prefix(16) {
                var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                             seed: seed &* 1000 &+ UInt64(fixture.id))
                for event in match.finish().events {
                    let old = event.points > 0 || event.yards >= 20 || event.onside != nil || [.fumble, .interception].contains(event.kind)
                    let kick = [.kickoff, .punt].contains(event.kind)
                    if old { before += 1; if kick { kicksBefore += 1 } }
                    if event.isHighlight { after += 1; if kick { kicksAfter += 1 } }
                    if event.points > 0 || event.onside != nil || event.turnoverLostBy != nil { XCTAssertTrue(event.isHighlight) }
                    if event.puntChart?.muff != nil { muffs += 1; XCTAssertTrue(event.isHighlight) }
                    // A lost contact fumble keeps its catch, sack or scramble kind, which the old rule could miss.
                    let strip = event.contactFumble?.lost == true
                    if !kick { XCTAssertEqual(event.isHighlight, old || strip) }
                    if strip && !old { addedStrips += 1 }
                }
            }
        }
        print("Highlights in 48 games: \(before) -> \(after), kicks \(kicksBefore) -> \(kicksAfter), muffs \(muffs), lost strips added \(addedStrips)")
        XCTAssertLessThan(kicksAfter * 5, kicksBefore)
    }
}
