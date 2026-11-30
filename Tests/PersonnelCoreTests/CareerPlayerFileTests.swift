import XCTest
@testable import PersonnelCore

final class CareerPlayerFileTests: XCTestCase {
    func testCareerProtectionUsesKnownSetsOnceAcrossTheLiveYearAndTrades() throws {
        var game = Career(seed: 95351)
        let tackle = try XCTUnwrap(game.clubs[0].players.first { $0.position == .ot })
        let receiver = try XCTUnwrap(game.clubs[0].players.first { $0.position == .wr })
        let id = tackle.id
        func blocks(_ total: Int, charged: Int) -> PlayerLine {
            var line = PlayerLine(), film = FilmCounts(), sample = SackProtection()
            for index in 0..<total { sample.record(sack: index < charged) }
            film.passBlocks = total
            film.sackProtection = sample
            line.film = film
            line.snaps = total
            return line
        }
        let first = blocks(20, charged: 1), second = blocks(15, charged: 2)
        var traded = first
        traded.add(second)
        let lastYear = PlayerSeason(year: game.year - 1, club: 1, line: traded, splits: [0: first, 1: second])
        game.playerHistory = [id: [lastYear]]
        game.statistics[id] = blocks(12, charged: 0)
        XCTAssertEqual(game.careerProtectionHeadline(for: tackle), "Career regular season · 3 sacks allowed · 47 charted pass blocks")
        game.playerHistory?[id]?.append(PlayerSeason(year: game.year, club: 1, line: game.statistics[id]!))
        XCTAssertEqual(game.careerProtectionHeadline(for: tackle), "Career regular season · 3 sacks allowed · 47 charted pass blocks")
        XCTAssertNil(game.careerProtectionHeadline(for: receiver))
    }

    func testCareerProtectionSeparatesLegacyUnchartedBlocksAndSpecialTeamsOnlySnaps() throws {
        var game = Career(seed: 95351)
        let guardPlayer = try XCTUnwrap(game.clubs[0].players.first { $0.position == .og })
        let id = guardPlayer.id
        var line = PlayerLine()
        line.snaps = 12
        line.specialSnaps = 12
        game.statistics[id] = line
        XCTAssertNil(game.careerProtectionHeadline(for: guardPlayer))
        line.specialSnaps = 2
        game.playerHistory = [id: [PlayerSeason(year: game.year - 2, club: 0, line: line)]]
        XCTAssertEqual(game.careerProtectionHeadline(for: guardPlayer), "Career regular season · Sacks allowed uncharted")
        var old = FilmCounts()
        old.passBlocks = 7
        line.film = old
        game.playerHistory?[id]?.append(PlayerSeason(year: game.year - 1, club: 0, line: line))
        var sample = SackProtection()
        sample.record(sack: false)
        var current = FilmCounts()
        current.sackProtection = sample
        current.passBlocks = 1
        line.film = current
        game.statistics[id] = line
        XCTAssertEqual(game.careerProtectionHeadline(for: guardPlayer),
                       "Career regular season · 0 sacks allowed · 1 charted pass block · 7 uncharted · Some snaps lack blocking film")
    }
    func testReceivingTightEndComparisonUsesOnlyFiledOutletEvidence() throws {
        var game = Career(seed: 69218)
        try game.acceptJob(game.openings[1])
        var end = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .te })
        let role = "Receiving tight end"
        end.collegeClassYear = 2027
        end.selectionProjection = DraftRoleProjection(year: 2027, low: 68, high: 84, role: role, takeaway: "Can he finish outlet catches?")
        let stored = try PropertyListEncoder().encode(end)
        end = try PropertyListDecoder().decode(Prospect.self, from: stored)
        XCTAssertEqual(game.draftReportHeadline(for: end), ["2027 draft · Receiving tight end", "Can he finish outlet catches?"])
        game.year = 2027
        game.week = 4
        XCTAssertEqual(game.rookieRoleCheck(for: end), "Rookie season through Week 3 · No regular-season snaps")
        var line = PlayerLine()
        line.snaps = 70
        line.targets = 18
        line.catches = 11
        game.statistics[end.id] = line
        XCTAssertEqual(game.rookieRoleCheck(for: end), "Rookie season through Week 3 · Outlet targets uncharted · 11/18 caught on all routes")
        var second = PlayerLine()
        second.snaps = 12
        second.targets = 4
        second.catches = 3
        second.film = FilmCounts()
        second.film?.outletTargets = ReceiverOutletSample(chartedTargets: 4, outlets: 2, catches: 1)
        line.add(second)
        game.statistics[end.id] = line
        XCTAssertEqual(game.rookieRoleCheck(for: end), "Rookie season through Week 3 · 1/2 outlet passes caught in 4 charted targets · 18 other targets uncharted")
        end.selectionProjection?.takeaway = nil
        XCTAssertEqual(game.draftReportHeadline(for: end).first, end.selectionProjection?.summary)
    }

    func testFiledRoleComparedWithChartedWorkForDraftedAndUndraftedPlayers() throws {
        var game = Career(seed: 523965)
        try game.acceptJob(22)
        var runner = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .rb })
        var line = PlayerLine()
        var duties = ProAssignments()
        duties.carries = 20
        line.film = FilmCounts()
        line.film?.assignments = duties
        runner.boardRole = "Zone runner"
        XCTAssertEqual(runner.filedBoardRole, "Our board role · Zone runner")
        XCTAssertEqual(runner.professionalRoleSample(in: line), "Zone runner · 0/20 charted carries in wide zone")
        runner.selectionProjection = DraftRoleProjection(year: 2027, low: 54, high: 68, role: "Zone runner")
        runner.boardRole = "Power runner"
        XCTAssertNil(runner.filedBoardRole)
        line.film?.assignments?.wideZone = 17
        XCTAssertEqual(runner.professionalRoleSample(in: line), "Zone runner · 17/20 charted carries in wide zone")
        line.film?.assignments?.blocks = 2
        XCTAssertNil(runner.professionalRoleSample(in: line))
        line.film = nil
        line.rushes = 20
        XCTAssertNil(runner.professionalRoleSample(in: line))

        var receiver = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .wr })
        receiver.boardRole = "Field stretcher"
        var depth = ReceivingDepth()
        depth.record(airYards: 20, caught: false)
        depth.record(airYards: 19, caught: true)
        line.film = FilmCounts()
        line.film?.receivingDepth = depth
        line.targets = 5
        XCTAssertEqual(receiver.professionalRoleSample(in: line), "Field stretcher · 1/2 charted targets at 20+ air yards")
    }

    func testDirectoryKeepsOrdinaryPlayersAndUnknownLastClub() throws {
        var game = Career(seed: 523965)
        let first = try XCTUnwrap(game.clubs[1].players.first)
        let second = try XCTUnwrap(game.clubs[0].players.first)
        game.retirees = [RetiredPlayer(athlete: first, clubID: 1, year: 2027),
                         RetiredPlayer(athlete: second, clubID: -1, year: 2028)]
        let directory = game.retirementDirectory
        XCTAssertEqual(directory.map(\.id), [second.id, first.id])
        XCTAssertEqual(game.retirementClub(directory[0]), "Club unrecorded")
        XCTAssertEqual(game.retirementClub(directory[1]), game.clubs[1].name)
    }
}
