import XCTest
@testable import PersonnelCore

final class FreeAgentTraitCallTests: XCTestCase {
    private func league() throws -> (Career, Athlete, Int) {
        var game = Career(seed: 192_001)
        let user = game.openings[0]
        try game.acceptJob(user)
        let rival = game.clubs.map(\.id).first { $0 != user }!
        let receiver = try XCTUnwrap(game.clubs[rival].depth(at: .wr).first)
        game.market?.lastSeason = [:]
        return (game, receiver, user)
    }

    private func receivingLine(firstReads: Int, catchable: Int, catches: Int) -> PlayerLine {
        var line = PlayerLine()
        line.snaps = 600
        line.targets = catchable + 5
        line.catches = catches
        var film = FilmCounts()
        film.firstReads = firstReads
        film.catchableTargets = catchable
        line.film = film
        return line
    }

    func testTheStrengthIsTheClubsBestReadAmongWellFilmedSkillsAndTheQuestionIsTheLeastFilmed() throws {
        var (game, receiver, user) = try league()
        game.statistics[receiver.id] = receivingLine(firstReads: 120, catchable: 9, catches: 55)
        let call = game.freeAgentTraitCall(for: receiver, observer: user)
        // Catching has only nine catchable throws, so it is the open question and never the named strength.
        XCTAssertEqual(call.question, .init(label: "Catching", count: 9, unit: "catchable throws"))
        let read = game.staffSkills(of: receiver, for: user)
        let candidates: [(String, Double)] = [("Speed", read.speed), ("Route running", read.technique),
                                              ("Coverage reads", read.awareness), ("Strength", read.power)]
        let best = try XCTUnwrap(candidates.max { $0.1 < $1.1 })
        XCTAssertEqual(call.strength?.label, best.0)
        XCTAssertNotEqual(call.strength?.label, "Catching")
        XCTAssertEqual(call.lines.count, 2)
        XCTAssertTrue(call.lines[0].hasPrefix("Strongest observed trait · \(best.0) · "))
        XCTAssertEqual(call.lines[1], "Biggest open question · Catching · 9 catchable throws")
    }

    func testTheStrengthFollowsTheObservingClubsReadNotTheTrueRatings() throws {
        var (game, receiver, _) = try league()
        // Equal true skills: only a club's read can separate them.
        var even = receiver
        even.skills.speed = 75; even.skills.technique = 75; even.skills.awareness = 75; even.skills.power = 75
        let rival = try XCTUnwrap(game.clubs.firstIndex { $0.players.contains { $0.id == receiver.id } })
        let slot = try XCTUnwrap(game.clubs[rival].players.firstIndex { $0.id == receiver.id })
        game.clubs[rival].players[slot] = even
        game.statistics[receiver.id] = receivingLine(firstReads: 120, catchable: 9, catches: 55)
        let labels: [(String, KeyPath<Skills, Double>)] = [("Strength", \.power), ("Speed", \.speed),
                                                           ("Route running", \.technique), ("Coverage reads", \.awareness)]
        var checked = 0
        for observer in game.clubs.map(\.id) where observer != rival {
            let read = game.staffSkills(of: even, for: observer)
            let best = try XCTUnwrap(labels.max { read[keyPath: $0.1] < read[keyPath: $1.1] })
            XCTAssertEqual(game.freeAgentTraitCall(for: even, observer: observer).strength?.label, best.0)
            if best.0 != "Strength" { checked += 1 }
        }
        // With all four true skills tied, a true-rating pick would always name the first one.
        XCTAssertGreaterThan(checked, 0)
    }

    func testThisSeasonAndLastSeasonFilmAddUp() throws {
        var (game, receiver, user) = try league()
        game.statistics[receiver.id] = receivingLine(firstReads: 30, catchable: 20, catches: 10)
        game.market?.lastSeason[receiver.id] = receivingLine(firstReads: 30, catchable: 25, catches: 12)
        let call = game.freeAgentTraitCall(for: receiver, observer: user)
        XCTAssertEqual(call.question, .init(label: "Strength", count: 22, unit: "catches"))
        XCTAssertNotNil(call.strength)
        XCTAssertNotEqual(call.strength?.label, "Strength")
    }

    func testFilmFiledBeforeChartsExistedNamesNoStrength() throws {
        var (game, receiver, user) = try league()
        var older = PlayerLine()
        older.snaps = 700
        older.targets = 80
        older.catches = 30
        game.statistics[receiver.id] = older
        let call = game.freeAgentTraitCall(for: receiver, observer: user)
        XCTAssertNil(call.strength)
        XCTAssertEqual(call.lines.first, "Strongest observed trait · Not enough recent film to name one")
        XCTAssertEqual(call.question?.count, 0)
        XCTAssertTrue(try XCTUnwrap(call.lines.last).hasSuffix("not tested on recent film"))
    }

    func testEachPositionNamesOnlyItsOwnReportSkills() throws {
        let (game, _, user) = try league()
        for position in Position.allCases {
            guard let player = game.clubs.flatMap(\.players).first(where: { $0.position == position }) else { continue }
            let call = game.freeAgentTraitCall(for: player, observer: user)
            let labels = Set(PersonnelSkill.report(at: position).map(\.1)).subtracting(["Stamina"])
            for sample in [call.strength, call.question].compactMap({ $0 }) {
                XCTAssertTrue(labels.contains(sample.label), "\(position) \(sample.label)")
            }
        }
    }
}
