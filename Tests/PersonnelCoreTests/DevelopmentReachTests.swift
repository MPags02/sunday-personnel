import XCTest
@testable import PersonnelCore

/// Coaching and scheme fit decide how much of his ceiling a player reaches, not only how fast (#331).
final class DevelopmentReachTests: XCTestCase {
    private func starterLine() -> PlayerLine {
        var line = PlayerLine()
        line.snaps = 1_000
        return line
    }

    private func coach(_ game: Career, teaching: Int) throws -> StaffMember {
        var member = try XCTUnwrap(game.staffMember(.development, club: 0))
        member.teaching = teaching
        member.specialty = .k
        return member
    }

    /// Five seasons as a full-time starter from the same draws; the grade he ends at.
    private func career(_ prospect: Athlete, plan: StaffPlan, coach: StaffMember) -> Athlete {
        var player = prospect, random = RandomSource(seed: 33_100 &+ UInt64(prospect.id))
        for _ in 0..<5 {
            player.age += 1
            DevelopmentWork.train(&player, season: starterLine(), local: starterLine(), plan: plan, coach: coach,
                                  shareAway: 0, recovering: false, random: &random)
        }
        return player
    }

    private func youngProspects(_ game: Career) throws -> [Athlete] {
        let board = try XCTUnwrap(game.draft?.board).map(\.athlete)
        let young = board.filter { $0.age <= 22 && ![.k, .p].contains($0.position) }
        XCTAssertGreaterThan(young.count, 60)
        return young
    }

    func testAStrongCoachAndAGoodFitLiftAStartersPeakByAFewPoints() throws {
        let game = Career(seed: 33_101)
        let plans = game.clubs.map(\.plan)
        let strong = try coach(game, teaching: 85), weak = try coach(game, teaching: 45)
        var gap = 0.0, count = 0.0
        for prospect in try youngProspects(game) {
            XCTAssertEqual(prospect.ceilingAllowsForSituation, true)
            let ceiling = try XCTUnwrap(prospect.ceiling)
            let fits = plans.map { DevelopmentReach.fit(of: prospect, ceiling: ceiling, in: PlayerRole.preferred(at: prospect.position, in: $0)) }
            let best = plans[fits.indices.max { fits[$0] < fits[$1] }!], worst = plans[fits.indices.min { fits[$0] < fits[$1] }!]
            let good = career(prospect, plan: best, coach: strong), poor = career(prospect, plan: worst, coach: weak)
            for skill in PersonnelSkill.allSkills {
                XCTAssertLessThanOrEqual(good.skills[keyPath: skill.key], ceiling[keyPath: skill.key] + 0.0001, "Never past the ceiling")
            }
            gap += good.skills.grade(at: prospect.position) - poor.skills.grade(at: prospect.position)
            count += 1
        }
        XCTAssertGreaterThan(gap / count, 3, "The situation changes where a starter ends up")
        XCTAssertLessThan(gap / count, 7, "but by a few points, not a different player")
    }

    func testAnOlderSavesCeilingIsStillReachedAsBefore() throws {
        let game = Career(seed: 33_102)
        let weak = try coach(game, teaching: 45)
        var older = 0.0, current = 0.0
        for prospect in try youngProspects(game).prefix(40) {
            var saved = prospect
            saved.ceilingAllowsForSituation = nil
            let plan = game.clubs[0].plan
            older += career(saved, plan: plan, coach: weak).skills.grade(at: prospect.position)
            current += career(prospect, plan: plan, coach: weak).skills.grade(at: prospect.position)
        }
        XCTAssertGreaterThan(older, current, "Without the margin, weak coaching only slows him down")
    }

    func testARoleBuiltOnHisBestSkillsFitsBetter() throws {
        var receiver = try XCTUnwrap(Career(seed: 33_103).clubs[0].depth(at: .wr).first)
        let fast = Skills(power: 60, speed: 92, technique: 80, awareness: 65, hands: 66, stamina: 75)
        receiver.skills = fast
        let roles = PlayerRole.options(at: .wr)
        let stretcher = try XCTUnwrap(roles.first { $0.name == "Field stretcher" })
        let possession = try XCTUnwrap(roles.first { $0.name == "Possession receiver" })
        XCTAssertGreaterThan(DevelopmentReach.fit(of: receiver, ceiling: fast, in: stretcher), 0.5)
        XCTAssertLessThan(DevelopmentReach.fit(of: receiver, ceiling: fast, in: possession), 0.5)
        XCTAssertEqual(DevelopmentReach.shortfall(.technique, ceiling: 80, position: .wr, quality: 1), 0)
        XCTAssertGreaterThan(DevelopmentReach.shortfall(.technique, ceiling: 80, position: .wr, quality: 0),
                             DevelopmentReach.shortfall(.technique, ceiling: 95, position: .wr, quality: 0),
                             "Less is out of reach where room is scarce")
    }

    func testAnOrdinarySituationReachesTheRoomATypicalCareerHad() throws {
        let game = Career(seed: 33_104)
        for prospect in try youngProspects(game).prefix(40) {
            let ceiling = try XCTUnwrap(prospect.ceiling)
            let ordinary = DevelopmentReach.ordinaryReach(ceiling, position: prospect.position)
            XCTAssertGreaterThanOrEqual(ordinary.grade(at: prospect.position), prospect.skills.grade(at: prospect.position) - 0.0001)
            XCTAssertLessThan(ordinary.grade(at: prospect.position), ceiling.grade(at: prospect.position))
        }
    }
}
