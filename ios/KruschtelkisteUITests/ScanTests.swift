import XCTest

/// Shopping and taking things out, with typed numbers because the simulator has no camera.
final class ScanTests: AppTest {
    override func setUpWithError() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad)
    }

    private func enter(_ code: String) {
        see(app.buttons["Barcode eingeben"]).tap()
        type(code, into: app.textFields["Barcode"])
        app.alerts.buttons["Buchen"].tap()
    }

    private func choose(_ title: String, _ place: String) {
        see(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch).tap()
        see(app.buttons[place]).tap()
    }

    func testShopNameAndTake() {
        if app.textFields["Adresse, z. B. lager.example.de"].waitForExistence(timeout: 5) { signIn() }
        see(app.tabBars.buttons["Scannen"]).tap()
        see(app.buttons["Einkauf"]).tap()
        choose("Neues kommt nach", "Hobbyraum")
        // The box of the test server holds this one already, so it goes there and not into the room.
        enter("4001724819004")
        see(app.buttons["4 Stück"])
        enter("4001724819004")
        see(app.buttons["5 Stück"])
        see(app.staticTexts["Hobbyraum → Box 1"])
        // A number for tests that no product has.
        enter("2000000000008")
        see(app.staticTexts["Noch ohne Namen"])
        shot("G Einkauf")

        see(app.buttons["1 noch zu benennen"]).tap()
        see(app.staticTexts["Barcode 2000000000008"]).tap()
        see(app.navigationBars["Benennen"])
        shot("H Benennen")
        type("Quittengelee", into: app.textFields["Name, z. B. Bremsbeläge"])
        app.buttons["Speichern"].tap()
        see(app.staticTexts["Alles hat einen Namen"])
        app.buttons["Fertig"].tap()

        see(app.buttons["Entnahme"]).tap()
        enter("2000000000008")
        see(app.staticTexts["Quittengelee"])
        see(app.buttons["0 Stück"])
        shot("I Entnahme")
        see(app.buttons["Rückgängig"].firstMatch).tap()
        XCTAssertTrue(app.staticTexts["Quittengelee"].waitForNonExistence(timeout: 10))

        // It lies in the room, so it is found there although the box is chosen.
        choose("Zuerst aus", "Hobbyraum → Box 1")
        enter("2000000000008")
        see(app.buttons["0 Stück"])
        see(app.buttons["Rückgängig"].firstMatch).tap()
        XCTAssertTrue(app.staticTexts["Quittengelee"].waitForNonExistence(timeout: 10))
        // With one more in the box, the scan takes that one, and the other place can be chosen afterwards.
        see(app.buttons["Einkauf"]).tap()
        enter("2000000000008")
        see(app.staticTexts["Quittengelee"])
        see(app.buttons["Entnahme"]).tap()
        enter("2000000000008")
        see(app.buttons["Woanders entnommen?"])
        shot("J Woanders")
        app.buttons["Woanders entnommen?"].tap()
        see(app.buttons["Hobbyraum"]).tap()
        see(app.buttons["Woanders entnommen?"])
        see(app.buttons["0 Stück"])
        shot("K Anderer Ort")
        // Later tests start from the first page.
        see(app.buttons["Öffnen"]).tap()
    }
}
