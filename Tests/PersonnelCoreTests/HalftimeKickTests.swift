import XCTest
@testable import PersonnelCore

final class HalftimeKickTests: XCTestCase {
    func testFirstHalfHurryCanSpikeWithTheSamePlayersOrSendTheKickUnitOnFourth() throws {
        let clubs = Career(seed: 69503).clubs
        var spikes = 0, kicksWithoutSpike = 0, kicksAfterSpike = 0
        // The hurried kick unit only applies to a kick within the kicker's range. A last-snap try from beyond it does not
        // wait for the kick team, so it is not part of this check.
        func range(_ club: Int) -> Int { (try? Placekicking(AvailableRoster(clubs[club]).placekicker).range) ?? 0 }
        // Search fixtures until three of each rare two-minute ending have been checked. A hurried kick unit needs an
        // offense out of timeouts on fourth down in range, which is rarer now that offenses ration them (#404).
        for fixture in 0..<4096 {
            let home = fixture % clubs.count, away = (home + 1 + fixture / clubs.count % (clubs.count - 1)) % clubs.count
            var match = try FootballGame(home: clubs[home], away: clubs[away], seed: UInt64(69_500 + fixture))
            let game = match.finish()
            var remaining = [home: 3, away: 3]
            // Where the previous down left the ball: its gain, or where a fumble it kept was recovered (#224).
            func nextSpot(after previous: PlayEvent) -> Int {
                let end = previous.spot + previous.yards
                let late = FootballGame.onlyFumblerAdvances(down: previous.down, quarter: previous.quarter, playoff: false,
                                                            seconds: previous.seconds)
                if case let .offense(line)? = previous.contactFumble?.restart(fumbledAt: end, fourthDownOrLate: late) { return line }
                return end
            }
            for (i, play) in game.events.enumerated() where play.quarter <= 2 {
                defer { if let team = play.timeoutTeam { remaining[team, default: 0] -= 1 } }
                guard i > 0, play.quarter == 2, remaining[play.offenseID] == 0 else { continue }
                let previous = game.events[i - 1]
                guard previous.quarter == 2, previous.offenseID == play.offenseID,
                      previous.injuredID == nil, previous.timeoutTeam == nil else { continue }
                if play.spike == true {
                    spikes += 1
                    XCTAssertLessThan(play.down, 4)
                    XCTAssertTrue([.run, .scramble, .sack, .completion].contains(previous.kind))
                    XCTAssertNotEqual(previous.ranOutOfBounds, true)
                    XCTAssertEqual(play.spot, nextSpot(after: previous))
                    XCTAssertEqual(play.offensiveUnit, previous.offensiveUnit)
                    XCTAssertEqual(play.defensiveUnit, previous.defensiveUnit)
                    XCTAssertEqual(play.passerID, previous.offensiveUnit.first)
                    XCTAssertNil(play.targetID)
                    // The shortest snap-to-spike gap: a 3-second play plus the quickest 6-second lineup.
                    XCTAssertGreaterThanOrEqual(previous.seconds - play.seconds, 9)
                    let restored = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(play))
                    XCTAssertEqual(restored.film(name: String.init).result, "Spike · clock stopped")
                    continue
                }
                guard [.fieldGoal, .missedKick].contains(play.kind) else { continue }
                if previous.spike == true {
                    kicksAfterSpike += 1
                    XCTAssertEqual(play.spot, previous.spot)
                    XCTAssertEqual(play.down, previous.down + 1)
                    XCTAssertEqual(play.seconds, previous.seconds - 1)
                } else if play.down == 4, previous.seconds <= 47, 117 - play.spot <= range(play.offenseID),
                          [.run, .scramble, .completion, .sack].contains(previous.kind),
                          previous.ranOutOfBounds != true {
                    kicksWithoutSpike += 1
                    XCTAssertEqual(play.spot, nextSpot(after: previous))
                    // The kick team needs the same unit's shortest lineup (6 s) plus 8 s to switch units, after a
                    // play of at least a second. 18 held only while no short keep led into a 6-second lineup.
                    XCTAssertGreaterThanOrEqual(previous.seconds - play.seconds, 15)
                    XCTAssertEqual(play.offensiveUnit.count, 11)
                    XCTAssertNotEqual(play.offensiveUnit, previous.offensiveUnit)
                }
            }
            if min(spikes, kicksAfterSpike, kicksWithoutSpike) >= 3 { break }
        }
        XCTAssertGreaterThanOrEqual(min(spikes, kicksAfterSpike, kicksWithoutSpike), 3)
    }
}
