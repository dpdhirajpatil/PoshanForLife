import UIKit
import XCTest

/// IOS-21: the product line. Every test arranges its own segment and
/// products named "IOS21 …" through the API (or the UI, for the admin test)
/// and deletes them in teardown, so nothing depends on seeded products.
///
/// Image uploads go through the local backend to the storage bucket it's
/// configured with; the test images are tiny generated PNGs.
final class ProductsUITests: XCTestCase {

    private var app: XCUIApplication!
    private let stamp = String(Int(Date().timeIntervalSince1970))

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

    // MARK: - Admin: add (with an inline new segment), publish, delete

    @MainActor
    func testAdminAddsProductInNewSegmentPublishesAndDeletes() async throws {
        let productName = "IOS21 Shake \(stamp)"
        let segmentName = "IOS21 Seg \(stamp)"
        let admin = try await UITestBackend.adminToken()
        addTeardownBlock {
            for id in (try? await UITestBackend.productIds(nameContaining: "IOS21 Shake \(self.stamp)", token: admin)) ?? [] {
                await UITestBackend.deleteProduct(id: id, token: admin)
            }
            for id in (try? await UITestBackend.productSegmentIds(nameContaining: segmentName, token: admin)) ?? [] {
                await UITestBackend.deleteProductSegment(id: id, token: admin)
            }
        }

        signOutIfSignedIn(app)
        signInAsAdmin()
        app.staticTexts["Products"].tap()
        XCTAssertTrue(app.navigationBars["Products"].waitForExistence(timeout: 10), "Products screen never appeared")

        app.buttons["add-product"].tap()
        XCTAssertTrue(app.navigationBars["Add product"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.textFields.matching(NSPredicate(format: "placeholderValue CONTAINS[c] 'price'")).firstMatch.exists,
                       "the product form must not ask for a price")
        XCTAssertFalse(app.switches["product-published-toggle"].exists, "status is an edit-only control")

        let save = app.buttons["save-product"]
        XCTAssertFalse(save.isEnabled, "can't save without a name and a segment")

        let nameField = app.textFields["product-name-field"]
        nameField.tap()
        nameField.typeText(productName)

        // Segment: "New segment…" opens an inline field that creates one.
        app.buttons["product-segment-picker"].tap()
        let newOption = app.buttons["New segment…"]
        XCTAssertTrue(newOption.waitForExistence(timeout: 5), "picker has no New segment option")
        newOption.tap()
        let segmentField = app.textFields["new-segment-name"]
        XCTAssertTrue(segmentField.waitForExistence(timeout: 5), "no inline create-segment field")
        segmentField.tap()
        segmentField.typeText(segmentName)
        app.buttons["create-segment"].tap()
        XCTAssertTrue(waitUntilGone(segmentField, timeout: 10), "the new segment wasn't created and selected")
        XCTAssertTrue(element(containing: segmentName).exists, "the picker should now show the new segment")

        let description = app.textFields["product-description-field"].exists
            ? app.textFields["product-description-field"] : app.textViews["product-description-field"]
        description.tap()
        description.typeText("Meal replacement, IOS21 UI test")
        snapshot("01-add-product")
        XCTAssertTrue(save.isEnabled)
        save.tap()

        // Back on the grid: the draft shows for an admin, and the new
        // segment is a tab without an app change.
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", productName)).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15), "new product isn't in the grid")
        XCTAssertTrue(card.label.contains("Draft"), "a new product should start as a draft")
        let segmentTab = app.buttons[segmentName]
        XCTAssertTrue(segmentTab.waitForExistence(timeout: 10), "the new segment didn't become a tab")
        segmentTab.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 10), "product missing from its own segment tab")
        snapshot("02-admin-grid-segment")

