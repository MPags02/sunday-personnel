import XCTest
@testable import PersonnelCore

final class BlockedFieldGoalTests: XCTestCase {
    private let clubs = Career(seed: 64511).clubs

    func testLongerKicksAndNonSpecialistsAreBlockedMoreOften() throws {
        let kicking = try AvailableRoster(clubs[0]), rushing = try AvailableRoster(clubs[1])
        let protection = kicking.specialTeams(.kickProtection, specialist: kicking.placekicker)
        var draw = RandomSource(seed: 7)
        let rush = KickRush(protection: protection, rush: rushing.specialTeams(.kickRush), draw: &draw)
        let specialist = Placekicking(kicking.placekicker)
        XCTAssertLessThan(BlockedFieldGoal.chance(kicker: specialist, distance: 28, rush: rush),
                          BlockedFieldGoal.chance(kicker: specialist, distance: 44, rush: rush))
        XCTAssertLessThan(BlockedFieldGoal.chance(kicker: specialist, distance: 44, rush: rush),
                          BlockedFieldGoal.chance(kicker: specialist, distance: 54, rush: rush))
        let emergency = try XCTUnwrap(kicking.healthy.first { $0.position == .wr })
        XCTAssertLessThan(BlockedFieldGoal.chance(kicker: specialist, distance: 36, rush: rush),
                          BlockedFieldGoal.chance(kicker: Placekicking(emergency), distance: 36, rush: rush))
    }

    func testEveryLooseBallIsSettledByThePlayersOnTheField() throws {
        let kicking = try AvailableRoster(clubs[0]), rushing = try AvailableRoster(clubs[1])
        let kicker = kicking.placekicker
        let protection = kicking.specialTeams(.kickProtection, specialist: kicker)
        let rush = rushing.specialTeams(.kickRush)
        var blocks = 0, kept = 0, crossed = 0, scores = 0, returns = 0
        for seed in 0..<20_000 {
            var draw = RandomSource(seed: UInt64(seed))
            guard let block = BlockedFieldGoal.resolve(kicker: Placekicking(kicker), distance: 45, accuracy: 0.97,
                    spot: 72, protection: protection, rush: rush, kickingClub: kicking.club.id,
                    defendingClub: rushing.club.id, draw: &draw) else { continue }
            blocks += 1
            XCTAssertTrue(rush.contains { $0.id == block.blockerID })
            XCTAssertTrue(protection.contains { $0.id == block.protectorID })
            if block.crossedLine {
                crossed += 1
                XCTAssertNil(block.recovererID)
                XCTAssertEqual(block.returnYards, 0)
                XCTAssertGreaterThan(block.looseSpot, 72)
                continue
            }
            XCTAssertLessThan(block.looseSpot, 72)
            let recoverer = try XCTUnwrap(block.recovererID)
            if block.recoveringClubID == kicking.club.id {
                kept += 1
                XCTAssertTrue(protection.contains { $0.id == recoverer })
                XCTAssertEqual(block.returnYards, 0)
            } else {
                XCTAssertTrue(rush.contains { $0.id == recoverer })
                XCTAssertLessThanOrEqual(block.returnYards, block.looseSpot)
                if block.touchdown { scores += 1 } else if block.returnYards > 0 { returns += 1 }
            }
        }
        // Most misses this close to a sure make are blocks, and each outcome occurs.
        XCTAssertGreaterThan(blocks, 5_000)
        for count in [kept, crossed, scores, returns] { XCTAssertGreaterThan(count, 20) }
        XCTAssertLessThan(scores, blocks / 5)
    }

    func testBlockedKicksCountAsAttemptsAndHandTheDefenseTheLooseBall() throws {
        var found = 0
        let league = Career(seed: 64511)
        for fixture in league.schedule.prefix(160) {
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                        seed: 64_511_000 + UInt64(fixture.id))
            let record = game.finish()
            var blocked: [Int: Int] = [:], attempts: [Int: Int] = [:], credits: [Int: Int] = [:]
            for (index, play) in record.events.enumerated() where play.kind == .fieldGoal || play.kind == .missedKick {
                let kicker = try XCTUnwrap(play.carrierID)
                attempts[kicker, default: 0] += 1
                guard let block = play.fieldGoalBlock else { continue }
                found += 1
                XCTAssertEqual(play.kind, .missedKick)
                XCTAssertTrue(play.defensiveUnit.contains(block.blockerID))
                blocked[kicker, default: 0] += 1
                credits[block.blockerID, default: 0] += 1
                XCTAssertEqual(play.film(name: { "Player \($0)" }).credits.first { $0.label == "Blocked by" }?.value,
                               "Player \(block.blockerID)")
                guard index + 1 < record.events.count, record.events[index + 1].quarter == play.quarter else { continue }
                let next = record.events[index + 1]
                if block.touchdown {
                    XCTAssertEqual(play.scoringTeam, block.recoveringClubID)
                    XCTAssertEqual(next.kind, .kickoff)
                } else if let start = block.defensiveStart, block.recoveringClubID != play.offenseID {
                    XCTAssertNotEqual(next.offenseID, play.offenseID)
                    XCTAssertEqual(next.spot, start)
                }
            }
            for (kicker, count) in attempts {
                XCTAssertEqual(record.players[kicker]?.fieldGoalAttempts, count)
                XCTAssertEqual(record.players[kicker]?.kickScoring?.blockedFieldGoals ?? 0, blocked[kicker] ?? 0)
            }
            for (blocker, count) in credits { XCTAssertEqual(record.players[blocker]?.kickBlocks?.blocks, count) }
        }
        XCTAssertGreaterThan(found, 2)
    }

    func testAScoopAndScoreIsADefensiveReturnTouchdown() throws {
        var play = PlayEvent(id: 4, quarter: 3, seconds: 300, offenseID: 0, down: 4, toGo: 7, spot: 68,
                             kind: .missedKick, yards: 0)
        play.carrierID = 10
        play.points = 6
        play.scoringTeam = 1
        play.fieldGoalBlock = FieldGoalBlock(blockerID: 21, protectorID: 11, lane: .edge, crossedLine: false,
                                             looseSpot: 59, recovererID: 22, recoveringClubID: 1, returnYards: 59)
        let row = ScoringPlay(play, club: 1, awayScore: 6, homeScore: 0)
        XCTAssertEqual(row.action, .blockedKick)
        XCTAssertEqual(row.scorer, 22)
        XCTAssertEqual(row.yards, 59)
        let film = play.film(name: { "Player \($0)" })
        XCTAssertTrue(film.result.hasPrefix("Blocked field goal · 49 yards"))
        XCTAssertEqual(film.credits.map(\.label), ["Kicker", "Blocked by", "Recovered by"])

        var box = GameRecord(homeID: 0, awayID: 1)
        box.append(play)
        XCTAssertEqual(box.awayPoints, 6)
        XCTAssertEqual(box.players[10]?.fieldGoalAttempts, 1)
        XCTAssertEqual(box.players[10]?.fieldGoals, 0)
        XCTAssertEqual(box.players[21]?.kickBlocks?.blocks, 1)
        XCTAssertEqual(box.players[22]?.kickBlocks, KickBlockLine(blocks: 0, recoveries: 1, returnYards: 59, touchdowns: 1))
    }
}
