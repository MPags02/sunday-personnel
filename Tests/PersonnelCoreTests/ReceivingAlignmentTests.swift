import XCTest
@testable import PersonnelCore

final class ReceivingAlignmentTests: XCTestCase {
    private func target(_ id: Int, slot: Int, yards: Int?, flexed: Bool = false, charted: Bool = true) -> PlayEvent {
        var event = PlayEvent(id: 1, quarter: 1, seconds: 500, offenseID: 1, down: 1, toGo: 10, spot: 40,
                              kind: yards == nil ? .incompletion : .completion, yards: yards ?? 0)
        event.offensiveUnit = Array(500...510)
        event.offensiveUnit[slot] = id
        if charted { event.personnel = ScrimmagePersonnel(twoTightEnds: false, nickel: true) }
        event.targetID = id
        event.pass = PassEvidence(lookedDeep: false, target: .underneath, routeTime: 2, pressureTime: 3,
                                  actionTime: 2, separated: true, pressured: false, result: yards == nil ? .incomplete : .caught, yards: yards ?? 0)
        if flexed { event.pass?.backReadAlignment = .slot }
        return event
    }

    func testTargetAssignmentsIncludeFlexedBacksEmergencySpotsAndNegativeYards() throws {
        let receiver = 101
        var book = GameRecord(homeID: 1, awayID: 2)
        book.append(target(receiver, slot: 7, yards: 24))
        book.append(target(receiver, slot: 8, yards: nil))
        book.append(target(receiver, slot: 10, yards: -2))
        book.append(target(receiver, slot: 9, yards: 7))
        book.append(target(receiver, slot: 1, yards: 5))
        book.append(target(receiver, slot: 1, yards: 13, flexed: true))
        book.append(target(receiver, slot: 3, yards: 1))
        book.append(target(receiver, slot: 7, yards: 11, charted: false))
        let line = try XCTUnwrap(book.players[receiver])
        XCTAssertEqual(line.targets, 8)
        XCTAssertEqual(line.catches, 7)
        XCTAssertEqual(line.receivingYards, 59)
        XCTAssertEqual(line.receivingAlignmentRows, ["Outside · 1/2 caught · 24 yd", "Slot · 2/2 caught · 11 yd",
                       "In-line · 1/1 caught · 7 yd", "Backfield · 1/1 caught · 5 yd", "Other · 1/1 caught · 1 yd",
                       "Alignment uncharted · 1/1 caught · 11 yd"])
        let reopened = try PropertyListDecoder().decode(PlayerLine.self, from: PropertyListEncoder().encode(line))
        XCTAssertEqual(reopened, line)
    }

    func testRegularSeasonAndCareerAggregateOnceAcrossClubMovesAndOlderSeasons() throws {
        var career = Career(seed: 646)
        let receiver = 101
        var old = PlayerLine()
        old.targets = 3; old.catches = 1; old.receivingYards = 12
        var first = GameRecord(homeID: 1, awayID: 2), second = GameRecord(homeID: 1, awayID: 2)
        first.append(target(receiver, slot: 7, yards: 21))
        second.append(target(receiver, slot: 10, yards: 9))
        let outside = try XCTUnwrap(first.players[receiver]), slot = try XCTUnwrap(second.players[receiver])
        var traded = outside
        traded.add(slot)
        career.playerHistory = [receiver: [PlayerSeason(year: career.year - 2, club: 1, line: old),
                                            PlayerSeason(year: career.year - 1, club: 2, line: traded, splits: [1: outside, 2: slot])]]
        career.statistics[receiver] = slot
        career.teamStatistics = [2: [receiver: slot]]
        let history = career.receivingAlignmentFile(for: receiver)
        XCTAssertEqual(history.first?.rows, ["Outside · 1/1 caught · 21 yd", "Slot · 2/2 caught · 18 yd", "Alignment uncharted · 1/3 caught · 12 yd"])
        XCTAssertEqual(career.receivingAlignmentRows(for: receiver, season: career.year), ["Slot · 1/1 caught · 9 yd"])
        XCTAssertEqual(history.first { $0.title == "\(career.year - 1) · \(career.clubs[1].name)" }?.rows, outside.receivingAlignmentRows)
        XCTAssertEqual(history.first { $0.title == "\(career.year - 1) · \(career.clubs[2].name)" }?.rows, slot.receivingAlignmentRows)
        let current = PlayerSeason(year: career.year, club: 2, line: slot)
        career.playerHistory?[receiver]?.append(current)
        XCTAssertEqual(career.receivingAlignmentFile(for: receiver).first?.rows, history.first?.rows)
        career.playerHistory = [receiver: [PlayerSeason(year: career.year - 2, club: 1, line: old)]]
        career.statistics = [:]
        XCTAssertTrue(career.receivingAlignmentFile(for: receiver).isEmpty)
    }
}
