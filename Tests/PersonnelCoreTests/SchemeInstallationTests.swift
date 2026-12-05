import XCTest
@testable import PersonnelCore

final class SchemeInstallationTests: XCTestCase {
    func testTwoUnpracticedChangesRestoreTheActualPartialFamiliarityAfterReload() throws {
        var game = Career(seed: 52917)
        let club = game.openings[1]
        try game.acceptJob(club)
        let incumbent = try XCTUnwrap(game.staffMember(.defense, club: club))
        let candidates = try XCTUnwrap(game.staffOffice?.candidates)
        let first = try XCTUnwrap(candidates.first { $0.role == .defense && $0.defense == .disguise })
        let second = try XCTUnwrap(candidates.first { $0.role == .defense && $0.defense == .quarters })
        XCTAssertEqual(incumbent.defense, .press)
        game.clubs[club].plan.defensiveFamiliarity = 0.68
        for coach in [first, second] {
            let offer = StaffHireRoute.available(coach.id, as: .defense)
            XCTAssertTrue(try XCTUnwrap(game.previewStaffHire(offer)).summary.contains { $0.contains("new scheme, 40% familiar") })
            try game.fillStaffJob(offer)
            XCTAssertEqual(game.clubs[club].plan.defensiveFamiliarity, 0.4)
        }
        var reopened = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(reopened.staffOffice?.lastPracticeBeforeInstall?.keys.sorted(), [club])
        let returning = StaffHireRoute.available(incumbent.id, as: .defense)
        XCTAssertTrue(try XCTUnwrap(reopened.previewStaffHire(returning)).summary.contains { $0.contains("returning scheme, 68% familiar") })
        try reopened.fillStaffJob(returning)
        XCTAssertEqual(reopened.clubs[club].plan.defensiveFamiliarity, 0.68)
        XCTAssertNil(reopened.staffOffice?.lastPracticeBeforeInstall?[club])
    }

    func testOffenseAndDefenseEachRecoverTheirPracticedSchemeUnderTheActualCaller() throws {
        // The first league whose candidates include a hirable head coach with another offense and a coordinator with another defense.
        var found: (Career, Int, StaffMember, StaffMember, StaffMember, StaffMember)?
        for seed: UInt64 in 76122...76161 where found == nil {
            var start = Career(seed: seed)
            let club = start.openings[0]
            try start.acceptJob(club)
            // The original head coach calls the offense himself, so his return restores the scheme he practiced.
            guard let originalHead = start.staffMember(.head, club: club), originalHead.callsOffense,
                  let originalDC = start.staffMember(.defense, club: club),
                  let candidates = start.staffOffice?.candidates else { continue }
            let head = candidates.first {
                guard $0.role == .head, let offer = start.previewStaffHire(.available($0.id, as: .head)) else { return false }
                return offer.canHire && offer.caller.attack != originalHead.attack
            }
            let dc = candidates.first { $0.role == .defense && $0.defense != originalDC.defense }
            if let head, let dc { found = (start, club, originalHead, originalDC, head, dc) }
        }
        var (game, club, originalHead, originalDC, head, dc) = try XCTUnwrap(found)
        game.clubs[club].plan.offensiveFamiliarity = 0.75
        try game.hire(head.id, for: .head)
        try game.hire(dc.id, for: .defense)
        try game.hire(originalDC.id, for: .defense)
        XCTAssertEqual(game.clubs[club].plan.offensiveFamiliarity, 0.4)
        XCTAssertEqual(game.clubs[club].plan.defensiveFamiliarity ?? 1, 1)
        let returnHead = StaffHireRoute.available(originalHead.id, as: .head)
        let original = try XCTUnwrap(game.previewStaffHire(returnHead))
        XCTAssertTrue(original.summary.contains { $0.contains("returning scheme, 75% familiar") && $0.contains(originalHead.name) }, "\(original.summary)")
        try game.fillStaffJob(returnHead)
        XCTAssertEqual(game.clubs[club].plan.offensiveFamiliarity, 0.75)
        XCTAssertEqual(game.clubs[club].plan.defensiveFamiliarity ?? 1, 1)
    }

    func testActualSeasonPracticeAndExhibitionsEachEndTheUnpracticedInterval() throws {
        var start = Career(seed: 76122)
        let club = start.openings[0]
        try start.acceptJob(club)
        let original = try XCTUnwrap(start.staffMember(.defense, club: club))
        let replacement = try XCTUnwrap(start.staffOffice?.candidates.first { $0.role == .defense && $0.defense != original.defense })
        try start.hire(replacement.id, for: .defense)
        for camp in [false, true] {
            var game = start
            if camp {
                game.market?.phase = .camp
                try game.playPreseason()
            } else {
                try game.advanceWeek()
            }
            XCTAssertNil(game.staffOffice?.lastPracticeBeforeInstall)
            XCTAssertEqual(try XCTUnwrap(game.clubs[club].plan.defensiveFamiliarity), 0.4 + replacement.defensiveInstallStep, accuracy: 0.00001)
            let returnOffer = StaffHireRoute.available(original.id, as: .defense)
            XCTAssertTrue(try XCTUnwrap(game.previewStaffHire(returnOffer)).summary.contains { $0.contains("new scheme, 40% familiar") })
            try game.fillStaffJob(returnOffer)
            XCTAssertEqual(game.clubs[club].plan.defensiveFamiliarity, 0.4)
        }
    }

    func testOldAppointmentWithoutAPracticeRecordKeepsOnlyItsKnownFamiliarity() throws {
        var game = Career(seed: 76122)
        let club = game.openings[0]
        try game.acceptJob(club)
        let original = try XCTUnwrap(game.staffMember(.defense, club: club))
        let replacement = try XCTUnwrap(game.staffOffice?.candidates.first { $0.role == .defense && $0.defense != original.defense })
        try game.hire(replacement.id, for: .defense)
        let encoded = try JSONEncoder().encode(XCTUnwrap(game.staffOffice))
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        old.removeValue(forKey: "lastPracticeBeforeInstall")
        game.staffOffice = try JSONDecoder().decode(StaffOffice.self, from: JSONSerialization.data(withJSONObject: old))
        let route = StaffHireRoute.available(original.id, as: .defense)
        XCTAssertTrue(try XCTUnwrap(game.previewStaffHire(route)).summary.contains { $0.contains("new scheme, 40% familiar") })
        try game.fillStaffJob(route)
        XCTAssertEqual(game.clubs[club].plan.defensiveFamiliarity, 0.4)
        let back = StaffHireRoute.available(replacement.id, as: .defense)
        XCTAssertTrue(try XCTUnwrap(game.previewStaffHire(back)).summary.contains { $0.contains("returning scheme, 40% familiar") })
    }
}
