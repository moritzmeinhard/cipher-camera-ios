import XCTest

@testable import CipherCamera

final class ColumnarTests: XCTestCase {
    private func decrypt(_ code: String, _ key: String, file: StaticString = #filePath, line: UInt = #line) throws -> String {
        let group = try XCTUnwrap(Decoder.ManualGroup(rawValue: "Spaltentransposition"), file: file, line: line)
        let reading = try XCTUnwrap(Decoder.manual(code, group: group, key: key).first, file: file, line: line)
        XCTAssertEqual(Decoder.ManualGroup(reading.id), group, file: file, line: line)
        XCTAssertFalse(reading.id.name.contains(key), file: file, line: line)
        return reading.text
    }

    func testZebrasWithShortFinalRowAndNumericReadOrder() throws {
        let code = "EVLNA CDTES EAROF ODEEC WIREE"
        for key in ["ZEBRAS", "zebras", "5 3 2 4 6 1", "5,3,2,4,6,1", "532461"] {
            XCTAssertEqual(try decrypt(code, key), "WEAREDISCOVEREDFLEEATONCE")
        }
    }

    func testGermanAndRepeatedKeyLettersUseStableAlphabeticalOrder() throws {
        XCTAssertEqual(try decrypt("ISFNNCDHEZEADT", "BALLOON"), "FINDEDENSCHATZ")
        XCTAssertEqual(try decrypt("PEOREDNBETOHX", "BALLOON"), "OPENTHEREDBOX")
        XCTAssertEqual(try decrypt("NROPHDEEBOTEX", "Wind"), "OPENTHEREDBOX")
        XCTAssertEqual(try decrypt("DNAIDCZFESTNEH", "4 2 1 3"), "FINDEDENSCHATZ")
    }

    func testExistingNaturalOrderDoesNotBecomeASecondAutomaticMethod() throws {
        let code = "AEIBFJCGKDH"
        XCTAssertEqual(try decrypt(code, "ABCD"), "ABCDEFGHIJK")
        XCTAssertEqual(Decoder.scytale(code, columns: 4), "ABCDEFGHIJK")
        XCTAssertNil(Decoder.scytale(code, columns: 0))
        XCTAssertNil(Decoder.scytale(code, columns: 13))
        let conventional = Decoder.analyze("HLOOLELWRD")
        XCTAssertEqual(conventional.suggestions.map(\.id), [.rail(2)])
    }

    func testInvalidPermutationsAndOverlongKeysAreRejected() throws {
        let group = try XCTUnwrap(Decoder.ManualGroup(rawValue: "Spaltentransposition"))
        for key in ["", " ", "X", "1 1 3", "0 1 2", "1 2 4", "3 1", "2 1,", "1,,2", "3 -1 2",
                    "31A", "B L U M E", "BÄUME", "1.2.3", "A234", String(repeating: "A", count: 33)] {
            XCTAssertTrue(Decoder.manual("LETTERS", group: group, key: key).isEmpty)
        }
        XCTAssertThrowsError(try Decoder.keyed("ABC", group: group, key: "ABCDE"))
    }
}
