import XCTest
@testable import PersonnelCore

/// #301: a free agent who goes two regular seasons without a snap leaves the league, so the unsigned pool stops growing.
final class UnsignedPoolExitTests: XCTestCase {
    private func played(_ snaps: Int) -> PlayerLine {
        var line = PlayerLine()
        line.snaps = snaps
        return line
    }

    func testSeasonsWithoutASnapCountFromHisLastSnapOrHisEntry() throws {
        var game = Career(seed: 6184)
        try game.acceptJob(game.openings[0])
        let year = game.year
        game.playerHistory = [1: [PlayerSeason(year: year - 1, club: 0, line: played(400))],
                              2: [PlayerSeason(year: year - 2, club: 0, line: played(400)),
                                  PlayerSeason(year: year - 1, club: 0, line: played(0))]]
        let archive = game.playerHistory
        XCTAssertEqual(game.seasonsWithoutASnap(1, playedThisSeason: false, archive: archive), 1)
        XCTAssertEqual(game.seasonsWithoutASnap(2, playedThisSeason: false, archive: archive), 2, "a season on file without a snap counts")
        XCTAssertEqual(game.seasonsWithoutASnap(2, playedThisSeason: true, archive: archive), 0)
        // A player from the opening pool with no record counts from the career's first season.
        let first = game.history.first?.year ?? year
        XCTAssertEqual(game.seasonsWithoutASnap(3, playedThisSeason: false, archive: archive), year - first + 1)
    }

    func testRetentionRetiresAFreeAgentIdleForTwoSeasonsAndKeepsOneIdleForOne() throws {
        var game = Career(seed: 6184)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.staffOffice?.secureJob = true
        for _ in 1...22 { try game.advanceWeek() }
        // Young players carry no age-based retirement chance, so only the idle rule can retire them.
        // Rivals may have signed every young unsigned player by now, so make two of the pool young and snapless.
        let chosen = (game.market?.freeAgents ?? []).sorted { ($0.age, $0.id) < ($1.age, $1.id) }.prefix(2).map(\.id)
        try XCTSkipIf(chosen.count < 2, "the free agent pool is empty")
        for id in chosen {
            let index = try XCTUnwrap(game.market?.freeAgents.firstIndex { $0.id == id })
            let age = game.market?.freeAgents[index].age ?? 24
            game.market?.freeAgents[index].age = min(24, age)
            game.statistics[id] = nil
        }
        let young = (game.market?.freeAgents ?? []).filter { chosen.contains($0.id) }
        let idle = young[0], recent = young[1]
        var history = game.playerHistory ?? [:]
        history[idle.id] = [PlayerSeason(year: game.year - 2, club: 0, line: played(300))]
        history[recent.id] = [PlayerSeason(year: game.year - 1, club: 0, line: played(300))]
        game.playerHistory = history
        try game.openRetention()
        let pool = Set((game.market?.freeAgents ?? []).map(\.id))
        XCTAssertFalse(pool.contains(idle.id))
        XCTAssertTrue(game.retirees?.contains { $0.id == idle.id } == true)
        XCTAssertTrue(pool.contains(recent.id), "one idle season keeps him on the market")
        // Nobody left in the pool has gone two seasons without a snap.
        for id in pool {
            XCTAssertLessThan(game.seasonsWithoutASnap(id, playedThisSeason: false, archive: game.playerHistory), 3)
        }
    }
}
