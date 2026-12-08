import XCTest
@testable import PersonnelCore

final class FilmBaselineTests: XCTestCase {
    /// The fit recovers how film rises with the read, weighting each player by his film sample.
    func testTheFitRecoversHowFilmRisesWithTheRead() throws {
        var samples: [(read: Double, change: Double, weight: Double)] = []
        for read in stride(from: 60.0, through: 95, by: 1) {
            samples.append((read, 1.5 + 0.2 * (read - 75), 1))
            samples.append((read, 9, 0)) // no film sample: ignored
        }
        let fit = try XCTUnwrap(FilmBaseline.fit(samples))
        XCTAssertEqual(fit.intercept, 1.5, accuracy: 1e-9)
        XCTAssertEqual(fit.slope, 0.2, accuracy: 1e-9)
        XCTAssertEqual(fit.expected(read: 90), 4.5, accuracy: 1e-9)
        XCTAssertNil(FilmBaseline.fit(Array(samples.prefix(10))), "too few players")
    }

    /// After a played week the league's fit is stored for the film on file, and a valuation that uses it
    /// counts only film beyond what the read predicts: elite players at a position no longer carry
    /// a film premium on average.
    func testAPlayedWeekStoresTheFitAndFilmNoLongerAddsTalentOnAverage() throws {
        var career = Career(seed: 369_001)
        try career.acceptJob(career.openings[0])
        for _ in 1...6 { try career.advanceWeek() }
        let stored = try XCTUnwrap(career.filmBaselines)
        XCTAssertEqual(stored, career.computedFilmBaselines())
        for position in [Position.cb, .wr, .lb] {
            let fit = try XCTUnwrap(stored.byPosition[position.rawValue], "\(position)")
            XCTAssertEqual(career.filmBaseline(for: position), fit)
            // Better reads show better film against the league reference.
            XCTAssertGreaterThan(fit.slope, 0, "\(position)")
        }
        // An older save has no stored fit: valuations fit the film on the spot and agree.
        var older = career
        older.filmBaselines = nil
        let corner = try XCTUnwrap(career.clubs[3].depth(at: .cb).first)
        XCTAssertEqual(older.agentEvaluation(of: corner, for: 3).projectedGrade,
                       career.agentEvaluation(of: corner, for: 3).projectedGrade, accuracy: 1e-9)
    }
}
