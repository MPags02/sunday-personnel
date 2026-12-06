import XCTest
@testable import PersonnelCore

/// Standings ties follow the NFL division and wild-card procedures (#437).
final class NFLTiebreakerTests: XCTestCase {
    private func club(_ id: Int, differential: Int, against: [Int: (games: Int, points: Int)]?) -> TeamStanding {
        var row = TeamStanding(id: id)
        row.wins = 10
        row.losses = 7
        row.pointsFor = 400 + differential
        row.pointsAgainst = 400
        row.against = against.map { $0.mapValues { OpponentRecord(games: $0.games, points: $0.points) } }
        return row
    }

    func testDivisionRecordSettlesASplitSeriesBeforePointDifferential() {
        let first = club(0, differential: 10, against: [1: (2, 2), 2: (2, 4), 3: (2, 2)])
        let second = club(1, differential: 100, against: [0: (2, 2), 2: (2, 2), 3: (2, 0)])
        let order = Standings.rankedWithReasons([second, first])
        XCTAssertEqual(order.map(\.standing.id), [0, 1])
        XCTAssertEqual(order[0].reason, .divisionRecord)
    }

    func testWildCardClubsThatNeverMetGoToConferenceRecord() {
        let rows = [
            club(0, differential: 90, against: [16: (5, 10), 2: (7, 6)]),
            club(4, differential: 40, against: [5: (7, 8)]),
            club(8, differential: -20, against: [9: (7, 12)]),
        ]
        let order = Standings.rankedWithReasons(rows)
        XCTAssertEqual(order.map(\.standing.id), [8, 4, 0])
        XCTAssertEqual(order[0].reason, .conferenceRecord)
        XCTAssertEqual(order[1].reason, .conferenceRecord)
    }

    func testWildCardTieKeepsOnlyEachDivisionsBestClubInTheRunning() {
        // Club 1 has the best conference record, but Club 0 swept it, so Club 1 cannot pass
        // Club 0 and waits until Club 0 is placed.
        let rows = [
            club(0, differential: 0, against: [1: (2, 4), 2: (6, 2)]),
            club(1, differential: 0, against: [0: (2, 0), 3: (8, 16)]),
            club(4, differential: 0, against: [5: (8, 10)]),
        ]
        let order = Standings.rankedWithReasons(rows)
        XCTAssertEqual(order.map(\.standing.id), [4, 0, 1])
        XCTAssertEqual(order[1].reason, .headToHead)
    }

    func testThreeWildCardsUseHeadToHeadOnlyOnASweep() {
        // Club 0 beat Club 4 but never played Club 8: no sweep, so conference record decides.
        let rows = [
            club(0, differential: 0, against: [4: (1, 2), 2: (5, 2)]),
            club(4, differential: 0, against: [0: (1, 0), 6: (5, 8)]),
            club(8, differential: 0, against: [10: (6, 6)]),
        ]
        XCTAssertEqual(Standings.ranked(rows).map(\.id), [4, 8, 0])
        // Once Club 0 has also beaten Club 8, it swept the group.
        var swept = rows
        swept[0].against?[8] = OpponentRecord(games: 1, points: 2)
        swept[2].against?[0] = OpponentRecord(games: 1, points: 0)
        XCTAssertEqual(Standings.rankedWithReasons(swept).first?.standing.id, 0)
        XCTAssertEqual(Standings.rankedWithReasons(swept).first?.reason, .headToHead)
    }

    func testStrengthOfVictoryUsesTheBeatenClubsRecords() {
        var strong = TeamStanding(id: 20); strong.wins = 13; strong.losses = 4
        var weak = TeamStanding(id: 21); weak.wins = 3; weak.losses = 14
        let rows = [
            club(0, differential: 50, against: [21: (1, 2), 22: (1, 0)]),
            club(4, differential: 0, against: [20: (1, 2), 23: (1, 0)]),
        ]
        var other22 = TeamStanding(id: 22); other22.wins = 8; other22.losses = 9
        var other23 = TeamStanding(id: 23); other23.wins = 8; other23.losses = 9
        let order = Standings.rankedWithReasons(rows, table: rows + [strong, weak, other22, other23])
        XCTAssertEqual(order.map(\.standing.id), [4, 0])
        XCTAssertEqual(order[0].reason, .strengthOfVictory)
        // Without the opponents' records the step is skipped.
        XCTAssertEqual(Standings.ranked(rows).map(\.id), [0, 4])
    }

    func testStandingsSavedWithoutOpponentRecordsKeepTheOldOrder() {
        let rows = [club(0, differential: 5, against: nil), club(1, differential: 30, against: nil), club(4, differential: 12, against: nil)]
        XCTAssertEqual(Standings.ranked(rows).map(\.id), [1, 4, 0])
    }
}
