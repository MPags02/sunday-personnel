import Foundation
import XCTest
@testable import PersonnelCore

final class SackProtectionTests: XCTestCase {
    func testSackYardageFollowsTheOfficialSpotThroughWeekSeasonAndMixedCareer() throws {
        var game = GameRecord(homeID: 1, awayID: 2)
        for (index, yards) in [0, -1, -15].enumerated() {
            var play = snap()
            play.yards = yards
            if index == 2 { play.defenderID = nil }
            game.append(play)
        }
        let qb = try XCTUnwrap(game.players[10])
        XCTAssertEqual(qb.sackLoss, SackLoss(count: 3, yards: 16))
        XCTAssertEqual(qb.attempts, 0)
        XCTAssertEqual(qb.passYards, 0)
        XCTAssertEqual(qb.rushYards, 0)
        XCTAssertTrue(qb.headline(at: .qb).contains("3 sacks taken (−16 yd)"))
        let fixture = Fixture(id: 1, week: 2, home: 1, away: 2)
        let weekly = try XCTUnwrap(LeagueGameStats(game, year: 2030, fixture: fixture, homeRoster: Set(10...20)))
        let stored = try PropertyListDecoder().decode(LeagueGameStats.self, from: PropertyListEncoder().encode(weekly))
        let work = try XCTUnwrap(stored.quarterbackWork().first { $0.club == 1 })
        XCTAssertEqual(work.plays, 3)
        XCTAssertEqual(work.yards, -16)
        var career = PlayerLine()
        career.sacksTaken = 2
        career.add(qb)
        XCTAssertEqual(career.sacksTaken, 5)
        XCTAssertEqual(career.sackLoss, qb.sackLoss)
        XCTAssertEqual(career.sackLoss?.evaluationYards(totalSacks: career.sacksTaken), 28)
        XCTAssertFalse(career.headline(at: .qb).contains("−16 yd"))
        XCTAssertEqual(try PropertyListDecoder().decode(PlayerLine.self, from: PropertyListEncoder().encode(career)), career)
    }

    private func snap(_ lane: RushLane = .edge, timing: SackTiming? = .beforeFirstRelease,
                      result: PassResult = .sacked, helped: Bool = false) -> PlayEvent {
        var play = PlayEvent(id: 1, quarter: 2, seconds: 89, offenseID: 1, down: 3, toGo: 8, spot: 50,
                             kind: result == .sacked ? .sack : .incompletion, yards: result == .sacked ? -5 : 0)
        play.offensiveUnit = Array(10...20)
        play.defensiveUnit = Array(100...110)
        play.passerID = 10
        play.coverage = .quarters
        play.extraBlocker = helped
        play.blockerID = lane == .edge ? 12 : 13
        play.rusherID = lane == .edge ? 100 : 101
        play.defenderID = play.rusherID
        var pass = PassEvidence(lookedDeep: true, target: nil, routeTime: 2.6, pressureTime: 2.0, actionTime: 2.0,
                                separated: false, pressured: true, result: result, yards: play.yards)
        pass.sackTiming = result == .sacked ? timing : nil
        pass.rushLane = lane
        pass.otherRush = lane == .edge ? RushAssignment(blockerID: 13, rusherID: 101) : RushAssignment(blockerID: 12, rusherID: 100)
        if helped { pass.pickup = ProtectionPickup(playerID: 11, madeContact: true, boughtRelease: false, expectedContact: 76) }
        play.pass = pass
        return play
    }

    func testOnlyTheLosingAssignmentGetsTheSackIncludingOnHelpedPasses() {
        var game = GameRecord(homeID: 1, awayID: 2)
        game.chartsSackProtection = true
        let edge = snap(helped: true), inside = snap(.interior, helped: true), extended = snap(timing: .extendedPlay)
        let escape = snap(.interior, result: .thrownAway)
        for play in [edge, inside, extended, escape] { game.append(play) }
        XCTAssertEqual(edge.sackAllowedBy, 12)
        XCTAssertEqual(inside.sackAllowedBy, 13)
        XCTAssertEqual(extended.sackResponsibility, .extendedPlay)
        XCTAssertNil(extended.sackAllowedBy)
        XCTAssertNil(escape.sackResponsibility)
        XCTAssertEqual(game.players[12]?.sacksAllowed, 1)
        XCTAssertEqual(game.players[13]?.sacksAllowed, 1)
        XCTAssertNil(game.players[11]?.sacksAllowed)
        XCTAssertEqual(game.players[13]?.film?.pressuresAllowed, 2)
        XCTAssertEqual(game.players[10]?.sacksTaken, 3)
        XCTAssertEqual(game.players[12]?.protectionHeadline, "1 sack allowed · 4 charted pass blocks")
        XCTAssertEqual(edge.film(name: { String($0) }).credits.filter { $0.label == "Sack allowed" }.map(\.value), ["12"])
    }

