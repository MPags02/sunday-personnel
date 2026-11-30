import XCTest
@testable import PersonnelCore

final class RunSupportFilmTests: XCTestCase {
    func testSupportAndContactShareOneFactOnlyWhenTheDefenderIsTheSame() throws {
        let runningBack = try XCTUnwrap(Career(seed: 68196).clubs[2].depth(at: .rb).first)
        var carry = PlayEvent(id: 12, quarter: 2, seconds: 691, offenseID: 0, down: 2,
                              toGo: 1, spot: 43, kind: .run, yards: 2)
        carry.carrierID = runningBack.id
        carry.runRead = RunRead(space: 0.16, zone: true, back: runningBack, draw: 0.8)
        carry.runRead?.firstContact = RunRead.Contact(defenderID: 77, escaped: false)
        carry.runSupportID = 77
        for focus: BoxStat? in [nil, .runSupport] {
            let film = carry.film(name: String.init, focus: focus)
            let facts = (film.credits + film.chart).filter { $0.value.hasPrefix("77") }
            XCTAssertEqual(facts.count, 1)
            XCTAssertEqual(facts.first?.value, "77 · tackle made")
            XCTAssertEqual(facts.first?.label, focus == .runSupport ? "Run support" : "First contact")
        }
        carry.runSupportID = 91
        let separate = carry.film(name: String.init)
        XCTAssertTrue(separate.chart.contains(FilmFact(label: "First contact", value: "77 · tackle made")))
        XCTAssertTrue(separate.chart.contains(FilmFact(label: "Run support", value: "91")))
        carry.runRead?.firstContact = nil
        XCTAssertTrue(carry.film(name: String.init).chart.contains(FilmFact(label: "Run support", value: "91")))
    }
}
