import XCTest
@testable import PersonnelCore

final class SeasonFieldPracticeTests: XCTestCase {
    func testClubPracticeEvidenceStaysLocalAndHistoricReviewsStillDecode() throws {
        var review = DevelopmentReview(club: 3, coach: "Coach", role: "Pass protector", practiceSquad: false,
                                       recovering: false, gain: nil, loss: nil, clubReps: 0)
        let season = PlayerSeason(year: 2027, club: 3, line: PlayerLine())
        let data = try PropertyListEncoder().encode(review)
        let old = try PropertyListDecoder().decode(DevelopmentReview.self, from: data)
        XCTAssertNil(old.fieldPractice)
        XCTAssertTrue(old.evidence(for: season, at: .ot, observer: 3).contains("Evaluation · Practice and meetings"))
        review.fieldPractice = ClubPracticeWeeks(healthy: 0, attached: 4)
        let local = review.evidence(for: season, at: .ot, observer: 3)
        XCTAssertTrue(local.contains("Club field practice · Available 0/4 weeks"))
        XCTAssertTrue(local.contains("Evaluation · Meetings"))
        XCTAssertFalse(review.evidence(for: season, at: .ot, observer: 0).contains { $0.contains("field practice") })
    }

    func testDevelopmentSummaryIsFiguresAndHidesTheCoachingSideFromOtherClubs() {
        var review = DevelopmentReview(club: 3, coach: "Pat Rowe", role: "Pass protector", practiceSquad: false,
                                       recovering: false, gain: nil, loss: nil, clubReps: 0)
        review.mentor = "Al Kerr"
        review.fieldPractice = ClubPracticeWeeks(healthy: 15, attached: 17)
        var line = PlayerLine()
        line.snaps = 640
        line.specialSnaps = 40
        let season = PlayerSeason(year: 2027, club: 3, line: line)
        let own = review.summaryRows(for: season, at: .ot, observer: 3)
        XCTAssertEqual(own.map(\.label), ["Change", "Coach", "Mentor", "Snaps", "Special teams snaps", "Weeks healthy"])
        XCTAssertEqual(own.map(\.value), ["None clear", "Pat Rowe", "Al Kerr", "600", "40", "15 of 17"])
        let rival = review.summaryRows(for: season, at: .ot, observer: 0)
        XCTAssertEqual(rival.map(\.label), ["Snaps", "Special teams snaps"])
        // Rows are short figures, not film sentences.
        XCTAssertTrue((own + rival).allSatisfy { $0.value.count <= 24 && !$0.value.contains("·") })
    }

    func testOnlyVerifiedAttachedClubWeeksContributeAcrossSigningsAndStaffChanges() throws {
        let old = ClubInstruction(club: 0, coach: nil, plan: nil)
        let next = ClubInstruction(club: 1, coach: nil, plan: nil)
        let teaching = PlayerInstruction(terms: [.init(staff: old, weeks: 3), .init(staff: old, weeks: 5),
                                                .init(staff: next, weeks: 4)], earlierWeeks: 0)
        // Six unsigned weeks are outside the 12 weeks under contract.
        let log = TrainingAttendance(year: 2027, observedWeeks: 18, unsignedWeeks: [31: 6],
                                     healthyWeeksByClub: [0: [11: 18, 31: 3], 1: [21: 18, 31: 4]])
        let files = log.completePracticeFiles(for: 2027)
        let sample = try XCTUnwrap(SeasonFieldPractice(player: 31, instruction: teaching, reportingClub: 0, files: files))
        XCTAssertEqual(sample.missedShare, 5.0 / 12, accuracy: 0.000001)
        XCTAssertEqual(sample.atReportingClub, ClubPracticeWeeks(healthy: 3, attached: 8))
        let elsewhere = try XCTUnwrap(SeasonFieldPractice(player: 31, instruction: teaching, reportingClub: 1, files: files))
        XCTAssertEqual(elsewhere.missedShare, sample.missedShare)
        XCTAssertNil(elsewhere.atReportingClub)
        XCTAssertTrue(log.completePracticeFiles(for: 2028).isEmpty)
        var oldSave = log
        oldSave.healthyWeeksByClub = nil
        XCTAssertTrue(oldSave.completePracticeFiles(for: 2027).isEmpty)
        oldSave.healthyWeeksByClub = [0: [11: 11, 31: 3], 1: [21: 18, 31: 4]]
        XCTAssertNil(SeasonFieldPractice(player: 31, instruction: teaching, reportingClub: 0, files: oldSave.completePracticeFiles(for: 2027)))
        let inherited = PlayerInstruction(terms: teaching.terms, earlierWeeks: 7)
        XCTAssertNil(SeasonFieldPractice(player: 31, instruction: inherited, reportingClub: 0, files: files))
        oldSave = log
        oldSave.observedWeeks = 11
        XCTAssertTrue(oldSave.completePracticeFiles(for: 2027).isEmpty)
    }

    func testLostDrillsLeaveRecordedGameWorkMeetingWorkAndExistingRehabIndependent() throws {
        let game = Career(seed: 95173)
        let club = game.clubs[0]
        let staff = ClubInstruction(club: 0, coach: nil, plan: club.plan)
        let teaching = PlayerInstruction(terms: [.init(staff: staff, weeks: 18)], earlierWeeks: 0)
        for position in [Position.qb, .rb, .wr, .ot, .cb, .k] {
            var player = try XCTUnwrap(club.depth(at: position).first)
            player.age = 24
            player.skills = Skills(power: 72, speed: 72, technique: 72, awareness: 72, hands: 72, stamina: 72)
            player.ceiling = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 99, stamina: 99)
            let sample = try XCTUnwrap(SeasonFieldPractice(player: player.id, instruction: teaching, reportingClub: 0,
                                                          files: [0: [player.id: 3]]))
            func spring(_ samples: SeasonFieldPractice?, used: Bool, rehab: Bool = false, away: Double = 0) -> Athlete {
                var copy = player, rng = RandomSource(seed: 83)
                var line = PlayerLine()
                line.snaps = used ? 720 : 0
                line.specialSnaps = position == .k ? line.snaps : 0
                line.rushes = used && position == .rb ? 135 : 0
                line.attempts = used && position == .qb ? 140 : 0
                line.targets = used && position == .wr ? 65 : 0
                DevelopmentWork.train(&copy, season: line, local: line, plan: club.plan, coach: nil, instruction: teaching,
                                      shareAway: away, recovering: rehab, fieldPractice: samples, random: &rng)
                return copy
            }
            let sparse = spring(sample, used: false), sparseControl = spring(nil, used: false)
            let played = spring(sample, used: true), playedControl = spring(nil, used: true)
            XCTAssertLessThan(sparse.skills.technique, sparseControl.skills.technique)
            XCTAssertEqual(playedControl.skills.technique - played.skills.technique,
                           sparseControl.skills.technique - sparse.skills.technique, accuracy: 0.000001)
            XCTAssertEqual(sparse.skills.awareness, sparseControl.skills.awareness)
            XCTAssertEqual(played.skills.awareness, playedControl.skills.awareness)
            XCTAssertEqual(played.style, playedControl.style)
            XCTAssertEqual(spring(sample, used: true, rehab: true), spring(nil, used: true, rehab: true))
            XCTAssertEqual(spring(sample, used: true, away: 1), spring(nil, used: true, away: 1))
            let part = spring(sample, used: true, away: 0.5), partControl = spring(nil, used: true, away: 0.5)
            XCTAssertEqual(partControl.skills.technique - part.skills.technique,
                           (playedControl.skills.technique - played.skills.technique) / 2, accuracy: 0.000001)
        }
    }
}
