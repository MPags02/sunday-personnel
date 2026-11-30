import XCTest
@testable import PersonnelCore

final class TwoTightEndJobTests: XCTestCase {
    func testProtectionReservesTheRightPlayerBeforeAssigningHisRoute() throws {
        let clubs = Career(seed: 76214).clubs
        let own = try AvailableRoster(clubs[0]), other = try AvailableRoster(clubs[1])
        var unit = own.offensiveUnit(twoEnds: true, wear: [:])
        let catcher = Skills(power: 42, speed: 94, technique: 80, awareness: 68, hands: 97, stamina: 78)
        let blocker = Skills(power: 96, speed: 49, technique: 83, awareness: 92, hands: 53, stamina: 78)
        func check(blockingSlot: Int) {
            let receivingSlot = blockingSlot == 9 ? 10 : 9
            unit[blockingSlot].skills = blocker
            unit[receivingSlot].skills = catcher
            var work = [Int:Int]()
            for sample in 0..<100 {
                var group = Formation(attackers: own, defenders: other, nickel: true, heavy: true,
                    targetDraw: 0.93, leftEdge: false, offensiveWear: [:], defensiveWear: [:], selectedOffense: unit)
                let helper = group.protectorInTwoEndSet(for: .protected, protectInside: false,
                                                       draw: (Double(sample) + 0.5) / 100)!
                work[helper.id,default:0] += 1
                group.callFirstRoute(for: .protected, reserving: helper.id)
                XCTAssertNotEqual(group.target.id,helper.id)
                if helper.id == unit[blockingSlot].id { XCTAssertEqual(group.target.id,unit[receivingSlot].id) }
                XCTAssertEqual(group.protectorInTwoEndSet(for:.protected, protectInside:true, draw:0.96)?.id,unit[1].id)
            }
            XCTAssertGreaterThan(work[unit[blockingSlot].id,default:0], work[unit[receivingSlot].id,default:0])
            XCTAssertGreaterThan(work[unit[1].id,default:0],0)
        }
        check(blockingSlot:9)
        check(blockingSlot:10)
        let threeWide = Formation(attackers: own, defenders: other, nickel: true, heavy: false, targetDraw:0.9,
                                  leftEdge:true, offensiveWear:[:], defensiveWear:[:])
        XCTAssertNil(threeWide.protectorInTwoEndSet(for:.spread, protectInside:false, draw:0.2))
    }
}
