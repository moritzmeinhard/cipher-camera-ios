import UIKit
import XCTest

@testable import CipherCamera

final class PhotoDecoderTests: XCTestCase {
    /// Exercise the same entry point as the picker and camera. No method is selected.
    @MainActor func testPhotoAsksForKeyBeforeAutomaticDecimalAnalysis() async throws {
        let source = "72 69 76 76 79"
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 1050, height: 680)
        let data = UIGraphicsImageRenderer(size: size, format: format).pngData { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            (source as NSString).draw(at: CGPoint(x: 180, y: 310), withAttributes: [
                .foregroundColor: UIColor.black,
                .font: UIFont.monospacedSystemFont(ofSize: 64, weight: .medium),
            ])
        }

        let model = Session()
        defer { model.reset() }
        model.photo(data)
        let deadline = ContinuousClock.now.advanced(by: .seconds(25))
        while model.stage == .reading && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertNil(model.problem)
        XCTAssertEqual(model.stage, .keyChoice)
        XCTAssertTrue(model.report.suggestions.isEmpty)
        model.continueWithoutKey()
        let analysisDeadline = ContinuousClock.now.advanced(by: .seconds(15))
        while model.stage == .reading, ContinuousClock.now < analysisDeadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(model.stage, .result)
        XCTAssertEqual(model.original, data)
        XCTAssertEqual(model.input, source)
        XCTAssertEqual(model.report.status, .plausible)
        XCTAssertEqual(model.report.suggestions.first?.id, .decimal)
        XCTAssertEqual(model.report.suggestions.first?.text, "HELLO")
    }
}
