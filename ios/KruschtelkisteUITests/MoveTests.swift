import XCTest

/// Moves several things at once, with a typed code because the simulator has no camera.
final class MoveTests: AppTest {
    override func setUpWithError() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad)
    }

    func testMoveToScannedPlace() {
        if app.textFields["Adresse, z. B. lager.example.de"].waitForExistence(timeout: 5) { signIn() }
        see(app.staticTexts["Hobbyraum"].firstMatch).tap()
        see(app.navigationBars["Hobbyraum"])
        for name in ["Umzug A", "Umzug B"] {
            see(app.buttons["Hinzufügen"]).tap()
            see(app.buttons["Etwas hineinlegen"].firstMatch).tap()
            // Return closes the keyboard.
            type(name + "\n", into: app.textFields["Name, z. B. Bremsbeläge"])
            app.buttons["Speichern"].tap()
            XCTAssertTrue(app.navigationBars["Artikel anlegen"].waitForNonExistence(timeout: 10))
            see(app.staticTexts[name])
            sleep(1)
        }

        see(app.buttons["Aktionen"]).tap()
        see(app.buttons["Umlagern"]).tap()
        see(app.navigationBars["Umlagern"])
        see(app.buttons["Keinen auswählen"]).tap()
        XCTAssertFalse(app.buttons["Speichern"].isEnabled)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Umzug A, '")).firstMatch.tap()
        see(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '1 von '")).firstMatch)
        see(app.buttons["Etikett des Ortes scannen"]).tap()
        see(app.navigationBars["Ort scannen"])
        type(ProcessInfo.processInfo.environment["BOX_CODE"] ?? "", into: app.textFields["Kurzcode"])
        shot("K Ort scannen")
        XCTAssertTrue(app.buttons["Übernehmen"].isHittable, "Die Tastatur verdeckt das Feld")
        app.buttons["Übernehmen"].tap()
        XCTAssertTrue(app.navigationBars["Ort scannen"].waitForNonExistence(timeout: 10))
        sleep(1)
        shot("L Umlagern")
        see(app.buttons["Speichern"]).tap()
        XCTAssertTrue(app.navigationBars["Umlagern"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Umzug A"].waitForNonExistence(timeout: 10))
        see(app.staticTexts["Umzug B"])
        shot("M Umgelagert")
    }
}
