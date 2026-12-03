import Foundation
import XCTest
@testable import PersonnelCore

final class RunBlockingTests: XCTestCase {
    /// Checks the rules every handoff's assignments keep, whatever the call.
    static func checkRules(_ blocks: [RunBlock], unblocked: [Int], offense: [Int], defense: [Int], carrier: Int?) {
        XCTAssertEqual(Set(blocks.map(\.blockerID)).count, blocks.count, "A blocker has one job.")
        XCTAssertTrue(blocks.allSatisfy { offense.contains($0.blockerID) && defense.contains($0.defenderID) && $0.blockerID != carrier })
        let byDefender = Dictionary(grouping: blocks, by: \.defenderID)
        for (_, jobs) in byDefender where jobs.count > 1 {
            XCTAssertEqual(jobs.count, 2)
            XCTAssertTrue(jobs.contains { $0.kind == .combo || $0.kind == .chip }, "Two on one only in a double team or a chip.")
        }
        let targets = blocks.compactMap(\.climbsTo)
        XCTAssertEqual(Set(targets).count, targets.count)
        XCTAssertTrue(blocks.allSatisfy { $0.climbsTo == nil || $0.kind == .combo || $0.kind == .chip })
        XCTAssertTrue(Set(targets).isDisjoint(with: byDefender.keys))
        XCTAssertTrue(Set(unblocked).isDisjoint(with: Set(byDefender.keys).union(targets)))
        XCTAssertTrue(unblocked.allSatisfy { defense.contains($0) })
    }

