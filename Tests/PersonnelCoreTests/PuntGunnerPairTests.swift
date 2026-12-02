import XCTest
@testable import PersonnelCore

/// The two outside punt-coverage jobs go to the corners or receivers who can beat the jam (#95).
final class PuntGunnerPairTests: XCTestCase {
    private let plain = Skills(power: 50, speed: 50, technique: 50, awareness: 50, hands: 50, stamina: 70)
    private let fast = Skills(power: 70, speed: 97, technique: 90, awareness: 70, hands: 70, stamina: 70)

    /// Every corner, receiver and safety is plain except the depth ranks named for each position.
    private func club(_ standouts: [Position: Set<Int>], skills: Skills? = nil) -> (GameClub, [Position: [Athlete]]) {
        var club = Career(seed: 76_214).clubs[0]
        let rooms = Dictionary(uniqueKeysWithValues: [Position.cb, .wr, .s].map { ($0, club.depth(at: $0)) })
        for i in club.players.indices {
            let p = club.players[i]
            guard let room = rooms[p.position], let rank = room.firstIndex(where: { $0.id == p.id }) else { continue }
            club.players[i].skills = standouts[p.position]?.contains(rank) == true ? (skills ?? fast) : plain
        }
        return (club, Dictionary(uniqueKeysWithValues: rooms.keys.map { ($0, club.depth(at: $0)) }))
    }

    private func coverage(_ club: GameClub) throws -> [Athlete] {
        let roster = try AvailableRoster(club)
        let unit = roster.specialTeams(.puntCoverage, specialist: roster.specialist(.p))
        XCTAssertEqual(unit.count, 11)
        XCTAssertEqual(Set(unit.map(\.id)).count, 11)
        XCTAssertEqual(unit[0].position, .p)
        XCTAssertEqual(unit[1].position, .c)
        return unit
    }

    private func gunners(_ unit: [Athlete]) -> Set<Int> { Set(unit[SpecialTeamsUnit.puntGunnerSlots].map(\.id)) }

    func testTwoReserveCornersTwoReceiversOrAMixedPairCanEarnTheOutsideJobs() throws {
        let (corners, a) = club([.cb: [2, 3]])
        XCTAssertEqual(gunners(try coverage(corners)), Set([a[.cb]![2].id, a[.cb]![3].id]))
        let (receivers, b) = club([.wr: [3, 4]])
        let seats = Position.wr.startingJobs(in: receivers.plan)
        XCTAssertLessThanOrEqual(seats, 3)
        XCTAssertEqual(gunners(try coverage(receivers)), Set([b[.wr]![3].id, b[.wr]![4].id]))
        let (mixed, c) = club([.cb: [3], .wr: [4]])
        XCTAssertEqual(gunners(try coverage(mixed)), Set([c[.cb]![3].id, c[.wr]![4].id]))
    }

    func testSafetiesKeepTheirOwnSpotRatherThanAnOutsideJob() throws {
        let (club, rooms) = club([.s: [2]])
        let unit = try coverage(club)
        XCTAssertTrue(unit[SpecialTeamsUnit.puntGunnerSlots].allSatisfy { [.cb, .wr].contains($0.position) })
        XCTAssertEqual(unit[7].position, .s)
        XCTAssertFalse(gunners(unit).contains(rooms[.s]![2].id))
    }

    func testStartersStayFreshUnlessTheirReleaseClearlyWins() throws {
        // A starting corner and receiver only a little better than the reserves stay out of the outside jobs.
        let close = Skills(power: 55, speed: 60, technique: 58, awareness: 50, hands: 50, stamina: 70)
        let (near, n) = club([.cb: [0], .wr: [0]], skills: close)
        let nearGunners = gunners(try coverage(near))
        XCTAssertFalse(nearGunners.contains(n[.cb]![0].id) || nearGunners.contains(n[.wr]![0].id))
        // A starter whose release beats every alternative by a wide margin can still cover.
        let (far, f) = club([.cb: [0]])
        XCTAssertTrue(gunners(try coverage(far)).contains(f[.cb]![0].id))
    }

    func testAnUnavailableGunnerIsReplacedFromTheRoom() throws {
        let (club, rooms) = club([.cb: [3], .wr: [4]])
        let cb = rooms[.cb]!, wr = rooms[.wr]!
        XCTAssertEqual(gunners(try coverage(club)), Set([cb[3].id, wr[4].id]))
        var roster = try AvailableRoster(club)
        XCTAssertTrue(roster.withdraw(cb[3]))
        let after = roster.specialTeams(.puntCoverage, specialist: roster.specialist(.p))
        XCTAssertEqual(Set(after.map(\.id)).count, 11)
        XCTAssertTrue(gunners(after).contains(wr[4].id))
        XCTAssertFalse(gunners(after).contains(cb[3].id))
        // The replacement is a reserve corner or receiver; the starters stay fresh.
        let starters = Set(cb.prefix(Position.cb.startingJobs(in: club.plan)).map(\.id) + wr.prefix(Position.wr.startingJobs(in: club.plan)).map(\.id))
        XCTAssertTrue(after[SpecialTeamsUnit.puntGunnerSlots].allSatisfy { [.cb, .wr].contains($0.position) && !starters.contains($0.id) })
        let worn = roster.specialTeams(.puntCoverage, specialist: roster.specialist(.p), wear: [wr[4].id: 6])
        XCTAssertFalse(gunners(worn).contains(wr[4].id), "A receiver who just played gives way to a rested one.")
        XCTAssertEqual(Set(worn.map(\.id)).count, 11)
    }
}
