import XCTest
@testable import PersonnelCore

final class BlitzTests: XCTestCase {
    func testRusherCoverageProtectionAndSavedSacksAgree() throws {
        let league = Career(seed: 64513)
        var rushPositions = Set<Position>(), sacks = 0, free = 0, pickups = 0, rotations = 0
        for i in 0..<32 {
            let offense = league.clubs[i]
            var defense = league.clubs[(i + 1) % 32]
            defense.plan.blitzRate = 0.60
            var game = try FootballGame(home: offense, away: defense, seed: UInt64(42400 + i))
            let record = game.finish()
            let positions = Dictionary(uniqueKeysWithValues: defense.players.map { ($0.id, $0.position) })
            for snap in record.events where snap.offenseID == offense.id {
                guard let pass = snap.pass, let call = pass.blitz else { continue }
                XCTAssertTrue(snap.defensiveUnit.contains(call.rusherID))
                XCTAssertNotEqual(snap.coverID, call.rusherID)
                XCTAssertNotEqual(pass.secondRead?.defenderID, call.rusherID)
                XCTAssertNotEqual(pass.outletCoverage?.defenderID, call.rusherID)
                if let cover = call.rotationID {
                    XCTAssertTrue(snap.defensiveUnit.contains(cover))
                    XCTAssertNotEqual(cover, call.rusherID)
                    rotations += 1
                }
                if call.helperPicksUp {
                    XCTAssertEqual(pass.pickup?.playerID, call.blockerID)
                    XCTAssertEqual(snap.pickupOpponentID, call.rusherID)
                    pickups += 1
                }
                if call.arrivedFirst {
                    XCTAssertEqual(snap.rusherID, call.rusherID)
                    XCTAssertEqual(snap.blockerID, call.blockerID)
                    if call.blockerID == nil { XCTAssertNil(snap.sackAllowedBy); free += 1 }
                    if snap.kind == .sack {
                        XCTAssertEqual(snap.defenderID, try XCTUnwrap(pass.sackFinish).firstID)
                        XCTAssertTrue(snap.defensiveUnit.contains(try XCTUnwrap(snap.defenderID)))
                        if let pos = positions[call.rusherID] { rushPositions.insert(pos) }
                        let saved = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(snap))
                        XCTAssertEqual(saved.sackResponsibility, snap.sackResponsibility)
                        XCTAssertEqual(saved.film(name: String.init).credits, snap.film(name: String.init).credits)
                        XCTAssertEqual(saved.film(name: String.init).chart, snap.film(name: String.init).chart)
                        sacks += 1
                    }
                }
            }
        }
        XCTAssertTrue(rushPositions.contains(.lb))
        XCTAssertGreaterThan(sacks, 0)
        XCTAssertGreaterThan(free, 0)
        XCTAssertGreaterThan(pickups, 0)
        XCTAssertGreaterThan(rotations, 0)
    }

    /// A free fifth rusher can be answered with a sight adjustment, but only when both players see it (#28).
    func testHotAnswersOnlyMeetFreeRushersAndComeOutEarly() throws {
        let league = Career(seed: 64513)
        var hot = 0, missed = 0, hotTime = 0.0, missedTime = 0.0, hotSacks = 0, missedSacks = 0
        for i in 0..<32 {
            let offense = league.clubs[i]
            var defense = league.clubs[(i + 5) % 32]
            defense.plan.blitzRate = 0.70
            var game = try FootballGame(home: offense, away: defense, seed: UInt64(52800 + i))
            for snap in game.finish().events {
                guard let pass = snap.pass else { continue }
                guard pass.hotAnswer == true else {
                    if let call = pass.blitz, call.blockerID == nil, !call.helperPicksUp, pass.screen == nil {
                        missed += 1; missedTime += pass.actionTime
                        if snap.kind == .sack { missedSacks += 1 }
                    }
                    continue
                }
                let call = try XCTUnwrap(pass.blitz)
                XCTAssertNil(call.blockerID)
                XCTAssertFalse(call.helperPicksUp)
                XCTAssertNil(pass.screen)
                XCTAssertFalse(pass.lookedDeep)
                if pass.target == .underneath, pass.secondRead?.targeted != true, let air = pass.targetAirYards {
                    XCTAssertLessThanOrEqual(air, 6)
                }
                let saved = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(snap))
                XCTAssertEqual(saved.pass?.hotAnswer, true)
                hot += 1; hotTime += pass.actionTime
                if snap.kind == .sack { hotSacks += 1 }
            }
        }
        XCTAssertGreaterThan(hot, 20)
        XCTAssertGreaterThan(missed, 20)
        XCTAssertLessThan(hotTime / Double(hot), missedTime / Double(missed))
        XCTAssertLessThan(Double(hotSacks) / Double(hot), Double(missedSacks) / Double(missed))
    }

    /// A pressure built to outnumber one side leaves only a back kept in to reach the extra rusher (#311).
    func testAnOverloadBeatsTheSlideButNotABackKeptIn() throws {
        let league = Career(seed: 64513)
        var free = 0, pickedUp = 0
        for i in 0..<32 {
            let offense = league.clubs[i]
            var defense = league.clubs[(i + 9) % 32]
            defense.plan.blitzRate = 0.70
            var game = try FootballGame(home: offense, away: defense, seed: UInt64(61900 + i))
            var calls = [Int: PassMatchup]()
            game.observePass = { _, id, matchup, _ in calls[id] = matchup }
            for snap in game.finish().events {
                guard let call = snap.pass?.blitz, call.overload == true, let matchup = calls[snap.id] else { continue }
                let kept = try XCTUnwrap(matchup.blitz)
                XCTAssertTrue(kept.overload)
                if matchup.holdsOutlet == true {
                    XCTAssertTrue(call.helperPicksUp)
                    XCTAssertEqual(call.blockerID, matchup.outlet.id)
                    pickedUp += 1
                } else {
                    XCTAssertNil(call.blockerID)
                    free += 1
                }
                let saved = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(snap))
                XCTAssertEqual(saved.pass?.blitz?.overload, true)
            }
        }
        XCTAssertGreaterThan(free, 20)
        XCTAssertGreaterThan(pickedUp, 5)
    }
}
