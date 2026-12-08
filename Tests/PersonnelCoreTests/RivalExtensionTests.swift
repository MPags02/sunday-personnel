import XCTest
@testable import PersonnelCore

final class RivalExtensionTests: XCTestCase {
    func testYoungRivalStarterAgreesToFiveYearsBeyondHisExistingTerm() throws {
        let (initial, player, club, old) = try extensionFixture()
        var career = initial
        let ownStarter = try XCTUnwrap(career.clubs[0].depth(at: .qb).first)
        let ledger = try XCTUnwrap(career.market)
        career.reviewRivalVeteranExtensions()

        let extensionDeal = try XCTUnwrap(career.market?.extensions[player.id])
        XCTAssertEqual(extensionDeal.years, 5)
        // Releasing it would charge the whole guarantee, its unpaid signing bonus up front (#349).
        XCTAssertEqual(extensionDeal.releaseCharges.reduce(0, +), extensionDeal.guaranteed)
        XCTAssertEqual(extensionDeal.releaseCharges.prefix(2).reduce(0, +), extensionDeal.salaries.prefix(2).reduce(0, +))
        XCTAssertEqual(career.market?.contracts[player.id], old)
        XCTAssertNil(career.market?.extensions[ownStarter.id])
        XCTAssertEqual(career.market?.committed(club, year: 0), ledger.committed(club, year: 0))
        for (offset, salary) in extensionDeal.salaries.enumerated() {
            let season = old.years + offset
            XCTAssertLessThanOrEqual(salary, career.signingRoom(ledger, club: club, signing: player.position, offset: season))
            XCTAssertGreaterThanOrEqual(career.market?.capRoom(for: club, year: season) ?? -1, 0)
        }
        let transactions = try XCTUnwrap(career.market?.transactionSeasons?[career.year])
        XCTAssertTrue(transactions.contains { $0.clubIDs == [club.id] && $0.playerIDs == [player.id] && $0.week == 1 })

        career.reviewRivalVeteranExtensions()
        XCTAssertEqual(career.market?.extensions[player.id], extensionDeal)
        let movesAfterReview = career.market?.transactionSeasons?[career.year]?.filter { $0.playerIDs == [player.id] }
        XCTAssertEqual(movesAfterReview, transactions.filter { $0.playerIDs == [player.id] })
    }

    func testRivalExtensionShortlistUsesTheSameReceiverBidFiguresAsTheReport() throws {
        var career = Career(seed: 61750)
        let club = career.clubs[1]
        var receiver = try XCTUnwrap(club.depth(at: .wr).first)
        receiver.weeksOut = 4
        for years in [1, 2] {
            career.market?.contracts[receiver.id] = try Deal(annual: 9_000, years: years, guaranteed: 9_000, shape: .even)
            let ledger = try XCTUnwrap(career.market)
            let report = career.evaluation(of: receiver, for: club.id, extensionMarket: ledger)
            let bid = career.rivalExtensionValuation(of: receiver, for: club.id, ledger: ledger)
            XCTAssertNotNil(report.receiving)
            XCTAssertEqual(bid.estimate, report.estimate)
            XCTAssertEqual(bid.projectedGrade, report.projectedGrade)
            XCTAssertEqual(bid.expectedRole, report.expectedRole)
        }
    }

    func testRivalExtensionCannotSpendReservedCapInALaterSeason() throws {
        let (initial, player, club, old) = try extensionFixture()
        var career = initial
        let cap = try XCTUnwrap(career.market?.cap)
        career.market?.dead[club.id] = [0, 0, 0, cap]
        let ledger = try XCTUnwrap(career.market)
        XCTAssertGreaterThan(career.signingRoom(ledger, club: club, signing: player.position, offset: old.years), cap / 20)

        career.reviewRivalVeteranExtensions()
        XCTAssertNil(career.market?.extensions[player.id])
        XCTAssertEqual(career.market?.contracts[player.id], old)
    }

