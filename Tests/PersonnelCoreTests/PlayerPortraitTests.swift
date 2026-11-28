import XCTest
@testable import PersonnelCore

final class PlayerPortraitTests: XCTestCase {
    func testReleasedPortraitKeepsItsFaceWhenUniformChanges() throws {
        let career = try XCTUnwrap(UUID(uuidString: "25F86BD9-4855-426D-B956-FC294C260AE4"))
        let college = PlayerPortrait(career: career, player: 3_027_160, affiliation: "Port Union")
        let pro = PlayerPortrait(career: career, player: 3_027_160, affiliation: "Prairie City Bison")

        XCTAssertEqual(college.layers.map(\.part), ["jersey", "neck", "collar", "ears", "jaw1", "planes",
            "beard6", "eyes3", "brow2", "nose1", "mouth0", "moustache", "detail1", "hair5"])
        XCTAssertEqual(college.colors["skin"], "965C40")
        XCTAssertEqual(college.colors["hair"], "693F2E")
        XCTAssertEqual(college.layers.first?.sx, 0.96)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        XCTAssertEqual(try encoder.encode(college.layers), try encoder.encode(pro.layers))
        for (ink, value) in college.colors where !["kit", "kitDark", "trim"].contains(ink) {
            XCTAssertEqual(pro.colors[ink], value)
        }
        XCTAssertNotEqual(college.field, pro.field)
    }
}
