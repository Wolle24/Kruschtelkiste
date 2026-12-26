import XCTest

/// A new place gets its photo in the same form, here from the sample pictures of the simulator.
final class PhotoTests: AppTest {
    override func setUpWithError() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad)
    }

    func testNewPlaceWithPhoto() {
        if app.textFields["Adresse, z. B. lager.example.de"].waitForExistence(timeout: 5) { signIn() }
        let name = app.textFields["Name, z. B. Box 1"]
        tap(app.buttons["Ort anlegen"], toOpen: name)
        // Return closes the keyboard.
        type("Fotokiste\n", into: name)
        let picture = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).firstMatch
        tap(app.buttons["Bild aus der Mediathek"], toOpen: picture)
        // The pictures cannot be tapped while the sheet slides in.
        sleep(2)
        // A slow simulator can lose a tap. Only tap again while the pictures are still there.
        for _ in 1...3 where picture.exists {
            picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            if app.images["Gewähltes Foto"].waitForExistence(timeout: 20) { break }
        }
        see(app.images["Gewähltes Foto"])
        XCTAssertEqual(app.textFields["Name, z. B. Box 1"].value as? String, "Fotokiste")
        sleep(1)
        shot("I Ort mit Foto anlegen")
        app.buttons["Speichern"].tap()
        XCTAssertTrue(app.navigationBars["Ort anlegen"].waitForNonExistence(timeout: 10))
        see(app.staticTexts["Fotokiste"].firstMatch).tap()
        see(app.navigationBars["Fotokiste"])
        see(app.buttons["Foto vergrößern"])
        sleep(2)
        shot("J Neuer Ort")
    }
}
