import XCTest
@testable import PersonnelCore

final class ClubScoutingFileTests: XCTestCase {
    func testASecondOfficeCanEvaluateTheSameProspectAndBothFilesSurviveTheDraft() throws {
        var career = Career(seed: 38370)
        let former = career.openings[0], next = career.openings[1]
        try career.acceptJob(former)
        let starter = try XCTUnwrap(career.draft?.board.first { $0.athlete.position == .wr })
        let role = try XCTUnwrap(starter.collegeAssignments?.first { $0.reps > 0 }?.roleName)
        func prospect(_ career: Career) throws -> Prospect {
            try XCTUnwrap(career.draft?.board.first { $0.id == starter.id })
        }
        try career.setBoardRole(role, for: starter.id)
        career.pinProspect(starter.id)
        try career.scout(starter.id, method: .film, roleName: role)
        let first = try prospect(career)
        career.changeScoutingOffice(to: nil, previous: former)
        career.userClub = nil
        career.openings = [next]
        try career.acceptJob(next)
        let new = try prospect(career)
        XCTAssertEqual(new.publicRank, starter.publicRank)
        XCTAssertEqual(new.collegeAssignments, starter.collegeAssignments)
        XCTAssertFalse(new.pinned)
        XCTAssertNil(new.boardRole)
        XCTAssertTrue(new.visits.isEmpty)
        XCTAssertEqual(new.scoutingEstimate(observer: next), starter.scoutingEstimate(observer: next))
        let assignment = try XCTUnwrap(PlayerRole.options(at: .wr).first { $0.name == role })
        let newScout = career.staffMember(.scouting, club: next)
        XCTAssertEqual(new.rivalDraftGrade(for: assignment, club: next, scout: newScout),
                       starter.rivalDraftGrade(for: assignment, club: next, scout: newScout))
        let oldScout = career.staffMember(.scouting, club: former)
        XCTAssertEqual(new.rivalDraftGrade(for: assignment, club: former, scout: oldScout),
                       first.scoutingEstimate(observer: former, role: assignment).midpoint)
        let otherRole = try XCTUnwrap(PlayerRole.options(at: .wr).first { $0.name != role })
        XCTAssertEqual(new.rivalDraftGrade(for: otherRole, club: former, scout: oldScout),
                       starter.rivalDraftGrade(for: otherRole, club: former, scout: oldScout))
        try career.scout(starter.id, method: .film, roleName: role)
        XCTAssertThrowsError(try career.scout(starter.id, method: .film, roleName: role))
        var picked = try prospect(career)
        XCTAssertEqual(picked.visits.first?.observingClub, next)
        let firstReadings = first.individualRatings(observer: former).filter { $0.low != nil }
        let nextReadings = picked.individualRatings(observer: next).filter { $0.low != nil }
        XCTAssertTrue(nextReadings.contains { $0.twoYearChange != nil })
        let legacy = picked.originalSkillRatings(observer: next)
        XCTAssertEqual(legacy.map(\.low), nextReadings.map(\.low))
        XCTAssertTrue(legacy.allSatisfy { $0.twoYearChange == nil })
        picked.fileSkillRatings(currentClub: next)
        picked.athlete.age += 10
        picked.athlete.skills.hands = 30
        picked.fileSkillRatings(currentClub: next)
        picked.teamID = former
        picked.draftSlot = 1
        picked.selectionRationale = "Our first-round pass catcher."
        picked.openQuestion = "How will he handle press coverage?"
        career.draftArchive = [picked.id: picked]
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        try disk.save(career)
        var reopened = try disk.load(career.id)
        let away = try XCTUnwrap(reopened.collegeFile(for: picked.id))
        XCTAssertEqual(away.visits.map(\.source), picked.visits.map(\.source))
        XCTAssertEqual(away.originalSkillRatings(observer: next), nextReadings)
        XCTAssertTrue(away.originalSkillRatings(observer: former).isEmpty)
        XCTAssertNil(away.selectionRationale)
        XCTAssertNil(away.openQuestion)
        XCTAssertNil(away.otherClubFiles)
        reopened.changeScoutingOffice(to: nil, previous: next)
        reopened.userClub = nil
        reopened.openings = [former]
        try reopened.acceptJob(former)
        let returned = try prospect(reopened)
        XCTAssertTrue(returned.pinned)
        XCTAssertEqual(returned.boardRole, role)
        XCTAssertEqual(returned.visits, first.visits)
        let original = try XCTUnwrap(reopened.collegeFile(for: picked.id))
        XCTAssertEqual(original.visits, first.visits)
        XCTAssertEqual(original.originalSkillRatings(observer: former), firstReadings)
        XCTAssertTrue(original.originalSkillRatings(observer: next).isEmpty)
        XCTAssertEqual(original.selectionRationale, picked.selectionRationale)
        XCTAssertEqual(original.draftSlot, away.draftSlot)
    }

    func testALegacyVisitCanIdentifyItsClubAfterTheGMHasAlreadyMoved() throws {
        var career = Career(seed: 27)
        let old = career.openings[0], new = career.openings[1]
        try career.acceptJob(old)
        let player = try XCTUnwrap(career.draft?.board.first)
        try career.scout(player.id, method: .workout)
        let oldSource = try XCTUnwrap(career.draft?.board.first?.visits.first?.source)
        career.draft?.filesBelongToClubs = nil
        career.draft?.activeScoutingClub = nil
        career.draft?.board[0].workingClub = nil
        career.draft?.board[0].pinned = true
        career.userClub = new
        career.staffOffice?.jobs.append("\(career.year + 1) · Hired by \(career.clubs[new].name).")
        career.restoreScoutingOffice()
        career.restoreScoutingOffice()
        let incoming = try XCTUnwrap(career.draft?.board.first)
        XCTAssertTrue(incoming.visits.isEmpty)
        XCTAssertFalse(incoming.pinned)
        let home = incoming.collegeCopy(for: old, previous: nil)
        XCTAssertTrue(home.pinned)
        XCTAssertEqual(home.visits.map(\.source), [oldSource])
        var uncertain = player
        uncertain.workingClub = nil
        uncertain.boardRole = "Historical assignment"
        uncertain.openScoutingFile(for: new, previous: nil)
        XCTAssertNil(uncertain.boardRole)
        XCTAssertEqual(uncertain.earlierUnverifiedFile?.role, "Historical assignment")
    }
}
