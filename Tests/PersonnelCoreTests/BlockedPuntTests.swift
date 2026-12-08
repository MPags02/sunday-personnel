import XCTest
@testable import PersonnelCore

final class BlockedPuntTests: XCTestCase {
    private let clubs = Career(seed: 64511).clubs

    private func units() throws -> (punter: Athlete, coverage: [Athlete], returning: [Athlete], kicking: Int, receiving: Int) {
        let kicking = try AvailableRoster(clubs[0]), receiving = try AvailableRoster(clubs[1])
        let punter = kicking.specialist(.p)
        let returner = receiving.returner(for: .punt, wear: [:], nearGoal: false)
        return (punter, kicking.specialTeams(.puntCoverage, specialist: punter, wear: [:]),
                receiving.specialTeams(.puntReturn, specialist: returner, wear: [:]), kicking.club.id, receiving.club.id)
    }

    func testMoreRushersAndASlowerGetOffBlockMorePunts() throws {
        let u = try units()
        let protection = BlockedPunt.protectorSlots.map { u.coverage[$0] }
        let six = BlockedPunt.rushers(returning: u.returning, help: (true, true))
        let eight = BlockedPunt.rushers(returning: u.returning, help: (false, false))
        XCTAssertEqual(six.count, 6)
        XCTAssertEqual(eight.count, 8)
        XCTAssertLessThan(BlockedPunt.chance(punter: u.punter, protection: protection, rush: six),
                          BlockedPunt.chance(punter: u.punter, protection: protection, rush: eight))
        var slow = u.punter, quick = u.punter
        slow.skills.technique = 50
        quick.skills.technique = 85
        XCTAssertLessThan(BlockedPunt.chance(punter: quick, protection: protection, rush: eight),
                          BlockedPunt.chance(punter: slow, protection: protection, rush: eight))
    }

    func testEveryLooseBallIsSettledByThePlayersOnTheField() throws {
        let u = try units()
        var blocks = 0, crossed = 0, kept = 0, scores = 0, safeties = 0, returns = 0
        for seed in 0..<400_000 {
            let spot = seed % 2 == 0 ? 8 : 35
            guard let block = BlockedPunt.resolve(punter: u.punter, coverage: u.coverage, returning: u.returning,
                                                  help: (false, false), spot: spot, kickingClub: u.kicking,
                                                  receivingClub: u.receiving, seed: UInt64(seed)) else { continue }
            blocks += 1
            XCTAssertTrue(u.returning.contains { $0.id == block.blockerID })
            XCTAssertTrue(u.coverage.contains { $0.id == block.protectorID })
            XCTAssertFalse(block.touchdown && block.safety)
            if block.crossedLine {
                crossed += 1
                XCTAssertNil(block.recovererID)
                XCTAssertGreaterThan(block.looseSpot, spot)
                XCTAssertNotNil(block.receivingStart)
                continue
            }
            XCTAssertLessThan(block.looseSpot, spot)
            if block.touchdown { scores += 1; XCTAssertNil(block.receivingStart); continue }
            if block.safety { safeties += 1; XCTAssertNil(block.receivingStart); continue }
            let start = try XCTUnwrap(block.receivingStart)
            XCTAssertTrue((1...99).contains(start))
            if block.recoveringClubID == u.kicking {
                kept += 1
                XCTAssertEqual(block.returnYards, 0)
                if let recoverer = block.recovererID { XCTAssertTrue(u.coverage.contains { $0.id == recoverer }) }
            } else {
                let recoverer = try XCTUnwrap(block.recovererID)
                XCTAssertTrue(u.returning.contains { $0.id == recoverer })
                if block.returnYards > 0 { returns += 1 }
            }
        }
        XCTAssertGreaterThan(blocks, 1_000)
        for count in [crossed, kept, scores, safeties, returns] { XCTAssertGreaterThan(count, 20) }
    }

