import XCTest
@testable import PersonnelCore

final class SeriesRotationTests: XCTestCase {
    func testACloserBackupGetsMoreSeriesAndAWideGapStillLeavesSome() {
        XCTAssertEqual(SeriesRotation.restShare(gap: 0), SeriesRotation.reach)
        XCTAssertGreaterThan(SeriesRotation.restShare(gap: 5), SeriesRotation.restShare(gap: 15))
        XCTAssertEqual(SeriesRotation.restShare(gap: 40), SeriesRotation.reach * 0.25)
        XCTAssertEqual(SeriesRotation.restShare(gap: -10), SeriesRotation.reach)
    }

    func testAtMostOneStartingWideoutAndOnlyTheLeadEndSitAndOnlyWithABackup() throws {
        var rng = RandomSource(seed: 3_581)
        let club = RosterFactory.club(id: 0, name: "Coast", firstPlayerID: 1, random: &rng)
        let roster = try AvailableRoster(club)
        let wideouts = club.depth(at: .wr), ends = club.depth(at: .te)
        XCTAssertGreaterThan(wideouts.count, 3)
        XCTAssertGreaterThan(ends.count, 1)
        let starters = Set(wideouts.prefix(3).map(\.id))
        var receiverSeries = 0, endSeries = 0
        for seed: UInt64 in 1...600 {
            var draw = RandomSource(seed: seed)
            let rest = roster.seriesRest(draw: &draw)
            let sitting = rest.intersection(starters)
            XCTAssertLessThanOrEqual(sitting.count, 1)
            XCTAssertTrue(rest.subtracting(starters).isSubset(of: [ends[0].id]))
            receiverSeries += sitting.count
            if rest.contains(ends[0].id) { endSeries += 1 }
        }
        XCTAssertGreaterThan(receiverSeries, 0)
        XCTAssertGreaterThan(endSeries, 0)
        XCTAssertLessThan(receiverSeries, 600 * 3 / 4)

        // With no fourth wideout or second end on the active roster, nobody sits.
        var thin = club
        thin.players.removeAll { ($0.position == .wr && !starters.contains($0.id)) || ($0.position == .te && $0.id != ends[0].id) }
        var draw = RandomSource(seed: 7)
        XCTAssertTrue(try AvailableRoster(thin).seriesRest(draw: &draw).isEmpty)
    }
}
