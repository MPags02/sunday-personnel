import XCTest
@testable import PersonnelCore

final class OffseasonTests: XCTestCase {
    func testAwardHistoryKeepsBothHonorsAndNeverMatchesByName() {
        var game = Career(seed: 123)
        game.honors = [
            LeagueHonors(year: 2026, mvp: 5, defender: 11, rookie: 5, mvpName: "Alex Grant", defenderName: "Henry Burke", rookieName: "Alex Grant"),
            LeagueHonors(year: 2027, mvp: 20, defender: 5, rookie: -1, mvpName: "Alex Grant", defenderName: "Alex Grant", rookieName: "Unawarded")
        ]
        XCTAssertEqual(game.awardHistory(for: 5), ["2027 · Defender of the year", "2026 · Most valuable player", "2026 · Rookie of the year"])
        XCTAssertEqual(game.awardHistory(for: 20), ["2027 · Most valuable player"])
        XCTAssertTrue(game.awardHistory(for: -1).isEmpty)
    }

    func testUndraftedRookieCanWinAwardOverPriorClassPlayerMakingHisDebut() {
        var game = Career(seed: 123)
        game.year = 2027
        let rookie = game.clubs[0].depth(at: .rb)[0]
        let veteran = game.clubs[1].depth(at: .rb)[0]
        game.draftArchive = [
            rookie.id: Prospect(athlete: rookie, school: "Ridge", collegeSnaps: 100, collegeNote: "", collegeClassYear: 2027),
            veteran.id: Prospect(athlete: veteran, school: "Valley", collegeSnaps: 100, collegeNote: "", draftSlot: 17, collegeClassYear: 2026)
        ]
        var firstLine = PlayerLine(), veteranLine = PlayerLine()
        firstLine.rushYards = 800
        veteranLine.rushYards = 1_400
        game.statistics = [rookie.id: firstLine, veteran.id: veteranLine]
        game.archiveStatistics()
        XCTAssertEqual(game.honors?.last?.rookie, rookie.id)
        XCTAssertEqual(game.honors?.last?.mvp, veteran.id)
    }

    func testPassingOnOpeningBidsStillLetsRivalsSignBeforeTheDraft() throws {
        var manual = Career(seed: 418)
        let user = manual.openings[0]
        try manual.acceptJob(user)
        manual.staffOffice?.secureJob = true
        for _ in 1...22 { try manual.advanceWeek() }
        try manual.openRetention()
        try manual.openFreeAgency()
        let before = manual.clubs[user].players
        let oldSignings = manual.market?.signings ?? [:]
        var automatic = manual
        try manual.resolveMarketRound()
        let deals = (manual.market?.signings ?? [:]).filter { oldSignings[$0.key] != $0.value }
        XCTAssertFalse(deals.isEmpty)
        XCTAssertTrue(deals.allSatisfy { $0.value.club != user })
        XCTAssertEqual(manual.clubs[user].players, before)
        try manual.beginDraft()
        try automatic.beginDraft()
        XCTAssertEqual(automatic, manual)
        XCTAssertEqual(automatic.market?.round, 2)
    }

