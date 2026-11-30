import XCTest
@testable import PersonnelCore

final class ScreenPassTests: XCTestCase {
    func testAFreeDefenderCanHelpFinishAScreenWithoutReassigningTheBlockOrCatch() throws {
        let clubs = Career(seed: 64513).clubs
        // A near safety, an underneath linebacker and a tackle who cleared the pocket.
        let examples = [(1, 2, 73001, 96, 142, 149), (18, 19, 73018, 66, 1948, 1938), (9, 30, 73649, 112, 3049, 3033)]
        for (home, away, seed, playID, primary, helper) in examples {
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: UInt64(seed))
            var witnessed = false
            game.observePass = { _, id, matchup, draw in
                guard id == playID, let screen = matchup.screen else { return }
                var withoutPursuit = matchup
                withoutPursuit.screen?.alignment = nil
                var joint: TackleCredit?, solo: TackleCredit?
                let play = Passing.resolve(matchup, seed: draw) { joint = $0 }
                let control = Passing.resolve(withoutPursuit, seed: draw) { solo = $0 }
                XCTAssertEqual(play.result, .caught)
                XCTAssertEqual(play.targetAirYards, control.targetAirYards)
                XCTAssertEqual(play.target, control.target)
                XCTAssertEqual(play.screenBlock, control.screenBlock)
                XCTAssertEqual(joint?.playerID, primary)
                XCTAssertEqual(solo, TackleCredit(playerID: primary))
                XCTAssertEqual(joint?.assistID, helper)
                XCTAssertNotEqual(helper, screen.force.id)
                XCTAssertLessThan(play.yards, control.yards)
                if helper == matchup.rushPersonnel?.inside.id {
                    XCTAssertTrue(play.pressured)
                    XCTAssertEqual(play.screenBlock?.sealed, true)
                }
                witnessed = true
            }
            let book = game.finish()
            XCTAssertTrue(witnessed)
            let snap = try XCTUnwrap(book.events.first { $0.id == playID })
            XCTAssertEqual(snap.tackle, TackleCredit(playerID: primary, assistID: helper))
            XCTAssertTrue(snap.defensiveUnit.contains(primary) && snap.defensiveUnit.contains(helper))
            XCTAssertGreaterThan(book.players[helper]?.recordedTackles?.assists ?? 0, 0)
            let archived = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(snap))
            XCTAssertEqual(archived.tackle, snap.tackle)
            XCTAssertEqual(archived.pass?.screenBlock, snap.pass?.screenBlock)
        }
    }

    func testBrokenFlatTackleNamesOnlyDefendersOnThatPlayAndSurvivesReload() throws {
        let league = Career(seed: 64511)
        var misses = 0
        for seed in 1...12 {
            var game = try FootballGame(home: league.clubs[0], away: league.clubs[1], seed: UInt64(seed))
            for play in game.finish().events {
                guard let pass = play.pass, pass.target == .outlet || (pass.backReadAlignment == .backfield && pass.target == .underneath && pass.secondRead?.targeted != true),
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
                    XCTAssertTrue(chart.contains(FilmFact(label: "Pursuit tackle", value: String(support))))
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
