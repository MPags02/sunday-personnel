import XCTest
@testable import PersonnelCore

final class SidelineClockTests: XCTestCase {
    func testOnlyAnOffenseChasingTheClockNeedsTheSideline() {
        XCTAssertTrue(FootballGame.needsSideline(quarter: 2, seconds: 120, margin: 7))
        XCTAssertTrue(FootballGame.needsSideline(quarter: 4, seconds: 95, margin: -3))
        XCTAssertTrue(FootballGame.needsSideline(quarter: 5, seconds: 40, margin: -3))
        XCTAssertFalse(FootballGame.needsSideline(quarter: 2, seconds: 121, margin: 0))
        XCTAssertFalse(FootballGame.needsSideline(quarter: 4, seconds: 95, margin: 0))
        XCTAssertFalse(FootballGame.needsSideline(quarter: 4, seconds: 95, margin: 4))
        XCTAssertFalse(FootballGame.needsSideline(quarter: 3, seconds: 60, margin: -10))
        // A tied regular-season overtime ends in a tie when the period runs out, so the offense races the clock (#375).
        XCTAssertTrue(FootballGame.needsSideline(quarter: 5, seconds: 90, margin: 0))
        XCTAssertFalse(FootballGame.needsSideline(quarter: 5, seconds: 90, margin: 0, playoff: true))
        XCTAssertFalse(FootballGame.needsSideline(quarter: 5, seconds: 121, margin: 0))
        XCTAssertFalse(FootballGame.needsSideline(quarter: 5, seconds: 90, margin: 3))
    }

    /// Late in a tied regular-season overtime the offense hurries to the line and stops the clock as a trailing
    /// offense does late in the fourth quarter, instead of letting the period run out between snaps (#375).
    func testATiedOvertimeOffenseRacesTheClock() throws {
        let clubs = Career(seed: 64511).clubs
        func series(quarter: Int, seconds: Int, deficit: Int) throws -> (gaps: [Int], timeouts: Int) {
            var gaps: [Int] = [], timeoutsUsed = 0
            for offset in 0..<120 {
                let home = (3 + offset * 7) % 32, away = (home + 1 + offset % 29) % 32
                var game = try FootballGame(home: clubs[home], away: clubs[away], seed: UInt64(37_500 + offset),
                                            regulationQuarter: quarter, seconds: seconds, homeDriveAt: 30,
                                            homeTimeouts: 2, homeDeficit: deficit, awayTimeouts: 2)
                let record = game.finish()
                // The home club's opening series, while the score is unchanged.
                let opening = record.events.prefix { $0.points == 0 }
                let snaps = opening.filter { $0.quarter == quarter && [.run, .completion, .scramble, .sack].contains($0.kind) }
                for (play, next) in zip(snaps, snaps.dropFirst()) where play.offenseID == record.homeID && next.offenseID == record.homeID
                    && play.ranOutOfBounds != true && play.timeoutTeam == nil && play.twoMinuteWarningClock == nil && play.injuredID == nil {
                    gaps.append(play.seconds - next.seconds)
                }
                timeoutsUsed += opening.filter { $0.quarter == quarter && $0.timeoutTeam == record.homeID }.count
            }
            return (gaps, timeoutsUsed)
        }
        func mean(_ gaps: [Int]) -> Double { Double(gaps.reduce(0, +)) / Double(max(1, gaps.count)) }
        let tied = try series(quarter: 5, seconds: 110, deficit: 0)
        let trailing = try series(quarter: 4, seconds: 110, deficit: 3)
        let ordinary = try series(quarter: 3, seconds: 600, deficit: 0)
        XCTAssertGreaterThan(tied.gaps.count, 40)
        XCTAssertGreaterThan(ordinary.gaps.count, 40)
        XCTAssertLessThan(mean(tied.gaps), mean(ordinary.gaps) - 8, "An ordinary series lets the clock run between snaps.")
        XCTAssertLessThan(mean(tied.gaps), mean(trailing.gaps) + 2, "A tied overtime offense hurries like a trailing one.")
        XCTAssertGreaterThan(tied.timeouts, 0)
    }

