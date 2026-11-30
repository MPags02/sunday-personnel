import XCTest
@testable import PersonnelCore

final class CoverageWindowSampleTests: XCTestCase {
    func testTheReadCanBeOpenOnADropOrCoveredOnACatch() throws {
        let defender = 42, receiver = 7
        var book = GameRecord(homeID: 1, awayID: 2)
        func file(_ result: PassResult, open: Bool, shell: Coverage = .quarters,
                  time: Double = 2.2, bracket: Int? = nil, screen: Bool = false) {
            var pass = PassEvidence(lookedDeep: false, target: result == .sacked ? nil : .underneath, routeTime: 2, pressureTime: time,
                                    actionTime: 2.2, separated: open, pressured: time < 2.2, result: result, yards: 0)
            pass.drop = result == .incomplete && open
            if let bracket { pass.bracket = BracketAssignment(receiverID: bracket, safetyID: 38) }
            if screen { pass.screen = .perimeter }
            let kind: PlayKind = result == .caught ? .completion : (result == .sacked ? .sack : .incompletion)
            var event = PlayEvent(id: book.events.count, quarter: 1, seconds: 450, offenseID: 1,
                                  down: 2, toGo: 6, spot: 45, kind: kind, yards: 0)
            event.offensiveUnit = Array(1...11)
            event.defensiveUnit = Array(36...46)
            event.passerID = 1
            event.targetID = result == .sacked ? nil : receiver
            event.firstReadID = receiver
            event.coverID = defender
            event.coverage = shell
            event.pass = pass
            book.append(event)
        }
        file(.incomplete, open: true)
        file(.caught, open: false, bracket: 8)
        file(.sacked, open: false, time: 1.3)
        file(.incomplete, open: false, bracket: receiver)
        file(.incomplete, open: false, screen: true)
        file(.incomplete, open: false, shell: .press)
        let duties = try XCTUnwrap(book.players[defender]?.film?.assignments)
        XCTAssertEqual(duties.zoneReads, 5)
        XCTAssertEqual(duties.zoneWindows, CoverageWindowSample(assignments: 5, evaluated: 2, covered: 1))
        XCTAssertEqual(duties.manWindows?.report(role: "man", totalAssignments: 1), "One man first read · receiver stayed covered")
        XCTAssertEqual(book.players[defender]?.film?.assignments?.manReads, 1)
    }

    func testPoolingAndOpeningAnOlderSeasonPreservesUnmeasuredAssignments() throws {
        var old = ProAssignments()
        old.zoneReads = 19
        let saved = try PropertyListEncoder().encode(old)
        var mixed = try PropertyListDecoder().decode(ProAssignments.self, from: saved)
        XCTAssertNil(mixed.zoneWindows)
        var later = ProAssignments()
        later.zoneReads = 4
        later.zoneWindows = CoverageWindowSample(assignments: 4, evaluated: 3, covered: 1)
        mixed.add(later)
        XCTAssertEqual(mixed.zoneWindows?.report(role: "zone", totalAssignments: mixed.zoneReads),
                       "Zone first reads · 1 of 3 stayed covered · Some assignments ungraded")
        XCTAssertNil(mixed.manWindows)
        later.zoneWindows = CoverageWindowSample(assignments: 4, evaluated: 0, covered: 0)
        XCTAssertEqual(later.zoneWindows?.report(role: "zone", totalAssignments: 4), "No zone first read could be graded")
    }
}
