import Foundation
import XCTest
@testable import PersonnelCore

final class RunBlockingTests: XCTestCase {
    func testTheCallAssignsEachBoxDefenderOnceFromTheFormationAndTheDoubleTeam() throws {
        let clubs = Career(seed: 64513).clubs
        var seen = Set<String>()
        for (nickel, heavy, leftEdge) in [(false, false, true), (false, true, false), (true, false, true), (true, true, false)] {
            let group = Formation(attackers: try AvailableRoster(clubs[0]), defenders: try AvailableRoster(clubs[1]), nickel: nickel,
                                  heavy: heavy, targetDraw: 0, leftEdge: leftEdge, offensiveWear: [:], defensiveWear: [:])
            let left = group.tackle.id == group.offense[2].id
            var draw = RandomSource(seed: 9)
            for _ in 0..<6 {
                let combination = RunFrontContact.Combination(in: group, random: &draw)
                for (zone, optionGive, safetyDown) in [(true, false, false), (false, false, true), (true, true, false), (false, true, true)] {
                    let blocks = RunBlocking.assign(in: group, zone: zone, optionGive: optionGive, combination: combination,
                                                    safetyDown: safetyDown)
                    XCTAssertEqual(blocks, RunBlocking.assign(in: group, zone: zone, optionGive: optionGive, combination: combination,
                                                              safetyDown: safetyDown), "No draw: the same call gives the same jobs.")
                    XCTAssertEqual(Set(blocks.map(\.blockerID)).count, blocks.count)
                    XCTAssertEqual(Set(blocks.map(\.defenderID)).count, blocks.count)
                    let blockers = Set(group.offense[2...].map(\.id)), defenders = Set(group.defense.map(\.id))
                    XCTAssertTrue(blocks.allSatisfy { blockers.contains($0.blockerID) && defenders.contains($0.defenderID) })
                    func job(_ blocker: Athlete) -> RunBlock? { blocks.first { $0.blockerID == blocker.id } }
                    // The engine's own matchups: the tackle on the end and the double team's anchor on the shaded tackle.
                    if optionGive {
                        XCTAssertNil(blocks.first { $0.defenderID == group.edge.id }, "The read end is left for the quarterback.")
                        XCTAssertEqual(job(group.tackle)?.kind, .climb)
                    } else {
                        XCTAssertEqual(job(group.tackle), RunBlock(blockerID: group.tackle.id, defenderID: group.edge.id, kind: .edge))
                    }
                    XCTAssertEqual(job(combination.anchor), RunBlock(blockerID: combination.anchor.id, defenderID: combination.tackle.id, kind: .combo))
                    // The climber takes the linebacker nearest the double team.
                    let fitters = RunFitArrival.fitters(in: group, safetyDown: safetyDown)
                    let inside = try XCTUnwrap(fitters.min { abs($0.width) < abs($1.width) })
                    XCTAssertEqual(job(combination.climber)?.defenderID, group.defense[inside.slot].id)
                    XCTAssertEqual(job(combination.climber)?.kind, .climb)
                    let backsideGuard = group.offense[left ? 5 : 3], backsideTackle = group.offense[left ? 6 : 2]
                    let backsideDT = group.defense[left ? 1 : 2]
                    if zone {
                        XCTAssertEqual(job(backsideGuard), RunBlock(blockerID: backsideGuard.id, defenderID: backsideDT.id, kind: .cutoff))
                        seen.insert("zone cutoff")
                    } else {
                        XCTAssertEqual(job(backsideGuard)?.kind, .pull)
                        XCTAssertEqual(job(backsideTackle), RunBlock(blockerID: backsideTackle.id, defenderID: backsideDT.id, kind: .cutoff))
                        // He pulls to the widest playside second-level defender nobody else has.
                        let pulled = try XCTUnwrap(job(backsideGuard)).defenderID
                        let slot = try XCTUnwrap(group.defense.firstIndex { $0.id == pulled })
                        XCTAssertTrue(fitters.contains { $0.slot == slot })
                        seen.insert("pull")
                    }
                    // An attached end on the play side works up to the second level.
                    let playsideSlot = left ? 9 : 10
                    if group.personnel.offenseSlots.indices.contains(playsideSlot), group.personnel.offenseSlots[playsideSlot] == .te,
                       let end = job(group.offense[playsideSlot]) {
                        XCTAssertEqual(end.kind, .climb)
                        seen.insert("playside end")
                    }
                    // Whoever the box has beyond the blockers is left unblocked, never double counted.
                    let box = Set(group.defense[0...3].map(\.id) + fitters.map { group.defense[$0.slot].id })
                    XCTAssertTrue(Set(blocks.map(\.defenderID)).isSubset(of: box))
                    if box.count > blocks.count { seen.insert("unblocked") }
                }
            }
        }
        XCTAssertEqual(seen, ["zone cutoff", "pull", "playside end", "unblocked"])
    }

    func testLiveHandoffsChartTheirJobsAndOtherRunsDoNot() throws {
        let league = Career(seed: 64513)
        var seen = Set<String>()
        for seed in UInt64(1)...40 {
            var match = try FootballGame(home: league.clubs[Int(seed) % 32], away: league.clubs[Int(seed + 3) % 32], seed: seed)
            let game = match.finish()
            for play in game.events {
                guard let blocks = play.runBlocks else {
                    if play.chartedHandoff == true, play.shortYardage == nil, play.receiverMotion?.handoff != true,
                       play.kind == .run { XCTFail("A charted handoff without a short-yardage front has assignments") }
                    continue
                }
                XCTAssertNotNil(play.handoffConcept)
                XCTAssertNil(play.sneak)
                XCTAssertNotEqual(play.readOption?.kept, true)
                XCTAssertNil(play.shortYardage)
                XCTAssertEqual(Set(blocks.map(\.blockerID)).count, blocks.count)
                XCTAssertEqual(Set(blocks.map(\.defenderID)).count, blocks.count)
                XCTAssertTrue(blocks.allSatisfy { play.offensiveUnit.contains($0.blockerID) && play.defensiveUnit.contains($0.defenderID) })
                XCTAssertFalse(blocks.contains { $0.blockerID == play.carrierID })
                // The recorded front-side matchup is one of the charted jobs.
                if let block = play.runRead?.firstContact?.block {
                    XCTAssertTrue(blocks.contains { $0.blockerID == block.blockerID })
                }
                seen.insert(play.readOption == nil ? "handoff" : "option give")
                seen.insert(play.handoffConcept == .wideZone ? "wide zone" : "downhill")
            }
            // Saved gamebooks keep the assignments.
            let decoded = try JSONDecoder().decode(GameRecord.self, from: JSONEncoder().encode(game))
            XCTAssertEqual(decoded.events.map(\.runBlocks), game.events.map(\.runBlocks))
        }
        XCTAssertEqual(seen, ["handoff", "option give", "wide zone", "downhill"])
        // An older play has none.
        let older = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(
            PlayEvent(id: 0, quarter: 1, seconds: 900, offenseID: 1, down: 1, toGo: 10, spot: 25, kind: .run, yards: 3)))
        XCTAssertNil(older.runBlocks)
    }
}
