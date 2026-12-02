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
                                                  PocketRush(rusher: blitzer, lastStep: 0.20, contact: blitzerAt)])
            let made = LooseBall.contenders(event, group: group, carrier: group.passer, tacklers: [edge], forcer: edge,
                                            facts: facts, draws: .init(key: 9), assuming: fixed)
            XCTAssertEqual(made.count, Set(made.map(\.player.id)).count)
            return Dictionary(uniqueKeysWithValues: made.map { ($0.player.id, $0) })
        }
        let blocked = pool(tackleAt: 9, blitzerAt: 2.4)
        XCTAssertEqual(blocked[group.passer.id]?.arrival, 0)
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
        let screen = pool(tackleAt: 9, blitzerAt: 2.4, screen: true)
        XCTAssertEqual(Set(screen.keys), Set([group.passer, edge, tackle, blitzer, beaten, engaged].map(\.id)))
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

    func testTheFumbleAndForcerDoNotDependOnWhoCanRecover() throws {
        let group = try formation()
        let first = group.defense[0], second = group.defense[1]
        var event = play(.sack, yards: -7, group: group, result: .sacked)
        event.pass?.sackFinish = SackFinish(firstID: first.id, sharedID: second.id, tackleAssistID: second.id,
                                            firstContact: 2.3, sharedContact: 2.35, securedAt: 2.5)
        let facts = PassContactFacts(rushes: [first, second].map { PocketRush(rusher: $0, lastStep: 0.2, contact: 2.3) })
        var bare = event
        bare.pass?.screen = .back
        var forcers = Set<Int>(), changed = 0, teammates = 0
        for seed in UInt64(0)..<20_000 {
            let state = seed &* 0x9e3779b97f4a7c15
            let full = ContactFumble.resolve(event, group: group, facts: facts, seed: state)
            let small = ContactFumble.resolve(bare, group: group, seed: state)
            XCTAssertEqual(full?.carrierID, small?.carrierID)
            XCTAssertEqual(full?.forcedBy, small?.forcedBy)
            guard let full, let small else { continue }
            forcers.insert(try XCTUnwrap(full.forcedBy))
            if full.recoveredBy != small.recoveredBy { changed += 1 }
            // Only his team decides whether the fumble is lost.
            XCTAssertEqual(full.lost, group.defense.contains { $0.id == full.recoveredBy })
            XCTAssertEqual(full.lost, !group.offense.contains { $0.id == full.recoveredBy })
            if !full.lost, full.recoveredBy != group.passer.id { teammates += 1 }
        }
        XCTAssertEqual(forcers, [first.id, second.id])
        XCTAssertGreaterThan(changed, 0)
        XCTAssertGreaterThan(teammates, 0)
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
}
