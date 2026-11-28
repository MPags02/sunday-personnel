import XCTest
@testable import PersonnelCore

final class CollegeClassTests: XCTestCase {
    func testClassesVaryInSupplyAndSchoolContextAndReproduceFromSeed() throws {
        var counts = Set<Int>(), early = Set<Int>()
        for seed: UInt64 in [31, 418, 731, 901, 1157] {
            var rng = RandomSource(seed: seed), copy = rng
            let office = DraftOffice(year: 2029, random: &rng)
            XCTAssertEqual(office, DraftOffice(year: 2029, random: &copy))
            XCTAssertEqual(office.board.count, 272)
            XCTAssertEqual(Set(office.board.map(\.id)).count, 272)
            XCTAssertEqual(office.remainingSupply.values.reduce(0) { $0 + $1.early }, 96)
            let tackles = try XCTUnwrap(office.remainingSupply[.ot])
            counts.insert(tackles.total)
            early.insert(tackles.early)
            let schools = Dictionary(grouping: office.board, by: \.school)
            XCTAssertGreaterThan(schools.count, 38)
            for prospects in schools.values {
                XCTAssertLessThanOrEqual(prospects.count, 10)
                XCTAssertLessThanOrEqual(prospects.filter { $0.athlete.position == .qb }.count, 1)
            }
            for qb in office.board where qb.athlete.position == .qb {
                let school = try XCTUnwrap(CollegeProgram.all.first { $0.name == qb.school })
                XCTAssertTrue(qb.collegeNote.contains(school.offense.rawValue.lowercased()))
                XCTAssertEqual(qb.region, school.region)
            }
            XCTAssertGreaterThan(Set(office.board.map(\.collegeNote)).count, 170)
        }
        XCTAssertGreaterThan(counts.count, 2)
        XCTAssertGreaterThan(early.count, 2)
    }

    func testBoardDepletionAndDraftCapitalChangeAlternatives() throws {
        var random = RandomSource(seed: 111), draft = DraftOffice(year: 2027, random: &random)
        let index = try XCTUnwrap(draft.board.firstIndex { ($0.publicRank ?? 999) <= 96 && $0.athlete.position == .ot })
        let before = try XCTUnwrap(draft.remainingSupply[.ot])
        draft.board[index].teamID = 0
        let after = try XCTUnwrap(draft.remainingSupply[.ot])
        XCTAssertEqual(after.early, before.early - 1)
        XCTAssertEqual(after.total, before.total - 1)
        let thin = DraftSupply(total: 7, early: 1, middle: 2)
        let deep = DraftSupply(total: 28, early: 13, middle: 8)
        XCTAssertGreaterThan(thin.veteranBidFactor(at: .ot, earlyPicks: 2), deep.veteranBidFactor(at: .ot, earlyPicks: 2))
        XCTAssertEqual(thin.veteranBidFactor(at: .ot, earlyPicks: 0), deep.veteranBidFactor(at: .ot, earlyPicks: 0))
    }
}
