import XCTest
@testable import PersonnelCore

final class ClosingRunFitTests: XCTestCase {
    func testFitterMustReachTheOtherShoulderWhileTheRunnerIsStillDriving() throws {
        let clubs = Career(seed: 10862).clubs
        let group = Formation(attackers: try AvailableRoster(clubs[19]), defenders: try AvailableRoster(clubs[3]),
                              nickel: true, heavy: false, targetDraw: 0.4, leftEdge: true,
                              offensiveWear: [:], defensiveWear: [:])
        var random = RandomSource(seed: 12)
        let fit = RunFitArrival(in: group, track: .outside, space: 0.7, safetyDown: false, scraping: nil, draw: &random)
        let fitSide = fit.fitWidth - fit.trackWidth - 0.045 * fit.trackWidth * fit.fitDepth
        func contact(_ player: Athlete, side: Double) -> SupportRunContact {
            SupportRunContact(player: player, depth: 2, approachSide: side, runnerSpeed: 6.0)
        }
        let outside = group.defense[7]
        let opposing = contact(outside, side: fitSide > 0 ? -4 : 4)
        let sameSide = contact(outside, side: -opposing.approachSide)
        func stop(_ first: SupportRunContact, originalDepth: Double = 3, travel: Double = 4) -> (depth: Double, shared: Bool)? {
            fit.closingFit(after: first, fittedDepth: originalDepth, soloTravel: travel, runner: group.back, tired: 0)
        }
        let shortened = try XCTUnwrap(stop(opposing)?.depth)
        XCTAssertGreaterThanOrEqual(shortened, 3)
        XCTAssertLessThan(shortened, 6)
        XCTAssertNil(stop(sameSide))
        XCTAssertNil(stop(contact(fit.defender, side: opposing.approachSide)))
        XCTAssertNil(stop(opposing, originalDepth: 4, travel: 1))
        XCTAssertNil(stop(opposing, originalDepth: 3.9, travel: 2.1))
    }

    func testLiveAssistedRunUsesOneFilmLineAndBothActualPlayerRecords() throws {
        // Take the first opening play, over a range of game seeds, that is a run finished by its first tackler with help.
        let clubs = Career(seed: 64513).clubs
        var found: (game: FootballGame, play: PlayEvent)?
        for seed: UInt64 in 25634...25833 where found == nil {
            var game = try FootballGame(home: clubs[23], away: clubs[30], seed: seed, fourthQuarterSeconds: 525,
                                        homeDriveAt: 42, homeTimeouts: 3)
            guard let play = game.advance(), play.kind == .run, let first = play.firstRunContact, !first.escaped,
                  play.tackle?.playerID == first.defenderID, play.tackle?.assistID != nil else { continue }
            found = (game, play)
        }
        let (game, play) = try XCTUnwrap(found)
        let first = try XCTUnwrap(play.firstRunContact)
        let tackle = try XCTUnwrap(play.tackle)
        let assist = try XCTUnwrap(tackle.assistID)
        XCTAssertEqual(play.kind, .run)
        XCTAssertFalse(first.escaped)
        XCTAssertEqual(tackle.playerID, first.defenderID)
        XCTAssertTrue(play.defensiveUnit.contains(assist))
        XCTAssertNotEqual(first.defenderID, assist)
        let shared = try XCTUnwrap(tackle.shared, "A live run with help says whether the tackle was shared.")
        XCTAssertEqual(game.record.players[tackle.playerID]?.recordedTackles?.withAssist, shared ? 0 : 1)
        XCTAssertEqual(game.record.players[tackle.playerID]?.recordedTackles?.assists, shared ? 1 : 0)
        XCTAssertEqual(game.record.players[assist]?.recordedTackles?.assists, 1)

        let reopened = try PropertyListDecoder().decode(GameRecord.self, from: PropertyListEncoder().encode(game.record))
        XCTAssertEqual(reopened.events.first?.tackle, tackle)
        let lookup = Dictionary(uniqueKeysWithValues: clubs[30].players.map { ($0.id, $0.name) })
        let film = play.film { lookup[$0] ?? String($0) }
        let facts = film.chart + film.credits
        let names = try (XCTUnwrap(lookup[first.defenderID]), XCTUnwrap(lookup[assist]))
        XCTAssertEqual(facts.filter { $0.value.contains(names.0) && $0.value.contains(names.1) }.count, 1)
        XCTAssertFalse(facts.contains { $0.label == "Tackle assist" })

        var beforeCharts = play
        beforeCharts.tackle = nil
        let legacy = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(beforeCharts))
        XCTAssertNil(legacy.tackle)
        var old = GameRecord(homeID: clubs[23].id, awayID: clubs[30].id)
        old.append(legacy)
        XCTAssertNil(old.players[assist]?.recordedTackles)

