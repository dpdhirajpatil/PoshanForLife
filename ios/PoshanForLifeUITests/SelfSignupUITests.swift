import XCTest

/// End users joining from the app: email sign-up, phone (OTP) sign-up and
/// phone login. Each creates a LEAD account named "IOS-SELF-<timestamp>", so
/// runs never collide and the test data is easy to find.
///
/// Phone flows rely on the backend's local/dev OTP bypass (fixed code
/// 000000), so run them against local or the AWS dev environment (the
/// Staging configuration), never prod.
final class SelfSignupUITests: XCTestCase {

    private var app: XCUIApplication!
    private let stamp = String(Int(Date().timeIntervalSince1970))

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        signOutIfSignedIn(app)
    }

    @MainActor
    func testEmailSignupLandsOnLeadHomeAndRequestsConsultation() async throws {
        // IOS-22: two temporary streak badges, one earned by the first
        // check-in and one that stays locked.
        let admin = try await UITestBackend.adminToken()
        let firstDay = try await UITestBackend.createBadge(
            name: "IOS22 First day \(stamp)", criteriaType: "streak_days", criteriaValue: 1, token: admin)
        let month = try await UITestBackend.createBadge(
            name: "IOS22 Month \(stamp)", criteriaType: "streak_days", criteriaValue: 30, token: admin)
        addTeardownBlock {
            await UITestBackend.deleteBadge(id: firstDay, token: admin)
            await UITestBackend.deleteBadge(id: month, token: admin)
        }

        app.buttons["Don't have an account? Sign up"].tap()

        let name = app.textFields["signup.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10), "sign-up screen never appeared")
        name.tap(); name.typeText("IOS-SELF-\(stamp) Email")
        let email = app.textFields["signup.email"]
        email.tap(); email.typeText("ios-self-\(stamp)@example.com")
        let password = app.secureTextFields["signupPassword"]
        password.tap()
        // iOS offers "Use Strong Password?" on a new-password field; the sheet
        // swallows typing until it's closed.
        let closeAutofill = app.buttons["Close"]
        if closeAutofill.waitForExistence(timeout: 3) {
            closeAutofill.tap()
            password.tap()
        }
        password.typeText("Signup\(stamp)1")

        app.buttons["Create account"].tap()
        assertOnLeadHome(offersToSavePassword: true)

        // IOS-22 gamification: streak chip, progress ring, badge row.
        let chip = app.descendants(matching: .any)["streak-chip"]
        XCTAssertTrue(chip.waitForExistence(timeout: 15), "no streak chip in the header")
        XCTAssertEqual(chip.label, "0 day streak")
        let ring = app.descendants(matching: .any)["streak-progress-ring"]
        XCTAssertEqual(ring.value as? String, "0 percent")
        let firstDayBadge = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "IOS22 First day \(stamp)")).firstMatch
        XCTAssertTrue(firstDayBadge.waitForExistence(timeout: 10), "streak badge missing from the badge row")
        XCTAssertTrue(firstDayBadge.label.hasSuffix("locked"), "a fresh lead hasn't earned it yet")
        snapshot("ios22-01-lead-home-before-check-in")

        // Daily check-in.
        let checkIn = app.buttons["Check in today"]
        XCTAssertTrue(checkIn.waitForExistence(timeout: 15), "check-in button never appeared")
        checkIn.tap()
        XCTAssertTrue(app.buttons["Checked in today"].waitForExistence(timeout: 15), "check-in never registered")
        XCTAssertTrue(waitForLabel(chip, "1 day streak"), "chip didn't count the check-in")
        // 1 of the 7-day target, rounded server-side.
        XCTAssertEqual(ring.value as? String, "14 percent")
        XCTAssertTrue(waitForLabel(firstDayBadge, "IOS22 First day \(stamp), earned"), "first-day badge wasn't earned")
        let monthBadge = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "IOS22 Month \(stamp)")).firstMatch
        XCTAssertTrue(monthBadge.label.hasSuffix("locked"), "the 30-day badge must stay locked")
        snapshot("ios22-02-lead-home-after-check-in")

        // Request a consultation.
        app.buttons["requestConsultation"].tap()
        let submit = app.buttons["Request consultation"]
        XCTAssertTrue(submit.waitForExistence(timeout: 10), "consultation form never appeared")
        submit.tap()
        XCTAssertTrue(
            app.staticTexts["consultationSubmitted"].waitForExistence(timeout: 15),
            "consultation request was never confirmed"
        )
        app.buttons["Done"].tap()

        signOutIfSignedIn(app)
    }

    func testPhoneSignupThenPhoneLogin() throws {
        // 10 digits starting with 9, unique per run.
        let phone = "9" + String(stamp.suffix(9))

        // Unknown number on login → offered sign-up in place.
        enterPhoneAndSendCode(phone)
        let offer = app.buttons["Create an account with this number"]
        XCTAssertTrue(offer.waitForExistence(timeout: 15), "unknown number was not offered sign-up")
        offer.tap()

        let name = app.textFields["nameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 15), "code step (sign-up) never appeared")
        name.tap(); name.typeText("IOS-SELF-\(stamp) Phone")
        typeDevCode()
        app.buttons["Create account"].tap()
        assertOnLeadHome()

        signOutIfSignedIn(app)

        // Same number, now an existing account: plain OTP login.
        enterPhoneAndSendCode(phone)
        XCTAssertTrue(app.textFields["otpField"].waitForExistence(timeout: 15), "code step (login) never appeared")
        typeDevCode()
        app.buttons["Verify and sign in"].tap()
        assertOnLeadHome()

        signOutIfSignedIn(app)
    }

    // MARK: - Helpers

    private func enterPhoneAndSendCode(_ phone: String) {
        let phoneTab = app.segmentedControls["loginMethod"].buttons["Phone"]
        XCTAssertTrue(phoneTab.waitForExistence(timeout: 20), "login screen never appeared")
        phoneTab.tap()
        let field = app.textFields["phoneField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText(phone)
        app.buttons["Send code"].tap()
    }

    private func typeDevCode() {
        let otp = app.textFields["otpField"]
        otp.tap(); otp.typeText("000000")
    }

    private func assertOnLeadHome(offersToSavePassword: Bool = false) {
        dismissNotificationRationaleIfPresent(app)
        XCTAssertTrue(
            app.staticTexts["leadGreeting"].waitForExistence(timeout: 30),
            "never reached the lead home screen"
        )
        // After a new password account, iOS offers to save it to Keychain a
        // few seconds after the screen changes, from a system process.
        if offersToSavePassword {
            let notNow = app.buttons["Not Now"]
            if notNow.waitForExistence(timeout: 10) { notNow.tap() }
        }
        for tab in ["Home", "Track", "Goals", "Products", "Profile"] {
            XCTAssertTrue(app.tabBars.buttons[tab].exists, "lead tab \(tab) missing")
        }
        XCTAssertFalse(app.tabBars.buttons["More"].exists, "lead should not get the patient tab bar")
        // IOS-18: today's health summary and the daily tip sit below the CTA.
        XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: 10), "today's health summary missing")
        XCTAssertTrue(app.staticTexts["Health tip"].exists, "health tip card missing")
    }

    // MARK: - IOS-18: role upgrade on conversion

    /// A practitioner converts this Lead to a Patient server-side while the app
    /// is running. On the next return to the foreground the app must re-read
    /// `users/me`, switch to the Patient tab bar, AND re-issue its token: the
    /// backend takes the role from the token, so a Patient-only screen only
    /// loads if the refresh happened.
    func testConvertedLeadBecomesPatientOnResume() async throws {
        let email = "ios-convert-\(stamp)@example.com"
        await MainActor.run {
            app.buttons["Don't have an account? Sign up"].tap()
            let name = app.textFields["signup.name"]
            XCTAssertTrue(name.waitForExistence(timeout: 10), "sign-up screen never appeared")
            name.tap(); name.typeText("IOS-SELF-\(stamp) Convert")
            let emailField = app.textFields["signup.email"]
            emailField.tap(); emailField.typeText(email)
            let password = app.secureTextFields["signupPassword"]
            password.tap()
            let closeAutofill = app.buttons["Close"]
            if closeAutofill.waitForExistence(timeout: 3) {
                closeAutofill.tap()
                password.tap()
            }
            password.typeText("Signup\(stamp)1")
            app.buttons["Create account"].tap()
            assertOnLeadHome(offersToSavePassword: true)
        }

        // Convert server-side, exactly as the practitioner portal would.
        let admin = try await UITestBackend.adminToken()
        let leadId = try await UITestBackend.leadId(forEmail: email, token: admin)
        try await UITestBackend.convertLead(id: leadId, token: admin)

        await MainActor.run {
            // Still a Lead until the app comes back to the foreground.
            XCTAssertTrue(app.tabBars.buttons["Goals"].exists)

            XCUIDevice.shared.press(.home)
            sleep(2)
            app.activate()

            // IOS-22: one welcome screen first, then the Patient tabs.
            let welcome = app.staticTexts["conversion-welcome-title"]
            XCTAssertTrue(welcome.waitForExistence(timeout: 30), "no conversion welcome after resuming")
            XCTAssertTrue(welcome.label.lowercased().contains("officially a patient"), "got \(welcome.label)")
            XCTAssertFalse(app.tabBars.buttons["Programmes"].exists, "tabs shouldn't show under the welcome")
            snapshot("ios22-03-conversion-welcome")
            app.buttons["conversion-welcome-continue"].tap()

            XCTAssertTrue(
                app.tabBars.buttons["Programmes"].waitForExistence(timeout: 30),
                "app never switched to the Patient tab bar after the welcome"
            )
            XCTAssertFalse(app.tabBars.buttons["Goals"].exists, "Lead tab bar still showing after conversion")

            // `GET /reports` is Patient-only: it 403s while the token still
            // says LEAD. "Past reports" is a fixed heading, so assert on the
            // empty-state text, which only renders after a successful load.
            app.tabBars.buttons["Reports"].tap()
            XCTAssertTrue(
                app.staticTexts["No InBody reports yet. Your practitioner uploads these after a scan."]
                    .waitForExistence(timeout: 20),
                "Reports never loaded; the access token probably still carries the LEAD role"
            )

            // Exactly once: not on the next resume, and not on a fresh sign-in.
            XCUIDevice.shared.press(.home)
            sleep(2)
            app.activate()
            XCTAssertTrue(app.tabBars.buttons["Programmes"].waitForExistence(timeout: 15))
            XCTAssertFalse(app.staticTexts["conversion-welcome-title"].waitForExistence(timeout: 3),
                           "welcome came back on a later resume")

            signOutIfSignedIn(app)
            signIn(app, email: email, password: "Signup\(stamp)1", expecting: "Programmes")
            XCTAssertFalse(app.staticTexts["conversion-welcome-title"].exists,
                           "welcome came back on a later sign-in")
        }
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func waitForLabel(_ element: XCUIElement, _ label: String, timeout: TimeInterval = 15) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists && element.label == label { return true }
            usleep(200_000)
        }
        return false
    }
}
