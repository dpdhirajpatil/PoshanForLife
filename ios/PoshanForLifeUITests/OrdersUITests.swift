import XCTest

/// IOS-17 — Orders & Transactions: admin/practitioner order browse+detail+
/// mark-as-paid (Admin → Orders / Practitioner → More → Orders), and the
/// Transactions ledger's summary cards + filters (Admin → Transactions /
/// Practitioner → More → Transactions).
final class OrdersUITests: XCTestCase {

    private var app: XCUIApplication!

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

    /// Admin has no tab bar — see `CatalogueUITests.signInAsAdmin`.
    private func signInAsAdmin() {
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20), "login screen never appeared")
        field.tap()
        field.typeText("admin@poshanforlife.com")

        let secure = app.secureTextFields.firstMatch
        secure.tap()
        secure.typeText("Admin@123")
        app.buttons["Sign in"].tap()

        let skip = app.buttons["skip-notifications"]
        if skip.waitForExistence(timeout: 5) { skip.tap() }

        XCTAssertTrue(app.navigationBars["Admin"].waitForExistence(timeout: 30), "admin sign-in never reached the Admin root screen")
    }

    // MARK: - Admin: order list, detail, mark as paid

    func testAdminOrdersListDetailAndMarkAsPaid() throws {
        signOutIfSignedIn(app)
        signInAsAdmin()

        app.staticTexts["Orders"].tap()
        XCTAssertTrue(app.navigationBars["Orders"].waitForExistence(timeout: 10), "Orders screen never appeared")

        // Data-independent: works against whatever orders the backend holds.
        // Each row is one accessibility element whose label reads
        // "<patient>, <service>, ₹<amount>, <status>, <payment status>".
        let anyRow = orderRow(containing: "₹")
        XCTAssertTrue(anyRow.waitForExistence(timeout: 15), "the orders list never showed any order")
        snapshot("01-orders-list")

        // Prefer a priced order: a free (₹0.00) one never gets a transaction,
        // so it can't prove the paid detail lists one.
        let pricedPending = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@ AND NOT (label CONTAINS %@)", ", Pending", "₹", "₹0.00")
        ).firstMatch
        let pendingRow = pricedPending.waitForExistence(timeout: 5) ? pricedPending : orderRow(containing: ", Pending")
        guard pendingRow.waitForExistence(timeout: 5) else {
            throw XCTSkip("no pending order in the backend data, so mark-as-paid can't be exercised")
        }
        let isFree = pendingRow.label.contains("₹0.00")
        // Remember which service this order is for, to find it again once paid.
        let parts = pendingRow.label.components(separatedBy: ", ")
        let service = parts.count > 1 ? parts[1] : ""

        // Detail screen shows the patientProgramme context and offers mark-as-paid.
        pendingRow.tap()
        XCTAssertTrue(app.staticTexts["Service"].waitForExistence(timeout: 10), "order detail never showed the service section")
        if !service.isEmpty {
            XCTAssertTrue(app.staticTexts[service].firstMatch.waitForExistence(timeout: 5), "order detail didn't show its service name")
        }
        XCTAssertTrue(app.buttons["mark-order-paid"].waitForExistence(timeout: 5), "a pending order should offer mark-as-paid")
        snapshot("02-pending-order-detail")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Orders"].waitForExistence(timeout: 10))

        // Swipe → confirm (dialog explains the side effects) → mark as paid.
        XCTAssertTrue(pendingRow.waitForExistence(timeout: 10))
        pendingRow.swipeLeft()
        let markPaidSwipeButton = app.buttons["Mark as paid"]
        XCTAssertTrue(markPaidSwipeButton.waitForExistence(timeout: 5), "swipe action never appeared")
        markPaidSwipeButton.tap()

        XCTAssertTrue(app.staticTexts["Mark this order as paid?"].waitForExistence(timeout: 5), "confirmation dialog never appeared")
        // Copy must match the backend rule (see `MarkPaidCopy`).
        let expectedCopy = isFree
            ? "This order is free, so no transaction or invoice will be created."
            : "A transaction and invoice will be generated if this order doesn't have one yet."
        XCTAssertTrue(app.staticTexts[expectedCopy].exists, "confirmation dialog shows the wrong side-effect message")
        snapshot("03-mark-paid-confirm")
        app.buttons["Mark as paid"].tap()

        // The order now reads Paid, and its detail no longer offers the action.
        let paidRow = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", service, ", Paid")
        ).firstMatch
        XCTAssertTrue(paidRow.waitForExistence(timeout: 15), "the order never flipped to Paid in the list")
        paidRow.tap()
        XCTAssertTrue(app.staticTexts["Service"].waitForExistence(timeout: 10))
        if !isFree {
            XCTAssertTrue(app.staticTexts["Transactions"].waitForExistence(timeout: 5), "paid order detail should list its transaction")
        }
        XCTAssertTrue(
            waitUntilGone(app.buttons["mark-order-paid"], timeout: 10),
            "order still offers mark-as-paid after being marked paid"
        )
        snapshot("04-order-now-paid")
    }

    /// First order row whose combined accessibility label contains `text`.
    private func orderRow(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", text, "₹")
        ).matching(NSPredicate(format: "label CONTAINS %@", ", ")).firstMatch
    }

    // MARK: - Practitioner: sees own patients' orders, and the new Transactions menu item

    func testPractitionerOrdersAndTransactionsMenu() throws {
        signOutIfSignedIn(app)
        signIn(app, email: "testdoc1@example.com", password: "Admin@123", expecting: "Patients")

        app.tabBars.buttons["More"].tap()
        app.staticTexts["Orders"].tap()
        XCTAssertTrue(app.navigationBars["Orders"].waitForExistence(timeout: 10))
        XCTAssertTrue(
            app.staticTexts["Test Patient"].firstMatch.waitForExistence(timeout: 10),
            "practitioner should see orders for their own linked patient"
        )
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["More"].waitForExistence(timeout: 10))

        app.staticTexts["Transactions"].tap()
        XCTAssertTrue(app.navigationBars["Transactions"].waitForExistence(timeout: 10), "Transactions menu item never opened a real screen")
        XCTAssertTrue(app.staticTexts["Transaction value"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Credit consumed"].exists)
        XCTAssertFalse(app.buttons["transaction-practitioner-filter"].exists, "a practitioner shouldn't see the admin-only practitioner filter")
        snapshot("05-practitioner-transactions")
    }

    // MARK: - Admin: transactions summary + filters

    func testAdminTransactionsSummaryAndFilters() throws {
        signOutIfSignedIn(app)
        signInAsAdmin()

        app.staticTexts["Transactions"].tap()
        XCTAssertTrue(app.navigationBars["Transactions"].waitForExistence(timeout: 10))

        // Data-independent: summary cards and at least one ledger row.
        XCTAssertTrue(app.staticTexts["Transaction value"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Credit consumed"].exists)
        let invoiceRow = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "INV-")).firstMatch
        guard invoiceRow.waitForExistence(timeout: 15) else {
            throw XCTSkip("no transactions in the backend data, so the ledger can't be exercised")
        }
        // The total card must show a real amount, not the "—" placeholder.
        let amount = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^₹[0-9,]+\\.[0-9]{2}$")).firstMatch
        XCTAssertTrue(amount.waitForExistence(timeout: 5), "summary cards never showed an amount")
        XCTAssertTrue(app.buttons["transaction-practitioner-filter"].exists, "admin should see the practitioner filter")
        snapshot("06-admin-transactions")

        // `TransactionRow` shows "<patient> · <service>". Filtering to the
        // Programme catalogue type must drop consultation rows.
        let rowPredicate = NSPredicate(format: "label CONTAINS %@", " · ")
        let consultationPredicate = NSPredicate(format: "label CONTAINS %@ AND label CONTAINS[c] %@", " · ", "Consultation")
        let rowsBefore = app.staticTexts.matching(rowPredicate).count

        app.buttons["transaction-catalogue-filter"].tap()
        app.buttons["Programme"].tap()

        XCTAssertTrue(
            waitUntilGone(app.staticTexts.matching(consultationPredicate).firstMatch, timeout: 10),
            "catalogue-type filter still shows consultation transactions"
        )
        XCTAssertLessThanOrEqual(app.staticTexts.matching(rowPredicate).count, rowsBefore, "filtering should never add rows")
        snapshot("07-transactions-filtered")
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
