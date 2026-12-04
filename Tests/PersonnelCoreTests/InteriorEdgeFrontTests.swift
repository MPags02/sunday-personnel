import XCTest
@testable import PersonnelCore

final class InteriorEdgeFrontTests: XCTestCase {
    func testMovingAnEndInsidePreservesHisReplacementAndTheCoverageUnit() throws {
        let league = Career(seed: 76_214)
        let offense = try AvailableRoster(league.clubs[0])
        var club = league.clubs[1]
        let edges = club.depth(at: .edge), tackles = club.depth(at: .dt)
        func set(_ player: Athlete, _ power: Double, _ speed: Double, _ technique: Double) {
            let index = club.players.firstIndex { $0.id == player.id }!
            club.players[index].skills = Skills(power: power, speed: speed, technique: technique,
                                               awareness: 85, hands: 60, stamina: 90)
        }
        set(edges[0], 62, 94, 90)
        set(edges[1], 97, 57, 91)
        set(edges[2], 54, 98, 93)
        set(tackles[0], 97, 70, 96)
        set(tackles[1], 48, 44, 52)
        set(club.depth(at: .cb)[3], 98, 99, 98)
        let defense = try AvailableRoster(club)
        func formation(_ passing: Bool) -> Formation {
            Formation(attackers: offense, defenders: defense, nickel: true, heavy: false,
                      targetDraw: 0.65, leftEdge: true, offensiveWear: [:], defensiveWear: [:],
                      requestDime: true, passingFront: passing)
        }
        let normal = formation(false), rush = formation(true)
        XCTAssertNotNil(normal.personnel.dimeBack)
        XCTAssertNil(normal.personnel.insideEdge)
        XCTAssertEqual(rush.personnel.insideEdge, .offensiveLeft)
        XCTAssertEqual(rush.defense[2].id, edges[1].id)
        XCTAssertEqual(rush.defense[3].id, edges[2].id)
        XCTAssertEqual(rush.defense.filter { $0.position == .edge }.count, 3)
        XCTAssertEqual(rush.defense.filter { $0.position == .dt }.count, 1)
        XCTAssertEqual(Set(rush.defense.map(\.id)).count, 11)
        XCTAssertNil(rush.personnel.emergencyPlayers)
        for i in rush.defense.indices where i != 2 && i != 3 {
            XCTAssertEqual(normal.defense[i].id, rush.defense[i].id)
        }
        let inside = rush.interiorMatchup(overCenter: false)
        XCTAssertEqual(inside.blocker.id, rush.offense[3].id)
        XCTAssertEqual(inside.rusher.id, edges[1].id)
        XCTAssertEqual(inside.rush, rush.defense[2].skills.interiorRush, accuracy: 0.0001)
        XCTAssertEqual(rush.edgeMatchup.rusher.id, edges[2].id)
        let copy = try JSONDecoder().decode(ScrimmagePersonnel.self, from: JSONEncoder().encode(rush.personnel))
        XCTAssertEqual(copy, rush.personnel)
        XCTAssertEqual(copy.defenseSlots[2], .edge)
        var match = try FootballGame(home: league.clubs[0], away: club, seed: 182)
        var play = try XCTUnwrap(match.finish().events.first { $0.pass != nil })
        play.personnel = copy
        play.defensiveUnit = rush.defense.map(\.id)
        let chart = play.film(name: { String($0) }).chart
        XCTAssertEqual(chart.first { $0.label == "Dime back" }?.value, String(rush.defense[5].id))
        XCTAssertEqual(chart.first { $0.label == "Inside end" }?.value, String(edges[1].id))
        play.defensiveUnit = []
        XCTAssertFalse(play.film(name: { String($0) }).chart.contains { $0.label == "Inside end" })
    }

    func testPoorOrUnavailableThirdEdgeKeepsTheTacklesOnTheField() throws {
        let league = Career(seed: 76_214)
        let attack = try AvailableRoster(league.clubs[0]).offensiveUnit(twoEnds: false, wear: [:])
        var club = league.clubs[1]
        let starters = Set(club.depth(at: .edge).prefix(2).map(\.id))
        for i in club.players.indices where club.players[i].position == .dt {
            club.players[i].skills = Skills(power: 98, speed: 97, technique: 98, awareness: 90, hands: 50, stamina: 90)
        }
        for i in club.players.indices where club.players[i].position == .edge && !starters.contains(club.players[i].id) {
            club.players[i].skills = Skills(power: 35, speed: 35, technique: 35, awareness: 40, hands: 50, stamina: 90)
        }
        for absence in [false, true] {
            if absence {
                for i in club.players.indices where club.players[i].position == .edge && !starters.contains(club.players[i].id) {
                    club.players[i].weeksOut = 3
                }
            }
            let roster = try AvailableRoster(club)
            var defense = roster.defensiveUnit(personnel: .init(twoTightEnds: false, nickel: true),
                                               against: attack, wear: [:])
            let original = defense.map(\.id)
            // These tackles are good enough to rush from anywhere, so one may swap with an end, but no third end plays.
            let moved = roster.alignFront(&defense, against: attack, wear: [:], passingFront: true, subPackage: true)
            XCTAssertNotEqual(moved?.insideEnd == true && moved?.outsideTackle == false, true)
            XCTAssertEqual(Set(defense.map(\.id)), Set(original))
            XCTAssertEqual(defense[0...3].filter { $0.position == .edge }.count, 2)
        }
    }

