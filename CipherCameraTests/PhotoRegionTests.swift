import SwiftUI
import XCTest
@testable import CipherCamera

final class PhotoRegionTests: XCTestCase {
    func testSelectionUsesDisplayedPhotoBoundsAndClampsDragging() throws {
        let fit = CGRect(x: 100, y: 30, width: 400, height: 200)
        let region = try XCTUnwrap(PhotoRegion.selection(from: CGPoint(x: 440, y: 180),
                                                         to: CGPoint(x: 50, y: 80), in: fit))
        XCTAssertEqual(region.minX, 0)
        XCTAssertEqual(region.minY, 0.25, accuracy: 0.0001)
        XCTAssertEqual(region.maxX, 0.85, accuracy: 0.0001)
        XCTAssertEqual(region.maxY, 0.75, accuracy: 0.0001)
        XCTAssertNil(PhotoRegion.selection(from: .zero, to: CGPoint(x: 2, y: 2), in: fit))
    }

    @MainActor private func sample() throws -> Data {
        let uniform = UIGraphicsImageRendererFormat()
        uniform.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1400, height: 440), format: uniform).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1400, height: 440))
            let font = UIFont.monospacedSystemFont(ofSize: 64, weight: .semibold)
            for (text, y) in [("CASE NOTES 2026", 65.0), ("DPY AYLMMLU BUZ HT WHYR", 267.0)] {
                (text as NSString).draw(at: .init(x: 150, y: y),
                                       withAttributes: [.font: font, .foregroundColor: UIColor.black])
            }
        }
        return try XCTUnwrap(image.pngData())
    }

    @MainActor func testCroppedRecheckRemovesOtherTextAndPreservesOriginal() async throws {
        let data = try sample()
        let bottom = PhotoRegion(rect: CGRect(x: 0, y: 0.50, width: 1, height: 0.5), turns: 0)
        let original = try Recognition.scan(data)
        XCTAssertTrue(original.asRead.contains("CASE NOTES"))
        let model = Session()
        model.photo(data, region: bottom)
        for _ in 0..<240 {
            if model.stage == .keyChoice { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(model.stage, .keyChoice)
        XCTAssertTrue(model.report.suggestions.isEmpty)
        model.continueWithoutKey()
        let analysisDeadline = ContinuousClock.now.advanced(by: .seconds(15))
        while model.stage == .reading, ContinuousClock.now < analysisDeadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(model.stage, .result)
        XCTAssertEqual(model.original, data)
        XCTAssertEqual(model.photoRegion, bottom)
        XCTAssertFalse(model.input.contains("CASE NOTES"))
        XCTAssertEqual(model.report.suggestions.first?.text, "WIR TREFFEN UNS AM PARK")
    }

    @MainActor func testQuarterTurnSwapsDimensionsAndOriginalBytesRemainUnchanged() throws {
        let data = try sample()
        let rotated = try PhotoRegion.image(data, turns: 1, limit: 2000)
        XCTAssertEqual(rotated.width, 440)
        XCTAssertEqual(rotated.height, 1400)
        XCTAssertEqual(try PhotoRegion(rect: PhotoRegion.full, turns: 0).data(from: data), data)
    }

    @MainActor func testOnlyControlsTurnRelativeToTheFixedPortraitCanvas() {
        XCTAssertEqual(Capture.controlRotation(for: .portrait), 0)
        XCTAssertEqual(Capture.controlRotation(for: .landscapeLeft), 90)
        XCTAssertEqual(Capture.controlRotation(for: .landscapeRight), -90)
        XCTAssertNil(Capture.controlRotation(for: .faceUp))
        XCTAssertNil(Capture.controlRotation(for: .unknown))
    }

    func testExplicitNumericKeyRecommendsOnlyValidColumnOrder() {
        XCTAssertEqual(Decoder.keyedFormatSuggestion("EVLNACDTESEAROFODEECWIREE", key: "532461")?.id, .columnar)
        XCTAssertNil(Decoder.keyedFormatSuggestion("EVLNACDTESEAROFODEECWIREE", key: "532464"))
        XCTAssertNil(Decoder.keyedFormatSuggestion("LXFOPVEFRNHR", key: "LEMON"))
    }

    func testKeySuggestionOnlyWithDistinctReadableResult() {
        XCTAssertEqual(Decoder.keyedSuggestion("LXFOPVEFRNHR", key: "LEMON")?.id, .vigenere)
        XCTAssertEqual(Decoder.keyedSuggestion("QNXEPVYTWTWP", key: "QUEENLY")?.id, .autokey)
        XCTAssertNil(Decoder.keyedSuggestion("ABC", key: "LEMON"))
        XCTAssertNil(Decoder.keyedSuggestion("HFDJXUZCZLSL", key: "ZZZZZ"))
    }
}
