import Foundation
import XCTest
@testable import PersonnelCore

private extension Career {
    func previousRestructureQuote(_ player: Athlete, club: GameClub, amount: Int, ledger: LeagueMarket) throws -> RestructureQuote {
        guard let before = ledger.contracts[player.id] else { throw DealError.notEligible }
        var revised = ledger
        try revised.previousSalaryConversion(amount, for: player.id, club: club.id, week: regularSigningWeek)
        guard let after = revised.contracts[player.id] else { throw DealError.notEligible }
        let newGuarantee = amount + after.guaranteed - before.guaranteed
        let preference = PlayerPreferences(player)
        let accepted = newGuarantee > 0 || preference.security >= preference.ambition
        let existingEarned = ledger.activePayroll?.earnedByClub[club.id]?[player.id] ?? 0
        var term = after
        var extensionDeal = revised.extensions[player.id]
        let years = term.years + (extensionDeal?.years ?? 0)
        let seasons = (0..<years).map { offset in
            let restructureBonus = revised.bonusProration?[player.id]?.charges.dropFirst(offset).reduce(0, +) ?? 0
            let dead = term.releaseCharges.reduce(0, +) + (extensionDeal?.releaseCharges.reduce(0, +) ?? 0) + restructureBonus
            let season = RestructureSeason(year: personnelYear + offset,
                capCharge: term.current + revised.scheduledBonus(for: player.id, year: offset) + (offset == 0 ? existingEarned : 0),
                room: revised.capRoom(for: club, year: offset), deadIfReleased: dead)
            term.payYear()
            if term.years == 0, let next = extensionDeal {
                term = next
                extensionDeal = nil
            }
            return season
        }
        return RestructureQuote(bonus: amount, roomCreated: revised.capRoom(for: club) - ledger.capRoom(for: club),
                                newGuarantee: newGuarantee, seasons: seasons, accepted: accepted)
    }
}

private extension LeagueMarket {
    mutating func previousSalaryConversion(_ amount: Int, for player: Int, club: Int, week: Int) throws {
        guard var deal = contracts[player], amount >= 2, amount <= restructureLimit(for: deal, week: week),
              bonusProration?[player]?.club == nil || bonusProration?[player]?.club == club else { throw DealError.invalidTerms }
        var bonus = bonusProration?[player] ?? BonusProration(club: club, charges: [])
        bonus.add(amount, years: deal.years)
        deal.convertCurrentSalary(amount, week: week)
        contracts[player] = deal
        if bonusProration == nil { bonusProration = [:] }
        bonusProration?[player] = bonus
    }
}

final class RestructureQuoteTimingTests: XCTestCase {
    func testMeasureReadOnlyRestructureQuotes() throws {
        var career = Career(seed: 4_641)
        try career.acceptJob(career.openings[0])
        career.week = 8
        career.market?.recordActiveWeek(7, clubs: career.clubs)
        let ledger = try XCTUnwrap(career.market)
        let fixtures = career.clubs.compactMap { club -> (club: GameClub, player: Athlete, limit: Int)? in
            for player in club.players {
                guard let deal = ledger.contracts[player.id] else { continue }
                let limit = ledger.restructureLimit(for: deal, week: career.week)
                if limit >= 31 { return (club, player, limit) }
            }
            return nil
        }
        XCTAssertEqual(fixtures.count, career.clubs.count)
        let requests = fixtures.flatMap { fixture in
            [2, fixture.limit / 3, fixture.limit / 2, fixture.limit].map {
                (club: fixture.club, player: fixture.player, amount: $0)
            }
        }
        for request in requests {
            let previous = try career.previousRestructureQuote(request.player, club: request.club,
                                                              amount: request.amount, ledger: ledger)
            let candidate = try career.restructureQuote(request.player, club: request.club,
                                                        amount: request.amount, ledger: ledger)
            XCTAssertEqual(candidate, previous, "club \(request.club.id), player \(request.player.id), amount \(request.amount)")
        }
        typealias Price = (Athlete, GameClub, Int, LeagueMarket) throws -> RestructureQuote
        func measure(_ price: Price) throws -> (seconds: Double, checksum: Int) {
            var checksum = 0
            let start = DispatchTime.now().uptimeNanoseconds
            for _ in 0..<30 {
                for request in requests {
                    let quote = try price(request.player, request.club, request.amount, ledger)
                    checksum &+= quote.roomCreated
                    for season in quote.seasons { checksum &+= season.room }
                }
            }
            return (Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9, checksum)
        }
        let previous = career.previousRestructureQuote(_:club:amount:ledger:)
        let candidate = career.restructureQuote(_:club:amount:ledger:)
        _ = try measure(previous)
        _ = try measure(candidate)
        for pair in 0..<7 {
            let control: (seconds: Double, checksum: Int)
            let trial: (seconds: Double, checksum: Int)
            if pair.isMultiple(of: 2) {
                control = try measure(previous)
                trial = try measure(candidate)
            } else {
                trial = try measure(candidate)
                control = try measure(previous)
            }
            XCTAssertEqual(trial.checksum, control.checksum)
            print("RESTRUCTURE_TIMING,\(pair + 1),\(requests.count * 30),\(control.seconds),\(trial.seconds),\(control.checksum)")
        }
    }
}
