import XCTest
@testable import PersonnelCore

final class MedicalHistoryTests: XCTestCase {
    func testSingleGameExitFilesTheNextActualAssignmentWithoutAContractPenalty() throws {
        var career = Career(seed: 31741)
        let club = career.openings[0], opponent = (club + 1) % 32
        try career.acceptJob(club)
        let tightEnds = career.clubs[club].depth(at: .te)
        let starter = tightEnds[0], backup = tightEnds[1]
        let before = career.evaluation(of: starter, for: club)
        var event = PlayEvent(id: 4, quarter: 1, seconds: 747, offenseID: club, down: 1,
                              toGo: 10, spot: 40, kind: .run, yards: 4)
        event.injuredID = starter.id
        event.recoveryWeeks = 0
        event.personnel = .init(twoTightEnds: true, nickel: false)
        event.offensiveUnit = Array(0..<10) + [starter.id]
        var peer = event
        peer.id = 5
        peer.injuredID = nil
        peer.offensiveUnit[10] = backup.id
        var game = GameRecord(homeID: club, awayID: opponent)
        game.events = [event, peer]
        career.recordInjury(event, home: club, away: opponent, preseason: false, game: game)
        let file = try XCTUnwrap(career.injuriesByPlayer?[starter.id]?.last)
        XCTAssertEqual(file.exit?.next?.id, backup.id)
        XCTAssertNil(file.followUp)
        XCTAssertEqual(career.medicalHistory(for: starter.id).last?.components(separatedBy: "\n").suffix(2),
                       ["Exit play · Q1 12:27 · Out for this game only", "Next at TE · " + backup.name])
        // A single long absence plus a one-game exit still counts as just one multiweek absence.
        let older = InjuryRecord(year: career.year, week: 1, club: club, expectedWeeks: 10, preseason: false)
        career.injuriesByPlayer = [starter.id: [older]]
        let withLongAbsence = career.evaluation(of: starter, for: club)
        career.injuriesByPlayer?[starter.id]?.append(file)
        XCTAssertEqual(career.evaluation(of: starter, for: club), withLongAbsence)
        career.injuriesByPlayer = [starter.id: [file]]
        XCTAssertEqual(career.evaluation(of: starter, for: club), before)
        let saved = try PropertyListEncoder().encode(career)
        let reopened = try PropertyListDecoder().decode(Career.self, from: saved)
        XCTAssertEqual(reopened.medicalHistory(for: starter.id), career.medicalHistory(for: starter.id))
        XCTAssertTrue(reopened.hasMedicalHistory(for: starter.id))
        XCTAssertFalse(reopened.hasMedicalHistory(for: backup.id))

        // The offense replaces the second tight end with a wideout on the next snap.
        // A later heavy set is not evidence of an immediate replacement.
        var otherPackage = peer
        otherPackage.personnel = .init(twoTightEnds: false, nickel: false)
        game.events = [event, otherPackage, peer]
        career.recordInjury(event, home: club, away: opponent, preseason: true, game: game)
        let camp = try XCTUnwrap(career.injuriesByPlayer?[starter.id]?.last)
        XCTAssertTrue(camp.preseason)
        XCTAssertNil(camp.exit?.next)
        var uncharted = peer
        uncharted.personnel = nil
        game.events = [event, uncharted, peer]
        career.recordInjury(event, home: club, away: opponent, preseason: false, game: game)
        XCTAssertNil(career.injuriesByPlayer?[starter.id]?.last?.exit?.next)
    }

