import Foundation
import XCTest
@testable import PersonnelCore

final class PuntReturnFumbleTests: XCTestCase {
    func testTheReturnPlacesOnlyThePlayersItChartsNearTheTackle() throws {
        let clubs = Career(seed: 64513).clubs
        let kicking = clubs[0].players, receiving = clubs[1].players
        let runner = receiving[0], blocker = receiving[1], tackler = kicking[0], trailing = kicking[1], missed = kicking[2]
        var fixed = LooseBall.Assumptions()
        fixed.getUp = 0.4...0.4
        fixed.turn = 0.3...0.3
        let nearby = PuntReturnStrip.Nearby(trailingGunner: (trailing, 6), missed: [(missed, 4)], shed: blocker)
        let pool = PuntReturnStrip.contenders(runner: runner, tackler: tackler, width: 5, nearby: nearby, draws: .init(key: 3), assuming: fixed)
        let placed = Dictionary(uniqueKeysWithValues: pool.map { ($0.player.id, $0) })
        XCTAssertEqual(Set(placed.keys), Set([runner, blocker, tackler, trailing, missed].map(\.id)))
        let contact = FieldPoint(depth: 0, width: 5)
        func time(_ player: Athlete) throws -> Double { try XCTUnwrap(placed[player.id]).arrival(at: contact) }
        XCTAssertEqual(try time(runner), 0)
        XCTAssertEqual(try time(tackler), 0)
        // The other gunner closes the gap he trailed by at a gunner's speed.
        let speed = max(5, 8.40 + (trailing.skills.speed - 65) * 0.048)
        XCTAssertEqual(try time(trailing), 5 / speed, accuracy: 1e-6)
        // A player who missed is that far behind and gets up first; the shed blocker turns at the tackle.
        XCTAssertEqual(try time(missed), 0.4 + RushApproach.runTime(4, missed), accuracy: 1e-9)
        XCTAssertEqual(try time(blocker), 0.3, accuracy: 1e-9)
        XCTAssertEqual(placed.values.filter(\.defense).map(\.player.id).sorted(), [tackler, trailing, missed].map(\.id).sorted())
        // A ball that moves upfield toward the gunner coming the other way reaches him sooner.
        XCTAssertLessThan(try XCTUnwrap(placed[trailing.id]).arrival(at: FieldPoint(depth: 0.5, width: 5)), try time(trailing))
    }

    func testTheTackleStripsAtTheCatchRiskAndOnlyPlacedPlayersRecover() throws {
        let clubs = Career(seed: 64513).clubs
        let kicking = clubs[0].players, receiving = clubs[1].players
        var runner = receiving[0]
        let tackler = kicking[0], trailing = kicking[1]
        let nearby = PuntReturnStrip.Nearby(trailingGunner: (trailing, 3))
        let allowed = Set([runner.id, tackler.id, trailing.id])
        func strips(hands: Double) -> (count: Int, lost: Int) {
            runner.skills.hands = hands
            var count = 0, lost = 0
            for seed in UInt64(1)...20_000 {
                guard let loose = PuntReturnStrip.resolve(runner: runner, tackler: tackler, spot: 30, width: -10, slope: 0,
                                                          nearby: nearby, seed: seed &* 0x9e3779b97f4a7c15) else { continue }
                count += 1
                XCTAssertEqual(loose.carrierID, runner.id)
                XCTAssertEqual(loose.forcedBy, tackler.id)
                XCTAssertNotNil(loose.travel)
                if let recoverer = loose.recoveredBy {
                    XCTAssertTrue(allowed.contains(recoverer))
                    XCTAssertEqual(loose.lost, recoverer != runner.id)
                }
                if loose.lost { lost += 1 }
            }
            return (count, lost)
        }
        let secure = strips(hands: 92), careless = strips(hands: 40)
        // The same 1.1% contact risk as a catch, scaled by the tackler's technique against the returner's hands.
        XCTAssertTrue((20_000 * 0.0055 * 0.6...20_000 * 0.011 * 1.65 * 1.3).contains(Double(secure.count)))
        XCTAssertGreaterThan(careless.count, secure.count)
        XCTAssertGreaterThan(careless.lost, 0)
        XCTAssertLessThan(careless.lost, careless.count)
    }

