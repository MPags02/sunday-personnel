import XCTest
@testable import PersonnelCore

final class ScoringSummaryTests: XCTestCase {
    private func play(_ id: Int, _ kind: PlayKind, _ points: Int, club: Int, quarter: Int = 1) -> PlayEvent {
        var play = PlayEvent(id: id, quarter: quarter, seconds: 39, offenseID: 1, down: 4, toGo: 2, spot: 84, kind: kind, yards: 16)
        play.points = points
        play.scoringTeam = club
        return play
    }

    func testScoringClockAndDecidingTryStaySeparateFromSnapAndTouchdown() throws {
        let earlier = play(1, .completion, 6, club: 2, quarter: 4)
        var winner = play(3, .completion, 7, club: 1, quarter: 4)
        winner.targetID = 12
        winner.scoringSeconds = 33
        winner.extraPointKickerID = 20
        var game = GameRecord(homeID: 2, awayID: 1)
        game.append(earlier)
        game.append(winner)
        let summary = try XCTUnwrap(game.scoringSummary)
        let row = try XCTUnwrap(summary.decisivePlay(home: 2))
        XCTAssertEqual(row.clock, "Q4 0:33")
        XCTAssertEqual(winner.filmClock, "Q4 0:39")
        XCTAssertEqual(row.change(home: 2), "TD ties game · Extra point takes lead")
        XCTAssertEqual(summary.decidingScore(for: row, home: 2), .extraPoint)
        XCTAssertEqual(row.scoreChange(home: 2), "0–6 → 6–6 → 7–6")
        XCTAssertEqual(row.conversionDetail(name: { "#\($0)" }), "Extra point good · #20")
        XCTAssertEqual(row.drive?.offensiveSnaps, 1)
        XCTAssertEqual(row.drive?.netYards, 16)
        var fieldGoal = play(7, .fieldGoal, 3, club: 2)
        fieldGoal.seconds = 3
        var kickoff = play(8, .kickoff, 0, club: 1)
        kickoff.seconds = 0
        let old = try XCTUnwrap(GameScoringSummary(events: [fieldGoal, kickoff], home: 2, away: 1,
                                                  finalHome: 3, finalAway: 0, completeFilm: true))
        XCTAssertEqual(old.plays[0].clock, "Q1 0:00")
        let incomplete = try XCTUnwrap(GameScoringSummary(events: [fieldGoal], home: 2, away: 1,
                                                        finalHome: 3, finalAway: 0, completeFilm: false))
        XCTAssertEqual(incomplete.plays[0].clock, "Q1 0:03 snap")
    }

    func testResultScorerAndRunningScoreAcrossPossessionChangesAndOvertime() throws {
        var fieldGoal = play(1, .fieldGoal, 3, club: 1)
        fieldGoal.carrierID = 11
        var punt = play(17, .punt, 7, club: 2)
        punt.yards = 41
        punt.returnerID = 25
        punt.returnYards = 74
        var catchTD = play(37, .completion, 6, club: 1)
        catchTD.targetID = 12
        catchTD.passerID = 10
        catchTD.detail = "Touchdown. The extra point missed."
        var safety = play(63, .run, 2, club: 2)
        safety.defenderID = 23 // An incidental ID without an official safety attribution.
        var winner = play(108, .fieldGoal, 3, club: 2, quarter: 5)
        winner.offenseID = 2
        winner.carrierID = 20
        var game = GameRecord(homeID: 2, awayID: 1)
        for snap in [fieldGoal, punt, catchTD, safety, winner] { game.append(snap) }
        let summary = try XCTUnwrap(game.scoringSummary)
        XCTAssertEqual(summary.plays.map(\.score), ["3–0", "3–7", "9–7", "9–9", "9–12"])
        XCTAssertEqual(summary.plays.map { $0.change(home: 2) }, ["Opens the scoring", "Takes the lead", "Takes the lead", "Ties the game", "Takes the lead"])
        XCTAssertEqual(summary.plays.last?.scoreChange(home: 2), "9–9 → 9–12")
        XCTAssertEqual(summary.plays.last?.clock, "OT1 0:39 snap")
        XCTAssertEqual(summary.finalLabel, "Final / OT")
        XCTAssertEqual(summary.plays.map(\.scorer), [11, 25, 12, nil, 20])
        XCTAssertEqual(summary.plays.map(\.passer), [nil, nil, 10, nil, nil])
        XCTAssertEqual(summary.plays.map(\.conversion), [nil, "Extra point good", "Extra point missed", nil, nil])
        XCTAssertEqual(summary.plays.map(\.yards), [33, 74, 16, nil, 33])
        XCTAssertEqual(punt.filmClubID, 2)
        XCTAssertFalse(punt.showsOffensiveDown)
        XCTAssertEqual(punt.filmYards, "74 return")
        XCTAssertEqual(fieldGoal.filmYards, "33 kick")
        XCTAssertEqual(summary.plays[2].description(name: { "Player \($0)" }), "Player 12 · 16-yard receiving TD · from Player 10")

        var pick = play(83, .interception, 8, club: 2)
        pick.defenderID = 28
        pick.returnYards = 73
        let defensiveScore = ScoringPlay(pick, club: 2, awayScore: 20, homeScore: 8)
        XCTAssertEqual(defensiveScore.action, .pick)
        XCTAssertEqual(defensiveScore.scorer, 28)
        XCTAssertEqual(defensiveScore.conversion, "Two-point try good")
        XCTAssertEqual(defensiveScore.change(home: 2), "Cuts the deficit")
        XCTAssertEqual(pick.filmYards, "73 return")
        let kickReturn = ScoringPlay(play(92, .kickoff, 6, club: 2), club: 2, awayScore: 12, homeScore: 18)
        XCTAssertNil(kickReturn.scorer)
        XCTAssertNil(kickReturn.yards)
        XCTAssertNil(kickReturn.conversion)
    }

