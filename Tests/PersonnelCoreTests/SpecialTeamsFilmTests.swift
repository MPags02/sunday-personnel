import XCTest
@testable import PersonnelCore

/// #258: the special-teams coordinator's adaptation is how well he reads and uses the opposing return film. He trusts
/// it after fewer returns, weak returners count as well as dangerous ones, and the film steers the kickoff aim, the punt
/// aim and the punt-return call.
final class SpecialTeamsFilmTests: XCTestCase {
    private func setAdaptation(_ career: inout Career, club: Int, _ value: Int) throws {
        let index = try XCTUnwrap(career.staffOffice?.staffs[club].firstIndex { $0.role == .special })
        career.staffOffice?.staffs[club][index].adaptation = value
    }

    func testAnAdaptableCoordinatorTrustsTheReturnFilmSoonerAndReadsWeakReturnersToo() throws {
        var career = Career(seed: 4709)
        let rival = career.clubs[1]
        let strong = rival.depth(at: .wr)[0].id, weak = rival.depth(at: .wr)[1].id
        var good = PlayerLine(), poor = PlayerLine()
        good.returnBreakdown = ReturnBreakdown()
        good.returnBreakdown?.punts = ReturnLine(attempts: 6, yards: 120, touchdowns: 0)
        good.returnBreakdown?.kickoffs = ReturnLine(attempts: 5, yards: 150, touchdowns: 0)
        poor.returnBreakdown = ReturnBreakdown()
        poor.returnBreakdown?.punts = ReturnLine(attempts: 6, yards: 24, touchdowns: 0)
        career.teamStatistics = [1: [strong: good, weak: poor]]
        func film(_ adaptation: Int) throws -> (punt: Double, weak: Double, kick: Double) {
            try setAdaptation(&career, club: 0, adaptation)
            let plan = career.weeklyPlan(for: 0, against: 1).team.plan
            return (try XCTUnwrap(plan.opponentPuntReturns?[strong]), try XCTUnwrap(plan.opponentPuntReturns?[weak]),
                    try XCTUnwrap(plan.opponentKickReturns?[strong]))
        }
        let sharp = try film(93), ordinary = try film(70), rigid = try film(46)
        XCTAssertEqual(ordinary.punt, (120 - 60) / (6 + 12.0), accuracy: 1e-9)
        XCTAssertEqual(ordinary.kick, (150 - 5 * OrdinaryKickoff.ordinaryReturn) / (5 + 12.0), accuracy: 1e-9)
        XCTAssertEqual(sharp.punt, 60 / (6 + 12 * 0.70 / 0.93), accuracy: 1e-9)
        XCTAssertGreaterThan(sharp.punt, ordinary.punt)
        XCTAssertGreaterThan(ordinary.punt, rigid.punt)
        XCTAssertLessThan(ordinary.weak, 0, "a weak returner's film is kept, below ordinary")
        XCTAssertLessThan(sharp.weak, ordinary.weak)
    }

    func testThePuntAimKicksToAWeakReturnerAndAwayFromADangerousOne() throws {
        let clubs = Career(seed: 9200).clubs
        let punter = try XCTUnwrap(clubs[0].depth(at: .p).first), returner = clubs[1].depth(at: .wr)[0]
        var avoid = [0, 0, 0]
        for seed in UInt64(1)...4_000 {
            for (index, film) in [-3.0, 0.0, 3.0].enumerated() {
                let placed = PuntPlacement.flight(punter: punter, returner: returner, returnerSpeed: 80, gunnerSpeed: 60,
                                                  recentReturns: film, distance: 45, spot: 30, directional: false,
                                                  protectingLead: false, seed: seed)
                if placed.chart.aim == .avoidReturn { avoid[index] += 1 }
            }
        }
        XCTAssertLessThan(avoid[0], avoid[1], "film of a weak returner lowers the urge to kick away from him")
        XCTAssertLessThan(avoid[1], avoid[2])
    }

