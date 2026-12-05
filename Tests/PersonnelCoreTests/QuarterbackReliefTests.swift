import XCTest
@testable import PersonnelCore

final class QuarterbackReliefTests: XCTestCase {
    func testRoomStaysIntactAndStarterCanReturnWhenGameTightens() throws {
        let roster = try AvailableRoster(Career(seed: 64511).clubs[0])
        let qbs = try XCTUnwrap(roster.byPosition[.qb])
        let first = qbs[0], backup = qbs[1]
        let plan = roster.club.plan
        func chance(_ lead: Int, _ seconds: Int) -> Double {
            plan.reliefChance(margin: lead, seconds: seconds, chasingTimeouts: 2, starter: first, reserve: backup)
        }
        XCTAssertEqual(chance(16, 60), 0)
        XCTAssertGreaterThan(chance(28, 160), chance(20, 160))
        XCTAssertGreaterThan(chance(28, 160), chance(28, 800))
        XCTAssertGreaterThan(chance(28, 160), chance(-28, 160))
        var rotation = QuarterbackRotation(starterID: first.id)
        var play = PlayEvent(id: 1, quarter: 4, seconds: 160, offenseID: roster.club.id, down: 1, toGo: 10, spot: 30, kind: .run, yards: 2)
        func next(_ opens: Bool, _ margin: Int, _ seed: UInt64, _ available: AvailableRoster) -> Athlete? {
            play.quarterbackChange = nil
            return rotation.passer(in: available, openingDrive: opens, quarter: 4, seconds: 160,
                margin: margin, chasingTimeouts: 2, seed: seed, event: &play)
        }
        XCTAssertNil(next(false, 30, 1, roster))
        for seed in UInt64(0)..<64 where rotation.reliefID == nil { _ = next(true, 30, seed, roster) }
        XCTAssertEqual(rotation.reliefID, backup.id)
        XCTAssertEqual(play.quarterbackChange?.outgoingID, first.id)
        XCTAssertEqual(next(false, 15, 1, roster)?.id, backup.id)
        XCTAssertNil(play.quarterbackChange)
        XCTAssertEqual(next(true, 15, 1, roster)?.id, first.id)
        XCTAssertEqual(play.quarterbackChange?.starterReturning, true)
        var hurt = roster
        XCTAssertTrue(hurt.withdraw(first))
        XCTAssertNil(next(true, 35, 0, hurt))
        XCTAssertEqual(roster.byPosition[.qb]?.first?.id, first.id)
    }

    func testReliefActuallyTakesSnapsAndFilmNamesBothQuarterbacks() throws {
        let clubs = Career(seed: 64511).clubs
        let room = clubs[0].depth(at: .qb)
        var appearances = 0
        for i in 0..<24 {
            var game = try FootballGame(home: clubs[0], away: clubs[1], seed: UInt64(7951+i),
                fourthQuarterSeconds: 270, homeDriveAt: 26, homeTimeouts: 2, homeDeficit: 32)
            let record = game.finish()
            guard let play = record.events.first(where: { $0.offenseID == clubs[0].id && $0.quarterbackChange != nil }),
                  let change = play.quarterbackChange else { continue }
            XCTAssertEqual(change.incomingID, room[1].id)
            XCTAssertFalse(play.offensiveUnit.contains(room[0].id))
            XCTAssertTrue(play.offensiveUnit.contains(room[1].id))
            XCTAssertGreaterThan(record.players[room[1].id]?.snaps ?? 0, 0)
            XCTAssertTrue(play.film(name: String.init).chart.contains { $0.label == "QB relief" && $0.value == "\(room[1].id) for \(room[0].id)" })
            let saved = try PropertyListEncoder().encode(play)
            XCTAssertEqual(try PropertyListDecoder().decode(PlayEvent.self, from: saved).quarterbackChange, change)
            appearances += 1
        }
        XCTAssertGreaterThan(appearances, 0)
        XCTAssertLessThan(appearances, 24)
    }

    func testADecidedFourthQuarterCanRestTheLeadBack() throws {
        // The staff sits its lead back on the same margin-and-clock pattern as its quarterback (#359):
        // once he sits, the reserves carry the rest of the game.
        let clubs = Career(seed: 64511).clubs
        let backs = clubs[0].depth(at: .rb)
        XCTAssertGreaterThanOrEqual(backs.count, 2)
        var rested = 0
        for i in 0..<24 {
            var game = try FootballGame(home: clubs[0], away: clubs[1], seed: UInt64(7951+i),
                fourthQuarterSeconds: 270, homeDriveAt: 26, homeTimeouts: 2, homeDeficit: 32)
            let snaps = game.finish().events.filter { $0.offenseID == clubs[0].id && !$0.offensiveUnit.isEmpty }
            let last = snaps.lastIndex { $0.offensiveUnit.contains(backs[0].id) } ?? -1
            let after = snaps.dropFirst(last + 1)
            if after.count >= 8 && after.contains(where: { $0.kind == .run }) { rested += 1 }
        }
        XCTAssertGreaterThan(rested, 0)
        XCTAssertLessThan(rested, 24)
    }
}
