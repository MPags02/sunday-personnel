import XCTest
@testable import PersonnelCore

final class ReadOptionTests: XCTestCase {
    func testChangingOnlyArmStrengthLeavesTheSameKeeperAndContact() throws {
        let league = Career(seed: 78340)
        let defense = league.clubs[19]
        let defenders = try AvailableRoster(defense)
        var team = league.clubs[7]
        let starter = team.depth(at: .qb)[0].id
        let index = try XCTUnwrap(team.players.firstIndex { $0.id == starter })
        team.players[index].skills.speed = 84
        func lineup(arm: Double) throws -> Formation {
            var club = team
            club.players[index].skills.power = arm
            return Formation(attackers: try AvailableRoster(club), defenders: defenders, nickel: false, heavy: false,
                             targetDraw: 0.3, leftEdge: false, offensiveWear: [:], defensiveWear: [:])
        }
        let weakerArm = try lineup(arm: 48), strongerArm = try lineup(arm: 94)
        var contacts = 0, escapes = 0
        for seed in 79001...79512 {
            func keeper(_ unit: Formation) -> (read: ReadOption, yards: Int?) {
                var draw = RandomSource(seed: UInt64(seed))
                var read = ReadOption(group: unit, offense: team.plan, defense: defense.plan,
                                      safetyDown: false, priorKeeps: 1, draw: &draw)
                guard read.kept else { return (read, nil) }
                let yards = read.keeperYards(group: unit, safetyDown: false, yardsToGoal: 70, toGo: 8, down: 3, draw: &draw)
                return (read, yards)
            }
            let weak = keeper(weakerArm), strong = keeper(strongerArm)
            XCTAssertEqual(weak.read, strong.read)
            XCTAssertEqual(weak.yards, strong.yards)
            if let contact = weak.read.firstContact {
                contacts += 1
                if contact.escaped { escapes += 1 }
            }
        }
        XCTAssertGreaterThan(escapes, 0)
        XCTAssertGreaterThan(contacts, escapes)
    }

