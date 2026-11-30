import XCTest
@testable import PersonnelCore

final class PuntMuffTests: XCTestCase {
    private func kick(_ finish: PuntMuff.Finish, at spot: Int, advance: Int = 0, scored: Bool = false) -> PlayEvent {
        let recovery = finish == .coverage ? 83 : finish == .teammate ? 34 : finish == .returner ? 32 : nil
        var play = PlayEvent(id: 0, quarter: 4, seconds: 41, offenseID: 8, down: 4, toGo: 8, spot: 50, kind: .punt, yards: 50 - spot)
        play.puntChart = PuntChart(receivingClub: 3, kickingScore: 10, receivingScore: 10)
        play.puntChart?.muff = PuntMuff(firstTouch: 20, looseSpot: spot, fairSignal: advance == 0, finish: finish,
                                       recovererID: recovery, advance: advance)
        play.carrierID = 80
        play.returnerID = 32
        play.returnYards = advance
        play.offensiveUnit = [80, 83]
        play.defensiveUnit = [32, 34]
        if scored {play.scoringTeam = finish == .coverage ? 8 : 3; play.points = 6}
        return play
    }

    func testScorersGuideOwnAndOpponentRecoveriesUseWhereTheKickEnded() throws {
        let own = kick(.teammate, at: 12), lost = kick(.coverage, at: 15)
        for (play, gross, who) in [(own, 38, 34), (lost, 35, 83)] {
            var book = GameRecord(homeID: 8, awayID: 3)
            book.append(play)
            let copy = try JSONDecoder().decode(GameRecord.self, from: JSONEncoder().encode(book))
            let runner = try XCTUnwrap(copy.players[32])
            XCTAssertEqual(runner.returnBreakdown?.punts.attempts, 1)
            XCTAssertEqual(runner.returnBreakdown?.punts.yards, 0)
            XCTAssertEqual(runner.puntMuffs?.fumbles, 1)
            XCTAssertEqual(runner.puntMuffs?.lost, who == 83 ? 1 : 0)
            let player = try XCTUnwrap(copy.players[who]?.puntMuffs)
            XCTAssertEqual(player.ownRecoveries, who == 34 ? 1 : 0)
            XCTAssertEqual(player.opponentRecoveries, who == 83 ? 1 : 0)
            XCTAssertEqual(copy.players[80]?.punting?.yards, gross)
            XCTAssertEqual(copy.players[80]?.punting?.net, gross)
            XCTAssertEqual(copy.players[80]?.punting?.insideTwenty, 1)
            XCTAssertNil(BoxStat.turnovers.contribution(play, for: 8))
            XCTAssertEqual(BoxStat.turnovers.contribution(play, for: 3), who == 83 ? 1 : nil)
            XCTAssertNil(play.puntFairCatch)
            let film = play.film(name: String.init, clubName: { "Club \($0)" })
            XCTAssertTrue(film.credits.contains { $0.line == "Recovered by: \(who)" })
            XCTAssertTrue(film.credits.contains { $0.line == (who == 83 ? "Kicking team's ball: Club 8 · Opponent 15 · 35 yd net" : "Receiving start: Club 3 · Own 12 · 38 yd net") })
        }
    }

    func testSelfRecoverySidelineTouchbackAndKickingTeamScoreStayDistinct() throws {
        let selfRecovery = kick(.returner, at: 18, advance: 3)
        var own = GameRecord(homeID: 8, awayID: 3)
        own.append(selfRecovery)
        XCTAssertEqual(own.players[32]?.puntMuffs?.ownRecoveries, 1)
        XCTAssertEqual(own.players[32]?.puntMuffs?.fumbles, 1)
        XCTAssertEqual(own.players[32]?.returnBreakdown?.punts.yards, 3)
        XCTAssertEqual(selfRecovery.puntFieldPosition?.receivingSpot, 21)
        let out = kick(.sideline, at: 0)
        var touchback = GameRecord(homeID: 8, awayID: 3)
        touchback.append(out)
        XCTAssertEqual(out.puntFieldPosition?.receivingSpot, 20)
        XCTAssertEqual(touchback.players[80]?.punting?.insideTwenty, 0)
        XCTAssertEqual(touchback.players[32]?.puntMuffs?.fumbles, 1)
        XCTAssertEqual(touchback.players[32]?.puntMuffs?.ownRecoveries, 0)
        let score = kick(.coverage, at: 0, scored: true)
        var book = GameRecord(homeID: 8, awayID: 3)
        book.append(score)
        XCTAssertEqual(book.players[80]?.punting?.insideTwenty, 1)
        XCTAssertEqual(book.players[32]?.returnBreakdown?.punts.touchdowns, 0)
        XCTAssertNil(book.players[32]?.returnTD)
        XCTAssertEqual(book.players[83]?.puntMuffs?.recoveryTD, 1)
        let row = ScoringPlay(score, club: 8, awayScore: 0, homeScore: 6)
        XCTAssertEqual(row.scorer, 83)
        XCTAssertEqual(row.action, .recovery)
        XCTAssertEqual(row.muffedPuntRecovery, true)
        XCTAssertEqual(row.description(name: String.init), "83 · Muffed punt recovery TD")
        XCTAssertNil(row.yards)
        XCTAssertEqual(score.filmYards, "50 punt")
    }

