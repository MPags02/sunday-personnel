import XCTest
@testable import PersonnelCore

/// What the GM reads about a club, and the market's comparable deals, follow scouting reads, never hidden overalls.
final class ScoutedClubReportTests: XCTestCase {
    private func level(_ value: Double) -> Skills {
        Skills(power: value, speed: value, technique: value, awareness: value, hands: value, stamina: value)
    }

    func testInterviewNamesTheYoungStarterTheClubsStaffRatesHighest() throws {
        let game = Career(seed: 918)
        // Two young starters at one position. The club knows its own players (#239), so it names the truly better one,
        // even where a read with no film behind it would say the opposite.
        var found: (career: Career, club: Int, preferred: Athlete, other: Athlete)?
        search: for club in game.clubs.indices {
            for position in Position.allCases where position.startingJobs(in: game.clubs[club].plan) >= 2 {
                let starters = game.clubs[club].depth(at: position).prefix(2).map(\.id)
                for value in stride(from: 88.0, through: 95.0, by: 1.0) { for gap in [1.0, 2.0, 3.0] {
                    var trial = game
                    let long = try Deal(annual: 1_000, years: 3, guaranteed: 0, shape: .even)
                    for i in trial.clubs[club].players.indices {
                        trial.clubs[club].players[i].weeksOut = 0
                        trial.market?.contracts[trial.clubs[club].players[i].id] = long
                        // Only the two starters are young, so the interview's young-starter question is about them.
                        if !starters.contains(trial.clubs[club].players[i].id) {
                            trial.clubs[club].players[i].age = max(27, trial.clubs[club].players[i].age)
                        }
                    }
                    trial.market?.dead[club] = []
                    for (id, skill) in zip(starters, [value + gap, value]) {
                        let i = trial.clubs[club].players.firstIndex { $0.id == id }!
                        trial.clubs[club].players[i].age = 22
                        trial.clubs[club].players[i].skills = level(skill)
                    }
                    let pair = starters.map { id in trial.clubs[club].players.first { $0.id == id }! }
                    // Keep the chart order: the coaches still start both.
                    guard trial.clubs[club].depth(at: position).prefix(2).map(\.id) == starters,
                          pair[0].grade > pair[1].grade,
                          trial.staffGrade(of: pair[0], for: club) == pair[0].grade,
                          trial.staffGrade(of: pair[1], for: club) == pair[1].grade,
                          Evaluation.grade(pair[0], observer: club) < Evaluation.grade(pair[1], observer: club),
                          pair[1].grade >= 75 else { continue }
                    found = (trial, club, pair[0], pair[1])
                    break search
                } }
            }
        }
        let (career, club, preferred, other) = try XCTUnwrap(found)
        let young = career.interviewQuestions(for: club).filter { $0.contains("already holds a starting") }
        XCTAssertEqual(young.count, 1)
        XCTAssertTrue(young.first?.contains(preferred.name) == true)
        XCTAssertFalse(young.first?.contains(other.name) == true)
    }

    func testClubReportCancelsBetweenFiledTransactionYears() throws {
        var career = Career(seed: 918)
        let club = career.openings[0]
        try career.acceptJob(club)
        var market = try XCTUnwrap(career.market)
        let year = career.year
        market.transactionSeasons = [
            year: [LeagueTransaction(phase: .season, week: 5, summary: "Current signing", clubIDs: [club])],
            year - 1: [LeagueTransaction(phase: .season, week: 8, summary: "Another club's signing",
                                       clubIDs: [(club + 1) % career.clubs.count])],
            year - 2: [LeagueTransaction(phase: .season, week: 3, summary: "Filed signing", clubIDs: [club])]
        ]
        market.fileTransactions(before: year)
        career.market = market
        var archivedMarket = market
        let archived = archivedMarket.removeTransactionYears([year - 1, year - 2])
        XCTAssertEqual(Set(archived.filed.keys), [year - 1, year - 2])

        let complete = career.clubReport(club, checkingCancellation: {})
        XCTAssertEqual(complete.map(\.title), career.clubReport(club).map(\.title))
        XCTAssertEqual(complete.map(\.lines), career.clubReport(club).map(\.lines))
        XCTAssertEqual(complete.first { $0.title == "Recent moves" }?.lines, [
            "\(year) · Week 5 · Current signing",
            "\(year - 2) · Week 3 · Filed signing"
        ])

        var checks = 0
        XCTAssertThrowsError(try career.clubReport(club, checkingCancellation: {
            checks += 1
            // Cancel before the second filed year, after reading a live and a filed year.
            if checks == 4 { throw CancellationError() }
        })) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(checks, 4)
    }

    func testComparableDealsAreGroupedByThePublicReadNotTheHiddenOverall() throws {
        var game = Career(seed: 918)
        try game.acceptJob(game.openings[1])
        // A signed player whose public read falls in a different eight-point group than his hidden overall.
        let player = try XCTUnwrap(game.clubs.flatMap(\.players).first {
            game.proScoutingReport(for: $0, observer: nil, quality: 65).assessment / 8 != $0.grade / 8
        })
        let read = game.proScoutingReport(for: player, observer: nil, quality: 65).assessment
        game.market?.contracts = [player.id: try Deal(annual: 5_000, years: 3, guaranteed: 5_000, shape: .even)]
        game.updateComparables()
        XCTAssertEqual(Array(try XCTUnwrap(game.market?.comparables).keys), ["\(player.position.rawValue)-\(read / 8)"])
    }
}
