import XCTest
@testable import PersonnelCore

final class ReceivingTimeoutTests: XCTestCase {
    func testReceivingStaffCanUseThePossessionOrLetHalftimeArrive() throws {
        let club = Career(seed: 69504).clubs[4]
        let kicker = Placekicking(try XCTUnwrap(club.depth(at: .k).first))
        XCTAssertTrue(club.plan.stopBeforePunt(secondsAtWhistle: 70, expectedStart: 32, kicker: kicker, margin: -6, opponentTimeouts: 1))
        XCTAssertFalse(club.plan.stopBeforePunt(secondsAtWhistle: 10, expectedStart: 18, kicker: kicker, margin: -6, opponentTimeouts: 1))
        let open = (15...45).first { club.plan.stopBeforePunt(secondsAtWhistle: $0, expectedStart: 34, kicker: kicker, margin: -7, opponentTimeouts: 1) }
        let pinned = (15...60).first { club.plan.stopBeforePunt(secondsAtWhistle: $0, expectedStart: 8, kicker: kicker, margin: 7, opponentTimeouts: 3) }
        XCTAssertLessThan(try XCTUnwrap(open), try XCTUnwrap(pinned))
    }

    func testReceivingTeamKeepsItsTimeoutWhenTheOffenseSendsItsFourthDownUnit() throws {
        let clubs = Career(seed: 69504).clubs
        var home = clubs[19], away = clubs[20]
        home.plan.fourthDownWillingness = 1
        away.plan.aggression = 1
        for index in home.players.indices {
            if home.players[index].position == .qb {
                home.players[index].skills.technique = 99
                home.players[index].skills.awareness = 99
            }
            if home.players[index].position == .p { home.players[index].skills.power = 35 }
        }
        for index in away.players.indices where away.players[index].position == .cb {
            away.players[index].skills.technique = 35
        }

        var attempts = 0
        var punts = 0
        for trial in 0..<512 {
            var match = try FootballGame(home: home, away: away, seed: UInt64(441_000 + trial),
                                         regulationQuarter: 2, seconds: 111, homeDriveAt: 43,
                                         homeTimeouts: 2, homeDown: 3, yardsToGo: 5, awayTimeouts: 3)
            let third = try XCTUnwrap(match.advance())
            let fourth = try XCTUnwrap(match.advance())
            guard [.run, .completion, .sack, .scramble].contains(third.kind),
                  third.ranOutOfBounds != true, third.injuredID == nil,
                  fourth.quarter == 2, fourth.down == 4, fourth.offenseID == home.id,
                  fourth.spot == 45, fourth.toGo == 3 else { continue }
            if fourth.kind == .punt {
                punts += 1
                XCTAssertEqual(third.timeoutTeam, away.id, "The timeout still buys the return on trial \(trial).")
                XCTAssertEqual(third.receivingTimeoutAt, fourth.seconds)
            } else {
                attempts += 1
                XCTAssertNil(third.receivingTimeoutAt, "The receiving club spent its timeout before a fourth-down attempt on trial \(trial).")
                XCTAssertNil(third.timeoutTeam)
                XCTAssertGreaterThan(third.seconds - fourth.seconds, 39)
            }
        }
        XCTAssertGreaterThan(attempts, 0)
        XCTAssertGreaterThan(punts, 0)
    }

    func testTheReceivingClubPaysForTimeAndThePuntingOffenseKeepsFourthDown() throws {
        let clubs = Career(seed: 69504).clubs
        var receivingClubs = Set<Int>()
        for round in 0..<160 {
            let home = round % 32, away = (home + 1 + round / 32) % 32
            var match = try FootballGame(home: clubs[home], away: clubs[away], seed: UInt64(69_500 + round))
            let game = match.finish()
            var remaining = [home: 3, away: 3]
            for (index, play) in game.events.enumerated() where play.quarter <= 2 {
                if let at = play.receivingTimeoutAt {
                    guard index + 1 < game.events.count else {
                        XCTFail("A receiving timeout needs a following punt.")
                        continue
                    }
                    let receiver = play.offenseID == home ? away : home
                    XCTAssertGreaterThan(remaining[receiver]!, 0)
                    XCTAssertEqual(play.quarter, 2); XCTAssertEqual(play.down, 3)
                    XCTAssertNil(play.injuredID); XCTAssertNil(play.ranOutOfBounds)
                    XCTAssertEqual(play.timeoutTeam, receiver); XCTAssertNil(play.timeoutClock)
                    let possibleLive = (0...5).map { GameClockTiming.liveSeconds(on: play, draw: $0) }
                    XCTAssertTrue(possibleLive.contains(play.seconds - at))
                    let next = game.events[index + 1]
                    XCTAssertEqual(next.seconds, at); XCTAssertEqual(next.quarter, 2); XCTAssertEqual(next.down, 4)
                    XCTAssertEqual(next.kind, .punt); XCTAssertEqual(next.offenseID, play.offenseID)
                    // A fumble the offense recovered restarts where the loose ball ended, not where the carrier went down.
                    if let loose = play.contactFumble, case let .offense(line)? = loose.restart(fumbledAt: play.spot + play.yards,
                                                                                                 fourthDownOrLate: false) {
                        XCTAssertEqual(next.spot, line)
                    } else {
                        XCTAssertEqual(next.spot, play.spot + play.yards)
                    }
                    let saved = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(play))
                    let displayed = saved.film(name: String.init, clubName: { clubs[$0].name }).credits.filter { $0.label == "Timeout" }
                    XCTAssertEqual(displayed.map(\.value), [clubs[receiver].name + String(format: " · %d:%02d", at / 60, at % 60)])
                    var older = saved; older.receivingTimeoutAt = nil
                    XCTAssertEqual(older.film(name: String.init, clubName: { clubs[$0].name }).credits.filter { $0.label == "Timeout" }.map(\.value), [clubs[receiver].name])
                    receivingClubs.insert(receiver)
                }
                if let team = play.timeoutTeam { remaining[team, default: 0] -= 1 }
            }
            if receivingClubs.count >= 4 { break }
        }
        XCTAssertGreaterThanOrEqual(receivingClubs.count, 4)
    }
}
