# iOS app test plan

SwiftUI, XcodeGen (`ios/project.yml`), Firebase Messaging, HealthKit.
Roles: Patient, Practitioner (PRACTITIONER), Admin, Lead. 15 ViewModels,
16 repositories, `Core/Networking` with a token refresh coordinator.

## 1. Today

- **UI tests only**: `PoshanForLifeUITests`, 19 classes, 38 tests. They
  drive the real app and attach screenshots. Covered journeys: sign-in and
  dashboard, appearance, appointments, assign service, badges, catalogue,
  documents, HealthKit sync, lead management, link phone, live session,
  orders, patient management, products, programmes, push notifications,
  report editing, report upload, self sign-up (incl. lead gamification and
  the Lead → Patient conversion). Per-feature map for IOS-18 to IOS-23: §1a.
- They need a backend on `localhost:8080` and the hand-made test accounts,
  so they cannot run in CI as they are.
- **No unit test target.** All `Core/` logic (networking, decoding, token
  refresh, storage) is tested only through the UI, if at all.
- The `PoshanForLife-Staging` scheme has no test action.

## 1a. Feature coverage: IOS-18 to IOS-23

Automated UI tests, all against the local backend (Debug) with the dev OTP
bypass `000000`. Server-side setup and cleanup go through `UITestBackend`.

| Prompt | Feature | Test (class › method) | What it proves |
|---|---|---|---|
| IOS-18 | Lead home: today's summary + health tip | `SelfSignupUITests` › `assertOnLeadHome` (every sign-up test) | "Today" summary and "Health tip" card render under the CTA; lead gets the 5-tab bar, not the patient one |
| IOS-18 | Role upgrade on resume | `SelfSignupUITests` › `testConvertedLeadBecomesPatientOnResume` | Lead converted server-side becomes a Patient on the next foreground; token re-issued (Patient-only `GET /reports` loads) |
| IOS-19 | Manual report create + edit | `ReportEditingUITests` › `testPractitionerCreatesAndEditsManualReport` | Practitioner creates a manual report, edits title/notes, changes persist |
| IOS-19 | Admin delete | `ReportEditingUITests` › `testAdminDeletesReportAfterConfirming` | Delete needs confirmation; report disappears |
| IOS-19 | InBody correction | `ReportEditingUITests` › `testInBodyEditUsesSharedFieldListAndSavesCorrection` | Edit form uses the shared InBody field list; corrected value saves |
| IOS-19 | Patient is read-only | `ReportEditingUITests` › `testPatientSeesNoEditOrDelete` | No edit/delete controls for a patient |
| IOS-20 | Assign session with price override | `AssignServiceUITests` › `testAssignSessionWithPriceOverrideShowsReceipt` | Picker → override price → receipt shows the overridden amount |
| IOS-20 | Unpublished item | `AssignServiceUITests` › `testUnpublishedItemShowsInlineErrorAndReturnsToPicker` | Item unpublished mid-flow → inline error, back to the picker |
| IOS-21 | Admin product management | `ProductsUITests` › `testAdminAddsProductInNewSegmentPublishesAndDeletes` | New segment, new product, image, publish, delete |
| IOS-21 | Patient browse | `ProductsUITests` › `testPatientBrowsesPublishedProductsReadOnly` | Only published products; no admin actions |
| IOS-21 | Practitioner + Lead browse | `ProductsUITests` › `testPractitionerAndLeadBrowseReadOnly` | Read-only for both; Lead reaches it from its Products tab |
| IOS-21 | Catalogue entry point moved | `CatalogueUITests` (3 tests) | Catalogue opens from its own "Catalogue" row; admin CRUD, practitioner read-only |
| IOS-22 | Streak chip, ring, badges, check-in | `SelfSignupUITests` › `testEmailSignupLandsOnLeadHomeAndRequestsConsultation` | 0 → 1 day streak, ring 0% → 14%, streak badge locked → earned, 30-day badge stays locked |
| IOS-22 | Conversion welcome, exactly once | `SelfSignupUITests` › `testConvertedLeadBecomesPatientOnResume` | Welcome before the Patient tabs; not shown again on a later resume or sign-in |
| IOS-23 | Link a phone from Profile | `LinkPhoneUITests` › `testLeadLinksPhoneFromProfileThenSignsInWithIt` | Wrong code stays on the code step; right code links; Profile shows the number; phone login reaches the same account |
| IOS-23 | Number owned by another account | `LinkPhoneUITests` › `testLinkingANumberOwnedByAnotherAccountIsRefused` | PHONE_CONFLICT at send: "That number belongs to another account", no code step, nothing linked |

