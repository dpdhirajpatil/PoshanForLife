import XCTest

/// IOS-20: assigning a catalogue service to a patient (Practitioner/Admin).
/// Each test creates its own published catalogue SESSION named
/// "IOS20-…" through the API, so it doesn't depend on seeded catalogue data.
///
/// Note: a successful priced assignment creates an order and an activation
/// transaction, which the backend refuses to delete through the API. The
/// happy-path test therefore leaves that assignment behind (its catalogue item
/// is archived in teardown); clean it up in the database if needed.
final class AssignServiceUITests: XCTestCase {

    private var app: XCUIApplication!
    private let stamp = String(Int(Date().timeIntervalSince1970))
    private let patientName = "Test Patient"

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - Happy path: price override, confirm, receipt, refetched list

    @MainActor
    func testAssignSessionWithPriceOverrideShowsReceipt() async throws {
        signOutIfSignedIn(app)
        signIn(app, email: "testdoc1@example.com", password: UITestBackend.seedPassword, expecting: "Patients")

        let name = "IOS20-SESSION-\(stamp)"
        let admin = try await UITestBackend.adminToken()
        let itemId = try await UITestBackend.createPublishedSession(name: name, code: "IOS20-\(stamp)", priceInr: 1500, token: admin)
        addTeardownBlock {
            // Assigned items can't be deleted; archive so it leaves pickers.
            try? await UITestBackend.setCatalogueStatus(type: "sessions", id: itemId, status: "archived", token: admin)
        }

        openAssignFlow()
        app.buttons["Session"].tap()
        snapshot("01-type-step")
        app.buttons["assign-choose-item"].tap()
        XCTAssertTrue(app.navigationBars["Select a service"].waitForExistence(timeout: 10), "catalogue picker never opened")
        // The picker's own type control (Programmes / Sessions / Challenges)
        // is hidden; "Challenges" appears nowhere else on screen.
        XCTAssertFalse(app.buttons["Challenges"].exists, "the picker must not let the type be switched")
        let itemRow = app.staticTexts[name]
        XCTAssertTrue(itemRow.waitForExistence(timeout: 15), "the published test session isn't in the picker")
        itemRow.tap()

        // Details: price pre-filled from the catalogue, then overridden.
        XCTAssertTrue(app.navigationBars["Details"].waitForExistence(timeout: 10), "details step never appeared")
        let price = app.textFields["assign-price"]
        XCTAssertEqual(price.value as? String, "1500", "price should be pre-filled from the catalogue item")
        price.tap()
        price.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))
        price.typeText("1200")
        XCTAssertTrue(app.staticTexts["Overrides the catalogue price of ₹1,500.00"].waitForExistence(timeout: 5))
        let notes = app.textViews["assign-notes"]
        notes.tap()
        notes.typeText("IOS20 UI test \(stamp)")
        snapshot("02-details-step")
        app.buttons["assign-review"].tap()

        // Confirm: a summary, and nothing is submitted until the button.
        XCTAssertTrue(app.navigationBars["Confirm"].waitForExistence(timeout: 10), "confirm step never appeared")
        let summary = app.otherElements["assign-summary"]
        XCTAssertTrue(summary.exists)
        XCTAssertTrue(element(containing: "₹1,200.00").exists, "summary should show the overridden price")
        XCTAssertTrue(element(containing: "Catalogue price ₹1,500.00").exists, "summary should show the catalogue price it overrides")
        XCTAssertTrue(element(containing: "Session date").exists, "a session's end is its own date")
        snapshot("03-confirm-step")
        app.buttons["assign-confirm"].tap()

        // Receipt, not a silent dismiss.
        XCTAssertTrue(app.staticTexts["assign-receipt-title"].waitForExistence(timeout: 20), "no receipt after assigning")
        XCTAssertTrue(element(containing: "Order amount").exists)
        XCTAssertTrue(element(containing: "₹1,200.00").exists, "receipt should show the order amount")
        XCTAssertTrue(element(containing: "Pending").exists, "receipt should show the payment status")
        XCTAssertTrue(element(containing: "Activation entry").exists, "a priced assignment gets an activation transaction")
        snapshot("04-receipt")
        app.buttons["assign-done"].tap()

        // Back on the patient, which re-fetched and shows the new assignment.
        XCTAssertTrue(app.navigationBars[patientName].waitForExistence(timeout: 10))
        XCTAssertTrue(
            app.buttons.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch.waitForExistence(timeout: 15),
            "the new assignment never appeared in the Programmes list"
        )
        snapshot("05-programmes-refetched")
    }

    // MARK: - Item unpublished between browsing and confirming

    @MainActor
    func testUnpublishedItemShowsInlineErrorAndReturnsToPicker() async throws {
        signOutIfSignedIn(app)
        signIn(app, email: "testdoc1@example.com", password: UITestBackend.seedPassword, expecting: "Patients")

        let name = "IOS20-GONE-\(stamp)"
        let admin = try await UITestBackend.adminToken()
        let itemId = try await UITestBackend.createPublishedSession(name: name, code: "IOS20G-\(stamp)", priceInr: 100, token: admin)
        addTeardownBlock { await UITestBackend.deleteCatalogueItem(type: "sessions", id: itemId, token: admin) }

        openAssignFlow()
        app.buttons["Session"].tap()
        app.buttons["assign-choose-item"].tap()
        let itemRow = app.staticTexts[name]
        XCTAssertTrue(itemRow.waitForExistence(timeout: 15))
        itemRow.tap()
        XCTAssertTrue(app.buttons["assign-review"].waitForExistence(timeout: 10))
        app.buttons["assign-review"].tap()
        XCTAssertTrue(app.buttons["assign-confirm"].waitForExistence(timeout: 10))

        // Someone archives the item while this practitioner is on the confirm step.
        try await UITestBackend.setCatalogueStatus(type: "sessions", id: itemId, status: "archived", token: admin)
        app.buttons["assign-confirm"].tap()

        let error = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Only published")).firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 15), "no inline error for an unpublished item")
        XCTAssertFalse(app.staticTexts["assign-receipt-title"].exists, "must not show a receipt on failure")
        snapshot("06-unpublished-error")

        app.buttons["assign-pick-another"].tap()
        XCTAssertTrue(app.navigationBars["Select a service"].waitForExistence(timeout: 10), "didn't return to the picker")
        XCTAssertTrue(waitUntilGone(app.staticTexts[name], timeout: 10), "an archived item must not be offered again")
    }

    // MARK: - Helpers

    private func openAssignFlow() {
        app.tabBars.buttons["Patients"].tap()
        let patientRow = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", patientName)).firstMatch
        XCTAssertTrue(patientRow.waitForExistence(timeout: 20), "seeded patient not in the list")
        patientRow.tap()
        XCTAssertTrue(app.navigationBars[patientName].waitForExistence(timeout: 15))
        app.buttons["Programmes"].tap()
        let assign = app.buttons["assign-service"]
        XCTAssertTrue(assign.waitForExistence(timeout: 10), "no Assign service button for a practitioner")
        assign.tap()
        XCTAssertTrue(app.navigationBars["Assign service"].waitForExistence(timeout: 10), "assign flow never opened")
    }

    private func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !element.exists { return true }
            usleep(200_000)
        }
        return !element.exists
    }
}