        // Edit: publish it.
        card.tap()
        XCTAssertTrue(app.staticTexts["product-status"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["product-status"].label, "Draft")
        app.buttons["product-actions"].tap()
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit product"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["product-name-field"].value as? String, productName, "edit form should be pre-filled")
        let toggle = app.switches["product-published-toggle"]
        XCTAssertTrue(toggle.exists)
        XCTAssertTrue(app.textFields["product-display-order"].exists, "edit form needs a display order field")
        // On recent iOS the switch knob is a child element; tapping the row's
        // centre can land on the label and not toggle.
        if toggle.switches.firstMatch.exists { toggle.switches.firstMatch.tap() } else { toggle.tap() }
        XCTAssertEqual(toggle.value as? String, "1")
        snapshot("03-edit-product")
        app.buttons["save-product"].tap()
        XCTAssertTrue(waitForLabel(app.staticTexts["product-status"], "Published", timeout: 15), "product didn't publish")

        // Delete.
        app.buttons["product-actions"].tap()
        app.buttons["Delete"].tap()
        let confirm = app.sheets.buttons["Delete"].exists ? app.sheets.buttons["Delete"] : app.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.navigationBars["Products"].waitForExistence(timeout: 10), "didn't return to the grid after deleting")
        XCTAssertTrue(waitUntilGone(card, timeout: 10), "deleted product is still in the grid")
    }

    // MARK: - Patient: dynamic tabs, search, gallery, read-only, no price

    @MainActor
    func testPatientBrowsesPublishedProductsReadOnly() async throws {
        let fixture = try await makeFixture()
        signOutIfSignedIn(app)
        signIn(app, email: "testpatient1@example.com", password: UITestBackend.seedPassword, expecting: "More")

        openFromMore("Products")
        XCTAssertTrue(app.navigationBars["Products"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["add-product"].exists, "only admins can add products")

        // The segment tab comes from the server.
        let segmentTab = app.buttons[fixture.segmentName]
        XCTAssertTrue(segmentTab.waitForExistence(timeout: 15), "segment tab not built from the segments endpoint")
        segmentTab.tap()
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", fixture.publishedName)).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15), "published product missing")
        XCTAssertFalse(element(containing: fixture.draftName).exists, "a draft must never reach a patient")
        XCTAssertFalse(element(containing: "₹").exists, "no price anywhere in Products")
        snapshot("04-patient-grid")

        // Search narrows within the segment.
        app.buttons["All"].tap()
        let search = app.searchFields.firstMatch
        if !search.exists { app.swipeDown() }
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Gallery \(stamp)")
        XCTAssertTrue(card.waitForExistence(timeout: 10), "search didn't find the product")
        XCTAssertEqual(app.buttons.matching(identifier: "product-card").count, 1, "search should leave one product")

        // Detail: swipe through every image, not just the cover.
        card.tap()
        // The paged TabView hands its identifier down to its pages too.
        let gallery = app.descendants(matching: .any).matching(identifier: "product-gallery").firstMatch
        XCTAssertTrue(gallery.waitForExistence(timeout: 10), "no image gallery")
        XCTAssertTrue(galleryShows("Image 1 of 2"), "gallery should hold both images")
        XCTAssertTrue(app.staticTexts["product-name"].exists)
        XCTAssertTrue(element(containing: "Plant protein, IOS21").exists, "description missing")
        snapshot("05-patient-detail")
        gallery.swipeLeft()
        XCTAssertTrue(galleryShows("Image 2 of 2"), "couldn't swipe to the second image")
        snapshot("06-patient-detail-image-2")

        XCTAssertFalse(app.buttons["product-actions"].exists, "a patient gets no edit or delete")
        XCTAssertFalse(element(containing: "₹").exists, "the stored price must not be shown")
        XCTAssertFalse(app.buttons.containing(NSPredicate(format: "label CONTAINS[c] 'buy' OR label CONTAINS[c] 'cart'")).firstMatch.exists,
                       "no purchase UI")
    }

    // MARK: - Practitioner and lead: read-only

    @MainActor
    func testPractitionerAndLeadBrowseReadOnly() async throws {
        let fixture = try await makeFixture()

        // Practitioner: More → Products.
        signOutIfSignedIn(app)
        signIn(app, email: "testdoc1@example.com", password: UITestBackend.seedPassword, expecting: "Patients")
        openFromMore("Products")
        XCTAssertTrue(app.navigationBars["Products"].waitForExistence(timeout: 10))
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", fixture.publishedName)).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        XCTAssertFalse(element(containing: fixture.draftName).exists, "drafts are admin-only")
        XCTAssertFalse(app.buttons["add-product"].exists)
        card.tap()
        XCTAssertTrue(app.staticTexts["product-name"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["product-actions"].exists)
        XCTAssertFalse(app.staticTexts["product-status"].exists, "status is an admin detail")

        // Lead: a Products tab (five tabs, no More).
        let leadEmail = "ios21-lead-\(stamp)@example.com"
        try await UITestBackend.signUpLead(name: "IOS21 Lead", email: leadEmail, password: "Lead\(stamp)1")
        signOutIfSignedIn(app)
        signIn(app, email: leadEmail, password: "Lead\(stamp)1", expecting: "Products")
        app.tabBars.buttons["Products"].tap()
        XCTAssertTrue(app.navigationBars["Products"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons[fixture.segmentName].waitForExistence(timeout: 15))
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        XCTAssertFalse(element(containing: fixture.draftName).exists)
        XCTAssertFalse(app.buttons["add-product"].exists)
        snapshot("07-lead-products-tab")
    }

    // MARK: - Fixture

    private struct Fixture {
        let segmentName: String
        let publishedName: String
        let draftName: String
    }

    /// A segment with one published product (two photos, a stored price that
    /// must never be shown) and one draft. Removed in teardown.
    private func makeFixture() async throws -> Fixture {
        let admin = try await UITestBackend.adminToken()
        let segmentName = "IOS21 Browse \(stamp)"
        let segmentId = try await UITestBackend.createProductSegment(name: segmentName, token: admin)
        let publishedId = try await UITestBackend.createProduct(
            segmentId: segmentId, name: "IOS21 Gallery \(stamp)", description: "Plant protein, IOS21 UI test",
            priceInr: 999, status: "published", token: admin)
        let draftId = try await UITestBackend.createProduct(
            segmentId: segmentId, name: "IOS21 Hidden \(stamp)", status: "draft", token: admin)
        addTeardownBlock {
            await UITestBackend.deleteProduct(id: publishedId, token: admin)
            await UITestBackend.deleteProduct(id: draftId, token: admin)
            await UITestBackend.deleteProductSegment(id: segmentId, token: admin)
        }
        try await UITestBackend.uploadProductImage(productId: publishedId, png: Self.png(.systemGreen), token: admin)
        try await UITestBackend.uploadProductImage(productId: publishedId, png: Self.png(.systemOrange), token: admin)
        return Fixture(segmentName: segmentName, publishedName: "IOS21 Gallery \(stamp)", draftName: "IOS21 Hidden \(stamp)")
    }

    private static func png(_ color: UIColor) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).pngData { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        }
    }

    // MARK: - Helpers

    /// Admin has no tab bar, so the shared `signIn` (which waits on a tab)
    /// doesn't fit; same as `CatalogueUITests`.
    private func signInAsAdmin() {
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20), "login screen never appeared")
        field.tap()
        field.typeText(UITestBackend.adminEmail)
        let secure = app.secureTextFields.firstMatch
        secure.tap()
        secure.typeText(UITestBackend.seedPassword)
        app.buttons["Sign in"].tap()
        let skip = app.buttons["skip-notifications"]
        if skip.waitForExistence(timeout: 5) { skip.tap() }
        XCTAssertTrue(app.navigationBars["Admin"].waitForExistence(timeout: 30), "admin sign-in never reached the Admin root")
    }

    /// More → a row. Retries the tab tap: right after sign-in it can be
    /// swallowed while the notification prompt is still animating away.
    private func openFromMore(_ row: String) {
        let more = app.tabBars.buttons["More"]
        let target = app.staticTexts[row]
        for _ in 0..<3 where !target.exists {
            if more.waitForExistence(timeout: 10) { more.tap() }
            _ = target.waitForExistence(timeout: 4)
        }
        XCTAssertTrue(target.exists, "More screen has no \(row) row")
        target.tap()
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

    private func galleryShows(_ value: String) -> Bool {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'product-gallery' AND value == %@", value))
            .firstMatch.waitForExistence(timeout: 5)
    }

    private func waitForLabel(_ element: XCUIElement, _ label: String, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists && element.label == label { return true }
            usleep(200_000)
        }
        return false
    }
}
