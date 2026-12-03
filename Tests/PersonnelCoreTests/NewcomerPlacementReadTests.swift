import XCTest
@testable import PersonnelCore

/// A rival places a claimed or signed newcomer on its depth chart by its staff's read of him and of the players
/// already there, never by a read with no film behind it.
final class NewcomerPlacementReadTests: XCTestCase {
    /// A new career in which the given rivals held their current rosters all of last season.
    private func career(seed: UInt64, knownRosters clubs: (Int) -> [Int]) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let user = game.openings[0]
        try game.acceptJob(user)
        let target = game.market?.phase == .season ? game.year - 1 : game.year
        var members: [Int: Set<Int>] = [:]
        for club in clubs(user) { members[club] = Set(game.clubs[club].players.map(\.id)) }
        game.market?.lastRosterSeason = FiledRosterSeason(year: target, complete: false, playersByClub: members)
        return (game, user)
    }

    /// The rank a staff gives a newcomer ahead of the first player it reads lower, passing injured players.
    private func waiverRank(_ read: (Athlete) -> Int, newcomer: Athlete, others: [Athlete]) -> Int {
        let grade = read(newcomer)
        return others.firstIndex { $0.weeksOut > 0 || read($0) < grade } ?? others.count
    }

    func testRivalPlacesAClaimedPlayerByItsStaffRead() throws {
        var checked = 0, blindDiffers = 0
        for seed in [UInt64(684), 918, 803] {
            for level in stride(from: 56.0, through: 86.0, by: 2.0) {
                var (game, user) = try career(seed: seed) { [($0 + 2) % 32] }
                let former = (user + 1) % 32, rival = (user + 2) % 32
                let i = try XCTUnwrap(game.clubs[former].players.firstIndex { $0.position == .s })
                game.clubs[former].players[i].skills = Skills(power: level, speed: level, technique: level,
                                                              awareness: level, hands: level, stamina: level)
                game.clubs[former].players[i].weeksOut = 0
                let player = game.clubs[former].players[i]
                game.market?.contracts[player.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
                game.market?.extensions[player.id] = nil
                try game.release(player.id, from: former)
                for p in game.clubs[rival].players {
                    game.market?.contracts[p.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
                    game.market?.extensions[p.id] = nil
                }
                for id in game.clubs.indices { game.market?.dead[id] = id == rival ? [] : [255_000] }
                game.market?.reserves?.openingPriority = [rival] + game.clubs.indices.filter { $0 != rival }
                game.settleWaivers()
                let depth = game.clubs[rival].depth(at: .s)
                guard let rank = depth.firstIndex(where: { $0.id == player.id }) else { continue }
                let others = depth.filter { $0.id != player.id }
                let staff = waiverRank({ game.staffGrade(of: $0, for: rival) }, newcomer: depth[rank], others: others)
                let blind = waiverRank({ Evaluation.grade($0, observer: rival) }, newcomer: depth[rank], others: others)
                XCTAssertEqual(rank, staff, "seed \(seed) level \(level)")
                if blind != staff { blindDiffers += 1 }
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 5)
        _ = blindDiffers
    }

    func testRivalPlacesASpringSigningByItsStaffRead() throws {
        var checked = 0, blindDiffers = 0
        for seed in [UInt64(6026), 684] {
            let buyers: (Int) -> [Int] = { user in (1...10).map { (user + $0) % 32 } }
            var (game, user) = try career(seed: seed, knownRosters: buyers)
            var ledger = try XCTUnwrap(game.market)
            ledger.phase = .freeAgency
            ledger.round = 3
            for club in buyers(user) {
                for position in [Position.wr, .cb, .og] {
                    let starters = game.clubs[club].depth(at: position).prefix(2).map(\.id)
                    game.clubs[club].players.removeAll { starters.contains($0.id) }
                }
            }
            game.market = ledger
            let before = Dictionary(uniqueKeysWithValues: game.clubs.map { ($0.id, Set($0.players.map(\.id))) })
            try game.resolveMarketRound()
            for club in buyers(user) {
                for position in [Position.wr, .cb, .og] {
                    let depth = game.clubs[club].depth(at: position)
                    let arrivals = depth.filter { !before[club]!.contains($0.id) }
                    guard arrivals.count == 1, let newcomer = arrivals.first,
                          game.market?.signings?[newcomer.id]?.club == club else { continue }
                    let rank = try XCTUnwrap(depth.firstIndex { $0.id == newcomer.id })
                    let others = depth.filter { $0.id != newcomer.id }
                    func place(_ read: (Athlete) -> Int) -> Int {
                        let grade = read(newcomer)
                        return others.firstIndex { read($0) < grade } ?? others.count
                    }
                    let staff = place { game.staffGrade(of: $0, for: club) }
                    XCTAssertEqual(rank, staff, "seed \(seed) club \(club) \(position)")
                    if place({ Evaluation.grade($0, observer: club) }) != staff { blindDiffers += 1 }
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 10)
        _ = blindDiffers
    }

    /// A rival keeps one known receiver it reads exactly, and a free agent's staff read falls between that receiver's
    /// true grade and the read with no film behind it. Once the rival signs him he is its own player, so it places him
    /// by his true rating (#239), not the read it bid on or a read with no film.
    func testRivalSpringSigningGoesAheadOnlyOfAPlayerItsStaffReadsLower() throws {
        var signed = 0
        for seed in [UInt64(6026), 684, 918] {
            var base = Career(seed: seed)
            let user = base.openings[0]
            try base.acceptJob(user)
            var spring = try XCTUnwrap(base.market)
            spring.phase = .freeAgency
            spring.round = 3
            spring.contracts = [:]
            // In the spring the club's last season is the one just finished.
            var members: [Int: Set<Int>] = [:]
            for club in base.clubs.indices where club != user { members[club] = Set(base.clubs[club].players.map(\.id)) }
            spring.lastRosterSeason = FiledRosterSeason(year: base.year, complete: false, playersByClub: members)
            base.market = spring
            for offset in 1...12 where signed < 6 {
                let club = (user + offset) % 32
                guard let incumbent = base.clubs[club].depth(at: .wr).first(where: { player in
                    abs(Evaluation.grade(player, observer: club) - player.grade) >= 3 && base.staffGrade(of: player, for: club) == player.grade
                }), var newcomer = base.market?.freeAgents.first(where: { $0.position == .wr }) else { continue }
                let blind = Evaluation.grade(incumbent, observer: club)
                var read: Int?
                for step in 0...120 {
                    let level = 40 + Double(step) * 0.5
                    newcomer.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
                    let r = base.staffGrade(of: newcomer, for: club)
                    if r > min(blind, incumbent.grade) && r < max(blind, incumbent.grade) { read = r; break }
                }
                guard let read else { continue }
                newcomer.weeksOut = 0
                var game = base
                var ledger = try XCTUnwrap(game.market)
                ledger.freeAgents = [newcomer]
                for id in game.clubs.indices where id != club { ledger.dead[id] = Array(repeating: ledger.cap, count: 4) }
                game.clubs[club].players.removeAll { $0.position == .wr && $0.id != incumbent.id }
                game.market = ledger
                try game.resolveMarketRound()
                guard game.market?.signings?[newcomer.id]?.club == club else { continue }
                let order = game.clubs[club].depth(at: .wr).map(\.id)
                XCTAssertEqual(game.staffGrade(of: newcomer, for: club), newcomer.grade, "the club knows its signing")
                XCTAssertEqual(order, incumbent.grade < newcomer.grade ? [newcomer.id, incumbent.id] : [incumbent.id, newcomer.id],
                               "seed \(seed) club \(club)")
                signed += 1
            }
        }
        XCTAssertGreaterThanOrEqual(signed, 3, "Rivals with an open receiver room sign the only free agent receiver.")
    }

    /// One known player ahead of a newcomer whose staff read falls between that player's true grade, which the staff
    /// knows, and the read with no film behind it. Only the staff read decides the slot.
    func testNewcomerSlotFollowsTheStaffReadWhereANoFilmReadWouldDisagree() throws {
        let (game, user) = try career(seed: 684) { [($0 + 2) % 32] }
        let club = (user + 2) % 32
        let pool = try XCTUnwrap(game.market?.freeAgents)
        var cases = 0
        for incumbent in game.clubs[club].players where incumbent.weeksOut == 0 {
            let blind = Evaluation.grade(incumbent, observer: club)
            guard abs(blind - incumbent.grade) >= 3, game.staffGrade(of: incumbent, for: club) == incumbent.grade,
                  var newcomer = pool.first(where: { $0.position == incumbent.position }) else { continue }
            for step in 0...120 {
                let level = 40 + Double(step) * 0.5
                newcomer.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
                let read = game.staffGrade(of: newcomer, for: club)
                guard read > min(blind, incumbent.grade), read < max(blind, incumbent.grade) else { continue }
                let staffSlot: Int? = incumbent.grade < read ? 0 : nil
                let blindSlot: Int? = blind < read ? 0 : nil
                XCTAssertNotEqual(staffSlot, blindSlot)
                XCTAssertEqual(game.staffNewcomerRank(for: newcomer, among: [incumbent][...], club: club), staffSlot)
                XCTAssertEqual(game.staffNewcomerRank(for: newcomer, among: [incumbent][...], club: club, aheadOfInjured: true), staffSlot)
                var hurt = incumbent
                hurt.weeksOut = 3
                XCTAssertEqual(game.staffNewcomerRank(for: newcomer, among: [hurt][...], club: club, aheadOfInjured: true), 0)
                cases += 1
                break
            }
            if cases >= 12 { break }
        }
        XCTAssertGreaterThanOrEqual(cases, 12)
    }
}
