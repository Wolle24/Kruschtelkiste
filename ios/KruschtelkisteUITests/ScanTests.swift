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

    func testShopNameAndTake() {
        if app.textFields["Adresse, z. B. lager.example.de"].waitForExistence(timeout: 5) { signIn() }
        see(app.tabBars.buttons["Scannen"]).tap()
        see(app.buttons["Einkauf"]).tap()
        see(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Neues kommt nach'")).firstMatch).tap()
        see(app.buttons["Hobbyraum"]).tap()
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
        see(app.navigationBars["Artikel benennen"])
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
        // Later tests start from the first page.
        see(app.buttons["Öffnen"]).tap()
    }
}
