import XCTest

/// The way through the app on iPhone.
final class FlowTests: AppTest {
    override func setUpWithError() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad)
    }

    func testSignInFindTakeAndCount() {
        signIn()
        see(app.staticTexts["Hobbyraum"])
        XCTAssertFalse(app.staticTexts["Box 1"].exists)
        unfold("Hobbyraum", "Box 1")
        sleep(1)
        shot("1 Orte")
        app.tabBars.buttons["Scannen"].tap()
        // The simulator has no camera, so the code is typed in.
        see(app.buttons["Kurzcode eingeben"].firstMatch).tap()
        type(ProcessInfo.processInfo.environment["BOX_CODE"] ?? "", into: app.textFields["Kurzcode"])
        app.alerts.buttons["Öffnen"].tap()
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

        // The tab bar is small after scrolling down.
        app.swipeDown()
        see(app.tabBars.buttons["Bestellen"]).tap()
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
        app.swipeUp()
        // An existing tag is offered while typing.
        type("bi", into: app.textFields["Schlagwörter, mit Komma getrennt"])
        see(app.buttons["Bike"]).tap()
        shot("C Vorschläge")
        XCTAssertEqual(app.textFields["Schlagwörter, mit Komma getrennt"].value as? String, "Bike, ")
        app.buttons["Speichern"].tap()
        see(app.buttons["3 Stück"])
        // Two tags at once for everything in the place.
        see(app.buttons["Aktionen"]).tap()
        see(app.buttons["Schlagwörter ändern"]).tap()
        see(app.staticTexts["1 von 1 Artikeln"])
        type("Metall, M4", into: app.textFields["Schlagwörter, mit Komma getrennt"])
        app.buttons["Bike"].firstMatch.tap()
        shot("D Schlagwörter")
        app.buttons["Speichern"].tap()
        XCTAssertTrue(app.navigationBars["Schlagwörter"].waitForNonExistence(timeout: 10))
        sleep(1)
        // Labels for the newest items.
        app.tabBars.buttons["Orte"].tap()
        if !app.buttons["Etiketten drucken"].waitForExistence(timeout: 2) { app.tabBars.buttons["Orte"].tap() }
        see(app.buttons["Etiketten drucken"]).tap()
        see(app.staticTexts["Schrauben"])
        see(app.buttons["Alle auswählen"]).tap()
        see(app.navigationBars["6 ausgewählt"])
        shot("E Etiketten wählen")
        app.buttons["Weiter"].tap()
        see(app.staticTexts["6 Etiketten"])
        see(app.buttons["Drucken"])
        sleep(2)
        shot("F Etiketten")
        app.buttons["Fertig"].tap()
        see(app.navigationBars["Orte"])
        sleep(1)
        // Last, because the search field takes the place of the other tabs.
        app.tabBars.buttons["Suchen"].tap()
        see(app.staticTexts["Bremsbeläge"])
        see(app.staticTexts["Mini-Drohne"])
        // The tags stand below the name.
        see(app.staticTexts["Schlagwörter: Bike"])
        see(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'M4'")).firstMatch)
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
