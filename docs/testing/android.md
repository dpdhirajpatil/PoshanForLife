# Android app test plan

Kotlin, Jetpack Compose, Hilt, Retrofit + kotlinx.serialization, Room.
Four roles: Patient, Practitioner (PRACTITIONER), Admin, Lead.
39 ViewModels, 14 repositories.

## 1. Today

- Unit: `TokenAuthenticatorTest` (5 tests).
- Instrumented: `SelfSignupTest` (3 tests: email sign-up, phone OTP sign-up
  then login, existing-patient login), runnable against AWS dev with
  `-PtestBuildType=staging`.
- Dependencies: only `junit`, `androidx.junit`, `espresso`, `compose ui-test`.
- Not run in CI.

## 2. Tools

| Need | Tool (add to `libs.versions.toml`) |
|---|---|
| Coroutines and `StateFlow` | `kotlinx-coroutines-test`, Turbine |
| Fakes and mocks | Hand-written fake repositories (preferred); MockK where a fake is too much |
| Assertions | Truth or AssertJ |
| HTTP | OkHttp `MockWebServer` |
| Room | In-memory Room database (`Room.inMemoryDatabaseBuilder`), Robolectric or device |
| Compose UI | `ui-test-junit4` (present), `createComposeRule` |
| Hilt in device tests | `hilt-android-testing`, `HiltTestRunner` |
| Screenshot tests (later) | Roborazzi or Paparazzi |
| Coverage | Kover |

Build note: Gradle must run with `JAVA_HOME` set to JDK 21 (default JDK 25
fails with an unhelpful error). Set this in CI with `actions/setup-java`.

## 3. CI (Phase 1)

- [ ] New workflow `android-ci.yml` on PRs: JDK 21, `./gradlew testDebugUnitTest lintDebug`.
- [ ] `google-services.json` is gitignored: write it from a CI secret, or
      add a placeholder file for test builds.
- [ ] Phase 7: run device tests on an emulator
      (`reactivecircus/android-emulator-runner`) against `MockWebServer`,
      never against AWS dev.

## 4. Network layer (Phase 4, all P0)

| # | Case |
|---|---|
| N1 | `safeApiCall`: success envelope → `Result.Success(data)` |
| N2 | Error envelope → `Result.Error` using the body's `code` (e.g. `AUTH_REQUIRED`), falling back to `HTTP_<status>` |
| N3 | Network failure, timeout, non-JSON body → `Result.Error` with a friendly message, no crash |
| N4 | `AuthInterceptor` adds the bearer token; skips auth endpoints |
| N5 | `TokenAuthenticator` (extend existing): concurrent 401s refresh once; refresh failure signs out; no infinite retry |
| N6 | DTO decoding with `MockWebServer` JSON fixtures copied from real backend responses, one per DTO |
| N7 | Optional fields: `email` may be null (phone-only accounts); a missing optional field never crashes decoding |

## 5. Repositories (Phase 4, P1)

`MockWebServer` + real Retrofit, or fake APIs. For each `*RepositoryImpl`:

- [ ] Correct path, method, query and body.
- [ ] Maps DTOs to domain models.
- [ ] Error cases surface as `Result.Error`.

Specific cases:

- [ ] `ProductRepositoryImpl.uploadImage` and
      `CatalogueRepositoryImpl.uploadCoverImage` send the real MIME type,
      never `image/*` (regression: every upload used to fail with 422).
- [ ] `HealthRecordRepository` returns the newest record as `.last`.
- [ ] Unpaid invoices are fetched with `status=sent` (there is no `pending`).
- [ ] `HealthTrackingRepository` (Room, local-first): water, nutrition, sleep
      and weight saved offline; weight later synced; daily totals reset at
      midnight.
- [ ] `MedicationReminderRepository`: create, edit, delete; alarms scheduled
      and cancelled.

## 6. ViewModels (Phase 4–7)

