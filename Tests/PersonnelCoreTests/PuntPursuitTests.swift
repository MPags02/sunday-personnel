import XCTest
@testable import PersonnelCore

final class PuntPursuitTests: XCTestCase {
    private func player(_ id: Int, _ position: Position, _ grade: Double) -> Athlete {
        let skills = Skills(power: grade, speed: grade, technique: grade, awareness: grade, hands: grade, stamina: grade)
        return Athlete(id: id, name: "Player \(id)", position: position, age: 25, skills: skills,
                       style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5))
    }

    func testNextCoverPlayerOrPunterCanFinishTheReturnBeforeTheSidelineOrGoal() {
        let runner = player(1, .wr, 78), gunner = player(2, .cb, 65), blocker = player(3, .s, 72)
        let fast = player(4, .lb, 90), slow = player(4, .lb, 47), punter = player(5, .p, 62)
        func finish(_ cover: Athlete, _ goal: Int, _ seed: UInt64) -> (yards: Int, chart: PuntPursuit, coverContact: Int, slope: Double) {
            PuntPursuit.finish(runner: runner, gunner: gunner, cover: cover, blocker: blocker, punter: punter,
                               firstGain: 8, roomToSideline: 22, outwardSlope: 0.12, goal: goal, space: 6, seed: seed)
        }
        var turnedUpfield = false
        for seed in UInt64(1)...512 {
            // Drifting toward a boundary one yard away ends the run there, untackled.
            let boundary = PuntPursuit.finish(runner: runner, gunner: gunner, cover: slow, blocker: blocker, punter: punter,
                                              firstGain: 8, roomToSideline: 1, outwardSlope: 0.5, goal: 85, space: 6, seed: seed)
            XCTAssertEqual(boundary.yards, 10)
            XCTAssertNil(boundary.chart.tacklerID)
            let open = PuntPursuit.finish(runner: runner, gunner: gunner, cover: slow, blocker: blocker, punter: punter,
                                          firstGain: 8, roomToSideline: 16, outwardSlope: 0.4, goal: 85, space: 6, seed: seed)
            if open.yards > 48 { turnedUpfield = true }
        }
        XCTAssertTrue(turnedUpfield)
        var fastStops = 0, slowStops = 0, fastScores = 0, slowScores = 0, punterStops = 0
        for seed in UInt64(1)...512 {
            let a = finish(fast, 80, seed), b = finish(slow, 80, seed)
            if a.chart.tacklerID == fast.id { fastStops += 1 }
            if b.chart.tacklerID == slow.id { slowStops += 1 }
            if b.chart.tacklerID == punter.id { punterStops += 1 }
            if a.yards == 80 { fastScores += 1 }
            if b.yards == 80 { slowScores += 1 }
            XCTAssertEqual(a.chart.beatenGunnerID, gunner.id)
            XCTAssertLessThanOrEqual(a.yards, 80)
            let alreadyHome = finish(fast, 10, seed)
            XCTAssertEqual(alreadyHome.yards, 10)
            XCTAssertNil(alreadyHome.chart.tacklerID)
        }
        XCTAssertGreaterThan(fastStops, slowStops)
        XCTAssertGreaterThan(slowScores, fastScores)
        XCTAssertGreaterThan(slowStops, 0)
        XCTAssertGreaterThan(fastScores, 0)
        XCTAssertGreaterThan(punterStops, 0)
    }

    func testAQuickGunnerCanRecoverAndCatchTheRunnerBeforeTheNextStop() {
        let gunner = player(2, .cb, 98), blocker = player(3, .s, 85)
        let cover = player(4, .lb, 55), punter = player(5, .p, 52)
        func outcome(_ speed: Double, room: Double, seed: UInt64) -> (yards: Int, chart: PuntPursuit) {
            let runner = player(1, .wr, speed)
            let finish = PuntPursuit.finish(runner: runner, gunner: gunner, cover: cover, blocker: blocker, punter: punter,
                                            firstGain: 8, roomToSideline: room, outwardSlope: 0.1, goal: 99, space: 6, seed: seed)
            return (finish.yards, finish.chart)
        }
        let secondStops = (UInt64(1)...384).filter {
            outcome(42, room: 20, seed: $0).chart.tacklerID == gunner.id
        }
        XCTAssertFalse(secondStops.isEmpty)
        for seed in secondStops {
            let stop = outcome(42, room: 20, seed: seed)
            XCTAssertEqual(stop.chart.recoveredToTackle, true)
            XCTAssertGreaterThan(stop.yards, 8)
            XCTAssertNotEqual(outcome(98, room: 20, seed: seed).chart.tacklerID, gunner.id)
            XCTAssertNil(outcome(42, room: 0.2, seed: seed).chart.tacklerID)
        }
    }

    func testSidelineEndsTheRunOnlyWhenTheRunnerActuallyReachesIt() {
        XCTAssertEqual(PuntPursuit.yardsToBoundary(room: 6, outwardSlope: 0.5, distanceToGoal: 85), 12)
        XCTAssertEqual(PuntPursuit.yardsToBoundary(room: 23, outwardSlope: 0.5, distanceToGoal: 85), 46)
        XCTAssertEqual(PuntPursuit.yardsToBoundary(room: 23, outwardSlope: 0.1, distanceToGoal: 85), 85)
        XCTAssertEqual(PuntPursuit.yardsToBoundary(room: 1, outwardSlope: 0, distanceToGoal: 85), 85)
    }

    func testPursuersIncludeTheOtherGunnerAndTrailersButNeverTheBeatenGunnerOrPunter() throws {
        let clubs = Career(seed: 91_194).clubs
        let kick = try AvailableRoster(clubs[0]), receiving = try AvailableRoster(clubs[1])
        var coverage = kick.specialTeams(.puntCoverage, specialist: kick.specialist(.p))
        var returning = receiving.specialTeams(.puntReturn, specialist: receiving.returner(for: .punt))
        let level = Skills(power: 66, speed: 66, technique: 66, awareness: 66, hands: 66, stamina: 66)
        for i in coverage.indices { coverage[i].skills = level }
        for i in returning.indices { returning[i].skills = level }
        var eligible = Set<Int>()
        for seed in UInt64(1)...1024 {
            let next = PuntPursuit.nextCover(runner: returning[0], beaten: coverage[2], coverage: coverage, returning: returning,
                                             space: 2, landingX: 0, firstGain: 7, outwardSlope: 0.3, seed: seed)
            eligible.insert(next.pursuer.id)
            XCTAssertTrue(returning.dropFirst().contains { $0.id == next.blocker?.id })
        }
        XCTAssertFalse(eligible.contains(coverage[0].id))
        XCTAssertFalse(eligible.contains(coverage[2].id))
        XCTAssertTrue(eligible.contains(coverage[3].id))
        XCTAssertTrue(eligible.contains(coverage[1].id))
    }

    func testTheCatchPointDecidesHowMuchFieldTheRunnerHasToTheSideline() throws {
        let clubs = Career(seed: 91_194).clubs
        let kick = try AvailableRoster(clubs[0]), receiving = try AvailableRoster(clubs[1])
        let coverage = kick.specialTeams(.puntCoverage, specialist: kick.specialist(.p))
        let returning = receiving.specialTeams(.puntReturn, specialist: receiving.returner(for: .punt))
        var acrossField = false, outside = false
        for seed in UInt64(1)...128 {
            func room(_ x: Double) -> Double {
                PuntPursuit.nextCover(runner: returning[0], beaten: coverage[2], coverage: coverage, returning: returning,
                                      space: 6, landingX: x, firstGain: 4, outwardSlope: 0.5, seed: seed).roomToSideline
            }
            // With four upfield yards the runner can have crossed at most two yards toward the other boundary.
            let fromFarSideline = room(24)
            XCTAssertGreaterThanOrEqual(fromFarSideline, 48.6)
            XCTAssertLessThanOrEqual(fromFarSideline, 50.7)
            let fromNearHash = room(-18)
            if fromNearHash < 9 { outside = true }
            if fromNearHash > 42 { acrossField = true }
        }
        XCTAssertTrue(acrossField && outside)
    }

    func testEveryReturnEndsWithACoverageTacklerTheSidelineOrATouchdown() throws {
        let clubs = Career(seed: 91_194).clubs
        var pursuitStop = false, sideline = false, longGunnerStop = false, shortStop = false
        // A return that ends out of bounds comes about once in 80 games, so search well past that. The loop stops as
        // soon as all four finishes have appeared.
        for seed in UInt64(1)...1_000 {
            var sim = try FootballGame(home: clubs[seed % 2 == 0 ? 0 : 2], away: clubs[seed % 2 == 0 ? 1 : 3], seed: seed)
            let actual = sim.finish()
            let book = try JSONDecoder().decode(GameRecord.self, from: JSONEncoder().encode(actual))
            var short: [Int: Int] = [:], long: [Int: Int] = [:]
            for play in book.events where play.kind == .punt {
                guard let runner = play.returnerID, play.puntChart?.muff == nil, let yards = play.returnYards else { continue }
                XCTAssertTrue(play.defensiveUnit.contains(runner))
                let chart = try XCTUnwrap(play.puntChart)
                if let flag = play.kickReturnFoul, flag.kind.receivingTeamFouled {
                    XCTAssertTrue(play.defensiveUnit.contains(flag.offenderID))
                    XCTAssertNil(play.tackle)
                    XCTAssertNil(play.puntStopID)
                    XCTAssertEqual(play.puntFieldPosition?.receivingSpot, flag.enforcedSpot)
                    continue
                }
                // A touchdown on the loose ball still credits the tackle that forced the fumble.
                if play.points > 0, play.contactFumble == nil {
                    XCTAssertNil(play.tackle)
                    continue
                }
                if play.ranOutOfBounds == true {
                    sideline = true
                    XCTAssertNotNil(chart.pursuit)
                    XCTAssertNil(chart.pursuit?.tacklerID)
                    XCTAssertNil(play.tackle)
                    XCTAssertNil(play.puntStopID)
                    continue
                }
                let credit = try XCTUnwrap(play.tackle, "An in-bounds return needs a tackler")
                XCTAssertTrue(play.offensiveUnit.contains(credit.playerID))
                XCTAssertNil(credit.assistID)
                if let chase = chart.pursuit {
                    pursuitStop = true
                    XCTAssertEqual(credit.playerID, chase.tacklerID)
                    if chase.recoveredToTackle == true {
                        XCTAssertTrue(play.film(name: String.init).chart.contains(
                            FilmFact(label: "Recovered to tackle", value: String(credit.playerID))))
                    } else {
                        XCTAssertNotEqual(credit.playerID, chase.beatenGunnerID)
                    }
                    XCTAssertEqual(chase.beatenGunnerID, chart.release?.first.gunnerID)
                } else {
                    // The first gunner was not beaten, so he made the stop.
                    XCTAssertEqual(credit.playerID, chart.release?.first.gunnerID)
                    if yards >= 10 { longGunnerStop = true }
                }
                if yards < 10 {
                    shortStop = true
                    XCTAssertEqual(play.puntStopID, credit.playerID)
                    XCTAssertNil(chart.returnTacklerID)
                    short[credit.playerID, default: 0] += 1
                } else {
                    XCTAssertNil(play.puntStopID)
                    XCTAssertEqual(chart.returnTacklerID, credit.playerID)
                    long[credit.playerID, default: 0] += 1
                }
                XCTAssertTrue(play.film(name: { String($0) }).credits.contains { $0.value == String(credit.playerID) })
            }
            for (id, line) in book.players {
                XCTAssertEqual(line.recordedTackles?.puntReturnStops ?? 0, short[id, default: 0])
                XCTAssertEqual(line.recordedTackles?.puntTacklesAtTenOrMore ?? 0, long[id, default: 0])
                XCTAssertEqual(line.puntStops ?? 0, short[id, default: 0])
            }
            if pursuitStop && sideline && longGunnerStop && shortStop { break }
        }
        XCTAssertTrue(pursuitStop && sideline && longGunnerStop && shortStop)
    }

    func testOlderTackleLinesKeepTheirShortStopsAndLeaveLongerTacklesUnknown() throws {
        let old = Data(#"{"solo":0,"withAssist":0,"assists":0,"puntReturnStops":2}"#.utf8)
        var line = try JSONDecoder().decode(TackleLine.self, from: old)
        XCTAssertNil(line.puntTacklesAtTenOrMore)
        XCTAssertEqual(line.statFacts.map(\.value), ["2 · punt returns under 10 yd"])
        line.add(TackleLine(puntTacklesAtTenOrMore: 1))
        XCTAssertEqual(line.puntReturnStops, 2)
        XCTAssertEqual(line.statFacts.map(\.value), ["3 · 2 under 10 yd"])
        XCTAssertEqual(try JSONDecoder().decode(TackleLine.self, from: JSONEncoder().encode(line)), line)
        let chart = try JSONDecoder().decode(PuntChart.self, from: Data(#"{"receivingClub":2,"kickingScore":7,"receivingScore":3}"#.utf8))
        XCTAssertNil(chart.pursuit)
        XCTAssertNil(chart.returnTacklerID)
    }
}
