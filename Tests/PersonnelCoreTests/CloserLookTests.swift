import XCTest
@testable import PersonnelCore

final class CloserLookTests: XCTestCase {
    /// A spring market with a veteran receiver on it whom the GM's club has never had.
    private func springMarket() throws -> (Career, Athlete, Int) {
        var game = Career(seed: 193_001)
        let user = game.openings[0]
        try game.acceptJob(user)
        game.staffOffice?.secureJob = true
        while !game.seasonEnded { try game.advanceWeek() }
        try game.openRetention()
        try game.openFreeAgency()
        let receiver = try XCTUnwrap(game.market?.freeAgents.filter { player in
            player.position == .wr && game.proScoutingReport(for: player, observer: user).skillMargin > 0
                && (game.market?.lastSeason[player.id]?.film?.firstReads ?? 0) >= 40
        }.max { ($0.grade, -$0.id) < ($1.grade, -$1.id) })
        return (game, receiver, user)
    }

    func testALookNarrowsOnlyItsSkillTowardThePlayerAndNeverToTheExactRating() throws {
        var (game, receiver, user) = try springMarket()
        let before = game.staffSkills(of: receiver, for: user)
        let margin = game.proScoutingReport(for: receiver, observer: user).skillMargin
        let speed = try XCTUnwrap(game.closerLookOptions(for: receiver, observer: user).first { $0.label == "Speed" })
        XCTAssertEqual(speed.source, "Private workout")
        try game.requestCloserLook(playerID: receiver.id, skill: speed.id)
        let after = game.staffSkills(of: receiver, for: user)
        XCTAssertLessThanOrEqual(abs(after.speed - receiver.skills.speed), abs(before.speed - receiver.skills.speed))
        let evidence = Double(game.proScoutingReport(for: receiver, observer: user).skillEvidence)
        let shrink = (220 + evidence) / (220 + evidence + Double(speed.evidence))
        XCTAssertEqual(after.speed - receiver.skills.speed, (before.speed - receiver.skills.speed) * shrink, accuracy: 0.5)
        // Every other skill and the overall scout range are untouched.
        for key in [\Skills.power, \.technique, \.awareness, \.hands, \.stamina] { XCTAssertEqual(after[keyPath: key], before[keyPath: key]) }
        XCTAssertEqual(game.proScoutingReport(for: receiver, observer: user).skillMargin, margin)
        // The look is the club's read, never the rating itself.
        let line = try XCTUnwrap(game.closerLookLines(for: receiver, observer: user).first)
        XCTAssertTrue(line.hasPrefix("Closer look · Speed · Private workout · staff read "))
        XCTAssertTrue(line.contains("–"))
        // Another club's read is unchanged.
        let rival = game.clubs.map(\.id).first { $0 != user && game.closerLooks(by: $0, on: receiver.id).isEmpty }!
        var unlooked = game
        unlooked.market?.closerLooks = []
        XCTAssertEqual(game.staffSkills(of: receiver, for: rival), unlooked.staffSkills(of: receiver, for: rival))
    }

    func testWithoutLooksTheReadMatchesTheOriginalRule() throws {
        let (game, receiver, user) = try springMarket()
        var clean = game
        clean.market?.closerLooks = nil
        let report = clean.proScoutingReport(for: receiver, observer: user)
        XCTAssertEqual(clean.staffSkills(of: receiver, for: user),
                       Evaluation.skillRead(receiver, observer: user, margin: report.skillMargin))
    }

    func testTheBudgetLimitsLooksAndTapeCanOnlyAnswerWhatItHolds() throws {
        var (game, receiver, user) = try springMarket()
        game.market?.closerLooks = []
        let options = game.closerLookOptions(for: receiver, observer: user)
        let route = try XCTUnwrap(options.first { $0.label == "Route running" })
        XCTAssertTrue(route.source.hasPrefix("Film study of "))
        XCTAssertLessThanOrEqual(route.evidence, PersonnelSkill.closerLookCap)
        let budget = game.closerLooksRemaining(for: user)
        XCTAssertGreaterThanOrEqual(budget, 3)
        let others = try XCTUnwrap(game.market?.freeAgents.filter { $0.id != receiver.id && $0.position != .k && $0.position != .p })
        for player in others.prefix(budget) {
            let option = try XCTUnwrap(game.closerLookOptions(for: player, observer: user).first(where: \.answerable))
            try game.requestCloserLook(playerID: player.id, skill: option.id)
        }
        XCTAssertEqual(game.closerLooksRemaining(for: user), 0)
        XCTAssertThrowsError(try game.requestCloserLook(playerID: receiver.id, skill: route.id)) {
            XCTAssertEqual($0 as? DealError, .noCloserLooks)
        }
        // No tape and no workout: nothing can settle the question.
        var empty = game
        empty.market?.closerLooks = []
        empty.statistics[receiver.id] = PlayerLine()
        empty.market?.lastSeason[receiver.id] = PlayerLine()
        let untested = try XCTUnwrap(empty.closerLookOptions(for: receiver, observer: user).first { $0.label == "Route running" })
        XCTAssertFalse(untested.answerable)
        XCTAssertThrowsError(try empty.requestCloserLook(playerID: receiver.id, skill: untested.id))
    }

