import XCTest

final class FlowTests: XCTestCase {
    private let app = XCUIApplication()
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        if name.contains("LargeType") {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
            ]
        }
        app.launch()
    }

    private func snapshot(_ name: String) {
        let file = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        file.name = name
        file.lifetime = .keepAlways
        add(file)
    }

    func testPhotoToAnswerAndCorrection() {
        let shutter = app.buttons["shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Cipher"].exists)
        snapshot("Aufnahme")
        shutter.tap()
        let result = app.staticTexts["answer"]
        XCTAssertTrue(result.waitForExistence(timeout: 60))
        XCTAssertEqual(result.label, "DAS VERSTECK\nIST AM BRUNNEN")
        XCTAssertTrue(app.staticTexts["Chiffre  /  Cäsar −3"].exists)
        snapshot("Ergebnis")
        app.buttons["original"].tap()
        XCTAssertTrue(app.staticTexts["Originalfoto"].waitForExistence(timeout: 15))
        app.buttons["done"].tap()
        app.buttons["edit"].tap()
        let field = app.textViews["draft"]
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        XCTAssertEqual(field.value as? String, "GDV YHUVWHFN\nLVW DP EUXQQHQ")
        snapshot("Korrektur")
        field.tap()
        field.typeText("!")
        app.buttons["submit"].tap()
        XCTAssertTrue(app.staticTexts["Unveränderte OCR-Auslese"].waitForExistence(timeout: 6))
        XCTAssertTrue(result.label.contains("!"))
        app.buttons["again"].tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 15))
    }

    func testTextAndNoResult() {
        app.buttons["input"].tap()
        let field = app.textViews["draft"]
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        field.typeText("XQFJBZPQA")
        app.buttons["submit"].tap()
        XCTAssertTrue(app.staticTexts["Kein plausibler Treffer"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["answer"].exists)
        snapshot("KeinTreffer")
        app.buttons["rotations"].tap()
        XCTAssertTrue(app.staticTexts["Cäsar manuell prüfen"].waitForExistence(timeout: 6))
        app.buttons["done"].tap()
        app.buttons["again"].tap()
        app.buttons["input"].tap()
        field.tap()
        field.typeText("SVOOL DLIOW")
        app.buttons["submit"].tap()
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["answer"].label, "HELLO WORLD")
    }

    func testLargeType() {
        let button = app.buttons["shutter"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        XCTAssertTrue(button.isHittable)
        snapshot("Gross")
        button.tap()
        let answer = app.staticTexts["answer"]
        XCTAssertTrue(answer.waitForExistence(timeout: 60))
        XCTAssertEqual(answer.label, "DAS VERSTECK\nIST AM BRUNNEN")
        XCTAssertTrue(app.buttons["again"].isHittable)
        snapshot("GrossErgebnis")
    }
}
