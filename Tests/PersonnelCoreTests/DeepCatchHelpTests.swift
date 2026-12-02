import Foundation
import XCTest
@testable import PersonnelCore

/// On a deep catch the supporting safety stands where the catch point left him, ahead of the receiver
/// or trailing him, and can help only if he reaches the held receiver before he is down.
final class DeepCatchHelpTests: XCTestCase {
    private func roster() -> [Athlete] { Career(seed: 64513).clubs.flatMap(\.players) }

    /// His spot as the ball arrives is exactly as far from the receiver as the catch point measured.
    func testTheDeepSafetyStandsWhereTheCatchPointLeftHim() throws {
        let players = roster()
        let safety = try XCTUnwrap(players.first { $0.position == .s })
        let receiver = try XCTUnwrap(players.first { $0.position == .wr })
        let corner = try XCTUnwrap(players.first { $0.position == .cb })
        var compared = 0
        for seed in UInt64(0)..<600 {
            let support = RouteSupport(defender: safety, acrossField: seed % 3 == 0)
            let air = 20 + Int(seed % 21)
            let travel = 0.9 + Double(seed % 5) * 0.2
            let spot = FieldCatchPoint.deepSupport(support, alignment: .outside, shell: .quarters, air: air,
                                                   release: 2.6, travel: travel, seed: seed, goal: 70)
            // Before the catch he is not yet anywhere: his spot is measured as the ball arrives.
            XCTAssertEqual(spot.since, travel)
            let room = spot.distanceAtArrival(width: 0, depth: Double(air), flight: travel)
            XCTAssertEqual(room, hypot(spot.width, spot.depth - Double(air)), accuracy: 1e-9)
            guard let arrival = FieldCatchPoint.arrival(receiver: receiver, defender: corner, support: support, shell: .quarters,
                                                        alignment: .outside, air: air, goal: 70, vertical: true, lead: 0.8,
                                                        releaseTime: 2.6, travel: travel, seed: seed),
                  arrival.defender.id == safety.id else { continue }
            XCTAssertEqual(room, arrival.distance, accuracy: 1e-9)
            compared += 1
        }
        XCTAssertGreaterThan(compared, 0)
    }

    /// A deeper catch more often has run past him. Near the goal line he never stands beyond the end line.
    func testHeIsMoreOftenTrailingOnLongerThrows() throws {
        let safety = try XCTUnwrap(roster().first { $0.position == .s })
        func aheadShare(_ airs: ClosedRange<Int>) -> Double {
            var ahead = 0, total = 0
            for seed in UInt64(0)..<800 {
                let air = airs.lowerBound + Int(seed) % (airs.count)
                let spot = FieldCatchPoint.deepSupport(RouteSupport(defender: safety, acrossField: seed % 2 == 0),
                    alignment: .slot, shell: .quarters, air: air, release: 2.5, travel: 1.3, seed: seed)
                total += 1
                if spot.depth > Double(air) { ahead += 1 }
            }
            return Double(ahead) / Double(total)
        }
        let twenties = aheadShare(20...29), thirties = aheadShare(30...45)
        XCTAssertGreaterThan(twenties, 0)
        XCTAssertLessThan(thirties, twenties)
        XCTAssertLessThan(thirties, 1)
        for seed in UInt64(0)..<200 {
            for goal in [22, 26, 32] {
                let spot = FieldCatchPoint.deepSupport(RouteSupport(defender: safety, acrossField: false), alignment: .outside,
                    shell: .quarters, air: 21, release: 2.5, travel: 1.3, seed: seed, goal: goal)
                XCTAssertLessThanOrEqual(spot.depth, Double(goal + 10), "He is still on the field.")
            }
        }
    }

    /// Ahead of the receiver he meets him square and joins in time. Trailing far behind, he cannot.
    func testOnlyASafetyWhoReachesTheHeldDeepReceiverInTimeHelps() throws {
        let players = roster()
        let receiver = try XCTUnwrap(players.first { $0.position == .wr })
        let corner = try XCTUnwrap(players.first { $0.position == .cb })
        let safety = try XCTUnwrap(players.first { $0.position == .s })
        let catchPoint = ThrowGeometry(depthBehindLine: 7, lateralDistance: 12, airYards: 34)
        func help(_ pursuer: ReceptionPursuer, yards: Int, seed: UInt64) -> (id: Int, shared: Bool)? {
            ReceptionHelpAssignments(pursuers: [pursuer], leftReceivers: [], backID: -1)
                .helper(receiver: receiver, primary: corner, geometry: catchPoint, flight: 1.6, yardsAfterCatch: yards,
                        safety: nil, alignment: .outside, shell: .quarters, release: 2.6, seed: seed)
        }
        let over = ReceptionPursuer(defender: safety, width: 11, depth: 37, fromHigh: true, since: 1.6)
        let farBehind = ReceptionPursuer(defender: safety, width: 6, depth: 18, fromHigh: true, since: 1.6)
        var joined = 0, shared = 0
        for seed in UInt64(0)..<300 {
            for yards in 2...6 {
                XCTAssertNil(help(farBehind, yards: yards, seed: seed))
                if let credit = help(over, yards: yards, seed: seed) {
                    XCTAssertEqual(credit.id, safety.id)
                    joined += 1
                    shared += credit.shared ? 1 : 0
                }
            }
        }
        XCTAssertGreaterThan(joined, 0)
        XCTAssertGreaterThan(shared, 0)
    }