    func testFilmAssignmentsHaveIndependentEvidenceAndSurviveReload() throws {
        var game = Career(seed: 931)
        let club = game.openings[0]
        try game.acceptJob(club)
        let corner = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .cb })
        let roles = PlayerRole.options(at: .cb)
        let man = roles[0], zone = roles[1]
        let originalZone = corner.scoutingEstimate(observer: club, role: zone)
        let time = try XCTUnwrap(game.draft?.remainingVisits)
        try game.scout(corner.id, method: .film, roleName: man.name)
        let first = try XCTUnwrap(game.draft?.board.first { $0.id == corner.id })
        let manReport = first.scoutingEstimate(observer: club, role: man)
        XCTAssertLessThan(manReport.uncertainty, corner.scoutingEstimate(observer: club, role: man).uncertainty)
        XCTAssertEqual(first.scoutingEstimate(observer: club, role: zone), originalZone)
        XCTAssertThrowsError(try game.scout(corner.id, method: .film, roleName: man.name))
        XCTAssertThrowsError(try game.scout(corner.id, method: .film, roleName: "Pass protector"))
        XCTAssertEqual(game.draft?.remainingVisits, time - 1)
        try game.scout(corner.id, method: .film, roleName: zone.name)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        try disk.save(game)
        let saved = try XCTUnwrap(try disk.load(game.id).draft?.board.first { $0.id == corner.id })
        XCTAssertEqual(saved.visits.map(\.roleName), [man.name, zone.name])
        XCTAssertNotEqual(saved.visits[0].id, saved.visits[1].id)
        XCTAssertNotEqual(saved.visits[0].finding, saved.visits[1].finding)
        XCTAssertEqual(saved.scoutingEstimate(observer: club, role: man), manReport)
        XCTAssertLessThan(saved.scoutingEstimate(observer: club, role: zone).uncertainty, originalZone.uncertainty)
        XCTAssertEqual(game.draft?.remainingVisits, time - 2)
    }

    func testAWithdrawnTagReturnsThePlayerToTheExpiringListAndStaysSpent() throws {
        var game = Career(seed: 731)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.staffOffice?.secureJob = true
        for _ in 1...22 { try game.advanceWeek() }
        try game.openRetention()
        XCTAssertNil(game.withdrawableTag)
        XCTAssertThrowsError(try game.withdrawTag())
        let ledger = try XCTUnwrap(game.market)
        // Any expiring player the tag fits: the check is that the tag comes off, whoever carries it.
        let player = try XCTUnwrap(ledger.expiringPlayers(on: game.clubs[club]).first {
            ledger.tagPrice($0, clubs: game.clubs) <= game.signingRoom(ledger, club: game.clubs[club], signing: $0.position)
        })
        let expiring = try XCTUnwrap(ledger.contracts[player.id])
        let before = ledger.retentionReview(for: game.clubs[club]).players.map(\.id)
        try game.useTag(on: player.id)
        XCTAssertEqual(game.withdrawableTag?.id, player.id)
        XCTAssertFalse(game.market!.retentionReview(for: game.clubs[club]).players.contains { $0.id == player.id })
        let saved = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(saved.withdrawableTag?.id, player.id)
        try game.withdrawTag()
        let after = try XCTUnwrap(game.market)
        XCTAssertEqual(after.contracts[player.id], expiring)
        XCTAssertEqual(after.rights[player.id], club)
        XCTAssertEqual(Set(after.retentionReview(for: game.clubs[club]).players.map(\.id)), Set(before))
        XCTAssertTrue(after.tagged.contains(club))
        XCTAssertNil(after.taggedPlayers?[club])
        XCTAssertNil(game.withdrawableTag)
        XCTAssertNil(game.franchiseTagQuote(for: player))
        XCTAssertThrowsError(try game.useTag(on: player.id))
        try game.openFreeAgency()
        XCTAssertTrue(game.market!.freeAgents.contains { $0.id == player.id })
    }

    func testScoutTimeAndDraftToNextKickoff() throws {
        var game = Career(seed: 731)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.staffOffice?.secureJob = true
        let player = try XCTUnwrap(game.draft?.board.first)
        let initial = player.report(observer: club)
        try game.scout(player.id, method: .film)
        XCTAssertThrowsError(try game.scout(player.id, method: .film))
        let scouted = try XCTUnwrap(game.draft?.board.first)
        let revised = scouted.report(observer: club)
        XCTAssertLessThan(revised.high - revised.low, initial.high - initial.low)
        XCTAssertEqual(scouted.visits.first?.method, .film)
        game.pinProspect(player.id)
        for _ in 1...22 { try game.advanceWeek() }
        let firstYear = game.year
        try game.openRetention()
        if let id = game.market?.rights.sorted(by: { $0.key < $1.key }).first(where: { $0.value == club })?.key,
           let athlete = game.clubs[club].players.first(where: { $0.id == id }),
           let m = game.market, m.tagPrice(athlete, clubs: game.clubs) <= game.signingRoom(m, club: game.clubs[club], signing: athlete.position) {
            try game.useTag(on: id)
            XCTAssertTrue(game.market!.tagged.contains(club))
            XCTAssertEqual(game.market?.contracts[id]?.years, 1)
        }
        try game.openFreeAgency()
        try game.resolveMarketRound()
        let owned = game.availablePicks(club).filter { $0.year == firstYear + 1 }.count
        try game.beginDraft()
        var picked: [Int] = []
        var calls: [Int: ScoutingEstimate] = [:]
        var roles: [Int: String] = [:]
        var takeaways: [Int: String] = [:]
        var undraftedTarget: Prospect?
        while game.market?.phase == .draft {
            let office = try XCTUnwrap(game.draft)
            XCTAssertEqual(office.order[office.cursor].owner, club)
            let candidate = try XCTUnwrap(office.board.first(where: { $0.teamID == nil }))
            picked.append(candidate.id)
            var role = PlayerRole.preferred(at: candidate.athlete.position, in: game.clubs[club].plan)
            if picked.count == 1 {
                role = try XCTUnwrap(PlayerRole.options(at: candidate.athlete.position).first { $0.name != role.name })
                XCTAssertThrowsError(try game.setBoardRole("Unknown role", for: candidate.id))
                try game.setBoardRole(role.name, for: candidate.id)
                XCTAssertEqual(game.draft?.remainingVisits, office.remainingVisits)
            }
            if picked.count == owned {
                var preview = game
                try preview.chooseProspect(candidate.id)
                let undrafted = try XCTUnwrap(preview.undraftedRookies.first)
                let target = undrafted.prospect
                let job = target.evaluationRole(in: game.clubs[club].plan)
                try game.setBoardRole(job.name, for: target.id)
                try game.scout(target.id, method: .workout)
                if !target.pinned { game.pinProspect(target.id) }
                undraftedTarget = game.draft?.board.first { $0.id == target.id }
            }
            roles[candidate.id] = role.name
            takeaways[candidate.id] = candidate.scoutingBrief(for: role, observer: club).takeaway
            calls[candidate.id] = game.prospectEstimate(for: candidate, observer: club, role: role)
            try game.chooseProspect(candidate.id, rationale: "Fits a role we expect to use.", openQuestion: "Can he handle a faster opponent?")
            XCTAssertThrowsError(try game.setBoardRole(nil, for: candidate.id))
        }
        XCTAssertEqual(picked.count, owned)
        XCTAssertEqual(game.draft?.selected.count, 224)
        let target = try XCTUnwrap(undraftedTarget)
        let ratings = target.individualRatings(observer: club)
        let measured = ratings.filter { $0.low != nil }
        XCTAssertFalse(measured.isEmpty)
        var closedFile = target
        closedFile.filedSkillRatings = [club: measured]
        let unsigned = try XCTUnwrap(game.undraftedRookies.first { $0.id == target.id })
        XCTAssertTrue(unsigned.available)
        XCTAssertEqual(unsigned.status, "Free agent")
        XCTAssertEqual(game.collegeFile(for: target.id), closedFile)
        XCTAssertEqual(game.collegeEntry(for: target), "Undrafted · " + target.school)
        XCTAssertThrowsError(try game.scout(target.id, method: .interview))
        XCTAssertThrowsError(try game.setBoardRole(nil, for: target.id))
        game.pinProspect(target.id)
        XCTAssertEqual(game.collegeFile(for: target.id), closedFile)
        try game.completeCampRoster(for: club)
        try game.startNextSeason()
        XCTAssertEqual(game.year, firstYear + 1)
        XCTAssertEqual(game.week, 1)
        let archived = try XCTUnwrap(game.collegeFile(for: target.id))
        XCTAssertNil(archived.draftSlot)
        XCTAssertNil(archived.teamID)
        XCTAssertEqual(archived.collegeClassYear, game.year)
        XCTAssertEqual(archived.originalScoutingNotes, target.originalScoutingNotes)
        XCTAssertEqual(archived.originalSkillRatings(observer: club), measured)
        XCTAssertEqual(archived.individualRatings(observer: club).map(\.low), ratings.map(\.low))
        XCTAssertEqual(archived.individualRatings(observer: club).map(\.high), ratings.map(\.high))
        XCTAssertTrue(game.undraftedRookies.isEmpty)
        XCTAssertNotNil(game.draftArchive?[picked[0]])
        XCTAssertEqual(game.draftArchive?[picked[0]]?.openQuestion, "Can he handle a faster opponent?")
        for id in picked {
            let file = try XCTUnwrap(game.draftArchive?[id])
            XCTAssertEqual(file.selectionProjection?.low, calls[id]?.low)
            XCTAssertEqual(file.selectionProjection?.high, calls[id]?.high)
            XCTAssertEqual(file.selectionProjection?.year, game.year)
            XCTAssertEqual(file.selectionProjection?.role, roles[id])
            XCTAssertEqual(file.selectionProjection?.takeaway, takeaways[id])
            XCTAssertNil(game.rookieWorkload(for: file))
        }
        for team in game.clubs {
            XCTAssertEqual(team.players.count, 53)
            XCTAssertGreaterThanOrEqual(game.market!.capRoom(for: team), 0)
        }
        let signed = game.clubs.flatMap(\.players).map(\.id)
        XCTAssertEqual(Set(signed).count, signed.count)
        XCTAssertTrue(Set(signed).isDisjoint(with: game.market!.freeAgents.map(\.id)))
        try game.advanceWeek()
        XCTAssertEqual(game.week, 2)
        for id in picked {
            let file = try XCTUnwrap(game.draftArchive?[id])
            let snaps = game.statistics[id]?.snaps ?? 0
            XCTAssertTrue(try XCTUnwrap(game.rookieWorkload(for: file)).contains("through Week 1 · \(snaps) snaps"))
        }
    }
}
