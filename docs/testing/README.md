# Poshan for Life: test plan

This folder holds the test plan for the four Poshan for Life applications.
Each plan says what is tested today, what is missing, which tools to use,
and which test cases to write, in priority order.

| App | Plan | Tested today (2026-11-28) |
|---|---|---|
| Backend API (Spring Boot) | [backend.md](backend.md) | 191 unit tests across 21 service classes; no HTTP, security or database tests |
| Web portal (Angular) | [frontend.md](frontend.md) | None |
| Android app (Kotlin, Compose) | [android.md](android.md) | 5 unit tests, 3 device tests |
| iOS app (SwiftUI) | [ios.md](ios.md) | 23 UI tests (need a running backend); no unit tests |

## The two most important gaps

1. **No tests run before a deploy.** `backend/Dockerfile` builds with
   `-DskipTests`, and the frontend workflows only run `ng build`. Code
   reaches AWS without a single test passing. Fixing this comes first,
   because every test written afterwards is wasted if nothing runs it.
2. **Role permissions are untested.** There is no `@PreAuthorize`; each
   service method checks the caller's role by hand
   (e.g. `if (caller.role() != Role.ADMIN)`). One forgotten check exposes
   one patient's health data to another. This is a health app, so these
   tests are the top priority after CI.

## Priorities

Every test case in the plans has a priority:

| Priority | Meaning | Target |
|---|---|---|
| **P0** | Security, data privacy, money, sign-in, or a bug that has already happened once | Before the next production release |
| **P1** | Core user journeys and business rules | Within the next two sprints |
| **P2** | Edge cases, visual states, nice-to-have | Ongoing |

## Delivery phases

| Phase | Work | Plans |
|---|---|---|
| 1 | Run existing tests in CI; block deploys on failure | All, "CI" sections |
| 2 | Backend role-permission matrix and HTTP contract tests | backend.md §4–5 |
| 3 | Backend database tests against real Postgres (Testcontainers) | backend.md §6 |
| 4 | Android ViewModel and repository unit tests | android.md §4–5 |
| 5 | Frontend core tests (guards, interceptor, auth, API service) | frontend.md §4 |
| 6 | iOS unit test target for networking and data | ios.md §4 |
| 7 | Feature-level tests for every app, then end-to-end smoke tests | All, remaining sections |

## Shared test data

All UI and end-to-end tests should use one known data set, so screens are
never empty and results are repeatable.

- Create a `DevDataSeeder` (backend, `local` and `dev` profiles only) that
  creates, with fictional names:
  - one ADMIN, two PRACTITIONERs, three PATIENTs, two LEADs;
  - one patient with 12 weekly health records, an InBody report,
    two programmes, one booked appointment and one unpaid invoice;
  - one patient with no data at all (empty-state screens);
  - one patient linked to the *other* practitioner (permission tests).
- Store passwords for these accounts in CI secrets, not in the repo.
- Today the accounts exist only by hand (`testpatient1`, `testdoc1`, …) and
  differ between the local DB and the AWS dev DB. The seeder replaces that.

## Rules for every app

- A bug fix comes with a test that fails before the fix.
- New endpoint, screen or ViewModel: tests are part of the same pull request.
- Tests never call the real AWS dev environment, Supabase, Firebase or
  Anthropic. Use fakes, stubs, or Testcontainers.
- No sleeping in tests to wait for something; wait on a condition.
- Coverage targets (measured, not enforced until Phase 7): backend services
  80% lines, Android ViewModels 70%, frontend core 80%, iOS Core 70%.
