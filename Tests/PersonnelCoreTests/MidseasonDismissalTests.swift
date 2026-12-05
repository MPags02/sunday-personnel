import XCTest
@testable import PersonnelCore

/// A rival owner can fire his head coach during a collapsing season and name an interim (#397).
final class MidseasonDismissalTests: XCTestCase {
    private func losingStart(_ career: inout Career, club: Int) {
        for i in career.schedule.indices where career.schedule[i].played && career.schedule[i].week <= 18 && career.schedule[i].includes(club) {
            let home = career.schedule[i].home == club
            career.schedule[i].homeScore = home ? 3 : 24
            career.schedule[i].awayScore = home ? 24 : 3
        }
    }

    func testAnOwnerFiresTheHeadCoachOfACollapsingRivalAndTheInterimKeepsTheScheme() throws {
        var career = Career(seed: 918)
        let user = career.openings[0]
        try career.acceptJob(user)
        while career.week < 7 { try career.advanceWeek() }
        let rival = (user + 5) % career.clubs.count
        let steady = (user + 9) % career.clubs.count
        for id in [user, rival] {
            losingStart(&career, club: id)
            career.staffOffice?.pressure[id] = max(1, career.offices[id].patience - 1)
        }
        career.staffOffice?.pressure[steady] = max(1, career.offices[steady].patience - 1)
        XCTAssertTrue(career.rivalDismissesHeadCoachInSeason(rival))
        XCTAssertFalse(career.rivalDismissesHeadCoachInSeason(user), "The GM's own job keeps its season review.")

        let before = career.random
        let plan = career.clubs[rival].plan
        let former = try XCTUnwrap(career.staffMember(.head, club: rival))
        let userHead = career.staffMember(.head, club: user)?.id
        career.reviewRivalHeadCoachesInSeason()
        XCTAssertEqual(career.random, before, "The interim comes from the club's own stream.")
        let interim = try XCTUnwrap(career.staffMember(.head, club: rival))
        XCTAssertNotEqual(interim.id, former.id)
        XCTAssertEqual(career.staffMember(.head, club: user)?.id, userHead)
        XCTAssertEqual(career.midseasonInterim(at: rival, season: career.year)?.person, interim.id)
        XCTAssertEqual(career.midseasonInterim(at: rival, season: career.year)?.jobTitle, "Acting head coach")
        XCTAssertEqual(career.clubs[rival].plan.offense, plan.offense, "The interim keeps calling what the club runs.")
        XCTAssertEqual(career.clubs[rival].plan.defense, plan.defense)
        XCTAssertTrue(career.staffOffice?.candidates.contains { $0.id == former.id } == true)
        XCTAssertFalse(career.rivalDismissesHeadCoachInSeason(rival), "One change a season.")
        let record = career.seasonRecordForOwner(steady)
        if record.wins * 4 >= record.games { XCTAssertFalse(career.rivalDismissesHeadCoachInSeason(steady)) }

        while !career.seasonEnded { try career.advanceWeek() }
        career.staffOffice?.secureJob = true
        try career.openRetention()
        XCTAssertTrue(career.offices[rival].reason.contains("fired the head coach"), "The job opens at the season review.")
        XCTAssertEqual(career.staffOffice?.pressure[rival], 0)
        // The club hires a head coach, or keeps the interim and names him to the job.
        XCTAssertNotEqual(career.staffOffice?.appointments?.last { $0.club == rival && $0.role == .head }?.acting, true)
    }
}
