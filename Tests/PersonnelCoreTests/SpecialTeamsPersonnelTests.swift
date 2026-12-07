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
        // Corners and receivers compete for the two outside jobs (#95).
        XCTAssertTrue(punt[SpecialTeamsUnit.puntGunnerSlots].allSatisfy { [.cb, .wr].contains($0.position) })
        XCTAssertEqual(Set(punt.map(\.id)).count, 11)
        let kickCoverage = roster.specialTeams(.kickoffCoverage, specialist: kicker)
        let kickReturn = roster.specialTeams(.kickoffReturn, specialist: roster.returner(for: .kickoff))
        let puntReturn = roster.specialTeams(.puntReturn, specialist: roster.returner(for: .punt))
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
        let trained = mobileRoster.specialTeams(.kickoffReturn, specialist: mobileRoster.returner(for: .kickoff))
        XCTAssertEqual(trained.last?.id, guardID)
        XCTAssertTrue(roster.withdraw(kicker))
        let backup = roster.specialTeams(.kickProtection, specialist: roster.specialist(.k))
        XCTAssertEqual(backup[0].id, punter.id)
        XCTAssertEqual(backup[1].id, team.depth(at: .qb)[1].id)
        XCTAssertEqual(Set(backup.map(\.id)).count, 11)
        XCTAssertEqual(roster.club.players, team.players)
    }

    func testKickoffCoverageAssignsHealthyReserveBacksOnTheirCoverageMerit() throws {
        var club = Career(seed: 33_801).clubs[0]
        let backs = club.depth(at: .rb)
        let receiver = try XCTUnwrap(club.depth(at: .wr).dropFirst(Position.wr.startingJobs(in: club.plan)).first)
        for index in club.players.indices {
            let id = club.players[index].id
            let ability: Double
            switch id {
            case backs[0].id: ability = 100
            case backs[1].id: ability = 96
            case backs[2].id: ability = 93
            case receiver.id: ability = 90
            default: ability = 55
            }
            club.players[index].skills.speed = ability
            club.players[index].skills.technique = ability
            club.players[index].skills.awareness = ability
            club.players[index].skills.power = ability
        }
        var roster = try AvailableRoster(club)
        let kicker = roster.specialist(.k)
        let first = roster.specialTeams(.kickoffCoverage, specialist: kicker)
        XCTAssertEqual(first.first?.id, kicker.id)
        XCTAssertEqual(first[8...9].map(\.id), [backs[1].id, backs[2].id])
        XCTAssertEqual(first[10].position, .edge)
        XCTAssertEqual(Set(first.map(\.id)).count, 11)
        XCTAssertFalse(first.contains { $0.id == backs[0].id })

        let nonstandard = roster.specialTeams(.kickoffCoverage, specialist: kicker, ordinaryKickoff: false)
        XCTAssertEqual(nonstandard.suffix(3).map(\.position), [.wr, .te, .edge])
        let tired = roster.specialTeams(.kickoffCoverage, specialist: kicker, wear: [backs[1].id: 1, backs[2].id: 1])
        XCTAssertEqual(tired[8].id, receiver.id)
        XCTAssertEqual(tired[9].id, backs[1].id)
        XCTAssertEqual(tired[10].id, first[10].id)
        XCTAssertTrue(roster.withdraw(backs[2]))
        let after = roster.specialTeams(.kickoffCoverage, specialist: kicker)
        XCTAssertFalse(after.contains { $0.id == backs[0].id || $0.id == backs[2].id })
        XCTAssertEqual(Set(after.map(\.id)).count, 11)
    }

    func testBoxSnapsReconcileWithTheScoringTeamAndALegacyUnchartedTry() throws {
        let career = Career(seed: 338)
        let home = career.clubs[0], away = career.clubs[1]
        let teams = Dictionary(uniqueKeysWithValues: [home, away].flatMap { club in club.players.map { ($0.id, club.id) } })
        var tries = 0, defensiveTries = 0, legacyChecked = false
        func reconcile(_ game: GameRecord) throws {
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
        for seed in UInt64(1)...12 {
            var match = try FootballGame(home: home, away: away, seed: seed)
            try reconcile(match.finish())
        }
        // A backed-up offense provides an actual short return, even when no ordinary
        // game in this small set happened to produce a defensive touchdown and kicked try.
        var backedUp = home
        backedUp.plan.offense = .quick
        let passer = try XCTUnwrap(backedUp.depth(at: .qb).first)
        let index = try XCTUnwrap(backedUp.players.firstIndex { $0.id == passer.id })
        backedUp.players[index].skills.technique = 45
        backedUp.players[index].style.risk = 0.88
        for seed in UInt64(1)...256 where defensiveTries == 0 {
            var match = try FootballGame(home: backedUp, away: away, seed: seed, fourthQuarterSeconds: 720,
                                         homeDriveAt: 1, homeTimeouts: 3)
            for _ in 0..<12 {
                guard let play = match.advance(), play.offenseID == home.id else { break }
                if play.kind == .interception && play.extraPointKickerID != nil {
                    try reconcile(match.finish())
                    break
                }
            }
        }
        XCTAssertGreaterThan(tries, 0)
        XCTAssertGreaterThan(defensiveTries, 0)
    }
}