    func testLegacyHighlightsOnlyGiveRunningScoresWhenComplete() throws {
        let first = play(3, .run, 7, club: 1)
        let last = play(20, .fieldGoal, 3, club: 2)
        var entry = FilmEntry(year: 2026, week: 1, fixture: 0, home: 2, away: 1, homePoints: 3, awayPoints: 7, plays: [first])
        XCTAssertNil(entry.recordedScoringSummary)
        let full = try XCTUnwrap(GameScoringSummary(events: [first, last], home: 2, away: 1, finalHome: 3, finalAway: 7, completeFilm: true))
        entry.scoringSummary = full
        let stored = try PropertyListEncoder().encode(entry)
        XCTAssertEqual(try PropertyListDecoder().decode(FilmEntry.self, from: stored).recordedScoringSummary, full)
        let old = FilmEntry(year: 2026, week: 1, fixture: 0, home: 2, away: 1, homePoints: 3, awayPoints: 7, plays: [first, last])
        let legacy = try PropertyListDecoder().decode(FilmEntry.self, from: PropertyListEncoder().encode(old))
        XCTAssertNil(legacy.scoringSummary)
        XCTAssertEqual(legacy.recordedScoringSummary?.plays, full.plays)
        XCTAssertNil(legacy.recordedScoringSummary?.finalQuarter)
        XCTAssertEqual(entry.loadPlayback().summary, full)
        XCTAssertEqual(legacy.loadPlayback().summary, legacy.recordedScoringSummary)
        var unknown = first
        unknown.scoringTeam = nil
        XCTAssertNil(GameScoringSummary(events: [unknown], home: 2, away: 1, finalHome: 0, finalAway: 7, completeFilm: true))
        XCTAssertNil(GameScoringSummary(events: [first, first], home: 2, away: 1, finalHome: 0, finalAway: 14, completeFilm: false))
        let scoreless = GameScoringSummary(events: [], home: 2, away: 1, finalHome: 0, finalAway: 0, completeFilm: false)
        XCTAssertEqual(scoreless?.plays, [])
    }

    func testLiveGameScoringIndexMatchesEveryOfficialScoreAndNamedTouchdown() throws {
        let career = Career(seed: 8873)
        for seed in 1...48 {
            let home = career.clubs[seed % 32], away = career.clubs[(seed + 5) % 32]
            var simulation = try FootballGame(home: home, away: away, seed: UInt64(seed))
            let game = simulation.finish()
            let summary = try XCTUnwrap(game.scoringSummary)
            XCTAssertEqual(summary.plays.map(\.id), game.events.filter { $0.points > 0 }.map(\.id))
            XCTAssertEqual(summary.plays.reduce(0) { $0 + $1.points(for: home.id) }, game.homePoints)
            XCTAssertEqual(summary.plays.reduce(0) { $0 + $1.points(for: away.id) }, game.awayPoints)
            for score in summary.plays {
                let snap = game.events[score.id]
                XCTAssertEqual(score.clubID, snap.filmClubID)
                if score.action == .receiving {
                    let first = snap.film(name: String.init).credits.prefix(2)
                    XCTAssertEqual(first.map(\.label), ["Scorer", "Passer"])
                    XCTAssertEqual(first.map(\.value), [String(try XCTUnwrap(snap.targetID)), String(try XCTUnwrap(snap.passerID))])
                }
            }
        }
    }
}