    func testFiveLineSlotsGetThePlayedDropbackIncludingAReplacementOutsideTheChartedDuel() throws {
        var game = GameRecord(homeID: 1, awayID: 2)
        game.chartsLinePassSnaps = true
        game.chartsSackProtection = true
        let first = snap(helped: true)
        game.append(first)
        var replacement = snap(timing: .extendedPlay)
        replacement.offensiveUnit[6] = 303
        game.append(replacement)
        for kind in [PlayKind.incompletion, .run, .offensivePenalty] {
            var ignored = first
            ignored.kind = kind
            ignored.spike = kind == .incompletion
            game.append(ignored)
        }
        XCTAssertEqual(game.players.values.compactMap(\.linePassSnaps).reduce(0, +), 10)
        XCTAssertEqual(game.players[16]?.linePassSnaps, 1)
        XCTAssertEqual(game.players[303]?.linePassSnaps, 1)
        XCTAssertEqual(game.players[12]?.linePassSnaps, 2)
        XCTAssertNil(game.players[11]?.linePassSnaps)
        let fixture = Fixture(id: 8, week: 1, home: 1, away: 2)
        let gameStats = try XCTUnwrap(LeagueGameStats(game, year: 2026, fixture: fixture,
                                                      homeRoster: Set(first.offensiveUnit + [303])))
        let archived = try PropertyListDecoder().decode(LeagueGameStats.self, from: PropertyListEncoder().encode(gameStats))
        XCTAssertEqual(archived.contribution(for: 12, stat: .sacksAllowed, position: .ot)?.valueLabel(for: .sacksAllowed),
                       "1 sack allowed · 2 pass-blocking snaps")
        XCTAssertEqual(archived.contribution(for: 303, stat: nil, position: .ot)?.valueLabel(for: nil), "1 pass-blocking snap")
        XCTAssertEqual(game.players[303]?.headline(at: .ot), "1 recorded pass-blocking snap")
        var old = GameRecord(homeID: 1, awayID: 2)
        old.append(first)
        var career = try XCTUnwrap(old.players[16])
        XCTAssertNil(career.linePassSnaps)
        career.add(try XCTUnwrap(game.players[16]))
        XCTAssertEqual(career.linePassSnaps, 1)
        XCTAssertTrue(career.snapSummary(at: .ot).contains("1 recorded in pass protection"))
        XCTAssertEqual(try PropertyListDecoder().decode(PlayerLine.self, from: PropertyListEncoder().encode(career)), career)
    }

    func testAFreeOrUnknownRushCannotBeChargedToAnotherNearbyBlocker() {
        var unassigned = snap()
        unassigned.blockerID = nil
        XCTAssertEqual(unassigned.sackResponsibility, .unassigned)
        var inconsistent = snap()
        inconsistent.rusherID = 105
        XCTAssertEqual(inconsistent.sackResponsibility, .unassigned)
        var outsideUnit = snap()
        outsideUnit.blockerID = 25
        XCTAssertEqual(outsideUnit.sackResponsibility, .unassigned)
        var foul = snap()
        foul.kind = .offensivePenalty
        XCTAssertNil(foul.sackResponsibility)
        for play in [unassigned, inconsistent, outsideUnit, foul] { XCTAssertNil(play.sackAllowedBy) }
        var missing = snap()
        missing.pass = nil
        XCTAssertEqual(missing.sackResponsibility, .uncharted)
    }

