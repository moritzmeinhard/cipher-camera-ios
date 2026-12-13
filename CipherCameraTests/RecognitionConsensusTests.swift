import CoreGraphics
import XCTest

@testable import CipherCamera

final class RecognitionConsensusTests: XCTestCase {
    func testAgreementUsesAnObservedStringAndKeepsTheOriginal() {
        let options = ["MKL. RZT", "MKL. RZT", "MKL. RZT", "MKL. RZT", "MKL. RZT", "MKL. R2T"]
        let result = FramedText.choose("MKL RZT", readings: options)
        XCTAssertEqual(result.text, "MKL. RZT")
        XCTAssertTrue(options.contains(result.text))
        XCTAssertEqual(result.alternative, "MKL RZT")
        XCTAssertTrue(result.uncertain)
    }

    func testAmbiguousGlyphsAndTiesNeedReviewWithoutRewritingTheCode() {
        for (source, rival) in [("A0B XJZ 12", "AOB XJZ 12"), ("Q1Z. RTY 5", "QIZ. RTY 5")] {
            let conflict = FramedText.choose(source, readings: Array(repeating: rival, count: FramedText.count))
            XCTAssertEqual(conflict.text, source)
            XCTAssertTrue(conflict.uncertain)
            XCTAssertEqual(conflict.alternative, rival)
        }
        let tied = FramedText.choose("Z-77 KQF VWR", readings: [
            "Z-77 KQF VWR", "Z-77 KQF VWR", "Z-77 KQF VWR",
            "Z-77 KQF VXR", "Z-77 KQF VXR", "Z-77 KQF VXR",
        ])
        XCTAssertEqual(tied.text, "Z-77 KQF VWR")
        XCTAssertTrue(tied.uncertain)
    }

    func testSingleReadingCannotInventTextOnBlankPaper() {
        let empty = FramedText.choose("", readings: ["XYR ZPQ", "", "", "", "", ""])
        XCTAssertTrue(empty.text.isEmpty)
        let conflicting = FramedText.choose("", readings: ["AXB", "XBY", "JKZ", "", "", ""])
        XCTAssertTrue(conflicting.text.isEmpty)
        let clear = FramedText.choose("AZX.7", readings: Array(repeating: "AZX.7", count: FramedText.count))
        XCTAssertFalse(clear.uncertain)
        XCTAssertNil(clear.alternative)
    }

    func testFramingIsBoundedAndPlainNumbersUseTheGapCheck() throws {
        let dc = try XCTUnwrap(CGContext(data: nil, width: 900, height: 130, bitsPerComponent: 8,
                                        bytesPerRow: 900, space: CGColorSpaceCreateDeviceGray(),
                                        bitmapInfo: CGImageAlphaInfo.none.rawValue))
        let image = try XCTUnwrap(dc.makeImage())
        let q = TextQuad(tl: CGPoint(x: 0.1, y: 0.8), tr: CGPoint(x: 0.9, y: 0.8),
                         bl: CGPoint(x: 0.1, y: 0.2), br: CGPoint(x: 0.9, y: 0.2))
        XCTAssertFalse(FramedText.shouldCheck(image, regions: [q], reading: "12 5 125"))
        XCTAssertTrue(FramedText.shouldCheck(image, regions: [q], reading: "RR JD TDZ"))
        let sheet = try XCTUnwrap(FramedText.sheet(image))
        XCTAssertLessThanOrEqual(sheet.width, 1950)
        XCTAssertLessThanOrEqual(sheet.height, 1560)
    }
}