    func testTheCallAssignsTheBoxByRuleWithDoubleTeamsChipsAndDefendersLeftAlone() throws {
        let clubs = Career(seed: 64513).clubs
        var seen = Set<String>()
        for (nickel, heavy, leftEdge) in [(false, false, true), (false, true, false), (true, false, true), (true, true, false)] {
            let group = Formation(attackers: try AvailableRoster(clubs[0]), defenders: try AvailableRoster(clubs[1]), nickel: nickel,
                                  heavy: heavy, targetDraw: 0, leftEdge: leftEdge, offensiveWear: [:], defensiveWear: [:])
            let left = group.tackle.id == group.offense[2].id
            func end(_ slot: Int) -> Athlete? {
                group.personnel.offenseSlots.indices.contains(slot) && group.personnel.offenseSlots[slot] == .te ? group.offense[slot] : nil
            }
            let playsideEnd = end(left ? 9 : 10), backsideEnd = end(left ? 10 : 9)
            let backsideGuard = group.offense[left ? 5 : 3], backsideTackle = group.offense[left ? 6 : 2]
            let backsideDT = group.defense[left ? 1 : 2], backsideEdge = group.defense[left ? 0 : 3]
            var draw = RandomSource(seed: 9)
            for _ in 0..<6 {
                let combination = RunFrontContact.Combination(in: group, random: &draw)
                for (zone, optionGive, safetyDown) in [(true, false, false), (false, false, true), (true, true, false), (false, true, true)] {
                    let scheme = RunBlocking.assign(in: group, zone: zone, optionGive: optionGive, combination: combination,
                                                    safetyDown: safetyDown)
                    let again = RunBlocking.assign(in: group, zone: zone, optionGive: optionGive, combination: combination,
                                                   safetyDown: safetyDown)
                    XCTAssertEqual(scheme.blocks, again.blocks, "No draw: the same call gives the same jobs.")
                    XCTAssertEqual(scheme.unblocked, again.unblocked)
                    let blocks = scheme.blocks, unblocked = scheme.unblocked
                    Self.checkRules(blocks, unblocked: unblocked, offense: group.offense[2...].map(\.id),
                                    defense: group.defense.map(\.id), carrier: group.back.id)
                    func job(_ blocker: Athlete?) -> RunBlock? { blocker.flatMap { b in blocks.first { $0.blockerID == b.id } } }
                    // The interior double team: anchor and climber on the shaded tackle, the climber leaving for the
                    // linebacker nearest it.
                    let fitters = RunFitArrival.fitters(in: group, safetyDown: safetyDown)
                    let inside = try XCTUnwrap(fitters.min { abs($0.width) < abs($1.width) })
                    XCTAssertEqual(job(combination.anchor), RunBlock(blockerID: combination.anchor.id, defenderID: combination.tackle.id, kind: .combo))
                    XCTAssertEqual(job(combination.climber), RunBlock(blockerID: combination.climber.id, defenderID: combination.tackle.id,
                                                                    kind: .combo, climbsTo: group.defense[inside.slot].id))
                    // The edge.
                    if optionGive {
                        XCTAssertTrue(unblocked.contains(group.edge.id), "The read end is left for the quarterback.")
                        XCTAssertEqual(job(group.tackle)?.kind, .climb)
                        seen.insert("read end")
                    } else if let playsideEnd {
                        if zone {
                            XCTAssertEqual(job(playsideEnd)?.kind, .combo)
                            XCTAssertEqual(job(group.tackle)?.defenderID, group.edge.id)
                            XCTAssertEqual(job(group.tackle)?.kind, .combo)
                            seen.insert("end and tackle double the edge")
                        } else {
                            XCTAssertEqual(job(playsideEnd), RunBlock(blockerID: playsideEnd.id, defenderID: group.edge.id, kind: .edge))
                            XCTAssertEqual(job(group.tackle)?.kind, .climb)
                            seen.insert("end on the edge")
                        }
                    } else {
                        XCTAssertEqual(job(group.tackle), RunBlock(blockerID: group.tackle.id, defenderID: group.edge.id, kind: .edge))
                    }
                    // The backside.
                    if zone {
                        XCTAssertEqual(job(backsideGuard), RunBlock(blockerID: backsideGuard.id, defenderID: backsideDT.id, kind: .cutoff))
                        XCTAssertEqual(job(backsideTackle), RunBlock(blockerID: backsideTackle.id, defenderID: backsideEdge.id, kind: .cutoff))
                        if let chip = job(backsideEnd) {
                            XCTAssertEqual(chip.kind, .chip)
                            XCTAssertEqual(chip.defenderID, backsideEdge.id)
                            XCTAssertNotNil(chip.climbsTo)
                            seen.insert("chip")
                        }
                        // Unless somebody was sent to him, the runner reads the backside second-level defender.
                        let cutback = try XCTUnwrap(fitters.min { $0.width * RunFitArrival.playSide(group) < $1.width * RunFitArrival.playSide(group) })
                        let id = group.defense[cutback.slot].id
                        XCTAssertTrue(unblocked.contains(id) || blocks.contains { $0.defenderID == id || $0.climbsTo == id })
                        if unblocked.contains(id) { seen.insert("cutback defender") }
                    } else {
                        XCTAssertEqual(job(backsideTackle), RunBlock(blockerID: backsideTackle.id, defenderID: backsideDT.id, kind: .cutoff))
                        if let pull = job(backsideGuard) {
                            XCTAssertEqual(pull.kind, .pull)
                            seen.insert("pull")
                        }
                        if backsideEnd == nil {
                            XCTAssertTrue(unblocked.contains(backsideEdge.id), "The backside end is left alone on a downhill run.")
                            seen.insert("backside end")
                        }
                    }
                    // Whoever the box has beyond the jobs and the defenders left alone is free, never double counted.
                    let box = Set(group.defense[0...3].map(\.id) + fitters.map { group.defense[$0.slot].id })
                    let covered = Set(blocks.map(\.defenderID) + blocks.compactMap(\.climbsTo) + unblocked)
                    XCTAssertTrue(covered.isSubset(of: box))
                    if box.count > covered.count { seen.insert("free") }
                }
            }
        }
        XCTAssertEqual(seen, ["read end", "end and tackle double the edge", "end on the edge", "chip", "cutback defender", "pull",
                              "backside end", "free"])
    }

