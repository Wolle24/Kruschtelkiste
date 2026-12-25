import XCTest

/// The two columns on iPad.
final class PadTests: AppTest {
    override func setUpWithError() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    func testColumns() {
        signIn()
        see(app.staticTexts["Wähle links einen Ort"])
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("0 Start quer")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        see(app.buttons["Orte in Hobbyraum"]).tap()
        see(app.staticTexts["Box 1"]).tap()
        see(app.steppers["Menge von Bremsbeläge"])
        XCTAssertTrue(app.staticTexts["Hobbyraum"].firstMatch.isHittable)
        shot("1 Box hoch")

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("2 Box quer")
        // The item opens on the right, the places stay on the left.
        app.staticTexts["Bremsbeläge"].firstMatch.tap()
        see(app.staticTexts["Hier liegt es"])
        XCTAssertTrue(app.buttons["Orte in Hobbyraum"].isHittable)
        shot("3 Artikel quer")
        // Another place on the left replaces everything on the right.
        // Its name is on the page of the item too, so this taps next to the arrow.
        app.buttons["Orte in Hobbyraum"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: 110, dy: 0)).tap()
        see(app.staticTexts["Orte darin"])
        shot("3b Ort ohne Foto quer")
        XCTAssertFalse(app.staticTexts["Hier liegt es"].exists)

        app.buttons["Ort anlegen"].tap()
        type("Keller", into: app.textFields["Name, z. B. Box 1"])
        app.buttons["Speichern"].tap()
        see(app.staticTexts["Keller"]).tap()
        see(app.buttons["Etwas hineinlegen"])
        app.buttons["Aktionen"].tap()
        see(app.buttons["Löschen"]).tap()
        sleep(1)
        shot("4 Löschen")
        app.buttons.matching(identifier: "Löschen").allElementsBoundByIndex.last?.tap()
        // The page of the deleted place closes.
        see(app.staticTexts["Wähle links einen Ort"])
        XCTAssertTrue(app.staticTexts["Keller"].waitForNonExistence(timeout: 10))

        app.buttons["Suchen"].firstMatch.tap()
        see(app.staticTexts["Mini-Drohne"]).tap()
        see(app.staticTexts["Hier liegt es"])
        shot("5 Suche quer")
        app.buttons["Bestellen"].firstMatch.tap()
        see(app.staticTexts["Alles da"])
        // Below its symbol in the middle, not pushed up by a keyboard that is long gone.
        XCTAssertGreaterThan(app.staticTexts["Wähle links einen Artikel"].frame.midY, app.frame.midY)
        shot("6 Bestellen quer")

        app.buttons["Scannen"].firstMatch.tap()
        see(app.buttons["Kurzcode eingeben"].firstMatch)
        shot("7 Scannen quer")
        app.buttons["Kurzcode eingeben"].firstMatch.tap()
        type(ProcessInfo.processInfo.environment["BOX_CODE"] ?? "", into: app.textFields["Kurzcode"])
        app.alerts.buttons["Öffnen"].tap()
        see(app.steppers["Menge von Bremsbeläge"])
        sleep(1)
        shot("8 Gescannt quer")
    }
}