    func testTheKickoffAimUsesTheKickingStaffsReadAndFilmOfTheReturner() throws {
        let clubs = Career(seed: 9200).clubs
        let kicker = try XCTUnwrap(clubs[0].depth(at: .k).first), returner = clubs[1].depth(at: .wr)[0]
        let blockers = Array(clubs[1].players.prefix(10)), coverage = Array(clubs[0].players.prefix(10))
        func kick(film: Double, weight adaptation: Double, readSpeed: Double?) -> OrdinaryKickoff {
            var plan = clubs[0].plan
            plan.specialTeamsAdaptation = adaptation
            plan.opponentKickReturns = [returner.id: film]
            return OrdinaryKickoff(kicker: kicker, returner: returner, blockers: blockers, coverage: coverage, staff: plan,
                                   quarter: 1, seconds: 900, kickingLead: 0) { player in
                guard player.id == returner.id, let readSpeed else { return player.skills }
                var seen = player.skills
                seen.speed = readSpeed
                return seen
            }
        }
        let plain = kick(film: 0, weight: 0.70, readSpeed: nil)
        XCTAssertEqual(kick(film: 0, weight: 0.70, readSpeed: returner.skills.speed + 10).expectedByKickingStaff,
                       plain.expectedByKickingStaff + 1.5, accuracy: 1e-9, "the staff's read, not the true rating")
        XCTAssertEqual(kick(film: 4, weight: 0.70, readSpeed: nil).expectedByKickingStaff, plain.expectedByKickingStaff + 4, accuracy: 1e-9)
        XCTAssertEqual(kick(film: 4, weight: 0.93, readSpeed: nil).expectedByKickingStaff,
                       plain.expectedByKickingStaff + 4 * 0.93 / 0.70, accuracy: 1e-9)
        XCTAssertEqual(kick(film: -4, weight: 0.70, readSpeed: nil).expectedByKickingStaff, plain.expectedByKickingStaff - 4, accuracy: 1e-9)

        func deepShare(_ k: OrdinaryKickoff) -> Double {
            var deep = 0
            for seed in UInt64(1)...3_000 {
                var random = RandomSource(seed: seed)
                if k.play(random: &random).chart.call == .deep { deep += 1 }
            }
            return Double(deep) / 3_000
        }
        let dangerous = deepShare(kick(film: 6, weight: 0.93, readSpeed: nil))
        let weak = deepShare(kick(film: -6, weight: 0.93, readSpeed: nil))
        // The landing-zone share is capped near 98.5%, so a weak returner can only match an ordinary one there.
        XCTAssertGreaterThan(dangerous, deepShare(plain))
        XCTAssertLessThanOrEqual(weak, deepShare(plain), "a weak returner gets the ball in the landing zone at least as often")
        XCTAssertLessThan(weak, dangerous)
    }

    func testThePuntReturnCallFollowsTheGunnerFilmByTheCoordinatorsAdaptation() throws {
        let clubs = Career(seed: 9200).clubs
        let coverage = Array(clubs[0].players.prefix(11)), returning = Array(clubs[1].players.prefix(11))
        func helpShare(gunner: Double, weight: Double) -> Double {
            var helped = 0
            for seed in UInt64(1)...4_000 {
                let call = PuntRelease.assignments(coverage: coverage, returning: returning, spot: 30, aggression: 0.5, read: { player in
                    var seen = player.skills
                    seen.speed = gunner; seen.technique = gunner; seen.power = gunner
                    return seen
                }, filmWeight: weight, seed: seed)
                if call.left || call.right { helped += 1 }
            }
            return Double(helped) / 4_000
        }
        // A rigid coordinator's call barely changes with the gunners on film; an adaptable one's changes more.
        let rigidSpread = helpShare(gunner: 95, weight: 0.46 / 0.70) - helpShare(gunner: 45, weight: 0.46 / 0.70)
        let sharpSpread = helpShare(gunner: 95, weight: 0.93 / 0.70) - helpShare(gunner: 45, weight: 0.93 / 0.70)
        XCTAssertGreaterThan(rigidSpread, 0)
        XCTAssertGreaterThan(sharpSpread, rigidSpread)
    }
}