    func testTheSecondLevelIsOrderedAndPlacedByThePlaySideAcrossTheField() throws {
        let clubs = Career(seed: 64513).clubs
        for leftEdge in [true, false] {
            let group = Formation(attackers: try AvailableRoster(clubs[0]), defenders: try AvailableRoster(clubs[1]), nickel: false,
                                  heavy: false, targetDraw: 0, leftEdge: leftEdge, offensiveWear: [:], defensiveWear: [:])
            let side = RunFitArrival.playSide(group)
            let fitters = RunFitArrival.fitters(in: group, safetyDown: false)
            // The fit lines them up across the field, whichever way the play goes.
            for fitter in fitters {
                XCTAssertEqual(RunBlocking.alignment(of: group.defense[fitter.slot], in: group, safetyDown: false)?.width, fitter.width)
            }
            // A downhill run pulls the backside guard to the playside-most linebacker nobody else has.
            var draw = RandomSource(seed: 3)
            let combination = RunFrontContact.Combination(in: group, random: &draw)
            let blocks = RunBlocking.assign(in: group, zone: false, optionGive: false, combination: combination, safetyDown: false).blocks
            let pull = try XCTUnwrap(blocks.first { $0.kind == .pull })
            let targeted = Set(blocks.compactMap(\.climbsTo) + blocks.map(\.defenderID))
            let others = Set(blocks.filter { $0.blockerID != pull.blockerID }.flatMap { [$0.defenderID] + ($0.climbsTo.map { [$0] } ?? []) })
            let candidates = fitters.filter { !others.contains(group.defense[$0.slot].id) }
            let widest = try XCTUnwrap(candidates.max { $0.width * side < $1.width * side })
            XCTAssertEqual(pull.defenderID, group.defense[widest.slot].id)
            XCTAssertTrue(targeted.contains(pull.defenderID))
        }
    }

    func testEachBlockIsTimedOnItsOwnStreamAndFollowsWhatTheRunRecorded() throws {
        let clubs = Career(seed: 64513).clubs
        let group = Formation(attackers: try AvailableRoster(clubs[0]), defenders: try AvailableRoster(clubs[1]), nickel: false,
                              heavy: true, targetDraw: 0, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        var draw = RandomSource(seed: 4)
        let combination = RunFrontContact.Combination(in: group, random: &draw)
        let blocks = RunBlocking.assign(in: group, zone: false, optionGive: false, combination: combination, safetyDown: false).blocks
        let timed = RunBlocking.time(blocks, in: group, read: nil, safetyDown: false, zone: false, seed: 77)
        XCTAssertEqual(timed.map(\.blockerID), blocks.map(\.blockerID))
        XCTAssertEqual(timed.map(\.kind), blocks.map(\.kind))
        XCTAssertEqual(timed, RunBlocking.time(blocks, in: group, read: nil, safetyDown: false, zone: false, seed: 77))
        XCTAssertNotEqual(timed, RunBlocking.time(blocks, in: group, read: nil, safetyDown: false, zone: false, seed: 78))
        for block in timed {
            let contact = try XCTUnwrap(block.contactTenths)
            XCTAssertGreaterThanOrEqual(contact, 2)
            if let shed = block.shedTenths { XCTAssertTrue((contact...60).contains(shed)) }
        }
        // A climb reaches the second level later than a man on the line is reached.
        let climb = try XCTUnwrap(timed.first { $0.kind == .climb }), edge = try XCTUnwrap(timed.first { $0.kind == .edge })
        XCTAssertGreaterThan(try XCTUnwrap(climb.contactTenths), try XCTUnwrap(edge.contactTenths))
        // The double team's climber stays until the first step is stopped and his linebacker commits, then works up to him.
        let up = try XCTUnwrap(timed.first { $0.climbsTo != nil && $0.kind == .combo })
        let leave = try XCTUnwrap(up.climbTenths)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(up.contactTenths), leave)
        XCTAssertGreaterThanOrEqual(leave, 6)
        XCTAssertTrue(timed.filter { $0.climbsTo == nil }.allSatisfy { $0.climbTenths == nil })
        // Two on one hold him at least as long as the anchor alone would.
        let anchorID = try XCTUnwrap(timed.first { $0.defenderID == up.defenderID && $0.blockerID != up.blockerID }).blockerID
        var longer = 0
        for seed in UInt64(1)...40 {
            let doubled = try XCTUnwrap(RunBlocking.time(blocks, in: group, read: nil, safetyDown: false, zone: false, seed: seed)
                .first { $0.blockerID == anchorID })
            let alone = try XCTUnwrap(RunBlocking.time(blocks.filter { $0.blockerID != up.blockerID }, in: group, read: nil,
                                                       safetyDown: false, zone: false, seed: seed).first { $0.blockerID == anchorID })
            XCTAssertGreaterThanOrEqual(doubled.shedTenths ?? 61, alone.shedTenths ?? 61)
            if (doubled.shedTenths ?? 61) > (alone.shedTenths ?? 61) { longer += 1 }
        }
        XCTAssertGreaterThan(longer, 0, "The help keeps him blocked longer on some snaps.")
        // Dropping a block nobody doubles with leaves every other block's timing as it was.
        let single = try XCTUnwrap(blocks.firstIndex { block in block.kind == .edge || block.kind == .cutoff })
        var fewer = blocks, fewerTimed = timed
        fewer.remove(at: single)
        fewerTimed.remove(at: single)
        XCTAssertEqual(fewerTimed, RunBlocking.time(fewer, in: group, read: nil, safetyDown: false, zone: false, seed: 77))

        // A backside end on wide zone chips briefly before working up.
        let zoneBlocks = RunBlocking.assign(in: group, zone: true, optionGive: false, combination: combination, safetyDown: false).blocks
        if let chip = RunBlocking.time(zoneBlocks, in: group, read: nil, safetyDown: false, zone: true, seed: 77).first(where: { $0.kind == .chip }) {
            let left = try XCTUnwrap(chip.climbTenths)
            XCTAssertGreaterThanOrEqual(try XCTUnwrap(chip.contactTenths), left)
            XCTAssertLessThanOrEqual(left, 20)
        }
        // The run's own record wins: a sealed climb is never shed, an unsealed one is shed by the linebacker's contact,
        // and a front defender who beat his blocker to the runner was off the block by then.
        let climber = try XCTUnwrap(blocks.first { $0.blockerID == combination.climber.id })
        var read = RunRead(space: 0, zone: true, back: group.back, draw: 0.5)
        read.climbingBlock = ClimbingRunBlock(blockerID: climber.blockerID, linebackerID: try XCTUnwrap(climber.climbsTo), blockerSealed: true,
                                              exchangeTenths: 12, contactTenths: nil)
        func job(_ read: RunRead, _ id: Int) -> RunBlock? {
            RunBlocking.time(blocks, in: group, read: read, safetyDown: false, zone: false, seed: 77).first { $0.blockerID == id }
        }
        XCTAssertNil(job(read, climber.blockerID)?.shedTenths)
        read.climbingBlock = ClimbingRunBlock(blockerID: climber.blockerID, linebackerID: try XCTUnwrap(climber.climbsTo), blockerSealed: false,
                                              exchangeTenths: 12, contactTenths: 30)
        let unsealed = try XCTUnwrap(job(read, climber.blockerID))
        XCTAssertLessThanOrEqual(try XCTUnwrap(unsealed.shedTenths), max(30, try XCTUnwrap(unsealed.contactTenths)))
        read.climbingBlock = nil
        let onEdge = try XCTUnwrap(blocks.first { $0.defenderID == group.edge.id })
        read.firstContact = RunRead.Contact(defenderID: group.edge.id, escaped: false, yardsFromLine: -1,
            block: RunRead.Contact.Block(blockerID: onEdge.blockerID, exchangeTenths: 12, contactTenths: 11, beatenAtExchange: true))
        XCTAssertLessThanOrEqual(try XCTUnwrap(job(read, onEdge.blockerID)?.shedTenths), 11)
    }