    func testBlockedPuntsCountAsPuntsAndCreditTheBlocker() throws {
        var found = 0
        let league = Career(seed: 64511)
        for fixture in league.schedule.prefix(272) where found < 6 {
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                        seed: 33_600_000 + UInt64(fixture.id))
            let record = try JSONDecoder().decode(GameRecord.self, from: JSONEncoder().encode(game.finish()))
            var punts: [Int: Int] = [:], blocked: [Int: Int] = [:], credits: [Int: Int] = [:]
            for (index, play) in record.events.enumerated() where play.kind == .punt {
                let punter = try XCTUnwrap(play.carrierID)
                punts[punter, default: 0] += 1
                guard let block = play.puntBlock else { continue }
                found += 1
                blocked[punter, default: 0] += 1
                credits[block.blockerID, default: 0] += 1
                XCTAssertTrue(play.defensiveUnit.contains(block.blockerID))
                XCTAssertNil(play.returnerID)
                XCTAssertEqual(play.film(name: { "Player \($0)" }).credits.first { $0.label == "Blocked by" }?.value,
                               "Player \(block.blockerID)")
                guard index + 1 < record.events.count, record.events[index + 1].quarter == play.quarter else { continue }
                let next = record.events[index + 1]
                if block.touchdown {
                    // The try is filed on the same play.
                    XCTAssertTrue((6...8).contains(play.points))
                    XCTAssertNotEqual(play.scoringTeam, play.offenseID)
                } else if block.safety {
                    XCTAssertEqual(play.points, 2)
                    XCTAssertNotEqual(play.scoringTeam, play.offenseID)
                    XCTAssertNotNil(next.safetyKick)
                } else if let start = block.receivingStart {
                    XCTAssertNotEqual(next.offenseID, play.offenseID)
                    if next.kind != .offensivePenalty && next.kind != .defensivePenalty { XCTAssertEqual(next.spot, start) }
                }
            }
            for (punter, count) in punts {
                XCTAssertEqual(record.players[punter]?.punting?.punts, count)
                XCTAssertEqual(record.players[punter]?.punting?.blocked ?? 0, blocked[punter] ?? 0)
            }
            for (blocker, count) in credits {
                XCTAssertEqual(record.players[blocker]?.kickBlocks?.punts, count)
                XCTAssertGreaterThanOrEqual(record.players[blocker]?.kickBlocks?.blocks ?? 0, count)
            }
        }
        XCTAssertGreaterThan(found, 0)
    }

    func testAScoopAndScoreOnABlockedPunt() throws {
        var play = PlayEvent(id: 4, quarter: 3, seconds: 300, offenseID: 0, down: 4, toGo: 7, spot: 30, kind: .punt, yards: 0)
        play.carrierID = 10
        play.points = 6
        play.scoringTeam = 1
        play.puntBlock = PuntBlock(blockerID: 21, protectorID: 11, rushers: 8, crossedLine: false, looseSpot: 19,
                                   recovererID: 22, recoveringClubID: 1, returnYards: 19, kickingClubID: 0)
        let row = ScoringPlay(play, club: 1, awayScore: 6, homeScore: 0)
        XCTAssertEqual(row.action, .blockedPunt)
        XCTAssertEqual(row.scorer, 22)
        XCTAssertEqual(row.yards, 19)
        XCTAssertTrue(play.film(name: { "Player \($0)" }).result.hasPrefix("Blocked punt"))

        var box = GameRecord(homeID: 0, awayID: 1)
        box.append(play)
        XCTAssertEqual(box.awayPoints, 6)
        XCTAssertEqual(box.players[10]?.punting?.punts, 1)
        XCTAssertEqual(box.players[10]?.punting?.blocked, 1)
        XCTAssertEqual(box.players[21]?.kickBlocks?.punts, 1)
        XCTAssertEqual(box.players[21]?.kickBlocks?.facts, ["1 blocked punt"])
        XCTAssertEqual(box.players[22]?.kickBlocks, KickBlockLine(blocks: 0, recoveries: 1, returnYards: 19, touchdowns: 1))
    }
}