    func testInjuredPunterFilesTheNextKickFromHisClubAndNoImaginaryFinalSnap() throws {
        var career = Career(seed: 1306)
        let kickers = career.clubs[0].depth(at: .k), punters = career.clubs[0].depth(at: .p)
        let punter = punters[0], emergency = kickers[0]
        var event = PlayEvent(id: 12, quarter: 5, seconds: 370, offenseID: 0, down: 4,
                              toGo: 8, spot: 30, kind: .punt, yards: 45)
        event.carrierID = punter.id
        event.injuredID = punter.id
        event.recoveryWeeks = 1
        var opposingPunt = event
        opposingPunt.id = 13
        opposingPunt.offenseID = 1
        opposingPunt.carrierID = career.clubs[1].depth(at: .p)[0].id
        var replacement = event
        replacement.id = 14
        replacement.injuredID = nil
        replacement.carrierID = emergency.id
        var game = GameRecord(homeID: 0, awayID: 1)
        game.events = [event, opposingPunt, replacement]
        career.recordInjury(event, home: 0, away: 1, preseason: false, game: game)
        let file = try XCTUnwrap(career.injuriesByPlayer?[punter.id]?.last)
        XCTAssertEqual(file.exit?.clock, "OT1 6:10")
        XCTAssertEqual(file.exit?.next, .init(job: "punter", id: emergency.id, name: emergency.name))
        XCTAssertNotNil(file.followUp)
        game.events = [event, opposingPunt]
        career.recordInjury(event, home: 0, away: 1, preseason: false, game: game)
        XCTAssertNil(career.injuriesByPlayer?[punter.id]?.last?.exit?.next)
    }

    func testLateReviewClearsEarlyOnTimeOrLateWithoutChangingTheInitialEstimate() throws {
        let team = Career(seed: 19).clubs[0]
        for adjustment in -1...1 {
            var player = team.depth(at: .qb)[0]
            player.weeksOut = 4
            let follow = MedicalFollowUp(position: .qb, otherStarters: [], adjustment: adjustment)
            var reports: [Int: [InjuryRecord]]? = [player.id: [.init(year: 2026, week: 3, club: 0, expectedWeeks: 4, preseason: false, followUp: follow)]]
            for elapsed in 1...(4 + adjustment) {
                XCTAssertGreaterThan(player.weeksOut, 0)
                InjuryRecord.recover(&player, weeks: 1, date: "After 2026 Week \(3 + elapsed)", reports: &reports)
                if elapsed == 1 { XCTAssertEqual(player.weeksOut, 3) }
            }
            XCTAssertEqual(player.weeksOut, 0)
            let record = try XCTUnwrap(reports?[player.id]?.last)
            XCTAssertEqual(record.expectedWeeks, 4)
            XCTAssertEqual(record.followUp?.elapsed, 4 + adjustment)
            XCTAssertEqual(record.followUp?.clearance, "After 2026 Week \(7 + adjustment)")
            InjuryRecord.recover(&player, weeks: 1, date: "Later", reports: &reports)
            XCTAssertEqual(reports?[player.id]?.last, record)
        }
    }

    func testOpeningDayRecoversOnlyTheUnplayedCampWeeksOnAndOffRoster() throws {
        var base = Career(seed: 71)
        let user = base.openings[0]
        try base.acceptJob(user)
        base.market?.phase = .camp
        base.history = [SeasonFinish(year: base.year, champion: 1, runnerUp: 2,
                                     standings: Standings.table(base.schedule))]
        let starter = base.clubs[user].players[0]
        base.clubs[user].players[0].weeksOut = 4
        var reserve = try XCTUnwrap(base.market?.freeAgents.removeFirst())
        reserve.weeksOut = 2
        base.market?.reserves = ReserveLists()
        base.market?.reserves?.injured[user] = [reserve]
        let follow = MedicalFollowUp(position: reserve.position, otherStarters: [], adjustment: 0)
        base.injuriesByPlayer = [reserve.id: [.init(year: base.year + 1, week: 1, club: user, expectedWeeks: 2,
                                                   preseason: true, followUp: follow)]]
        try base.completeCampRoster(for: user)
        for played in 0...3 {
            var career = base
            career.campGamesPlayed = played
            try career.startNextSeason()
            let active = try XCTUnwrap(career.clubs[user].players.first { $0.id == starter.id })
            XCTAssertEqual(active.weeksOut, 4 - (3 - played))
            let injured = try XCTUnwrap(career.market?.reserves?.injured[user]?.first)
            XCTAssertEqual(injured.weeksOut, max(0, 2 - (3 - played)))
            let check = try XCTUnwrap(career.injuriesByPlayer?[reserve.id]?.last?.followUp)
            let expectedDate = played <= 1 ? "After \(career.year) Preseason \(played + 2)" : nil
            XCTAssertEqual(check.clearance, expectedDate)
            XCTAssertEqual(check.games, 0)
        }
    }

