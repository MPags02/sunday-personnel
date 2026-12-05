import XCTest
@testable import PersonnelCore

final class CareerArchivePageTests: XCTestCase {
    func testReadsStandardRawLZ4AndLegacyUncompressedPages() throws {
        let encoded = Data([0x35, 65, 66, 67, 3, 0, 0x50, 49, 50, 51, 52, 53])
        let decoded = Data("ABCABCABCABC12345".utf8)
        XCTAssertEqual(try CareerArchivePage(encoded, expandedSize: decoded.count).read(), decoded)
        XCTAssertEqual(try CareerArchivePage(decoded).read(), decoded)
    }

    func testRejectedMalformedMatchesAndIncorrectSize() throws {
        let backReferencePastStart = Data([0x35, 65, 66, 67, 4, 0, 0x50, 49, 50, 51, 52, 53])
        let truncatedMatch = Data([0x35, 65, 66, 67, 3])
        let otherwiseValid = Data([0x35, 65, 66, 67, 3, 0, 0x50, 49, 50, 51, 52, 53])
        XCTAssertThrowsError(try CareerArchivePage(backReferencePastStart, expandedSize: 17).read())
        XCTAssertThrowsError(try CareerArchivePage(truncatedMatch, expandedSize: 17).read())
        XCTAssertThrowsError(try CareerArchivePage(otherwiseValid, expandedSize: 18).read())
    }

    func testPlatformArchiveEncoderRoundTrips() throws {
        let raw = Data("League record\n".utf8).flatMap { Array(repeating: $0, count: 2_000) }
        let data = Data(raw)
        let page = CareerArchivePage.storing(data)
        #if canImport(Compression)
        XCTAssertLessThan(page.bytes.count, data.count)
        XCTAssertEqual(page.expandedSize, data.count)
        #endif
        XCTAssertEqual(try page.read(), data)
    }
}
