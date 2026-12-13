import XCTest
@testable import PersonnelCore

/// Every prospect rating shows a range before the GM scouts it; a visit replaces the public read (#559).
final class PublicSkillRangeTests: XCTestCase {
    func testEveryUnscoutedRatingShowsAWidePublicRangeThatAVisitReplaces() throws {
        for seed: UInt64 in [88_328, 5_117] {
            var game = Career(seed: seed)
            let club = try XCTUnwrap(game.openings.first)
            try game.acceptJob(club)
            let before = game
            let board = try XCTUnwrap(game.draft?.board)
            var widths: [Int] = []
            for prospect in board {
                let scouted = prospect.boardSkillRatings(observer: club)
                let shown = prospect.displayedSkillRatings(observer: club)
                XCTAssertEqual(shown.map(\.id), scouted.map(\.id))
                for (own, rating) in zip(scouted, shown) {
                    let low = try XCTUnwrap(rating.low), high = try XCTUnwrap(rating.high)
                    XCTAssertTrue((25...99).contains(low) && (25...99).contains(high) && low < high)
                    if own.low != nil {
                        // The club's own read is shown as it stands.
                        XCTAssertEqual(rating, own)
                    } else {
                        XCTAssertEqual(rating.publicTape, true)
                        XCTAssertTrue(rating.evidence.hasPrefix("Public tape"))
                        XCTAssertFalse(rating.evidence.contains("\u{2014}"))
                        widths.append(high - low)
                    }
                }
                // The public read is the same for every club and never moves.
                let other = prospect.displayedSkillRatings(observer: (club + 1) % 32).filter { $0.publicTape == true }
                let mine = Dictionary(uniqueKeysWithValues: shown.filter { $0.publicTape == true }.map { ($0.id, $0) })
                for rating in other { if let same = mine[rating.id] { XCTAssertEqual(same.low, rating.low); XCTAssertEqual(same.high, rating.high) } }
            }
            XCTAssertFalse(widths.isEmpty)
            // Wide: the usual public range spans thirty points, clipped only at the ends of the scale.
            XCTAssertGreaterThanOrEqual(widths.sorted()[widths.count / 2], 28)
            // Showing the ranges takes no draw and files nothing.
            XCTAssertEqual(game, before)

            // A workout replaces the public read of what it measures with the staff's own, narrower range.
            let target = try XCTUnwrap(board.first { p in p.boardSkillRatings(observer: club).allSatisfy { $0.low == nil } })
            let publicRead = Dictionary(uniqueKeysWithValues: target.displayedSkillRatings(observer: club).map { ($0.id, $0) })
            try game.scout(target.id, method: .workout)
            let worked = try XCTUnwrap(game.draft?.board.first { $0.id == target.id })
            let after = worked.displayedSkillRatings(observer: club)
            let measured = after.filter { $0.publicTape != true }
            XCTAssertFalse(measured.isEmpty)
            XCTAssertEqual(measured, worked.boardSkillRatings(observer: club).filter { $0.low != nil })
            for rating in measured {
                let was = try XCTUnwrap(publicRead[rating.id])
                guard try XCTUnwrap(was.high) - XCTUnwrap(was.low) == 30 else { continue }
                XCTAssertLessThan(try XCTUnwrap(rating.high) - XCTUnwrap(rating.low), try XCTUnwrap(was.high) - XCTUnwrap(was.low),
                                  "seed \(seed): \(rating.label)")
            }
            // What the workout did not measure keeps its public range.
            for rating in after where rating.publicTape == true {
                XCTAssertEqual(rating.low, publicRead[rating.id]?.low)
                XCTAssertEqual(rating.high, publicRead[rating.id]?.high)
            }
            // The engine's own reads still see nothing where the club has not looked.
            XCTAssertTrue(worked.individualRatings(observer: club).contains { $0.low == nil })
        }
    }

    func testAFiledReportFromAnOlderSaveStillLoadsWithoutThePublicMark() throws {
        let old = #"{"id":1,"label":"Speed","low":60,"high":70,"evidence":"Position workout"}"#
        let rating = try JSONDecoder().decode(ScoutedRating.self, from: Data(old.utf8))
        XCTAssertNil(rating.publicTape)
        XCTAssertEqual(rating.low, 60)
    }
}
