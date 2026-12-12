import UIKit
import XCTest

@testable import CipherCamera

final class DecoderTests: XCTestCase {
    private func expect(
        _ source: String, _ method: CipherMethod, _ result: String, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let report = Decoder.analyze(source)
        XCTAssertEqual(report.status, .plausible, file: file, line: line)
        XCTAssertEqual(report.suggestions.first?.id, method, file: file, line: line)
        XCTAssertEqual(report.suggestions.first?.text, result, file: file, line: line)
        XCTAssertLessThanOrEqual(report.suggestions.count, 5, file: file, line: line)
    }

    func testDisplayName() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "Cipher")
    }

    func testRotations() {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        let plain = "HELLO WORLD"
        for n in 1...25 {
            let code = String(plain.map { c in alphabet.firstIndex(of: c).map { alphabet[($0 + n) % 26] } ?? c })
            expect(code, .caesar(n), plain)
        }
        let all = Decoder.analyze("URYYB JBEYQ").rotations
        XCTAssertEqual(all.count, 25)
        XCTAssertEqual(Set(all.map(\.text)).count, 25)
        XCTAssertEqual(all.filter { $0.id.name.contains("ROT13") }.count, 1)
        XCTAssertEqual(Decoder.transform("AbZ! 123 Ä", backwards: 1), "ZaY! 123 Ä")
    }
    func testAtbash() { expect("SVOOL DLIOW", .atbash, "HELLO WORLD") }
    func testAffine() { expect("RCLLA OAPLX", .affine(5, 8), "HELLO WORLD") }
    func testRailFence() {
        expect("HOLELWRDLO", .rail(3), "HELLOWORLD")
        expect("HLOOLELWRD", .rail(2), "HELLOWORLD")
    }
    func testBacon() {
        expect("AABBB AABAA ABABB ABABB ABBBA", .bacon, "HELLO")
        XCTAssertNil(Decoder.bacon("AABBB BBBBB"))
    }
    func testPolybius() { expect("23 15 31 31 34", .polybius, "HELLO") }
    func testTap() { expect(".. ... . ..... ... . ... . ... ....", .tap, "HELLO") }
    func testMorse() {
        expect(".... . .-.. .-.. --- / .-- --- .-. .-.. -..", .morse, "HELLO WORLD")
        XCTAssertNil(Decoder.separated("......-..", numbers: false))
    }
    func testNumbers() {
        expect("8-5-12-12-15", .numbers, "HELLO")
        XCTAssertNil(Decoder.separated("0 27", numbers: true))
    }
    func testHex() {
        expect("48 65 6C 6C 6F", .hex, "Hello")
        for bad in ["F", "A 0", "XY", "FFFF", "00", "1B", "AABBZZ"] { XCTAssertNil(Decoder.hex(bad)) }
    }
    func testBase64() {
        expect("SGVsbG8=", .base64, "Hello")
        for bad in ["SGVsbG8", "SGVsbG8==", "SGVsbG9=", "SGVs bG8=", "AA==", "////", "!@#$"] {
            XCTAssertNil(Decoder.base64(bad))
        }
    }
    func testNoGuess() {
        for (s, status) in [
            ("", Report.Status.empty), (" \n ", .empty), ("ABC", .short), ("XQFJBZPQA", .unknown),
            ("11 12 13 14", .ambiguous), ("Hello world", .readable), ("Das Versteck ist am Brunnen", .readable),
            (String(repeating: "A", count: 4097), .tooLong),
        ] {
            let r = Decoder.analyze(s)
            XCTAssertEqual(r.status, status, s)
            XCTAssertTrue(r.suggestions.isEmpty)
        }
    }

    func testVisionWithBundlePhoto() throws {
        let file = try XCTUnwrap(Bundle.main.url(forResource: "Example", withExtension: "jpg"))
        let text = try Recognition.read(Data(contentsOf: file))
        XCTAssertEqual(text, "GDV YHUVWHFN\nLVW DP EUXQQHQ")
        expect(text, .caesar(3), "DAS VERSTECK\nIST AM BRUNNEN")
    }
    func testBlankAndCorruptPhoto() throws {
        let data = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 400)).pngData { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
        }
        XCTAssertEqual(try Recognition.read(data), "")
        XCTAssertThrowsError(try Recognition.read(Data([0, 1, 2])))
    }

    func testFormatOnlyNotClaimedAsPlaintext() {
        let candidate = Decoder.analyze("58595A")
        XCTAssertEqual(candidate.status, .format)
        XCTAssertEqual(candidate.suggestions.first?.text, "XYZ")
        XCTAssertEqual(candidate.suggestions.first?.id, .hex)
        XCTAssertTrue(Decoder.analyze(".... .... .... ....").suggestions.isEmpty)
    }

    @MainActor func testImportFailureAndReset() {
        let state = Session()
        state.photo(nil)
        XCTAssertNotNil(state.problem)
        XCTAssertTrue(state.report.suggestions.isEmpty)
        state.reset()
        XCTAssertNil(state.problem)
        XCTAssertNil(state.original)
        XCTAssertTrue(state.input.isEmpty)
        XCTAssertTrue(state.raw.isEmpty)
    }
}