    /// Live deep catches get help from the safety only on a held reception, with the throw and catch unchanged,
    /// and an incompletion or an older catch never gains one.
    func testLiveDeepCatchesCanNameTheSafetyWithoutChangingThePlay() throws {
        let clubs = Career(seed: 64513).clubs
        var bands = Set<String>()
        for fixture in 0..<120 where bands.count < 2 {
            let home = fixture % 32, away = (home + 3 + fixture / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 91_000 + UInt64(fixture))
            game.observePass = { _, _, matchup, seed in
                var alone = matchup
                alone.catchHelp = nil
                var together: TackleCredit?, solo: TackleCredit?
                let played = Passing.resolve(matchup, seed: seed) { together = $0 }
                let control = Passing.resolve(alone, seed: seed) { solo = $0 }
                XCTAssertEqual(played, control)
                XCTAssertEqual(together?.playerID, solo?.playerID)
                guard let helper = together?.assistID, let air = played.targetAirYards, air >= 20 else { return }
                XCTAssertEqual(played.result, .caught)
                XCTAssertNil(played.catchPursuit)
                let support = [matchup.routeSupport?.deep, matchup.routeSupport?.secondAfterDeep, matchup.routeSupport?.short,
                               matchup.routeSupport?.secondAfterShort].compactMap { $0?.defender.id }
                if support.contains(helper) { bands.insert(air < 30 ? "20-29" : "30+") }
            }
            _ = game.finish()
        }
        XCTAssertEqual(bands, ["20-29", "30+"])
    }

    /// A live held catch on a called deep route places the safety where the catch point left him, not at the
    /// landmark an intermediate route uses. The help named in the game is the help from that deep spot.
    func testALiveDeepRouteNamesHelpFromTheDeepSpot() throws {
        let clubs = Career(seed: 64513).clubs
        var checked = 0, assisted = 0, differs = 0
        for fixture in 0..<160 where checked < 40 || assisted == 0 || differs == 0 {
            let home = fixture % 32, away = (home + 5 + fixture / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 93_000 + UInt64(fixture))
            game.observePass = { _, _, matchup, seed in
                var credit: TackleCredit?
                let played = Passing.resolve(matchup, seed: seed) { credit = $0 }
                // A called deep throw to the primary receiver, unbracketed, caught and held short of the goal line.
                guard played.result == .caught, played.target == .downfield, played.secondRead?.targeted != true,
                      matchup.backReadAlignment != .slot, matchup.bracket?.receiver.id != matchup.receiver.id,
                      let air = played.targetAirYards, played.yards < matchup.yardsToGoal, played.yards > air,
                      played.catchPursuit == nil, let credit, let help = matchup.catchHelp,
                      let support = matchup.routeSupport?.deep, support.defender.id != credit.playerID,
                      let primary = ((matchup.duties.map { [$0.short, $0.deep, $0.outlet] } ?? []) + matchup.highSafeties
                          + help.pursuers.map(\.defender)).first(where: { $0.id == credit.playerID })
                else { return }
                let receiver = matchup.receiver
                let split = matchup.primaryAlignment ?? (receiver.position == .wr ? .outside : .attached)
                let geometry = ThrowGeometry.pocket(airYards: air, alignment: split, releaseTime: played.actionTime, seed: seed,
                                                    ownGoal: matchup.ownGoal)
                let travel = geometry.length / max(17, 24.3 + (matchup.quarterback.skills.power - 65) * 0.035)
                func named(deep: Bool) -> (id: Int, shared: Bool)? {
                    help.helper(receiver: receiver, primary: primary, geometry: geometry, flight: travel,
                                yardsAfterCatch: played.yards - air, safety: support, alignment: matchup.primaryAlignment,
                                shell: matchup.shell, release: played.actionTime, seed: seed, yardsToGoal: matchup.yardsToGoal,
                                deep: deep)
                }
                let deepSpot = named(deep: true)
                guard deepSpot?.id == credit.assistID, deepSpot?.shared == credit.shared else {
                    return XCTFail("The game's help \(String(describing: credit.assistID)) is not the help from the deep spot")
                }
                checked += 1
                assisted += deepSpot == nil ? 0 : 1
                if named(deep: false)?.id != deepSpot?.id { differs += 1 }
            }
            _ = game.finish()
        }
        XCTAssertGreaterThanOrEqual(checked, 40)
        XCTAssertGreaterThan(assisted, 0)
        XCTAssertGreaterThan(differs, 0, "The deep spot and the intermediate landmark disagree on some held catches.")
    }
}
