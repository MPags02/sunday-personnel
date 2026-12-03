import Foundation
import XCTest
@testable import PersonnelCore

final class ScreenTackleHelpTests: XCTestCase {
    /// Replays each screen with nobody free to help. Help may only name a second defender on a held
    /// receiver. The catch, the block, the yards, the first tackler and every escape stay identical.
    func testHelpOnlyNamesASecondDefenderOnAHeldScreenReceiver() throws {
        let clubs = Career(seed: 64513).clubs
        var helped = 0, shared = 0, linemen = 0, held = 0
        for fixture in 0..<120 {
            let home = fixture % 32, away = (home + 5 + fixture / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 73_000 + UInt64(fixture))
            game.observePass = { _, _, matchup, seed in
                guard let screen = matchup.screen else { return }
                var alone = matchup
                alone.screen?.front = []
                alone.screen?.chasers = []
                alone.catchHelp = nil
                alone.openFieldChase = nil
                var credit: TackleCredit?, control: TackleCredit?
                let played = Passing.resolve(matchup, seed: seed) { credit = $0 }
                let solo = Passing.resolve(alone, seed: seed) { control = $0 }
                XCTAssertEqual(played.result, solo.result)
                XCTAssertEqual(played.yards, solo.yards)
                XCTAssertEqual(played.screenBlock, solo.screenBlock)
                XCTAssertEqual(played.screenRecovery, solo.screenRecovery)
                XCTAssertEqual(played.catchPursuit?.beatenDefenderID, solo.catchPursuit?.beatenDefenderID)
                guard played.result == .caught, played.catchPursuit == nil, played.screenRecovery == nil,
                      let credit else { return }
                held += 1
                XCTAssertEqual(credit.playerID, control?.playerID)
                XCTAssertTrue([screen.force.id, screen.pursuit.id].contains(credit.playerID))
                guard let assist = credit.assistID else { return }
                helped += 1
                if credit.shared == true { shared += 1 }
                XCTAssertNotEqual(assist, credit.playerID)
                XCTAssertNotNil(credit.shared)
                XCTAssertLessThan(played.yards, matchup.yardsToGoal)
                if screen.front.contains(where: { $0.player.id == assist }) { linemen += 1 }
                if assist == screen.force.id {
                    XCTAssertEqual(played.screenBlock?.sealed, true, "An unsealed force is the first tackler.")
                }
            }
            _ = game.finish()
        }
        XCTAssertGreaterThan(held, 0)
        XCTAssertGreaterThan(helped, 0)
        XCTAssertLessThan(helped, held, "Help needs a defender who can physically get there.")
        XCTAssertGreaterThan(shared, 0)
        XCTAssertGreaterThan(linemen, 0, "Linemen who were let through can turn and help.")
    }

    /// A force player sealed by the escort cannot leave the block to help until it ends.
    func testASealedForceHelpsOnlyAfterTheEscortLetsHimGo() throws {
        let club = Career(seed: 97).clubs[0]
        let receiver = club.depth(at: .wr)[0], pursuit = club.depth(at: .s)[0]
        var force = club.depth(at: .cb)[0], escort = club.depth(at: .og)[0]
        let geometry = ThrowGeometry(depthBehindLine: 6, lateralDistance: 12, airYards: -2)
        func helps(_ seed: UInt64) -> Bool {
            let screen = ScreenPass(blocker: escort, force: force, pursuit: pursuit, kind: .perimeter)
            return screen.helper(primary: pursuit, receiver: receiver, yardsAfterCatch: 4, sealed: true, geometry: geometry,
                                 release: 1.5, flight: 0.4, shell: .quarters, underneath: [], seed: seed)?.id == force.id
        }
        escort.skills.technique = 99; escort.skills.speed = 99; escort.skills.power = 99
        force.skills.awareness = 30; force.skills.speed = 30; force.skills.technique = 30
        XCTAssertFalse((UInt64(1)...400).contains(where: helps), "A dominant escort holds the force past the stop.")
        escort.skills.technique = 30; escort.skills.speed = 30; escort.skills.power = 30
        force.skills.awareness = 99; force.skills.speed = 99; force.skills.technique = 99
        XCTAssertTrue((UInt64(1)...400).contains(where: helps), "A force who sheds the escort at once can help.")
        // Nobody helps a receiver who goes down where he caught the ball.
        let screen = ScreenPass(blocker: escort, force: force, pursuit: pursuit, kind: .perimeter)
        XCTAssertNil(screen.helper(primary: pursuit, receiver: receiver, yardsAfterCatch: 0, sealed: true, geometry: geometry,
                                   release: 1.5, flight: 0.4, shell: .quarters, underneath: [], seed: 1))
    }
}
