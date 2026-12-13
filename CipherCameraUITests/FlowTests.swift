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

    func testDecimalASCIIIsAutomaticAndCollidingCodesHaveNoWinner() {
        scanText("72 69 76 76 79")
        let answer = app.staticTexts["answer"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        XCTAssertEqual(answer.label, "HELLO")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Dezimal-ASCII")).firstMatch.exists)
        XCTAssertFalse(app.buttons["manual-check"].exists)
        app.buttons["again"].tap()
        scanText("65 66 67")
        XCTAssertTrue(app.staticTexts["Mehrdeutiger Code"].waitForExistence(timeout: 10))
        XCTAssertFalse(answer.exists)
        XCTAssertFalse(app.buttons["save-scan"].exists)
        XCTAssertTrue(app.staticTexts["ABC"].exists)
        XCTAssertTrue(app.staticTexts["efg"].exists)
    }

    func testVigenereRequiresAPuzzleKeyAndDoesNotSaveIt() {
        scanText("LXFOPVEFRNHR")
        let enter = app.buttons["key-check"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["answer"].exists)
        enter.tap()
        let field = app.secureTextFields["key-input"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Mit Schlüssel entschlüsseln"].exists)
        XCTAssertEqual(app.buttons["apply-key"].label, "Entschlüsseln")
        XCTAssertFalse(app.buttons["apply-key"].isEnabled)
        field.tap()
        field.typeText("LEMON")
        app.buttons["apply-key"].tap()
        let decoded = app.staticTexts["key-output"]
        XCTAssertTrue(decoded.waitForExistence(timeout: 10))
        XCTAssertEqual(decoded.label, "ATTACKATDAWN")
        XCTAssertTrue(app.staticTexts["Lesart mit eingegebenem Schlüssel"].exists)
        XCTAssertFalse(app.buttons["save-scan"].exists)
        XCTAssertFalse(app.staticTexts["Plausible Lesart"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Vigenère mit eingegebenem Schlüssel"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["done"].tap()
        enter.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["apply-key"].isEnabled)
        XCTAssertFalse(decoded.exists)
    }

    func testConfirmedKeyedReadingReplacesUnknownResultAndKeepsSourceCollapsed() {
        let source = "LXFOPVEFRNHR"
        scanText(source)
        let enter = app.buttons["key-check"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        enter.tap()
        let field = app.secureTextFields["key-input"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("LEMON")
        app.buttons["apply-key"].tap()
        let confirm = app.buttons["confirm-key-reading"]
        if !confirm.isHittable { app.swipeUp() }
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        confirm.tap()
        let answer = app.staticTexts["answer"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        XCTAssertEqual(answer.label, "ATTACKATDAWN")
        XCTAssertTrue(app.staticTexts["Bestätigte Lesart"].exists)
        XCTAssertFalse(app.staticTexts["Kein plausibler Treffer"].exists)
        XCTAssertFalse(app.staticTexts[source].exists)
        let disclosure = app.descendants(matching: .any)["source-disclosure"].firstMatch
        if !disclosure.isHittable { app.swipeUp() }
        XCTAssertTrue(disclosure.waitForExistence(timeout: 5))
        disclosure.tap()
        XCTAssertTrue(app.staticTexts[source].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["key-check"].label, "Schlüssel oder Verfahren ändern")
    }

    func testBeaufortPickerRejectsInvalidKeyAndAllowsChangingIt() {
        scanText("LLTOLBETLNPR")
        let enter = app.buttons["key-check"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["answer"].exists)
        enter.tap()
        let methods = app.descendants(matching: .any)["key-method"].firstMatch
        XCTAssertTrue(methods.waitForExistence(timeout: 10))
        methods.tap()
        app.buttons["Beaufort"].tap()
        let field = app.secureTextFields["key-input"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("123")
        app.buttons["apply-key"].tap()
        XCTAssertTrue(app.staticTexts["key-error"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["key-error"].label.contains("A bis Z"))
        let decoded = app.staticTexts["key-output"]
        XCTAssertFalse(decoded.exists)
        app.buttons["clear-key"].tap()
        field.tap()
        field.typeText("LEMON")
        app.buttons["apply-key"].tap()
        XCTAssertTrue(decoded.waitForExistence(timeout: 5))
        XCTAssertEqual(decoded.label, "ATTACKATDAWN")
        app.buttons["clear-key"].tap()
        XCTAssertFalse(decoded.exists)
        field.tap()
        field.typeText("BLUME")
        app.buttons["apply-key"].tap()
        XCTAssertTrue(decoded.waitForExistence(timeout: 5))
        XCTAssertNotEqual(decoded.label, "ATTACKATDAWN")
        XCTAssertFalse(app.staticTexts["Plausible Lesart"].exists)
    }

    func testColumnarAcceptsExplicitOrderAndKeepsSourceSeparate() {
        scanText("EVLNACDTESEAROFODEECWIREE")
        let enter = app.buttons["key-check"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        enter.tap()
        let methods = app.descendants(matching: .any)["key-method"].firstMatch
        XCTAssertTrue(methods.waitForExistence(timeout: 10))
        methods.tap()
        app.buttons["Spaltentransposition"].tap()
        let field = app.secureTextFields["key-input"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Spaltenfolge")).firstMatch.exists)
        field.tap()
        field.typeText("532461")
        app.buttons["apply-key"].tap()
        let output = app.staticTexts["key-output"]
        XCTAssertTrue(output.waitForExistence(timeout: 5))
        XCTAssertEqual(output.label, "WEAREDISCOVEREDFLEEATONCE")
        XCTAssertFalse(app.staticTexts["EVLNACDTESEAROFODEECWIREE"].exists)
        XCTAssertFalse(app.buttons["save-scan"].exists)
    }

    func testPlayfairHintSelectsTheRightMethodButMakesNoAutomaticClaim() {
        scanText("BM OD ZB XD NA BE KU DM UI XM MO UV IF")
        let enter = app.buttons["key-check"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        XCTAssertEqual(enter.label, "Schlüssel eingeben")
        XCTAssertTrue(app.staticTexts["key-hint"].label.contains("Playfair"))
        XCTAssertFalse(app.staticTexts["answer"].exists)
        enter.tap()
        let field = app.secureTextFields["key-input"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("PLAYFAIR EXAMPLE")
        app.buttons["apply-key"].tap()
        let output = app.staticTexts["key-output"]
        XCTAssertTrue(output.waitForExistence(timeout: 5))
        XCTAssertEqual(output.label, "HIDETHEGOLDINTHETREXESTUMP")
        XCTAssertTrue(app.staticTexts["Lesart mit eingegebenem Schlüssel"].exists)
        XCTAssertFalse(app.buttons["save-scan"].exists)
        app.buttons["done"].tap()
        XCTAssertTrue(enter.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["answer"].exists)
    }

    func testBifidRequiresValidPeriodAndUsesSameOriginalWhenPeriodChanges() {
        scanText("CSKMOPRTZX")
        let enter = app.buttons["key-check"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        enter.tap()
        let methods = app.descendants(matching: .any)["key-method"].firstMatch
        XCTAssertTrue(methods.waitForExistence(timeout: 10))
        methods.tap()
        let bifid = app.buttons["Bifid"]
        XCTAssertTrue(bifid.waitForExistence(timeout: 5))
        bifid.tap()
        let key = app.secureTextFields["key-input"]
        XCTAssertTrue(key.waitForExistence(timeout: 5))
        key.tap()
        key.typeText("BLUME")
        let period = app.textFields["key-period"]
        XCTAssertTrue(period.waitForExistence(timeout: 5))
        period.tap()
        period.typeText("1")
        app.buttons["apply-key"].tap()
        XCTAssertTrue(app.staticTexts["key-error"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["key-error"].label.contains("Periode"))
        let output = app.staticTexts["key-output"]
        XCTAssertFalse(output.exists)
        period.tap()
        period.typeText(XCUIKeyboardKey.delete.rawValue + "5")
        app.buttons["apply-key"].tap()
        XCTAssertTrue(output.waitForExistence(timeout: 5))
        XCTAssertEqual(output.label, "DASROTETOR")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Bifid mit Blocklänge"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["whole-text"].tap()
        XCTAssertFalse(output.exists)
        app.buttons["apply-key"].tap()
        XCTAssertTrue(output.waitForExistence(timeout: 5))
        XCTAssertNotEqual(output.label, "DASROTETOR")
        XCTAssertFalse(app.staticTexts["CSKMOPRTZX"].exists)
    }

    func testAutokeyUsesItsOwnMethodAndClearsKeyOnSwitch() {
        scanText("QNXEPVYTWTWP")
        let enter = app.buttons["key-check"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        enter.tap()
        let methods = app.descendants(matching: .any)["key-method"].firstMatch
        XCTAssertTrue(methods.waitForExistence(timeout: 10))
        methods.tap()
        XCTAssertTrue(app.buttons["Autokey"].waitForExistence(timeout: 5))
        app.buttons["Autokey"].tap()
        let field = app.secureTextFields["key-input"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["key-period"].exists)
        field.tap()
        field.typeText("QUEENLY")
        app.buttons["apply-key"].tap()
        let output = app.staticTexts["key-output"]
        XCTAssertTrue(output.waitForExistence(timeout: 5))
        XCTAssertEqual(output.label, "ATTACKATDAWN")
        methods.tap()
        app.buttons["Bifid"].tap()
        XCTAssertTrue(app.textFields["key-period"].waitForExistence(timeout: 5))
        XCTAssertFalse(output.exists)
        XCTAssertFalse(app.buttons["apply-key"].isEnabled)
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
        let picker = app.descendants(matching: .any)["manual-method"].firstMatch
        XCTAssertTrue(picker.exists)
        picker.tap()
        XCTAssertTrue(app.buttons["Atbash"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Cäsar"].exists)
        app.buttons["Atbash"].tap()
        app.buttons["done"].tap()
        app.buttons["again"].tap()
        scanText("SVOOL DLIOW")
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["answer"].label, "HELLO WORLD")
        XCTAssertFalse(app.buttons["manual-check"].exists)
        XCTAssertFalse(app.buttons["save-scan"].exists)
    }

    func testCameraCanvasDoesNotShiftOnDeviceRotation() {
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        let shutter = app.buttons["shutter"]
        let mark = app.staticTexts["Cipher"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
        let shutterCenter = shutter.frame.midX
        let markFrame = mark.frame
        for orientation: UIDeviceOrientation in [.landscapeLeft, .landscapeRight] {
            XCUIDevice.shared.orientation = orientation
            let window = app.windows.firstMatch
            XCTAssertGreaterThan(window.frame.height, window.frame.width)
            XCTAssertTrue(window.frame.contains(shutter.frame))
            XCTAssertEqual(shutter.frame.midX, shutterCenter, accuracy: 3)
            XCTAssertEqual(mark.frame.midX, markFrame.midX, accuracy: 3)
            XCTAssertEqual(mark.frame.midY, markFrame.midY, accuracy: 3)
            XCTAssertTrue(app.buttons["input"].isHittable)
        }
    }

    func testNumericKeyAutomaticallyRecommendsColumnarAndDecodes() {
        scanText("EVLNACDTESEAROFODEECWIREE")
        let enter = app.buttons["key-check"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        enter.tap()
        let field = app.secureTextFields["key-input"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("532461")
        XCTAssertTrue(app.staticTexts["key-method-hint"].waitForExistence(timeout: 7))
        let picker = app.descendants(matching: .any)["key-method"].firstMatch
        XCTAssertTrue(picker.label.contains("Spaltentransposition") || (picker.value as? String ?? "").contains("Spaltentransposition"))
        app.buttons["apply-key"].tap()
        let result = app.staticTexts["key-output"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        XCTAssertEqual(result.label, "WEAREDISCOVEREDFLEEATONCE")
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
