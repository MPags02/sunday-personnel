import XCTest
@testable import PersonnelCore

final class ExpandedOffensivePersonnelTests: XCTestCase {
    func testEveryPackageAssignsElevenDistinctPlayersAndKeepsTheStartingBack() throws {
        let clubs = Career(seed: 42001).clubs
        for call in [OffensivePackage.ten, .thirteen, .twentyOne, .twentyTwo, .jumbo] {
            let offense = try XCTUnwrap(clubs.lazy.compactMap { club -> [Athlete]? in
                guard let roster = try? AvailableRoster(club) else { return nil }
                let regular = roster.offensiveUnit(twoEnds: false, wear: [:])
                guard let unit = roster.offensiveUnit(for: call, using: regular, wear: [:]) else { return nil }
                XCTAssertEqual(Array(unit.prefix(7).map(\.id)), Array(regular.prefix(7).map(\.id)))
                return unit
            }.first)
            XCTAssertEqual(Set(offense.map(\.id)).count, 11)
            XCTAssertEqual(offense.suffix(4).map(\.position), call.extraSlots())
        }
        let heavyClub = try XCTUnwrap(clubs.first { $0.depth(at: .te).count >= 2 && $0.depth(at: .ot).count >= 3 })
        var manual = heavyClub
        manual.plan.gmLineup = true
        let healthy = try AvailableRoster(manual)
        let chosenEnds = Array(manual.depth(at: .te).prefix(2).map(\.id))
        let wear = Dictionary(uniqueKeysWithValues: chosenEnds.map { ($0, 1.2) })
        let normal = healthy.offensiveUnit(twoEnds: true, wear: wear)
        let jumbo = try XCTUnwrap(healthy.offensiveUnit(for: .jumbo, using: normal, wear: wear, heavyJumbo: true))
        XCTAssertEqual(jumbo.suffix(4).map(\.position), [.wr, .te, .te, .ot])
        XCTAssertEqual(jumbo[8...9].map(\.id), chosenEnds)
        var roster = try AvailableRoster(clubs[0])
        for player in clubs[0].depth(at: .rb).dropFirst() { XCTAssertTrue(roster.withdraw(player)) }
        let regular = roster.offensiveUnit(twoEnds: false, wear: [:])
        XCTAssertNil(roster.offensiveUnit(for: .twentyOne, using: regular, wear: [:]))
    }

    func testGamebookRecordsTheActualRolesAndEmptyCallsRoundTrip() throws {
        let clubs = Career(seed: 42011).clubs
        var observed = Set<String>()
        var empty = 0, emptyFirstBackRead = 0, leadBlocks = 0, jumboBlocks = 0
        for fixture in 0..<32 {
            let home = clubs[fixture % clubs.count], away = clubs[(fixture + 5) % clubs.count]
            var game = try FootballGame(home: home, away: away, seed: UInt64(420110 + fixture))
            for event in game.finish().events {
                guard event.spike != true, event.kind != .offensivePenalty, event.kind != .defensivePenalty,
                      let personnel = event.personnel, let label = event.offensivePersonnel else { continue }
                guard event.kind != .kneel else {
                    XCTAssertNil(personnel.offensivePackage)
                    XCTAssertFalse(event.emptyBackfield)
                    continue
                }
                observed.insert(label)
                let ids = event.offensiveUnit
                XCTAssertEqual(Set(ids).count, 11)
                XCTAssertEqual(event.assignments(onOffense: true)?.map { $0.0 }, personnel.offenseSlots)
                if event.emptyBackfield {
                    empty += 1
                    XCTAssertNotNil(event.pass)
                    XCTAssertNil(event.runCheck)
                    XCTAssertNil(event.readOption)
                    XCTAssertNil(event.sneak)
                    XCTAssertNotEqual(event.extraBlocker, true)
                    if event.firstReadID == ids[1] {
                        XCTAssertEqual(event.pass?.backReadAlignment, .slot)
                        emptyFirstBackRead += 1
                    }
                    if empty == 1 {
                        let data = try JSONEncoder().encode(event)
                        let decoded = try JSONDecoder().decode(PlayEvent.self, from: data)
                        XCTAssertTrue(decoded.emptyBackfield)
                        XCTAssertEqual(decoded.offensivePersonnel, label)
                    }
                }
                if personnel.offensivePackage?.usesLeadBack == true,
                   event.runBlocks?.contains(where: { $0.blockerID == ids[10] && $0.kind == .climb }) == true {
                    leadBlocks += 1
                    if let chart = event.runRead?.climbingBlock, chart.blockerID == ids[10] {
                        XCTAssertTrue(event.runBlocks?.contains {
                            $0.blockerID == ids[10] && $0.defenderID == chart.linebackerID
                        } == true)
                    }
                }
                if label == "jumbo" {
                    XCTAssertNotEqual(event.targetID, ids[10])
                    XCTAssertNotEqual(event.firstReadID, ids[10])
                    XCTAssertNotEqual(event.pass?.secondRead?.receiverID, ids[10])
                    if event.runBlocks?.contains(where: { $0.blockerID == ids[10] }) == true { jumboBlocks += 1 }
                }
            }
        }
        XCTAssertEqual(observed, ["10", "11", "12", "13", "21", "22", "jumbo"])
        XCTAssertGreaterThan(empty, 75)
        XCTAssertGreaterThan(emptyFirstBackRead, 0)
        XCTAssertGreaterThan(leadBlocks, 0)
        XCTAssertGreaterThan(jumboBlocks, 0)
    }

    func testLegacyGamebookUsesOriginalSlots() throws {
        let personnel = try JSONDecoder().decode(ScrimmagePersonnel.self, from: Data(
            #"{"twoTightEnds":true,"nickel":false}"#.utf8
        ))
        XCTAssertNil(personnel.offensivePackage)
        XCTAssertNil(personnel.emptyBackfield)
        XCTAssertEqual(personnel.offenseSlots, [.qb, .rb, .ot, .og, .c, .og, .ot, .wr, .wr, .te, .te])
    }
}
