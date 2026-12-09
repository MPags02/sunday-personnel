import XCTest
@testable import PersonnelCore

/// A new league opens with the ages a league keeps, and its veterans have already aged (#588).
final class OpeningLeagueTests: XCTestCase {
    private func openingPlayers() -> [Athlete] {
        [58801, 58802, 58803, 58804].flatMap { Career(seed: $0).clubs.flatMap(\.players) }
    }

    func testEveryAgeSampleCoversItsDraws() {
        for position in Position.allCases {
            let sample = OpeningAges.league(position)
            XCTAssertGreaterThan(Double(sample.counts.last ?? 0), Double(OpeningAges.sample(position).counts.last ?? 0))
            XCTAssertEqual(sample.age(at: 0), sample.youngest)
            XCTAssertEqual(sample.age(at: sample.total - 1), sample.youngest + sample.counts.count - 1)
            XCTAssertGreaterThan(sample.counts.last ?? 0, 0)
        }
    }

    func testMostOfANewLeagueIsUnderThirty() {
        let players = openingPlayers()
        let old = Double(players.filter { $0.age >= 30 }.count) / Double(players.count)
        XCTAssertGreaterThan(old, 0.15)
        XCTAssertLessThan(old, 0.33, "About one opening player in four is 30 or older, not two in five")
        XCTAssertLessThan(Double(players.filter { $0.age >= 33 }.count) / Double(players.count), 0.14)
    }

    func testFewOpeningStarsAreStillYoung() {
        let players = openingPlayers().filter { ![.qb, .k, .p].contains($0.position) }
        func stars(_ ages: ClosedRange<Int>) -> Double {
            let group = players.filter { ages.contains($0.age) }
            return Double(group.filter { $0.grade >= 85 }.count) / Double(group.count)
        }
        XCTAssertGreaterThan(stars(20...24), 0)
        XCTAssertLessThan(stars(20...24), stars(25...30) * 0.5, "The young are unproven; the prime group has been sorted")
    }

    func testPassersAndKickersAreTheOldestGroups() {
        let players = openingPlayers()
        func meanAge(_ positions: Set<Position>) -> Double {
            let group = players.filter { positions.contains($0.position) }
            return Double(group.reduce(0) { $0 + $1.age }) / Double(group.count)
        }
        XCTAssertGreaterThan(meanAge([.qb]), meanAge([.wr, .cb, .lb, .rb]) + 1)
        XCTAssertGreaterThan(meanAge([.k, .p]), meanAge([.wr, .cb, .lb, .rb]) + 1)
    }

    func testAVeteranOpensWithTheLossesHisPositionHasTakenByHisAge() {
        for position in Position.allCases {
            let onset = Aging.profile(position).onset
            XCTAssertEqual(Aging.lossesSoFar(age: onset, position: position).grade(at: position), 0)
            let two = Aging.lossesSoFar(age: onset + 2, position: position)
            let five = Aging.lossesSoFar(age: onset + 5, position: position)
            XCTAssertEqual(two.grade(at: position),
                           Aging.expectedLoss(age: onset, position: position) + Aging.expectedLoss(age: onset + 1, position: position),
                           accuracy: 0.001)
            XCTAssertGreaterThan(five.grade(at: position), two.grade(at: position) * 2)
            XCTAssertGreaterThan(five.speed, five.awareness, "The body goes first")
        }
    }

    func testOpeningVeteransPastTheirOnsetRateBelowPlayersInTheirPrime() {
        let players = openingPlayers().filter { ![.qb, .k, .p].contains($0.position) }
        func mean(_ group: [Athlete]) -> Double { Double(group.reduce(0) { $0 + $1.grade }) / Double(group.count) }
        let prime = players.filter { (26...28).contains($0.age) }
        let old = players.filter { $0.age >= Aging.profile($0.position).onset + 3 }
        XCTAssertGreaterThan(old.count, 50)
        XCTAssertLessThan(mean(old), mean(prime) - 2)
    }
}
