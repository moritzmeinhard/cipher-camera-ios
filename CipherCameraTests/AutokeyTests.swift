import XCTest

@testable import CipherCamera

final class AutokeyTests: XCTestCase {
    func testPlaintextFeedbackBeyondInitialKey() throws {
        let group = try XCTUnwrap(Decoder.ManualGroup(rawValue: "Autokey"))
        let reading = try Decoder.keyed("QNXEPVYTWTWP", group: group, key: "QUEENLY")
        XCTAssertEqual(reading.text, "ATTACKATDAWN")
        XCTAssertEqual(Decoder.ManualGroup(reading.id), group)
        XCTAssertEqual(reading.id.name, group.rawValue)
        XCTAssertNotEqual(Decoder.manual("QNXEPVYTWTWP", group: .vigenere, key: "QUEENLY").first?.text, reading.text)
        XCTAssertNotEqual(Decoder.analyze("QNXEPVYTWTWP").status, .plausible)
    }

    func testGermanEnglishAndNonAlphabeticCharactersDoNotAdvancePrimer() throws {
        let group = try XCTUnwrap(Decoder.ManualGroup(rawValue: "Autokey"))
        for (code, key, plain) in [
            ("PIEWI IMA VGKEGR", "KARTE", "FINDE DEN SCHATZ"),
            ("YTCB ILR\nKLH SSA", "key", "OPEN THE\nRED BOX"),
            ("Darpb Dewe!", "wagen", "Hallo Welt!"),
            ("Mfvywis zq 9 ng Fod.", "TOR", "Treffen um 9 am Tor."),
            ("QNXÄEPV🙂YTWTWP", "QUEENLY", "ATTÄACK🙂ATDAWN"),
        ] {
            XCTAssertEqual(Decoder.manual(code, group: group, key: key).map(\.text), [plain])
        }
    }

    func testMissingAndInvalidPrimerReturnNoReading() throws {
        let group = try XCTUnwrap(Decoder.ManualGroup(rawValue: "Autokey"))
        for key in ["", " ", "K3Y", "A-B", "Ä", String(repeating: "A", count: 65)] {
            XCTAssertTrue(Decoder.manual("QNXEPVYTWTWP", group: group, key: key).isEmpty)
        }
        XCTAssertThrowsError(try Decoder.keyed("1 2 ?", group: group, key: "KEY"))
    }
}
