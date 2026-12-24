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
            // Taps are lost while the sheet slides in or away.
            for _ in 1...4 where notNow.exists {
                sleep(1)
                if notNow.isHittable { notNow.tap() }
                _ = notNow.waitForNonExistence(timeout: 3)
            }
            XCTAssertFalse(notNow.exists)
            sleep(1)
        }

        see(app.staticTexts["Hobbyraum"])
        XCTAssertFalse(app.staticTexts["Box 1"].exists)
        see(app.buttons["Orte in Hobbyraum"]).tap()
        see(app.staticTexts["Box 1"])
        sleep(1)
        shot("1 Orte")
        app.tabBars.buttons["Scannen"].tap()
        // The simulator has no camera, so the code is typed in.
        see(app.buttons["Kurzcode eingeben"].firstMatch).tap()
        type(ProcessInfo.processInfo.environment["BOX_CODE"] ?? "", into: app.textFields["Kurzcode"])
        app.buttons["Öffnen"].tap()
        see(app.navigationBars["Box 1"])
        shot("3 Box mit Foto")
        let stepper = see(app.steppers["Menge von Bremsbeläge"])
        if !stepper.isHittable { app.swipeUp() }
        shot("4 Box")
        // Two quick taps on plus and three on minus are one booking: 2 + 2 - 3 = 1.
        for button in [1, 1, 0, 0, 0] { stepper.buttons.element(boundBy: button).tap() }
        see(app.buttons["1 Paar"])
        see(app.staticTexts["nachbestellen"])

        see(app.buttons["Aktionen"]).tap()
        see(app.buttons["Inventar"])
        shot("5 Aktionen")
        app.buttons["Inventar"].tap()
        see(app.navigationBars["Inventar"])
        let count = see(app.textFields["Menge von Bremsbeläge"])
        // Puts the cursor behind the number.
        count.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        count.typeText(XCUIKeyboardKey.delete.rawValue + XCUIKeyboardKey.delete.rawValue + "6")
        if !app.staticTexts["Abweichungen"].waitForExistence(timeout: 2) { app.swipeUp() }
        see(app.staticTexts["Abweichungen"])
        shot("6 Inventar")
        app.buttons["Speichern"].tap()
        see(app.buttons["Trotzdem speichern"]).tap()
        see(app.buttons["6 Paar"])
        // The page behind is visible before the sheet is gone.
        XCTAssertTrue(app.navigationBars["Inventar"].waitForNonExistence(timeout: 10))
        sleep(1)

        app.staticTexts["Bremsbeläge"].firstMatch.tap()
        see(app.navigationBars["Bremsbeläge"])
        see(app.staticTexts["Hier liegt es"])
        sleep(1)
        shot("7 Artikel")
        app.swipeUp()
        see(app.staticTexts["Verlauf"])
        shot("8 Artikel unten")
        see(app.buttons["Aktionen"]).tap()
        see(app.buttons["Etikett drucken"]).tap()
        see(app.buttons["Drucken"])
        sleep(2)
        shot("9 Etikett")
        app.buttons["Fertig"].tap()

        app.tabBars.buttons["Bestellen"].tap()
        see(app.staticTexts["Alles da"])
        app.tabBars.buttons["Orte"].tap()
        see(app.buttons["Ort anlegen"]).tap()
        type("Keller", into: app.textFields["Name, z. B. Box 1"])
        app.buttons["Speichern und Etikett drucken"].tap()
        see(app.buttons["Drucken"])
        app.buttons["Fertig"].tap()
        see(app.staticTexts["Keller"])
        app.staticTexts["Keller"].firstMatch.tap()
        see(app.navigationBars["Keller"])
        // An empty place offers this in the middle of the page.
        see(app.buttons["Etwas hineinlegen"]).tap()
        // Return closes the keyboard, which would cover the lower half.
        type("Schrauben\n", into: app.textFields["Name, z. B. Bremsbeläge"])
        for _ in 1...2 { see(app.steppers["Menge"]).buttons.element(boundBy: 1).tap() }
        XCTAssertEqual(app.textFields["Menge"].value as? String, "3")
        see(app.switches["Erinnern, wenn es knapp wird"]).switches.firstMatch.tap()
        see(app.steppers["Nachbestellen ab"]).buttons.element(boundBy: 1).tap()
        XCTAssertEqual(app.textFields["Nachbestellen ab"].value as? String, "2")
        shot("B Anlegen")
        app.buttons["Speichern"].tap()
        see(app.buttons["3 Stück"])
        // Last, because the search field takes the place of the other tabs.
        app.tabBars.buttons["Suchen"].tap()
        see(app.staticTexts["Bremsbeläge"])
        see(app.staticTexts["Mini-Drohne"])
        shot("2 Suche")
        let bike = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Bike'")).firstMatch
        see(bike).tap()
        XCTAssertTrue(app.staticTexts["Mini-Drohne"].waitForNonExistence(timeout: 10))
        see(app.staticTexts["Bremsbeläge"])
        shot("A Schlagwort")
        bike.tap()
        see(app.staticTexts["Mini-Drohne"])

        // The session survives a restart.
        app.terminate()
        app.launch()
        see(app.staticTexts["Keller"])
        // So does what was folded open.
        see(app.staticTexts["Box 1"])
    }
}
