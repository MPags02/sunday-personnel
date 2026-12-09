import XCTest
@testable import PersonnelCore

/// On draft day a rival judges the veterans already in each room, and the free agents it could sign instead,
/// by its staff's read, never by a read with no film behind it.
final class DraftRoomReadTests: XCTestCase {
    /// A new career in which every rival held its current roster all of last season.
    private func newCareer(seed: UInt64) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let user = game.openings[0]
        try game.acceptJob(user)
        let target = game.market?.phase == .season ? game.year - 1 : game.year
        var members: [Int: Set<Int>] = [:]
        for club in game.clubs.indices where club != user { members[club] = Set(game.clubs[club].players.map(\.id)) }
        game.market?.lastRosterSeason = FiledRosterSeason(year: target, complete: false, playersByClub: members)
        return (game, user)
    }

    private func control(_ player: Athlete, in game: Career) -> Int {
        (game.market?.contracts[player.id]?.years ?? 0) + (game.market?.extensions[player.id]?.years ?? 0)
    }

    func testRoomsAreJudgedByTheStaffReadOfTheirVeterans() throws {
        let (game, user) = try newCareer(seed: 684)
        var rooms = 0, blindDiffers = 0
        for club in game.clubs where club.id != user {
            let scout = game.staffMember(.scouting, club: club.id)
            for position in Position.allCases {
                let players = club.depth(at: position)
                guard !players.isEmpty else { continue }
                rooms += 1
                func discounted(_ read: (Athlete) -> Int) -> [Int] {
                    players.map { DraftCapital.incumbent(grade: read($0), age: $0.age, control: control($0, in: game), at: position) }
                        .sorted(by: >)
                }
                // The club had these players all last season, so its staff knows their overalls.
                let staff = discounted { game.staffGrade(of: $0, for: club.id) }
                XCTAssertEqual(staff, discounted(\.grade))
                XCTAssertEqual(game.draftIncumbentGrades(players, at: position, for: club.id), staff, "\(club.id) \(position)")
                if position == .qb {
                    let contracted = players.filter { control($0, in: game) > 0 }
                    let room = game.draftQuarterbackRoom(on: contracted, for: club, selected: [], scout: scout)
                    XCTAssertEqual(room, game.draftIncumbentGrades(contracted, at: .qb, for: club.id))
                }
                let blind = discounted { Evaluation.grade($0, observer: club.id, scoutQuality: scout?.evaluation ?? 65) }
                if blind != staff { blindDiffers += 1 }
            }
        }
        XCTAssertGreaterThan(rooms, 300)
        XCTAssertGreaterThan(blindDiffers, rooms / 2, "A read without film would misjudge most of these rooms.")
    }

    func testSharedDraftQuoteAccountsForAPlayerReturningFromInjuredReserve() throws {
        let (initial, club) = try newCareer(seed: 918)
        var game = initial
        game.market?.phase = .draft
        let receivers = try XCTUnwrap(game.market?.freeAgents.filter { $0.position == .wr })
        XCTAssertGreaterThanOrEqual(receivers.count, 2)
        let player = try XCTUnwrap(receivers.first)
        let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.position == player.position })
        var reserve = game.clubs[club].players.remove(at: index)
        let recovery = MedicalCalendar.beforeContract(phase: .draft, week: game.week, played: game.completedPreseasonGames, offset: 0)
        var lists = game.market?.reserves ?? ReserveLists()
        for weeksOut in [recovery, recovery + 4] {
            reserve.weeksOut = weeksOut
            lists.injured[club] = [reserve]
            game.market?.reserves = lists
            let quotes = game.draftVeteranQuotes(for: club)
            for receiver in receivers.prefix(2) {
                XCTAssertEqual(quotes.price(receiver), game.evaluation(of: receiver, for: club).estimate)
                let direct = game.agentEvaluation(of: receiver, for: club)
                XCTAssertNotNil(direct.receiving)
                XCTAssertEqual(quotes.agent(receiver), direct)
            }
        }
    }

    func testSharedDraftQuotesReuseFiledInjurySummary() throws {
        var (game, club) = try newCareer(seed: 918)
        game.market?.phase = .draft
        let player = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .wr && $0.weeksOut == 0 })
        let cleared = InjuryRecord(year: game.year - 2, week: 3, club: club, expectedWeeks: 3, preseason: false,
            followUp: .init(position: .wr, otherStarters: nil, adjustment: 0, elapsed: 8, clearance: "Week 11"))
        let old = InjuryRecord(year: game.year - 3, week: 5, club: club, expectedWeeks: 12, preseason: false)
        let recent = InjuryRecord(year: game.year - 1, week: 16, club: club, expectedWeeks: 4, preseason: false)
        game.medicalArchive.filed[player.id] = try FiledMedicalReports([old, cleared])
        game.medicalArchive.live = [player.id: [recent]]

        let previousYear = game.year - 3
        let standings = Standings.table(game.schedule)
        game.history = [
            SeasonFinish(year: previousYear, champion: club, runnerUp: 2, standings: standings),
            SeasonFinish(year: previousYear, champion: (club + 1) % game.clubs.count, runnerUp: 2, standings: standings),
        ]
        var priorLine = PlayerLine()
        priorLine.snaps = 240
        let prior = [PlayerSeason(year: previousYear, club: club, line: priorLine)]
        game.historyArchive.active?[player.id] = nil
        game.historyArchive.filed[player.id] = try XCTUnwrap(FiledPlayerSeasons(prior))
        var current = PlayerLine()
        current.snaps = 30
        current.targets = 4
        game.statistics[player.id] = current
        game.market?.lastSeason[player.id] = current

        let pool = DraftVeteranPool(game: game)
        let film = try XCTUnwrap(pool.film[player.id])
        XCTAssertEqual(film.titles, 1)
        XCTAssertEqual(film.prior, prior)
        XCTAssertEqual(film.recent.targets, 8)
        let summary = try XCTUnwrap(pool.medical[player.id])
        XCTAssertEqual(summary.count, 2)
        XCTAssertEqual(summary.durability, 0.958, accuracy: 1e-10)
        for team in [club, (club + 1) % game.clubs.count] {
            let quotes = game.draftVeteranQuotes(for: team, using: pool)
            XCTAssertEqual(quotes.price(player), game.evaluation(of: player, for: team).estimate)
            XCTAssertEqual(quotes.agent(player), game.agentEvaluation(of: player, for: team))
        }
    }

    func testFreeAgentAlternativeIsTheBestAffordablePlayerByStaffRead() throws {
        let (game, user) = try newCareer(seed: 918)
        let market = try XCTUnwrap(game.market)
        let recovery = MedicalCalendar.beforeContract(phase: .draft, week: game.week, played: game.completedPreseasonGames, offset: 0)
        let options = Dictionary(grouping: market.freeAgents.filter { $0.weeksOut <= recovery }, by: \.position)
        let prepared = DraftVeteranPool(game: game)
        XCTAssertEqual(prepared.byPosition.mapValues { $0.map(\.id) }, options.mapValues { $0.map(\.id) })
        var clock = DraftClockMarket(game: game)
        var checked = 0, blindDiffers = 0
        for club in game.clubs.filter({ $0.id != user }).prefix(8) {
            let room = market.cap - market.committed(club)
            guard room >= 750 else { continue }
            let found = clock.veteranAlternatives(for: club, game: game)
            let quotes = game.draftVeteranQuotes(for: club.id, using: prepared)
            for (position, players) in options {
                let budget = min(room, max(750, min(2_500, position.starterSalary / 2)))
                let bridge = try Deal(annual: budget, years: 1, guaranteed: budget, shape: .even)
                let affordable = players.filter { (player: Athlete) -> Bool in
                    let fullQuote = game.evaluation(of: player, for: club.id).estimate
                    XCTAssertEqual(quotes.price(player), fullQuote)
                    guard fullQuote <= budget else { return false }
                    let personal = game.agentEvaluation(of: player, for: club.id)
                    XCTAssertEqual(quotes.agent(player), personal)
                    let appeal: Double = Evaluation.appeal(of: bridge, to: player, club: club, value: personal)
                    return appeal >= market.acceptanceTarget(for: personal)
                }
                func best(_ read: (Athlete) -> Int) -> Int? {
                    var top: (id: Int, grade: Int)?
                    for player in affordable {
                        let grade = read(player)
                        if let current = top, current.grade > grade || (current.grade == grade && current.id < player.id) { continue }
                        top = (player.id, grade)
                    }
                    return top?.grade
                }
                let staff = best { game.staffGrade(of: $0, for: club.id) }
                XCTAssertEqual(found[position], staff, "\(club.id) \(position)")
                if best({ Evaluation.grade($0, observer: club.id) }) != staff { blindDiffers += 1 }
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 40)
        XCTAssertGreaterThan(blindDiffers, 0, "A read without film would see a different alternative at some positions.")
    }
}
