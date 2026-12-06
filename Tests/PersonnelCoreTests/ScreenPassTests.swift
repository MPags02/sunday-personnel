import XCTest
@testable import PersonnelCore

final class ScreenPassTests: XCTestCase {
    func testBrokenFlatTackleNamesOnlyDefendersOnThatPlayAndSurvivesReload() throws {
        let league = Career(seed: 64511)
        var misses = 0
        for seed in 1...12 {
            var game = try FootballGame(home: league.clubs[0], away: league.clubs[1], seed: UInt64(seed))
            for play in game.finish().events {
                // Screen escapes record their own missed tackle (#39) and are checked in ScreenFinisherTests.
                guard let pass = play.pass, pass.screen == nil,
                      pass.target == .outlet || (pass.backReadAlignment == .backfield && pass.target == .underneath && pass.secondRead?.targeted != true),
                      let pursuit = pass.catchPursuit, let missed = pursuit.beatenDefenderID else { continue }
                misses += 1
                XCTAssertEqual(play.kind, .completion)
                XCTAssertNil(play.pass?.screen)
                XCTAssertTrue(play.defensiveUnit.contains(missed))
                if let support = pursuit.supportTacklerID {
                    XCTAssertNotEqual(support, missed)
                    XCTAssertTrue(play.defensiveUnit.contains(support))
                    XCTAssertLessThan(play.points, 6)
                }
                if let bracket = pass.bracket, bracket.receiverID == play.targetID,
                   pass.catchPointDefenderID == bracket.safetyID {
                    XCTAssertEqual(missed, bracket.safetyID)
                    XCTAssertNotEqual(play.targetDefender, missed)
                } else {
                    XCTAssertEqual(play.targetDefender, missed)
                }
                let saved = try JSONEncoder().encode(play)
                let reopened = try JSONDecoder().decode(PlayEvent.self, from: saved)
                let chart = reopened.film(name: String.init).chart
                XCTAssertTrue(chart.contains(FilmFact(label: "Missed tackle", value: String(missed))))
                if let support = pursuit.supportTacklerID {
                    let finish = reopened.ranOutOfBounds == true ? "Pushed out by" : "Pursuit tackle"
                    if reopened.ranOutOfBounds == true { XCTAssertEqual(reopened.completionBoundary?.forcedBy, support) }
                    XCTAssertTrue(chart.contains(FilmFact(label: finish, value: String(support))))
                }
            }
        }
        XCTAssertGreaterThan(misses, 0)
    }

    func testUnblockedFlatDependsOnReceiverLocationAndTheAssignedDefender() {
        let clubs = Career(seed: 9043).clubs
        let back = clubs[0].depth(at: .rb)[0], linebacker = clubs[1].depth(at: .lb)[0]
        let safety = clubs[1].depth(at: .s)[0]
        var behind = 0, downfield = 0, squat = 0, losses = 0
        for draw in UInt64(1)...2048 {
            func gain(_ air: Int, open: Bool) -> Int {
                ReceivingPlay.flatGain(receiver: back, defender: linebacker, help: safety, air: air, room: 80, open: open,
                                       shell: .quarters, rotating: false, seed: draw).yards
            }
            behind += gain(-4, open: true)
            downfield += gain(4, open: true)
            let closed = gain(-4, open: false)
            squat += closed
            if closed < 4 { losses += 1 }
        }
        XCTAssertGreaterThan(behind, downfield)
        XCTAssertGreaterThan(behind, squat)
        XCTAssertGreaterThan(losses, 0)
    }

    func testTheLeadBlockerChangesTheResultOnTheSameScreenCalls() {
        let club = Career(seed: 97).clubs[0]
        let receiver = club.depth(at: .rb)[0]
        let force = club.depth(at: .cb)[0], pursuit = club.depth(at: .s)[0]
        var weak = club.depth(at: .og)[0], strong = weak
        weak.skills.technique = 45
        weak.skills.power = 50
        strong.skills.technique = 90
        strong.skills.power = 85
        let first = ScreenPass(blocker: weak, force: force, pursuit: pursuit, kind: .back)
        let second = ScreenPass(blocker: strong, force: force, pursuit: pursuit, kind: .back)
        var weakSeals = 0, strongSeals = 0, weakYards = 0, strongYards = 0
        for seed in UInt64(1)...2048 {
            let original = first.block(receiver: receiver, seed: seed).sealed
            let improved = second.block(receiver: receiver, seed: seed).sealed
            weakSeals += original ? 1 : 0
            strongSeals += improved ? 1 : 0
            weakYards += first.runAfterCatch(receiver: receiver, air: -4, sealed: original, seed: seed).yards
            strongYards += second.runAfterCatch(receiver: receiver, air: -4, sealed: improved, seed: seed).yards
        }
        XCTAssertGreaterThan(strongSeals, weakSeals)
        XCTAssertGreaterThan(strongYards, weakYards)
    }

    func testCheckdownLocationDependsOnAlignmentAndWhenTheQBThrows() {
        let club = Career(seed: 901).clubs[0]
        let back = club.depth(at: .rb)[0], end = club.depth(at: .te)[0]
        let early = ReceivingPlay.outletDepth(receiver: back, release: 1.45, draw: 0.35)
        let late = ReceivingPlay.outletDepth(receiver: back, release: 4.30, draw: 0.35)
        XCTAssertLessThan(early, 0)
        XCTAssertGreaterThan(late, 0)
        XCTAssertGreaterThan(ReceivingPlay.outletDepth(receiver: end, release: 1.45, draw: 0.35), early)
    }

    func testCompletedScreensIdentifyActiveEscortAndForceDefenderAndSurviveReload() throws {
        let clubs = Career(seed: 64513).clubs
        var seals = Set<Bool>(), catchesBehindLine = 0
        for seed in 1...12 {
            var game = try FootballGame(home: clubs[0], away: clubs[4], seed: UInt64(seed))
            let record = game.finish()
            let restored = try PropertyListDecoder().decode(GameRecord.self, from: PropertyListEncoder().encode(record))
            for play in restored.events {
                guard let pass = play.pass, pass.screen != nil else { continue }
                XCTAssertNil(pass.secondRead)
                XCTAssertNotEqual(pass.target, .outlet)
                if pass.result == .caught {
                    let block = try XCTUnwrap(pass.screenBlock)
                    seals.insert(block.sealed)
                    if try XCTUnwrap(pass.targetAirYards) < 0 { catchesBehindLine += 1 }
                    XCTAssertTrue(play.offensiveUnit.contains(block.blockerID))
                    XCTAssertTrue(play.defensiveUnit.contains(block.defenderID))
                    XCTAssertNotEqual(block.blockerID, play.targetID)
                    XCTAssertNotEqual(block.blockerID, play.blockerID)
                    XCTAssertNotEqual(block.blockerID, pass.otherRush?.blockerID)
                    XCTAssertNotEqual(block.blockerID, pass.blitz?.blockerID)
                    XCTAssertNotEqual(block.defenderID, pass.blitz?.rusherID)
                    XCTAssertTrue(play.film(name: String.init).chart.contains { $0.label == "Screen block" })
                } else { XCTAssertNil(pass.screenBlock) }
            }
        }
        XCTAssertEqual(seals, [true, false])
        XCTAssertGreaterThan(catchesBehindLine, 0)
    }
}
