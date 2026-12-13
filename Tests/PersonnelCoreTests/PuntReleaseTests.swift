import Foundation
import XCTest
@testable import PersonnelCore

final class PuntReleaseTests: XCTestCase {
    func testOutsideBlockAndInsideHelpAffectOnlyTheirOwnAssignments() throws {
        let clubs = Career(seed: 9_191).clubs
        let kick = try AvailableRoster(clubs[0]), receive = try AvailableRoster(clubs[1])
        let coverage = kick.specialTeams(.puntCoverage, specialist: kick.specialist(.p))
        var returning = receive.specialTeams(.puntReturn, specialist: receive.returner(for: .punt))
        let original = returning
        func result(leftHelp: Bool = false, x: Double = -16, seed: UInt64 = 9_191) -> PuntRelease {
            PuntRelease.resolve(coverage: coverage, returning: returning, help: (leftHelp, false),
                                distance: 48, landingX: x, hang: 4.3, seed: seed)
        }
        var singleMargin = 0.0, doubleMargin = 0.0, weakerMargin = 0.0
        var beatDouble = false, delayed = false
        for seed in UInt64(1)...512 {
            returning[1].skills.technique = 90
            returning[9].skills.technique = 40
            let single = result(seed: seed), help = result(leftHelp: true, seed: seed)
            XCTAssertEqual(help.left.helperID, returning[3].id)
            XCTAssertEqual(help.right, single.right)
            singleMargin += single.left.margin
            doubleMargin += help.left.margin
            beatDouble = beatDouble || help.left.beatJam
            delayed = delayed || !help.left.beatJam
            returning[1].skills.technique = 40
            returning[9].skills.technique = 90
            let weaker = result(seed: seed)
            XCTAssertEqual(single.right, weaker.right)
            weakerMargin += weaker.left.margin
        }
        XCTAssertTrue(beatDouble && delayed)
        XCTAssertGreaterThan(doubleMargin, singleMargin)
        XCTAssertGreaterThan(singleMargin, weakerMargin)
        returning = original
        XCTAssertLessThan(result(x: -22).left.margin, result(x: 22).left.margin)
        XCTAssertLessThan(result(x: 22).right.margin, result(x: -22).right.margin)

        let doubled = result(leftHelp: true)
        XCTAssertEqual(doubled.left.helperID, returning[3].id)
        XCTAssertNil(doubled.right.helperID)
        XCTAssertTrue(doubled.usedOutside(returning[3].id))
        XCTAssertFalse(doubled.usedOutside(returning[4].id))
    }

    func testTheSameGunnersCloseMoreSpaceOnAShorterOrHigherPunt() throws {
        let clubs = Career(seed: 67531).clubs
        let kick = try AvailableRoster(clubs[0]), receive = try AvailableRoster(clubs[1])
        let coverage = kick.specialTeams(.puntCoverage, specialist: kick.specialist(.p))
        let returning = receive.specialTeams(.puntReturn, specialist: receive.returner(for: .punt))
        func arrival(_ distance: Int, hang: Double) -> PuntRelease {
            PuntRelease.resolve(coverage: coverage, returning: returning, help: (true, false),
                                distance: distance, landingX: -12, hang: hang, seed: 101)
        }
        let short = arrival(35, hang: 4.3), long = arrival(52, hang: 4.3)
        let high = arrival(52, hang: 4.9)
        for (placed, driven, heldUp) in [(short.left, long.left, high.left), (short.right, long.right, high.right)] {
            XCTAssertEqual(placed.gunnerID, driven.gunnerID)
            XCTAssertEqual(placed.blockerID, driven.blockerID)
            XCTAssertEqual(placed.helperID, driven.helperID)
            XCTAssertLessThan(placed.margin, driven.margin)
            XCTAssertLessThan(heldUp.margin, driven.margin)
        }
    }