        func finish(_ alter: (inout PlayEvent) -> Void) -> TackleCredit? {
            var changed = play
            alter(&changed)
            changed.finishTackleChart()
            return changed.tackle
        }
        XCTAssertNil(finish { $0.points = 6 })
        XCTAssertNil(finish { $0.ranOutOfBounds = true })
        XCTAssertNil(finish { $0.kind = .fumble })
    }

    func testReceiverBlockCanKeepACornerOutOfAnAlreadyHeldRun() throws {
        let clubs = Career(seed: 10862).clubs
        let offense = try AvailableRoster(clubs[19]), defense = try AvailableRoster(clubs[3])
        func formation(block: Double) -> Formation {
            var players = offense.offensiveUnit(twoEnds: false, wear: [:])
            for slot in 7...9 {
                players[slot].skills.technique = block
                players[slot].skills.power = block
            }
            return Formation(attackers: offense, defenders: defense, nickel: true, heavy: false, targetDraw: 0.4,
                             leftEdge: true, offensiveWear: [:], defensiveWear: [:], selectedOffense: players)
        }
        let weak = formation(block: 48), strong = formation(block: 90)
        var freeCorners = 0, blockedCorners = 0
        for i in 0..<1_500 {
            let seed = UInt64(i) &* 0xf5444e364e7abf49
            var random = RandomSource(seed: seed)
            let track: RunFitArrival.Track = i % 3 == 0 ? .inside : i % 3 == 1 ? .outside : .cutback
            let fit = RunFitArrival(in: weak, track: track, space: 0.65, safetyDown: false, scraping: nil, draw: &random)
            let first = i.isMultiple(of: 2) ? 2.0 : 4.0, pressed = i.isMultiple(of: 4)
            let travel = 1.0 + Double(i % 6) * 0.50
            func boxGetsThereFirst(_ group: Formation) -> Bool {
                fit.secondaryContact(in: group, before: first, shell: .quarters, safetyDown: false,
                                     pressed: pressed, seed: seed) == nil
            }
            guard boxGetsThereFirst(weak), boxGetsThereFirst(strong) else { continue }
            func cornerJoined(_ group: Formation) -> Bool {
                guard let help = fit.closingSupport(in: group, at: first, soloTravel: travel, shell: .quarters,
                                                    safetyDown: false, pressed: pressed, tired: 0, seed: seed) else { return false }
                XCTAssertTrue(group.defense.contains { $0.id == help.player.id })
                XCTAssertNotEqual(help.player.id, fit.defender.id)
                XCTAssertGreaterThanOrEqual(help.depth, first)
                XCTAssertLessThanOrEqual(help.depth, first + travel - 0.399)
                return help.player.position == .cb
            }
            freeCorners += cornerJoined(weak) ? 1 : 0
            blockedCorners += cornerJoined(strong) ? 1 : 0
            XCTAssertNil(fit.closingSupport(in: weak, at: first, soloTravel: 0.25, shell: .quarters,
                                            safetyDown: false, pressed: pressed, tired: 0, seed: seed))
        }
        XCTAssertGreaterThan(freeCorners, blockedCorners)
    }
}
