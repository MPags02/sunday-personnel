import Dispatch
import XCTest
@testable import PersonnelCore

final class OverallOnlyScoutingTimingTests: XCTestCase {
    func testSameMarketLinesAcrossPairedReads() throws {
        var career = try Career.firstAppointment(seed: 918)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        let rival = (club + 1) % career.clubs.count
        let known = career.clubs[club].players
        let unfamiliar = career.clubs[rival].players.filter {
            !career.proScoutingReport(for: $0, observer: club).known
        }
        XCTAssertGreaterThan(known.count, 20)
        XCTAssertGreaterThan(unfamiliar.count, 20)

        for (label, players) in [("known", known), ("rival", unfamiliar)] {
            func read(full: Bool) -> [MarketLine] {
                if full {
                    return players.map { player in
                        MarketLine(position: player.position, name: player.name,
                                   range: career.proScoutingReport(for: player, observer: club).range)
                    }
                }
                return players.map { career.marketLine(for: $0, observer: club) }
            }

            let expected = read(full: true)
            XCTAssertEqual(read(full: false), expected)

            func measure(full: Bool) -> Double {
                let start = DispatchTime.now().uptimeNanoseconds
                var lines: [MarketLine] = []
                for _ in 0..<24 { lines.append(contentsOf: read(full: full)) }
                let elapsed = DispatchTime.now().uptimeNanoseconds - start
                XCTAssertEqual(lines.count, expected.count * 24)
                for offset in stride(from: 0, to: lines.count, by: expected.count) {
                    XCTAssertEqual(Array(lines[offset..<(offset + expected.count)]), expected)
                }
                return Double(elapsed) / 1_000_000
            }

            for pair in 0..<7 {
                let fullFirst = pair.isMultiple(of: 2)
                let first = measure(full: fullFirst)
                let second = measure(full: !fullFirst)
                let full = fullFirst ? first : second
                let overall = fullFirst ? second : first
                print("Market badges \(label) pair=\(pair + 1) rows=\(players.count * 24) full=\(full)ms overall=\(overall)ms")
            }
        }
    }
}