    func testDraftedRivalStarterMustCompleteThreeSeasons() throws {
        let (initial, player, _, _) = try extensionFixture()
        var career = initial
        career.draftArchive = [
            player.id: Prospect(athlete: player, school: "Ridge", collegeSnaps: 100, collegeNote: "",
                                draftSlot: 1, collegeClassYear: career.year - 2)
        ]
        career.reviewRivalVeteranExtensions()
        XCTAssertNil(career.market?.extensions[player.id])

        let earlierClassYear = career.year - 3
        career.draftArchive?[player.id]?.collegeClassYear = earlierClassYear
        career.reviewRivalVeteranExtensions()
        XCTAssertEqual(career.market?.extensions[player.id]?.years, 5)
    }

    func testRivalWaitsWhenTwoRemainingSeasonsAlreadyPayThePlayersMarketRate() throws {
        let (initial, player, club, _) = try extensionFixture()
        var career = initial
        let value = career.evaluation(of: player, for: club.id, extensionMarket: career.market)
        let marketDeal = try Deal(annual: value.estimate, years: 2, guaranteed: value.estimate, shape: .even)
        career.market?.contracts[player.id] = marketDeal

        career.reviewRivalVeteranExtensions()

        XCTAssertNil(career.market?.extensions[player.id])
        XCTAssertEqual(career.market?.contracts[player.id], marketDeal)
    }

    func testAmbitiousYoungStarterCanPlayOutHisContractForAnEarlierMarket() throws {
        let (initial, player, club, current) = try extensionFixture(keepingMarketOpen: true)
        var career = initial
        let ledger = try XCTUnwrap(career.market)
        let personal = career.agentEvaluation(of: player, for: club.id, extensionMarket: ledger)
        var atSigning = player
        atSigning.age += current.years
        XCTAssertTrue(PlayerPreferences(atSigning).seeksEarlyMarket(age: atSigning.age, value: personal))
        let shortDeal = try Deal(annual: personal.estimate, years: 1, guaranteed: personal.estimate, shape: .even)
        let marketAppeal = Evaluation.appeal(of: shortDeal, to: atSigning, club: club, value: personal)

        career.reviewRivalVeteranExtensions()

        let accepted = try XCTUnwrap(career.market?.extensions[player.id])
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: accepted, to: atSigning, club: club, value: personal), marketAppeal)

        var tighterClub = initial
        var charges = Array(repeating: 0, count: current.years + 5)
        for offset in current.years..<charges.count {
            let room = tighterClub.signingRoom(ledger, club: club, signing: player.position, offset: offset)
            charges[offset] = max(0, room - personal.estimate)
        }
        tighterClub.market?.dead[club.id] = charges
        tighterClub.reviewRivalVeteranExtensions()

        XCTAssertNil(tighterClub.market?.extensions[player.id])
        XCTAssertEqual(tighterClub.market?.contracts[player.id], current)
    }

    private func extensionFixture(keepingMarketOpen: Bool = false) throws -> (Career, Athlete, GameClub, Deal) {
        var career = Career(seed: 61750)
        career.userClub = 0
        let old = try Deal(annual: 15_000, years: 2, guaranteed: 18_000, shape: .even)
        let inexpensive = try Deal(annual: 750, years: 3, guaranteed: 750, shape: .even)
        let rival = try XCTUnwrap(career.clubs.dropFirst().first { club in
            guard var player = club.depth(at: .qb).first else { return false }
            player.age = 24
            let preferences = PlayerPreferences(player)
            if keepingMarketOpen { return preferences.ambition >= max(0.8, preferences.security + 0.25) }
            return preferences.security >= 0.57 && preferences.ambition <= preferences.security
        }).id
        career.market?.newsYear = career.year
        career.market?.newsWeek = 1
        for club in [0, rival] {
            let starter = try XCTUnwrap(career.clubs[club].depth(at: .qb).first)
            let index = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == starter.id })
            career.clubs[club].players[index].age = 24
            career.clubs[club].players[index].skills = Skills(power: 98, speed: 98, technique: 98, awareness: 98,
                                                               hands: 98, stamina: 98)
            for player in career.clubs[club].players { career.market?.contracts[player.id] = inexpensive }
            career.market?.contracts[starter.id] = old
        }
        let player = try XCTUnwrap(career.clubs[rival].depth(at: .qb).first)
        return (career, player, career.clubs[rival], old)
    }
}