Run just these:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild test \
  -project ios/PoshanForLife.xcodeproj -scheme PoshanForLife \
  -destination 'id=<simulator-udid>' \
  -only-testing:PoshanForLifeUITests/SelfSignupUITests \
  -only-testing:PoshanForLifeUITests/ReportEditingUITests \
  -only-testing:PoshanForLifeUITests/AssignServiceUITests \
  -only-testing:PoshanForLifeUITests/ProductsUITests \
  -only-testing:PoshanForLifeUITests/CatalogueUITests \
  -only-testing:PoshanForLifeUITests/LinkPhoneUITests
```

Not yet covered (unit level, needs the §4 test target): `ConversionWelcomeStore`
per-user flag, `PhoneAuthViewModel` link-mode error mapping, `ProductsRepository`
multipart upload request shape.

## 2. Tools

| Need | Tool |
|---|---|
| Unit tests | New `PoshanForLifeTests` target (`bundle.unit-test` in `project.yml`); XCTest or Swift Testing |
| HTTP | `URLProtocol` stub injected into `APIClient`'s `URLSession` |
| Async | `async` tests; `XCTestExpectation` for Combine publishers |
| Keychain | Protocol-wrapped `KeychainTokenStore` with an in-memory fake |
| UI tests | XCUITest (existing), plus a launch argument that points the app at a stub server |
| Stub server for UI tests | Swifter or Embassy inside the test runner, or a local WireMock |
| Coverage | Xcode code coverage (`-enableCodeCoverage YES`) |

Local note: every `xcodebuild`/`simctl` call needs
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. Pin the
simulator by UDID (there are two "iPhone 17 Pro" devices).

## 3. CI (Phase 1 and 6)

- [ ] Phase 1: workflow `ios-ci.yml` on a `macos` runner: `xcodegen generate`
      then `xcodebuild build` (catches compile breaks now).
- [ ] Phase 6: add `xcodebuild test -only-testing:PoshanForLifeTests`.
- [ ] Phase 7: run UI tests against the stub server; add a test action to
      the Staging scheme for manual runs against AWS dev.
- [ ] `GoogleService-Info.plist`: write from a CI secret or use a placeholder.

## 4. Unit tests: Core (Phase 6, all P0 unless marked)

### Networking
| # | Case |
|---|---|
| C1 | `APIResponse` decodes success envelopes with and without `meta` |
| C2 | `APIError.details` accepts **both** a string and a field→message object (regression: the backend sends an object for validation errors) |
| C3 | 401 → refresh → retry succeeds |
| C4 | Six concurrent 401s → exactly one refresh (`TokenRefreshCoordinator`); all six retried |
| C5 | Refresh fails → `sessionExpired` publishes once; tokens cleared |
| C6 | No refresh loop when `/auth/refresh` itself returns 401 |
| C7 | `Endpoint` builds paths, query items and bodies correctly; `users/me` (not `auth/me`) |
| C8 | `BaseURL`: Debug → localhost, Staging → `https://dev.api.poshanforlife.com`, Release → production (P1) |
| C9 | Non-JSON body, timeout, offline → typed error, no crash |

### Domain decoding (P1)
- [ ] One JSON fixture per model, copied from real backend responses.
- [ ] `User.email` is optional (phone-only accounts).
- [ ] Role mapping: wire `PRACTITIONER` ↔ app "Practitioner".
- [ ] `ISO8601` parses dates with and without fractional seconds and offsets.
- [ ] `CurrencyFormatter` formats INR (₹1,23,456.00 style).
- [ ] `InBodyGroup` groups the 20 report fields correctly.