    /// The same end and tackle trade places only when the end's better rush meets the weaker blocker,
    /// and the defense finds that blocker through its staff read, not his true ratings.
    func testAnEndMovesInsideAgainstTheBlockerHeBeats() throws {
        let league = Career(seed: 76_214)
        var offenseClub = league.clubs[0], defenseClub = league.clubs[1]
        func formation() throws -> Formation {
            Formation(attackers: try AvailableRoster(offenseClub), defenders: try AvailableRoster(defenseClub),
                      nickel: false, heavy: false, targetDraw: 0.65, leftEdge: true, offensiveWear: [:],
                      defensiveWear: [:], passingFront: true, frontDraw: 0)
        }
        let first = try formation()
        func set(_ club: inout GameClub, _ id: Int, _ rating: Double) {
            let index = club.players.firstIndex { $0.id == id }!
            club.players[index].skills = Skills(power: rating, speed: rating, technique: rating,
                                                awareness: rating, hands: 50, stamina: 95)
        }
        let end = first.defense[3].id, tackle = first.defense[2].id
        set(&defenseClub, end, 85)
        set(&defenseClub, tackle, 70)
        set(&defenseClub, first.defense[0].id, 75)
        set(&defenseClub, first.defense[1].id, 75)
        let leftTackle = first.offense[2].id, leftGuard = first.offense[3].id
        set(&offenseClub, first.offense[4].id, 55)
        for (guardRating, tackleRating) in [(55.0, 92.0), (92.0, 55.0)] {
            set(&offenseClub, leftGuard, guardRating)
            set(&offenseClub, leftTackle, tackleRating)
            defenseClub.plan.opponentRead = nil
            let group = try formation()
            if guardRating < tackleRating {
                XCTAssertEqual(group.personnel.insideEdge, .offensiveLeft)
                XCTAssertEqual(group.personnel.outsideTackle, .offensiveLeft)
                XCTAssertEqual(group.personnel.defenseSlots[2], .edge)
                XCTAssertEqual(group.personnel.defenseSlots[3], .dt)
                XCTAssertNil(group.personnel.emergencyPlayers)
                let inside = group.interiorMatchup(overCenter: false)
                XCTAssertEqual(inside.rusher.id, end)
                XCTAssertEqual(inside.blocker.id, leftGuard)
                XCTAssertEqual(group.edgeMatchup.rusher.id, tackle)
                XCTAssertEqual(group.edgeMatchup.blocker.id, leftTackle)
                // The gamebook names the moved players for the defense and the offense alike.
                var match = try FootballGame(home: offenseClub, away: defenseClub, seed: 182)
                var play = try XCTUnwrap(match.finish().events.first { $0.pass != nil })
                play.personnel = group.personnel
                play.defensiveUnit = group.defense.map(\.id)
                let chart = play.film(name: { String($0) }).chart
                XCTAssertEqual(chart.first { $0.label == "Inside end" }?.value, String(end))
                XCTAssertEqual(chart.first { $0.label == "Outside tackle" }?.value, String(tackle))
                XCTAssertEqual(Dictionary(uniqueKeysWithValues: play.assignments(onOffense: false)!.map { ($1, $0) })[tackle], .dt)
                let copy = try JSONDecoder().decode(ScrimmagePersonnel.self, from: JSONEncoder().encode(group.personnel))
                XCTAssertEqual(copy, group.personnel)
                // A staff that misreads the matchup as strong inside and weak outside keeps its front.
                var read: [Int: Skills] = [:]
                for player in offenseClub.players { read[player.id] = player.skills }
                read[leftGuard]?.power = 95; read[leftGuard]?.technique = 95; read[leftGuard]?.awareness = 95
                read[leftTackle]?.power = 55; read[leftTackle]?.technique = 55; read[leftTackle]?.speed = 55
                defenseClub.plan.opponentRead = read
                let misread = try formation()
                XCTAssertNil(misread.personnel.outsideTackle)
                XCTAssertEqual(misread.defense[2].id, tackle)
            } else {
                XCTAssertNil(group.personnel.insideEdge)
                XCTAssertNil(group.personnel.outsideTackle)
                XCTAssertEqual(group.defense[2].id, tackle)
                XCTAssertEqual(group.defense[3].id, end)
            }
        }
    }

    func testOlderGamebooksWithoutAnOutsideTackleStillDecode() throws {
        let json = #"{"twoTightEnds":false,"nickel":true,"dimeBack":"S","insideEdge":"offensiveLeft"}"#
        let old = try JSONDecoder().decode(ScrimmagePersonnel.self, from: Data(json.utf8))
        XCTAssertNil(old.outsideTackle)
        XCTAssertEqual(old.defenseSlots[2], .edge)
        XCTAssertEqual(old.defenseSlots[3], .edge)
    }
}