    func testRivalsSpendTheirBudgetOnTheirLargestPlannedGuaranteesWithoutDrawing() throws {
        var (game, _, user) = try springMarket()
        game.market?.closerLooks = []
        let m = try XCTUnwrap(game.market)
        let pool = LeagueMarket.neutralListing(m.freeAgents)
        let plan = try game.rivalMarketPlan(in: m, priority: pool, user: user, limit: 90)
        let state = game.random.state
        let studied = game.spendRivalCloserLooks(plan, user: user)
        XCTAssertFalse(studied.isEmpty)
        XCTAssertEqual(game.random.state, state)
        let looks = try XCTUnwrap(game.market?.closerLooks)
        XCTAssertFalse(looks.contains { $0.club == user })
        XCTAssertEqual(studied, Set(looks.map(\.club)))
        for club in studied {
            XCTAssertLessThanOrEqual(looks.filter { $0.club == club }.count, CloserLookCost.budget(scoutQuality: 99))
            // The studied players are the club's largest planned guarantees.
            var best: [Int: Int] = [:]
            for search in plan.searches where search.club == club {
                for offer in search.candidates { best[offer.playerID] = max(best[offer.playerID] ?? 0, offer.deal.guaranteed) }
            }
            let studied = looks.filter { $0.club == club }.map(\.playerID)
            let floor = studied.compactMap { best[$0] }.min() ?? 0
            for (playerID, guarantee) in best where !studied.contains(playerID) && guarantee > floor {
                let player = try XCTUnwrap(game.market?.freeAgents.first { $0.id == playerID })
                XCTAssertFalse(game.closerLookOptions(for: player, observer: club).contains(where: \.answerable), "club \(club)")
            }
        }
    }

    func testTheRivalRebuildLeavesTheSharedRandomStateWhereOnePlanWould() throws {
        var (game, _, user) = try springMarket()
        game.market?.closerLooks = []
        let initial = try XCTUnwrap(game.market)
        let pool = LeagueMarket.neutralListing(initial.freeAgents)
        var preview = game
        let firstPlan = try preview.rivalMarketPlan(in: initial, priority: pool, user: user, limit: 90)
        let studied = preview.spendRivalCloserLooks(firstPlan, user: user)
        let finishedClub = try XCTUnwrap(studied.min())
        while preview.closerLooksRemaining(for: finishedClub) > 0 {
            let next = initial.freeAgents.lazy.compactMap { player in
                preview.closerLookOptions(for: player, observer: finishedClub).first(where: \.answerable)
                    .map { (player.id, $0.skill) }
            }.first
            let (player, skill) = try XCTUnwrap(next)
            _ = try preview.fileCloserLook(club: finishedClub, playerID: player, skill: skill)
        }
        let earlierLooks = try XCTUnwrap(preview.market?.closerLooks).filter { $0.club == finishedClub }
        game.market?.closerLooks = earlierLooks

        var rebuilt = game
        var ledger = try XCTUnwrap(rebuilt.market)
        let plan = try rebuilt.rivalPlanAfterCloserLooks(in: &ledger, priority: pool, user: user, limit: 90)
        let looks = try XCTUnwrap(ledger.closerLooks)
        XCTAssertGreaterThan(looks.count, earlierLooks.count)
        XCTAssertEqual(looks.filter { $0.club == finishedClub }, earlierLooks)
        XCTAssertTrue(plan.searches.contains { $0.club == finishedClub })
        // The same looks filed up front, then a single plan: the stream and the offers must match exactly.
        var single = game
        single.market?.closerLooks = looks
        let once = try single.rivalMarketPlan(in: try XCTUnwrap(single.market), priority: pool, user: user, limit: 90)
        XCTAssertEqual(rebuilt.random.state, single.random.state)
        XCTAssertEqual(plan.searches.map(\.club), once.searches.map(\.club))
        XCTAssertEqual(plan.searches.map(\.position), once.searches.map(\.position))
        XCTAssertEqual(plan.searches.map(\.candidates), once.searches.map(\.candidates))
        XCTAssertEqual(plan.searches.map(\.openings), once.searches.map(\.openings))
        XCTAssertEqual(plan.searches.map(\.preferences), once.searches.map(\.preferences))
        XCTAssertEqual(plan.inquiries, once.inquiries)
        XCTAssertNotEqual(rebuilt.random.state, game.random.state)
    }

    func testAFiledBidKeepsTheReportItWasBuiltOn() throws {
        var (game, receiver, user) = try springMarket()
        let speed = try XCTUnwrap(game.closerLookOptions(for: receiver, observer: user).first { $0.label == "Speed" && $0.answerable })
        try game.requestCloserLook(playerID: receiver.id, skill: speed.id)
        try game.makeOffer(to: receiver.id, deal: Deal(annual: 5_000, years: 2, guaranteed: 5_000, shape: .even))
        let filed = try XCTUnwrap(game.market?.offers.first { $0.playerID == receiver.id }?.filedReport)
        XCTAssertTrue(filed.contains { $0.hasPrefix("Strongest observed trait") })
        XCTAssertTrue(filed.contains { $0.hasPrefix("Closer look · Speed") })
        let encoded = try JSONEncoder().encode(game.market)
        let decoded = try JSONDecoder().decode(LeagueMarket.self, from: encoded)
        XCTAssertEqual(decoded.closerLooks, game.market?.closerLooks)
        var older = try XCTUnwrap(game.market)
        older.closerLooks = nil
        for i in older.offers.indices { older.offers[i].filedReport = nil }
        let olderData = try JSONEncoder().encode(older)
        XCTAssertNil(try JSONDecoder().decode(LeagueMarket.self, from: olderData).closerLooks)
    }
}