    func testSidelineClockUsesTheWhistleWhenTheDownCrossesFiveMinutes() throws {
        let career = Career(seed: 64511)
        let home = career.clubs[0], away = career.clubs[1]
        var witnessed = 0
        for seed in 0..<240 {
            var game = try FootballGame(home: home, away: away, seed: UInt64(seed),
                                        fourthQuarterSeconds: 302, homeDriveAt: 30, homeTimeouts: 0)
            let play = try XCTUnwrap(game.advance())
            guard play.ranOutOfBounds == true, play.points == 0, play.contactFumble == nil,
                  play.offenseID == home.id else { continue }
            let next = try XCTUnwrap(game.advance())
            guard next.offenseID == home.id else { continue }
            witnessed += 1
            let possibleLive = (0...5).map { GameClockTiming.liveSeconds(on: play, draw: $0) }
            XCTAssertTrue(possibleLive.contains(play.seconds - next.seconds))
        }
        XCTAssertGreaterThan(witnessed, 0)
    }

    /// A carrier on the perimeter heads out of bounds far more often when his offense has to stop the clock.
    /// Inside the field he still stays in play, and the clock stops when he gets out.
    func testPerimeterCarriersHeadOutWhenTheirOffenseNeedsTheClock() throws {
        let career = Career(seed: 64511)
        var draw = RandomSource(seed: 0x227)
        var hurried = (plays: 0, out: 0), ordinary = (plays: 0, out: 0)
        var hurriedCatches = (plays: 0, out: 0), ordinaryCatches = (plays: 0, out: 0)
        for fixture in career.schedule.filter({ $0.week <= 18 }) {
            let home = career.weeklyPlan(for: fixture.home, against: fixture.away)
            let away = career.weeklyPlan(for: fixture.away, against: fixture.home)
            var match = try FootballGame(home: home.team, away: away.team, seed: draw.next())
            let game = match.finish()
            var score = [game.homeID: 0, game.awayID: 0]
            for (index, play) in game.events.enumerated() {
                defer { if let team = play.scoringTeam { score[team, default: 0] += play.points } }
                guard [.run, .scramble, .completion].contains(play.kind), play.points == 0 else { continue }
                if play.ranOutOfBounds == true && play.runRead?.openStop == nil && play.receiverMotion == nil && play.contactFumble == nil {
                    XCTAssertTrue(play.recordedOnPerimeter)
                }
                guard play.kind == .completion || play.recordedOnPerimeter, play.sneak == nil, play.receiverMotion == nil,
                      play.runRead?.openStop == nil, play.contactFumble == nil else { continue }
                let rival = play.offenseID == game.homeID ? game.awayID : game.homeID
                let margin = score[play.offenseID, default: 0] - score[rival, default: 0]
                let out = play.ranOutOfBounds == true ? 1 : 0
                if FootballGame.needsSideline(quarter: play.quarter, seconds: play.seconds, margin: margin) {
                    if play.kind == .completion {
                        hurriedCatches.plays += 1
                        hurriedCatches.out += out
                    } else {
                        hurried.plays += 1
                        hurried.out += out
                    }
                    let next = game.events[(index + 1)...].first { $0.kind != .kickoff }
                    // The sideline stops the clock: the next snap is no more than a few seconds later.
                    if out == 1, let next, next.quarter == play.quarter, play.timeoutTeam == nil, play.twoMinuteWarningClock == nil {
                        let possibleLive = (0...5).map { GameClockTiming.liveSeconds(on: play, draw: $0) }
                        XCTAssertTrue(possibleLive.contains(play.seconds - next.seconds))
                    }
                } else if play.kind == .completion {
                    ordinaryCatches.plays += 1
                    ordinaryCatches.out += out
                } else {
                    ordinary.plays += 1
                    ordinary.out += out
                }
            }
        }
        XCTAssertGreaterThan(hurried.plays, 60)
        let hurriedRate = Double(hurried.out) / Double(hurried.plays)
        let ordinaryRate = Double(ordinary.out) / Double(ordinary.plays)
        XCTAssertGreaterThan(hurriedRate, 2.5 * ordinaryRate, "hurried \(hurried) ordinary \(ordinary)")
        XCTAssertLessThan(hurriedRate, 0.75, "A defense keeping leverage outside holds some carriers in bounds.")
        XCTAssertGreaterThan(hurriedCatches.plays, 60)
        let hurriedCatchRate = Double(hurriedCatches.out) / Double(hurriedCatches.plays)
        let ordinaryCatchRate = Double(ordinaryCatches.out) / Double(ordinaryCatches.plays)
        XCTAssertGreaterThan(hurriedCatchRate, ordinaryCatchRate, "hurried \(hurriedCatches) ordinary \(ordinaryCatches)")
        XCTAssertLessThan(hurriedCatchRate, 0.75)
    }
}
