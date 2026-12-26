import XCTest

/// Runs against a real server; the CI workflow starts one and fills it with a few things.
class AppTest: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @discardableResult
    func see(_ element: XCUIElement, _ line: UInt = #line) -> XCUIElement {
        let there = element.waitForExistence(timeout: 20)
        if !there { shot("Fehler") }
        XCTAssertTrue(there, "\(element) fehlt in\n\(app.debugDescription)", line: line)
        return element
    }

    func type(_ text: String, into element: XCUIElement) {
        see(element)
        // Right after its first start a slow simulator can lose a tap.
        for _ in 1...3 {
            element.tap()
            let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: element)
            if XCTWaiter.wait(for: [focused], timeout: 5) == .completed { break }
        }
        element.typeText(text)
    }

    /// Taps something and waits for what it opens.
    func tap(_ element: XCUIElement, toOpen target: XCUIElement, _ line: UInt = #line) {
        see(element, line)
        // A slow simulator can lose a tap. Only tap again while nothing covers the element.
        for _ in 1...3 where element.exists && element.isHittable {
            element.tap()
            if target.waitForExistence(timeout: 15) { return }
        }
        see(target, line)
    }

    /// Folds a place open and waits for a place in it.
    func unfold(_ place: String, _ child: String) {
        let arrow = see(app.buttons["Orte in \(place)"])
        // A slow simulator can lose a tap. Only tap again while it is still closed.
        for _ in 1...3 where arrow.value as? String == "eingeklappt" {
            arrow.tap()
            if app.staticTexts[child].waitForExistence(timeout: 5) { break }
        }
        see(app.staticTexts[child])
    }

    func signIn() {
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
    }
}