    func testRealMuffsSetTheNextClubSpotClockAndIndividualOwnership() throws {
        let clubs = Career(seed: 74012).clubs
        var lost = false, kept = false, signaled = false
        for seed in UInt64(1)...256 {
            var sim = try FootballGame(home: clubs[0], away: clubs[1], seed: seed)
            let game = sim.finish()
            for (index, play) in game.events.enumerated() {
                guard let chart = play.puntChart, let muff = chart.muff else {continue}
                XCTAssertTrue(play.defensiveUnit.contains(try XCTUnwrap(play.returnerID)))
                if let id = muff.recovererID { XCTAssertTrue((muff.lost ? play.offensiveUnit : play.defensiveUnit).contains(id)) }
                if muff.fairSignal {signaled = true; XCTAssertEqual(muff.advance, 0); XCTAssertNil(play.puntFairCatch)}
                guard index + 1 < game.events.count, play.points == 0 else {continue}
                let next = game.events[index + 1]
                guard next.quarter == play.quarter else {continue}
                XCTAssertEqual(next.offenseID, muff.lost ? play.offenseID : chart.receivingClub)
                let field = try XCTUnwrap(play.puntFieldPosition)
                XCTAssertEqual(next.spot, muff.lost ? 100 - field.receivingSpot : field.receivingSpot)
                XCTAssertEqual(next.down, 1)
                XCTAssertLessThanOrEqual(play.seconds - next.seconds, 9)
                if muff.lost { lost = true } else { kept = true }
            }
            if lost && kept && signaled {break}
        }
        XCTAssertTrue(lost && kept && signaled)
    }

    func testFieldingHandsAndAwarenessMatterEvenAtEqualReturnSpeed() {
        let roster = Career(seed: 78881).clubs[0]
        var reliable = roster.depth(at: .wr)[0]
        var risky = reliable
        reliable.skills.hands = 92; reliable.skills.awareness = 87
        risky.skills.hands = 47; risky.skills.awareness = 55
        let help = roster.depth(at: .cb)[0], gunner = roster.depth(at: .lb)[0]
        var reliableMuffs = 0, riskyMuffs = 0
        for seed in UInt64(1)...4096 {
            for (isReliable, player) in [(true, reliable), (false, risky)] {
                if PuntMuff.field(at: 15, receiver: player, teammate: help, gunner: gunner, space: 2,
                                  fairSignal: true, seed: seed) != nil {
                    if isReliable {reliableMuffs += 1} else {riskyMuffs += 1}
                }
            }
        }
        XCTAssertGreaterThan(reliableMuffs, 0)
        XCTAssertGreaterThan(riskyMuffs, reliableMuffs * 2)
    }

    func testLostMuffCanBeFiledAsATurnoverAlongsideTheBoxScore() throws {
        var career = Career(seed: 64831)
        try career.acceptJob(career.openings[0])
        let club = try XCTUnwrap(career.userClub)
        let fixture = try XCTUnwrap(career.schedule.first { $0.includes(club) })
        let kickers = career.clubs[fixture.home], receivers = career.clubs[fixture.away]
        let punter = try XCTUnwrap(kickers.depth(at: .p).first), gunner = try XCTUnwrap(kickers.depth(at: .cb).first)
        let player = try XCTUnwrap(receivers.depth(at: .wr).first)
        var snap = PlayEvent(id: 0, quarter: 4, seconds: 38, offenseID: kickers.id, down: 4, toGo: 10, spot: 50, kind: .punt, yards: 35)
        snap.puntChart = PuntChart(receivingClub: receivers.id, kickingScore: 0, receivingScore: 0)
        snap.puntChart?.muff = PuntMuff(firstTouch: 20, looseSpot: 15, fairSignal: false, finish: .coverage,
                                       recovererID: gunner.id, advance: 0)
        snap.returnerID = player.id; snap.returnYards = 0; snap.carrierID = punter.id
        snap.offensiveUnit = [punter.id, gunner.id]; snap.defensiveUnit = [player.id]
        var game = GameRecord(homeID: kickers.id, awayID: receivers.id)
        game.append(snap)
        career.fileGame(game, fixture: fixture)
        let archive = try XCTUnwrap(career.archivedGame(for: fixture))
        XCTAssertEqual(archive.plays.first?.turnoverLostBy, receivers.id)
        XCTAssertEqual(archive.plays.first?.puntChart?.muff?.recovererID, gunner.id)
    }
}
