import XCTest

final class FlowTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app.launch()
    }

    private func scanText(_ text: String) {
        app.buttons["input"].tap()
        let field = app.textViews["draft"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(text)
        app.buttons["submit"].tap()
    }

    func testCaesarRegressionAndManualVariants() {
        scanText("DPY AYLMMLU BUZ HT WHYR")
        let answer = app.staticTexts["answer"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        XCTAssertEqual(answer.label, "WIR TREFFEN UNS AM PARK")
        app.swipeUp()
        app.buttons["manual-check"].tap()
        XCTAssertTrue(app.staticTexts["Cäsar manuell prüfen"].waitForExistence(timeout: 10))
        app.buttons["done"].tap()
        app.buttons["again"].tap()
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 10))
    }

    func testUnknownUsesNeutralPickerThenAtbashHidesVariations() {
        scanText("XQFJBZPQA")
        XCTAssertTrue(app.staticTexts["Kein plausibler Treffer"].waitForExistence(timeout: 10))
        app.buttons["manual-check"].tap()
        XCTAssertTrue(app.staticTexts["Verfahren manuell prüfen"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["manual-method"].firstMatch.exists)
        app.buttons["done"].tap()
        app.buttons["again"].tap()
        scanText("SVOOL DLIOW")
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["answer"].label, "HELLO WORLD")
        XCTAssertFalse(app.buttons["manual-check"].exists)
        XCTAssertFalse(app.buttons["save-scan"].exists)
    }

    func testHistoryAndNoDemoOnSimulator() {
        XCTAssertTrue(app.buttons["history"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Beispielfoto testen"].exists)
        app.buttons["history"].tap()
        XCTAssertTrue(app.staticTexts["Noch keine Scans"].waitForExistence(timeout: 10))
        app.buttons["done"].tap()
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 10))
        #if targetEnvironment(simulator)
        XCTAssertFalse(app.buttons["shutter"].isEnabled)
        #endif
    }
}
