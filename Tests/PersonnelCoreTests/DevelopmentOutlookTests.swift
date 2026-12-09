import XCTest
@testable import PersonnelCore

/// The development outlook reads a player's situation the way the observing club sees it (#269).
final class DevelopmentOutlookTests: XCTestCase {
    /// Across a league, players a club labels Fast gain more over the next offseason than those it labels Slow,
    /// and players it labels Declining lose ground.
    func testFastPlayersGainMoreThanSlowOnesOverTheNextOffseason() throws {
        var changes: [DevelopmentOutlook.Pace: [Double]] = [:]
        for seed in [26901, 26902] as [UInt64] {
            var game = Career(seed: seed)
            try game.acceptJob(game.openings[0])
            try game.advanceWeek()
            var labels: [Int: (pace: DevelopmentOutlook.Pace, grade: Double, club: Int)] = [:]
            for club in game.clubs {
                for player in club.players {
                    let outlook = try XCTUnwrap(game.developmentOutlook(of: player, observer: club.id))
                    labels[player.id] = (outlook.pace, player.skills.grade(at: player.position), club.id)
                }
            }
            while !game.seasonEnded { try game.advanceWeek() }
            try game.openRetention()
            for club in game.clubs {
                for player in club.players {
                    guard let before = labels[player.id], before.club == club.id else { continue }
                    changes[before.pace, default: []].append(player.skills.grade(at: player.position) - before.grade)
                }
            }
        }
        func mean(_ pace: DevelopmentOutlook.Pace) -> Double {
            let values = changes[pace] ?? []
            return values.reduce(0, +) / Double(max(1, values.count))
        }
        for pace in DevelopmentOutlook.Pace.allCases {
            XCTAssertGreaterThan(changes[pace]?.count ?? 0, 20, "\(pace)")
            print("outlook \(pace.rawValue): \(changes[pace]?.count ?? 0) players, mean change \(String(format: "%.2f", mean(pace)))")
        }
        XCTAssertGreaterThan(mean(.fast), mean(.steady))
        XCTAssertGreaterThan(mean(.fast), mean(.slow) + 1)
        XCTAssertLessThan(mean(.declining), 0)
        XCTAssertLessThan(mean(.declining), mean(.steady))
    }

    /// A club reads its own players' current overall exactly and everyone else's through its staff, and the room
    /// it sees always comes from its own potential read.
    func testOwnPlayersAreReadExactlyAndOthersThroughTheStaff() throws {
        let game = Career(seed: 26903)
        let own = try XCTUnwrap(game.clubs[0].players.first { $0.age <= 24 })
        let ownSituation = try XCTUnwrap(game.developmentSituation(of: own, observer: 0))
        XCTAssertEqual(ownSituation.current, own.skills.grade(at: own.position))
        XCTAssertEqual(ownSituation.potential, game.potentialRead(of: own, observer: 0))
        let rival = try XCTUnwrap(game.clubs[1].players.first { $0.age <= 24 })
        let rivalSituation = try XCTUnwrap(game.developmentSituation(of: rival, observer: 0))
        XCTAssertEqual(rivalSituation.current, Double(game.staffGrade(of: rival, for: 0)))
        XCTAssertEqual(rivalSituation.potential, game.potentialRead(of: rival, observer: 0))

        for player in [own, rival] {
            let read = try XCTUnwrap(game.playerDevelopmentRead(of: player, observer: 0))
            XCTAssertEqual(read.potential, game.potentialRead(of: player, observer: 0))
            XCTAssertEqual(read.outlook, game.developmentOutlook(of: player, observer: 0))
            XCTAssertEqual(read.drivers, game.developmentDrivers(of: player, observer: 0))
        }
    }

    /// The GM can change an outlook by playing a young player.
    func testPromotingAYoungReserveSpeedsHisOutlook() throws {
        var game = Career(seed: 26904)
        let club = 0
        let young = try XCTUnwrap(Position.allCases.lazy.compactMap { position -> Athlete? in
            let depth = game.clubs[club].depth(at: position)
            let jobs = position.startingJobs(in: game.clubs[club].plan)
            guard depth.count > jobs + 1 else { return nil }
            return depth.dropFirst(jobs + 1).first { $0.age <= 23 }
        }.first)
        let benched = try XCTUnwrap(game.developmentSituation(of: young, observer: club))
        XCTAssertEqual(benched.role, .reserve)
        XCTAssertTrue(try XCTUnwrap(game.developmentOutlook(of: young, observer: club)).reason.contains("few snaps"))
        game.clubs[club].move(young.id, to: 0)
        let starting = try XCTUnwrap(game.developmentSituation(of: young, observer: club))
        XCTAssertEqual(starting.role, .starter)
        XCTAssertGreaterThan(starting.expectedChange, benched.expectedChange)
        XCTAssertTrue(try XCTUnwrap(game.developmentOutlook(of: young, observer: club)).reason.contains("starting snaps"))
    }

    func testAnAgingBackIsDecliningAndAPrimeVeteranHoldsSteady() {
        let read = PotentialRead(low: 80, high: 80, peaked: true)
        let back = DevelopmentSituation(age: 31, position: .rb, current: 80, potential: read, role: .starter,
                                        teaching: 1, strongCoach: false, weakCoach: false, mentor: nil, roleFit: 1)
        XCTAssertEqual(back.pace, .declining)
        XCTAssertTrue(back.reason.contains("start to slip"))
        let tackle = DevelopmentSituation(age: 28, position: .ot, current: 80, potential: read, role: .starter,
                                          teaching: 1, strongCoach: false, weakCoach: false, mentor: nil, roleFit: 1)
        XCTAssertEqual(tackle.pace, .steady)
        let rookie = DevelopmentSituation(age: 22, position: .ot, current: 68, potential: PotentialRead(low: 78, high: 84, peaked: false),
                                          role: .starter, teaching: 1.15, strongCoach: true, weakCoach: false,
                                          mentor: ("Veteran", 0.06), roleFit: 1)
        XCTAssertEqual(rookie.pace, .fast)
        XCTAssertEqual(rookie.reason, "Age 22, starting snaps, strong development coach, mentor Veteran")
    }
}
