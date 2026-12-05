import Foundation
import XCTest
@testable import PersonnelCore

final class ReceivingTimeoutReplayTests: XCTestCase {
    func testReplayHalftimeReceivingTimeouts() throws {
        let clubs = Career(seed: 69504).clubs
        var nextPlays: [String: Int] = [:]
        var returnsWithReply = 0
        var knownFixture: [[String: String]] = []

        for round in 0..<160 {
            let home = round % 32
            let away = (home + 1 + round / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: UInt64(69_500 + round))
            let events = game.finish().events
            for (index, snap) in events.enumerated() where snap.quarter == 2 && snap.down == 3 {
                guard let next = events.dropFirst(index + 1).first else { continue }
                if round == 19 && next.quarter == 2 && next.down == 4 && next.spot == 45 && next.toGo == 3 {
                    knownFixture.append(["at": String(next.seconds), "next": String(describing: next.kind),
                                         "timeout": snap.receivingTimeoutAt.map(String.init) ?? "none",
                                         "gained": String(next.yards)])
                }
                guard snap.receivingTimeoutAt != nil else { continue }
                let kind = String(describing: next.kind)
                nextPlays[kind, default: 0] += 1
                if next.kind == .punt, let receiving = snap.timeoutTeam,
                   events.dropFirst(index + 2).prefix(while: { $0.quarter == 2 }).contains(where: { $0.offenseID == receiving && $0.down > 0 }) {
                    returnsWithReply += 1
                }
            }
        }

        let report: [String: Any] = ["games": 160, "afterTimeout": nextPlays, "puntsWithReply": returnsWithReply,
                                     "reportedFourthAndThree": knownFixture]
        let output = try JSONSerialization.data(withJSONObject: report, options: .sortedKeys)
        print("HALFTIME_TIMEOUT_REPLAY \(String(decoding: output, as: UTF8.self))")
    }
}
