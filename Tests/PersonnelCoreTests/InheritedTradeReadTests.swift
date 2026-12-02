import XCTest
@testable import PersonnelCore

/// The trades a new league inherits are chosen by the buying club's staff read, never by true overalls.
final class InheritedTradeReadTests: XCTestCase {
    func testInheritedTradeUsesTheBuyersStaffRead() throws {
        let game = Career(seed: 684)
        var checked = 0, truthDiffers = 0
        for buyer in 0..<8 {
            let seller = (buyer + 5) % 32
            for position in [Position.ot, .wr, .cb, .lb, .edge] {
                guard let veteran = game.clubs[seller].depth(at: position).first,
                      let original = game.clubs[buyer].depth(at: position).last else { continue }
                for level in stride(from: 50.0, through: 90.0, by: 2.0) {
                    var developing = original
                    developing.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
                    func round(_ read: (Athlete) -> Int) -> Int? {
                        read(veteran) >= read(developing) + 8 ? (read(veteran) >= 82 ? 1 : 2) : nil
                    }
                    let staff = round { game.staffGrade(of: $0, for: buyer) }
                    XCTAssertEqual(game.inheritedTradeRound(veteran: veteran, developing: developing, buyer: buyer), staff)
                    if round(\.grade) != staff { truthDiffers += 1 }
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 400)
        XCTAssertGreaterThan(truthDiffers, 20, "True overalls would decide some of these trades differently.")
    }
}
