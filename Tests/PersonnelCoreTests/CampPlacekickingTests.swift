import XCTest
@testable import PersonnelCore

final class CampPlacekickingTests: XCTestCase {
    func testDistanceAndActualKicksCanSeparateEquallyScoutedKickers() throws {
        let league = Career(seed: 93617)
        let club = league.clubs[0], kicker = try XCTUnwrap(club.depth(at: .k).first)
        func sample(made: [Int], missed: [Int], snaps: Int) -> PlayerLine {
            var line = PlayerLine()
            line.snaps = snaps
            line.specialSnaps = snaps
            line.fieldGoals = made.count
            line.fieldGoalAttempts = made.count + missed.count
            line.campFieldGoals = CampFieldGoals(made: made, missed: missed)
            return line
        }
        let flat = CampDepth.score(kicker, club: club, film: nil)
        let noKicks = sample(made: [], missed: [], snaps: 32)
        XCTAssertEqual(CampDepth.score(kicker, club: club, film: noKicks), flat)
        let longer = sample(made: [50, 53, 56], missed: [56], snaps: 8)
        let shorter = sample(made: [20, 23, 26], missed: [26], snaps: 25)
        XCTAssertLessThan(CampDepth.score(kicker, club: club, film: shorter), flat)
        XCTAssertGreaterThan(CampDepth.score(kicker, club: club, film: longer), flat)
        XCTAssertLessThan(abs(longer.campPlacekickAdjustment), 1)
        var conversions = noKicks
        var xp = KickScoringLine()
        xp.extraPointAttempts = 3
        xp.extraPoints = 2
        conversions.kickScoring = xp
        XCTAssertLessThan(conversions.campPlacekickAdjustment, 0)
        XCTAssertEqual(conversions.campPlacekickSummary, "No field-goal attempts · 2/3 XP")
        XCTAssertEqual(shorter.campPlacekickSummary, "3/4 FG · Made 20, 23, 26 yd · Missed 26 yd")
        var legacy = PlayerLine()
        legacy.fieldGoalAttempts = 2
        XCTAssertEqual(legacy.campPlacekickSummary, "0/2 FG · Distances unrecorded")
        XCTAssertEqual(legacy.campPlacekickAdjustment, 0)
        let six = sample(made: [31, 33, 48, 50], missed: [45, 51], snaps: 6)
        XCTAssertEqual(six.campPlacekickSummary, "4/6 FG · 2/3 inside 48 yd · 2/3 from 48+ yd")
    }

    func testCampsAccumulateNamedKicksAndRecoverOnlyTheAvailableLegacyTape() throws {
        // Recovery restores the latest exhibition's kicks, so use a camp whose last exhibition had a field goal try.
        var chosen: (career: Career, tracked: [Int: CampFieldGoals])?
        for seed in UInt64(64)..<96 where chosen == nil {
            var career = Career(seed: seed)
            try career.acceptJob(career.openings[0])
            career.market?.phase = .camp
            var tracked: [Int: CampFieldGoals] = [:]
            for _ in 1...3 {
                try career.playPreseason()
                let tape = try XCTUnwrap(career.latestGame)
                for (kicker, kicks) in tape.fieldGoalsByKicker {
                    tracked[kicker, default: CampFieldGoals()].add(kicks)
                    let line = try XCTUnwrap(career.preseasonStatistics?[kicker])
                    XCTAssertEqual(line.campFieldGoals?.attempts, line.fieldGoalAttempts)
                    XCTAssertEqual(line.campFieldGoals?.made.count, line.fieldGoals)
                    XCTAssertGreaterThanOrEqual(line.campFieldGoals?.attempts ?? 0, tracked[kicker]!.attempts)
                }
            }
            if career.latestGame?.fieldGoalsByKicker.isEmpty == false { chosen = (career, tracked) }
        }
        var (career, tracked) = try XCTUnwrap(chosen)
        let tape = try XCTUnwrap(career.latestGame)
        let last = tape.fieldGoalsByKicker
        let id = try XCTUnwrap(last.keys.first)
        for player in tracked.keys { career.preseasonStatistics?[player]?.campFieldGoals = nil }
        let missing = try XCTUnwrap(career.preseasonStatistics?[id])
        XCTAssertFalse(missing.campPlacekickSummary.contains("Missed "))
        career.restoreCampFieldGoals()
        XCTAssertEqual(career.preseasonStatistics?[id]?.campFieldGoals, last[id])
        let restored = career.preseasonStatistics?[id]
        career.restoreCampFieldGoals()
        XCTAssertEqual(career.preseasonStatistics?[id], restored)
        if let line = restored, line.fieldGoalAttempts > (last[id]?.attempts ?? 0) {
            XCTAssertTrue(line.campPlacekickSummary.contains("Distances for "))
        }
        for k in tracked.keys where last[k] == nil { XCTAssertNil(career.preseasonStatistics?[k]?.campFieldGoals) }
        career.preseasonStatistics?[id]?.campFieldGoals = nil
        career.latestGame?.playedFixture = .scheduled(year: career.year, week: 17, fixture: 1)
        career.restoreCampFieldGoals()
        XCTAssertNil(career.preseasonStatistics?[id]?.campFieldGoals)
    }
}
