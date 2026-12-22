import XCTest

/// Runs against a real server; the CI workflow starts one and fills it with a few things.
final class FlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @discardableResult
    private func see(_ element: XCUIElement, _ line: UInt = #line) -> XCUIElement {
        let there = element.waitForExistence(timeout: 20)
        if !there { shot("Fehler") }
        XCTAssertTrue(there, "\(element) fehlt in\n\(app.debugDescription)", line: line)
        return element
    }

    private func type(_ text: String, into element: XCUIElement) {
        see(element).tap()
        element.typeText(text)
    }

    func testSignInFindTakeAndCount() {
        type("http://localhost:8080", into: app.textFields["Adresse, z. B. lager.example.de"])
        type("test", into: app.textFields["Name"])
        type("ein gutes Passwort", into: app.secureTextFields["Passwort"])
        app.buttons["Anmelden"].tap()
        // iOS offers to save the password; the language of the sheet is that of the simulator.
        let notNow = app.buttons.matching(NSPredicate(format: "label IN {'Not Now', 'Jetzt nicht'}")).firstMatch
        if notNow.waitForExistence(timeout: 10) {
            notNow.tap()
            // Taps are lost while the sheet slides away.
            XCTAssertTrue(notNow.waitForNonExistence(timeout: 10))
            sleep(1)
        }

        see(app.staticTexts["Bremsbeläge"])
        shot("1 Suchen")

        app.tabBars.buttons["Scannen"].tap()
        // The simulator has no camera, so the code is typed in.
        type(ProcessInfo.processInfo.environment["BOX_CODE"] ?? "", into: app.textFields["Kurzcode"])
        app.buttons["Öffnen"].tap()
        see(app.navigationBars["Box 1"])
        see(app.buttons["Bremsbeläge: eins entnehmen"]).tap()
        see(app.buttons["1 Paar"])
        see(app.staticTexts["nachbestellen"])
        shot("2 Box")

        app.staticTexts["Inventar"].tap()
        see(app.navigationBars["Inventar: Box 1"])
        let count = see(app.textFields["Menge von Bremsbeläge"])
        // Puts the cursor behind the number.
        count.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        count.typeText(XCUIKeyboardKey.delete.rawValue + XCUIKeyboardKey.delete.rawValue + "6")
        if !app.staticTexts["Abweichungen"].waitForExistence(timeout: 2) { app.swipeUp() }
        see(app.staticTexts["Abweichungen"])
        shot("3 Inventar")
        app.buttons["Speichern"].tap()
        see(app.buttons["Trotzdem speichern"]).tap()
        see(app.buttons["6 Paar"])

        app.staticTexts["Bremsbeläge"].firstMatch.tap()
        see(app.navigationBars["Bremsbeläge"])
        see(app.staticTexts["Hier liegt es"])
        shot("4 Artikel")
        while !app.staticTexts["Etikett drucken"].isHittable { app.swipeUp() }
        app.staticTexts["Etikett drucken"].tap()
        see(app.buttons["Drucken"])
        sleep(3)
        shot("5 Etikett")

        app.tabBars.buttons["Orte"].tap()
        see(app.buttons["Ort anlegen"]).tap()
        type("Keller", into: app.textFields["Name, z. B. Box 1"])
        app.buttons["Speichern und Etikett drucken"].tap()
        see(app.buttons["Drucken"])
        shot("6 Etikett nach dem Anlegen")
        app.buttons["Fertig"].tap()
        see(app.staticTexts["Keller"])
        shot("7 Orte")

        // The session survives a restart.
        app.terminate()
        app.launch()
        see(app.staticTexts["Bremsbeläge"])
    }
}