    func testReserveCoverUsesActualSnapsAndTheGMCanKeepTheNewStarter() throws {
        var career = Career(seed: 448)
        let club = career.openings[2]
        try career.acceptJob(club)
        let qbs = career.clubs[club].depth(at: .qb)
        let starter = qbs[0], backup = qbs[1]
        let gameWeek = try XCTUnwrap(career.schedule.first { $0.week == 1 && $0.includes(club) })
        var incident = PlayEvent(id: 1, quarter: 3, seconds: 30, offenseID: club, down: 1, toGo: 10, spot: 40, kind: .sack, yards: -5)
        incident.injuredID = starter.id
        incident.recoveryWeeks = 2
        career.recordInjury(incident, home: gameWeek.home, away: gameWeek.away, preseason: false)
        career.updateAvailability([starter.id: 2])
        try career.placeOnIR(starter.id)
        try career.advanceWeek()
        let file = try XCTUnwrap(career.injuriesByPlayer?[starter.id]?.first?.followUp)
        let line = try XCTUnwrap(career.latestGame?.players[backup.id])
        XCTAssertGreaterThan(line.attempts, 0)
        XCTAssertEqual(file.games, 1)
        XCTAssertEqual(file.chartedCover?[backup.id]?.snaps, line.snaps - (line.specialSnaps ?? 0))
        XCTAssertNil(file.clearance)
        try career.advanceWeek()
        let saved = try PropertyListEncoder().encode(career)
        career = try PropertyListDecoder().decode(Career.self, from: saved)
        XCTAssertTrue(career.market?.reserves?.injured[club]?.contains { $0.id == starter.id && $0.weeksOut == 0 } == true)
        career.completeIRWaitingPeriod(for: club)
        try career.activateReserve(starter.id)
        career.clubs[club].move(backup.id, to: 0)
        XCTAssertEqual(career.clubs[club].depth(at: .qb).first?.id, backup.id)
        let first = try XCTUnwrap(career.injuriesByPlayer?[starter.id]?.first)
        XCTAssertEqual(first.followUp?.clearance, "After \(career.year) Week 2")
        XCTAssertTrue(career.medicalHistory(for: starter.id)[0].contains(backup.name))

        // Stage a new injury with the promoted quarterback available. He may have been hurt in week two.
        let promoted = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == backup.id })
        career.clubs[club].players[promoted].weeksOut = 0
        incident.recoveryWeeks = 1
        career.recordInjury(incident, home: gameWeek.home, away: gameWeek.away, preseason: false)
        XCTAssertEqual(career.injuriesByPlayer?[starter.id]?.first, first)
        XCTAssertEqual(career.medicalHistory(for: starter.id).count, 2)
        XCTAssertNil(career.injuriesByPlayer?[starter.id]?.last?.followUp?.otherStarters)
    }

    func testAMoveCountsTheNewClubsGamesAndKeepsTheOriginalCoverSeparate() throws {
        var career = Career(seed: 208)
        let former = 2, current = 6, opponent = 9
        let index = try XCTUnwrap(career.clubs[former].players.firstIndex { $0.position == .c })
        var player = career.clubs[former].players.remove(at: index)
        player.weeksOut = 3
        career.clubs[current].players.append(player)
        var file = MedicalFollowUp(position: .c, otherStarters: [], adjustment: 0)
        file.games = 18
        file.chartedCover = [70: .init(name: "Prior cover", snaps: 414)]
        career.injuriesByPlayer = [player.id: [.init(year: 2026, week: 1, club: former, expectedWeeks: 54,
                                                   preseason: false, followUp: file)]]
        let book = GameRecord(homeID: current, awayID: former)
        career.observeMedicalAbsences(in: book)
        career.observeMedicalAbsences(in: GameRecord(homeID: former, awayID: opponent))
        let saved = try PropertyListEncoder().encode(career)
        career = try PropertyListDecoder().decode(Career.self, from: saved)
        career.observeMedicalAbsences(in: book)
        let report = try XCTUnwrap(career.injuriesByPlayer?[player.id]?.first?.followUp)
        XCTAssertEqual(report.games, 20)
        XCTAssertEqual(report.missedAfterMove, [current: 2])
        XCTAssertEqual(report.chartedCover, file.chartedCover)
        let label = try XCTUnwrap(career.medicalHistory(for: player.id).first)
        XCTAssertTrue(label.contains("Recorded games missed · 20 · \(career.clubs[former].name) 18 · \(career.clubs[current].name) 2"))
    }

    func testRetirementClosesAnOpenMedicalFileWithoutInventingClearance() throws {
        var career = Career(seed: 94)
        let team = career.clubs[0], player = team.players[0]
        var record = MedicalFollowUp(position: player.position, otherStarters: nil, adjustment: 1)
        record.reviewed = true
        record.games = 17
        func injury(_ year: Int, _ follow: MedicalFollowUp?) -> InjuryRecord {
            .init(year: year, week: 2, club: team.id, expectedWeeks: 52, preseason: true, followUp: follow)
        }
        var cleared = record
        cleared.clearance = "After 2027 Week 8"
        career.injuriesByPlayer = [player.id: [injury(2026, nil), injury(2027, cleared), injury(2028, record)]]
        XCTAssertTrue(try XCTUnwrap(career.medicalHistory(for: player.id).first).contains("clearance pushed back"))
        career.retirees = [RetiredPlayer(athlete: player, clubID: team.id, year: 2028)]
        let file = career.medicalHistory(for: player.id)
        XCTAssertEqual(file.count, 3)
        XCTAssertTrue(file[0].contains("Retired after 2028 · clearance unrecorded"))
        XCTAssertTrue(file[0].contains("17 competitive games missed"))
        XCTAssertTrue(file[1].contains("Cleared · After 2027 Week 8"))
        XCTAssertTrue(file[2].contains("Clearance date unrecorded"))
    }

    func testSpringClearanceAndUnobservedOlderRecords() throws {
        var career = Career(seed: 90)
        let club = career.openings[0]
        try career.acceptJob(club)
        let id = career.clubs[club].depth(at: .wr)[0].id
        let index = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == id })
        career.clubs[club].players[index].weeksOut = 3
        let follow = MedicalFollowUp(position: .wr, otherStarters: [], adjustment: 1)
        let old = try JSONDecoder().decode(InjuryRecord.self, from: Data(#"{"year":2025,"week":6,"club":0,"expectedWeeks":2,"preseason":false}"#.utf8))
        career.injuriesByPlayer = [id: [old, .init(year: career.year, week: 22, club: club, expectedWeeks: 3, preseason: false, followUp: follow)]]
        career.week = 23
        career.market?.phase = .review
        try career.openRetention()
        XCTAssertEqual(career.injuriesByPlayer?[id]?.last?.followUp?.clearance, "Spring \(career.year + 1) · before retention")
        XCTAssertEqual(career.injuriesByPlayer?[id]?.last?.followUp?.elapsed, 4)
        XCTAssertTrue(career.medicalHistory(for: id)[1].contains("Clearance date unrecorded"))
    }

    func testFilmAndMedicalCountTheJobOnEachPlayAlongsideAnOlderUnchartedReport() throws {
        var career = Career(seed: 11)
        let club = career.openings[2], opponent = (club + 1) % 32
        try career.acceptJob(club)
        let centers = career.clubs[club].depth(at: .c), guards = career.clubs[club].depth(at: .og)
        let absent = centers[0], relief = centers[1], swingGuard = guards[2]
        let index = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == absent.id })
        career.clubs[club].players[index].weeksOut = 4
        var follow = MedicalFollowUp(position: .c, otherStarters: [], adjustment: 0)
        follow.cover[relief.id] = .init(name: relief.name, snaps: 20)
        career.injuriesByPlayer = [absent.id: [.init(year: career.year, week: 2, club: club, expectedWeeks: 4,
                                                     preseason: false, followUp: follow)]]
        var offense = try AvailableRoster(career.clubs[club])
        let defense = try AvailableRoster(career.clubs[opponent])
        func play(_ id: Int, nickel: Bool, heavy: Bool, wear: [Int: Double]) -> PlayEvent {
            let group = Formation(attackers: offense, defenders: defense, nickel: nickel, heavy: heavy,
                                  targetDraw: 0.2, leftEdge: true, offensiveWear: wear, defensiveWear: [:])
            var event = PlayEvent(id: id, quarter: 1, seconds: 500, offenseID: club, down: 1, toGo: 10, spot: 25, kind: .run, yards: 1)
            event.offensiveUnit = group.offense.map(\.id)
            event.defensiveUnit = group.defense.map(\.id)
            event.personnel = group.personnel
            return event
        }
        let normal = play(1, nickel: true, heavy: false, wear: [guards[0].id: 1])
        XCTAssertTrue([3, 5].contains { normal.offensiveUnit[$0] == swingGuard.id })
        XCTAssertEqual(normal.offensiveUnit[4], relief.id)
        XCTAssertEqual(normal.personnel?.offenseSlots[10], .wr)
        XCTAssertEqual(normal.personnel?.defenseSlots[6], .cb)
        XCTAssertTrue(offense.withdraw(relief))
        let emergency = play(2, nickel: false, heavy: true, wear: [:])
        XCTAssertEqual(emergency.offensiveUnit[4], swingGuard.id)
        XCTAssertEqual(emergency.personnel?.offenseSlots[10], .te)
        XCTAssertEqual(emergency.personnel?.defenseSlots[6], .lb)
        let names = career.filmNameLookup()
        XCTAssertFalse(normal.film(name: names).chart.contains { $0.label == "Emergency cover" })
        XCTAssertEqual(emergency.film(name: names).chart.first { $0.label == "Emergency cover" }?.value, "\(swingGuard.name) at C")

        var book = GameRecord(homeID: club, awayID: opponent)
        book.append(normal)
        book.append(emergency)
        career.observeMedicalAbsences(in: book)
        let reopened = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(career))
        let work = try XCTUnwrap(reopened.injuriesByPlayer?[absent.id]?.last?.followUp)
        XCTAssertEqual(work.chartedCover?.mapValues(\.snaps), [swingGuard.id: 1, relief.id: 1])
        XCTAssertEqual(work.cover[relief.id]?.snaps, 20)
        let report = reopened.medicalHistory(for: absent.id)[0]
        XCTAssertTrue(report.contains("\(swingGuard.name) 1"))
        XCTAssertTrue(report.contains("Earlier C room workload · \(relief.name) 20 (snaps)"))
        var legacy = emergency
        legacy.personnel = nil
        XCTAssertNil(legacy.assignments(onOffense: true))
        XCTAssertFalse(legacy.film(name: names).chart.contains { $0.label == "Emergency cover" })
    }

    func testCoverOmitsEstablishedStartersSpecialTeamsWorkAndWeeksWithoutAGame() throws {
        var career = Career(seed: 101)
        let club = career.openings[0], opponent = (club + 1) % 32
        try career.acceptJob(club)
        let receivers = career.clubs[club].depth(at: .wr)
        let starter = receivers[0], reserve = receivers[3]
        let record = InjuryRecord(year: career.year, week: 2, club: club, expectedWeeks: 4, preseason: false,
                                  followUp: MedicalFollowUp(position: .wr, otherStarters: [receivers[1].id, receivers[2].id], adjustment: 0))
        career.injuriesByPlayer = [starter.id: [record]]
        let index = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == starter.id })
        career.clubs[club].players[index].weeksOut = 4
        var game = GameRecord(homeID: club, awayID: opponent)
        var scrimmage = PlayerLine()
        scrimmage.snaps = 39
        scrimmage.specialSnaps = 7
        game.players[receivers[1].id] = scrimmage
        game.players[reserve.id] = scrimmage
        var kicking = PlayerLine()
        kicking.snaps = 9
        kicking.specialSnaps = 9
        game.players[receivers[4].id] = kicking
        career.observeMedicalAbsences(in: game)
        career.updateAvailability([:])
        career.updateAvailability([:]) // Bye.
        let follow = try XCTUnwrap(career.injuriesByPlayer?[starter.id]?.first?.followUp)
        XCTAssertEqual(follow.cover.mapValues(\.snaps), [reserve.id: 32])
        XCTAssertEqual(follow.games, 1)
        XCTAssertEqual(follow.elapsed, 2)
    }
}
