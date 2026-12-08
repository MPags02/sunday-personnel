import XCTest
@testable import PersonnelCore

/// A prospect's college season is saved as counted figures (#491), beside the sentence older classes have.
final class CollegeStatTests: XCTestCase {
    private func numbers(in text: String) -> [Int] {
        text.split { !$0.isNumber }.compactMap { Int($0) }
    }

    func testEveryProspectHasFiguresThatMatchHisProductionLine() throws {
        for seed: UInt64 in [3, 41_907] {
            var random = RandomSource(seed: seed)
            let players = CollegeClass.generate(year: 2031, random: &random)
            XCTAssertEqual(Set(players.map(\.athlete.position)), Set(Position.allCases))
            for prospect in players {
                let stats = try XCTUnwrap(prospect.collegeStats, prospect.athlete.position.rawValue)
                XCTAssertGreaterThanOrEqual(stats.count, 2)
                XCTAssertLessThanOrEqual(stats.count, 4, "The table fits a phone beside the snap count.")
                XCTAssertEqual(Set(stats.map(\.label)).count, stats.count)
                XCTAssertTrue(stats.allSatisfy { $0.value >= 0 && !$0.label.isEmpty })
                // The sentence and the table never disagree: every figure in the sentence is in the table.
                let line = try XCTUnwrap(prospect.collegeProduction)
                let values = Set(stats.map(\.value))
                XCTAssertTrue(numbers(in: line).allSatisfy(values.contains), "\(line) · \(stats)")
            }
        }
    }

    func testAClassSavedBeforeTheFiguresKeepsItsSentence() throws {
        var random = RandomSource(seed: 3)
        let prospect = try XCTUnwrap(CollegeClass.generate(year: 2031, random: &random).first)
        var saved = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(prospect)) as? [String: Any])
        XCTAssertNotNil(saved.removeValue(forKey: "collegeStats"))
        let reopened = try JSONDecoder().decode(Prospect.self, from: JSONSerialization.data(withJSONObject: saved))
        XCTAssertNil(reopened.collegeStats)
        XCTAssertEqual(reopened.collegeProduction, prospect.collegeProduction)
        var expected = prospect
        expected.collegeStats = nil
        XCTAssertEqual(reopened, expected)
    }
}
