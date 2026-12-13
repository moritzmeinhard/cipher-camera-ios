import XCTest

@testable import CipherCamera

final class PlayfairTests: XCTestCase {
    func testKnownSquareLeavesFillerLettersVisible() throws {
        let group = try XCTUnwrap(Decoder.ManualGroup(rawValue: "Playfair"))
        let code = "BM OD ZB XD NA BE KU DM UI XM MO UV IF"
        let report = Decoder.analyze(code)
        XCTAssertNotEqual(report.status, .plausible)
        XCTAssertTrue(Decoder.manual(code, group: group).isEmpty)
        let reading = try Decoder.keyed(code, group: group, key: "Playfair Example")
        XCTAssertEqual(reading.text, "HIDETHEGOLDINTHETREXESTUMP")
        XCTAssertEqual(Decoder.ManualGroup(reading.id), group)
        XCTAssertEqual(reading.id.name, group.rawValue)
        XCTAssertEqual(reading.id.category, "Verschlüsselung")
    }

    func testPairHintNeverCreatesAResultAndDoesNotMaskOtherMethods() {
        let input = "BM OD ZB XD NA BE KU DM UI XM MO UV IF"
        let report = Decoder.analyze(input)
        XCTAssertTrue(report.suggestions.isEmpty)
        XCTAssertEqual(Decoder.keyHint(for: input, report: report)?.group, .playfair)
        for plain in ["AB CD", "AA BC XY UX NQ", "AB AB AB AB AB", "AB CD EF IJ KH",
                      "44 45 52 20 43 4F 44 45", "my an at in of to", "72 69 76 76 79", "ABCD EFGHIJ"] {
            XCTAssertNil(Decoder.keyHint(for: plain, report: Decoder.analyze(plain)), plain)
        }
    }

    func testGermanEnglishAndRepeatedKeywordLetters() throws {
        let group = try XCTUnwrap(Decoder.ManualGroup(rawValue: "Playfair"))
        for (code, key, plain) in [
            ("FC TS TZ GZ KT", "BLUME", "DASROTETOR"),
            ("cfsupm\nvnmtbz", "MONARCHY", "HELXLOWORLDX"),
            ("IPDOSPHOQK", "BOOT", "DIEBRUECKE"),
            ("PSFGGFLMCYFDLY", "BAUM", "TREFFENUMZEHNX"),
        ] {
            XCTAssertEqual(try Decoder.keyed(code, group: group, key: key).text, plain)
        }
    }

    func testRejectsBrokenPairsAndDoesNotGuessMissingLetters() throws {
        let group = try XCTUnwrap(Decoder.ManualGroup(rawValue: "Playfair"))
        for code in ["", "A", "A BC", "AA", "IJ", "ab\ncc", "ZZ AA", "XY-12", "Aß", "A☃", "AB C!"] {
            XCTAssertTrue(Decoder.manual(code, group: group, key: "BLUME").isEmpty)
        }
        for key in ["", "  ", "ÄPFEL", "PLAY-FAIR", "KEY7", String(repeating: "A", count: 65)] {
            XCTAssertTrue(Decoder.manual("ABCD", group: group, key: key).isEmpty)
        }
    }
}
