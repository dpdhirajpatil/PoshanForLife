# Backend API test plan

Spring Boot 3.4, Java 25, PostgreSQL, Flyway (20 migrations).
22 controllers, 31 services.

## 1. Today

- 21 test classes, 191 test methods, all **unit tests**: a service class with
  its repositories mocked (JUnit 5 + Mockito).
- No `MockMvc`, `@WebMvcTest`, `@SpringBootTest` or `@DataJpaTest` tests.
- `spring-security-test` is already a dependency but unused.
- Not run in CI: `Dockerfile` line 10 is `./mvnw -B -DskipTests package`.

### Services with tests

Auth, PhoneOtp, Jwt, User, Patient, Assignment, HealthRecord, Report,
PatientProgramme, Lead, Document (+ totals, PDF renderer, amount in words),
Order, Transaction, Notification, Dashboard, Catalogue. Also `ApiEnvelope`
and `HealthController`.

### Services with no tests

| Service | Risk |
|---|---|
| AppointmentService | Booking, slot clashes, cancel and complete rules |
| BadgeService, BadgeEvaluationService, PatientBadgeService, LeadBadgeService | Badge rules award or withhold wrongly |
| ChallengeProgressService | Progress maths, who may update |
| ProductService, ProductSegmentService | Unpublished products visible to non-admins |
| LeadStreakService | Streak resets and double check-ins |
| FcmPushService | Push sent to the wrong user, or crashes on a missing token |
| SupabaseStorageService, ReportStorageService, DocumentStorageService | File type checks, missing config |
| PdfTextExtractionService, AnthropicExtractionService | Report parsing, bad AI output |

## 2. Tools

| Need | Tool |
|---|---|
| Unit tests | JUnit 5, Mockito, AssertJ (already present) |
| HTTP layer | `@WebMvcTest` + `MockMvc` + `spring-security-test` |
| Database | Testcontainers PostgreSQL 16 (add `org.testcontainers:postgresql`, `junit-jupiter`) |
| External HTTP (Supabase, Anthropic) | WireMock |
| Full app smoke | `@SpringBootTest(webEnvironment = RANDOM_PORT)` + Testcontainers |
| Coverage | JaCoCo (add plugin, report only at first) |

Testcontainers needs Docker. CI runners have it; locally, start Docker
Desktop first (it is usually not running on the dev Mac).

## 3. CI (Phase 1)

- [ ] Remove `-DskipTests` from `backend/Dockerfile`, **or** better, add a
      `test` job to `backend-deploy-*.yml` that runs `./mvnw -B verify`
      before the image build, and make the deploy job `needs: test`.
- [ ] Upload Surefire and JaCoCo reports as workflow artifacts.
- [ ] Run the same job on every pull request to `develop` and `main`.

## 4. Role-permission tests (Phase 2, all P0)

Every role check is hand-written in a service, so test each endpoint as
each role. Write one parameterised `@WebMvcTest` per controller, using
`@WithMockUser`-style helpers or a real signed JWT from `JwtService`.

Roles: **ADMIN**, **PRACTITIONER**, **PATIENT**, **LEAD**, **anonymous**.
"Own" means the caller's own record; "linked" means a patient assigned to
the calling practitioner through `practitioner_patients`.

