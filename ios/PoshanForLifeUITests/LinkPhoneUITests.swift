import XCTest

/// IOS-23: linking a phone number from Profile (ADD_PHONE) to an account that
/// signed up with email, then signing in with that number.
///
/// Relies on the backend's local/dev OTP bypass (fixed code 000000), like
/// `SelfSignupUITests`; never run it against prod.
final class LinkPhoneUITests: XCTestCase {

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

    @MainActor
    func testLeadLinksPhoneFromProfileThenSignsInWithIt() async throws {
        let email = "ios23-link-\(stamp)@example.com"
        let password = "Link\(stamp)1"
        // Different leading digit from SelfSignupUITests' numbers, so runs in
        // the same second can't collide.
        let phone = "8" + String(stamp.suffix(9))
        try await UITestBackend.signUpLead(name: "IOS23 Link", email: email, password: password)

        signOutIfSignedIn(app)
        signIn(app, email: email, password: password, expecting: "Profile")
        app.tabBars.buttons["Profile"].tap()

        // Account section: email on file, no verified phone yet.
        XCTAssertTrue(element(containing: email).waitForExistence(timeout: 15), "account email not shown")
        let link = app.buttons["link-phone"]
        XCTAssertTrue(link.waitForExistence(timeout: 10), "no Link phone number row for an account without a phone")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "profile-phone").firstMatch.exists)
        link.tap()

        XCTAssertTrue(app.navigationBars["Link phone number"].waitForExistence(timeout: 10))
        let field = app.textFields["phoneField"]
        field.tap()
        field.typeText(phone)
        app.buttons["Send code"].tap()

        // A wrong code is reported next to the code field, and the user stays
        // on the code step to try again.
        let otp = app.textFields["otpField"]
        XCTAssertTrue(otp.waitForExistence(timeout: 15), "never reached the code step")
        otp.tap()
        otp.typeText("123456")
        app.buttons["Verify and link"].tap()
        let wrong = app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] 'code' OR label CONTAINS[c] 'otp'")).matching(
            NSPredicate(format: "NOT (label BEGINSWITH 'Enter the 6-digit')")).firstMatch
        XCTAssertTrue(wrong.waitForExistence(timeout: 15), "no inline error for a wrong code")
        XCTAssertTrue(otp.exists, "a wrong code must keep the user on the code step")
        snapshot("ios23-01-wrong-code")

        otp.tap()
        otp.typeText("000000")
        app.buttons["Verify and link"].tap()
        XCTAssertTrue(app.staticTexts["link-phone-success"].waitForExistence(timeout: 15), "no success state after linking")
        snapshot("ios23-02-linked")
        app.buttons["link-phone-done"].tap()

        // Profile re-reads the account: the number shows, the row is gone.
        let phoneRow = app.descendants(matching: .any).matching(identifier: "profile-phone").firstMatch
        XCTAssertTrue(phoneRow.waitForExistence(timeout: 15), "profile didn't show the linked phone")
        XCTAssertTrue(phoneRow.label.contains(String(phone.suffix(6))), "unexpected phone row: \(phoneRow.label)")
        XCTAssertFalse(app.buttons["link-phone"].exists, "link row should disappear once a phone is verified")
        snapshot("ios23-03-profile-with-phone")

        // The linked number now signs in to the same account.
        signOutIfSignedIn(app)
        let phoneTab = app.segmentedControls["loginMethod"].buttons["Phone"]
        XCTAssertTrue(phoneTab.waitForExistence(timeout: 20))
        phoneTab.tap()
        let loginField = app.textFields["phoneField"]
        loginField.tap()
        loginField.typeText(phone)
        app.buttons["Send code"].tap()
        let loginOtp = app.textFields["otpField"]
        XCTAssertTrue(loginOtp.waitForExistence(timeout: 15))
        XCTAssertFalse(app.textFields["nameField"].exists, "a linked number is a LOGIN, not a sign-up")
        loginOtp.tap()
        loginOtp.typeText("000000")
        app.buttons["Verify and sign in"].tap()
        dismissNotificationRationaleIfPresent(app)
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 30), "phone login didn't reach the lead tabs")
        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(element(containing: email).waitForExistence(timeout: 15), "phone login landed in a different account")
    }

    /// A number that's already verified on another account can't be linked:
    /// the backend answers ADD_PHONE with PHONE_CONFLICT at the send step, and
    /// the form says so without advancing to the code step.
    @MainActor
    func testLinkingANumberOwnedByAnotherAccountIsRefused() async throws {
        let email = "ios23-conflict-\(stamp)@example.com"
        let password = "Link\(stamp)1"
        // Leading 7 keeps it apart from the other phone tests' numbers.
        let takenPhone = "7" + String(stamp.suffix(9))
        try await UITestBackend.signUpLeadWithPhone(name: "IOS23 Owner", phone: takenPhone)
        try await UITestBackend.signUpLead(name: "IOS23 Conflict", email: email, password: password)

        signOutIfSignedIn(app)
        signIn(app, email: email, password: password, expecting: "Profile")
        app.tabBars.buttons["Profile"].tap()
        let link = app.buttons["link-phone"]
        XCTAssertTrue(link.waitForExistence(timeout: 15))
        link.tap()

        let field = app.textFields["phoneField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(takenPhone)
        app.buttons["Send code"].tap()

        XCTAssertTrue(app.staticTexts["That number belongs to another account"].waitForExistence(timeout: 15),
                      "no conflict message for a number owned by another account")
        XCTAssertFalse(app.textFields["otpField"].exists, "a conflicting number must not reach the code step")
        snapshot("ios23-04-phone-conflict")

        // Nothing was linked: back on Profile the link row is still offered.
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["link-phone"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "profile-phone").firstMatch.exists)
    }

    /// `LabeledContent` reads as one element ("Email, x@y"), so match on a fragment.
    private func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
