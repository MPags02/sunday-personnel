import XCTest
@testable import PersonnelCore

/// Age lowers a veteran's ceiling by position, and his skills follow it down (#250).
final class AgingTests: XCTestCase {
    private func veteran(_ game: Career, at position: Position, age: Int) throws -> Athlete {
        var player = try XCTUnwrap(game.clubs.flatMap(\.players).first { $0.position == position })
        player.age = age
        player.skills = Skills(power: 86, speed: 86, technique: 86, awareness: 86, hands: 86, stamina: 86)
        player.ceiling = player.skills
        return player
    }

    private func starterLine() -> PlayerLine {
        var line = PlayerLine()
        line.snaps = 1_000
        return line
    }

    /// The overall change over one offseason as a full-time starter, averaged over many years' luck.
    private func averageChange(_ game: Career, at position: Position, age: Int, years: UInt64 = 48) throws -> Double {
        let start = try veteran(game, at: position, age: age)
        var total = 0.0
        for seed in 1...years {
            var player = start, random = RandomSource(seed: 250 &+ seed)
            DevelopmentWork.train(&player, season: starterLine(), local: starterLine(), plan: game.clubs[0].plan, coach: nil,
                                  shareAway: 0, recovering: false, random: &random)
            total += player.skills.grade(at: position) - start.skills.grade(at: position)
        }
        return total / Double(years)
    }

    func testBacksDeclineFirstAndPassersAndKickersLast() throws {
        let game = Career(seed: 25001)
        let back = try averageChange(game, at: .rb, age: 30)
        let corner = try averageChange(game, at: .cb, age: 30)
        let tackle = try averageChange(game, at: .ot, age: 30)
        let passer = try averageChange(game, at: .qb, age: 30)
        let kicker = try averageChange(game, at: .k, age: 30)
        XCTAssertLessThan(back, corner)
        XCTAssertLessThan(corner, tackle)
        XCTAssertLessThan(tackle, passer + 1e-9)
        XCTAssertLessThan(back, -2, "A 30-year-old back at his ceiling should fall off clearly")
        XCTAssertGreaterThan(passer, -0.5, "A 30-year-old passer is still in his prime")
        XCTAssertGreaterThan(kicker, -0.5)
    }

    func testDeclineSpeedsUpWithAge() throws {
        let game = Career(seed: 25002)
        for position in [Position.wr, .edge, .og, .qb] {
            let onset = Aging.profile(position).onset
            let early = try averageChange(game, at: position, age: onset + 1)
            let late = try averageChange(game, at: position, age: onset + 4)
            XCTAssertLessThan(late, early - 1, "\(position)")
        }
    }

    func testAgeLowersTheCeilingForGoodAndSparesYoungPlayers() throws {
        let game = Career(seed: 25003)
        var young = try veteran(game, at: .wr, age: 25)
        var random = RandomSource(seed: 1)
        DevelopmentWork.train(&young, season: starterLine(), local: starterLine(), plan: nil, coach: nil,
                              shareAway: 0, recovering: false, random: &random)
        XCTAssertEqual(young.ceiling, Skills(power: 86, speed: 86, technique: 86, awareness: 86, hands: 86, stamina: 86))

        var old = try veteran(game, at: .wr, age: 32)
        random = RandomSource(seed: 1)
        DevelopmentWork.train(&old, season: starterLine(), local: starterLine(), plan: nil, coach: nil,
                              shareAway: 0, recovering: false, random: &random)
        let ceiling = try XCTUnwrap(old.ceiling)
        XCTAssertLessThan(ceiling.speed, 86)
        XCTAssertLessThan(ceiling.speed - 86, ceiling.awareness - 86, "The body goes before the mind")
        for key: WritableKeyPath<Skills, Double> in [\.power, \.speed, \.technique, \.awareness, \.hands, \.stamina] {
            XCTAssertLessThanOrEqual(old.skills[keyPath: key], ceiling[keyPath: key] + 1e-9)
        }
    }

    func testAPlayerWhoNeverReachedHisCeilingStillAges() throws {
        let game = Career(seed: 25004)
        var player = try veteran(game, at: .cb, age: 33)
        player.ceiling = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 99, stamina: 99)
        let before = player.skills.grade(at: .cb)
        var random = RandomSource(seed: 4)
        DevelopmentWork.train(&player, season: PlayerLine(), local: PlayerLine(), plan: nil, coach: nil,
                              shareAway: 0, recovering: false, random: &random)
        XCTAssertLessThan(player.skills.grade(at: .cb), before - 1)
    }

    func testAGoodYearLetsARareVeteranHoldOn() {
        // Luck spreads one year's loss from a quarter to about twice the expected amount.
        for position in Position.allCases {
            let lucky = Aging.skillLosses(age: 33, position: position, luck: 0)
            let unlucky = Aging.skillLosses(age: 33, position: position, luck: 1)
            let expected = Aging.expectedLoss(age: 33, position: position)
            XCTAssertEqual(lucky.grade(at: position), expected * 0.25, accuracy: 1e-9)
            XCTAssertEqual(unlucky.grade(at: position), expected * 1.75, accuracy: 1e-9)
        }
        XCTAssertEqual(Aging.expectedLoss(age: 26, position: .rb), 0)
        XCTAssertEqual(Aging.expectedLoss(age: 31, position: .qb), 0)
    }
}