| Endpoint group | ADMIN | PRACTITIONER | PATIENT | LEAD | Anonymous |
|---|---|---|---|---|---|
| `POST /auth/*` | allowed | allowed | allowed | allowed | allowed |
| `GET /health` | allowed | allowed | allowed | allowed | allowed |
| `GET /patients` | all | linked only | 403 | 403 | 401 |
| `GET/PATCH /patients/{id}` | any | linked only, else 403 | own only, else 403 | 403 | 401 |
| `DELETE /patients/{id}` | allowed | 403 | 403 | 403 | 401 |
| `GET /health-records/{patientId}` | any | linked only | own only | 403 | 401 |
| `POST /health-records` | any | linked only | own only | 403 | 401 |
| `GET /reports`, `GET /reports/{id}` | any | linked only | own only | 403 | 401 |
| `POST /reports/upload`, `PATCH`, `DELETE` | allowed | linked only | 403 | 403 | 401 |
| `/patients/{id}/programmes` | any | linked only | own: read only | 403 | 401 |
| `.../programmes/{ppId}/progress` PATCH | any | linked only | own only | 403 | 401 |
| `GET /documents` | all | linked patients | own, forced to `type=invoice` | 403 | 401 |
| `POST/PATCH /documents` | allowed | check rule | 403 | 403 | 401 |
| `/appointments` | all | own schedule | own bookings | 403 | 401 |
| `/leads` | all | check rule | 403 | 403 | 401 |
| `/leads/me/*` | 403 | 403 | 403 | own only | 401 |
| `/users` list, create, delete | allowed | 403 | 403 | 403 | 401 |
| `/users/{id}` PATCH, password | any | self only | self only | self only | 401 |
| `/users/{id}/assign-patients` | allowed | 403 | 403 | 403 | 401 |
| `/catalogue/*` write | allowed | 403 (read-only) | 403 | 403 | 401 |
| `/products` read | all statuses | published only | published only | published only | 401 |
| `/products` write, segments write | allowed | 403 | 403 | 403 | 401 |
| `/badges` write | allowed | 403 | 403 | 403 | 401 |
| `/dashboard/stats` | allowed | own scope | 403 | 403 | 401 |
| `/orders`, `/transactions` | all | check rule | own only | 403 | 401 |

"check rule" means: read the service first and write down the intended
rule in the test name. If the code and the intended rule disagree, raise it
before writing the test.

Extra P0 cases:

- [ ] PRACTITIONER A asks for a patient linked only to PRACTITIONER B → 403 on every
      patient-scoped endpoint (records, reports, programmes, documents).
- [ ] PATIENT passes another patient's id in a query or body
      (`patientId=...`) → the server uses the caller's id or returns 403,
      never the other patient's data.
- [ ] Deactivated user (`is_active=false`) with a still-valid token → 401/403.
- [ ] Expired, tampered, wrong-algorithm and missing tokens → 401 with the
      `AUTH_REQUIRED` envelope.
- [ ] Refresh token reuse after rotation → rejected; old token revoked.
- [ ] `RestAccessDeniedHandler` returns the standard error envelope on 403.

## 5. HTTP contract tests (Phase 2)

One `@WebMvcTest` class per controller, service mocked.

| # | Case | Priority |
|---|---|---|
| H1 | Every success response is `{ success: true, data, meta? }` | P0 |
| H2 | Every error is `{ success: false, error, code, details? }`; `details` is a field→message map for validation errors | P0 |
| H3 | Missing or invalid body fields → 422 `VALIDATION_ERROR` with field names | P1 |
| H4 | Bad enum values → 422 listing allowed values (e.g. document status must be `draft`, `sent`, `paid`; `pending` is rejected) | P1 |
| H5 | Unknown id → 404 envelope, not 500 | P1 |
| H6 | Pagination params (`page`, `size`) and `meta` totals | P1 |
| H7 | Rate limit: `/auth/login`, `/auth/otp/*`, `/reports/upload` return 429 after the limit, with the envelope | P0 |
| H8 | CORS preflight allowed for the portal origin only | P1 |
| H9 | `GET /documents/{id}/pdf` returns `application/pdf` | P2 |
| H10 | OpenAPI document at `/v3/api-docs` loads | P2 |

## 6. Database tests (Phase 3)

`@DataJpaTest` with Testcontainers Postgres, Flyway enabled. Never H2:
several past bugs are Postgres-specific.

