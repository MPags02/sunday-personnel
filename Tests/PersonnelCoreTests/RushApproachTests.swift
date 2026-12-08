import XCTest
@testable import PersonnelCore

final class RushApproachTests: XCTestCase {
    func testNamedRushCannotThreatenBeforeReachingTheQuarterbacksSetPoint() throws {
        let teams = Career(seed: 33781).clubs
        var resolved = 0, limitedByTravel = 0, threwBeforeRush = 0
        for index in 0..<6 {
            var game = try FootballGame(home: teams[index], away: teams[index + 10], seed: UInt64(99071 + index))
            var calls = [Int: (PassMatchup, UInt64)]()
            game.observePass = { _, id, matchup, seed in calls[id] = (matchup, seed) }
            for event in game.finish().events {
                guard let pass = event.pass, let (matchup, seed) = calls[event.id], matchup.blitz == nil,
                      let front = matchup.rushPersonnel, let lane = pass.rushLane else { continue }
                let release = Passing.releaseTime(matchup.quarterback, window: pass.routeTime, disguise: Passing.disguise(matchup, deep: pass.lookedDeep))
                let threeStep = pass.hotAnswer == true
                    || Passing.threeStepDrop(matchup, deep: pass.lookedDeep, toMarker: pass.firstBreakAtMarker != nil, seed: seed)
                let depth = ThrowGeometry.pocket(airYards: 0, alignment: .slot, releaseTime: release, seed: seed,
                                               ownGoal: matchup.ownGoal, threeStep: threeStep).depthBehindLine
                let far = pass.farEdgeLed == true && lane == .edge ? matchup.farEdge?.rusher : nil
                // The second defensive tackle (#430) can lead the inside lane, from his own trip at the guard's width.
                let second = pass.secondInteriorLed == true && lane == .interior ? matchup.secondInterior?.rusher : nil
                let edgeWidth = far?.style.vertical ?? matchup.edgeWidth
                let width = lane == .edge ? 3.65 + 3.25 * edgeWidth
                    : (second != nil ? 1.1 : (matchup.interiorShade == true ? 1.75 : 1.1))
                let earliest = RushApproach.firstApproach(width: width, depth: depth,
                    rusher: lane == .edge ? far ?? front.edge : second ?? front.inside,
                    seed: far != nil ? seed ^ 0x6c1f20ed : second != nil ? seed ^ 0x4b9e : (lane == .edge ? seed : seed ^ 0x92e3))
                XCTAssertGreaterThanOrEqual(pass.pressureTime + 0.000001, earliest)
                if abs(pass.pressureTime - earliest) < 0.000001 { limitedByTravel += 1 }
                if !pass.pressured && pass.actionTime < pass.pressureTime { threwBeforeRush += 1 }
                resolved += 1
            }
        }
        XCTAssertGreaterThan(resolved, 75)
        XCTAssertGreaterThan(limitedByTravel, 0)
        XCTAssertGreaterThan(threwBeforeRush, 0)
    }

    func testFifthRusherTravelsFromHisOwnAlignmentEvenWhenProtectionMissesHim() throws {
        let teams = Career(seed: 33781).clubs
        var linebackers = 0, safeties = 0, unblocked = 0, pickedUp = 0, quickThrows = 0
        for index in 0..<14 {
            var game = try FootballGame(home: teams[index], away: teams[index + 15], seed: UInt64(99071 + index))
            var calls = [Int: (PassMatchup, UInt64)]()
            game.observePass = { _, id, matchup, seed in calls[id] = (matchup, seed) }
            for event in game.finish().events {
                guard let pass = event.pass, let (matchup, seed) = calls[event.id],
                      let blitz = matchup.blitz, let chart = pass.blitz else { continue }
                XCTAssertEqual(blitz.rusher.id, chart.rusherID)
                let release = Passing.releaseTime(matchup.quarterback, window: pass.routeTime, disguise: Passing.disguise(matchup, deep: pass.lookedDeep))
                let threeStep = pass.hotAnswer == true
                    || Passing.threeStepDrop(matchup, deep: pass.lookedDeep, toMarker: pass.firstBreakAtMarker != nil, seed: seed)
                let depth = ThrowGeometry.pocket(airYards: 0, alignment: .slot, releaseTime: release, seed: seed,
                                               ownGoal: matchup.ownGoal, threeStep: threeStep).depthBehindLine
                let earliest = RushApproach.firstApproach(width: blitz.alignment.width, depth: depth, rusher: blitz.rusher,
                                                          seed: seed ^ 0x3fbd2a71, alignmentDepth: blitz.alignment.depth)
                if !pass.pressured && pass.actionTime < earliest { quickThrows += 1 }
                guard chart.arrivedFirst else { continue }
                XCTAssertGreaterThanOrEqual(pass.pressureTime + 0.000001, earliest)
                if blitz.lane == .interior { linebackers += 1 } else { safeties += 1 }
                if blitz.blocker == nil { unblocked += 1 } else { pickedUp += 1 }
            }
        }
        XCTAssertGreaterThan(linebackers, 0)
        XCTAssertGreaterThan(safeties, 0)
        XCTAssertGreaterThan(unblocked, 0)
        XCTAssertGreaterThan(pickedUp, 0)
        XCTAssertGreaterThan(quickThrows, 0)
    }

    func testCleanRushStillHasToCoverTheDistanceFromTheLine() throws {
        let team = Career(seed: 64511).clubs[1]
        var rusher = try XCTUnwrap(team.depth(at: .edge).first)
        rusher.skills.speed = 65
        rusher.skills.power = 65
        var explosive = rusher
        explosive.skills.speed = 90
        explosive.skills.power = 88
        for seed in UInt64(0)..<36 {
            let wide = RushApproach.firstApproach(width: 6, depth: 8, rusher: rusher, seed: seed)
            XCTAssertGreaterThan(wide, RushApproach.firstApproach(width: 2, depth: 8, rusher: rusher, seed: seed))
            XCTAssertGreaterThan(wide, RushApproach.firstApproach(width: 6, depth: 5, rusher: rusher, seed: seed))
            XCTAssertGreaterThan(wide, RushApproach.firstApproach(width: 6, depth: 8, rusher: explosive, seed: seed))
        }
    }
}
