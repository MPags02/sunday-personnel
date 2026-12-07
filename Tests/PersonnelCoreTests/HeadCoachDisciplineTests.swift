import XCTest
@testable import PersonnelCore

/// #489: the head coach's Teaching is his club's discipline before the snap.
final class HeadCoachDisciplineTests: XCTestCase {
    func testAnOrdinaryOrUnknownCoachLeavesEveryChanceAsItWas() throws {
        let clubs = Career(seed: 64511).clubs
        let offense = try AvailableRoster(clubs[3]), defense = try AvailableRoster(clubs[9])
        var plan = StaffPlan(offense: .quick, defense: .press)
        XCTAssertEqual(plan.preSnapFlagRate, 1)
        plan.discipline = 0.695
        XCTAssertEqual(plan.preSnapFlagRate, 1, accuracy: 1e-12)
        let snap = PreSnapFoul.Snap(down: 3, toGo: 6, yardsToGoal: 40, twoMinute: false, road: true)
        let before = PreSnapFoul.chances(offense: Array(offense.healthy.prefix(11)), defense: Array(defense.healthy.prefix(11)), snap: snap)
        let after = PreSnapFoul.chances(offense: Array(offense.healthy.prefix(11)), defense: Array(defense.healthy.prefix(11)), snap: snap,
                                        offenseRate: plan.preSnapFlagRate, defenseRate: plan.preSnapFlagRate)
        XCTAssertEqual(before.map(\.chance), after.map(\.chance))
    }

    func testEachClubsRateMovesOnlyItsOwnFlags() throws {
        let clubs = Career(seed: 64511).clubs
        let offense = Array(try AvailableRoster(clubs[3]).healthy.prefix(11)), defense = Array(try AvailableRoster(clubs[9]).healthy.prefix(11))
        let snap = PreSnapFoul.Snap(down: 1, toGo: 10, yardsToGoal: 60, twoMinute: false, road: false)
        let base = PreSnapFoul.chances(offense: offense, defense: defense, snap: snap)
        let strict = PreSnapFoul.chances(offense: offense, defense: defense, snap: snap, offenseRate: 0.9)
        for (plain, coached) in zip(base, strict) {
            let offensive = [.falseStart, .delayOfGame, .illegalFormation].contains(plain.kind)
            XCTAssertEqual(coached.chance, plain.chance * (offensive ? 0.9 : 1), accuracy: 1e-12)
        }
        var teacher = StaffPlan(offense: .quick, defense: .press), loose = teacher
        teacher.discipline = 0.93
        loose.discipline = 0.46
        XCTAssertLessThan(teacher.preSnapFlagRate, 1)
        XCTAssertGreaterThan(loose.preSnapFlagRate, 1)
        XCTAssertEqual(loose.preSnapFlagRate - teacher.preSnapFlagRate, 0.25, accuracy: 0.01)
    }

    func testADisciplinedClubDrawsFewerPreSnapFlagsOverTheSameGames() throws {
        let clubs = Career(seed: 64511).clubs
        var flags = [0.46: 0, 0.93: 0]
        for grade in [0.46, 0.93] {
            for seed in 1...160 {
                var home = clubs[seed % 32]
                let away = clubs[(seed + 7) % 32]
                home.plan.discipline = grade
                var game = try FootballGame(home: home, away: away, seed: UInt64(seed))
                let record = game.finish()
                flags[grade, default: 0] += record.preSnapFlags(on: home.id)
                let all = record.events.filter { $0.preSnapFoul != nil }.count
                XCTAssertEqual(record.preSnapFlags(on: home.id) + record.preSnapFlags(on: away.id), all)
            }
        }
        XCTAssertLessThan(try XCTUnwrap(flags[0.93]), try XCTUnwrap(flags[0.46]))
    }

    func testASoundTeacherProtectsTheBallOnTheSameGames() throws {
        var teacher = StaffPlan(offense: .quick, defense: .press), loose = teacher, ordinary = teacher
        XCTAssertEqual(ordinary.fumbleRate, 1)
        ordinary.discipline = 0.695
        XCTAssertEqual(ordinary.fumbleRate, 1, accuracy: 1e-12)
        teacher.discipline = 0.93
        loose.discipline = 0.46
        XCTAssertEqual(teacher.fumbleRate, 0.79, accuracy: 0.01)
        XCTAssertEqual(loose.fumbleRate, 1.21, accuracy: 0.01)
        let clubs = Career(seed: 64511).clubs
        var fumbles = [0.46: 0, 0.93: 0]
        for grade in [0.46, 0.93] {
            for seed in 1...320 {
                var home = clubs[seed % 32]
                let away = clubs[(seed + 7) % 32]
                home.plan.discipline = grade
                var game = try FootballGame(home: home, away: away, seed: UInt64(seed))
                // Fumbles by the home offense: its own carriers, not the returns it covers.
                fumbles[grade, default: 0] += game.finish().events.filter {
                    $0.offenseID == home.id && $0.contactFumble != nil && $0.kind != .punt && $0.kind != .kickoff && $0.kind != .interception
                }.count
            }
        }
        XCTAssertLessThan(try XCTUnwrap(fumbles[0.93]), try XCTUnwrap(fumbles[0.46]))
    }

    func testTheWeeklyPlanCarriesTheHeadCoachsTeachingAndOlderPlansLoad() throws {
        let career = Career(seed: 64511)
        let fixture = try XCTUnwrap(career.schedule.first)
        let head = try XCTUnwrap(career.staffOffice?.staffs[fixture.home].first { $0.role == .head })
        let plan = career.weeklyPlan(for: fixture.home, against: fixture.away).team.plan
        XCTAssertEqual(try XCTUnwrap(plan.discipline), Double(head.teaching) / 100, accuracy: 1e-9)
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(plan)) as? [String: Any])
        XCTAssertNotNil(fields.removeValue(forKey: "discipline"))
        let older = try JSONDecoder().decode(StaffPlan.self, from: JSONSerialization.data(withJSONObject: fields))
        XCTAssertEqual(older.preSnapFlagRate, 1)
    }
}
