import XCTest
@testable import PersonnelCore

final class EndZoneCoverageTests: XCTestCase {
    /// The goal line does not move either defender. The same release leverage, flight and help
    /// decide who reaches a target in the end zone and the same target in the field of play.
    func testTheGoalLineDoesNotChangeWhoReachesTheTarget() throws {
        let clubs = Career(seed: 40417).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let safety = try XCTUnwrap(clubs[1].depth(at: .s).first)
        let help = RouteSupport(defender: safety, acrossField: false)
        func arrival(air: Int, goal: Int, lead: Double, support: RouteSupport?, seed: UInt64) -> FieldCatchPoint.Arrival? {
            FieldCatchPoint.arrival(receiver: receiver, defender: corner, support: support, shell: .press,
                                    alignment: .outside, air: air, goal: goal, vertical: false, lead: lead,
                                    releaseTime: 2.2, travel: 0.7, seed: seed)
        }
        var reached = Set<String>()
        for seed in UInt64(0)..<400 {
            // A target on the goal line, so the end line is deeper than any helping safety's landmark.
            for air in [18, 19] {
                for support in [nil, help] {
                    let field = arrival(air: air, goal: 40, lead: -0.3, support: support, seed: seed)
                    let endZone = arrival(air: air, goal: air, lead: -0.3, support: support, seed: seed)
                    XCTAssertEqual(endZone?.defender.id, field?.defender.id)
                    XCTAssertEqual(endZone?.distance, field?.distance)
                    if let id = endZone?.defender.id { reached.insert(id == corner.id ? "marker" : "help") }
                    // A receiver who is well clear on the read stays clear in the end zone.
                    XCTAssertNil(arrival(air: air, goal: air, lead: 1.2, support: nil, seed: seed))
                }
            }
        }
        XCTAssertEqual(reached, ["marker", "help"])
    }

    /// Goal-line drives from the 9 through the actual game. Each end-zone result is credited to the
    /// defender the play placed at the ball, and the box score after the play matches the live record.
    func testEndZoneContestsCreditTheDefenderWhoReachedTheBall() throws {
        let clubs = Career(seed: 40417).clubs
        let wanted: Set<String> = ["marker breakup", "marker interception", "help arrival",
                                   "contested touchdown", "open touchdown"]
        var seen = Set<String>()
        for seed in 1...6_000 {
            let home = clubs[seed % 32]
            var match = try FootballGame(home: home, away: clubs[(seed + 5) % 32], seed: UInt64(seed),
                                         regulationQuarter: 2, seconds: 700, homeDriveAt: 91, homeTimeouts: 3)
            for _ in 0..<5 {
                guard let play = match.advance(), play.offenseID == home.id else { break }
                guard let pass = play.pass, let air = pass.targetAirYards, let receiverID = play.targetID,
                      [.caught, .incomplete, .intercepted].contains(pass.result) else { continue }
                let goal = 100 - play.spot
                guard air >= goal else { continue }
                if pass.drop == true { XCTAssertNil(pass.breakupByID) }
                let before = match.record.through(play.id), after = match.record.through(play.id + 1)
                XCTAssertEqual(after.players, match.record.players)
                func change(_ id: Int, _ value: (PlayerLine) -> Int) -> Int {
                    value(after.players[id] ?? PlayerLine()) - value(before.players[id] ?? PlayerLine())
                }
                // A pass the line batted down at the snap never reached the end zone.
                guard pass.bracket == nil, pass.lineDeflection == nil, let marker = play.targetDefender else { continue }
                let atBall = pass.catchPointDefenderID
                if let atBall { XCTAssertTrue(play.defensiveUnit.contains(atBall)) }
                switch pass.result {
                case .caught:
                    // The receiver keeps every scoring yard, contested or not.
                    XCTAssertEqual(play.yards, goal)
                    XCTAssertEqual(change(receiverID) { $0.receivingYards }, goal)
                    XCTAssertEqual(change(receiverID) { $0.receivingTD }, 1)
                    if atBall != nil { seen.insert("contested touchdown") }
                    else if pass.targetOpen == true { seen.insert("open touchdown") }
                case .intercepted:
                    // A lineman who catches his own front's tip never reaches the end zone; the pick is his.
                    XCTAssertEqual(play.defenderID, pass.lineDeflection?.catcherID ?? atBall ?? marker)
                    // An end-zone interception follows the touchback-or-return decision.
                    XCTAssertNotNil(play.interceptionRun)
                    XCTAssertEqual(change(try XCTUnwrap(play.defenderID)) { $0.interceptionsMade ?? 0 }, 1)
                    if atBall == marker { seen.insert("marker interception") }
                default:
                    if let breakup = pass.breakupByID {
                        XCTAssertNotEqual(pass.drop, true)
                        XCTAssertEqual(change(breakup) { $0.passBreakups ?? 0 }, 1)
                        XCTAssertTrue(play.film(name: { String($0) }).credits.contains { $0.label == "Breakup" && $0.value == String(breakup) })
                        if breakup == marker && atBall == marker { seen.insert("marker breakup") }
                    }
                }
                if let atBall, atBall != marker, pass.result != .caught { seen.insert("help arrival") }
            }
            if seen.isSuperset(of: wanted) { break }
        }
        XCTAssertEqual(wanted.subtracting(seen), [])
    }
    /// A helping safety cannot be placed behind the end line. Inside it, his landmark is untouched.
    func testTheHelpLandmarkStaysInsideTheEndLine() {
        for goal in 1...40 {
            for start in stride(from: 7.5, through: 19.0, by: 0.5) {
                for drop in stride(from: 0.0, through: 12.0, by: 0.75) {
                    let landmark = FieldCatchPoint.helpLandmark(start: start, drop: drop, goal: goal)
                    XCTAssertLessThanOrEqual(landmark.depth, Double(goal + 10))
                    if start + drop <= Double(goal + 10) {
                        XCTAssertEqual(landmark.depth, start + drop)
                        XCTAssertFalse(landmark.settled)
                    } else {
                        XCTAssertTrue(landmark.settled)
                    }
                }
            }
        }
    }

