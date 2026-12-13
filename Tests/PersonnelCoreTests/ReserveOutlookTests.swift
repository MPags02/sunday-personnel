import XCTest
@testable import PersonnelCore

/// #579: a rival staff weighs a reserve's roster place by what age will take from him. Starters are chosen on today.
final class ReserveOutlookTests: XCTestCase {
    func testTheOutlookIsThePositionsExpectedLossOverTwoSeasons() {
        XCTAssertEqual(Aging.reserveOutlook(age: 24, position: .wr), 0)
        var last = 0.0
        for age in 28...36 {
            let next = Aging.reserveOutlook(age: age, position: .wr)
            XCTAssertGreaterThan(next, last)
            last = next
        }
        XCTAssertGreaterThan(Aging.reserveOutlook(age: 31, position: .rb), Aging.reserveOutlook(age: 31, position: .og))
        XCTAssertEqual(Aging.reserveOutlook(age: 31, position: .k), 0, "A kicker's years come later.")
    }

    func testAnAgingReserveYieldsHisPlaceToAnEqualYoungerOneButAStarterKeepsHis() throws {
        let game = Career(seed: 622)
        var club = game.clubs[5]
        let position = Position.lb, jobs = position.startingJobs(in: club.plan)
        let room = club.depth(at: position)
        let template = try XCTUnwrap(room.last)
        // Two reserves the staff reads as the same player, one 34 and one 26. The older has the lower id.
        var veteran = template, younger = template
        veteran.id = 900_001
        veteran.age = 34
        younger.id = 900_002
        younger.age = 26
        club.players += [veteran, younger]
        var assessments = Dictionary(uniqueKeysWithValues: club.players.map { ($0.id, Evaluation.grade($0, observer: club.id)) })
        var reads = Dictionary(uniqueKeysWithValues: club.players.map { ($0.id, $0.skills) })
        let level = (assessments.filter { id, _ in room.contains { $0.id == id } }.values.min() ?? 50) - 3
        for id in [veteran.id, younger.id] {
            assessments[id] = level
            reads[id] = template.skills
        }
        // Make every starter old as well: a starter is judged on what he is today.
        let today = try CampDepth(club: club, film: [:], protected: [], reads: reads, assessments: assessments)
        let starters = Set(today.order[position]!.prefix(jobs).map(\.id))
        for index in club.players.indices where starters.contains(club.players[index].id) { club.players[index].age = 36 }
        let plain = try CampDepth(club: club, film: [:], protected: [], reads: reads, assessments: assessments)
        let ahead = try CampDepth(club: club, film: [:], protected: [], reads: reads, assessments: assessments, plansAhead: true)
        func rank(_ depth: CampDepth, _ id: Int) -> Int { depth.order[position]!.firstIndex { $0.id == id }! }
        XCTAssertLessThan(rank(plain, veteran.id), rank(plain, younger.id), "Without the outlook the tie goes to the lower id.")
        XCTAssertLessThan(rank(ahead, younger.id), rank(ahead, veteran.id))
        XCTAssertEqual(ahead.order[position]!.prefix(jobs).map(\.id), plain.order[position]!.prefix(jobs).map(\.id),
                       "The starting jobs go to the same players in the same order, however old.")
        XCTAssertEqual(ahead.slots.values.reduce(0, +), 53)
    }
}
