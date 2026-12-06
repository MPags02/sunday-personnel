import XCTest
@testable import PersonnelCore

/// Club identity in personnel (#420): each play caller's own lean toward a second back, and each group's run tell.
final class PersonnelIdentityTests: XCTestCase {
    func testPlayCallersCarryTheirOwnSecondBackLeanAroundTheLeaguesUsualShare() throws {
        let leans = (0..<4000).map { StaffMember.backfieldLean(id: $0) }
        let mean = leans.reduce(0, +) / Double(leans.count)
        let sorted = leans.sorted()
        // About the league's usual share on average, most callers below it, a few far above and none past five times.
        XCTAssertEqual(mean, 1, accuracy: 0.12)
        XCTAssertLessThan(sorted[leans.count / 2], 0.8)
        XCTAssertGreaterThan(sorted[leans.count * 95 / 100], 2.5)
        XCTAssertLessThanOrEqual(sorted.last ?? 0, 5)

        // Each club's plan takes its own caller's lean, and an older save without it fills it in from the caller.
        var league = Career(seed: 76_214)
        try league.acceptJob(league.openings[0])
        let office = try XCTUnwrap(league.staffOffice)
        var checked = 0
        for club in league.clubs {
            guard let caller = office.offensiveCaller(at: club.id) else { continue }
            let opponent = (club.id + 1) % league.clubs.count
            XCTAssertEqual(league.weeklyPlan(for: club.id, against: opponent).team.plan.backfieldLean, caller.backfieldLean)
            var older = league
            older.clubs[club.id].plan.backfieldLean = nil
            XCTAssertEqual(older.weeklyPlan(for: club.id, against: opponent).team.plan.backfieldLean, caller.backfieldLean)
            checked += 1
        }
        XCTAssertGreaterThan(checked, 20)
    }

    func testASecondBackLeanCallsMoreTwoBackSetsAndNothingElse() {
        let draws = (0..<20_000).map { (Double($0) + 0.5) / 20_000 }
        func count(_ lean: Double, _ package: OffensivePackage) -> Int {
            draws.filter { OffensivePackage.call(down: 1, distance: 10, spot: 40, hurry: false, draw: $0, backfieldLean: lean) == package }.count
        }
        for package in [OffensivePackage.twentyOne, .twentyTwo] {
            XCTAssertGreaterThan(count(3, package), count(1, package))
            XCTAssertLessThan(count(0.3, package), count(1, package))
        }
        for package in [OffensivePackage.ten, .thirteen, .jumbo] { XCTAssertEqual(count(3, package), count(1, package)) }
        // An ordinary caller draws exactly the league's usual shares.
        XCTAssertEqual(OffensivePackage.call(down: 3, distance: 1, spot: 50, hurry: false, draw: 0.05),
                       OffensivePackage.call(down: 3, distance: 1, spot: 50, hurry: false, draw: 0.05, backfieldLean: 1))
    }

    func testALeadBackTellsTheDefenseMoreRunThanATightEndAndHeavierGroupsMore() throws {
        let league = Career(seed: 76_214)
        var tells: [PersonnelGroupCall: [Double]] = [:]
        for club in league.clubs {
            let roster = try AvailableRoster(club)
            let carrier = (roster.byPosition[.rb] ?? []).first?.id
            for (group, tell) in roster.personnelTells(plan: club.plan, carrier: carrier) { tells[group, default: []].append(tell) }
        }
        func median(_ group: PersonnelGroupCall) throws -> Double {
            let values = try XCTUnwrap(tells[group]).sorted()
            return values[values.count / 2]
        }
        XCTAssertEqual(try median(.eleven), 0)
        // Every extra man replacing a receiver tells run, never pass.
        for group in [PersonnelGroupCall.twelve, .twentyOne, .thirteen, .twentyTwo] {
            XCTAssertLessThanOrEqual(try XCTUnwrap(tells[group]).max() ?? 1, 0)
        }
        XCTAssertLessThan(try median(.twentyOne), try median(.twelve))
        XCTAssertLessThan(try median(.thirteen), try median(.twelve))
        XCTAssertLessThan(try median(.twentyTwo), try median(.twentyOne))
    }
}
