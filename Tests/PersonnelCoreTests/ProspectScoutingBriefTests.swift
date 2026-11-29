import XCTest
@testable import PersonnelCore

final class ProspectScoutingBriefTests: XCTestCase {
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
