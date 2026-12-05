import XCTest
@testable import PersonnelCore

/// The league's elite tier stays small: the top of the scale is hard to grow into, and a prospect's
/// expected prime is the level he was scouted at rather than well above it (#251).
final class TalentLevelTests: XCTestCase {
    func testHighSkillsKeepLessRoomToGrow() throws {
        let game = Career(seed: 25101)
        var low = try XCTUnwrap(game.clubs.flatMap(\.players).first { $0.position == .lb })
        low.age = 22
        var high = low
        low.skills = Skills(power: 70, speed: 70, technique: 70, awareness: 70, hands: 70, stamina: 70)
        high.skills = Skills(power: 90, speed: 90, technique: 90, awareness: 90, hands: 90, stamina: 90)
        // The same player and draws, so only the starting level differs.
        let lowRoom = PlayerCeiling.generate(for: low, leagueSeed: 7).grade(at: .lb) - low.skills.grade(at: .lb)
        let highRoom = PlayerCeiling.generate(for: high, leagueSeed: 7).grade(at: .lb) - high.skills.grade(at: .lb)
        XCTAssertGreaterThan(highRoom, 0)
        XCTAssertLessThan(highRoom, lowRoom * 0.5)
        XCTAssertGreaterThan(PlayerCeiling.headroom(60), PlayerCeiling.headroom(80))
        XCTAssertGreaterThan(PlayerCeiling.headroom(99), 0)
    }

    func testOnlyAFewProspectsInAClassCanBecomeElite() throws {
        var elite = 0, classes = 0
        for seed: UInt64 in [25102, 25103, 25104, 25105] {
            let game = Career(seed: seed)
            let board = try XCTUnwrap(game.draft?.board)
            elite += board.filter { $0.athlete.ceiling!.grade(at: $0.athlete.position) >= 90 }.count
            classes += 1
        }
        let perClass = Double(elite) / Double(classes)
        XCTAssertLessThan(perClass, 12, "A few All-Pro talents a year, not a third of the first two rounds")
        XCTAssertGreaterThan(perClass, 1, "A great prospect still comes along every year")
    }

    /// Growth by 27 from five years of a given playing time, relative to the head start the prospects entered with.
    private func growthOverHeadStart(_ game: Career, snaps: Int) throws -> Double {
        let board = try XCTUnwrap(game.draft?.board)
        let young = board.map(\.athlete).filter { $0.age <= 22 && ![.qb, .k, .p].contains($0.position) }
        XCTAssertGreaterThan(young.count, 60)
        var work = PlayerLine()
        work.snaps = snaps
        var grown = 0.0, expected = 0.0
        for prospect in young {
            var player = prospect, random = RandomSource(seed: 2_510 &+ UInt64(prospect.id))
            while player.age < 27 {
                DevelopmentWork.train(&player, season: work, local: work, plan: game.clubs[0].plan, coach: nil,
                                      shareAway: 0, recovering: false, random: &random)
                player.age += 1
            }
            let entry = prospect.skills.grade(at: prospect.position)
            grown += player.skills.grade(at: prospect.position) - entry
            expected += PlayerCeiling.rookieHeadStart(age: prospect.age, position: prospect.position, level: entry)
        }
        return grown / expected
    }

    func testAProspectsHeadStartIsTheGrowthOfATypicalCareer() throws {
        let game = Career(seed: 25106)
        // A full-time starter every year outgrows his head start, but not by double;
        // a prospect who never gets on the field falls short of it.
        let starter = try growthOverHeadStart(game, snaps: 1_000)
        XCTAssertGreaterThan(starter, 1)
        XCTAssertLessThan(starter, 2)
        XCTAssertLessThan(try growthOverHeadStart(game, snaps: 0), 1)
    }

    func testTheOpeningLeagueHoldsAboutOneTopPlayerPerClub() {
        var top = 0.0, specialists = 0.0, leagues = 0.0
        for seed: UInt64 in [25107, 25108, 25109] {
            let players = Career(seed: seed).clubs.flatMap(\.players)
            top += Double(players.filter { $0.grade >= 90 }.count)
            specialists += Double(players.filter { $0.grade >= 90 && ($0.position == .k || $0.position == .p) }.count)
            leagues += 1
        }
        XCTAssertGreaterThan(top / leagues, 10)
        XCTAssertLessThan(top / leagues, 45, "About one All-Pro level player per club, not three")
        XCTAssertLessThan(specialists, top * 0.25, "Kickers and punters do not crowd the top tier")
    }

    func testTalentThinsAtTheTopAndYoungPlayersHaveNotReachedTheirPrime() {
        XCTAssertEqual(TalentScale.level(75), 75)
        XCTAssertLessThan(TalentScale.level(95) - TalentScale.level(85), 10)
        XCTAssertLessThan(TalentScale.level(95, at: .k), TalentScale.level(95, at: .qb))
        XCTAssertLessThan(PlayerCeiling.entryLevel(prime: 80, age: 21, position: .lb), 75)
        XCTAssertEqual(PlayerCeiling.entryLevel(prime: 80, age: 30, position: .lb), 80)
    }

    func testClassesAndOpeningRostersStartWhereATypicalCareerTakesThemToday() throws {
        var top = 0.0, room = 0.0, prospects = 0.0, young: [Int] = [], prime: [Int] = []
        for seed: UInt64 in [25110, 25111, 25112, 25113] {
            let game = Career(seed: seed)
            let board = try XCTUnwrap(game.draft?.board).map(\.athlete).sorted { $0.grade > $1.grade }
            top += Double(board.prefix(32).map(\.grade).reduce(0, +)) / 32
            for p in board where p.age <= 22 {
                room += try XCTUnwrap(p.ceiling).grade(at: p.position) - p.skills.grade(at: p.position)
                prospects += 1
            }
            for p in game.clubs.flatMap(\.players) {
                if p.age <= 22 { young.append(p.grade) }
                if (27...29).contains(p.age) { prime.append(p.grade) }
            }
        }
        func mean(_ values: [Int]) -> Double { Double(values.reduce(0, +)) / Double(values.count) }
        // The best 32 prospects enter as mid-70s rookies, not ready-made stars.
        XCTAssertLessThan(top / 4, 77)
        XCTAssertGreaterThan(top / 4, 70)
        // A young prospect's room is a typical career's growth, not a leap to the top tier.
        XCTAssertLessThan(room / prospects, 15.5)
        XCTAssertGreaterThan(room / prospects, 8)
        // Young opening players have not yet grown into the prime their age group reaches.
        XCTAssertLessThan(mean(young), mean(prime) - 4)
    }
}
