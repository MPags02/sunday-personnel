import XCTest
@testable import PersonnelCore

final class ProStaffGradeTests: XCTestCase {
    func testMarketUsesTheObservingDirectorAndAvailablePositionFilm() throws {
        var game = Career(seed: 67304)
        let club = game.openings[0]
        try game.acceptJob(club)
        let receivers = try XCTUnwrap(game.market?.freeAgents.filter { $0.position == .wr })
        XCTAssertGreaterThan(receivers.count, 1)
        let receiver = receivers[0]
        let scout = try XCTUnwrap(game.staffOffice?.staffs[club].firstIndex { $0.role == .scouting })
        game.staffOffice?.staffs[club][scout].evaluation = 90
        game.staffOffice?.staffs[club][scout].specialty = .wr
        var prior = PlayerLine()
        prior.snaps = 200
        prior.specialSnaps = 40
        var current = PlayerLine()
        current.snaps = 75
        current.specialSnaps = 15
        game.market?.lastSeason[receiver.id] = prior
        game.statistics[receiver.id] = current
        XCTAssertEqual(game.staffGrade(of: receiver, for: club),
                       Evaluation.grade(receiver, observer: club, evidence: 220, scoutQuality: 98))

        let byGrade = game.freeAgentsByStaffGrade(for: club, at: .wr)
        XCTAssertEqual(Set(byGrade.map(\.id)), Set(receivers.map(\.id)))
        let expected = receivers.sorted { a, b in
            let gradeA = game.staffGrade(of: a, for: club), gradeB = game.staffGrade(of: b, for: club)
            return gradeA == gradeB ? a.id < b.id : gradeA > gradeB
        }
        XCTAssertEqual(byGrade.map(\.id), expected.map(\.id))

        let specialist = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .p || $0.position == .k })
        game.market?.lastSeason[specialist.id] = prior
        game.statistics[specialist.id] = current
        XCTAssertEqual(game.staffGrade(of: specialist, for: club),
                       Evaluation.grade(specialist, observer: club, evidence: 55, scoutQuality: 90))
        game.staffOffice = nil
        XCTAssertEqual(game.staffGrade(of: receiver, for: club),
                       Evaluation.grade(receiver, observer: club, evidence: 220, scoutQuality: 65))
    }
}
