import XCTest
@testable import PersonnelCore

final class PuntPursuitTests: XCTestCase {
    func testFieldSidePursuitCanFinishAPlayBeforeThePunterOrGoal() {
        func player(_ id: Int, _ position: Position, _ grade: Double) -> Athlete {
            let skills = Skills(power: grade, speed: grade, technique: grade, awareness: grade, hands: grade, stamina: grade)
            return Athlete(id: id, name: "Player \(id)", position: position, age: 25, skills: skills,
                           style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5))
        }
        let runner = player(1, .wr, 78), gunner = player(2, .cb, 65), blocker = player(3, .s, 72)
        let fast = player(4, .lb, 90), slow = player(4, .lb, 47), punter = player(5, .p, 62)
        func finish(_ cover: Athlete, _ goal: Int, _ seed: UInt64) -> (yards: Int, chart: PuntPursuit) {
            PuntPursuit.finish(runner: runner, gunner: gunner, cover: cover, blocker: blocker, punter: punter,
                              firstGain: 8, roomToSideline: 22, outwardSlope: 0.12,
                              goal: goal, space: 6, seed: seed)
        }
        var turnedUpfield = false, longSidelineExit = false
        for seed in UInt64(1)...512 {
            let boundary = PuntPursuit.finish(runner: runner, gunner: gunner, cover: slow, blocker: blocker, punter: punter,
                                              firstGain: 8, roomToSideline: 1, outwardSlope: 0.5,
                                              goal: 85, space: 6, seed: seed)
            XCTAssertEqual(boundary.yards, 10)
            XCTAssertNil(boundary.chart.tacklerID)
            let open = PuntPursuit.finish(runner: runner, gunner: gunner, cover: slow, blocker: blocker, punter: punter,
                                          firstGain: 8, roomToSideline: 16, outwardSlope: 0.4,
                                          goal: 85, space: 6, seed: seed)
            if open.yards > 48 { turnedUpfield = true }
            let tightrope = PuntPursuit.finish(runner: runner, gunner: gunner, cover: slow, blocker: blocker, punter: punter,
                                               firstGain: 10, roomToSideline: 1.3, outwardSlope: 0.02,
                                               goal: 85, space: 6, seed: seed)
            if tightrope.yards == 75 && tightrope.chart.tacklerID == nil { longSidelineExit = true }
        }
        XCTAssertTrue(turnedUpfield && longSidelineExit)
        var fastStops = 0, slowStops = 0, fastScores = 0, slowScores = 0, lastStops = 0
        for seed in UInt64(1)...512 {
            let a = finish(fast, 80, seed), b = finish(slow, 80, seed)
            if a.chart.tacklerID == fast.id { fastStops += 1 }
            if b.chart.tacklerID == slow.id { slowStops += 1 }
            if b.chart.tacklerID == punter.id { lastStops += 1 }
            if a.yards == 80 { fastScores += 1 }
            if b.yards == 80 { slowScores += 1 }
            XCTAssertEqual(a.chart.beatenGunnerID, gunner.id)
            let alreadyHome = finish(fast, 10, seed)
            XCTAssertEqual(alreadyHome.yards, 10)
            XCTAssertNil(alreadyHome.chart.tacklerID)
        }
        XCTAssertGreaterThan(fastStops, slowStops)
        XCTAssertGreaterThan(slowScores, fastScores)
        XCTAssertGreaterThan(slowStops, 0)
        XCTAssertGreaterThan(fastScores, 0)
        XCTAssertGreaterThan(lastStops, 0)
    }

    func testActualCoverPlayersEarnTheirOwnTacklesInReopenedGameFilm() throws {
        let clubs = Career(seed: 91_194).clubs
        var caught = false, escaped = false
        for seed in UInt64(1)...96 {
            var sim = try FootballGame(home: clubs[0], away: clubs[1], seed: seed)
            let actual = sim.finish()
            let book = try JSONDecoder().decode(GameRecord.self, from: JSONEncoder().encode(actual))
            var made: [Int: Int] = [:]
            for play in book.events {
                guard let chase = play.puntChart?.pursuit else { continue }
                XCTAssertEqual(play.kind, .punt)
                XCTAssertTrue(play.offensiveUnit.contains(chase.beatenGunnerID))
                XCTAssertTrue(play.defensiveUnit.contains(try XCTUnwrap(play.returnerID)))
                if let id = chase.tacklerID {
                    caught = true
                    XCTAssertTrue(play.offensiveUnit.contains(id))
                    XCTAssertNotEqual(id, chase.beatenGunnerID)
                    XCTAssertEqual(play.tackle?.playerID, id)
                    XCTAssertNil(play.ranOutOfBounds)
                    XCTAssertLessThan(play.points, 6)
                    if try XCTUnwrap(play.returnYards) >= 10 { made[id, default: 0] += 1 }
                    let film = play.film(name: { String($0) })
                    XCTAssertTrue(film.credits.contains { $0.value == String(id) })
                } else {
                    escaped = true
                    XCTAssertTrue(play.ranOutOfBounds == true || play.points >= 6)
                    XCTAssertNil(play.tackle)
                }
            }
            for (id, line) in book.players {
                XCTAssertEqual(line.recordedTackles?.puntTacklesAtTenOrMore ?? 0, made[id, default: 0])
            }
            if caught && escaped { break }
        }
        XCTAssertTrue(caught && escaped)
    }

    func testSidelineCanBeatTheGoalOnlyWhenTheRunnerActuallyReachesIt() {
        XCTAssertEqual(PuntPursuit.yardsToBoundary(room: 6, outwardSlope: 0.5, distanceToGoal: 85), 12)
        XCTAssertEqual(PuntPursuit.yardsToBoundary(room: 23, outwardSlope: 0.5, distanceToGoal: 85), 46)
        XCTAssertEqual(PuntPursuit.yardsToBoundary(room: 23, outwardSlope: 0.1, distanceToGoal: 85), 85)
        XCTAssertEqual(PuntPursuit.yardsToBoundary(room: 1, outwardSlope: 0, distanceToGoal: 85), 85)
    }

    func testRecoveryAngleIncludesTrailerAndOppositeGunnerButNeverTheFirstGunnerOrPunter() throws {
        let clubs = Career(seed: 91_194).clubs
        let kick = try AvailableRoster(clubs[0]), receiving = try AvailableRoster(clubs[1])
        var coverage = kick.specialTeams(.puntCoverage, specialist: kick.specialist(.p))
        var returning = receiving.specialTeams(.puntReturn, specialist: receiving.returner(for: .punt))
        let level = Skills(power: 66, speed: 66, technique: 66, awareness: 66, hands: 66, stamina: 66)
        for i in coverage.indices { coverage[i].skills = level }
        for i in returning.indices { returning[i].skills = level }
        var eligible = Set<Int>()
        for seed in UInt64(1)...1024 {
            let next = PuntPursuit.nextCover(runner: returning[0], beaten: coverage[2], coverage: coverage,
                                             returning: returning, space: 2, landingX: 0, firstGain: 7, outwardSlope: 0.3, seed: seed)
            eligible.insert(next.pursuer.id)
            XCTAssertTrue(returning.dropFirst().contains { $0.id == next.blocker?.id })
        }
        XCTAssertFalse(eligible.contains(coverage[0].id))
        XCTAssertFalse(eligible.contains(coverage[2].id))
        XCTAssertTrue(eligible.contains(coverage[3].id))
        XCTAssertTrue(eligible.contains(coverage[1].id))
        XCTAssertTrue(eligible.contains(coverage[7].id))
    }
    func testActualCatchPointGivesTheSameRunnerAnInsideOrSidelineLane() throws {
        let clubs = Career(seed: 91_194).clubs
        let kick = try AvailableRoster(clubs[0]), receiving = try AvailableRoster(clubs[1])
        let coverage = kick.specialTeams(.puntCoverage, specialist: kick.specialist(.p))
        let returning = receiving.specialTeams(.puntReturn, specialist: receiving.returner(for: .punt))
        var acrossField = false, outside = false
        for seed in UInt64(1)...128 {
            func lane(_ x: Double) -> Double {
                PuntPursuit.nextCover(runner: returning[0], beaten: coverage[2], coverage: coverage,
                                      returning: returning, space: 6, landingX: x, firstGain: 4,
                                      outwardSlope: 0.5, seed: seed).roomToSideline
            }
            let fromNearHash = lane(-18), fromFarSideline = lane(24)
            // With four upfield yards the runner can have crossed at most two yards toward the other boundary.
            XCTAssertGreaterThanOrEqual(fromFarSideline, 48.6)
            XCTAssertLessThanOrEqual(fromFarSideline, 50.7)
            if fromNearHash < 9 { outside = true }
            if fromNearHash > 42 { acrossField = true }
        }
        XCTAssertTrue(acrossField && outside)
    }

    func testHistoricShortStopKeepsItsMeaningWhenNewTackleTapeAccumulates() throws {
        let old = Data(#"{"solo":0,"withAssist":0,"assists":0,"puntReturnStops":2}"#.utf8)
        var line = try JSONDecoder().decode(TackleLine.self, from: old)
        XCTAssertNil(line.puntTacklesAtTenOrMore)
        XCTAssertEqual(line.statFacts.map(\.value), ["2 · punt returns under 10 yd"])
        line.add(TackleLine(puntTacklesAtTenOrMore: 1))
        XCTAssertEqual(line.puntReturnStops, 2)
        XCTAssertEqual(line.statFacts.map(\.value), ["3 · 2 under 10 yd"])
        let reopened = try JSONDecoder().decode(TackleLine.self, from: JSONEncoder().encode(line))
        XCTAssertEqual(reopened, line)
    }
}
