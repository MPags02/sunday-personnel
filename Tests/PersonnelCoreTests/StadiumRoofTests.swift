import XCTest
@testable import PersonnelCore

/// #438: each club plays home games under a fixed roof or in the open air.
final class StadiumRoofTests: XCTestCase {
    private let league = Career(seed: 84011)

    func testAboutThreeInTenClubsPlayUnderARoofAndTheLeagueAverageAirStays() {
        let domes = (0..<32).filter { StadiumRoof.of(club: $0) == .dome }
        XCTAssertEqual(domes.count, 10)
        let share = Double(domes.count) / 32
        XCTAssertEqual(share * StadiumRoof.dome.kickAim + (1 - share) * StadiumRoof.openAir.kickAim, 0, accuracy: 1e-9)
        XCTAssertEqual(share * StadiumRoof.dome.throwScatter + (1 - share) * StadiumRoof.openAir.throwScatter, 1, accuracy: 1e-9)
        XCTAssertEqual(ClubIdentity.all[domes[0]].roof, .dome)
    }

    func testAKickerMakesMoreUnderARoofThanOutdoorsFromEveryDistance() throws {
        for team in league.clubs.prefix(6) {
            let kicker = try XCTUnwrap(team.depth(at: .k).first)
            let dome = Placekicking(kicker, roof: .dome), usual = Placekicking(kicker), open = Placekicking(kicker, roof: .openAir)
            XCTAssertGreaterThan(dome.extraPoint, usual.extraPoint)
            XCTAssertGreaterThan(usual.extraPoint, open.extraPoint)
            for yards in [25, 38, 45, 52, 57] {
                XCTAssertGreaterThan(dome.accuracy(from: yards), usual.accuracy(from: yards))
                XCTAssertGreaterThan(usual.accuracy(from: yards), open.accuracy(from: yards))
            }
            // The roof steadies the aim. It does not lengthen the kicker's practiced range.
            XCTAssertEqual(dome.range, open.range)
        }
    }

    func testOutdoorAirCostsALongThrowMoreThanAShortOne() {
        let short = ThrowGeometry(depthBehindLine: 6, lateralDistance: 8, airYards: 5)
        let long = ThrowGeometry(depthBehindLine: 7, lateralDistance: 15, airYards: 35)
        func loss(_ throwLine: ThrowGeometry) -> Double {
            throwLine.placementFactor(technique: 75, elements: StadiumRoof.dome.throwScatter)
                - throwLine.placementFactor(technique: 75, elements: StadiumRoof.openAir.throwScatter)
        }
        XCTAssertGreaterThanOrEqual(loss(short), 0)
        XCTAssertGreaterThan(loss(long), loss(short))
    }

    func testTheClubReportAndMeetingsNameTheHomeStadium() throws {
        var game = league
        try game.acceptJob(game.openings[0])
        let user = try XCTUnwrap(game.userClub)
        for club in [0, 1] where club != user {
            let office = try XCTUnwrap(game.clubReport(club).first { $0.title == "Front office" }?.lines)
            XCTAssertTrue(office.contains("Home stadium · \(StadiumRoof.of(club: club).label)"))
        }
    }
}