| # | Case | Priority |
|---|---|---|
| D1 | All 20 Flyway migrations apply to an empty database | P0 |
| D2 | Hibernate `validate` passes against the migrated schema | P0 |
| D3 | Every search query with an optional text filter works when the filter is absent. Regression: `:param is null` inside `lower()`/`concat()` fails on Postgres; the code passes `''` instead | P0 |
| D4 | Enum columns store the Java enum name (`MALE`, not `male`); a lowercase value must not 500 `/health-records` | P1 |
| D5 | `reports.parsed_data` with an unknown key does not 500 `GET /reports` (`UnrecognizedPropertyException`); decide: ignore or reject at write time | P1 |
| D6 | `health-records` with `limit=N` returns the newest N, in ascending date order (newest last) | P1 |
| D7 | Practitioner-patient link queries return only linked patients | P0 |
| D8 | Invoice and estimate number counters never repeat under concurrent creation | P0 |
| D9 | Cascade and soft-delete rules: deleting a patient removes or keeps records as intended | P1 |

## 7. Service unit tests to add (Phase 7)

### AppointmentService (P1)
- [ ] Book a free slot → saved, notification queued.
- [ ] Book a slot already taken → conflict error.
- [ ] Book in the past or outside working hours → rejected.
- [ ] `available-slots` excludes booked and past slots.
- [ ] Patient cancels own booking; cannot cancel another's.
- [ ] Practitioner completes an appointment; patient cannot.
- [ ] Video appointment has a join window; join refused outside it.

### Badges (P1)
- [ ] Each `criteriaType` awards the badge exactly when the threshold is met.
- [ ] Badge never awarded twice.
- [ ] Inactive badges never awarded.
- [ ] Lead badges evaluated from streak data.

### ChallengeProgressService (P1)
- [ ] Progress percentage maths, including 0 and over 100%.
- [ ] Check-in twice on one day counts once.

### Products and segments (P1)
- [ ] Non-admin cannot see draft or archived products (list and by id).
- [ ] Image upload accepts only `image/jpeg`, `image/png`, `image/webp`,
      `image/gif`; `image/*` is rejected with a clear message (regression).
- [ ] Deleting a segment with products in it: blocked or reassigned, as intended.

### LeadStreakService (P1)
- [ ] Consecutive days increase the streak; a missed day resets it.
- [ ] Time zone: check-in near midnight IST counts for the right day.

### Storage and extraction (P1)
- [ ] Missing Supabase config → clear "storage is not configured" error, not a 500.
- [ ] WireMock Supabase: upload success, 4xx, 5xx, timeout.
- [ ] PDF text extraction on a sample InBody PDF returns the expected text.
- [ ] Anthropic extraction (WireMock): valid JSON mapped to all 20
      `InBodyData` fields; malformed JSON, missing fields and timeouts handled.
- [ ] Field name mismatch: `bodyFatPercent` (report) vs `bodyFatPct`
      (health record) mapped correctly.

### FcmPushService (P2)
- [ ] No FCM token → skipped, no exception.
- [ ] Firebase disabled (no credentials) → no-op.
- [ ] Notification preferences respected (e.g. `inbodyReport: false`).

### Existing services: gaps to fill (P1)
- [ ] AuthService: phone-only accounts have `email = null` everywhere.
- [ ] PhoneOtpService: expiry (10 min), max attempts, resend cooldown,
      the fixed dev code works only in `local`/`dev` profiles.
- [ ] DocumentService: `patientId` override and forced `type=invoice` for
      PATIENT callers.
- [ ] PatientProgrammeService: `status`/`limit` params are ignored today;
      either support them or document that they are ignored.

## 8. End-to-end smoke (Phase 7)

One `@SpringBootTest(RANDOM_PORT)` class with Testcontainers and the
`DevDataSeeder`:

1. Admin signs in, creates a practitioner and a patient, links them.
2. Practitioner uploads a report for the patient (storage via WireMock).
3. Patient signs in, sees the report and health records.
4. Practitioner creates an invoice; patient sees it as `sent`; admin marks it `paid`.
5. Lead self-signs up by phone OTP, requests a consultation, is converted to
   a patient.

## 9. Done when

- [ ] Tests run on every PR and block deploys.
- [ ] Every row of the §4 permission matrix has a test.
- [ ] Every controller has a contract test class.
- [ ] D1–D9 pass on Testcontainers.
- [ ] Every service has a test class; line coverage ≥ 80% on `service/`.
