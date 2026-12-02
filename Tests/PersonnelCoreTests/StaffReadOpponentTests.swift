import Foundation
import XCTest
@testable import PersonnelCore

/// Judgments about an opponent's players use the observing club's staff read (#243): the weekly
/// plan's protection note, the coordinator's first read and the kickoff's aim. Play outcomes still
/// come from the players' true skills.
final class StaffReadOpponentTests: XCTestCase {
    private func even(_ level: Double) -> Skills {
        Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: 90)
    }

    /// The protection note on the GM's weekly plan picks and weighs the opposing rusher by the
    /// staff's read of him. The physical matchup is unchanged.
    func testTheWeeklyProtectionNoteWeighsTheRusherByTheStaffRead() throws {
        var career = Career(seed: 51_832)
        try career.acceptJob(career.openings[0])
        var misread = 0
        for fixture in career.schedule.prefix(16) {
            for (club, rival) in [(fixture.home, fixture.away), (fixture.away, fixture.home)] {
                let plan = career.weeklyPlan(for: club, against: rival)
                guard let duel = plan.protectionMatchup else { continue }
                let read = career.staffSkills(of: duel.rusher, for: club)
                let expected = duel.lane == .edge ? read.edgeRush : read.interiorRush
                let hidden = duel.lane == .edge ? duel.rusher.skills.edgeRush : duel.rusher.skills.interiorRush
                XCTAssertEqual(duel.rush, expected, accuracy: 1e-9)
                if abs(expected - hidden) > 1e-6 { misread += 1 }
                // The named rusher is the opponent's real player, never a copy carrying the read.
                XCTAssertEqual(career.clubs[rival].players.first { $0.id == duel.rusher.id }?.skills, duel.rusher.skills)
            }
        }
        XCTAssertGreaterThan(misread, 0)
    }

    /// The planned duels carry the read rush. The duels a play uses keep the true rush.
    func testThePlannedProtectionDuelUsesTheReadAndThePlayUsesTheTrueSkills() throws {
        let league = Career(seed: 51_832)
        var offense = league.clubs[0]
        let defense = try AvailableRoster(league.clubs[1])
        offense.plan.opponentRead = Dictionary(uniqueKeysWithValues: league.clubs[1].players.map { ($0.id, even(20)) })
        let group = Formation(attackers: try AvailableRoster(offense), defenders: defense, nickel: false, heavy: false,
                              targetDraw: 0, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        XCTAssertEqual(group.plannedEdgeMatchup.rush, even(20).edgeRush, accuracy: 1e-9)
        XCTAssertEqual(group.edgeMatchup.rush, group.edge.skills.edgeRush, accuracy: 1e-9)
        for center in [false, true] {
            let planned = group.plannedInteriorMatchup(overCenter: center), actual = group.interiorMatchup(overCenter: center)
            XCTAssertEqual(planned.rusher.id, actual.rusher.id)
            XCTAssertEqual(planned.rush, even(20).interiorRush, accuracy: 1e-9)
            XCTAssertEqual(actual.rush, actual.rusher.skills.interiorRush, accuracy: 1e-9)
        }
    }

    /// The coordinator calls the first read against the opposing markers as his staff reads them.
    func testTheFirstReadWeighsTheOpposingMarkersByTheStaffRead() throws {
        let league = Career(seed: 64_513)
        let defenders = try AvailableRoster(league.clubs[1])
        func calls(read: (Athlete) -> Skills?) throws -> [Int: Int] {
            var club = league.clubs[0]
            var opponentRead: [Int: Skills] = [:]
            for player in league.clubs[1].players { opponentRead[player.id] = read(player) }
            club.plan.opponentRead = opponentRead.isEmpty ? nil : opponentRead
            let attackers = try AvailableRoster(club)
            var result = [Int: Int]()
            for trial in 0..<250 {
                var group = Formation(attackers: attackers, defenders: defenders, nickel: true, heavy: false,
                                      targetDraw: (Double(trial) + 0.5) / 250, leftEdge: true,
                                      offensiveWear: [:], defensiveWear: [:])
                group.callFirstRoute(for: .quick)
                result[group.target.slot(in: group.offense), default: 0] += 1
            }
            return result
        }
        let unit = Formation(attackers: try AvailableRoster(league.clubs[0]), defenders: defenders, nickel: true,
                             heavy: false, targetDraw: 0, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        let boundary = unit.defense[7].id
        let hidden = try calls { _ in nil }
        let exact = try calls { $0.skills }
        let weak = try calls { $0.id == boundary ? self.even(20) : $0.skills }
        let strong = try calls { $0.id == boundary ? self.even(99) : $0.skills }
        XCTAssertEqual(exact, hidden)
        XCTAssertGreaterThan(weak[7, default: 0], hidden[7, default: 0])
        XCTAssertLessThan(strong[7, default: 0], hidden[7, default: 0])
    }

    /// The kicking team aims away from the returner it reads as more dangerous.
    func testTheKickoffAimFollowsTheKickingTeamsReadOfTheReturners() throws {
        var team = Career(seed: 38_081).clubs[0]
        for index in team.players.indices {
            team.players[index].skills = even(48)
            team.players[index].weeksOut = 0
        }
        let backs = team.players.indices.filter { team.players[$0].position == .rb }
        let corners = team.players.indices.filter { team.players[$0].position == .cb }
        team.players[backs[2]].skills = Skills(power: 94, speed: 96, technique: 60, awareness: 72, hands: 59, stamina: 80)
        team.players[corners[3]].skills = even(99)
        let squad = try AvailableRoster(team)
        let kicker = try AvailableRoster(Career(seed: 38_081).clubs[1]).specialist(.k)
        let base = squad.kickoffReceivers(wear: [:], kicker: kicker, seed: 1)
        let first = base.fielding.id, second = try XCTUnwrap(base.partner).id
        func fieldedByFirst(_ read: [Int: Skills]?) -> Int {
            (UInt64(1)...400).filter {
                squad.kickoffReceivers(wear: [:], kicker: kicker, kickingRead: read, seed: $0).fielding.id == first
            }.count
        }
        let hidden = fieldedByFirst(nil)
        let exact = fieldedByFirst(Dictionary(uniqueKeysWithValues: team.players.map { ($0.id, $0.skills) }))
        let feared = fieldedByFirst([first: even(99), second: even(30)])
        let dismissed = fieldedByFirst([first: even(30), second: even(99)])
        XCTAssertEqual(exact, hidden)
        XCTAssertLessThan(feared, dismissed)
    }

    /// The regular-season game passes the kicking team's read to the kickoff.
    func testAnExactReadStillPlaysTheSameGame() throws {
        let league = Career(seed: 64_513)
        var home = league.clubs[1], away = league.clubs[0]
        var plain: [GameRecord] = [], read: [GameRecord] = []
        for seed in 1...3 as ClosedRange<UInt64> {
            var game = try FootballGame(home: home, away: away, seed: seed)
            plain.append(game.finish())
        }
        home.plan.opponentRead = Dictionary(uniqueKeysWithValues: away.players.map { ($0.id, $0.skills) })
        away.plan.opponentRead = Dictionary(uniqueKeysWithValues: home.players.map { ($0.id, $0.skills) })
        for seed in 1...3 as ClosedRange<UInt64> {
            var game = try FootballGame(home: home, away: away, seed: seed)
            read.append(game.finish())
        }
        XCTAssertEqual(plain.map(\.events), read.map(\.events))
    }

    /// The punter aims away from a returner only as fast as the punting staff reads him.
    func testThePuntAimFollowsTheReadOfTheReturnersSpeed() {
        let club = Career(seed: 1904).clubs[0]
        let punter = club.depth(at: .p)[0], runner = club.depth(at: .wr)[0]
        func avoided(_ speed: Double?) -> Int {
            (UInt64(0)..<2048).filter {
                PuntPlacement.flight(punter: punter, returner: runner, returnerSpeed: speed, gunnerSpeed: 70, recentReturns: 0,
                                     distance: 47, spot: 30, directional: false, protectingLead: false, seed: $0).chart.aim == .avoidReturn
            }.count
        }
        XCTAssertEqual(avoided(runner.skills.speed), avoided(nil))
        XCTAssertGreaterThan(avoided(99), avoided(60))
    }

    /// The return unit sends its help toward the gunner it reads as the bigger threat.
    func testTheReturnUnitHelpsAgainstTheGunnerItReadsAsTheThreat() throws {
        let clubs = Career(seed: 1904).clubs
        let kicking = try AvailableRoster(clubs[0]), receiving = try AvailableRoster(clubs[1])
        let coverage = kicking.specialTeams(.puntCoverage, specialist: kicking.specialist(.p), wear: [:])
        let runner = receiving.returner(for: .punt)
        let returning = receiving.specialTeams(.puntReturn, specialist: runner, wear: [:])
        func leftOnly(_ read: @escaping (Athlete) -> Skills) -> Int {
            (UInt64(0)..<2048).filter {
                let help = PuntRelease.assignments(coverage: coverage, returning: returning, spot: 20, aggression: 0.5, read: read, seed: $0)
                return help.left && !help.right
            }.count
        }
        let left = coverage[2].id
        XCTAssertEqual(leftOnly { $0.skills }, (UInt64(0)..<2048).filter {
            let help = PuntRelease.assignments(coverage: coverage, returning: returning, spot: 20, aggression: 0.5, seed: $0)
            return help.left && !help.right
        }.count)
        let feared = leftOnly { $0.id == left ? self.even(99) : self.even(40) }
        let dismissed = leftOnly { $0.id == left ? self.even(40) : self.even(99) }
        XCTAssertGreaterThan(feared, dismissed)
    }

    /// The blocking call weighs the opposing edge and tackle by the staff read.
    func testTheBlockingCallWeighsTheOpposingFrontByTheStaffRead() throws {
        let clubs = Career(seed: 80_711).clubs
        let defense = try AvailableRoster(clubs[5])
        func wides(_ read: Skills?) throws -> Int {
            var team = clubs[3]
            team.plan.offense = .zone
            if let read { team.plan.opponentRead = Dictionary(uniqueKeysWithValues: clubs[5].players.map { ($0.id, read) }) }
            let group = Formation(attackers: try AvailableRoster(team), defenders: defense, nickel: true, heavy: false,
                                  targetDraw: 0.5, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
            return (0..<1000).filter {
                HandoffConcept.call(for: team.plan, in: group, front: nil, draw: (Double($0) + 0.5) / 1000) == .wideZone
            }.count
        }
        // A front read as stout inside and soft on the edge invites the stretch. The reverse does not.
        let softEdge = try wides(Skills(power: 99, speed: 20, technique: 99, awareness: 60, hands: 40, stamina: 90))
        let strongEdge = try wides(Skills(power: 20, speed: 99, technique: 20, awareness: 60, hands: 40, stamina: 90))
        XCTAssertGreaterThan(softEdge, strongEdge)
    }

    /// The short fourth-down call weighs the opposing tackle by the staff read.
    func testTheShortFourthDownCallWeighsTheOpposingTackleByTheStaffRead() throws {
        let career = Career(seed: 78_450)
        let defense = try AvailableRoster(career.clubs[19])
        let tackle = try XCTUnwrap(defense.byPosition[.dt]?.first)
        func keeps(_ read: Skills?) throws -> Int {
            var club = career.clubs[7]
            club.plan.aggression = 0.60
            club.plan.fourthDownWillingness = nil
            if let read { club.plan.opponentRead = [tackle.id: read] }
            let offense = try AvailableRoster(club)
            return (0..<1000).filter {
                club.plan.keepShortDrive(spot: 40, distance: 1, margin: 0, quarter: 2, seconds: 600, timeouts: 3,
                                         opponentTimeouts: 3, kicker: Placekicking(offense.placekicker), offense: offense,
                                         defense: defense, draw: (Double($0) + 0.5) / 1000)
            }.count
        }
        XCTAssertEqual(try keeps(tackle.skills), try keeps(nil))
        XCTAssertGreaterThan(try keeps(even(20)), try keeps(even(99)))
    }
}

private extension Athlete {
    func slot(in unit: [Athlete]) -> Int { unit.firstIndex { $0.id == id } ?? -1 }
}
