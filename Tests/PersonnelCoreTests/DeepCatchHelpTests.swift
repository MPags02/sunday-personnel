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
        for seed in UInt64(0)..<3000 {
            let support = RouteSupport(defender: safety, acrossField: seed % 3 == 0)
            let air = 20 + Int(seed % 21)
            let travel = 0.9 + Double(seed % 5) * 0.2
            let release = 1.6 + Double(seed % 7) * 0.2
            let spot = FieldCatchPoint.deepSupport(support, alignment: .outside, shell: .quarters,
                                                   release: release, seed: seed, goal: 70)
            // He is on his own landmark when he breaks on the throw, before the ball leaves.
            XCTAssertLessThan(spot.since, 0)
            let room = spot.distanceAtArrival(width: 0, depth: Double(air), flight: travel)
            guard let arrival = FieldCatchPoint.arrival(receiver: receiver, defender: corner, support: support, shell: .quarters,
                                                        alignment: .outside, air: air, goal: 70, vertical: true, lead: 0.8,
                                                        releaseTime: release, travel: travel, seed: seed),
                  arrival.defender.id == safety.id else { continue }
            XCTAssertEqual(room, arrival.distance, accuracy: 1e-9)
            compared += 1
        }
        XCTAssertGreaterThan(compared, 0)
    }

    /// Where he lines up decides whether he can get to a deep ball (#392). One helping from across the field
    /// reaches it less often than one shading the route, and a more aware safety breaks sooner and gets closer.
    func testHisAlignmentAndReadDecideHowCloseHeGets() throws {
        let players = roster()
        let safeties = players.filter { $0.position == .s }
        let alert = try XCTUnwrap(safeties.max { $0.skills.awareness < $1.skills.awareness })
        let slow = try XCTUnwrap(safeties.min { $0.skills.awareness < $1.skills.awareness })
        XCTAssertGreaterThan(alert.skills.awareness, slow.skills.awareness)
        func meanRoom(_ safety: Athlete, across: Bool) -> (room: Double, near: Double) {
            var total = 0.0, near = 0
            for seed in UInt64(0)..<2000 {
                let air = 20 + Int(seed % 21)
                let spot = FieldCatchPoint.deepSupport(RouteSupport(defender: safety, acrossField: across), alignment: .outside,
                                                       shell: .quarters, release: 2.0 + Double(seed % 5) * 0.2, seed: seed, goal: 70)
                let room = spot.distanceAtArrival(width: 0, depth: Double(air), flight: min(2.6, 0.30 + Double(air) / 26))
                total += room
                if room < 2 { near += 1 }
            }
            return (total / 2000, Double(near) / 2000)
        }
        let shading = meanRoom(alert, across: false), across = meanRoom(alert, across: true)
        XCTAssertLessThan(shading.room, across.room)
        XCTAssertGreaterThan(shading.near, across.near)
        XCTAssertGreaterThan(shading.near, 0)
        XCTAssertLessThan(shading.room, meanRoom(slow, across: false).room)
    }

    /// A deeper catch more often has run past him. Near the goal line he never stands beyond the end line.
    func testHeIsMoreOftenTrailingOnLongerThrows() throws {
        let safety = try XCTUnwrap(roster().first { $0.position == .s })
        func aheadShare(_ airs: ClosedRange<Int>) -> Double {
            var ahead = 0, total = 0
            for seed in UInt64(0)..<800 {
                let air = airs.lowerBound + Int(seed) % (airs.count)
                let spot = FieldCatchPoint.deepSupport(RouteSupport(defender: safety, acrossField: seed % 2 == 0),
                    alignment: .slot, shell: .quarters, release: 2.5, seed: seed)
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
                    shell: .quarters, release: 2.5, seed: seed, goal: goal)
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
        for fixture in 0..<360 where bands.count < 2 {
            let home = fixture % 32, away = (home + 3 + fixture / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 91_000 + UInt64(fixture))
            game.observePass = { _, _, matchup, seed in
                var alone = matchup
                alone.catchHelp = nil
                var together: TackleCredit?, solo: TackleCredit?
                let played = Passing.resolve(matchup, seed: seed) { together = $0 }
                let control = Passing.resolve(alone, seed: seed) { solo = $0 }
                if played.result == .incomplete, let credited = played.breakupByID, control.breakupByID == nil,
                   matchup.catchHelp?.pursuers.contains(where: { $0.defender.id == credited }) == true {
                    // The free defender can touch an inaccurate ball while the pass stays incomplete.
                    XCTAssertEqual(played.breakupContact, .ball)
                    var withoutCredit = played
                    withoutCredit.breakupByID = nil
                    withoutCredit.breakupContact = nil
                    XCTAssertEqual(withoutCredit, control)
                    XCTAssertEqual(together?.playerID, solo?.playerID)
                    return
                }
                if played != control || together?.playerID != solo?.playerID {
                    // A free underneath defender can rally to an open short route catch.
                    RouteCatchRunTests.checkRally(played, credit: together, matchup: matchup)
                    return
                }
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
        var checked = 0, assisted = 0, differs = 0, paceMatters = 0
        for fixture in 0..<160 where checked < 40 || assisted == 0 || differs == 0 || paceMatters == 0 {
            let home = fixture % 32, away = (home + 5 + fixture / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 93_000 + UInt64(fixture))
            game.observePass = { _, _, original, seed in
                var credit: TackleCredit?, contact: ReceptionHelpAssignments.HeldContact?
                var matchup = original
                matchup.catchHelp?.observeHeld = { contact = $0 }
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
                func named(deep: Bool, pace: Double?, settled: Bool = false) -> (id: Int, shared: Bool)? {
                    // The game's own contact, or the same contact on a receiver who had stopped for the ball.
                    let held = settled ? contact.map { ReceptionHelpAssignments.HeldContact(pace: 0, square: $0.square, closing: $0.closing) } : contact
                    return help.helper(receiver: receiver, primary: primary, geometry: geometry, flight: travel,
                                yardsAfterCatch: played.yards - air, safety: support, alignment: matchup.primaryAlignment,
                                shell: matchup.shell, release: played.actionTime, seed: seed, yardsToGoal: matchup.yardsToGoal,
                                deep: deep, catchPace: settled ? nil : pace, contact: held)
                }
                // With a charted approach the receiver was in stride, still moving forward or settled at the catch.
                let speed = receiver.skills.speed - 68
                let paces: [Double?] = played.catchLeverage == nil ? [nil] : [6.25 + speed * 0.040, 2.65 + speed * 0.018, 0]
                guard let pace = paces.first(where: { named(deep: true, pace: $0).map { [$0.id, $0.shared ? 1 : 0] }
                          == credit.assistID.map { [$0, credit.shared == true ? 1 : 0] } }) else {
                    return XCTFail("The game's help \(String(describing: credit.assistID)) is not the help from the deep spot")
                }
                let deepSpot = named(deep: true, pace: pace)
                // The receiver's pace at the catch is the one the play charted, not a receiver who stopped for every ball.
                if pace != nil || contact != nil, named(deep: true, pace: nil, settled: true).map({ [$0.id, $0.shared ? 1 : 0] }) != deepSpot.map({ [$0.id, $0.shared ? 1 : 0] }) {
                    paceMatters += 1
                }
                checked += 1
                assisted += deepSpot == nil ? 0 : 1
                if named(deep: false, pace: pace)?.id != deepSpot?.id { differs += 1 }
            }
            _ = game.finish()
        }
        XCTAssertGreaterThanOrEqual(checked, 40)
        XCTAssertGreaterThan(assisted, 0)
        XCTAssertGreaterThan(differs, 0, "The deep spot and the intermediate landmark disagree on some held catches.")
        XCTAssertGreaterThan(paceMatters, 0, "Some held catches get different help because the receiver was still running.")
    }

    /// A receiver caught in stride is still running when he is met, so a safety closing from a few yards
    /// away has less time to join the wrap than he has against a receiver who stopped for the ball.
    /// One already beside the receiver still joins either way.
    func testAReceiverCaughtInStrideGivesTheSafetyLessTime() throws {
        let players = roster()
        let receiver = try XCTUnwrap(players.first { $0.position == .wr })
        let corner = try XCTUnwrap(players.first { $0.position == .cb })
        let safety = try XCTUnwrap(players.first { $0.position == .s })
        let catchPoint = ThrowGeometry(depthBehindLine: 7, lateralDistance: 12, airYards: 26)
        func help(_ pursuer: ReceptionPursuer, pace: Double?, yards: Int, seed: UInt64) -> Bool {
            ReceptionHelpAssignments(pursuers: [pursuer], leftReceivers: [], backID: -1)
                .helper(receiver: receiver, primary: corner, geometry: catchPoint, flight: 1.4, yardsAfterCatch: yards,
                        safety: nil, alignment: .outside, shell: .quarters, release: 2.6, seed: seed, catchPace: pace) != nil
        }
        let inStride = 6.25 + (receiver.skills.speed - 68) * 0.040
        var stopped = 0, running = 0, besideStopped = 0, besideRunning = 0
        for seed in UInt64(0)..<300 {
            for yards in 1...6 {
                for offset in [4.0, 5.5, 7.0] {
                    let closing = ReceptionPursuer(defender: safety, width: 12 + offset * 0.6, depth: 26 + offset * 0.8,
                                                   lateralSpeed: -0.7, depthSpeed: -0.9, fromHigh: true, since: 1.4)
                    stopped += help(closing, pace: nil, yards: yards, seed: seed) ? 1 : 0
                    running += help(closing, pace: inStride, yards: yards, seed: seed) ? 1 : 0
                }
                let beside = ReceptionPursuer(defender: safety, width: 12.5, depth: 26.5, fromHigh: true, since: 1.4)
                besideStopped += help(beside, pace: nil, yards: yards, seed: seed) ? 1 : 0
                besideRunning += help(beside, pace: inStride, yards: yards, seed: seed) ? 1 : 0
            }
        }
        XCTAssertGreaterThan(running, 0)
        XCTAssertLessThan(Double(running), Double(stopped) * 0.85)
        XCTAssertGreaterThan(besideStopped, 0)
        XCTAssertGreaterThan(besideRunning, 0)
    }

    /// Deep catches happen in space, so help on a held deep catch is clearly rarer than on a short one,
    /// as in the NFL. Only credit is measured; every play is the play the game ran.
    func testHelpOnLiveCatchesFallsWithDepth() throws {
        var short = (tackled: 0, helped: 0), deep = (tackled: 0, helped: 0)
        // Pool several thousand deep-catch tackle observations across different rosters and schemes.
        for career in UInt64(64511)...64534 {
            let clubs = Career(seed: career).clubs
            for fixture in 0..<136 {
                let home = fixture % 32, away = (home + 1 + fixture / 32 % 31) % 32
                var game = try FootballGame(home: clubs[home], away: clubs[away], seed: career &* 1000 &+ UInt64(fixture))
                game.observePass = { _, _, matchup, seed in
                    var credit: TackleCredit?
                    let played = Passing.resolve(matchup, seed: seed) { credit = $0 }
                    guard played.result == .caught, let air = played.targetAirYards, air >= 0,
                          played.yards < matchup.yardsToGoal, let credit else { return }
                    let helped = credit.assistID == nil ? 0 : 1
                    if air < 10 { short.tackled += 1; short.helped += helped }
                    else if air >= 20 { deep.tackled += 1; deep.helped += helped }
                }
                _ = game.finish()
            }
        }
        XCTAssertGreaterThan(deep.tackled, 400)
        XCTAssertGreaterThan(deep.helped, 0)
        let shortRate = Double(short.helped) / Double(short.tackled), deepRate = Double(deep.helped) / Double(deep.tackled)
        XCTAssertLessThan(deepRate, shortRate * 0.72, "deep \(deepRate), short \(shortRate)")
    }

    /// A receiver who settled for the ball still accelerates to his first tackler like any runner, at least
    /// at half his top speed. A safety a few steps behind can join the wrap; one far behind never catches him.
    func testATrailingSafetyCannotRunDownASettledReceiverFromFarBehind() throws {
        let players = roster()
        let receiver = try XCTUnwrap(players.first { $0.position == .wr })
        let corner = try XCTUnwrap(players.first { $0.position == .cb })
        let safety = try XCTUnwrap(players.first { $0.position == .s })
        let catchPoint = ThrowGeometry(depthBehindLine: 7, lateralDistance: 12, airYards: 14)
        func helps(behind: Double) -> Int {
            var count = 0
            for seed in UInt64(0)..<400 {
                for yards in 4...8 {
                    let chaser = ReceptionPursuer(defender: safety, width: 12, depth: 14 - behind, fromHigh: true, since: 1.0)
                    let credit = ReceptionHelpAssignments(pursuers: [chaser], leftReceivers: [], backID: -1)
                        .helper(receiver: receiver, primary: corner, geometry: catchPoint, flight: 1.0, yardsAfterCatch: yards,
                                safety: nil, alignment: .outside, shell: .quarters, release: 2.4, seed: seed, catchPace: 0)
                    count += credit == nil ? 0 : 1
                }
            }
            return count
        }
        XCTAssertGreaterThan(helps(behind: 3), 0)
        XCTAssertEqual(helps(behind: 9), 0)
    }
}
