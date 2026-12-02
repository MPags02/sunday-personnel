import Foundation
import XCTest
@testable import PersonnelCore

/// A club sees its own players as they are. Game-day choices that weigh the opponent's players use
/// the staff's read of them, never their hidden skills.
final class StaffReadPersonnelTests: XCTestCase {
    private func even(_ level: Double) -> Skills {
        Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: 90)
    }

    /// The nickel corner moves inside only when the expected slot receivers make the inside job worth more.
    func testTheNickelExchangeWeighsTheOpponentsReceiversByTheStaffRead() throws {
        let league = Career(seed: 51_832)
        let attackers = try AvailableRoster(league.clubs[0])
        let offense = attackers.offensiveUnit(twoEnds: false, wear: [:])
        var club = league.clubs[1]
        club.plan.defensiveAdaptation = 0.5
        let corners = club.depth(at: .cb).prefix(3).map(\.id)
        for i in club.players.indices {
            guard let rank = corners.firstIndex(of: club.players[i].id) else { continue }
            // The first corner is about 11 points better inside and 2 points better outside than the others,
            // enough to move inside against strong slot receivers but not against strong outside receivers.
            club.players[i].skills = rank == 0
                ? Skills(power: 99, speed: 60, technique: 60, awareness: 70, hands: 60, stamina: 90) : even(60)
        }
        let slot = [offense[9].id, offense[10].id], outside = [offense[7].id, offense[8].id]
        func movedInside(read strongSlot: Bool) throws -> Bool {
            var defense = club
            var read: [Int: Skills] = [:]
            for id in slot { read[id] = even(strongSlot ? 99 : 40) }
            for id in outside { read[id] = even(strongSlot ? 40 : 99) }
            defense.plan.opponentRead = read
            let unit = try AvailableRoster(defense).defensiveUnit(personnel: ScrimmagePersonnel(twoTightEnds: false, nickel: true),
                                                                   against: offense, wear: [:])
            return unit[6].id == corners[0]
        }
        XCTAssertTrue(try movedInside(read: true))
        XCTAssertFalse(try movedInside(read: false))
    }

    /// The play caller's slot choice sees the opposing corners as his staff reads them.
    func testSlotAlignmentReadsTheOpposingCornersThroughTheStaff() throws {
        let league = Career(seed: 51_832)
        let receivers = league.clubs[0].depth(at: .wr)
        var corners = league.clubs[1].depth(at: .cb)
        var plan = league.clubs[0].plan
        plan.adaptation = 1
        let reads = [even(99), even(99), even(30)]
        plan.opponentRead = Dictionary(uniqueKeysWithValues: zip(corners.prefix(3).map(\.id), reads))
        let read = ReceiverDeployment(first: receivers[0], second: receivers[1], third: receivers[2],
                                      plan: plan, expectedCorners: corners)
        plan.opponentRead = nil
        let hidden = ReceiverDeployment(first: receivers[0], second: receivers[1], third: receivers[2],
                                        plan: plan, expectedCorners: corners)
        for (i, skills) in reads.enumerated() { corners[i].skills = skills }
        let seen = ReceiverDeployment(first: receivers[0], second: receivers[1], third: receivers[2],
                                      plan: plan, expectedCorners: corners)
        XCTAssertEqual([read.first, read.second], [seen.first, seen.second])
        XCTAssertNotEqual([read.first, read.second], [hidden.first, hidden.second])
    }

    /// A staff that reads every opponent exactly makes the same choices as one that sees the hidden skills.
    func testAnExactReadPlaysTheSameGameAsTheHiddenSkills() throws {
        let league = Career(seed: 51_832)
        var home = league.clubs[1], away = league.clubs[0]
        let plain = try FootballGame(home: home, away: away, seed: 9).finishing()
        home.plan.opponentRead = Dictionary(uniqueKeysWithValues: away.players.map { ($0.id, $0.skills) })
        away.plan.opponentRead = Dictionary(uniqueKeysWithValues: home.players.map { ($0.id, $0.skills) })
        let read = try FootballGame(home: home, away: away, seed: 9).finishing()
        XCTAssertEqual(plain.events, read.events)
    }

    /// A misread opponent changes the coaches' choices, never what they know of their own players.
    func testAMisreadOpponentChangesTheGameDayChoices() throws {
        let league = Career(seed: 51_832)
        let home = league.clubs[1], away = league.clubs[0]
        var changed = 0
        for seed in 1...4 as ClosedRange<UInt64> {
            let plain = try FootballGame(home: home, away: away, seed: seed).finishing()
            var misread = home
            var read: [Int: Skills] = [:]
            for player in away.players {
                // Flip every skill around 65, so the staff ranks the opponent nearly backwards.
                let s = player.skills
                read[player.id] = Skills(power: 130 - s.power, speed: 130 - s.speed, technique: 130 - s.technique,
                                         awareness: 130 - s.awareness, hands: 130 - s.hands, stamina: 130 - s.stamina)
            }
            misread.plan.opponentRead = read
            let game = try FootballGame(home: misread, away: away, seed: seed).finishing()
            if game.events.map(\.defensiveUnit) != plain.events.map(\.defensiveUnit)
                || game.events.map(\.offensiveUnit) != plain.events.map(\.offensiveUnit) { changed += 1 }
        }
        XCTAssertGreaterThan(changed, 0)
    }

    func testTheWeeklyPlanReadsOnlyTheOpponent() throws {
        var career = Career(seed: 51_832)
        try career.acceptJob(career.openings[0])
        let fixture = try XCTUnwrap(career.schedule.first)
        let plan = career.weeklyPlan(for: fixture.home, against: fixture.away).team.plan
        let read = try XCTUnwrap(plan.opponentRead)
        let opponents = career.clubs[fixture.away].players.filter { $0.weeksOut == 0 }
        XCTAssertEqual(read.count, opponents.count)
        for player in opponents {
            XCTAssertEqual(read[player.id], career.staffSkills(of: player, for: fixture.home))
        }
        XCTAssertTrue(opponents.contains { read[$0.id] != $0.skills })
        XCTAssertFalse(career.clubs[fixture.home].players.contains { read[$0.id] != nil })
        // The read stays off the saved club.
        XCTAssertNil(career.clubs[fixture.home].plan.opponentRead)
    }
}

private extension FootballGame {
    func finishing() -> GameRecord {
        var game = self
        return game.finish()
    }
}
