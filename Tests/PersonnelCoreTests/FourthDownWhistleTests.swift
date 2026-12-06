import XCTest
@testable import PersonnelCore

final class FourthDownWhistleTests: XCTestCase {
    func testRareFourthDownChoicesCanBeSnappedOrFlaggedWithTheUsualFoulRate() throws {
        // The whistle reads only its own stream, so a coach's low-probability choice is flagged at the usual rate.
        let career = Career(seed: 78450)
        let offense = Array(career.clubs[7].players.filter { $0.position != .k && $0.position != .p }.prefix(11))
        let defense = Array(career.clubs[19].players.filter { [.edge, .dt, .lb, .cb, .s].contains($0.position) }.prefix(11))
        let snap = PreSnapFoul.Snap(down: 4, toGo: 1, yardsToGoal: 55, twoMinute: false, road: false)
        var random = RandomSource(seed: 7286)
        var flags = 0, choices = 0, choiceFlags = 0
        for _ in 0..<40_000 {
            let choice = random.unit(), state = random.state
            let foul = PreSnapFoul.resolve(offense: offense, defense: defense, snap: snap, seed: state) != nil
            if foul { flags += 1 }
            if choice < 0.025 {
                choices += 1
                if foul { choiceFlags += 1 }
            }
        }
        XCTAssertTrue((0.02...0.10).contains(Double(flags) / 40_000))
        XCTAssertGreaterThan(choiceFlags, 0)
        XCTAssertGreaterThan(choices - choiceFlags, 850)
        XCTAssertLessThan(abs(Double(choiceFlags) / Double(choices) - Double(flags) / 40_000), 0.03)
    }

    func testPreSnapFoulsAreChargedToPlayersOnTheFieldAndRiseOnLateDowns() {
        let career = Career(seed: 78450)
        let offense = Array(career.clubs[7].players.filter { $0.position != .k && $0.position != .p }.prefix(11))
        let defense = Array(career.clubs[19].players.filter { [.edge, .dt, .lb, .cb, .s].contains($0.position) }.prefix(11))
        let onField = Set((offense + defense).map(\.id))
        func rate(down: Int) -> Double {
            let snap = PreSnapFoul.Snap(down: down, toGo: 6, yardsToGoal: 60, twoMinute: false, road: true)
            return PreSnapFoul.chances(offense: offense, defense: defense, snap: snap).reduce(0) { $0 + $1.chance }
        }
        XCTAssertGreaterThan(rate(down: 3), rate(down: 1) * 1.4)
        let snap = PreSnapFoul.Snap(down: 1, toGo: 10, yardsToGoal: 70, twoMinute: false, road: false)
        for seed in UInt64(1)...20_000 {
            guard let foul = PreSnapFoul.resolve(offense: offense, defense: defense, snap: snap, seed: seed) else { continue }
            if let player = foul.playerID { XCTAssertTrue(onField.contains(player)) } else { XCTAssertEqual(foul.kind, .tooManyMen) }
        }
    }

    func testAConservativeStaffGetsALegalFourthDownSnap() throws {
        let career = Career(seed: 78450)
        var home = career.clubs[7], away = career.clubs[19]
        home.plan.fourthDownWillingness = 0.025
        away.plan.fourthDownWillingness = 0.025
        for seed in 1...500 {
            var game = try FootballGame(home: home, away: away, seed: UInt64(seed))
            for p in game.finish().events where p.quarter <= 3 && (40..<50).contains(p.spot)
                && p.down == 4 && (1...2).contains(p.toGo) && (p.quarter != 2 || p.seconds > 8) {
                if p.pass != nil || p.kind == .run {
                    XCTAssertEqual(p.offensiveUnit.count, 11)
                    XCTAssertEqual(p.defensiveUnit.count, 11)
                    return
                }
            }
        }
        XCTFail("Neither staff took a legal short fourth-down snap in its own half.")
    }
}
