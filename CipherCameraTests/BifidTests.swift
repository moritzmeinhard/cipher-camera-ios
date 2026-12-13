import XCTest

@testable import CipherCamera

final class BifidTests: XCTestCase {
    func testKnownBifidVectorsAndShortFinalBlock() throws {
        for (cipher, keyword, length, plain) in [
            ("APIAI", "SECRET", 3, "DCODE"),
            ("DBAKS", "MESSAGE", 3, "BIFID"),
            ("CSKMOPRTZX", "blume", 5, "DASROTETOR"),
            ("SEHKL FBWRT EKY", "BAUM", 5, "TREFFENUMZEHN"),
            ("YSOMOUAYDR", "MONARCHY", 5, "HELLOWORLD"),
        ] {
            let item = try Decoder.keyed(cipher, group: .bifid, key: keyword, period: length)
            XCTAssertEqual(item.text, plain)
            XCTAssertEqual(item.id, .bifid(length))
            XCTAssertEqual(Decoder.ManualGroup(item.id), .bifid)
        }
    }

    func testWholeBlockCanBeLongerThanTheInput() throws {
        for period in [15, 4096] {
            let item = try Decoder.keyed("IDIDQDGMZTWTZAK", group: .bifid, key: "GARDEN", period: period)
            XCTAssertEqual(item.text, "MEETMEATTHEPARK")
        }
    }

    func testInvalidPeriodKeywordOrAlphabetIsNotSilentlyCorrected() {
        for period in [-5, 0, 1, 4097, Int.max] {
            XCTAssertTrue(Decoder.manual("APIAI", group: .bifid, key: "SECRET", period: period).isEmpty)
        }
        for key in ["", "K7", "Ö", "A!"] {
            XCTAssertTrue(Decoder.manual("APIAI", group: .bifid, key: key, period: 3).isEmpty)
        }
        for text in ["A", "A B2", "", "ÜB"] {
            XCTAssertTrue(Decoder.manual(text, group: .bifid, key: "SECRET", period: 3).isEmpty)
        }
    }

    func testBifidRequiresKeywordAndPeriodRatherThanGuessingEither() throws {
        let group = try XCTUnwrap(Decoder.ManualGroup(rawValue: "Bifid"))
        XCTAssertTrue(Decoder.manual("APIAI", group: group).isEmpty)
        XCTAssertTrue(Decoder.manual("APIAI", group: group, key: "SECRET").isEmpty)
        XCTAssertThrowsError(try Decoder.keyed("APIAI", group: group, key: "SECRET"))
        XCTAssertNotEqual(Decoder.analyze("CSKMOPRTZX").status, .plausible)
    }
}