    func testReturnerWeighsTheSameOpeningAgainstFieldPositionAndHisOwnRisk() {
        let left = PuntRelease.Matchup(gunnerID: 4, blockerID: 33, helperID: nil, beatJam: true, margin: 3)
        let right = PuntRelease.Matchup(gunnerID: 19, blockerID: 37, helperID: nil, beatJam: false, margin: 14)
        let release = PuntRelease(left: left, right: right)
        // A short gain is worth taking in the open field, but not around his own 12, where a hit can pin his offense.
        XCTAssertTrue(release.shouldSignal(at: 12, risk: 0.5))
        XCTAssertFalse(release.shouldSignal(at: 34, risk: 0.5))
        XCTAssertFalse(release.shouldSignal(at: 12, risk: 0.9))
        XCTAssertTrue(release.shouldSignal(at: 34, risk: 0.05))
    }

    func testReturnerTakesTheShortGainWhenTheGunnerArrivesWithTheBall() {
        func release(_ margin: Double) -> PuntRelease {
            PuntRelease(left: PuntRelease.Matchup(gunnerID: 4, blockerID: 33, helperID: nil, beatJam: true, margin: margin),
                        right: PuntRelease.Matchup(gunnerID: 19, blockerID: 37, helperID: nil, beatJam: false, margin: margin + 6))
        }
        XCTAssertEqual(release(9).returnSpace, 9 - PuntRelease.secureAndTurn)
        // Three yards away when the ball arrives, the gunner is on him as he tucks it, and a few yards are still there (#335).
        XCTAssertLessThan(release(3).returnSpace, 0)
        XCTAssertFalse(release(3).shouldSignal(at: 30, risk: 0.5))
        // A gunner already past the catch point leaves nothing, so he calls for the fair catch.
        XCTAssertTrue(release(-3).shouldSignal(at: 30, risk: 0.5))
        // A returner who takes chances still runs under that pressure.
        XCTAssertFalse(release(-3).shouldSignal(at: 30, risk: 1.0))
        // Real room is returned anywhere.
        XCTAssertFalse(release(9).shouldSignal(at: 12, risk: 0.5))
        // He reads the gunner while tracking the ball: a bad enough read flips the call either way.
        XCTAssertTrue(release(3).shouldSignal(at: 30, risk: 0.5, misread: -4))
        XCTAssertFalse(release(-3).shouldSignal(at: 30, risk: 0.5, misread: 6))
    }

    func testAwareReturnersMisreadTheGunnerByLess() {
        var steady = 0.0, shaky = 0.0
        for seed in UInt64(0)..<2_000 {
            steady += abs(PuntRelease.misread(awareness: 90, seed: seed))
            shaky += abs(PuntRelease.misread(awareness: 45, seed: seed))
        }
        XCTAssertLessThan(steady, shaky * 0.6)
    }

