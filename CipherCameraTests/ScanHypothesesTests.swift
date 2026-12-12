import XCTest

@testable import CipherCamera

final class ScanHypothesesTests: XCTestCase {
    func testPhysicalDigitGapCreatesBoundedCandidate() {
        let glued = "45 18 / 3 15 4 5"
        var x = 0.0
        let glyphs = glued.enumerated().map { index, c -> ScanHypotheses.Digit in
            defer { x += c == " " ? 10 : 8 }
            if index == 1 { x += 8 }
            return .init(value: c, minX: x, maxX: x + 7)
        }
        let alternatives = ScanHypotheses.spacedNumbers(glyphs)
        XCTAssertEqual(alternatives.first, "4 5 18 / 3 15 4 5")
        let answer = ScanHypotheses.select(primary: glued,
            candidates: alternatives.map { .init(text: $0, evidence: .digitGeometry, hint: 9) }, uncertain: true)
        XCTAssertEqual(Decoder.analyze(answer.selected).suggestions.first?.text, "DER CODE")
        XCTAssertTrue(answer.alternatives.contains(glued))
        XCTAssertTrue(answer.needsReview)
    }

    func testTightPairsAreNotSilentlySplit() {
        let digits = Array("121425")
        let boxes = digits.enumerated().map {
            ScanHypotheses.Digit(value: $0.element, minX: Double($0.offset) * 7, maxX: Double($0.offset) * 7 + 7)
        }
        XCTAssertTrue(ScanHypotheses.spacedNumbers(boxes).isEmpty)
    }

    func testInkCanRecoverMorseWhenVisionOnlySeesPunctuation() {
        let code = "--- .--. . -. / - .... . / .-. . -.. / -... --- -..-"
        let scan = ScanHypotheses.select(primary: "•\n. −. −./\n..",
                candidates: [.init(text: code, evidence: .ink, hint: 12)], uncertain: true)
        XCTAssertEqual(scan.selected, code)
        XCTAssertEqual(Decoder.analyze(scan.selected).suggestions.first?.text, "OPEN THE RED BOX")
        XCTAssertTrue(scan.needsReview)
        XCTAssertEqual(Decoder.separated("−·· · −·−·", numbers: false), "DEC")
    }

    func testImageEvidenceSeparatesTwoOtherwisePlausibleMorseReadings() {
        let expected = "--- .--. . -. / - .... . / .-. . -.. / -... --- -..-"
        let near = "--- .--. . -. / - .... . / .- . -.. / -... --- -..-"
        let candidates: [ScanHypotheses.Hypothesis] = [
            .init(text: near, evidence: .ink, hint: 50),
            .init(text: expected, evidence: .ink, hint: 63),
        ]
        let scan = ScanHypotheses.select(primary: "", candidates: candidates, uncertain: false)
        XCTAssertEqual(Decoder.analyze(scan.selected).suggestions.first?.text, "OPEN THE RED BOX")
        XCTAssertTrue(scan.needsReview)
        XCTAssertTrue(scan.alternatives.contains(near))
    }

    func testClearPrimaryTextIsNeverReplacedByALuckyGuess() {
        let primary = "DAS VERSTECK IST AM BRUNNEN"
        let chosen = ScanHypotheses.select(primary: primary,
                    candidates: [.init(text: "SVOOL DLIOW", evidence: .vision)], uncertain: false)
        XCTAssertEqual(chosen.selected, primary)
    }

    func testSyntheticInkUnderShadowsAndColor() {
        for blue in [true, false] {
            let code = "--- .--. . -. / - .... . / .-. . -.. / -... --- -..-"
            let (bytes, width, height) = sheet(blue: blue)
            let candidates = MorseInk.read(rgba: bytes, width: width, height: height)
            XCTAssertEqual(candidates.first?.reading, "OPEN THE RED BOX")
            XCTAssertEqual(candidates.first?.code, code)
        }
    }

    func testPlainPaperDoesNotProduceMorse() {
        XCTAssertTrue(MorseInk.read(rgba: Array(repeating: 167, count: 260 * 180 * 4),
                                   width: 260, height: 180).isEmpty)
    }

    private func sheet(blue: Bool) -> ([UInt8], Int, Int) {
        let w = 555, h = 305
        var px = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let shadow = max(0, 40 - abs(x - 120) / 3)
                let light = UInt8(201 + (x * 7 + y * 11) % 7 - shadow + y / 12)
                for c in 0..<3 { px[4 * (y * w + x) + c] = light }
            }
        }
        func stroke(_ symbol: Character, x: Int, y: Int) {
            let width = symbol == "-" ? 18 : (symbol == "/" ? 14 : 4)
            let height = symbol == "/" ? 27 : 4
            for yy in 0..<height {
                for xx in 0..<width {
                    if symbol == "/" && abs(xx - (width - 1 - yy / 2)) > 1 { continue }
                    let xi = x + xx
                    let yi = y + yy + xi / 17
                    let i = (yi * w + xi) * 4
                    guard i + 2 < px.count else { continue }
                    let light = Int(px[i])
                    px[i] = UInt8(light - (blue ? 61 : 42))
                    px[i + 1] = UInt8(light - (blue ? 53 : 42))
                    px[i + 2] = UInt8(light - (blue ? 15 : 42))
                }
            }
        }
        let rows = ["--- .--. . -. /", "- .... . / .-. . -.. /", "-... --- -..-"]
        for (i, row) in rows.enumerated() {
            var x = 47
            for token in row.split(separator: " ") {
                for symbol in token {
                    let baseline = 35 + i * 70 + (symbol == "/" ? -11 : (symbol == "." ? 9 : 0))
                    stroke(symbol, x: x, y: baseline)
                    x += (symbol == "-" ? 18 : symbol == "/" ? 14 : 4) + 10
                }
                x += 26
            }
        }
        return (px, w, h)
    }
}