    /// Checks a punt return that ended in a fumble at the tackle and says which club had the ball next.
    private func reconcile(_ game: GameRecord, at index: Int) throws -> String {
        let play = game.events[index]
        let loose = try XCTUnwrap(play.contactFumble)
        let chart = try XCTUnwrap(play.puntChart)
        let runner = try XCTUnwrap(play.returnerID)
        let receiving = chart.receivingClub
        XCTAssertNil(chart.muff)
        XCTAssertNil(play.puntFairCatch)
        XCTAssertEqual(loose.carrierID, runner)
        XCTAssertTrue(play.defensiveUnit.contains(runner))
        XCTAssertEqual(loose.forcedBy, play.puntStopID ?? chart.returnTacklerID)
        XCTAssertEqual(play.tackle?.playerID, loose.forcedBy)
        XCTAssertTrue(play.offensiveUnit.contains(try XCTUnwrap(loose.forcedBy)))
        if let recoverer = loose.recoveredBy {
            XCTAssertTrue((loose.lost ? play.offensiveUnit : play.defensiveUnit).contains(recoverer))
        } else { XCTAssertEqual(loose.outOfBounds, true) }
        // The receiving club turns it over when the kicking team gets it back.
        XCTAssertEqual(play.turnoverLostBy, loose.lost ? receiving : nil)
        XCTAssertEqual(BoxStat.turnovers.contribution(play, for: receiving), loose.lost ? 1 : nil)
        XCTAssertNil(BoxStat.turnovers.contribution(play, for: play.offenseID))
        let before = game.through(index), after = game.through(index + 1)
        func change(_ id: Int, _ value: (PlayerLine) -> Int) -> Int {
            value(after.players[id] ?? PlayerLine()) - value(before.players[id] ?? PlayerLine())
        }
        XCTAssertEqual(change(runner) { $0.returnBreakdown?.punts.yards ?? 0 }, try XCTUnwrap(play.returnYards))
        XCTAssertEqual(change(runner) { $0.returnBreakdown?.punts.touchdowns ?? 0 }, 0)
        XCTAssertEqual(change(runner) { $0.contactFumbles?.fumbles ?? 0 }, 1)
        XCTAssertEqual(change(runner) { $0.contactFumbles?.lost ?? 0 }, loose.lost ? 1 : 0)
        XCTAssertEqual(change(try XCTUnwrap(loose.forcedBy)) { $0.contactFumbles?.forced ?? 0 }, 1)
        if let recoverer = loose.recoveredBy, loose.lost { XCTAssertEqual(change(recoverer) { $0.takeaways }, 1) }

        // The loose-ball rules decide who snaps next and where, from the yard line of the tackle.
        let end = 100 - play.spot - play.yards + (play.returnYards ?? 0)
        let late = FootballGame.afterTwoMinuteWarning(quarter: play.quarter, playoff: false, seconds: play.seconds)
        let restart = try XCTUnwrap(loose.restart(fumbledAt: end, fourthDownOrLate: late))
        let scoring: Int?
        switch restart {
        case .offenseTouchdown: scoring = receiving
        case .defenseTouchdown, .safety: scoring = play.offenseID
        default: scoring = nil
        }
        XCTAssertEqual(play.scoringTeam, scoring)
        if index + 1 < game.events.count, game.events[index + 1].quarter == play.quarter, scoring == nil {
            let next = game.events[index + 1]
            switch restart {
            case let .offense(line): XCTAssertEqual([next.offenseID, next.spot, next.down], [receiving, line, 1])
            case let .defense(line): XCTAssertEqual([next.offenseID, next.spot, next.down], [play.offenseID, 100 - line, 1])
            case .touchback: XCTAssertEqual([next.offenseID, next.spot, next.down], [play.offenseID, 20, 1])
            default: XCTFail("No score expected")
            }
        }
        XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play)), play)
        return loose.lost ? "kicking team recovered" : "receiving team kept it"
    }

    func testAReturnerCanLoseThePuntAtTheTackleAndEitherClubCanHaveItNext() throws {
        var seen = Set<String>(), returns = 0, fumbles = 0
        // Keep counting past the first two outcomes so the rate is not measured on a stopping sample.
        func searching() -> Bool { seen.count < 2 || returns < 600 }
        for seed: UInt64 in [507301, 640239, 168817, 211433] where searching() {
            var league = Career(seed: seed)
            try league.acceptJob(league.openings[0])
            for fixture in league.schedule where fixture.week <= 18 && searching() {
                let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
                let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
                var match = try FootballGame(home: home, away: away, seed: seed &* 5141 &+ UInt64(fixture.id))
                let game = match.finish()
                for index in game.events.indices where game.events[index].kind == .punt {
                    let play = game.events[index]
                    guard play.returnYards != nil, play.puntChart?.muff == nil else { continue }
                    returns += 1
                    guard play.contactFumble != nil else { continue }
                    fumbles += 1
                    seen.insert(try reconcile(game, at: index))
                }
            }
        }
        XCTAssertEqual(seen, ["kicking team recovered", "receiving team kept it"])
        XCTAssertLessThan(Double(fumbles) / Double(returns), 0.04)
    }
}