### Storage (P1)
- [ ] `KeychainTokenStore`: save, read, clear; survives app reinstall
      (document this; tests should clear it in `setUp`).
- [ ] `JSONFileStore`: write, read, corrupt file recovers to empty.
- [ ] `GoalsStore`, `ThemePreferenceStore`, `SeenBadgesStore` persist values.

### Repositories (P1)
With the `URLProtocol` stub, for each of the 16 repositories:
- [ ] Correct request (path, method, query, body).
- [ ] Maps the response; surfaces errors.

Specific cases:
- [ ] Health records: the newest is `.last` (records are ascending).
- [ ] Unpaid invoices use `status=sent`; `pending` does not exist.
- [ ] Programmes: active filter applied on the client
      (the backend ignores `status` and `limit`).
- [ ] `HealthTrackingRepository`: local-first totals; only weight syncs.

### Push, HealthKit, reminders (P1)
- [ ] `DeepLinkRouter` maps each notification payload type to the right screen.
- [ ] `NotificationPermissionGate`: rationale shown once per device.
- [ ] `ReminderScheduler` schedules and cancels local notifications (fake
      `UNUserNotificationCenter` wrapper).
- [ ] `HealthKitManager`: permission denied → "Not connected"; background
      sync uploads only new samples (fake HealthKit store).

## 5. Unit tests: ViewModels (Phase 7)

Inject fake repositories; assert published state.

| ViewModel | Cases | Priority |
|---|---|---|
| Auth | Validation; wrong password message; role routing; sign out clears session | P0 |
| PhoneAuth | Request, verify, wrong code, expired code, resend, sign-up vs login | P0 |
| Dashboard | InBody card from the newest record; active programme; outstanding balance; empty states | P1 |
| Track | Quick-add updates totals; weight logging; goals | P1 |
| Reports | Window picker 30/90/180/All; "not enough readings" state; report list | P1 |
| ReportUpload | File/photo to PDF (`ImageToPDF`); upload progress; parsed values review | P1 |
| Programmes | Active vs completed; progress; challenge check-in | P1 |
| Appointments | Slots; book; cancel; practitioner completes; join window | P1 |
| PatientManagement | Search; detail tabs; assign | P1 |
| Leads, LeadHome | Stage, activity, follow-up, convert; streak once per day | P1 |
| Catalogue | Admin CRUD; practitioner read-only | P1 |
| Documents | Estimate create, status changes, invoice detail | P1 |
| Badges | Earned/locked; celebration shown once per badge | P2 |
| Notifications | List, mark read, deep link | P2 |

## 6. UI tests (Phase 7)

Keep the existing 14 classes, but make them runnable without a real backend:

- [ ] Add a launch argument (e.g. `-UITestStubServer <port>`) that overrides
      `BaseURL` in Debug builds only.
- [ ] Serve seeded JSON fixtures from the stub server.
- [ ] Clear the Keychain on launch when running UI tests (a reinstall does
      not clear it, so tests otherwise start signed in).

Add:
| # | Case | Priority |
|---|---|---|
| UI1 | Practitioner and admin can sign out | P0 |
| UI2 | Session expiry mid-use returns to login with a message | P0 |
| UI3 | Each role sees the right tabs (Patient 5 incl. More; Practitioner 4 + More; Lead 4; Admin list) | P1 |
| UI4 | Every theme (Patient, Staff, Lead) in light and dark: text readable, no pure black backgrounds | P2 |
| UI5 | Dynamic Type at the largest size on login and dashboard | P2 |

Fix in existing tests: `DashboardUITests` matches the greeting on "TEST";
read the expected name from the seeded data instead.

## 7. Done when

- [ ] Unit test target exists and runs in CI.
- [ ] §4 networking (C1–C9) complete; `Core/` coverage ≥ 70%.
- [ ] Every ViewModel has a test.
- [ ] UI tests run in CI against the stub server.
