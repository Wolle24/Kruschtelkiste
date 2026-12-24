import XCTest

/// Turning the device with a form and the camera open. Large iPhones are as wide as an iPad then.
final class TurnTests: AppTest {
    override func setUpWithError() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad)
    }

    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    func testTurnWithCameraOpen() {
        app.terminate()
        app.launchArguments.append("-ohne-kamera")
        app.launch()
        if app.textFields["Adresse, z. B. lager.example.de"].waitForExistence(timeout: 5) { signIn() }
        // From the page of a place: such pages are what a change between one and two columns builds anew.
        see(app.staticTexts["Hobbyraum"].firstMatch).tap()
        see(app.navigationBars["Hobbyraum"])
        see(app.buttons["Hinzufügen"]).tap()
        see(app.buttons["Etwas hineinlegen"]).tap()
        let name = app.textFields["Name, z. B. Bremsbeläge"]
        type("Drehteil\n", into: name)
        see(app.buttons["Foto aufnehmen"]).tap()
        let close = app.buttons["Kamera schließen"]
        see(close)
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons
            .matching(NSPredicate(format: "label IN {'Allow', 'Erlauben', 'OK'}")).firstMatch
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        for side in [UIDeviceOrientation.landscapeLeft, .portrait, .landscapeRight] {
            XCUIDevice.shared.orientation = side
            sleep(3)
            shot("Kamera \(side.rawValue)")
            XCTAssertTrue(close.exists, "Die Kamera hat sich beim Drehen geschlossen")
        }
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 10))
        XCTAssertEqual(see(name).value as? String, "Drehteil")
        shot("Formular quer")
    }
}