    /// Inside the 5, a helping safety's landmark is usually past the end line. Held at the line, he reaches
    /// end-zone throws he could not reach from behind it. A field throw whose safety stays inside the
    /// end line is unchanged by where the goal line is.
    func testTheEndLineBringsTheHelpSafetyBackIntoPlay() throws {
        let clubs = Career(seed: 40417).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let safety = try XCTUnwrap(clubs[1].depth(at: .s).first)
        let help = RouteSupport(defender: safety, acrossField: false)
        func helpArrives(air: Int, goal: Int, shell: Coverage, alignment: ReceiverAlignment, seed: UInt64) -> Double? {
            // The marker is well beaten, so only the safety can reach the ball.
            let arrival = FieldCatchPoint.arrival(receiver: receiver, defender: corner, support: help, shell: shell,
                                                  alignment: alignment, air: air, goal: goal, vertical: false, lead: 1.2,
                                                  releaseTime: 2.6, travel: 1.0, seed: seed)
            XCTAssertNotEqual(arrival?.defender.id, corner.id)
            return arrival?.distance
        }
        var nearEndLine = 0, awayFromIt = 0
        for seed in UInt64(0)..<500 {
            for shell in [Coverage.press, .quarters] {
                for alignment in [ReceiverAlignment.slot, .outside] {
                    for air in 10...14 {
                        if helpArrives(air: air, goal: air - 8, shell: shell, alignment: alignment, seed: seed) != nil { nearEndLine += 1 }
                        if helpArrives(air: air, goal: 60, shell: shell, alignment: alignment, seed: seed) != nil { awayFromIt += 1 }
                    }
                    XCTAssertEqual(helpArrives(air: 12, goal: 30, shell: shell, alignment: alignment, seed: seed),
                                   helpArrives(air: 12, goal: 90, shell: shell, alignment: alignment, seed: seed))
                }
            }
        }
        XCTAssertGreaterThan(nearEndLine, awayFromIt)
    }
}
