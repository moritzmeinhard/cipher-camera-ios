import UIKit
import XCTest

@testable import CipherCamera

final class RecognitionBenchmarkTests: XCTestCase {
    func testSyntheticPrintedBaselineComparison() throws {
        let expected = ["DPY AYLMMLU BUZ HT WHYR", "SVOOL DLIOW", "GDV YHUVWHFN\nLVW DP EUXQQHQ",
                        "4 5 18 / 3 15 4 5", "QOAI Z0Q1", "THE BOX IS OPEN", "DAS RAETSEL IST KURZ"]
        let cases: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.12, 0.96, 38, 0), (0.44, 0.76, 35, 0), (0.15, 0.93, 26, 0.1),
            (0.16, 0.93, 35, -0.07), (0.36, 0.86, 28, 0),
            (0.64, 0.70, 28, 0.07), (0.59, 0.67, 19, -0.08),
        ]
        var totals = (old: 0, new: 0, oldExact: 0, newExact: 0, chars: 0)
        for (i, ref) in expected.enumerated() {
            let (ink, paper, size, angle) = cases[i]
            let data = image(ref, ink: ink, paper: paper, size: size, angle: angle)
            let before = try Recognition.baseline(data)
            let after = try Recognition.scan(data).text
            totals.old += distance(ref, before)
            totals.new += distance(ref, after)
            totals.chars += ref.count
            totals.oldExact += Int(before == ref ? 1 : 0)
            totals.newExact += Int(after == ref ? 1 : 0)
            print("OCR benchmark case \(i + 1): baseline \(distance(ref, before)), new \(distance(ref, after)) edit errors")
        }
        print("OCR benchmark: edits \(totals.old) → \(totals.new) / \(totals.chars) chars; exact \(totals.oldExact) → \(totals.newExact) / \(expected.count)")
        XCTAssertGreaterThan(totals.newExact, 0)
        XCTAssertLessThanOrEqual(totals.new, totals.old, "Printed OCR should not regress on this fixture set")
    }

    func testDistantNoteKeepsSmallCenteredText() throws {
        let truth = "DPY AYLMMLU BUZ HT WHYR"
        let config = UIGraphicsImageRendererFormat()
        config.scale = 1
        let size = CGSize(width: 3500, height: 2800)
        let data = UIGraphicsImageRenderer(size: size, format: config).pngData { ctx in
            UIColor(white: 0.91, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            (truth as NSString).draw(at: CGPoint(x: 1500, y: 1370), withAttributes: [
                .foregroundColor: UIColor(white: 0.31, alpha: 1),
                .font: UIFont.monospacedSystemFont(ofSize: 19, weight: .medium),
            ])
        }
        let before = try Recognition.baseline(data)
        let after = try Recognition.read(data)
        print("OCR distant-note benchmark: baseline \(distance(truth, before)), new \(distance(truth, after)) edit errors")
        XCTAssertEqual(after, truth)
    }

    private func image(_ text: String, ink: CGFloat, paper: CGFloat, size: CGFloat, angle: CGFloat) -> Data {
        let config = UIGraphicsImageRendererFormat()
        config.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1050, height: 850), format: config)
        return image.pngData { context in
            UIColor(white: paper, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1050, height: 850))
            context.cgContext.translateBy(x: 135, y: 310)
            context.cgContext.rotate(by: angle)
            (text as NSString).draw(at: .zero, withAttributes: [
                .foregroundColor: UIColor(white: ink, alpha: 1),
                .font: UIFont.monospacedSystemFont(ofSize: size, weight: .medium),
            ])
        }
    }

    private func distance(_ lhs: String, _ rhs: String) -> Int {
        let b = Array(rhs)
        var row = Array(0...b.count)
        for (i, x) in lhs.enumerated() {
            var next = [i + 1]
            for (j, y) in b.enumerated() {
                next.append(min(next[j] + 1, row[j + 1] + 1, row[j] + (x == y ? 0 : 1)))
            }
            row = next
        }
        return row.last ?? 0
    }
}
