import Foundation
import XCTest
@testable import PersonnelCore

private extension Position {
    var referenceCountsDefensiveOptionSnaps: Bool {
        switch self {
        case .edge, .dt, .lb, .cb, .s: return true
        default: return false
        }
    }
}

private extension Career {
    private func referenceArchivedRookieOptionSnaps(for player: Int, year season: Int) -> RookieOptionSnaps? {
        // A legacy single-club season can recover its team snaps from the eleven on-field players.
        // Leave missing and split legacy seasons uncharted.
        guard let line = filedSeasons(for: player)?.first(where: { $0.year == season }),
              line.splits == nil, line.club >= 0, let position = line.position else { return nil }
        var total = 0
        forEachPlayerHistory(in: season) { _, playerYears in
            guard let row = playerYears.first(where: { $0.year == season }), let pos = row.position,
                  pos != .p, pos != .k, pos.referenceCountsDefensiveOptionSnaps == position.referenceCountsDefensiveOptionSnaps else { return }
            let part = row.splits?[line.club] ?? (row.splits == nil && row.club == line.club ? row.line : nil)
            total += part?.positionSnaps(at: pos) ?? 0
        }
        let played = line.line.positionSnaps(at: position)
        guard total >= 11, total % 11 == 0, played <= total / 11 else { return nil }
        return RookieOptionSnaps(snaps: played, clubPlays: total / 11)
    }

    private func referenceFifthYearOption(for player: Athlete, club: GameClub, ledger: LeagueMarket) -> FifthYearOption? {
        guard ledger.phase.preparesNextSeason, ledger.fifthYearDecisions?[player.id] == nil,
              let prospect = draftArchive?[player.id], let slot = prospect.draftSlot, (1...32).contains(slot),
              let drafted = prospect.collegeClassYear ?? prospect.selectionProjection?.year, drafted + 3 == personnelYear,
              let current = ledger.contracts[player.id], current.years == 1, current.developmentalPay == nil,
              ledger.extensions[player.id] == nil else { return nil }
        if let marked = current.fifthYearDraftClass {
            guard marked == drafted else { return nil }
        } else {
            // Older eligible contracts must still match the original slot and have no later signing.
            let original = RookieScale.previousAnnual(slot: slot)
            guard current.originalAnnual == original, current.current == original,
                  (ledger.signings?[player.id]?.year ?? drafted) <= drafted else { return nil }
        }
        let seasons = (drafted...drafted + 2).map { season in
            let sample = rookieOptionSnaps?[player.id]?[season] ?? referenceArchivedRookieOptionSnaps(for: player.id, year: season)
            let honor = honorRoll(year: season).map { $0.proBowl.contains { $0.player == player.id } }
            return RookieOptionSeason(year: season, snaps: sample?.snaps, clubPlays: sample?.clubPlays, proBowl: honor)
        }
        let tier = FifthYearTier(seasons: seasons)
        let salary = tier.price(at: player.position)
        let room = signingRoom(ledger, club: club, signing: player.position, offset: 1) - salary
        return FifthYearOption(id: player.id, draftSlot: slot, optionYear: drafted + 4, name: player.name,
                               position: player.position, tier: tier, seasons: seasons, salary: salary,
                               fourthYearSalary: current.current, fourthYearAlreadyGuaranteed: current.guaranteed, roomAfter: room)
    }

    private func referenceOptionPlayers(for club: GameClub, ledger: LeagueMarket) -> [Athlete] {
        club.players + (ledger.reserves?.injured[club.id] ?? [])
    }

    var publishedFifthYearOptions: [FifthYearOption] {
        guard let id = userClub, let ledger = market else { return [] }
        let club = clubs[id]
        return referenceOptionPlayers(for: club, ledger: ledger).compactMap { referenceFifthYearOption(for: $0, club: club, ledger: ledger) }
            .sorted { $0.draftSlot < $1.draftSlot }
    }
}

