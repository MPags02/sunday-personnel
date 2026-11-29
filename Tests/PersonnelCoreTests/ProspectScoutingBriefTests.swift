import XCTest
@testable import PersonnelCore

final class ProspectScoutingBriefTests: XCTestCase {
    func testWorkoutTakeawaysShowTheFiledDrillRegardlessOfBoardRole() throws {
        var career = Career(seed: 76314)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        for position: Position in [.qb, .og, .k, .p] {
            let prospect = try XCTUnwrap(career.draft?.board.first { $0.athlete.position == position })
            var trial = career
            try trial.scout(prospect.id, method: .workout)
            let workedOut = try XCTUnwrap(trial.draft?.board.first { $0.id == prospect.id })
            let visit = try XCTUnwrap(workedOut.visits.last)
            let ratings = workedOut.individualRatings(observer: club)
            if position == .k { XCTAssertTrue(visit.finding.contains("field goals")) }
            if position == .p { XCTAssertTrue(visit.finding.contains("punts")) }
            for role in PlayerRole.options(at: position) {
                let brief = workedOut.scoutingBrief(for: role, observer: club)
                XCTAssertEqual(brief.takeaway, "Workout · " + visit.finding)
                XCTAssertTrue(brief.source.contains(visit.source))
                let measuredRanges = ratings.compactMap { rating -> String? in
                    guard let skill = PersonnelSkill(rawValue: rating.id), skill.workoutWeight > 0, role.contribution(of: skill) > 0,
                          let low = rating.low, let high = rating.high else { return nil }
                    return "\(rating.label.lowercased()) \(low)–\(high)"
                }
                for projection in [brief.strength, brief.concern].compactMap({ $0 }) {
                    XCTAssertTrue(measuredRanges.contains(where: { projection.hasSuffix($0) }), projection)
                }
            }
        }
    }

    func testInterviewTakeawaySurvivesRoleChangesUntilRoleFilmIsStudied() throws {
        var game = Career(seed: 41936)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        var seen = Set<String>()
        for prospect in try XCTUnwrap(game.draft).board {
            guard [.ot, .wr, .lb].contains(prospect.athlete.position) else { continue }
            var visitGame = game
            try visitGame.scout(prospect.id, method: .interview)
            let interviewed = try XCTUnwrap(visitGame.draft?.board.first { $0.id == prospect.id })
            let meeting = try XCTUnwrap(interviewed.visits.first)
            let finding = try XCTUnwrap(ScoutInterviewResponse(rawValue: meeting.finding))
            for role in PlayerRole.options(at: prospect.athlete.position) {
                let brief = interviewed.scoutingBrief(for: role, observer: club)
                XCTAssertEqual(brief.takeaway, finding.takeaway)
                XCTAssertTrue(brief.source.contains(meeting.source))
                XCTAssertTrue(brief.source.contains(meeting.dateLabel))
            }
            seen.insert(finding.takeaway)
            if seen.count == 2 { break }
        }
        XCTAssertEqual(seen.count, 2)
    }

    func testRoleBriefUsesOnlyFiledRoleEvidenceAcrossPositions() throws {
        var career = Career(seed: 11)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        let board = try XCTUnwrap(career.draft).board
        var seen = Set<Position>()
        var foundMixed = false, foundPassSet = false, foundRiskyTackle = false
        for prospect in board {
            for role in PlayerRole.options(at: prospect.athlete.position) {
                let unstudied = prospect.scoutingBrief(for: role, observer: club)
                XCTAssertEqual(unstudied.takeaway, "No film study yet.")
                XCTAssertNil(unstudied.strength)
                XCTAssertNil(unstudied.concern)
                XCTAssertTrue(unstudied.question?.hasPrefix("Can he ") == true)
                XCTAssertTrue(unstudied.source.contains(prospect.school))
                guard let file = prospect.assignment(for: role), file.reps > 0 else { continue }
                var game = career
                try game.scout(prospect.id, method: .film, roleName: role.name)
                let scouted = try XCTUnwrap(game.draft?.board.first { $0.id == prospect.id })
                let brief = scouted.scoutingBrief(for: role, observer: club)
                let visit = try XCTUnwrap(scouted.visits.first)
                XCTAssertTrue(brief.source.contains(visit.source) && brief.source.contains(visit.dateLabel))
                XCTAssertFalse(brief.takeaway.contains(where: { $0.isNumber }))
                XCTAssertLessThanOrEqual(brief.takeaway.count, 85)
                XCTAssertLessThanOrEqual(brief.takeaway.filter { $0 == "." }.count, 2)
                if (file.linebackerRuns?.contacts ?? file.reps) < 8 {
                    XCTAssertTrue(brief.takeaway.hasPrefix("Can he ") && brief.takeaway.hasSuffix("?"))
                }
                if let alternate = PlayerRole.options(at: prospect.athlete.position).first(where: { $0.name != role.name }) {
                    let other = scouted.scoutingBrief(for: alternate, observer: club)
                    XCTAssertNil(other.strength)
                    XCTAssertNil(other.concern)
                    XCTAssertTrue(other.source.contains(prospect.school))
                }
                if let strength = brief.strength, let concern = brief.concern, [.wr, .lb].contains(prospect.athlete.position), !foundMixed {
                    print("Mixed scouting brief · \(prospect.athlete.name) · \(brief.takeaway) · \(role.name) · \(strength) · \(concern) · \(brief.source)")
                    foundMixed = true
                }
                if role.name == "Pass protector" {
                    XCTAssertEqual(brief.question, "How often did a lost set lead to a sack?")
                    if prospect.athlete.position == .ot, let strength = brief.strength, !foundPassSet {
                        XCTAssertTrue(strength.hasPrefix("Projects to ") && strength.contains("unassisted pass sets") && !strength.contains("sacks allowed"))
                        print("Tackle strength · \(prospect.athlete.name) · \(brief.takeaway) · \(strength) · \(brief.source)")
                        foundPassSet = true
                    }
                    if prospect.athlete.position == .ot, let concern = brief.concern, !foundRiskyTackle {
                        XCTAssertTrue(concern.hasPrefix("May struggle to ") && concern.contains("unassisted pass sets"))
                        print("Tackle concern · \(prospect.athlete.name) · \(brief.takeaway) · \(concern) · \(brief.source)")
                        foundRiskyTackle = true
                    }
                }
                seen.insert(prospect.athlete.position)
            }
            if seen == Set(Position.allCases) && foundMixed && foundPassSet && foundRiskyTackle { break }
        }
        XCTAssertEqual(seen, Set(Position.allCases))
        XCTAssertTrue(foundMixed && foundPassSet && foundRiskyTackle)
    }
}
