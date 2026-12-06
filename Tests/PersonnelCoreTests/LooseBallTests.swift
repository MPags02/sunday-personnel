import Foundation
import XCTest
@testable import PersonnelCore

final class LooseBallTests: XCTestCase {
    private func formation() throws -> Formation {
        let clubs = Career(seed: 64513).clubs
        return Formation(attackers: try AvailableRoster(clubs[0]), defenders: try AvailableRoster(clubs[1]),
                         nickel: false, heavy: false, targetDraw: 0, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
    }

    private func play(_ kind: PlayKind, yards: Int, group: Formation, result: PassResult) -> PlayEvent {
        var play = PlayEvent(id: 0, quarter: 2, seconds: 400, offenseID: 8, down: 2, toGo: 7, spot: 41, kind: kind, yards: yards)
        play.passerID = group.passer.id
        play.offensiveUnit = group.offense.map(\.id)
        play.defensiveUnit = group.defense.map(\.id)
        play.pass = PassEvidence(lookedDeep: false, target: kind == .completion ? .underneath : nil, routeTime: 2,
                                 pressureTime: 2, actionTime: 2.3, separated: true, pressured: kind != .completion,
                                 result: result, yards: yards)
        return play
    }

    private func keys(_ count: Int) -> [LooseBall.Draws] {
        var source = RandomSource(seed: 35)
        return (0..<count).map { _ in LooseBall.Draws(key: source.next()) }
    }

    func testTheSameDrawsPickTheSamePlayerWhicheverTeamHeIsOn() throws {
        let group = try formation()
        var first = group.offense[4], second = group.defense[1]
        second.skills = first.skills
        first.name = "First"
        var winners = Set<Int>()
        for draws in keys(400) {
            func pool(_ firstDefends: Bool) -> [LooseBall.Contender] {
                [.init(player: first, defense: firstDefends, role: .arrived, arrival: 0.2),
                 .init(player: second, defense: !firstDefends, role: .arrived, arrival: 0.2)]
            }
            let original = try XCTUnwrap(LooseBall.winner(pool(false), draws: draws))
            let mirrored = try XCTUnwrap(LooseBall.winner(pool(true), draws: draws))
            XCTAssertEqual(original.player.id, mirrored.player.id)
            XCTAssertNotEqual(original.defense, mirrored.defense)
            winners.insert(original.player.id)
        }
        XCTAssertEqual(winners, [first.id, second.id])
    }

    func testAddingAPlayerNeverChangesAnotherPlayersTime() throws {
        let group = try formation()
        let players = Array(group.offense[2...5])
        var addedWins = 0
        for draws in keys(400) {
            let pool = players.dropLast().map { LooseBall.Contender(player: $0, defense: false, role: .arrived, arrival: 0) }
            let added = LooseBall.Contender(player: try XCTUnwrap(players.last), defense: false, role: .arrived, arrival: 0)
            let before = try XCTUnwrap(LooseBall.winner(pool, draws: draws))
            let after = try XCTUnwrap(LooseBall.winner(pool + [added], draws: draws))
            if after.player.id == added.player.id { addedWins += 1 } else { XCTAssertEqual(after.player.id, before.player.id) }
        }
        XCTAssertTrue((1..<400).contains(addedWins))
    }

    func testASackPlacesEachRusherByHisOwnTimeAndHisBlockersWithHim() throws {
        let group = try formation()
        let edge = group.defense[0], tackle = group.defense[1], blitzer = group.defense[4]
        let beaten = group.offense[2], engaged = group.offense[3], missed = group.offense[1]
        var event = play(.sack, yards: -7, group: group, result: .sacked)
        event.defenderID = edge.id
        event.rusherID = edge.id
        event.blockerID = beaten.id
        event.pass?.sackFinish = SackFinish(firstID: edge.id, sharedID: nil, firstContact: 2.3, sharedContact: nil, securedAt: 2.5)
        event.pass?.otherRush = RushAssignment(blockerID: engaged.id, rusherID: tackle.id)
        event.pass?.blitz = BlitzChart(rusherID: blitzer.id, blockerID: missed.id, lane: .interior, rotationID: nil,
                                       helperPicksUp: true, arrivedFirst: false)
        event.pass?.pickup = ProtectionPickup(playerID: missed.id, madeContact: false, boughtRelease: false,
                                              expectedContact: 60, opponentID: blitzer.id, lane: .interior)
        var fixed = LooseBall.Assumptions()
        fixed.strip = 0
        fixed.place = 0.5
        fixed.turn = 0...0
        func pool(tackleAt: Double, blitzerAt: Double, screen: Bool = false) -> [Int: LooseBall.Contender] {
            var event = event
            if screen { event.pass?.screen = .perimeter }
            let facts = PassContactFacts(rushes: [PocketRush(rusher: edge, lastStep: 0.33, contact: 2.3),
                                                  PocketRush(rusher: tackle, lastStep: 0.20, contact: tackleAt),
                                                  PocketRush(rusher: blitzer, lastStep: 0.20, contact: blitzerAt)],
                                         sackSetDepth: 6.8)
            let made = LooseBall.contenders(event, group: group, carrier: group.passer, tacklers: [edge], forcer: edge,
                                            facts: facts, draws: .init(key: 9), assuming: fixed)
            XCTAssertEqual(made.count, Set(made.map(\.player.id)).count)
            return Dictionary(uniqueKeysWithValues: made.map { ($0.player.id, $0) })
        }
        let blocked = pool(tackleAt: 9, blitzerAt: 2.4)
        // Stripped as the edge arrived, the passer is still going down until the sack is secured.
        let feel = max(0.05, 0.12 + (68 - group.passer.skills.awareness) * 0.006)
        XCTAssertEqual(try XCTUnwrap(blocked[group.passer.id]).arrival, feel + 0.2, accuracy: 1e-9)
        XCTAssertEqual(blocked[edge.id]?.arrival, 0)
        XCTAssertEqual(blocked[edge.id]?.role, .tackler)
        XCTAssertEqual(blocked[blitzer.id]?.role, .cleared)
        XCTAssertEqual(try XCTUnwrap(blocked[blitzer.id]).arrival, 0.1, accuracy: 1e-9)
        XCTAssertEqual(blocked[beaten.id]?.role, .beatenBlocker)
        // His block held, so he is between his last step and a run from the line. With no turn, his blocker is with him.
        let rusher = try XCTUnwrap(blocked[tackle.id]), blocker = try XCTUnwrap(blocked[engaged.id])
        XCTAssertEqual(rusher.role, .engagedRusher)
        XCTAssertEqual(rusher.arrival, 0.5 * (0.20 + RushApproach.runTime(7, tackle)), accuracy: 1e-9)
        XCTAssertEqual(blocker.role, .engagedBlocker)
        XCTAssertEqual(blocker.arrival, rusher.arrival * RushApproach.topSpeed(tackle) / RushApproach.topSpeed(engaged), accuracy: 1e-9)
        let arrived = pool(tackleAt: 2.2, blitzerAt: 2.4)
        XCTAssertEqual(arrived[tackle.id]?.role, .arrived)
        XCTAssertEqual(arrived[tackle.id]?.arrival, 0)

        // A helper who missed, the receivers and the coverage are left out. The line is included except on screens.
        XCTAssertNil(blocked[missed.id])
        for player in group.offense[7...] { XCTAssertNil(blocked[player.id]) }
        for player in group.defense[5...] { XCTAssertNil(blocked[player.id]) }
        for player in group.offense[2...6] + group.defense[0...3] { XCTAssertNotNil(blocked[player.id]) }
        // A loose ball in the center's own lane is closer than the same ball outside the guard.
        let center = try XCTUnwrap(blocked[group.offense[4].id])
        XCTAssertEqual(center.role, .otherBlocker)
        XCTAssertEqual(center.arrival(at: FieldPoint(depth: -3.4, width: 0)), 0, accuracy: 1e-9)
        XCTAssertGreaterThan(center.arrival(at: FieldPoint(depth: -3.4, width: 2.5)), 0)
        let rightTackle = try XCTUnwrap(blocked[group.offense[6].id])
        XCTAssertGreaterThan(rightTackle.arrival(at: FieldPoint(depth: -4.4, width: -3.4)),
                             rightTackle.arrival(at: FieldPoint(depth: -4.4, width: 3.4)))
        let screen = pool(tackleAt: 9, blitzerAt: 2.4, screen: true)
        XCTAssertEqual(Set(screen.keys), Set([group.passer, edge, tackle, blitzer, beaten, engaged].map(\.id)))
    }

    func testAnEngagedPairReachesTheFumbleFromItsRecordedDrive() throws {
        let group = try formation()
        let edge = group.defense[0], tackle = group.defense[1], guardPlayer = group.offense[3]
        let pocket = PocketMovement(setDepth: 7, release: 2.5, pressure: 2.3, interiorFirst: true,
                                    sawPressure: false, quarterback: group.passer, seed: 411)
        let drive = try XCTUnwrap(RushProximity.BlockDrive(lane: .interior, width: 1.3, setDepth: 7, rusher: tackle, pace: 1.2))
        let lane = RushProximity.Lane(lane: .interior, rusherID: tackle.id, free: 3, near: 3, order: 1, pace: 1.2, drive: drive)
        var event = play(.sack, yards: -7, group: group, result: .sacked)
        event.pass?.sackFinish = SackFinish(firstID: edge.id, sharedID: nil, tackleAssistID: nil,
                                            firstContact: 2.3, sharedContact: nil, securedAt: 2.5)
        event.pass?.otherRush = RushAssignment(blockerID: guardPlayer.id, rusherID: tackle.id)
        let facts = PassContactFacts(rushes: [.init(rusher: tackle, lastStep: 0.25, contact: 3.25, block: lane)],
                                     sackSetDepth: 7, sackPocket: pocket)
        var assumptions = LooseBall.Assumptions()
        assumptions.strip = 0
        assumptions.turn = 0.4...0.4
        let pool = LooseBall.contenders(event, group: group, carrier: group.passer, tacklers: [edge], forcer: edge,
                                        facts: facts, draws: .init(key: 3), assuming: assumptions)
        let marker = try XCTUnwrap(pool.first { $0.player.id == tackle.id })
        let blocker = try XCTUnwrap(pool.first { $0.player.id == guardPlayer.id })
        let start = try XCTUnwrap(drive.motion(at: 2.3, passer: pocket, side: -1))
        XCTAssertEqual(marker.role, .engagedRusher)
        XCTAssertEqual(blocker.role, .engagedBlocker)
        XCTAssertEqual(marker.arrival(at: start.point), 0, accuracy: 1e-9)
        XCTAssertGreaterThan(marker.arrival(at: FieldPoint(depth: start.point.depth, width: start.point.width + 3)), 0)
        XCTAssertGreaterThanOrEqual(blocker.arrival, 0.4)
    }

    func testUnreachablePressureDoesNotEndTheBlockDriveBeforeTheStrip() throws {
        let group = try formation()
        let rusher = group.defense[0]
        let pocket = PocketMovement(setDepth: 7, release: 2.5, pressure: 2.3, interiorFirst: true,
                                    sawPressure: false, quarterback: group.passer, seed: 411)
        let width = 7.0
        let pace = 1.2
        let drive = try XCTUnwrap(RushProximity.BlockDrive(lane: .edge, width: width, setDepth: 7, rusher: rusher, pace: pace))
        let meeting = 0.14 + RushApproach.runTime(hypot(width, 8) * 3.5 / 8, rusher)
        let strip = meeting + 0.1
        let initial = try XCTUnwrap(drive.motion(at: meeting, passer: pocket, side: 1))
        let gap = hypot(initial.point.width, pocket.depth(at: meeting) + initial.point.depth)
        XCTAssertGreaterThan(gap - RushProximity.reach, (pace + pocket.maximumSpeed) * 0.12 + 0.01)
        XCTAssertNil(drive.pressureTime(before: strip, passer: pocket))
        let atStrip = try XCTUnwrap(drive.motion(at: strip, passer: pocket, side: 1))
        XCTAssertGreaterThan(atStrip.point.width, initial.point.width)
        XCTAssertGreaterThan(hypot(atStrip.velocity.width, atStrip.velocity.depth), 0)
    }

    func testCatchesAndScramblesUseOnlyPlayersThePlayPlaces() throws {
        let group = try formation()
        let tackler = group.defense[6], missed = group.defense[7], escort = group.offense[8]
        var fixed = LooseBall.Assumptions()
        fixed.place = 1
        fixed.getUp = 0.4...0.4
        func pool(_ event: PlayEvent, _ facts: PassContactFacts = PassContactFacts()) -> [Int: LooseBall.Contender] {
            let carrier = event.kind == .completion ? group.target : group.passer
            let made = LooseBall.contenders(event, group: group, carrier: carrier, tacklers: [tackler], forcer: tackler,
                                            facts: facts, draws: .init(key: 4), assuming: fixed)
            return Dictionary(uniqueKeysWithValues: made.map { ($0.player.id, $0) })
        }
        var caught = play(.completion, yards: 12, group: group, result: .caught)
        caught.pass?.targetAirYards = 4
        XCTAssertEqual(Set(pool(caught).keys), [group.target.id, tackler.id])
        caught.pass?.catchPursuit = CatchPursuit(beatenDefenderID: missed.id, supportTacklerID: tackler.id)
        XCTAssertNil(pool(caught)[missed.id], "An older play has his name but not how far behind he was.")
        let late = pool(caught, PassContactFacts(missedTackleGap: 5))
        XCTAssertEqual(try XCTUnwrap(late[missed.id]).arrival, RushApproach.runTime(5, missed) + 0.4, accuracy: 1e-9)
        caught.pass?.screenBlock = ScreenBlock(blockerID: escort.id, defenderID: missed.id, sealed: true)
        XCTAssertNil(pool(caught)[escort.id], "His opponent didn't make the tackle.")
        caught.pass?.screenBlock = ScreenBlock(blockerID: escort.id, defenderID: tackler.id, sealed: false)
        let near = try XCTUnwrap(pool(caught)[escort.id])
        XCTAssertFalse(near.defense)
        XCTAssertEqual(near.arrival, RushApproach.runTime(8, escort), accuracy: 1e-9)

        var scramble = play(.scramble, yards: 6, group: group, result: .scrambled)
        scramble.rusherID = group.defense[0].id
        scramble.blockerID = group.offense[2].id
        XCTAssertEqual(Set(pool(scramble).keys), [group.passer.id, tackler.id])
    }

    func testACatchPlacesTheCoverageFromTheThrowAndThePasserAndLineBehindIt() throws {
        let group = try formation()
        let tackler = group.defense[6], marker = group.defense[7], zone = group.defense[5], deep = group.defense[9]
        var caught = play(.completion, yards: 12, group: group, result: .caught)
        caught.pass?.targetAirYards = 8
        let near = ReceptionPursuer(defender: zone, width: 6, depth: 6)
        let far = ReceptionPursuer(defender: deep, width: -20, depth: 150)
        let run = CatchRun(catchPoint: FieldPoint(depth: 8, width: 5), flight: 0.6, afterCatch: 0.9, yardsAfterCatch: 4,
                           pursuers: [near, far], marker: (marker, 1.5), pocketDepth: 7)
        func pool(_ facts: PassContactFacts) -> [Int: LooseBall.Contender] {
            let made = LooseBall.contenders(caught, group: group, carrier: group.target, tacklers: [tackler], forcer: tackler,
                                            facts: facts, draws: .init(key: 4))
            XCTAssertEqual(made.count, Set(made.map(\.player.id)).count)
            return Dictionary(uniqueKeysWithValues: made.map { ($0.player.id, $0) })
        }
        XCTAssertEqual(Set(pool(PassContactFacts()).keys), [group.target.id, tackler.id], "Without the catch run nobody else is placed.")
        let placed = pool(PassContactFacts(catchRun: run))
        let contact = FieldPoint(depth: 12, width: 5)
        // Each defender keeps the engine's own pursuit from where he was, timed from the throw or the catch.
        let zoneArrival = try XCTUnwrap(placed[zone.id])
        XCTAssertEqual(zoneArrival.role, .pursuer)
        XCTAssertTrue(zoneArrival.defense)
        XCTAssertEqual(zoneArrival.arrival, LooseBall.arrival(.pursuit(near, elapsed: 1.5), of: zone, at: contact), accuracy: 1e-9)
        XCTAssertLessThanOrEqual(near.distanceAtArrival(width: 5, depth: 12, flight: 1.5 + zoneArrival.arrival), LooseBall.reach + 1e-6)
        XCTAssertGreaterThan(near.distanceAtArrival(width: 5, depth: 12, flight: 1.5 + zoneArrival.arrival - 0.01), LooseBall.reach)
        XCTAssertEqual(placed[marker.id]?.role, .marker)
        let trailing = ReceptionPursuer(defender: marker, width: 5, depth: 6.5)
        XCTAssertEqual(try XCTUnwrap(placed[marker.id]).arrival,
                       LooseBall.arrival(.pursuit(trailing, elapsed: 0.9), of: marker, at: contact), accuracy: 1e-9)
        XCTAssertNil(placed[deep.id], "A safety who cannot get there in eight seconds is left out.")
        // The passer and the line start from the pocket and the line once they read the throw.
        let passer = try XCTUnwrap(placed[group.passer.id])
        XCTAssertFalse(passer.defense)
        XCTAssertEqual(passer.arrival, max(0, ReceptionPursuer.reaction(group.passer) - 1.5
            + RushApproach.runTime(hypot(19, 5) - LooseBall.reach, group.passer)), accuracy: 1e-9)
        for lineman in group.offense[2...6] {
            XCTAssertEqual(placed[lineman.id]?.role, .lineman)
            XCTAssertEqual(try XCTUnwrap(placed[lineman.id]).arrival, max(0, ReceptionPursuer.reaction(lineman) - 1.5
                + RushApproach.runTime(hypot(12, 5) - LooseBall.reach, lineman)), accuracy: 1e-9)
        }
        for player in group.offense[7...] where player.id != group.target.id { XCTAssertNil(placed[player.id]) }
    }

    func testAScramblePlacesTheTrailingCoverAndTheChaseFromThePocket() throws {
        let group = try formation()
        let cover = group.defense[5], tackler = group.defense[9], edge = group.defense[0], inside = group.defense[1]
        var scramble = play(.scramble, yards: 9, group: group, result: .scrambled)
        scramble.rusherID = edge.id
        scramble.blockerID = group.offense[2].id
        scramble.pass?.otherRush = RushAssignment(blockerID: group.offense[4].id, rusherID: inside.id)
        var fixed = LooseBall.Assumptions()
        fixed.place = 0.5
        fixed.turn = 0.2...0.2
        let run = ScrambleRun(takeoffDepth: 6, lane: .edge, cover: cover, coverMet: 4, rushers: [edge, inside], pressuredBy: edge)
        func pool(_ facts: PassContactFacts) -> [Int: LooseBall.Contender] {
            let made = LooseBall.contenders(scramble, group: group, carrier: group.passer, tacklers: [tackler], forcer: tackler,
                                            facts: facts, draws: .init(key: 7), assuming: fixed)
            XCTAssertEqual(made.count, Set(made.map(\.player.id)).count)
            return Dictionary(uniqueKeysWithValues: made.map { ($0.player.id, $0) })
        }
        XCTAssertEqual(Set(pool(PassContactFacts()).keys), [group.passer.id, tackler.id])
        let placed = pool(PassContactFacts(scramble: run))
        XCTAssertEqual(placed[cover.id]?.role, .trailing)
        XCTAssertEqual(try XCTUnwrap(placed[cover.id]).arrival, RushApproach.runTime(5, cover), accuracy: 1e-9)
        let contact = FieldPoint(depth: 9, width: 7)
        let running = run.runTime(group.passer, yards: 9)
        func chase(_ player: Athlete, from depth: Double) -> Double {
            max(0, 0.2 - running + RushApproach.runTime(FieldPoint(depth: depth, width: 0).distance(to: contact) - LooseBall.reach, player))
        }
        // The rusher who flushed him and his blocker leave from the pocket. The other duel is halfway to the line.
        XCTAssertEqual(try XCTUnwrap(placed[edge.id]).arrival, chase(edge, from: -6), accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(placed[group.offense[2].id]).arrival, chase(group.offense[2], from: -6), accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(placed[inside.id]).arrival, chase(inside, from: -3), accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(placed[group.offense[4].id]).arrival, chase(group.offense[4], from: -3), accuracy: 1e-9)
        for player in group.offense[2...6] { XCTAssertEqual(placed[player.id]?.defense, false) }
        for player in group.defense[0...3] { XCTAssertEqual(placed[player.id]?.defense, true) }
        for player in group.offense[7...] { XCTAssertNil(placed[player.id]) }
        // A cover who made the first stop is not trailing anyone.
        let stopped = ScrambleRun(takeoffDepth: 6, lane: .edge, cover: cover, coverMet: 9, rushers: [edge], pressuredBy: nil)
        XCTAssertNil(pool(PassContactFacts(scramble: stopped))[cover.id])
    }

    func testABallThatStaysPutGoesToTheSameWinnerAsTheStillRace() throws {
        let group = try formation()
        let players = Array(group.offense[2...6]) + Array(group.defense[0...4])
        let field = LooseBall.Field(spot: 40, snapOffset: 0)
        let still = LooseBall.Ball(start: FieldPoint(depth: 3, width: 1), depthSpeed: 0, widthSpeed: 0, slowing: 6)
        var winners = Set<Int>()
        for draws in keys(300) {
            let pool = players.enumerated().map { index, player in
                LooseBall.Contender(player: player, defense: index >= 5, role: .arrived, arrival: 0.1 * Double(index % 4),
                                    approach: .run(from: FieldPoint(depth: 3 + LooseBall.reach + RushApproach.runDistance(0.1 * Double(index % 4), player),
                                                                    width: 1), delay: 0))
            }
            let race = LooseBall.race(pool, ball: still, field: field, draws: draws)
            let expected = try XCTUnwrap(LooseBall.winner(pool, draws: draws))
            XCTAssertEqual(race.winner?.player.id, expected.player.id)
            guard case let .recovered(spot, _) = race.finish else { return XCTFail("The still ball stayed on the field") }
            XCTAssertEqual(spot, still.start)
            winners.insert(expected.player.id)
        }
        XCTAssertGreaterThan(winners.count, 3)
    }

    func testALooseBallNobodyReachesLeavesTheFieldWhereItCrosses() throws {
        let group = try formation()
        let far = LooseBall.Contender(player: group.offense[2], defense: false, role: .lineman, arrival: 6,
                                      approach: .run(from: FieldPoint(depth: 0, width: -20), delay: 3))
        let field = LooseBall.Field(spot: 30, snapOffset: 2)
        // 26.67 - 2 to the right sideline from the snap.
        let rolling = LooseBall.Ball(start: FieldPoint(depth: 5, width: 20), depthSpeed: 3, widthSpeed: 9, slowing: 1)
        let race = LooseBall.race([far], ball: rolling, field: field, draws: .init(key: 3))
        XCTAssertNil(race.winner)
        guard case let .outOfBounds(spot) = race.finish else { return XCTFail("It should leave the field") }
        XCTAssertEqual(spot.width, 24.67, accuracy: 0.01)
        XCTAssertGreaterThan(spot.depth, 5)
        // A ball that stops short of the line is recovered on the field, however long it takes.
        let short = LooseBall.Ball(start: FieldPoint(depth: 5, width: 20), depthSpeed: 0, widthSpeed: 2, slowing: 6)
        XCTAssertEqual(LooseBall.race([far], ball: short, field: field, draws: .init(key: 3)).winner?.player.id, group.offense[2].id)
    }

    func testTheFirstOpponentToReachARecovererEndsHisRunAndEitherSideCanRunIt() throws {
        let group = try formation()
        let field = LooseBall.Field(spot: 40, snapOffset: 0)
        var fixed = LooseBall.Assumptions()
        fixed.getUp = 0.3...0.3
        let spot = FieldPoint(depth: 5, width: 0)
        let defender = LooseBall.Contender(player: group.defense[5], defense: true, role: .pursuer, arrival: 0,
                                           approach: .run(from: spot, delay: 0))
        let blocker = group.offense[3]
        func chaser(at depth: Double) -> LooseBall.Contender {
            LooseBall.Contender(player: blocker, defense: false, role: .lineman, arrival: 0,
                                approach: .run(from: FieldPoint(depth: depth, width: 0), delay: 0))
        }
        // An opponent who can touch him before he is up leaves him down where he secured it.
        XCTAssertEqual(LooseBall.runBack(defender, from: spot, at: 0.5, among: [defender, chaser(at: 6)], field: field,
                                         draws: .init(key: 1), assuming: fixed).yards, 0)
        // With nobody between him and the goal line, he runs it in from the opponent's 45.
        let clear = LooseBall.runBack(defender, from: spot, at: 0.5, among: [defender, chaser(at: 40)], field: field,
                                      draws: .init(key: 1), assuming: fixed)
        XCTAssertTrue(clear.touchdown)
        XCTAssertEqual(clear.yards, 45, accuracy: 1e-9)
        // A lineman in front of him runs him down between them.
        let met = LooseBall.runBack(defender, from: spot, at: 0.5, among: [defender, chaser(at: -15)], field: field,
                                    draws: .init(key: 1), assuming: fixed)
        XCTAssertFalse(met.touchdown)
        XCTAssertTrue((1..<20).contains(met.yards))
        // The same run the other way for the offense's recoverer, with the teams swapped.
        let keeper = LooseBall.Contender(player: group.defense[5], defense: false, role: .pursuer, arrival: 0, approach: .run(from: spot, delay: 0))
        let opponent = LooseBall.Contender(player: blocker, defense: true, role: .lineman, arrival: 0,
                                           approach: .run(from: FieldPoint(depth: 25, width: 0), delay: 0))
        let mirrored = LooseBall.runBack(keeper, from: spot, at: 0.5, among: [keeper, opponent], field: LooseBall.Field(spot: 60, snapOffset: 0),
                                         draws: .init(key: 1), assuming: fixed)
        XCTAssertEqual(mirrored.yards, met.yards, accuracy: 1e-9)
    }

    func testALooseBallTouchdownBelongsToTheRecovererAndOlderPlaysKeepTheirFinish() throws {
        var event = PlayEvent(id: 0, quarter: 2, seconds: 400, offenseID: 8, down: 2, toGo: 7, spot: 41, kind: .completion, yards: 9)
        event.passerID = 10
        event.targetID = 85
        event.offensiveUnit = [10, 85]
        event.defensiveUnit = [91, 52]
        event.tackle = TackleCredit(playerID: 91)
        event.contactFumble = ContactFumble(carrierID: 85, forcedBy: 91, recoveredBy: 52, lost: true, travel: -2, advance: 48)
        event.points = 6
        event.scoringTeam = 3
        event.finishTackleChart()
        var game = GameRecord(homeID: 8, awayID: 3)
        game.append(event)
        XCTAssertEqual(game.players[10]?.passTD, 0)
        XCTAssertEqual(game.players[85]?.receivingTD, 0)
        XCTAssertEqual(game.players[85]?.receivingYards, 9)
        XCTAssertEqual(game.players[52]?.contactFumbles, ContactFumbleLine(opponentRecoveries: 1, recoveryYards: 48, recoveryTouchdowns: 1))
        XCTAssertEqual(game.players[91]?.recordedTackles?.solo, 1)
        let score = ScoringPlay(event, club: 3, awayScore: 6, homeScore: 0)
        XCTAssertEqual(score.action, .recovery)
        XCTAssertEqual(score.scorer, 52)
        XCTAssertEqual(score.yards, 48)
        XCTAssertNil(score.passer)

        // A ball out of the field has no recoverer and credits nobody with a recovery.
        var out = event
        out.points = 0
        out.scoringTeam = nil
        out.contactFumble = ContactFumble(carrierID: 85, forcedBy: 91, recoveredBy: nil, lost: false, travel: 4, outOfBounds: true)
        var later = GameRecord(homeID: 8, awayID: 3)
        later.append(out)
        XCTAssertNil(out.turnoverLostBy)
        XCTAssertEqual(later.players[85]?.contactFumbles, ContactFumbleLine(fumbles: 1))
        XCTAssertEqual(later.players[91]?.contactFumbles, ContactFumbleLine(forced: 1))
        XCTAssertNil(later.players[52]?.contactFumbles)

        // A teammate who runs a fumbled carry into the end zone scores it; the runner keeps his carry but no touchdown.
        var carry = PlayEvent(id: 1, quarter: 1, seconds: 600, offenseID: 8, down: 2, toGo: 7, spot: 70, kind: .run, yards: 4)
        carry.carrierID = 28
        carry.offensiveUnit = [28, 70]
        carry.defensiveUnit = [91]
        carry.tackle = TackleCredit(playerID: 91)
        var read = RunRead(space: 0, zone: true, back: try formation().back, draw: 0.5)
        read.firstContact = RunRead.Contact(defenderID: 91, escaped: false, yardsFromLine: 3)
        carry.runRead = read
        carry.chartedHandoff = true
        carry.contactFumble = ContactFumble(carrierID: 28, forcedBy: 91, recoveredBy: 70, lost: false, travel: 1, advance: 25)
        carry.points = 6
        carry.scoringTeam = 8
        carry.finishTackleChart()
        var scored = GameRecord(homeID: 8, awayID: 3)
        scored.append(carry)
        XCTAssertEqual(scored.players[28]?.rushes, 1)
        XCTAssertEqual(scored.players[28]?.rushYards, 4)
        XCTAssertEqual(scored.players[28]?.rushTD, 0)
        XCTAssertEqual(scored.players[28]?.rushUsage?.runs[.handoff]?.carries, 1)
        XCTAssertEqual(scored.players[28]?.rushUsage?.runs.values.reduce(0) { $0 + $1.touchdowns }, 0)
        XCTAssertFalse(carry.carriedTackleAcrossGoal)
        XCTAssertEqual(scored.players[70]?.contactFumbles, ContactFumbleLine(ownRecoveries: 1, recoveryYards: 25, recoveryTouchdowns: 1))
        XCTAssertEqual(carry.film(name: { "Player \($0)" }).chart.first { $0.label == "Fumble advance" }?.value, "25 yards")

        let older = Data(#"{"carrierID":85,"forcedBy":91,"recoveredBy":52,"lost":true}"#.utf8)
        let decoded = try JSONDecoder().decode(ContactFumble.self, from: older)
        XCTAssertEqual(decoded, ContactFumble(carrierID: 85, forcedBy: 91, recoveredBy: 52, lost: true))
        XCTAssertNil(decoded.travel)
        let line = try JSONDecoder().decode(ContactFumbleLine.self, from: Data(#"{"fumbles":1,"lost":0,"forced":0,"ownRecoveries":1,"opponentRecoveries":0}"#.utf8))
        XCTAssertNil(line.recoveryYards)
    }

    func testADesignedRunPlacesBothLinesAtTheLineAndAMissedDefenderBehindTheRunner() throws {
        let group = try formation()
        let missed = group.defense[5], tackler = group.defense[6]
        var carry = PlayEvent(id: 0, quarter: 2, seconds: 400, offenseID: 8, down: 2, toGo: 7, spot: 41, kind: .run, yards: 6)
        carry.carrierID = group.back.id
        var read = RunRead(space: 0.5, zone: true, back: group.back, draw: 0.5)
        read.firstContact = RunRead.Contact(defenderID: missed.id, escaped: true, yardsFromLine: 2)
        carry.runRead = read
        var fixed = LooseBall.Assumptions()
        fixed.turn = 0.3...0.3
        fixed.getUp = 0.4...0.4
        func pool(_ event: PlayEvent) -> [Int: LooseBall.Contender] {
            let made = LooseBall.contenders(event, group: group, carrier: group.back, tacklers: [tackler], forcer: tackler,
                                            facts: PassContactFacts(), draws: .init(key: 5), assuming: fixed)
            XCTAssertEqual(made.count, Set(made.map(\.player.id)).count)
            return Dictionary(uniqueKeysWithValues: made.map { ($0.player.id, $0) })
        }
        let ahead = pool(carry)
        XCTAssertEqual(try XCTUnwrap(ahead[missed.id]).arrival, RushApproach.runTime(4, missed) + 0.4, accuracy: 1e-9)
        // Past the line the blockers face the ball and the front has to turn.
        for player in group.offense[2...6] {
            XCTAssertEqual(try XCTUnwrap(ahead[player.id]).arrival, RushApproach.runTime(5, player), accuracy: 1e-9)
        }
        for player in group.defense[0...3] {
            XCTAssertEqual(try XCTUnwrap(ahead[player.id]).arrival, 0.3 + RushApproach.runTime(5, player), accuracy: 1e-9)
        }
        for player in group.offense[7...] { XCTAssertNil(ahead[player.id]) }
        // Behind the line it is the other way round, and the missed defender is not behind the runner.
        carry.yards = -3
        let behind = pool(carry)
        XCTAssertNil(behind[missed.id])
        for player in group.offense[2...6] {
            XCTAssertEqual(try XCTUnwrap(behind[player.id]).arrival, 0.3 + RushApproach.runTime(2, player), accuracy: 1e-9)
        }
        for player in group.defense[0...3] {
            XCTAssertEqual(try XCTUnwrap(behind[player.id]).arrival, RushApproach.runTime(2, player), accuracy: 1e-9)
        }
        // A carry that already crossed a goal line has no loose ball.
        carry.yards = 59
        XCTAssertNil(ContactFumble.resolveCarry(carry, group: group, carrier: group.back, seed: 9))
        carry.yards = -41
        XCTAssertNil(ContactFumble.resolveCarry(carry, group: group, carrier: group.back, seed: 9))
        carry.yards = 6
        let loose = try XCTUnwrap(ContactFumble.resolveCarry(carry, group: group, carrier: group.back, seed: 9))
        XCTAssertNil(loose.forcedBy, "The only charted contact was missed, so nobody forced it.")
        XCTAssertNotNil(loose.travel)
    }

    func testTheOffenseAdvancesItsRecoveryOnlyWhereThePlayPlacesTheDefenseAndTheRulesAllow() throws {
        let group = try formation()
        var fixed = LooseBall.Assumptions()
        (fixed.spread, fixed.pop, fixed.carry, fixed.getUp) = (0, 0, 0, 0.3...0.3)
        let contact = FieldPoint(depth: 4, width: 0)
        let carrier = group.back, teammate = group.offense[3]
        func at(_ depth: Double) -> LooseBall.Approach { .run(from: FieldPoint(depth: depth, width: 0), delay: 0) }
        // A defender twenty yards downfield, as the coverage places him on a catch.
        let deep = LooseBall.Contender(player: group.defense[9], defense: true, role: .pursuer, arrival: 2, approach: at(24))
        func settle(_ near: LooseBall.Contender, _ far: LooseBall.Contender, advances: Bool, fumblerOnly: Bool = false) -> ContactFumble? {
            ContactFumble.settle(carrier: carrier, forcer: group.defense[0], contenders: [near, far, deep], contact: contact,
                                 momentum: (0, 0), spot: 40, draws: .init(key: 7), snapOffset: 0, offenseAdvances: advances,
                                 fumblerOnly: fumblerOnly, assuming: fixed)
        }
        let blocker = LooseBall.Contender(player: teammate, defense: false, role: .lineman, arrival: 0, approach: at(4))
        let runner = LooseBall.Contender(player: carrier, defense: false, role: .carrier, arrival: 3, approach: at(-10))
        // Where the play does not place the defenders downfield, the teammate keeps it where he secured it.
        let kept = try XCTUnwrap(settle(blocker, runner, advances: false))
        XCTAssertEqual(kept.recoveredBy, teammate.id)
        XCTAssertFalse(kept.lost)
        XCTAssertNil(kept.advance)
        // Where it does, he runs until the deep defender gets to him, short of the goal line.
        let advanced = try XCTUnwrap(settle(blocker, runner, advances: true))
        XCTAssertEqual(advanced.recoveredBy, teammate.id)
        XCTAssertEqual(advanced.travel, kept.travel)
        let yards = try XCTUnwrap(advanced.advance)
        XCTAssertTrue((1..<20).contains(yards), "\(yards)")
        XCTAssertEqual(advanced.restart(fumbledAt: 44, fourthDownOrLate: false), .offense(44 + (kept.travel ?? 0) + yards))
        // On fourth down and after the two-minute warning only the fumbler can advance it.
        XCTAssertNil(try XCTUnwrap(settle(blocker, runner, advances: true, fumblerOnly: true)).advance)
        let own = LooseBall.Contender(player: carrier, defense: false, role: .carrier, arrival: 0, approach: at(4))
        let away = LooseBall.Contender(player: teammate, defense: false, role: .lineman, arrival: 3, approach: at(-10))
        let fumbler = try XCTUnwrap(settle(own, away, advances: true, fumblerOnly: true))
        XCTAssertEqual(fumbler.recoveredBy, carrier.id)
        XCTAssertGreaterThan(fumbler.advance ?? 0, 0)
        XCTAssertNil(try XCTUnwrap(settle(own, away, advances: false)).advance)
    }

    func testTheTwoMinuteFumbleRuleFollowsTheTwoMinuteWarningIntoOvertime() {
        func late(_ quarter: Int, _ seconds: Int, playoff: Bool = false) -> Bool {
            FootballGame.afterTwoMinuteWarning(quarter: quarter, playoff: playoff, seconds: seconds)
        }
        XCTAssertTrue(late(2, 120)); XCTAssertTrue(late(4, 45)); XCTAssertFalse(late(4, 121))
        XCTAssertFalse(late(1, 60)); XCTAssertFalse(late(3, 60))
        // Regular-season overtime is timed like a fourth quarter; postseason overtime like the quarters it stands for.
        XCTAssertTrue(late(5, 100)); XCTAssertFalse(late(5, 300))
        XCTAssertFalse(late(5, 100, playoff: true)); XCTAssertTrue(late(6, 100, playoff: true)); XCTAssertFalse(late(7, 100, playoff: true))
        // A scrimmage fumble also follows the fourth-down rule; a return fumble has no down of its own.
        XCTAssertTrue(FootballGame.onlyFumblerAdvances(down: 4, quarter: 1, playoff: false, seconds: 800))
        XCTAssertFalse(FootballGame.onlyFumblerAdvances(down: 3, quarter: 1, playoff: false, seconds: 800))
        XCTAssertTrue(FootballGame.onlyFumblerAdvances(down: 2, quarter: 5, playoff: false, seconds: 90))
        XCTAssertTrue(FootballGame.onlyFumblerAdvances(down: nil, quarter: 6, playoff: true, seconds: 90))
        XCTAssertFalse(FootballGame.onlyFumblerAdvances(down: nil, quarter: 5, playoff: true, seconds: 90))
        XCTAssertFalse(FootballGame.onlyFumblerAdvances(down: nil, quarter: 3, playoff: false, seconds: 30))
        // The same periods have the two-minute warning.
        for (quarter, playoff) in [(2, false), (5, false), (6, true), (5, true), (3, false)] {
            XCTAssertEqual(FootballGame.twoMinuteWarning(quarter: quarter, playoff: playoff, before: 130, atWhistle: 118, nextSnap: 118) != nil,
                           late(quarter, 118, playoff: playoff))
        }
    }

    func testTheLooseBallRulesDecideWherePlayGoesOn() {
        func ball(_ recoverer: Int?, lost: Bool = false, travel: Int, out: Bool = false, advance: Int? = nil) -> ContactFumble {
            ContactFumble(carrierID: 1, forcedBy: 9, recoveredBy: recoverer, lost: lost, travel: travel, outOfBounds: out ? true : nil,
                          advance: advance)
        }
        // Out of bounds: back to the fumble if it went forward, where it went out if backward.
        XCTAssertEqual(ball(nil, travel: 4, out: true).restart(fumbledAt: 40, fourthDownOrLate: false), .offense(40))
        XCTAssertEqual(ball(nil, travel: -3, out: true).restart(fumbledAt: 40, fourthDownOrLate: false), .offense(37))
        XCTAssertEqual(ball(nil, lost: true, travel: 5, out: true).restart(fumbledAt: 97, fourthDownOrLate: false), .touchback)
        XCTAssertEqual(ball(nil, travel: -4, out: true).restart(fumbledAt: 2, fourthDownOrLate: false), .safety)
        // The defense: down where it secured it, after its return, a touchback in its own end zone or a score in the other.
        XCTAssertEqual(ball(9, lost: true, travel: 2, advance: 0).restart(fumbledAt: 40, fourthDownOrLate: false), .defense(42))
        XCTAssertEqual(ball(9, lost: true, travel: 2, advance: 12).restart(fumbledAt: 40, fourthDownOrLate: false), .defense(30))
        XCTAssertEqual(ball(9, lost: true, travel: 2, advance: 42).restart(fumbledAt: 40, fourthDownOrLate: false), .defenseTouchdown)
        XCTAssertEqual(ball(9, lost: true, travel: 4).restart(fumbledAt: 97, fourthDownOrLate: false), .touchback)
        XCTAssertEqual(ball(9, lost: true, travel: -3).restart(fumbledAt: 2, fourthDownOrLate: false), .defenseTouchdown)
        // The offense: the fumbler can always advance; a teammate can't on fourth down or late in a half.
        XCTAssertEqual(ball(7, travel: 3, advance: 2).restart(fumbledAt: 40, fourthDownOrLate: false), .offense(45))
        XCTAssertEqual(ball(7, travel: 3, advance: 2).restart(fumbledAt: 40, fourthDownOrLate: true), .offense(40))
        XCTAssertEqual(ball(7, travel: -3, advance: 2).restart(fumbledAt: 40, fourthDownOrLate: true), .offense(37))
        XCTAssertEqual(ball(1, travel: 3, advance: 2).restart(fumbledAt: 40, fourthDownOrLate: true), .offense(45))
        XCTAssertEqual(ball(7, travel: 4).restart(fumbledAt: 98, fourthDownOrLate: false), .offenseTouchdown)
        XCTAssertEqual(ball(7, travel: 4).restart(fumbledAt: 98, fourthDownOrLate: true), .offense(98))
        XCTAssertEqual(ball(1, travel: 4).restart(fumbledAt: 98, fourthDownOrLate: true), .offenseTouchdown)
        XCTAssertEqual(ball(7, travel: -4).restart(fumbledAt: 2, fourthDownOrLate: false), .safety)
        XCTAssertNil(ContactFumble(carrierID: 1, forcedBy: 9, recoveredBy: 7, lost: false).restart(fumbledAt: 40, fourthDownOrLate: false))
    }

    func testTheFumbleAndForcerDoNotDependOnWhoCanRecover() throws {
        let group = try formation()
        let first = group.defense[0], second = group.defense[1]
        let setDepth = 7.0
        let facts = PassContactFacts(rushes: [first, second].map { PocketRush(rusher: $0, lastStep: 0.2, contact: 2.3) },
                                     sackSetDepth: setDepth)
        var teammateRecoveries: [Int: Int] = [:]
        var changes: [Int: Int] = [:]
        // Use the same sack contact at the back of the drop and after the passer climbs toward his blockers.
        for yards in [-7, -4] {
            var event = play(.sack, yards: yards, group: group, result: .sacked)
            event.pass?.sackFinish = SackFinish(firstID: first.id, sharedID: second.id, tackleAssistID: second.id,
                                                firstContact: 2.3, sharedContact: 2.35, securedAt: 2.5)
            var bare = event
            bare.pass?.screen = .back
            var forcers = Set<Int>()
            for seed in UInt64(0)..<20_000 {
                let state = seed &* 0x9e3779b97f4a7c15
                let full = ContactFumble.resolve(event, group: group, facts: facts, seed: state)
                let small = ContactFumble.resolve(bare, group: group, seed: state)
                XCTAssertEqual(full?.carrierID, small?.carrierID)
                XCTAssertEqual(full?.forcedBy, small?.forcedBy)
                guard let full, let small else { continue }
                forcers.insert(try XCTUnwrap(full.forcedBy))
                if full.recoveredBy != small.recoveredBy { changes[yards, default: 0] += 1 }
                // Only the recoverer's team decides whether the fumble is lost.
                XCTAssertEqual(full.lost, group.defense.contains { $0.id == full.recoveredBy })
                XCTAssertEqual(full.lost, !group.offense.contains { $0.id == full.recoveredBy })
                if !full.lost, full.recoveredBy != group.passer.id { teammateRecoveries[yards, default: 0] += 1 }
            }
            XCTAssertEqual(forcers, [first.id, second.id])
        }
        XCTAssertGreaterThan(changes[-4, default: 0], 0)
        XCTAssertGreaterThan(teammateRecoveries[-4, default: 0], teammateRecoveries[-7, default: 0])
    }

    func testATeammatesRecoveryKeepsTheBallAndAddsNoTackleOrTakeaway() throws {
        var event = PlayEvent(id: 0, quarter: 2, seconds: 400, offenseID: 8, down: 2, toGo: 7, spot: 41, kind: .sack, yards: -5)
        event.passerID = 10
        event.defenderID = 91
        event.offensiveUnit = [10, 70]
        event.defensiveUnit = [91]
        event.tackle = TackleCredit(playerID: 91)
        event.contactFumble = ContactFumble(carrierID: 10, forcedBy: 91, recoveredBy: 70, lost: false)
        event.finishTackleChart()
        var game = GameRecord(homeID: 8, awayID: 3)
        game.append(event)
        XCTAssertNil(event.turnoverLostBy)
        XCTAssertNil(BoxStat.turnovers.contribution(event, for: 8))
        XCTAssertEqual(game.players[70]?.contactFumbles, ContactFumbleLine(ownRecoveries: 1))
        XCTAssertEqual(game.players[70]?.takeaways, 0)
        XCTAssertNil(game.players[70]?.recordedTackles)
        XCTAssertEqual(game.players[10]?.contactFumbles, ContactFumbleLine(fumbles: 1))
        XCTAssertEqual(game.players[91]?.contactFumbles, ContactFumbleLine(forced: 1))
        XCTAssertEqual(game.players[91]?.recordedTackles?.solo, 1)
    }

    func testTheFumblerReactsByWhatThePlayRecords() throws {
        let group = try formation()
        let tackler = group.defense[6]
        func feel(_ player: Athlete) -> Double { max(0.05, 0.12 + (68 - player.skills.awareness) * 0.006) }
        func pool(_ event: PlayEvent, _ carrier: Athlete, forcer: Athlete?, facts: PassContactFacts = PassContactFacts(),
                  assuming a: LooseBall.Assumptions = LooseBall.Assumptions()) -> [Int: LooseBall.Contender] {
            let made = LooseBall.contenders(event, group: group, carrier: carrier, tacklers: forcer.map { [$0] } ?? [],
                                            forcer: forcer ?? carrier, facts: facts, draws: .init(key: 6), assuming: a)
            return Dictionary(uniqueKeysWithValues: made.map { ($0.player.id, $0) })
        }

        // A receiver brought down after the catch feels the ball go by his awareness, as a receiver sees an
        // interception. The tackler who knocked it out is at the ball at once.
        var caught = play(.completion, yards: 12, group: group, result: .caught)
        caught.pass?.targetAirYards = 8
        var receiver = group.target
        var times: [Double] = []
        for awareness in [40.0, 68, 99] {
            receiver.skills.awareness = awareness
            let made = pool(caught, receiver, forcer: tackler)
            let fumbler = try XCTUnwrap(made[receiver.id])
            XCTAssertEqual(fumbler.role, .carrier)
            XCTAssertFalse(fumbler.defense)
            XCTAssertEqual(fumbler.arrival, feel(receiver), accuracy: 1e-9)
            XCTAssertEqual(fumbler.arrival(at: FieldPoint(depth: 12, width: 0)), feel(receiver), accuracy: 1e-9)
            XCTAssertEqual(try XCTUnwrap(made[tackler.id]).arrival(at: FieldPoint(depth: 12, width: 0)), 0)
            times.append(fumbler.arrival)
        }
        XCTAssertEqual(times[0], 0.12 + 28 * 0.006, accuracy: 1e-9)
        XCTAssertEqual(times[1], 0.12, accuracy: 1e-9)
        XCTAssertEqual(times[2], 0.05, accuracy: 1e-9)

        // A passer stripped early in the sack is still being taken down until it is secured.
        var sack = play(.sack, yards: -7, group: group, result: .sacked)
        let edge = group.defense[0]
        sack.pass?.sackFinish = SackFinish(firstID: edge.id, sharedID: nil, firstContact: 2.3, sharedContact: nil, securedAt: 2.62)
        let rushes = PassContactFacts(rushes: [PocketRush(rusher: edge, lastStep: 0.3, contact: 2.3)])
        for (strip, held) in [(0.0, 0.32), (0.5, 0.16), (1.0, 0.0)] {
            var fixed = LooseBall.Assumptions()
            fixed.strip = strip
            let passer = try XCTUnwrap(pool(sack, group.passer, forcer: edge, facts: rushes, assuming: fixed)[group.passer.id])
            XCTAssertEqual(passer.arrival, feel(group.passer) + held, accuracy: 1e-9)
        }

        // A runner who lost it with nobody touching him was not going down. He brakes from full speed past the
        // spot first, as the receiver stops his route on an interception. With a tackler he just feels it go.
        var carry = PlayEvent(id: 0, quarter: 2, seconds: 400, offenseID: 8, down: 2, toGo: 7, spot: 41, kind: .run, yards: 6)
        carry.carrierID = group.back.id
        let back = group.back
        XCTAssertEqual(try XCTUnwrap(pool(carry, back, forcer: tackler)[back.id]).arrival, feel(back), accuracy: 1e-9)
        let alone = try XCTUnwrap(pool(carry, back, forcer: nil)[back.id])
        let pace = RushApproach.topSpeed(back), braking = max(3, 4.65 + (back.skills.speed - 68) * 0.032)
        let past = pace * feel(back) + pace * pace / (2 * braking)
        XCTAssertEqual(alone.arrival, feel(back) + pace / braking, accuracy: 1e-9)
        XCTAssertEqual(alone.arrival(at: FieldPoint(depth: 6, width: 0)),
                       feel(back) + pace / braking + RushApproach.runTime(past - LooseBall.reach, back), accuracy: 1e-9)
        XCTAssertEqual(alone.arrival(at: FieldPoint(depth: 6 + past, width: 0)), feel(back) + pace / braking, accuracy: 1e-9)

        // The study offset still adds to whatever the play gives him.
        var later = LooseBall.Assumptions()
        later.carrierDelay = 0.25
        XCTAssertEqual(try XCTUnwrap(pool(caught, receiver, forcer: tackler, assuming: later)[receiver.id]).arrival,
                       feel(receiver) + 0.25, accuracy: 1e-9)
    }
}
