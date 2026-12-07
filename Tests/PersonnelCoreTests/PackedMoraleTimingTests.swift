import Foundation
import XCTest
@testable import PersonnelCore

final class PackedMoraleTimingTests: XCTestCase {
    /// The exact previous pay path, including the compatibility dictionary getter.
    private func previousPay(in career: Career, for player: Athlete, estimate: Int) -> Double {
        guard let deal = career.market?.contracts[player.id], estimate > 0 else { return 0 }
        let share = (Double(deal.originalAnnual) - Double(estimate)) / Double(estimate)
        var pay = share >= -0.1 ? min(0.2, 0.1 + share * 0.5) : max(-1, (share + 0.1) * 2)
        let seasons = career.playerHistory?[player.id]?.count ?? 0
        if pay < 0, seasons < 4 {
            pay *= seasons < 3 ? 0.3 : 0.7
        }
        return pay
    }

    func testPayWithSevenThousandNineHundredFiledRetirees() throws {
        var career = Career(seed: 64511)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        let player = try XCTUnwrap(career.clubs[club].players.first)
        career.market?.contracts[player.id] = try Deal(annual: 2_000, years: 2, guaranteed: 0, shape: .even)
        let rows = (0..<6).reversed().map { PlayerSeason(year: career.year - $0, club: club, line: PlayerLine()) }
        let page = try XCTUnwrap(FiledPlayerSeasons(rows))
        let filed = 7_900
        var archive = PlayerHistoryArchive(wrappedValue: [player.id: rows])
        for index in 0..<filed { archive.filed[1_000_000 + index] = page }
        career.historyArchive = archive
        XCTAssertEqual(career.historyArchive.filed.count, filed)
        XCTAssertEqual(career.priorSeasons(player.id).count, rows.count)

        func time(_ read: () -> Double) -> (pay: Double, milliseconds: Double) {
            let start = DispatchTime.now().uptimeNanoseconds
            let pay = read()
            let end = DispatchTime.now().uptimeNanoseconds
            return (pay, Double(end - start) / 1_000_000)
        }

        for estimate in [2_000, 10_000] {
            let baseline = { self.previousPay(in: career, for: player, estimate: estimate) }
            let indexed = { career.moralePay(of: player, estimate: estimate) }
            XCTAssertEqual(indexed(), baseline())
            var oldTimes: [Double] = [], newTimes: [Double] = []
            for sample in 0..<5 {
                let old: (pay: Double, milliseconds: Double)
                let new: (pay: Double, milliseconds: Double)
                if sample.isMultiple(of: 2) {
                    old = time(baseline)
                    new = time(indexed)
                } else {
                    new = time(indexed)
                    old = time(baseline)
                }
                XCTAssertEqual(old.pay, new.pay)
                oldTimes.append(old.milliseconds)
                newTimes.append(new.milliseconds)
            }
            print("MORALE BENCHMARK filed=\(filed) estimate=\(estimate) old_ms=\(oldTimes.sorted()[2]) indexed_ms=\(newTimes.sorted()[2])")
        }
    }
}
