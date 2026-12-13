import XCTest
@testable import PersonnelCore

/// The GM's auto sort (#586): healthy players first, then true overall, only where he asks for it.
final class DepthAutoSortTests: XCTestCase {
    private func managedCareer(seed: UInt64) throws -> (Career, Int) {
        var career = Career(seed: seed)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        return (career, club)
    }

    /// A position with at least three players, reversed so the sort has work to do.
    private func scrambled(_ career: inout Career, club: Int) throws -> Position {
        let position = try XCTUnwrap(Position.allCases.first { position in
            let depth = career.clubs[club].depth(at: position)
            return depth.count >= 3 && Set(depth.map(\.grade)).count >= 3
        })
        for player in career.clubs[club].depth(at: position) { career.clubs[club].move(player.id, to: 0) }
        return position
    }

    func testWholeChartSortsHealthyPlayersByTrueOverall() throws {
        var (career, club) = try managedCareer(seed: 58601)
        _ = try scrambled(&career, club: club)
        // The best quarterback is hurt: he may not stay ahead of a healthy one.
        let best = try XCTUnwrap(career.clubs[club].depth(at: .qb).max { $0.grade < $1.grade })
        let index = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == best.id })
        career.clubs[club].players[index].weeksOut = 3
        let before = career
        career.autoSortDepthChart(for: club)
        for position in Position.allCases {
            let depth = career.clubs[club].depth(at: position)
            XCTAssertEqual(Set(depth.map(\.id)), Set(before.clubs[club].depth(at: position).map(\.id)))
            for (ahead, behind) in zip(depth, depth.dropFirst()) {
                if ahead.weeksOut > 0 { XCTAssertGreaterThan(behind.weeksOut, 0, "\(position) keeps an injured player ahead of a healthy one") }
                if (ahead.weeksOut == 0) == (behind.weeksOut == 0) { XCTAssertGreaterThanOrEqual(ahead.grade, behind.grade, "\(position)") }
            }
        }
        let passers = career.clubs[club].depth(at: .qb)
        if passers.count > 1 { XCTAssertNotEqual(passers.first?.id, best.id) }
        // The players themselves, every other club and the shared random stream are untouched.
        XCTAssertEqual(career.clubs[club].players.sorted { $0.id < $1.id }, before.clubs[club].players.sorted { $0.id < $1.id })
        XCTAssertEqual(career.clubs[club].players.map(\.position), before.clubs[club].players.map(\.position))
        for rival in career.clubs.indices where rival != club {
            XCTAssertEqual(career.clubs[rival].players, before.clubs[rival].players)
        }
        XCTAssertEqual(career.random.state, before.random.state)
        XCTAssertTrue(career.depthSortPreview(for: club).changesNothing)
    }

    func testOnePositionSortLeavesTheRestOfTheManualChartAlone() throws {
        var (career, club) = try managedCareer(seed: 58602)
        let position = try scrambled(&career, club: club)
        let other = try XCTUnwrap(Position.allCases.first { $0 != position && career.clubs[club].depth(at: $0).count >= 2 })
        for player in career.clubs[club].depth(at: other) { career.clubs[club].move(player.id, to: 0) }
        let manual = career.clubs[club].depth(at: other).map(\.id)
        career.autoSortDepthChart(for: club, positions: [position])
        XCTAssertEqual(career.clubs[club].depth(at: other).map(\.id), manual)
        XCTAssertTrue(career.depthSortPreview(for: club, positions: [position]).changesNothing)
        let grades = career.clubs[club].depth(at: position).filter { $0.weeksOut == 0 }.map(\.grade)
        XCTAssertEqual(grades, grades.sorted(by: >))
    }

    func testPreviewNamesTheStartingJobsThatChangeHands() throws {
        var (career, club) = try managedCareer(seed: 58603)
        let position = try scrambled(&career, club: club)
        let preview = career.depthSortPreview(for: club, positions: [position])
        XCTAssertEqual(preview.positions, [position])
        XCTAssertGreaterThan(preview.moved, 0)
        let jobs = position.startingJobs(in: career.clubs[club].plan)
        let playing = Set(career.clubs[club].depth(at: position).filter { $0.weeksOut == 0 }.prefix(jobs).map(\.id))
        var sorted = career
        sorted.autoSortDepthChart(for: club, positions: [position])
        let next = Set(sorted.clubs[club].depth(at: position).filter { $0.weeksOut == 0 }.prefix(jobs).map(\.id))
        XCTAssertEqual(Set(preview.starters.map(\.starter.id)), next.subtracting(playing))
        XCTAssertEqual(Set(preview.starters.map(\.replaced.id)), playing.subtracting(next))
        for change in preview.starters { XCTAssertGreaterThanOrEqual(change.starter.grade, change.replaced.grade) }
        // The preview is a read: the career it came from still has the manual order.
        XCTAssertNotEqual(career.clubs[club].depth(at: position).map(\.id), sorted.clubs[club].depth(at: position).map(\.id))
    }

    func testPlayerOnInjuredReserveReturnsWhereHisOverallPlacesHim() throws {
        var (career, club) = try managedCareer(seed: 58604)
        let position = try scrambled(&career, club: club)
        let best = try XCTUnwrap(career.clubs[club].depth(at: position).max { $0.grade < $1.grade })
        let index = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == best.id })
        career.clubs[club].players[index].weeksOut = 6
        try career.placeOnIR(best.id)
        for player in career.clubs[club].depth(at: position) { career.clubs[club].move(player.id, to: 0) }
        career.autoSortDepthChart(for: club, positions: [position])
        let reserves = try XCTUnwrap(career.market?.reserves)
        let full = career.clubs[club].depthIncludingReserves(at: position, reserves: reserves)
        let rank = try XCTUnwrap(full.firstIndex { $0.id == best.id })
        XCTAssertTrue(full.prefix(rank).allSatisfy { $0.weeksOut == 0 && $0.grade >= best.grade })
        XCTAssertTrue(full.dropFirst(rank + 1).allSatisfy { $0.weeksOut > 0 || $0.grade <= best.grade })
    }

    /// The order follows the overall the depth chart prints for the GM, which for his own roster is the true grade.
    func testOrderFollowsTheOverallTheDepthChartShows() throws {
        var (career, club) = try managedCareer(seed: 58606)
        let position = try scrambled(&career, club: club)
        // A newcomer the club has never had: he is on the roster now, so he is still judged and shown exactly.
        var newcomer = try XCTUnwrap(career.clubs[club].depth(at: position).first)
        newcomer.id = 986_001
        newcomer.name = "Depth Sort Newcomer"
        let top = career.clubs[club].depth(at: position).map(\.grade).max() ?? 70
        let rating = Double(min(97, top + 2))
        newcomer.skills = Skills(power: rating, speed: rating, technique: rating, awareness: rating, hands: rating, stamina: rating)
        career.clubs[club].players.append(newcomer)
        career.autoSortDepthChart(for: club)
        for group in Position.allCases {
            let depth = career.clubs[club].depth(at: group).filter { $0.weeksOut == 0 }
            let shown = try depth.map { try XCTUnwrap(Int(career.displayedProGrade($0, observer: club).grade), "\($0.name) shows a range") }
            XCTAssertEqual(shown, depth.map(\.grade), "\(group)")
            XCTAssertEqual(shown, shown.sorted(by: >), "\(group)")
        }
        XCTAssertEqual(career.clubs[club].depth(at: position).first?.id, newcomer.id)
    }

    func testSortedChartSurvivesASave() throws {
        var (career, club) = try managedCareer(seed: 58605)
        _ = try scrambled(&career, club: club)
        career.autoSortDepthChart(for: club)
        let loaded = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(career))
        XCTAssertEqual(loaded.clubs[club].players.map(\.id), career.clubs[club].players.map(\.id))
    }
}