    func testFiledPuntsUseBothActualGunnersAndOnlyCommittedBlockers() throws {
        let clubs = Career(seed: 9_191).clubs
        var fair = false, doubled = false, solo = false, dead = false, ownReturn = false
        for seed in UInt64(1)...32 {
            var sim = try FootballGame(home: clubs[0], away: clubs[1], seed: seed)
            let saved = try JSONEncoder().encode(sim.finish())
            let book = try JSONDecoder().decode(GameRecord.self, from: saved)
            // A blocked punt (#336) never reaches the gunners or a placement.
            for p in book.events where p.kind == .punt && p.puntBlock == nil {
                let chart = try XCTUnwrap(p.puntChart)
                if chart.placement?.outOfBounds == true {
                    dead = true
                    XCTAssertNil(chart.release)
                    continue
                }
                guard let release = chart.release else {
                    XCTAssertGreaterThanOrEqual(p.spot + p.yards, 100)
                    continue
                }
                XCTAssertEqual([release.left.gunnerID, release.right.gunnerID], Array(p.offensiveUnit[2...3]))
                let assigned = [release.left.blockerID, release.right.blockerID, release.left.helperID, release.right.helperID].compactMap { $0 }
                XCTAssertEqual(Set(assigned).count, assigned.count)
                XCTAssertTrue(assigned.allSatisfy(p.defensiveUnit.dropFirst().contains))
                let shown = p.film(name: { "#\($0)" }).chart
                XCTAssertTrue(shown.contains { $0.label == "Left gunner" && $0.value.contains("#\(release.left.blockerID)") })
                if let helper = release.left.helperID ?? release.right.helperID {
                    doubled = true
                    XCTAssertTrue(shown.contains { $0.value.contains("+ #\(helper)") })
                } else { solo = true }
                if let signal = p.puntFairCatch {
                    XCTAssertEqual(signal.gunnerID, release.first.gunnerID)
                    fair = true
                }
                if let runner = p.returnerID {
                    XCTAssertEqual(runner, p.defensiveUnit[0])
                    ownReturn = true
                }
            }
            if fair && doubled && solo && dead && ownReturn { break }
        }
        XCTAssertTrue(fair && doubled && solo && dead && ownReturn)
        let old = try JSONDecoder().decode(PuntChart.self, from: Data(#"{"receivingClub":2,"kickingScore":7,"receivingScore":3}"#.utf8))
        XCTAssertNil(old.release)
    }

    /// #264: a catch near the sideline leaves the returner only the field side.
    func testTheSidelineTakesAwayTheReturnersOutsideRoom() throws {
        let clubs = Career(seed: 9_191).clubs
        let kick = try AvailableRoster(clubs[0]), receive = try AvailableRoster(clubs[1])
        let coverage = kick.specialTeams(.puntCoverage, specialist: kick.specialist(.p))
        let returning = receive.specialTeams(.puntReturn, specialist: receive.returner(for: .punt))
        var checked = 0
        for seed in UInt64(1)...256 {
            let release = PuntRelease.resolve(coverage: coverage, returning: returning, help: (false, false),
                                              distance: 48, landingX: 0, hang: 4.6, seed: seed)
            let margin = release.first.margin
            // In the middle of the field, or with the gunner closer than the sideline, nothing changes.
            XCTAssertEqual(release.returnSpace(toBoundary: 80.0 / 3.0), release.returnSpace)
            XCTAssertEqual(release.returnSpace(toBoundary: max(0, margin) + 1), release.returnSpace)
            guard margin > 6 else { continue }
            checked += 1
            // On the sideline he has half the room; a few yards in, the outside lane is cut to that width.
            XCTAssertEqual(release.returnSpace(toBoundary: 0), margin / 2 - PuntRelease.secureAndTurn, accuracy: 1e-9)
            XCTAssertEqual(release.returnSpace(toBoundary: 4), (margin + 4) / 2 - PuntRelease.secureAndTurn, accuracy: 1e-9)
            XCTAssertLessThan(release.returnSpace(toBoundary: 4), release.returnSpace)
        }
        XCTAssertGreaterThan(checked, 20)
    }

    /// #264 in play: with the gunner's closing space taken out, a return of a kick aimed at the sideline that
    /// stays in bounds gains less than a return of a kick aimed for distance, which usually lands inside the numbers.
    func testReturnsFromTheBoundaryRunShorterInPlayedGames() throws {
        var clubs = Career(seed: 26_401).clubs
        clubs[0].plan.directionalPunts = true
        clubs[1].plan.directionalPunts = true
        var sideline: [Double] = [], open: [Double] = []
        for seed in UInt64(1)...700 {
            var game = try FootballGame(home: clubs[0], away: clubs[1], seed: seed)
            for play in game.finish().events where play.kind == .punt && play.puntChart?.muff == nil
                && play.puntChart?.pursuit == nil && play.contactFumble == nil {
                guard let yards = play.returnYards, yards > 0, let chart = play.puntChart, let release = chart.release,
                      let aim = chart.placement?.aim else { continue }
                // The first stop gains 0.55 yard per yard of open space; compare what is left over.
                let residual = Double(yards) - 0.55 * release.returnSpace
                if aim == .sideline { sideline.append(residual) } else if aim == .distance { open.append(residual) }
            }
        }
        XCTAssertGreaterThan(sideline.count, 200)
        XCTAssertGreaterThan(open.count, 100)
        let mean = { (x: [Double]) in x.reduce(0, +) / Double(x.count) }
        XCTAssertLessThan(mean(sideline), mean(open) - 0.5, "\(sideline.count) sideline and \(open.count) open-field returns")
    }
}
