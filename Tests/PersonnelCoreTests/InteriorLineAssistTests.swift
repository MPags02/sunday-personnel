import XCTest
@testable import PersonnelCore

final class InteriorLineAssistTests: XCTestCase {
    private func formation(left: Bool) throws -> Formation {
        let clubs = Career(seed: 84681).clubs
        return try Formation(attackers: AvailableRoster(clubs[28]), defenders: AvailableRoster(clubs[29]),
                             nickel: true, heavy: false, targetDraw: 0.3, leftEdge: left,
                             offensiveWear: [:], defensiveWear: [:])
    }

    func testSlideReservesAnyGuardWhoAlreadyHasABlitzAndNamesBothInsideOpponents() throws {
        for left in [true, false] {
            let f = try formation(left: left)
            let nearGuard = f.offense[left ? 3 : 5], farGuard = f.offense[left ? 5 : 3], center = f.offense[4]
            let blitzer = Blitz(rusher: f.defense[4], lane: .interior, blocker: farGuard, helperPicksUp: false,
                                replacement: nil, alignment: BlitzAlignment(width: 1.2, depth: 1.5))
            for overCenter in [false, true] {
                var draw = RandomSource(seed: 23)
                let occupied = f.interiorFront(overCenter: overCenter, blitzer: blitzer, staffHelp: true, draw: &draw)
                XCTAssertEqual(occupied.near.blocker.id, nearGuard.id)
                XCTAssertEqual(occupied.far.blocker.id, center.id)
                XCTAssertNil(occupied.helper)
                XCTAssertNotEqual(occupied.near.rusher.id, occupied.far.rusher.id)
                XCTAssertEqual(Set([occupied.near.rusher.id, occupied.far.rusher.id]), Set([f.defense[1].id, f.defense[2].id]))
            }
        }
    }

    func testSupportCanSwitchTheFirstRusherAndCannotRetroactivelyStopAnEarlyWin() throws {
        let f = try formation(left: true)
        var draw = RandomSource(seed: 456)
        let base = f.interiorFront(overCenter: false, blitzer: nil, staffHelp: false, draw: &draw)
        let helper = try XCTUnwrap(base.helper)
        func call(arrival: Double) -> InteriorPassFront {
            InteriorPassFront(near: base.near, far: base.far, helper: helper, helpRusher: base.near.rusher.id,
                              helpArrival: arrival, nearWidth: base.nearWidth, farWidth: base.farWidth)
        }
        let trial = call(arrival: 0.85)
        let safe = try XCTUnwrap((1...32).map { trial.resolve(nearTime: 2.60, farTime: 2.66, chip: 0, seed: UInt64($0)) }
            .first { $0.assist != nil })
        XCTAssertEqual(safe.first.rusher.id, base.far.rusher.id)
        XCTAssertEqual(safe.other.rusher.id, base.near.rusher.id)
        XCTAssertEqual(safe.assist?.helperID, helper.id)
        XCTAssertEqual(safe.assist?.primaryID, base.near.blocker.id)
        XCTAssertEqual(safe.assist?.rusherID, base.near.rusher.id)
        let late = call(arrival: 1.70).resolve(nearTime: 1.75, farTime: 2.66, chip: 0, seed: 4)
        XCTAssertNil(late.assist)
        XCTAssertEqual(late.first.rusher.id, base.near.rusher.id)
        XCTAssertEqual(late.arrival, 1.75)
    }

    func testActualFilmCreditsARealHelperWithoutGivingHimTheOtherGuardsSack() throws {
        let clubs = Career(seed: 84681).clubs
        var sawHelp = false, sawFarPressure = false, sawSack = false
        for i in 0..<12 {
            var game = try FootballGame(home: clubs[i], away: clubs[31 - i], seed: UInt64(41004 + i))
            let book = game.finish()
            for event in book.events {
                guard let pass = event.pass, let other = pass.otherInterior else { continue }
                XCTAssertTrue(event.offensiveUnit[2..<7].contains(other.blockerID))
                XCTAssertTrue(event.defensiveUnit.contains(other.rusherID))
                if event.additionalPressureParticipants.contains(where: { $0.rusherID == other.rusherID }) { sawFarPressure = true }
                guard let assist = pass.interiorAssist else { continue }
                sawHelp = true
                XCTAssertTrue(event.offensiveUnit[2..<7].contains(assist.helperID))
                XCTAssertTrue(event.offensiveUnit[2..<7].contains(assist.primaryID))
                XCTAssertTrue(event.defensiveUnit.contains(assist.rusherID))
                XCTAssertNotEqual(assist.helperID, assist.primaryID)
                XCTAssertLessThanOrEqual(assist.arrival, pass.decisionTime)
                if let charged = event.sackAllowedBy {
                    sawSack = true
                    XCTAssertNotEqual(charged, assist.helperID)
                }
                let reopened = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(event))
                XCTAssertEqual(reopened.pass?.interiorAssist, assist)
                XCTAssertEqual(reopened.pass?.otherInterior, other)
                XCTAssertEqual(reopened.film(name: String.init).chart, event.film(name: String.init).chart)
            }
        }
        XCTAssertTrue(sawHelp && sawFarPressure && sawSack)
    }
}
