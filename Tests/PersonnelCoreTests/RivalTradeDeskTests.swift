import XCTest
@testable import PersonnelCore

final class RivalTradeDeskTests: XCTestCase {
    private func shortAtTackle(_ sample: Int = 1) throws -> (Career, Int, Int) {
        var game = Career(seed: UInt64(35_500 + sample))
        let user = game.openings[sample % 3]
        let rival = (user + 1 + sample % 31) % game.clubs.count
        try game.acceptJob(user)
        game.week = 2
        let injured = game.clubs[rival].depth(at: .ot).dropLast().map(\.id)
        for index in game.clubs[rival].players.indices where injured.contains(game.clubs[rival].players[index].id) {
            game.clubs[rival].players[index].weeksOut = 5
        }
        return (game, user, rival)
    }

    func testBuyerChecksReturnDatesAndTheCostOfExternalCover() throws {
        var (game, _, rival) = try shortAtTackle()
        let need = try XCTUnwrap(game.rivalTradeNeed(for: rival))
        XCTAssertEqual(need.position, .ot)
        XCTAssertEqual(need.purpose, .cover)
        XCTAssertTrue(need.reason.contains("5 weeks"))
        var soon = game
        for index in soon.clubs[rival].players.indices where soon.clubs[rival].players[index].weeksOut > 0 {
            soon.clubs[rival].players[index].weeksOut = 1
        }
        XCTAssertNotEqual(soon.rivalTradeNeed(for: rival)?.purpose, .cover)

        // An affordable elite free agent makes paying a draft pick unnecessary.
        for index in game.market!.freeAgents.indices where game.market!.freeAgents[index].position == .ot {
            game.market!.freeAgents[index].skills = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 99, stamina: 99)
        }
        for p in game.clubs[rival].players {
            game.market?.contracts[p.id] = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
        }
        XCTAssertNil(game.rivalOffer(for: need, excluding: []))
    }

    func testTradeThresholdUsesHighestAffordableScoutedGradeAndPreservesTheFallback() throws {
        var (game, _, buyer) = try shortAtTackle()
        game.market?.phase = .freeAgency
        game.market?.dead[buyer] = []
        let club = game.clubs[buyer]
        for player in club.players {
            game.market?.contracts[player.id] = try Deal(annual: 1_000, years: 1, guaranteed: 1_000, shape: .even)
        }
        func tackle(_ id: Int, level: Double) -> Athlete {
            Athlete(id: id, name: "Free agent \(id)", position: .ot, age: 25,
                    skills: Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level),
                    style: club.players[0].style)
        }
        let low = tackle(80_001, level: 30)
        let elite = tackle(80_002, level: 94)
        let affordable = tackle(80_003, level: 65)
        let lowRead = game.staffGrade(of: low, for: buyer)
        let affordableRead = game.staffGrade(of: affordable, for: buyer)
        XCTAssertLessThan(lowRead, 40)
        XCTAssertLessThan(lowRead, affordableRead)
        XCTAssertGreaterThan(game.staffGrade(of: elite, for: buyer), affordableRead)
        let price = game.evaluation(of: affordable, for: buyer).estimate
        XCTAssertLessThan(game.evaluation(of: low, for: buyer).estimate, price)
        XCTAssertGreaterThan(game.evaluation(of: elite, for: buyer).estimate, price)

        func need(_ purpose: RivalTradeNeed.Purpose, floor: Int = 35) -> RivalTradeNeed {
            RivalTradeNeed(club: buyer, position: .ot, purpose: purpose, priority: 0, minimumGrade: floor, reason: "")
        }
        let initial = try XCTUnwrap(game.market)
        let unconstrained = game.signingRoom(initial, club: club, signing: .ot)
        XCTAssertGreaterThan(unconstrained, price)
        game.market?.dead[buyer] = [unconstrained - price]
        game.market?.freeAgents = [low, elite, affordable]
        let tight = try XCTUnwrap(game.market)
        XCTAssertEqual(game.signingRoom(tight, club: club, signing: .ot), price)
        XCTAssertEqual(game.rivalTradeMinimumGrade(for: need(.cover), in: tight), affordableRead + 5)

        var old = affordable
        old.age = 30
        var injured = affordable
        injured.weeksOut = 2
        for unavailable in [old, injured] {
            game.market?.freeAgents = [elite, unavailable, low]
            XCTAssertEqual(game.rivalTradeMinimumGrade(for: need(.successor), in: try XCTUnwrap(game.market)), max(35, lowRead + 3))
        }

        game.market?.freeAgents = []
        let empty = try XCTUnwrap(game.market)
        XCTAssertEqual(game.rivalTradeMinimumGrade(for: need(.cover), in: empty), 45)
        XCTAssertEqual(game.rivalTradeMinimumGrade(for: need(.cover, floor: 65), in: empty), 65)
    }

    func testHealthyPracticeTackleTakesAnOpenJobBeforeAClubCalls() throws {
        var (game, _, rival) = try shortAtTackle()
        let candidates = try XCTUnwrap(game.market?.freeAgents.filter { $0.position == .ot }.prefix(2))
        var players = Array(candidates)
        XCTAssertEqual(players.count, 2)
        players[0].weeksOut = 4
        players[0].skills = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 99, stamina: 99)
        for player in players {
            game.market?.freeAgents.removeAll { $0.id == player.id }
            game.market?.contracts[player.id] = try Deal(annual: 750, years: 1, guaranteed: 250, shape: .even)
        }
        var reserves = game.market?.reserves ?? ReserveLists()
        reserves.practice[rival] = players
        game.market?.reserves = reserves
        _ = try game.prepareRivalRosters()
        XCTAssertTrue(game.clubs[rival].players.contains { $0.id == players[1].id })
        XCTAssertEqual(game.market?.reserves?.practice[rival]?.first?.id, players[0].id)
        XCTAssertNotEqual(game.rivalTradeNeed(for: rival)?.purpose, .cover)
    }

    func testIncomingCallSurvivesGameFreeAgencyAndReloadBeforeAcceptance() throws {
        // The first sampled league in which a rival short at tackle calls the GM about one of his tackles that week.
        var found: (Career, Int, Int, TradeProposal)?
        for sample in 6...80 where found == nil {
            var (game, user, _) = try shortAtTackle(sample)
            try game.advanceWeek()
            let tackles = Set(game.clubs[user].players.filter { $0.position == .ot }.map(\.id))
            if let call = game.tradeInbox?.first(where: { $0.seller == user && !tackles.isDisjoint(with: $0.wanted.players) }) {
                found = (game, user, call.buyer, call)
            }
        }
        var (game, user, rival, call) = try XCTUnwrap(found)
        _ = rival
        let target = try XCTUnwrap(game.clubs[user].players.first { call.wanted.players.contains($0.id) })
        XCTAssertEqual(target.position, .ot)
        XCTAssertTrue(call.reason?.contains("starting jobs") == true)
        XCTAssertTrue(try game.assess(call).feasible)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(game)
        game = try disk.load(game.id)
        XCTAssertTrue(game.tradeInbox?.contains(call) == true)
        let retained = game.clubs[user].players.filter { $0.id != target.id }.map(\.id)
        let before = try XCTUnwrap(game.market)
        let beforeRoom = before.cap - before.committed(game.clubs[user])
        let impact = game.tradeImpact(call, for: user)
        let contract = try XCTUnwrap(before.contracts[target.id])
        func money(_ value: Int) -> String { String(format: "$%.2fM", Double(value) / 1000) }
        XCTAssertTrue(impact.contains { $0.contains(target.name) && $0.contains(money(contract.current)) && $0.contains(money(contract.guaranteed)) })
        try game.submitTrade(call)
        let after = try XCTUnwrap(game.market)
        let room = after.cap - after.committed(game.clubs[user])
        let next = after.cap - after.committed(game.clubs[user], year: 1)
        XCTAssertTrue(impact.contains { $0.contains("\(money(beforeRoom)) → \(money(room))") })
        XCTAssertTrue(impact.contains { $0.contains("2027 cap room after trade") && $0.contains(money(next)) })
        let starters = game.clubs[user].depth(at: target.position).filter { $0.weeksOut == 0 }.prefix(target.position.startingJobs)
        XCTAssertTrue(impact.contains { line in line.contains("OT after trade") && starters.allSatisfy { line.contains($0.name) } })
        XCTAssertEqual(game.clubs[user].players.filter { retained.contains($0.id) }.map(\.id), retained)
        XCTAssertTrue(game.clubs[rival].depth(at: .ot).filter { $0.weeksOut == 0 }.prefix(Position.ot.startingJobs).contains { $0.id == target.id })
        XCTAssertTrue(game.market?.news.last?.contains(try XCTUnwrap(call.reason)) == true)
        XCTAssertThrowsError(try game.submitTrade(call))
    }

    func testSuccessionSearchEndsWhenAYoungReplacementIsAlreadyInTheBuilding() throws {
        var base = Career(seed: 974)
        let user = base.openings[0]
        try base.acceptJob(user)
        let rival = (user + 1) % base.clubs.count
        func skills(_ level: Double) -> Skills {
            Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
        }
        for i in base.clubs[rival].players.indices {
            base.clubs[rival].players[i].age = 26
            base.clubs[rival].players[i].skills = skills(78)
        }
        for position in [Position.qb, .edge, .wr] {
            var game = base
            let group = game.clubs[rival].players.indices.filter { game.clubs[rival].players[$0].position == position }
            let starter = try XCTUnwrap(group.first)
            let bench = group.dropFirst(position.startingJobs)
            let successor = try XCTUnwrap(bench.first)
            for i in bench { game.clubs[rival].players[i].skills = skills(62) }
            game.clubs[rival].players[starter].age = 32
            let id = game.clubs[rival].players[starter].id
            game.market?.contracts[id] = try Deal(annual: 5_000, years: 1, guaranteed: 1_000, shape: .even)
            let need = try XCTUnwrap(game.rivalTradeNeed(for: rival))
            XCTAssertEqual(need.position, position)
            XCTAssertEqual(need.purpose, .successor)
            XCTAssertTrue(need.reason.contains(game.clubs[rival].players[starter].name))
            // A young reserve within six points of the veteran, by the club's exact ratings of its own players, ends the search.
            let veteranRead = game.clubs[rival].players[starter].grade
            let level = try XCTUnwrap(stride(from: 70.0, through: 99.0, by: 1.0).first { level in
                var trial = game
                trial.clubs[rival].players[successor].skills = skills(level)
                return trial.clubs[rival].players[successor].grade >= veteranRead - 6
            })
            game.clubs[rival].players[successor].skills = skills(level)
            XCTAssertNil(game.rivalTradeNeed(for: rival))
        }
    }

    func testOffseasonDeskTradesOnlyBetweenRivalsAndDrawsNoRandomNumbers() throws {
        var career = Career(seed: 918)
        let user = career.openings[0]
        try career.acceptJob(user)
        while !career.seasonEnded { try career.advanceWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        XCTAssertEqual(career.market?.phase, .freeAgency)
        let before = career.random
        let gmRoster = career.clubs[user].players.map(\.id)
        let gmPicks = career.availablePicks(user).map(\.id)
        career.runOffseasonTradeDesk(window: 9)
        XCTAssertEqual(career.random, before, "The offseason desk takes no draws from the league's stream.")
        XCTAssertEqual(career.clubs[user].players.map(\.id), gmRoster, "The GM's roster never changes without him.")
        XCTAssertEqual(career.availablePicks(user).map(\.id), gmPicks)
        let ledger = try XCTUnwrap(career.market)
        for club in career.clubs {
            XCTAssertLessThanOrEqual(club.players.count, 90)
            XCTAssertGreaterThanOrEqual(ledger.capRoom(for: club), 0)
        }
    }
}
