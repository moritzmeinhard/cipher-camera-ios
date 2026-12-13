import Foundation
import XCTest
@testable import CipherCamera

final class KeyConfirmationTests: XCTestCase {
    @MainActor func testConfirmedPhotoResultPersistsAndCanBeReplacedWithoutSavingKey() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let history = ScanHistory(root: root)
        let session = Session(history: history)
        let photo = Data([30, 42, 18])
        let source = "LXFOPVEFRNHR"
        session.original = photo
        session.input = source
        session.stage = .keyChoice
        let first = try Decoder.keyed(source, group: .vigenere, key: "LEMON")
        session.confirm(first, using: KeyInputDraft(value: "LEMON", method: .vigenere, period: nil))
        XCTAssertEqual(session.stage, .result)
        XCTAssertEqual(session.confirmedReading?.text, "ATTACKATDAWN")
        XCTAssertTrue(session.report.suggestions.isEmpty)
        let id = try XCTUnwrap(session.savedID)
        XCTAssertEqual(session.keyDraft?.value, "LEMON")

        let store = ScanHistory(root: root)
        let saved = try XCTUnwrap(store.scans.first)
        XCTAssertEqual(saved.id, id)
        XCTAssertEqual(saved.confirmedMethod, .vigenere)
        XCTAssertEqual(try Data(contentsOf: store.photo(for: saved)), photo)
        let metadata = try String(contentsOf: store.photo(for: saved).deletingLastPathComponent().appending(path: "scan.json"),
                                  encoding: .utf8)
        XCTAssertFalse(metadata.contains("LEMON"))

        let reopened = Session(history: store)
        reopened.restore(saved, photo: photo)
        XCTAssertNil(reopened.keyDraft)
        XCTAssertEqual(reopened.stage, .result)
        XCTAssertEqual(reopened.confirmedReading?.id, .vigenere)
        let revised = try Decoder.keyed(source, group: .beaufort, key: "LEMON")
        reopened.confirm(revised, using: KeyInputDraft(value: "LEMON", method: .beaufort, period: nil))
        XCTAssertEqual(reopened.savedID, id)
        XCTAssertEqual(store.scans.count, 1)
        XCTAssertEqual(store.scans.first?.confirmedMethod, .beaufort)
        XCTAssertEqual(store.scans.first?.plaintext, revised.text)
        XCTAssertEqual(try Data(contentsOf: store.photo(for: saved)), photo)
    }

    @MainActor func testTextOnlyConfirmationDoesNotCreatePhotoHistory() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let session = Session(history: ScanHistory(root: root))
        session.input = "LXFOPVEFRNHR"
        let reading = try Decoder.keyed(session.input, group: .vigenere, key: "LEMON")
        session.confirm(reading, using: KeyInputDraft(value: "LEMON", method: .vigenere, period: nil))
        XCTAssertEqual(session.confirmedReading, reading)
        XCTAssertTrue(session.history.scans.isEmpty)
        session.reset()
        XCTAssertNil(session.keyDraft)
    }
}