final class FifthYearHistoryTimingTests: XCTestCase {
    func testMeasureIdenticalLegacyOptions() throws {
        var game = Career(seed: 918)
        let owner = try XCTUnwrap(game.openings.first)
        try game.acceptJob(owner)
        let team = game.clubs[owner]
        let offense = team.players.filter { ![.k, .p].contains($0.position) && !$0.position.referenceCountsDefensiveOptionSnaps }
        let defense = team.players.filter { $0.position.referenceCountsDefensiveOptionSnaps }
        let rookies = Array(offense.prefix(4)) + Array(defense.prefix(4))
        XCTAssertEqual(rookies.count, 8)
        let template = try XCTUnwrap(game.draft?.board.first)
        let drafted = game.year - 2
        var files: [Int: Prospect] = [:]
        for (index, player) in rookies.enumerated() {
            let slot = index + 1
            var report = template
            report.athlete = player
            report.teamID = owner
            report.draftSlot = slot
            report.collegeClassYear = drafted
            files[player.id] = report
            var deal = try Deal(annual: RookieScale.annual(slot: slot), years: 1, guaranteed: 0, shape: .even)
            deal.fifthYearDraftClass = drafted
            game.market?.contracts[player.id] = deal
        }
        game.draftArchive = files
        game.market?.phase = .retention
        game.rookieOptionSnaps = nil
        game.honorRolls = nil
        let years = Array(drafted...drafted + 2)
        let standings = Standings.table(game.schedule)
        game.history = years.map { SeasonFinish(year: $0, champion: 0, runnerUp: 1, standings: standings) }
        var live: [Int: [PlayerSeason]] = [:]
        var filed: [Int: FiledPlayerSeasons] = [:]
        for club in game.clubs.indices {
            for slot in 0..<22 {
                let defensive = slot >= 11
                let local = defensive ? Array(defense.prefix(4)) : Array(offense.prefix(4))
                let index = slot % 11
                let rookie = club == owner && index < local.count ? local[index] : nil
                let id = rookie?.id ?? 900_000 + club * 32 + slot
                let position = rookie?.position ?? (defensive ? .cb : .wr)
                var row = PlayerLine()
                row.snaps = 105
                row.specialSnaps = 5
                row.targets = defensive ? 0 : 10
                row.catches = defensive ? 0 : 7
                row.receivingYards = defensive ? 0 : 79
                let seasons = years.map {
                    PlayerSeason(year: $0, club: club, line: row, name: "Archive player \(id)", position: position)
                }
                if rookie != nil || club.isMultiple(of: 2) {
                    live[id] = seasons
                } else {
                    filed[id] = try XCTUnwrap(FiledPlayerSeasons(seasons))
                }
            }
        }
        game.playerHistory = live
        game.historyArchive.filed = filed
        XCTAssertGreaterThan(filed.count, 300)
        let previous = game.publishedFifthYearOptions
        let current = game.fifthYearOptions
        XCTAssertEqual(current, previous)
        XCTAssertEqual(current.count, 8)
        XCTAssertTrue(current.allSatisfy { option in
            option.seasons.allSatisfy { $0.clubPlays == 100 && $0.snaps == 100 && $0.proBowl != nil }
        })

        func time(_ quote: () -> [FifthYearOption]) -> (seconds: Double, checksum: Int) {
            var checksum = 0
            let started = DispatchTime.now().uptimeNanoseconds
            for _ in 0..<3 {
                let quotes = quote()
                for option in quotes {
                    checksum &+= option.salary
                    checksum &+= option.roomAfter
                    for season in option.seasons { checksum &+= season.clubPlays ?? 0 }
                }
            }
            return (Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9, checksum)
        }

        for pair in 1...5 {
            let control: (seconds: Double, checksum: Int)
            let trial: (seconds: Double, checksum: Int)
            if pair.isMultiple(of: 2) {
                trial = time { game.fifthYearOptions }
                control = time { game.publishedFifthYearOptions }
            } else {
                control = time { game.publishedFifthYearOptions }
                trial = time { game.fifthYearOptions }
            }
            XCTAssertEqual(control.checksum, trial.checksum)
            print("FIFTH_YEAR_TIMING,\(pair),\(control.seconds),\(trial.seconds),\(control.checksum)")
        }
    }
}
