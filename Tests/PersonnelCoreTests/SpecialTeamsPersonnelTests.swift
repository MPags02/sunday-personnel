import Foundation
import XCTest
@testable import PersonnelCore

final class SpecialTeamsPersonnelTests: XCTestCase {
    func testTheKickOperationAndTravelingUnitsAssignDifferentJobs() throws {
        let team = Career(seed: 33_801).clubs[0]
        var roster = try AvailableRoster(team)
        let kicker = roster.specialist(.k), punter = roster.specialist(.p)
        let reserveCenter = team.depth(at: .c)[1]
        let protection = roster.specialTeams(.kickProtection, specialist: kicker)
        XCTAssertEqual(protection.prefix(3).map(\.id), [kicker.id, punter.id, reserveCenter.id])
        XCTAssertGreaterThanOrEqual(protection.filter { $0.position == .og }.count, 2)
        XCTAssertGreaterThanOrEqual(protection.filter { $0.position == .ot }.count, 2)
        XCTAssertFalse(roster.specialTeams(.kickRush).contains { [.c, .qb, .k, .p].contains($0.position) })
        let punt = roster.specialTeams(.puntCoverage, specialist: punter)
        XCTAssertEqual(punt[1].id, reserveCenter.id)
        XCTAssertEqual(punt[SpecialTeamsUnit.puntGunnerSlots].map(\.position), [.cb, .wr])
        let kickCoverage = roster.specialTeams(.kickoffCoverage, specialist: kicker)
        let kickReturn = roster.specialTeams(.kickoffReturn, specialist: roster.returner)
        let puntReturn = roster.specialTeams(.puntReturn, specialist: roster.returner)
        for unit in [kickCoverage, kickReturn, puntReturn] {
            XCTAssertFalse(unit.contains { $0.id == reserveCenter.id })
            XCTAssertGreaterThanOrEqual(unit.filter { [.s, .cb, .lb].contains($0.position) }.count, 4)
        }
        XCTAssertLessThanOrEqual(kickReturn.filter { [.og, .ot].contains($0.position) }.count, 1)
        var mobile = team
        let guardID = team.depth(at: .og)[2].id
        let index = try XCTUnwrap(mobile.players.firstIndex { $0.id == guardID })
        mobile.players[index].skills = Skills(power: 99, speed: 99, technique: 99, awareness: 80, hands: 60, stamina: 80)
        let mobileRoster = try AvailableRoster(mobile)
        let trained = mobileRoster.specialTeams(.kickoffReturn, specialist: mobileRoster.returner)
        XCTAssertEqual(trained.last?.id, guardID)
        XCTAssertTrue(roster.withdraw(kicker))
        let backup = roster.specialTeams(.kickProtection, specialist: roster.specialist(.k))
        XCTAssertEqual(backup[0].id, punter.id)
        XCTAssertEqual(backup[1].id, team.depth(at: .qb)[1].id)
        XCTAssertEqual(Set(backup.map(\.id)).count, 11)
        XCTAssertEqual(roster.club.players, team.players)
    }

    func testBoxSnapsReconcileWithTheScoringTeamAndALegacyUnchartedTry() throws {
        let career = Career(seed: 338)
        let home = career.clubs[0], away = career.clubs[1]
        let teams = Dictionary(uniqueKeysWithValues: [home, away].flatMap { club in club.players.map { ($0.id, club.id) } })
        var tries = 0, defensiveTries = 0, legacyChecked = false
        for seed in 1...12 {
            var match = try FootballGame(home: home, away: away, seed: UInt64(seed))
            let game = match.finish()
            var snaps = [Int: Int](), kickingSnaps = [Int: Int](), points = [Int: Int]()
            for event in game.events {
                points[home.id, default: 0] += event.points(for: home.id)
                points[away.id, default: 0] += event.points(for: away.id)
                let special = [PlayKind.punt, .kickoff, .fieldGoal, .missedKick].contains(event.kind)
                for id in event.offensiveUnit + event.defensiveUnit {
                    snaps[id, default: 0] += 1
                    if special { kickingSnaps[id, default: 0] += 1 }
                }
                if let unit = event.scrimmageTry {
                    for id in unit.offense + unit.defense { snaps[id, default: 0] += 1 }
                }
                guard let kicker = event.extraPointKickerID else {
                    XCTAssertNil(event.extraPointPersonnel)
                    continue
                }
                let unit = try XCTUnwrap(event.extraPointPersonnel), scorer = try XCTUnwrap(event.scoringTeam)
                tries += 1
                if scorer != event.offenseID { defensiveTries += 1 }
                XCTAssertEqual(unit.kicking.first, kicker)
                XCTAssertEqual(Set(unit.kicking).count, 11)
                XCTAssertEqual(Set(unit.rushing).count, 11)
                XCTAssertTrue(unit.kicking.allSatisfy { teams[$0] == scorer })
                XCTAssertTrue(unit.rushing.allSatisfy { teams[$0] != nil && teams[$0] != scorer })
                for id in unit.kicking + unit.rushing {
                    snaps[id, default: 0] += 1
                    kickingSnaps[id, default: 0] += 1
                }
                if !legacyChecked {
                    var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(event)) as? [String: Any])
                    fields.removeValue(forKey: "extraPointPersonnel")
                    let legacy = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject: fields))
                    var archived = GameRecord(homeID: home.id, awayID: away.id)
                    archived.append(legacy)
                    XCTAssertEqual(archived.players[kicker]?.kickScoring?.extraPointAttempts, 1)
                    XCTAssertEqual(archived.players.values.reduce(0) { $0 + $1.snaps },
                                   event.offensiveUnit.count + event.defensiveUnit.count)
                    legacyChecked = true
                }
            }
            XCTAssertEqual(points[home.id, default: 0], game.homePoints)
            XCTAssertEqual(points[away.id, default: 0], game.awayPoints)
            for (id, line) in game.players {
                XCTAssertEqual(line.snaps, snaps[id, default: 0])
                XCTAssertEqual(line.specialSnaps ?? 0, kickingSnaps[id, default: 0])
            }
        }
        XCTAssertGreaterThan(tries, 0)
        XCTAssertGreaterThan(defensiveTries, 0)
    }
}
