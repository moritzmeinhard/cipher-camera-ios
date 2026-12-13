import XCTest

@testable import CipherCamera

final class ASCIITests: XCTestCase {
    private func expect(_ source: String, _ method: String, _ answer: String,
                        file: StaticString = #filePath, line: UInt = #line) throws {
        let report = Decoder.analyze(source)
        XCTAssertEqual(report.status, .plausible, file: file, line: line)
        let winner = try XCTUnwrap(report.suggestions.first, file: file, line: line)
        XCTAssertEqual(winner.id.name, method, file: file, line: line)
        XCTAssertEqual(winner.id.category, "Textkodierung", file: file, line: line)
        XCTAssertEqual(winner.text, answer, file: file, line: line)
        XCTAssertEqual(report.suggestions.count, 1, file: file, line: line)
    }

    func testSevenAndEightBitSuggestTheCorrectWidth() throws {
        try expect("1001000 1000101 1001100 1001100 1001111", "Binär-ASCII · 7 Bit", "HELLO")
        try expect("01001000 01000001 01001100 01001100 01001111", "Binär-ASCII · 8 Bit", "HALLO")
        try expect("10010001000101100110010011001001111", "Binär-ASCII · 7 Bit", "HELLO")
        try expect("0100100001100101011011000110110001101111", "Binär-ASCII · 8 Bit", "Hello")
    }

    func testDecimalWithSpacesCommasAndWrappedLines() throws {
        try expect("72 69 76 76 79", "Dezimal-ASCII", "HELLO")
        try expect("072, 097,108,\t108,111,032,087,101,108,116", "Dezimal-ASCII", "Hallo Welt")
        try expect("79 80 69 78 32\n84 72 69 32\n66 79 88", "Dezimal-ASCII", "OPEN THE BOX")
        try expect("72 65 76 76 79 10 87 69 76 84", "Dezimal-ASCII", "HALLO\nWELT")
    }

    func testDecimalAndHexCollisionHasNoWinner() {
        let report = Decoder.analyze("65 66 67")
        XCTAssertEqual(report.status, .ambiguous)
        XCTAssertTrue(report.suggestions.isEmpty)
        XCTAssertEqual(Set(report.unresolved.map(\.text)), ["ABC", "efg"])
        XCTAssertEqual(Set(report.unresolved.map(\.id)), [.decimal, .hex])
    }

    func testNoPlausibleWinnerForShortOrDamagedGroups() {
        for s in ["72 73", "0100000101000010", "01001000 1000101 01001100 01001100 01001111",
                  "72,,69,76,76,79", "72 69 76 76 79,", "72 69 76 76 79 127", "72 69 76 76 79 0",
                  "72 +69 76 76 79", "72 -69 76 76 79", "72 69 76 76 79 128", "7269767679"] {
            XCTAssertNotEqual(Decoder.analyze(s).status, .plausible, s)
        }
    }

    func testManualASCIIRespectsCharacterBoundariesAndUsesOnlyASCII() {
        let samples = [
            ("0001001 1000001 0001101 0001010", "\tA\r\n"),
            ("0100000101000010\n01000011", "ABC"),
            ("01000001,01000010,01000011", "ABC"),
        ]
        for (code, text) in samples {
            XCTAssertEqual(Decoder.manual(code, group: .binary).map(\.text), [text])
            XCTAssertTrue(Decoder.manual(code, group: .decimal).isEmpty)
        }
        for code in ["0101010 10001010", "010000010", "11111111", "00011111", "01111111",
                     "01000001, ,01000010", "11000011 10100100", "0100000I"] {
            XCTAssertTrue(Decoder.manual(code, group: .binary).isEmpty, code)
        }
        XCTAssertEqual(Decoder.manual("32 65 9 66 13 10", group: .decimal).map(\.text), [" A\tB\r\n"])
        for code in ["0", "127", "00123", "126 255", "195 164", "10 13", "65 026 70",
                     "65 ６６ 67", "65 +66 67", "65,,66", "65 66,", "65 66 67x", "65 66 67/68"] {
            XCTAssertTrue(Decoder.manual(code, group: .decimal).isEmpty, code)
        }
    }

    func testAmbiguousBitWidthDoesNotPreferTheFirstFormat() {
        let code = "01000001001000100111110001001011010110100111100001001110"
        let report = Decoder.analyze(code)
        XCTAssertEqual(report.status, .ambiguous)
        XCTAssertTrue(report.suggestions.isEmpty)
        XCTAssertEqual(Set(Decoder.manual(code, group: .binary).map(\.text)), ["A\"|KZxN", " HODZipN"])
    }

    func testMethodCategoriesDistinguishNumbersTextEncodingAndCiphers() {
        XCTAssertEqual(Decoder.analyze("8-5-12-12-15").suggestions.first?.id.category, "Zahlencode")
        XCTAssertEqual(Decoder.analyze("23 15 31 31 34").suggestions.first?.id.category, "Zahlencode")
        XCTAssertEqual(Decoder.analyze("SVOOL DLIOW").suggestions.first?.id.category, "Verschlüsselung")
        XCTAssertEqual(Decoder.analyze("SGVsbG8=").suggestions.first?.id.category, "Textkodierung")
    }
}
