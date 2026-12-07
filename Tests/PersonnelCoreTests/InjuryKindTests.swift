import XCTest
@testable import PersonnelCore

final class InjuryKindTests: XCTestCase {
    func testEveryInjuryHasAKindAndTheRefactoredLengthsAreUnchanged() {
        // The kicker formula and the contact formula return the same weeks as before, plus a kind.
        for step in 0..<2_000 {
            let draw = Double(step) / 2_000
            for kicking in [false, true] {
                let injury = InGameInjury.injury(draw: draw, treatment: 0.7, kicking: kicking, age: 31)
                XCTAssertEqual(injury.weeks, InGameInjury.weeks(draw: draw, treatment: 0.7, kicking: kicking, age: 31))
                XCTAssertFalse(injury.kind.name.isEmpty)
                XCTAssertFalse(injury.kind.name.contains("—"))
            }
        }
        XCTAssertEqual(InGameInjury.injury(draw: 0.99, treatment: 0.65, kicking: true, age: 25).kind, .surgicalTear)
    }

    func testTheStaffRangeHoldsTheRealAbsenceAndASharperStaffNarrowsIt() {
        var sharp = 0, dull = 0, centered = 0, count = 0
        for kind in InjuryKind.allCases where kind != .contusion {
            for weeks in kind.baseRange where weeks > 0 {
                for seed in UInt64(0)..<40 {
                    let good = MedicalEstimate.opening(kind: kind, weeks: weeks, treatment: 0.9, age: 27, seed: seed)
                    let poor = MedicalEstimate.opening(kind: kind, weeks: weeks, treatment: 0.4, age: 27, seed: seed)
                    for range in [good, poor] {
                        XCTAssertLessThanOrEqual(range.low, weeks)
                        XCTAssertGreaterThanOrEqual(range.high, weeks)
                        XCTAssertGreaterThanOrEqual(range.low, 1)
                    }
                    sharp += good.high - good.low
                    dull += poor.high - poor.low
                    if (good.low + good.high) == 2 * weeks { centered += 1 }
                    count += 1
                }
            }
        }
        XCTAssertLessThan(sharp, dull)
        // The real return is not simply the middle of the range.
        XCTAssertLessThan(centered, count / 2)
        let estimate = MedicalEstimate(low: 4, high: 9)
        XCTAssertEqual(estimate.remaining(after: 2), 2...7)
        XCTAssertEqual(estimate.remaining(after: 8), 1...1)
    }

    func testTheGMSeesTheKindAndARangeThatCountsDownAndOldInjuriesStayExact() throws {
        var career = Career(seed: 31741)
        let club = career.openings[0], opponent = (club + 1) % 32
        try career.acceptJob(club)
        let player = career.clubs[club].depth(at: .wr)[0]
        var event = PlayEvent(id: 9, quarter: 2, seconds: 300, offenseID: club, down: 1, toGo: 10, spot: 40, kind: .run, yards: 4)
        event.injuredID = player.id
        event.recoveryWeeks = 6
        event.injuryKind = .fracture
        career.recordInjury(event, home: club, away: opponent, preseason: false)
        career.updateAvailability([player.id: 6])
        let record = try XCTUnwrap(career.injuriesByPlayer?[player.id]?.last)
        XCTAssertEqual(record.kind, .fracture)
        let estimate = try XCTUnwrap(record.estimate)
        XCTAssertTrue((estimate.low...estimate.high).contains(6))
        let hurt = try XCTUnwrap(career.clubs[club].players.first { $0.id == player.id })
        let status = try XCTUnwrap(career.injuryStatus(of: hurt))
        XCTAssertEqual(status.kind, .fracture)
        XCTAssertEqual(status.remaining, estimate.remaining(after: 0))
        XCTAssertTrue(status.label.hasPrefix("Out "))
        XCTAssertTrue(status.label.hasSuffix(" · Fracture"))
        XCTAssertTrue(career.medicalHistory(for: player.id).last?.contains("Injury · Fracture") == true)

        // Saved and reopened, the kind and the range survive.
        let reopened = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(career))
        XCTAssertEqual(reopened.injuriesByPlayer?[player.id]?.last?.estimate, estimate)

        // An injury filed before kinds were saved still shows the exact weeks.
        var old = career
        old.injuriesByPlayer?[player.id] = [InjuryRecord(year: career.year, week: 1, club: club, expectedWeeks: 6, preseason: false)]
        XCTAssertEqual(old.injuryStatus(of: hurt)?.label, "Out 6 wk")
        var healthy = hurt
        healthy.weeksOut = 0
        XCTAssertNil(career.injuryStatus(of: healthy))
    }

    func testSimulatedInjuriesAreFiledWithAKindAndAnEstimate() throws {
        var career = Career(seed: 64511)
        try career.acceptJob(career.openings[0])
        for _ in 1...4 { try career.advanceWeek() }
        let records = (career.injuriesByPlayer ?? [:]).values.flatMap { $0 }.filter { $0.year == career.year && !$0.preseason }
        XCTAssertGreaterThan(records.count, 20)
        for record in records where record.expectedWeeks > 0 {
            let kind = try XCTUnwrap(record.kind)
            let estimate = try XCTUnwrap(record.estimate)
            XCTAssertTrue((estimate.low...estimate.high).contains(record.expectedWeeks), "\(kind) \(record.expectedWeeks) \(estimate)")
        }
        XCTAssertTrue(records.contains { $0.practice == true && $0.kind != nil })
    }
}
