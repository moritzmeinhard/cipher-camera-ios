import XCTest

@testable import CipherCamera

final class KeyedCipherTests: XCTestCase {
    private func check(_ code: String, _ group: Decoder.ManualGroup, _ key: String, _ plaintext: String,
                       file: StaticString = #filePath, line: UInt = #line) throws {
        let answers = Decoder.manual(code, group: group, key: key)
        XCTAssertEqual(answers.count, 1, file: file, line: line)
        let answer = try XCTUnwrap(answers.first, file: file, line: line)
        XCTAssertEqual(answer.text, plaintext, file: file, line: line)
        XCTAssertEqual(Decoder.ManualGroup(answer.id), group, file: file, line: line)
        XCTAssertEqual(answer.id.name, group.rawValue, file: file, line: line)
        XCTAssertEqual(answer.id.category, "Verschlüsselung", file: file, line: line)
    }

    func testVigenereSubtractsRepeatingKeyAndSkipsNonLetters() throws {
        try check("LXFOPVEFRNHR", .vigenere, "LEMON", "ATTACKATDAWN")
        try check("Ucyrjfy oy 9 en Eid.", .vigenere, " blume\n", "Treffen um 9 am Tor.")
        try check(" Ztqb\ngsi pcbc. ", .vigenere, "leMon", " Open\nthe door. ")
        try check("LÄX!F🙂O", .vigenere, "lemon", "AÄT!T🙂A")
    }

    func testClassicBeaufortSubtractsCiphertextFromKey() throws {
        try check("LLTOLBETLNPR", .beaufort, "LEMON", "ATTACKATDAWN")
        try check("FDD TNXGPIR HYC MS MLDC", .beaufort, "BLUME", "WIR TREFFEN UNS AM PARK")
        try check("Xpib\nuea jazu.", .beaufort, "LEMON", "Open\nthe door.")
        try check("Iuqhzxy aa 9 ep Sgv.", .beaufort, "blume", "Treffen um 9 am Tor.")
    }

    func testInvalidOrLongKeysAreNotSilentlyEdited() {
        for group in [Decoder.ManualGroup.vigenere, .beaufort] {
            for key in ["", " ", "L EMON", "L3MON", "ÖL", "STRAßE", "A-B", "A🎲", String(repeating: "A", count: 65)] {
                XCTAssertTrue(Decoder.manual("LXFOPVEFRNHR", group: group, key: key).isEmpty)
            }
            XCTAssertTrue(Decoder.manual("1234 × 3", group: group, key: "TEST").isEmpty)
            XCTAssertTrue(Decoder.manual(String(repeating: "B", count: 4097), group: group, key: "KEY").isEmpty)
        }
    }

    func testReadingDoesNotRetainKeywordInMethodOrMetadata() throws {
        for group in [Decoder.ManualGroup.vigenere, .beaufort] {
            let item = try XCTUnwrap(Decoder.manual("LXFOPVEFRNHR", group: group, key: "LEMON").first)
            XCTAssertFalse(item.id.name.contains("LEMON"))
            XCTAssertFalse(item.id.step.contains("LEMON"))
            XCTAssertFalse(item.reason.contains("LEMON"))
            XCTAssertFalse(String(reflecting: item.id).contains("LEMON"))
        }
    }

    func testSingleLetterKeyUsesExactRuleEvenWhenResultIsUnchanged() throws {
        try check("Test!", .vigenere, "A", "Test!")
        try check("Bca", .vigenere, "B", "Abz")
        try check("Abz", .beaufort, "A", "Azb")
    }

    func testMissingKeywordOffersManualMethodsAndMakesNoAutomaticClaim() throws {
        for (name, ciphertext) in [("Vigenère", "LXFOPVEFRNHR"), ("Beaufort", "LLTOLBETLNPR")] {
            let group = try XCTUnwrap(Decoder.ManualGroup(rawValue: name))
            XCTAssertTrue(Decoder.manual(ciphertext, group: group).isEmpty)
            let report = Decoder.analyze(ciphertext)
            XCTAssertNotEqual(report.status, .plausible)
            XCTAssertTrue(report.suggestions.isEmpty)
        }
    }
}
