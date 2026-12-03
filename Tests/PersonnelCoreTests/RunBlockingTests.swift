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

    func testEachBlockIsTimedOnItsOwnStreamAndFollowsWhatTheRunRecorded() throws {
        let clubs = Career(seed: 64513).clubs
        let group = Formation(attackers: try AvailableRoster(clubs[0]), defenders: try AvailableRoster(clubs[1]), nickel: false,
                              heavy: true, targetDraw: 0, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        var draw = RandomSource(seed: 4)
        let combination = RunFrontContact.Combination(in: group, random: &draw)
        let blocks = RunBlocking.assign(in: group, zone: true, optionGive: false, combination: combination, safetyDown: false)
        let timed = RunBlocking.time(blocks, in: group, read: nil, safetyDown: false, zone: true, seed: 77)
        XCTAssertEqual(timed.map(\.blockerID), blocks.map(\.blockerID))
        XCTAssertEqual(timed.map(\.kind), blocks.map(\.kind))
        XCTAssertEqual(timed, RunBlocking.time(blocks, in: group, read: nil, safetyDown: false, zone: true, seed: 77))
        XCTAssertNotEqual(timed, RunBlocking.time(blocks, in: group, read: nil, safetyDown: false, zone: true, seed: 78))
        for block in timed {
            let contact = try XCTUnwrap(block.contactTenths)
            XCTAssertGreaterThanOrEqual(contact, 2)
            if let shed = block.shedTenths { XCTAssertTrue((contact...60).contains(shed)) }
        }
        // A climb reaches the second level later than a man on the line is reached.
        let climb = try XCTUnwrap(timed.first { $0.kind == .climb }), edge = try XCTUnwrap(timed.first { $0.kind == .edge })
        XCTAssertGreaterThan(try XCTUnwrap(climb.contactTenths), try XCTUnwrap(edge.contactTenths))
        // Dropping one block leaves every other block's timing as it was.
        XCTAssertEqual(Array(timed.dropFirst()), RunBlocking.time(Array(blocks.dropFirst()), in: group, read: nil, safetyDown: false,
                                                                   zone: true, seed: 77))

        // The run's own record wins: a sealed climb is never shed, an unsealed one is shed by the linebacker's contact,
        // and a front defender who beat his blocker to the runner was off the block by then.
        let climber = try XCTUnwrap(blocks.first { $0.blockerID == combination.climber.id })
        var read = RunRead(space: 0, zone: true, back: group.back, draw: 0.5)
        read.climbingBlock = ClimbingRunBlock(blockerID: climber.blockerID, linebackerID: climber.defenderID, blockerSealed: true,
                                              exchangeTenths: 12, contactTenths: nil)
        func job(_ read: RunRead, _ id: Int) -> RunBlock? {
            RunBlocking.time(blocks, in: group, read: read, safetyDown: false, zone: true, seed: 77).first { $0.blockerID == id }
        }
        XCTAssertNil(job(read, climber.blockerID)?.shedTenths)
        read.climbingBlock = ClimbingRunBlock(blockerID: climber.blockerID, linebackerID: climber.defenderID, blockerSealed: false,
                                              exchangeTenths: 12, contactTenths: 13)
        XCTAssertLessThanOrEqual(try XCTUnwrap(job(read, climber.blockerID)?.shedTenths), 13)
        read.climbingBlock = nil
        read.firstContact = RunRead.Contact(defenderID: group.edge.id, escaped: false, yardsFromLine: -1,
            block: RunRead.Contact.Block(blockerID: group.tackle.id, exchangeTenths: 12, contactTenths: 11, beatenAtExchange: true))
        XCTAssertLessThanOrEqual(try XCTUnwrap(job(read, group.tackle.id)?.shedTenths), 11)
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
                for block in blocks {
                    let contact = try XCTUnwrap(block.contactTenths)
                    if let shed = block.shedTenths { XCTAssertTrue((contact...60).contains(shed)) } else { seen.insert("held") }
                    if let climb = play.runRead?.climbingBlock, climb.blockerID == block.blockerID, climb.linebackerID == block.defenderID {
                        XCTAssertEqual(block.shedTenths == nil, climb.blockerSealed)
                    }
                }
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
        XCTAssertEqual(seen.subtracting(["held"]), ["handoff", "option give", "wide zone", "downhill"])
        // An older play has none.
        let older = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(
            PlayEvent(id: 0, quarter: 1, seconds: 900, offenseID: 1, down: 1, toGo: 10, spot: 25, kind: .run, yards: 3)))
        XCTAssertNil(older.runBlocks)
    }
}