    func testABetterBlockerOpensTheLaneMostAtHisOwnGap() throws {
        let clubs = Career(seed: 64513).clubs
        let attackers = try AvailableRoster(clubs[0]), defenders = try AvailableRoster(clubs[1])
        let base = attackers.offensiveUnit(twoEnds: false, wear: [:])
        func group(_ unit: [Athlete]) -> Formation {
            Formation(attackers: attackers, defenders: defenders, nickel: false, heavy: false, targetDraw: 0, leftEdge: true,
                      offensiveWear: [:], defensiveWear: [:], selectedOffense: unit)
        }
        let plain = group(base)
        var draw = RandomSource(seed: 31)
        var nearGain = 0.0, farGain = 0.0, compared = 0
        for _ in 0..<60 {
            let approach = HandoffApproach(in: plain, zone: false, optionGive: false, underCenter: true, tired: 0, random: &draw)
            let combination = RunFrontContact.Combination(in: plain, random: &draw)
            let scheme = RunBlocking.assign(in: plain, zone: false, optionGive: false, combination: combination, safetyDown: false)
            func term(_ formation: Formation) -> Double {
                let timed = RunBlocking.time(scheme.blocks, in: formation, read: nil, safetyDown: false, zone: false, seed: 5, expected: true)
                return RunBlocking.laneTerm(timed, unblocked: scheme.unblocked, in: formation, safetyDown: false, approach: approach)
            }
            XCTAssertEqual(RunBlocking.time(scheme.blocks, in: plain, read: nil, safetyDown: false, zone: false, seed: 5, expected: true),
                           RunBlocking.time(scheme.blocks, in: plain, read: nil, safetyDown: false, zone: false, seed: 6, expected: true),
                           "The expected duels have no luck in them.")
            let track = approach.width * RunFitArrival.playSide(plain)
            // The lineman whose man is on the runner's track, and the one whose man is farthest from it.
            func gap(_ block: RunBlock) -> Double {
                let id = block.climbsTo ?? block.defenderID
                let player = (plain.defense + plain.offense).first { $0.id == id }!
                return abs(RunBlocking.alignment(of: player, in: plain, safetyDown: false)!.width - track)
            }
            let line = scheme.blocks.filter { block in plain.offense[2...6].contains { $0.id == block.blockerID } && block.climbsTo == nil }
            guard let near = line.min(by: { gap($0) < gap($1) }), let far = line.max(by: { gap($0) < gap($1) }),
                  gap(far) - gap(near) > 3.5, near.blockerID != far.blockerID else { continue }
            func boosted(_ id: Int) -> Formation {
                var unit = base
                let slot = unit.firstIndex { $0.id == id }!
                unit[slot].skills.power += 25
                unit[slot].skills.technique += 25
                unit[slot].skills.speed += 25
                return group(unit)
            }
            let start = term(plain)
            nearGain += term(boosted(near.blockerID)) - start
            farGain += term(boosted(far.blockerID)) - start
            compared += 1
        }
        XCTAssertGreaterThan(compared, 10)
        XCTAssertGreaterThan(nearGain, 0, "A stronger lineman at the point of attack holds his man longer.")
        XCTAssertGreaterThanOrEqual(farGain, 0)
        XCTAssertGreaterThan(nearGain, farGain * 2, "The same lineman matters far less away from the runner's track.")
    }

