import XCTest

/// IOS-19: report editing, admin-only deletion, and manual report creation,
/// all role-gated. Runs against the local backend with the seeded accounts
/// (testdoc1 linked to testpatient1, who has one InBody report).
///
/// Reports these tests create are titled "IOS19-…" and deleted at the end.
/// Note: the InBody test saves a corrected value and then restores it, but
/// the backend also writes the patient's health record for *today* whenever
/// InBody values are saved, and that dated record stays behind.
final class ReportEditingUITests: XCTestCase {

    private var app: XCUIApplication!
    private let stamp = String(Int(Date().timeIntervalSince1970))
    private let patientEmail = "testpatient1@example.com"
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

    // MARK: - Practitioner: create a manual report, then edit it

    @MainActor
    func testPractitionerCreatesAndEditsManualReport() async throws {
        let title = "IOS19-LAB-\(stamp)"
        let editedTitle = "IOS19-LAB-\(stamp) edited"
        addTeardownBlock { await Self.deleteTestReports(containing: "IOS19-LAB-\(self.stamp)", patientEmail: self.patientEmail) }

        signOutIfSignedIn(app)
        signIn(app, email: "testdoc1@example.com", password: UITestBackend.seedPassword, expecting: "Patients")
        app.tabBars.buttons["Patients"].tap()
        openPatientReports()

        // Create: LAB / PRESCRIPTION / OTHER only, never INBODY.
        app.buttons["create-report"].tap()
        XCTAssertTrue(app.navigationBars["New report"].waitForExistence(timeout: 10), "create sheet never appeared")
        XCTAssertTrue(app.staticTexts[patientName].exists, "patient should be pre-filled from context")
        for type in ["Lab", "Prescription", "Other"] {
            XCTAssertTrue(app.buttons[type].exists, "type \(type) missing from the picker")
        }
        XCTAssertFalse(app.buttons["InBody"].exists, "INBODY must never be offered for manual creation")
        XCTAssertFalse(app.buttons["create-report-save"].isEnabled, "Create must be disabled without a title")

        let titleField = app.textFields["create-report-title"]
        titleField.tap()
        titleField.typeText(title)
        let notes = app.textViews["create-report-notes"]
        notes.tap()
        notes.typeText("Fasting lipid profile, all values in range.")
        snapshot("01-create-report")
        app.buttons["create-report-save"].tap()

        // Lands on the new report's detail: the simple, non-InBody layout.
        XCTAssertTrue(app.navigationBars["Report"].waitForExistence(timeout: 15), "never navigated to the new report")
        XCTAssertTrue(text(containing: title).waitForExistence(timeout: 10), "new report's title missing")
        XCTAssertEqual(app.staticTexts["report-type"].label, "Lab")
        XCTAssertTrue(app.staticTexts["report-notes"].exists, "notes should be the content of a non-InBody report")
        XCTAssertFalse(app.staticTexts["Body composition"].exists)
        // Role gating: a practitioner may edit but not delete.
        XCTAssertTrue(app.buttons["edit-report"].exists, "practitioner should be able to edit")
        XCTAssertFalse(app.buttons["delete-report"].exists, "only an admin may delete")
        snapshot("02-new-report-detail")

        // Edit: title and status. No InBody value list for a LAB report.
        app.buttons["edit-report"].tap()
        XCTAssertTrue(app.navigationBars["Edit report"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Body composition"].exists, "non-InBody reports have no value list")
        XCTAssertFalse(app.buttons["save-report-edit"].isEnabled, "Save must be disabled until something changes")
        let editTitle = app.textFields["edit-report-title"]
        editTitle.tap()
        editTitle.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: title.count + 5))
        editTitle.typeText(editedTitle)
        app.buttons["Pending"].tap()
        snapshot("03-edit-report")
        app.buttons["save-report-edit"].tap()

        XCTAssertTrue(text(containing: editedTitle).waitForExistence(timeout: 15), "edited title never shown")
        XCTAssertTrue(app.staticTexts["Pending"].exists, "edited status never shown")

        // The patient's Reports list reflects the edit.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(reportRow(containing: editedTitle).waitForExistence(timeout: 15), "list never showed the edited report")
        snapshot("04-reports-list")
    }

    // MARK: - Admin: delete, behind a confirmation

