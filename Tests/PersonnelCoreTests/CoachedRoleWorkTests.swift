import XCTest
@testable import PersonnelCore

final class CoachedRoleWorkTests: XCTestCase {
    func testRoleWorkFollowsTheSchemeAtTheGameAcrossAChangeAndReturn() throws {
        let game = Career(seed: 39173)
        let team = game.clubs[6], coach = try XCTUnwrap(game.staffMember(.development, club: team.id))
        let player = try XCTUnwrap(team.depth(at: .ot).first)
        let former = ClubInstruction(club: team.id, coach: coach, plan: .init(offense: .zone, defense: .press))
        let next = ClubInstruction(club: team.id, coach: coach, plan: .init(offense: .spread, defense: .press))
        var file = SeasonInstruction(year: 2026)
        XCTAssertNil(file.record(former, active: [player], practice: [], injured: []))
        let later = try XCTUnwrap(file.record(next, active: [player], practice: [], injured: []))
        var late = PlayerLine()
        late.snaps = 45
        late.specialSnaps = 5
        late.film = FilmCounts()
        late.film?.passBlocks = 30
        file.fileRoleWork([player], game: [player.id: late], profile: later)
        XCTAssertNil(file.record(former, active: [player], practice: [], injured: []))
        var total = late
        total.snaps += 70
        total.film?.passBlocks += 50
        let bytes = try PropertyListEncoder().encode(file)
        let reopened = try PropertyListDecoder().decode(SeasonInstruction.self, from: bytes)
        let instruction = try XCTUnwrap(reopened.instruction(for: player.id, at: .ot, clubLines: [team.id: total]))
        XCTAssertEqual(instruction.terms.map(\.weeks), [2, 1])
        XCTAssertEqual(instruction.terms.map { $0.gameWork?.snaps }, [70, 40])
        XCTAssertEqual(instruction.terms.map { $0.gameWork?.assignments }, [50, 30])
        XCTAssertNil(instruction.onlyPlayedRole(at: .ot, club: team.id))
        let actual = instruction.gameWorkAverage(at: .ot) { $0.plan?.offense == .spread ? 1 : 0 }
        XCTAssertEqual(actual, 190.0 / 510.0, accuracy: 1e-10)
        XCTAssertEqual(instruction.passingSnapAverage { $0.plan?.offense == .spread ? 1 : 0 }, 40.0 / 110, accuracy: 1e-10)
        XCTAssertEqual(instruction.average { $0.plan?.offense == .spread ? 1 : 0 }, 1.0 / 3, accuracy: 1e-10)
        XCTAssertTrue(try XCTUnwrap(instruction.sample(at: team.id, position: .ot)).contains("1 week, 40 snaps"))
        XCTAssertNil(instruction.sample(at: team.id + 1, position: .ot))
    }

    func testAnInactivePlayersPreviousAssignmentsStayWithTheirOriginalStaff() throws {
        let game = Career(seed: 69131)
        let team = game.clubs[30], player = try XCTUnwrap(team.depth(at: .s).first)
        let former = ClubInstruction(club: team.id, coach: nil, plan: .init(offense: .zone, defense: .quarters))
        let next = ClubInstruction(club: team.id, coach: nil, plan: .init(offense: .zone, defense: .press))
        var file = SeasonInstruction(year: 2026)
        file.record(former, active: [player], practice: [], injured: [])
        let later = try XCTUnwrap(file.record(next, active: [], practice: [], injured: [player]))
        file.fileRoleWork([], game: [:], profile: later)
        var played = PlayerLine()
        played.snaps = 62
        played.specialSnaps = 2
        let clubs = [team.id: played]
        let filed = try XCTUnwrap(file.instruction(for: player.id, at: .s, clubLines: clubs))
        let man: (ClubInstruction) -> Double = { $0.plan?.defense == .press ? 1 : 0 }
        XCTAssertEqual(filed.average(man), 0.5)
        XCTAssertEqual(filed.gameWorkAverage(at: .s, man), 0)
        XCTAssertEqual(filed.terms.map { $0.gameWork?.snaps }, [60, 0])
        XCTAssertEqual(filed.onlyPlayedRole(at: .s, club: team.id), "Zone coverage")
        XCTAssertTrue(try XCTUnwrap(filed.sample(at: team.id, position: .s)).contains("1 week, 0 snaps"))

        let data = try PropertyListEncoder().encode(file)
        var historic = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        historic.removeValue(forKey: "changedRoleFilm")
        let oldData = try PropertyListSerialization.data(fromPropertyList: historic, format: .binary, options: 0)
        var old = try PropertyListDecoder().decode(SeasonInstruction.self, from: oldData)
        XCTAssertNil(old.record(next, active: [], practice: [], injured: [player]))
        let unknown = try XCTUnwrap(old.instruction(for: player.id, at: .s, clubLines: clubs))
        XCTAssertEqual(unknown.gameWorkAverage(at: .s, man), 2.0 / 3, accuracy: 1e-10)
        XCTAssertEqual(unknown.passingSnapAverage(man), 2.0 / 3, accuracy: 1e-10)
        XCTAssertNil(unknown.onlyPlayedRole(at: .s, club: team.id))
        XCTAssertFalse(try XCTUnwrap(unknown.sample(at: team.id, position: .s)).contains("snaps"))
    }
}