    func testDefendersLeftAloneByTheCallDoNotCountAgainstTheLineButAFreeDefenderDoes() throws {
        let clubs = Career(seed: 64513).clubs
        let group = Formation(attackers: try AvailableRoster(clubs[0]), defenders: try AvailableRoster(clubs[1]), nickel: false,
                              heavy: false, targetDraw: 0, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        var draw = RandomSource(seed: 8)
        let approach = HandoffApproach(in: group, zone: false, optionGive: false, underCenter: true, tired: 0, random: &draw)
        let combination = RunFrontContact.Combination(in: group, random: &draw)
        let scheme = RunBlocking.assign(in: group, zone: false, optionGive: false, combination: combination, safetyDown: false)
        let timed = RunBlocking.time(scheme.blocks, in: group, read: nil, safetyDown: false, zone: false, seed: 5, expected: true)
        let planned = RunBlocking.laneTerm(timed, unblocked: scheme.unblocked, in: group, safetyDown: false, approach: approach)
        XCTAssertFalse(scheme.unblocked.isEmpty)
        let free = RunBlocking.laneTerm(timed, unblocked: [], in: group, safetyDown: false, approach: approach)
        XCTAssertLessThan(free, planned, "The same defender is a lost block when the call did not leave him alone.")
        XCTAssertTrue((-1...1).contains(planned))
        // Every block holding past the runner is +1; every box defender free is -1.
        let held = timed.map { block -> RunBlock in var b = block; b.shedTenths = nil; return b }
        XCTAssertLessThanOrEqual(RunBlocking.laneTerm(held, unblocked: scheme.unblocked, in: group, safetyDown: false, approach: approach), 1)
        XCTAssertEqual(RunBlocking.laneTerm([], unblocked: [], in: group, safetyDown: false, approach: approach), -1, accuracy: 1e-9)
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
                Self.checkRules(blocks, unblocked: play.runUnblocked ?? [], offense: play.offensiveUnit, defense: play.defensiveUnit,
                                carrier: play.carrierID)
                if blocks.contains(where: { $0.climbsTo != nil }) { seen.insert("double team climbs") }
                if play.runUnblocked != nil { seen.insert("left alone") }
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
            XCTAssertEqual(decoded.events.map(\.runUnblocked), game.events.map(\.runUnblocked))
        }
        XCTAssertEqual(seen.subtracting(["held"]), ["handoff", "option give", "wide zone", "downhill", "double team climbs", "left alone"])
        // An older play has none.
        let older = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(
            PlayEvent(id: 0, quarter: 1, seconds: 900, offenseID: 1, down: 1, toGo: 10, spot: 25, kind: .run, yards: 3)))
        XCTAssertNil(older.runBlocks)
    }
}
