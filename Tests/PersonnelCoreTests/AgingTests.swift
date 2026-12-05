import XCTest
@testable import PersonnelCore

/// Age lowers a veteran's ceiling by position, and his skills follow it down (#250).
final class AgingTests: XCTestCase {
    private func veteran(_ game: Career, at position: Position, age: Int) throws -> Athlete {
        // A player with an ordinary aging profile, so the position's norm shows.
        var player = try XCTUnwrap(game.clubs.flatMap(\.players).first {
            $0.position == position && Aging.onsetShift(longevity: Aging.longevity(of: $0)) <= 0
        })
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

    /// The overall change over one offseason as a full-time starter, averaged over the league's players
    /// at the position, so their own aging profiles average out, and over several years' luck.
    private func averageChange(_ game: Career, at position: Position, age: Int, years: UInt64 = 6) throws -> Double {
        let players = game.clubs.flatMap(\.players).filter { $0.position == position }
        XCTAssertGreaterThanOrEqual(players.count, 32)
        var total = 0.0, count = 0.0
        for original in players {
            var start = original
            start.age = age
            start.skills = Skills(power: 86, speed: 86, technique: 86, awareness: 86, hands: 86, stamina: 86)
            start.ceiling = start.skills
            for seed in 1...years {
                var player = start, random = RandomSource(seed: 250 &+ seed &* 7_919 &+ UInt64(original.id))
                DevelopmentWork.train(&player, season: starterLine(), local: starterLine(), plan: game.clubs[0].plan, coach: nil,
                                      shareAway: 0, recovering: false, random: &random)
                total += player.skills.grade(at: position) - start.skills.grade(at: position)
                count += 1
            }
        }
        return total / count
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

    func testSomePlayersAgeLateAndSlowlyAndKeepThatProfile() {
        let players = Career(seed: 25005).clubs.flatMap(\.players)
        let shifts = players.map { Aging.onsetShift(longevity: Aging.longevity(of: $0)) }
        let late = Double(shifts.filter { $0 >= 3 }.count) / Double(players.count)
        let early = Double(shifts.filter { $0 < 0 }.count) / Double(players.count)
        XCTAssertGreaterThan(late, 0.05, "Late agers like a back still great at 32 exist")
        XCTAssertLessThan(late, 0.2, "But they are the exception")
        XCTAssertGreaterThan(early, 0.3)
        XCTAssertLessThan(early, 0.6)
        // The profile belongs to the player: the same every time, and different between players.
        XCTAssertEqual(players.map(Aging.longevity), players.map(Aging.longevity))
        XCTAssertGreaterThan(Set(players.map { Int(Aging.longevity(of: $0) * 100) }).count, 80)
        XCTAssertLessThan(Aging.slopeFactor(longevity: 1), Aging.slopeFactor(longevity: 0))
        XCTAssertEqual(Aging.expectedLoss(age: 30, position: .rb, longevity: 0.99), 0)
        XCTAssertGreaterThan(Aging.expectedLoss(age: 30, position: .rb, longevity: 0.1), Aging.expectedLoss(age: 30, position: .rb))
    }

    func testALateAgerHoldsUpWhileATypicalPeerDeclines() throws {
        let game = Career(seed: 25006)
        let backs = game.clubs.flatMap(\.players).filter { $0.position == .rb }
        let profile = { (p: Athlete) in Aging.onsetShift(longevity: Aging.longevity(of: p)) }
        let late = try XCTUnwrap(backs.first { profile($0) >= 3 })
        let typical = try XCTUnwrap(backs.first { profile($0) <= 0 })
        func loss(_ original: Athlete) -> Double {
            var total = 0.0
            for seed: UInt64 in 1...24 {
                var player = original
                player.age = 31
                player.skills = Skills(power: 86, speed: 86, technique: 86, awareness: 86, hands: 86, stamina: 86)
                player.ceiling = player.skills
                let before = player.skills.grade(at: .rb)
                var random = RandomSource(seed: 2_506 &+ seed)
                DevelopmentWork.train(&player, season: starterLine(), local: starterLine(), plan: nil, coach: nil,
                                      shareAway: 0, recovering: false, random: &random)
                total += before - player.skills.grade(at: .rb)
            }
            return total / 24
        }
        XCTAssertLessThan(loss(late), loss(typical) - 2)
    }

    /// With a ceiling, a back ages through his ceiling alone. The older backfield wear no longer takes a second
    /// share of his speed and stamina, so a late ager is spared until his own onset.
    func testABackWithACeilingAgesOnlyThroughIt() throws {
        let game = Career(seed: 25007)
        var spared = 0
        for original in game.clubs.flatMap(\.players) where original.position == .rb {
            var player = original
            player.age = Aging.profile(.rb).onset + 1
            guard Aging.expectedLoss(age: player.age, position: .rb, longevity: Aging.longevity(of: player)) == 0,
                  BackfieldDevelopment(player).physicalLoss > 1 else { continue }
            player.skills = Skills(power: 84, speed: 88, technique: 80, awareness: 80, hands: 76, stamina: 86)
            player.ceiling = player.skills
            var random = RandomSource(seed: 25_007 &+ UInt64(player.id))
            let before = player.skills
            DevelopmentWork.train(&player, season: starterLine(), local: starterLine(), plan: nil, coach: nil,
                                  shareAway: 0, recovering: false, random: &random)
            XCTAssertEqual(player.skills.speed, before.speed, accuracy: 0.001, "No aging before his own onset")
            XCTAssertGreaterThanOrEqual(player.skills.stamina, before.stamina - 0.001)
            spared += 1
        }
        XCTAssertGreaterThan(spared, 0, "The league has a late-aging back whose backfield wear has begun")
    }
}
