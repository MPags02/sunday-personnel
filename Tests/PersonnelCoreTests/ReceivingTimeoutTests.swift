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

    func testReceivingStaffReadsTheOpponentBeforeExpectingAHalftimePunt() throws {
        let clubs = Career(seed: 69504).clubs
        var home = clubs[19], away = clubs[20]
        home.plan.fourthDownWillingness = 1
        let offense = try AvailableRoster(home)
        let qb = try XCTUnwrap(offense.byPosition[.qb]?.first)
        let kicker = Placekicking(offense.placekicker)
        var read = qb.skills

        func puntStart(yardsToGo: Int) throws -> Double? {
            away.plan.opponentRead = [qb.id: read]
            return kicker.likelyHalftimePuntStart(spot: 45, toGo: yardsToGo, seconds: 66,
                                                 offense: offense, defense: try AvailableRoster(away))
        }

        read.technique = 30
        read.awareness = 30
        XCTAssertNotNil(try puntStart(yardsToGo: 3))

        read.technique = 99
        read.awareness = 99
        XCTAssertNil(try puntStart(yardsToGo: 3))
        XCTAssertNotNil(try puntStart(yardsToGo: 14))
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
                // The receiving club stops the clock for a punt; an offense that then goes for it on fourth down is not one.
                if let at = play.receivingTimeoutAt, game.events[index + 1].kind == .punt {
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