    func testLegacyAndClubSplitsMergeWithoutTurningUnknownSetsIntoZeroSacks() throws {
        var old = GameRecord(homeID: 1, awayID: 2)
        old.append(snap(timing: nil))
        let data = try PropertyListEncoder().encode(old)
        let historical = try PropertyListDecoder().decode(GameRecord.self, from: data)
        XCTAssertNil(historical.events[0].sackAllowedBy)
        XCTAssertEqual(historical.events[0].sackResponsibility, .uncharted)
        var career = try XCTUnwrap(historical.players[12])
        XCTAssertNil(career.sacksAllowed)
        XCTAssertEqual(career.protectionHeadline, "Sacks allowed uncharted · 1 pass block")
        var firstClub = GameRecord(homeID: 1, awayID: 2)
        firstClub.chartsSackProtection = true
        firstClub.append(snap())
        var nextClub = GameRecord(homeID: 1, awayID: 2)
        nextClub.chartsSackProtection = true
        nextClub.append(snap(.interior))
        let here = try XCTUnwrap(firstClub.players[12]), there = try XCTUnwrap(nextClub.players[12])
        XCTAssertEqual(here.sacksAllowed, 1)
        XCTAssertEqual(there.sacksAllowed, 0)
        career.add(here)
        career.add(there)
        XCTAssertEqual(career.protectionHeadline, "1 sack allowed · 2 charted pass blocks · 1 uncharted")
        let restored = try PropertyListDecoder().decode(PlayerLine.self, from: PropertyListEncoder().encode(career))
        XCTAssertEqual(restored, career)
    }

    func testLiveFilmReconcilesWithOfficialQBSacksAndStoredBoxScores() throws {
        let league = Career(seed: 3187)
        var edges = 0, interior = 0, extended = 0
        for n in 0..<24 {
            var simulation = try FootballGame(home: league.clubs[n], away: league.clubs[n + 1], seed: UInt64(n + 400))
            let game = simulation.finish()
            let archived = try XCTUnwrap(ArchivedGameBook(GameBook(game: game, clubs: league.clubs))?.read())
            for club in [game.homeID, game.awayID] {
                let sacks = game.events.filter { $0.offenseID == club && $0.kind == .sack }
                let players = club == game.homeID ? archived.home : archived.away
                let defense = club == game.homeID ? archived.away : archived.home
                XCTAssertEqual(players.reduce(0) { $0 + $1.line.sacksTaken }, sacks.count)
                XCTAssertEqual(defense.reduce(0) { $0 + $1.line.defensiveSacks }, Double(sacks.count))
                var onBlocker = 0, afterRead = 0, unblocked = 0
                for play in sacks {
                    switch play.sackResponsibility {
                    case .blocker(let blocker):
                        XCTAssertTrue(play.offensiveUnit[2...6].contains(blocker) ||
                                      (play.pass?.blitz?.helperPicksUp == true && play.pass?.pickup?.playerID == blocker))
                        XCTAssertTrue(play.defensiveUnit.contains(try XCTUnwrap(play.rusherID)))
                        XCTAssertEqual(play.defenderID, try XCTUnwrap(play.pass?.sackFinish).firstID)
                        XCTAssertNil(play.pass?.secondRead)
                        onBlocker += 1
                        if play.pass?.rushLane == .edge { edges += 1 } else { interior += 1 }
                    case .extendedPlay:
                        XCTAssertNotNil(play.pass?.secondRead)
                        afterRead += 1
                    case .unassigned:
                        XCTAssertEqual(play.pass?.blitz?.arrivedFirst, true)
                        XCTAssertNil(play.blockerID)
                        unblocked += 1
                    default: XCTFail("A current sack must have a documented result")
                    }
                }
                extended += afterRead
                XCTAssertEqual(onBlocker + afterRead + unblocked, sacks.count)
                XCTAssertEqual(players.compactMap { $0.line.sacksAllowed }.reduce(0, +), onBlocker)
                for row in players where row.line.sacksAllowed != nil {
                    XCTAssertEqual(row.line.sacksAllowed, sacks.filter { $0.sackAllowedBy == row.id }.count)
                    XCTAssertEqual(row.line.film?.sackProtection?.sets, row.line.film?.passBlocks)
                }
            }
        }
        XCTAssertGreaterThan(edges, 0)
        XCTAssertGreaterThan(interior, 0)
        XCTAssertGreaterThan(extended, 0)
    }
}
