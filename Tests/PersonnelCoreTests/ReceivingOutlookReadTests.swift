import XCTest
@testable import PersonnelCore

/// The early and downfield outlook on a receiver's offer screen comes from the observing club's read of the
/// receiver, its passers and its blockers, never from their true skills.
final class ReceivingOutlookReadTests: XCTestCase {
    /// A new career with no injuries at one rival, whose whole roster it held last season.
    private func newCareer() throws -> (Career, Int) {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        let club = (user + 1) % game.clubs.count
        for i in game.clubs[club].players.indices { game.clubs[club].players[i].weeksOut = 0 }
        if game.market?.reserves == nil { game.market?.reserves = ReserveLists() }
        game.market?.reserves?.injured[club] = []
        let target = game.market?.phase == .season ? game.year - 1 : game.year
        game.market?.lastRosterSeason = FiledRosterSeason(year: target, complete: false,
                                                          playersByClub: [club: Set(game.clubs[club].players.map(\.id))])
        return (game, club)
    }

    private func read(_ player: Athlete, by observer: Int?, in game: Career) -> Athlete {
        var seen = player
        seen.skills = game.staffSkills(of: player, for: observer)
        return seen
    }

    private func receivers(_ game: Career) throws -> [Athlete] {
        let pool = try XCTUnwrap(game.market?.freeAgents.filter { $0.position == .wr || $0.position == .te })
        XCTAssertGreaterThan(pool.count, 4)
        return Array(pool.prefix(12))
    }

    func testClubOutlookUsesItsReadOfTheReceiverAndWhatItKnowsOfItsOwnPassersAndLine() throws {
        let (game, club) = try newCareer()
        var differsFromTruth = 0
        for player in try receivers(game) {
            let outlook = try XCTUnwrap(game.evaluation(of: player, for: club).receiving)
            // The club had its passers and line all last season, so it knows them. It reads the receiver.
            let expected = ReceivingOutlook(read(player, by: club, in: game), club: game.clubs[club])
            XCTAssertEqual(outlook, expected, player.name)
            XCTAssertEqual(outlook.practice, expected.practice)
            if outlook != ReceivingOutlook(player, club: game.clubs[club]) { differsFromTruth += 1 }
        }
        XCTAssertGreaterThan(differsFromTruth, 0, "An unfamiliar receiver's read differs from his true skills.")
    }

    func testAgentOutlookUsesThePublicReadOfEveryone() throws {
        let (game, club) = try newCareer()
        var seenClub = game.clubs[club]
        for i in seenClub.players.indices where [.qb, .ot, .og, .c].contains(seenClub.players[i].position) {
            seenClub.players[i].skills = game.staffSkills(of: seenClub.players[i], for: nil)
        }
        var differsFromTruth = 0
        for player in try receivers(game) {
            let outlook = try XCTUnwrap(game.agentEvaluation(of: player, for: club).receiving)
            XCTAssertEqual(outlook, ReceivingOutlook(read(player, by: nil, in: game), club: seenClub), player.name)
            if outlook != ReceivingOutlook(player, club: game.clubs[club]) { differsFromTruth += 1 }
        }
        XCTAssertGreaterThan(differsFromTruth, 0)
    }

    func testValuationOutlookIgnoresTrueSkillsOnceTheReadsAreGiven() throws {
        let (game, club) = try newCareer()
        let player = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .te })
        let team = game.clubs[club]
        let read = Skills(power: 64, speed: 71, technique: 66, awareness: 60, hands: 74, stamina: 70)
        var different = player
        different.skills = Skills(power: 95, speed: 40, technique: 92, awareness: 90, hands: 41, stamina: 70)
        var otherTeam = team
        for i in otherTeam.players.indices where [.qb, .ot, .og, .c].contains(otherTeam.players[i].position) {
            otherTeam.players[i].skills = Skills(power: 40, speed: 40, technique: 40, awareness: 40, hands: 40, stamina: 40)
        }
        let first = Evaluation.value(player, to: team, line: nil, cap: LeagueMarket.standardCap, assessedGrade: 70,
                                     skillRead: read, outlookClub: team)
        let second = Evaluation.value(different, to: otherTeam, line: nil, cap: LeagueMarket.standardCap, assessedGrade: 70,
                                      skillRead: read, outlookClub: team)
        XCTAssertEqual(first.receiving, second.receiving)
        XCTAssertNotEqual(first.receiving, ReceivingOutlook(player, club: team))
    }
}
