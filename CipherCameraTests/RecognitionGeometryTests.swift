import UIKit
import XCTest

@testable import CipherCamera

final class RecognitionGeometryTests: XCTestCase {
    // Each box represents a visible stroke group. Text and raster geometry
    // are intentionally independent so the proposed spaces have to come from ink.
    private func strip(_ widths: [Int], gaps: [Int], dots: Set<Int> = [], fleck: Bool = false) -> TextStrip {
        let w = widths.reduce(48, +) + gaps.reduce(0, +)
        var pixels = [UInt8](repeating: 0, count: w * 72)
        for y in 0..<72 {
            for x in 0..<w {
                pixels[y * w + x] = UInt8(225 - 110 * x / w)
            }
        }
        var x = 24
        for (i, width) in widths.enumerated() {
            if i > 0 { x += gaps[i - 1] }
            let start = dots.contains(i) ? 54 : 15
            for y in start..<57 {
                for j in x..<(x + width) where j < x + 5 || j >= x + width - 5 || y < start + 4 || y >= 53 {
                    pixels[y * w + j] = 45
                }
            }
            x += width
        }
        if fleck { pixels[55 * w + 19] = 0 }
        return TextStrip(width: w, height: 72, gray: pixels)
    }

    func testVisibleGapsCanSeparateNumbersWithoutChangingDigits() {
        let row = strip([18, 32, 32, 18, 32, 32, 18, 32, 31], gaps: [15, 4, 19, 15, 4, 20, 15, 16])
        XCTAssertEqual(row.spaced("125 125 125"), "125 125 12 5")
        XCTAssertNil(row.spaced("125 125 12 5"))
        XCTAssertNil(row.spaced("125 125 12"))
    }

    func testNarrowOnesAndUniformTrackingAreNotSpaces() {
        let serial = strip([31, 30, 17, 17, 30, 31, 30, 30, 17], gaps: [4, 8, 12, 13, 4, 4, 3, 8])
        XCTAssertNil(serial.spaced("001102201"))
        let widelyTracked = strip(Array(repeating: 20, count: 8), gaps: Array(repeating: 18, count: 7))
        XCTAssertNil(widelyTracked.spaced("11111111"))
        XCTAssertNil(widelyTracked.spaced("20261205"))
    }

    func testLettersFollowInkEvenWithoutDictionarySupport() {
        let row = strip([28, 27, 24, 28, 32, 26, 29, 22, 36], gaps: [5, 6, 22, 5, 5, 24, 6, 6])
        XCTAssertEqual(row.spaced("KXJNTWBZR"), "KXJ NTW BZR")
    }

    func testRepeatedBaselineDotsSurviveAndIsolatedDirtDoesNot() {
        let row = strip([32, 3, 27, 3, 32, 3], gaps: [5, 22, 5, 23, 5], dots: [1, 3, 5])
        XCTAssertEqual(row.spaced("WAR."), "W. A. R.")
        XCTAssertNil(row.spaced("W. A. R."))
        let noise = strip([27, 26, 26], gaps: [5, 6], fleck: true)
        XCTAssertNil(noise.spaced("ABC"))
    }

    func testProjectionFollowsWritingDirectionAtAnyQuarterTurn() {
        for angle in [0.0, -0.3, .pi / 2, -.pi / 2, .pi] {
            func point(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: 0.5 + cos(angle) * x - sin(angle) * y, y: 0.5 + sin(angle) * x + cos(angle) * y)
            }
            func word(_ x: Double, _ y: Double) -> TextQuad {
                TextQuad(tl: point(x, y), tr: point(x + 0.24, y),
                         bl: point(x, y - 0.07), br: point(x + 0.24, y - 0.07))
            }
            let a = word(-0.3, 0.24), b = word(0.05, 0.24), c = word(-0.3, 0.05)
            XCTAssertEqual(TextQuad.rows([b, c, a]), [[2, 0], [1]])
            XCTAssertEqual(a.overlap(with: a), 1, accuracy: 0.001)
            XCTAssertEqual(a.overlap(with: c), 0, accuracy: 0.001)
        }
    }

    func testDigitsCannotBeReinterpretedAsMorseInk() {
        XCTAssertFalse(Recognition.shouldReadInk("0123456789"))
        XCTAssertFalse(Recognition.shouldReadInk("4 5 18 / 3 15 4 5"))
        XCTAssertFalse(Recognition.shouldReadInk("A.B.C. 22:30"))
        XCTAssertTrue(Recognition.shouldReadInk("·−· / .--."))
        XCTAssertTrue(Recognition.shouldReadInk(""))
    }

    @MainActor func testPhotoReachesTheParkAfterChoosingNoKey() async throws {
        let config = UIGraphicsImageRendererFormat()
        config.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 1280, height: 840), format: config).pngData { ctx in
            UIColor(white: 0.87, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1280, height: 840))
            ctx.cgContext.translateBy(x: 200, y: 320)
            ctx.cgContext.rotate(by: 0.12)
            ("DPY AYLMMLU BUZ HT WHYR" as NSString).draw(at: .zero, withAttributes: [
                .font: UIFont.monospacedSystemFont(ofSize: 50, weight: .medium),
                .foregroundColor: UIColor(white: 0.19, alpha: 1),
            ])
        }
        let session = Session()
        session.photo(photo)
        let deadline = ContinuousClock.now.advanced(by: .seconds(45))
        while session.stage == .reading, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(session.stage, .keyChoice)
        XCTAssertTrue(session.report.suggestions.isEmpty)
        session.continueWithoutKey()
        let analysisDeadline = ContinuousClock.now.advanced(by: .seconds(15))
        while session.stage == .reading, ContinuousClock.now < analysisDeadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(session.stage, .result)
        XCTAssertEqual(session.original, photo)
        XCTAssertEqual(session.input, "DPY AYLMMLU BUZ HT WHYR")
        XCTAssertEqual(session.report.suggestions.first?.id, .caesar(7))
        XCTAssertEqual(session.report.suggestions.first?.text, "WIR TREFFEN UNS AM PARK")
        XCTAssertNil(session.problem)
    }
}