Pattern: fake repository → ViewModel → assert `uiState` sequence with
Turbine (`Loading` → `Success`/`Empty`/`Error`), plus one-off events.

### P0
| ViewModel | Cases |
|---|---|
| Auth | Validation; wrong password and `AUTH_REQUIRED` both show "Invalid email or password" (regression); routes by role; loading state |
| PhoneAuth | Request code; unknown number → offer sign-up; 6-digit entry; wrong code shows backend message and clears boxes; expired code; resend cooldown; ADD_PHONE keeps the session |
| AppNavGraph | Start destination by role; signed-out → login; deep-link routing for each notification type, including `practitioner/patients/{id}` |
| Profile / Lead profile | Sign out clears tokens and returns to login |

### P1
| ViewModel | Cases |
|---|---|
| Dashboard | InBody card, active programme, reminders; empty states; error with retry |
| Track, Goals | Quick-add water updates total immediately; goals saved; weight logged |
| ReportsList, ReportDetail | List; detail groups; trend charts with 30/90/180/All windows; not-enough-data state |
| ReportUpload, CreateReport, EditReport | File pick; parsed values review; edit a field and save sends the edited value |
| Programmes, ProgrammeDetail | Active filter done on the client; progress maths; challenge check-in |
| Appointments, Schedule, RequestConsultation | Slots; book; cancel; practitioner completes; video join window |
| Badges | Earned and locked; **empty list shows the empty message** (regression: blank screen) |
| Notifications, NotificationPermission | List, mark read; permission rationale shown once |
| PatientManagement, AssignService, ConvertToPatient | Practitioner's patient list and search; assign programme; convert lead |
| Leads, LeadHome | Stage change; activity; follow-up; streak check-in once per day |
| Catalogue, CatalogueItemForm | Browse; admin create/edit/delete; validation (e.g. `durationWeeks` required for programmes) |
| Products, ProductDetail, ProductForm, SegmentManagement | Published-only for non-admins; form validation; image upload |
| Orders, Documents, CreateEstimate, Transactions | Status changes; totals; estimate to invoice |

### P2
| ViewModel | Cases |
|---|---|
| Appearance | Light/Dark/System saved and applied |
| Reminder | Time picker; repeat rules |
| VideoCall | Pre-call checks; leave call |

## 7. Compose UI tests (Phase 7)

`createComposeRule` with fake ViewModel state, no network.

| # | Case | Priority |
|---|---|---|
| U1 | Bottom navigation per role: Patient (Home, Track, Programmes, Reports, Profile, More), Practitioner (4 + More), Lead (5 tabs); Admin uses a drawer | P0 |
| U2 | Admin and practitioner have a sign-out action (gap: missing today) | P0 |
| U3 | Tab screens never draw a second top bar (regression from `ScheduleScreen`) | P1 |
| U4 | Inline-edit numeric fields commit on focus change, not only on keyboard close | P1 |
| U5 | Empty, loading and error states render for every list screen | P1 |
| U6 | Dark mode: no near-black fallback colours (screenshot test) | P2 |
| U7 | Text scales to 200% without clipping on login and dashboard | P2 |

## 8. Device tests (Phase 7)

Hilt test runner, `MockWebServer` for the backend.

| # | Journey | Priority |
|---|---|---|
| I1 | Existing `SelfSignupTest`: point at `MockWebServer` by default; keep the staging option for manual runs | P0 |
| I2 | Patient: login → dashboard → report detail → charts → sign out | P0 |
| I3 | Practitioner: login → patients → patient detail → assign programme | P1 |
| I4 | Push notification tap opens the right screen (`DeepLinkEvents`) | P1 |
| I5 | Health Connect permission denied → steps card shows "Not connected" | P2 |

## 9. Done when

- [ ] Unit tests run on every PR.
- [ ] §4 complete; every repository has a test.
- [ ] Every P0 and P1 ViewModel has a test; ViewModel coverage ≥ 70%.
- [ ] I1–I2 run on an emulator in CI.