    @MainActor
    func testAdminDeletesReportAfterConfirming() async throws {
        let title = "IOS19-DEL-\(stamp)"
        addTeardownBlock { await Self.deleteTestReports(containing: "IOS19-DEL-\(self.stamp)", patientEmail: self.patientEmail) }

        // Sign in first, as every other test does, and only then arrange data:
        // the report list loads when the Reports tab opens, so it still sees it.
        signOutIfSignedIn(app)
        signInAsAdmin()

        let admin = try await UITestBackend.adminToken()
        let patient = try await UITestBackend.login(email: patientEmail)
        try await UITestBackend.createReport(patientId: patient.userId, title: title, type: "other", token: admin)

        app.staticTexts["Patients"].tap()
        openPatientReports()

        let row = reportRow(containing: title)
        XCTAssertTrue(row.waitForExistence(timeout: 15), "arranged report never appeared")
        row.tap()
        XCTAssertTrue(app.navigationBars["Report"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["edit-report"].exists, "admin should be able to edit")
        XCTAssertTrue(app.buttons["delete-report"].exists, "admin should be able to delete")

        app.buttons["delete-report"].tap()
        XCTAssertTrue(app.staticTexts["Delete this report?"].waitForExistence(timeout: 5), "no confirmation before deleting")
        XCTAssertTrue(app.staticTexts["This permanently deletes the report and its file. It can't be undone."].exists)
        snapshot("05-delete-confirm")
        confirmButton("Delete report").tap()

        // Back on the list, and the row is gone, server-side too.
        XCTAssertTrue(app.navigationBars[patientName].waitForExistence(timeout: 15), "didn't return to the patient after deleting")
        XCTAssertTrue(waitUntilGone(reportRow(containing: title), timeout: 15), "deleted report still listed")
        let remaining = try await UITestBackend.reportIds(patientId: patient.userId, titleContaining: title, token: admin)
        XCTAssertTrue(remaining.isEmpty, "report still exists on the server after delete")
    }

    // MARK: - InBody: the shared editable value list

    @MainActor
    func testInBodyEditUsesSharedFieldListAndSavesCorrection() throws {
        signOutIfSignedIn(app)
        signIn(app, email: "testdoc1@example.com", password: UITestBackend.seedPassword, expecting: "Patients")
        app.tabBars.buttons["Patients"].tap()
        openPatientReports()

        let inbodyRow = reportRow(containing: "InBody")
        XCTAssertTrue(inbodyRow.waitForExistence(timeout: 15), "seeded patient has no InBody report")
        inbodyRow.tap()
        XCTAssertTrue(app.navigationBars["Report"].waitForExistence(timeout: 15))

        app.buttons["edit-report"].tap()
        XCTAssertTrue(app.staticTexts["Body composition"].waitForExistence(timeout: 10), "InBody reports must show the value list")
        let weightValue = app.buttons["inbody-value-weightKg"]
        XCTAssertTrue(weightValue.exists)
        let original = weightValue.label.replacingOccurrences(of: " kg", with: "")
        let corrected = original == "76.0" ? "77.0" : "76.0"
        snapshot("06-inbody-edit")

        // Saved while the field still has focus: the value must not be lost.
        setWeight(corrected)
        app.buttons["save-report-edit"].tap()
        XCTAssertTrue(
            app.staticTexts["\(corrected) kg"].waitForExistence(timeout: 15),
            "corrected weight never shown after saving"
        )
        snapshot("07-inbody-saved")

        // Restore the seeded value.
        app.buttons["edit-report"].tap()
        XCTAssertTrue(app.buttons["inbody-value-weightKg"].waitForExistence(timeout: 10))
        setWeight(original)
        app.buttons["save-report-edit"].tap()
        XCTAssertTrue(app.staticTexts["\(original) kg"].waitForExistence(timeout: 15), "original weight not restored")
    }

    // MARK: - Patient: read-only

    @MainActor
    func testPatientSeesNoEditOrDelete() throws {
        signOutIfSignedIn(app)
        signIn(app, email: patientEmail, password: UITestBackend.seedPassword, expecting: "Home")
        app.tabBars.buttons["Reports"].tap()
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", "InBody")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "patient's InBody report never listed")
        row.tap()
        XCTAssertTrue(app.navigationBars["Report"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["edit-report"].exists, "a patient must not be able to edit reports")
        XCTAssertFalse(app.buttons["delete-report"].exists, "a patient must not be able to delete reports")
    }

    // MARK: - Helpers

    /// From a staff patient list: open the seeded patient and its Reports tab.
    private func openPatientReports() {
        let patientRow = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", patientName)).firstMatch
        XCTAssertTrue(patientRow.waitForExistence(timeout: 20), "seeded patient not in the list")
        patientRow.tap()
        XCTAssertTrue(app.navigationBars[patientName].waitForExistence(timeout: 15), "patient detail never appeared")
        app.buttons["Reports"].tap()
        XCTAssertTrue(app.buttons["create-report"].waitForExistence(timeout: 10), "staff should see the New report button")
    }

    private func signInAsAdmin() {
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20), "login screen never appeared")
        field.tap()
        field.typeText(UITestBackend.adminEmail)
        let secure = app.secureTextFields.firstMatch
        secure.tap()
        secure.typeText(UITestBackend.seedPassword)
        app.buttons["Sign in"].tap()
        dismissNotificationRationaleIfPresent(app)
        XCTAssertTrue(app.navigationBars["Admin"].waitForExistence(timeout: 30), "admin sign-in never reached the Admin root")
    }

    private func setWeight(_ value: String) {
        app.buttons["inbody-value-weightKg"].tap()
        let field = app.textFields["inbody-field-weightKg"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8))
        field.typeText(value)
    }

    /// Report rows are one merged button whose label includes the title.
    private func reportRow(containing title: String) -> XCUIElement {
        app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", title)).firstMatch
    }

    /// Titles may be upper-cased by the theme, so match case-insensitively.
    private func text(containing fragment: String) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", fragment)).firstMatch
    }

    /// The dialog's button, not the toolbar button that shares its label.
    private func confirmButton(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", label, "delete-report")).firstMatch
    }

    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !element.exists { return true }
            usleep(200_000)
        }
        return !element.exists
    }

    private static func deleteTestReports(containing fragment: String, patientEmail: String) async {
        guard let admin = try? await UITestBackend.adminToken(),
              let patient = try? await UITestBackend.login(email: patientEmail),
              let ids = try? await UITestBackend.reportIds(patientId: patient.userId, titleContaining: fragment, token: admin)
        else { return }
        for id in ids { try? await UITestBackend.deleteReport(id: id, token: admin) }
    }
}
