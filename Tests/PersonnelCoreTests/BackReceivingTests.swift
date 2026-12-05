import XCTest
@testable import PersonnelCore

final class BackReceivingTests: XCTestCase {
    func testCoachFavorsAReceivingBackAndCanPreferProtection() throws {
        let career = Career(seed: 64516)
        let defense = try AvailableRoster(career.clubs[7])
        func calls(receiving: Double, attack: Attack) throws -> Int {
            var team = career.clubs[0]
            for index in team.players.indices where team.players[index].position == .rb {
                team.players[index].skills.hands = receiving
                team.players[index].skills.technique = receiving
                team.players[index].skills.speed = receiving
            }
            let base = Formation(attackers: try AvailableRoster(team), defenders: defense, nickel: true, heavy: false,
                                 targetDraw: 0.12, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
            var called = 0
            for seed in UInt64(1)...1024 {
                var draw = RandomSource(seed: seed), group = base
                group.callBackfieldRoute(for: attack, draw: &draw)
                if group.backReadAlignment != nil { called += 1 }
            }
            return called
        }
        let specialist = try calls(receiving: 90, attack: .quick)
        XCTAssertGreaterThan(specialist, try calls(receiving: 48, attack: .quick))
        XCTAssertGreaterThan(specialist, try calls(receiving: 90, attack: .protected))
    }

    func testBackfieldCallUsesScoutedCoverageAndLeavesCatchSkillToTheThrow() throws {
        let career = Career(seed: 64516)
        let defense = try AvailableRoster(career.clubs[7])
        let initial = try AvailableRoster(career.clubs[0])
        let formation = Formation(attackers: initial, defenders: defense, nickel: true, heavy: false,
                                  targetDraw: 0.12, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        let backfieldMarker = formation.defense[4].id
        let slotMarker = formation.defense[6].id

        func count(hands: Double, opposingCoverage: Double) throws -> Int {
            var offense = career.clubs[0]
            for index in offense.players.indices where offense.players[index].position == .rb {
                offense.players[index].skills.hands = hands
            }
            let scoutRead = Skills(power: 70, speed: opposingCoverage, technique: opposingCoverage,
                                  awareness: opposingCoverage, hands: 70, stamina: 70)
            offense.plan.opponentRead = [backfieldMarker: scoutRead, slotMarker: scoutRead]
            let base = Formation(attackers: try AvailableRoster(offense), defenders: defense, nickel: true, heavy: false,
                                 targetDraw: 0.12, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
            return (1...1024).reduce(0) { total, seed in
                var group = base
                var draw = RandomSource(seed: UInt64(seed))
                group.callBackfieldRoute(for: .quick, draw: &draw)
                return total + (group.backReadAlignment == nil ? 0 : 1)
            }
        }

        let favorable = try count(hands: 55, opposingCoverage: 55)
        XCTAssertEqual(favorable, try count(hands: 90, opposingCoverage: 55))
        XCTAssertGreaterThan(favorable, try count(hands: 55, opposingCoverage: 90))
    }

    func testAlignmentChangesTheBacksMatchupAndHisAvailableHelp() throws {
        let career = Career(seed: 64516)
        let offense = try AvailableRoster(career.clubs[0]), defense = try AvailableRoster(career.clubs[7])
        for nickel in [false, true] {
            let base = Formation(attackers: offense, defenders: defense, nickel: nickel, heavy: !nickel,
                                 targetDraw: 0.12, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
            var alignments = Set<String>()
            for seed in 1...512 {
                var draw = RandomSource(seed: UInt64(seed)), group = base
                group.callBackfieldRoute(for: .spread, draw: &draw)
                guard let alignment = group.backReadAlignment else { continue }
                alignments.insert(alignment.rawValue)
                XCTAssertEqual(group.target.id, group.back.id)
                let expected = group.defense[alignment == .backfield ? 4 : 6]
                let duties = group.coverageDuties(shell: .press, safetyDown: false, draw: &draw)
                XCTAssertEqual(duties.short.id, expected.id)
                XCTAssertNotEqual(duties.outlet.id, expected.id)
                for protect in [false, true] {
                    let helper = group.secondaryReceiver(keptIn: protect, draw: draw.unit())
                    XCTAssertEqual(helper.position, .te)
                    XCTAssertNotEqual(helper.id, group.back.id)
                    let second = group.progressionRoute(for: .spread, outlet: helper, duties: duties, safetyDown: false, draw: &draw)
                    XCTAssertFalse([group.back.id, helper.id].contains(second.receiver.id))
                    XCTAssertFalse([duties.short.id, duties.deep.id, duties.outlet.id].contains(second.defender.id))
                }
            }
            XCTAssertEqual(alignments, ["Backfield", "Slot"])
        }
    }

    func testGameFilmRecordsBackReleasesAndRunsAfterCatchUsingTheActualTarget() throws {
        let career = Career(seed: 69218)
        var backfield = 0, slot = 0, caughtBehindLine = 0, protected = 0, overFifty = 0
        var verticalBack = 0, verticalSlot = 0
        for seed in 1...64 {
            var game = try FootballGame(home: career.clubs[seed % 32], away: career.clubs[(seed + 1) % 32], seed: UInt64(seed))
            for play in game.finish().events {
                guard let pass = play.pass else { continue }
                if play.kind == .completion, play.yards > 50 { overFifty += 1 }
                guard let alignment = pass.backReadAlignment else { continue }
                let back = play.offensiveUnit[1]
                XCTAssertEqual(play.firstReadID, back)
                XCTAssertNotEqual(pass.secondRead?.receiverID, back)
                if let pickup = pass.pickup {
                    protected += 1
                    XCTAssertNotEqual(pickup.playerID, back)
                    // The helper can check down only after a chip he made (#246).
                    if pass.target == .outlet { XCTAssertTrue(pickup.madeContact) }
                }
                if alignment == .backfield { backfield += 1; verticalBack += pass.lookedDeep ? 1 : 0 }
                else { slot += 1; verticalSlot += pass.lookedDeep ? 1 : 0 }
                guard let air = pass.targetAirYards, play.targetID == back, play.kind == .completion else { continue }
                XCTAssertGreaterThanOrEqual(play.yards, min(air, 100 - play.spot))
                if air < 0 {
                    caughtBehindLine += 1
                    if alignment == .slot { XCTAssertEqual(pass.screen, .perimeter) }
                    let saved = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(play))
                    XCTAssertEqual(saved.pass?.backReadAlignment, alignment)
                    let chart = saved.film(name: { "Player \($0)" }).chart
                    XCTAssertTrue(chart.contains { $0.label == "First read" && $0.value.hasSuffix(alignment.rawValue) })
                    XCTAssertTrue(chart.contains { $0.label == "Target depth" && $0.value == "\(air) air yd" })
                }
            }
        }
        XCTAssertGreaterThan(caughtBehindLine, 0)
        XCTAssertGreaterThan(protected, 0)
        XCTAssertGreaterThan(overFifty, 0)
        XCTAssertGreaterThan(Double(verticalSlot) / Double(slot), Double(verticalBack) / Double(backfield))
    }

    func testDistanceAndPursuitAffectDifferentPartsOfTheCatch() {
        let qb = Career(seed: 381).clubs[0].depth(at: .qb)[0]
        XCTAssertGreaterThan(Passing.placement(qb, deep: true, outlet: false, airYards: 16),
                             Passing.placement(qb, deep: true, outlet: false, airYards: 45))
        var openYards = 0, closedYards = 0, chasedYards = 0
        for seed in UInt64(1)...2048 {
            openYards += ReceivingPlay.afterCatch(speed: 82, pursuit: 60, open: true, nearLine: false, seed: seed)
            closedYards += ReceivingPlay.afterCatch(speed: 82, pursuit: 60, open: false, nearLine: false, seed: seed)
            chasedYards += ReceivingPlay.afterCatch(speed: 82, pursuit: 90, open: true, nearLine: false, seed: seed)
        }
        XCTAssertGreaterThan(openYards, closedYards)
        XCTAssertGreaterThan(openYards, chasedYards)
    }

    func testCompletedScreenBehindTheLineKeepsItsLossAndOldFilmHasNoAlignment() throws {
        var play = PlayEvent(id: 1, quarter: 1, seconds: 380, offenseID: 0, down: 1, toGo: 10, spot: 35, kind: .completion, yards: -2)
        play.firstReadID = 12
        play.targetID = 12
        play.pass = PassEvidence(lookedDeep: false, target: .underneath, routeTime: 1.5, pressureTime: 2,
                                 actionTime: 1.7, separated: false, pressured: false, result: .caught, yards: -2)
        let saved = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(play))
        let film = saved.film(name: { "Player \($0)" })
        XCTAssertEqual(film.result, "Complete · loss of 2 yards")
        XCTAssertTrue(film.chart.contains { $0.label == "First read" && $0.value == "Player 12" })
    }

    /// Checks the next series after every interception in order, and counts each kind of start.
    private func checkNextSeries(_ events: [PlayEvent], returns: inout Int, touchbacks: inout Int, emerged: inout Int) throws {
        // An interceptor who loses the ball restarts by the loose-ball rules (#218), which have their own tests.
        for (pick, next) in zip(events, events.dropFirst()) where pick.kind == .interception && pick.contactFumble == nil {
            let air = try XCTUnwrap(pick.pass?.interceptionDepth)
            let origin = min(100, max(-9, 100 - pick.spot - air))
            let startingSpot = pick.interceptionRun?.returnFrom ?? origin
            if let chart = pick.interceptionRun {
                XCTAssertEqual(chart.fieldedAt, origin)
                if startingSpot != origin {
                    XCTAssertTrue((1...4).contains(origin))
                    XCTAssertLessThanOrEqual(startingSpot, 0)
                }
            }
            if pick.points >= 6 {
                XCTAssertEqual(pick.returnerID, pick.defenderID)
                XCTAssertEqual(try XCTUnwrap(pick.returnYards), 100 - startingSpot)
            } else if next.quarter == pick.quarter && next.offenseID != pick.offenseID {
                XCTAssertEqual(next.down, 1)
                if let runner = pick.returnerID {
                    XCTAssertEqual(runner, pick.defenderID)
                    returns += 1
                    if startingSpot <= 0 { emerged += 1 }
                    XCTAssertEqual(next.spot, startingSpot + (try XCTUnwrap(pick.returnYards)))
                } else {
                    XCTAssertNil(pick.returnYards)
                    if origin <= 0 {
                        touchbacks += 1
                        XCTAssertEqual(next.spot, 20)
                    } else {
                        XCTAssertLessThanOrEqual(startingSpot, 0)
                        XCTAssertEqual(next.spot, origin)
                    }
                }
            }
        }
    }

    func testInterceptionStartsTheNextSeriesAtTheChartedCatchAndReturnSpot() throws {
        XCTAssertEqual(ReceivingPlay.interceptionSpot(from: 1, airYards: -2), 0)
        XCTAssertEqual(ReceivingPlay.interceptionSpot(from: 50, airYards: -2), 48)
        XCTAssertEqual(ReceivingPlay.interceptionSpot(from: 50, airYards: 47), 97)
        XCTAssertEqual(ReceivingPlay.interceptionSpot(from: 99, airYards: 1), 100)
        let career = Career(seed: 81329)
        var returns = 0, touchbacks = 0, emerged = 0
        for seed in 1...128 {
            var game = try FootballGame(home: career.clubs[seed % 32], away: career.clubs[(seed + 1) % 32], seed: UInt64(seed))
            let events = game.finish().events
            try checkNextSeries(events, returns: &returns, touchbacks: &touchbacks, emerged: &emerged)
        }
        XCTAssertGreaterThan(returns, 0)
        XCTAssertGreaterThan(touchbacks, 0)
        // A return out of the end zone is too rare to rely on in these games. Find one near the goal line
        // and give it the same checks. It counts only toward that result.
        emerged = 0
        for seed in 1...10_000 where emerged == 0 {
            let home = career.clubs[seed % 32]
            var drive = try FootballGame(home: home, away: career.clubs[(seed + 1) % 32], seed: UInt64(seed),
                                         regulationQuarter: 2, seconds: 700, homeDriveAt: 70, homeTimeouts: 3)
            for _ in 0..<8 {
                guard let play = drive.advance(), play.offenseID == home.id else { break }
                guard play.kind == .interception else { continue }
                _ = drive.advance()
                var otherReturns = 0, otherTouchbacks = 0
                try checkNextSeries(drive.record.events, returns: &otherReturns, touchbacks: &otherTouchbacks, emerged: &emerged)
                break
            }
        }
        XCTAssertGreaterThan(emerged, 0)
    }

    func testBackedUpPasserCanBeInterceptedForATouchdownAtTheMeasuredReturnDistance() throws {
        let league = Career(seed: 81329)
        var home = league.clubs[0]
        let away = league.clubs[1]
        home.plan.offense = .quick
        let passer = try XCTUnwrap(home.depth(at: .qb).first)
        let index = try XCTUnwrap(home.players.firstIndex { $0.id == passer.id })
        home.players[index].skills.technique = 45
        home.players[index].style.risk = 0.88

        // Isolate a short defensive return opportunity on the first drive of a tied game.
        for seed in UInt64(1)...256 {
            var game = try FootballGame(home: home, away: away, seed: seed, fourthQuarterSeconds: 720,
                                        homeDriveAt: 1, homeTimeouts: 3)
            for _ in 0..<12 {
                guard let pick = game.advance(), pick.offenseID == home.id else { break }
                guard pick.kind == .interception else { continue }
                guard pick.points >= 6 else { break }
                let air = try XCTUnwrap(pick.pass?.interceptionDepth)
                let defender = try XCTUnwrap(pick.defenderID)
                XCTAssertTrue(pick.defensiveUnit.contains(defender))
                XCTAssertEqual(pick.returnerID, defender)
                XCTAssertEqual(pick.returnYards, max(0, pick.spot + air))
                XCTAssertEqual(pick.scoringTeam, away.id)
                let kickoff = try XCTUnwrap(game.advance())
                XCTAssertEqual(kickoff.kind, .kickoff)
                XCTAssertEqual(kickoff.offenseID, home.id)
                return
            }
        }
        XCTFail("The backed-up offense never conceded a pick-six.")
    }
}