    func testActualCarrierMeshDecisionContactAndFilmReconcile() throws {
        let league = Career(seed: 78340)
        var offense = league.clubs[7], defense = league.clubs[19]
        offense.plan.offense = .zone
        defense.plan.defense = .disguise
        let starter = offense.depth(at: .qb)[1].id
        offense.move(starter, to: 0)
        let i = try XCTUnwrap(offense.players.firstIndex { $0.id == starter })
        offense.players[i].skills.speed = 95
        offense.players[i].skills.awareness = 82
        var types = Set<RushingType>()
        var sawWrong = false, sawLate = false, sawExchange = false, sawSlide = false
        var careerLine = PlayerLine(), keeps = 0, gives = 0, yards = 0, contacts = 0, firsts = 0
        for seed in 0..<48 {
            var game = try FootballGame(home: offense, away: defense, seed: UInt64(92011 + seed))
            let result = game.finish()
            if let line = result.players[starter] { careerLine.add(line) }
            for play in result.events {
                if [.offensivePenalty, .defensivePenalty, .kneel, .scramble].contains(play.kind) {
                    XCTAssertNil(play.readOption)
                    XCTAssertNil(play.chartedHandoff)
                }
                if let type = play.rushingType { types.insert(type) }
                guard let option = play.readOption, option.quarterbackID == starter else { continue }
                XCTAssertEqual(play.offensiveUnit.first, option.quarterbackID)
                XCTAssertEqual(play.offensiveUnit.dropFirst().first, option.backID)
                XCTAssertTrue(play.defensiveUnit.contains(option.edgeID))
                XCTAssertNil(play.pass)
                XCTAssertNil(play.passerID)
                XCTAssertNil(play.chartedHandoff)
                let film = play.film(name: { String($0) })
                XCTAssertTrue(film.credits.contains { $0.label == "Read defender" && $0.value.contains(String(option.edgeID)) })
                if let id = option.scrapeID {
                    XCTAssertTrue(play.defensiveUnit.contains(id))
                    XCTAssertNotEqual(id, option.edgeID)
                    sawExchange = true
                }
                sawLate = sawLate || option.late
                sawWrong = sawWrong || !option.correct
                if option.kept {
                    keeps += 1
                    yards += play.yards
                    if play.firstDown || (play.points >= 6 && play.scoringTeam == play.offenseID) { firsts += 1 }
                    XCTAssertEqual(play.carrierID, starter)
                    XCTAssertNil(play.runRead)
                    XCTAssertEqual(play.rushingType, .optionKeep)
                    if let c = play.firstRunContact {
                        contacts += 1
                        XCTAssertTrue(play.defensiveUnit.contains(c.defenderID))
                    }
                    if option.slid {
                        sawSlide = true
                        XCTAssertNil(play.firstRunContact)
                        XCTAssertEqual(play.kind, .run)
                        XCTAssertFalse(play.down >= 3 && play.yards < play.toGo)
                    }
                } else {
                    gives += 1
                    XCTAssertEqual(play.carrierID, option.backID)
                    XCTAssertNotNil(play.runRead)
                    XCTAssertEqual(play.rushingType, .optionGive)
                }
            }
        }
        XCTAssertEqual(types, Set(RushingType.allCases))
        XCTAssertTrue(sawWrong && sawLate && sawExchange && sawSlide)
        let sample = try XCTUnwrap(careerLine.rushUsage)
        XCTAssertEqual(sample.reads, gives + keeps)
        XCTAssertEqual(sample.gives, gives)
        XCTAssertEqual(sample.runs[.optionKeep]?.carries, keeps)
        XCTAssertEqual(sample.runs[.optionKeep]?.yards, yards)
        XCTAssertEqual(sample.runs[.optionKeep]?.firstDowns, firsts)
        XCTAssertEqual(sample.runs[.optionKeep]?.contacts, contacts)
        XCTAssertEqual(sample.runs.values.reduce(0) { $0 + $1.carries }, careerLine.rushes)
        XCTAssertEqual(sample.runs.values.reduce(0) { $0 + $1.yards }, careerLine.rushYards)
        XCTAssertNil(sample.runs[.optionGive])
    }

    func testJobFitsAndLegacyRushes() throws {
        let club = Career(seed: 64511).clubs[1]
        var qb = club.depth(at: .qb)[0]
        let back = club.depth(at: .rb)[0], end = club.depth(at: .edge)[0]
        var spread = club.plan
        spread.offense = .spread
        qb.skills.speed = 51
        XCTAssertEqual(ReadOption.callShare(quarterback: qb, back: back, plan: spread, edge: end), 0)
        XCTAssertEqual(ReadOption.callShare(quarterback: back, back: qb, plan: spread, edge: end), 0)
        qb.skills.speed = 95
        var protected = spread
        protected.offense = .protected
        XCTAssertGreaterThan(ReadOption.callShare(quarterback: qb, back: back, plan: spread, edge: end),
                             ReadOption.callShare(quarterback: qb, back: back, plan: protected, edge: end))
        var play = PlayEvent(id: 1, quarter: 2, seconds: 122, offenseID: 0, down: 1, toGo: 10, spot: 22, kind: .run, yards: 5)
        play.carrierID = back.id
        XCTAssertNil(play.rushingType)
        let old = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play))
        XCTAssertNil(old.readOption)
        XCTAssertNil(old.chartedHandoff)
        var game = GameRecord(homeID: 0, awayID: 1)
        game.append(old)
        var combined = try XCTUnwrap(game.players[back.id])
        XCTAssertNil(combined.rushUsage)
        play.chartedHandoff = true
        var modern = GameRecord(homeID: 0, awayID: 1)
        modern.append(play)
        combined.add(try XCTUnwrap(modern.players[back.id]))
        XCTAssertEqual(combined.rushes, 2)
        XCTAssertEqual(combined.rushUsage?.runs[.handoff]?.carries, 1)
        XCTAssertTrue(combined.rushUsageFacts.contains { $0.contains("uncharted") })
        XCTAssertTrue(combined.historicalQBRushLine?.contains("Uncharted 1 for 5 yd") == true)
    }
}
