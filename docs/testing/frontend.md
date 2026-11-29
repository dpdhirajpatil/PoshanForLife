# Web portal test plan

Angular 18 (standalone components), Angular Material, Chart.js.
Admin and practitioner portal. 58 components, 20 services, 3 guards, 1 interceptor.

## 1. Today

- **No tests.** Zero `*.spec.ts` files.
- Karma + Jasmine are installed and `npm test` runs `ng test`, but there is
  nothing to run.
- No end-to-end setup.
- CI (`frontend-deploy-*.yml`) only builds.

## 2. Tools

| Need | Tool |
|---|---|
| Unit and component tests | Jasmine + Karma (already installed), `ChromeHeadless` in CI |
| HTTP | `provideHttpClientTesting()` + `HttpTestingController` |
| Component tests | `TestBed` with standalone imports; Angular CDK component harnesses for Material |
| End-to-end | Playwright (add `@playwright/test`), against the backend + `DevDataSeeder` |
| Coverage | `karma-coverage` (already installed) |

Optional later: move to Jest or Vitest for speed. Not needed to start.

## 3. CI (Phase 1)

- [ ] Add a `karma.conf.js` `ChromeHeadlessCI` launcher (`--no-sandbox`).
- [ ] Add a `test` job: `npm ci && npx ng test --watch=false --browsers=ChromeHeadlessCI --code-coverage`.
- [ ] Make the deploy job `needs: test`; run the test job on PRs too.

## 4. Core (Phase 5, all P0 unless marked)

### `auth.interceptor.ts`
- [ ] Adds `Authorization: Bearer <token>` to API requests.
- [ ] Does not add it to `/auth/login`, `/auth/refresh`, `/auth/logout`.
- [ ] On 401: refreshes once, then retries the original request with the new token.
- [ ] Refresh also fails with 401 → signs out and routes to `/login`.
- [ ] 401 from an auth endpoint → no refresh attempt (no loop).
- [ ] Three requests fail with 401 at the same time → exactly **one**
      refresh call (`refreshInFlight$` + `shareReplay`), all three retried.
- [ ] Non-401 errors (403, 422, 500) pass through untouched.

### `auth.service.ts`
- [ ] Login stores tokens and user; exposes role.
- [ ] Logout clears storage and calls `/auth/logout`.
- [ ] Session restored from storage on reload; expired token triggers refresh.
- [ ] `refreshInFlight$` is reset after success **and** after failure.

### Guards
- [ ] `auth.guard`: signed out → `/login` (with return URL); signed in → allowed.
- [ ] `admin-only.guard`: ADMIN allowed; PRACTITIONER → `/forbidden`.
- [ ] `admin-or-practitioner.guard`: ADMIN and PRACTITIONER allowed; PATIENT and LEAD →
      `/forbidden` (they must use the mobile app).

### `api.service.ts`
- [ ] Unwraps `{ success, data, meta }`.
- [ ] Maps error envelopes to a typed error with `code` and field `details`.
- [ ] Network failure and non-JSON responses give a friendly error.

### Other core services (P1)
- [ ] `toast.service`, `theme.service` (light/dark persisted),
      `app-state.service`, `notification.service` (polling, mark read).

### Routing (P1)
- [ ] `/users` and `/badges` are behind `admin-only.guard`.
- [ ] Unknown routes redirect to `/dashboard`.
- [ ] `/invoices/:transactionId` loads without the shell layout.

## 5. Feature services (Phase 7, P1)

For each of the 14 feature services (`patients`, `health-records`,
`patient-programmes`, `assignments`, `products`, `appointments`, `leads`,
`dashboard`, `transactions`, `users`, `orders`, `catalogue`, `badges`,
`reports`), with `HttpTestingController`:

- [ ] Correct URL, method, query params and body for every method.
- [ ] Optional filters left out of the query when empty.
- [ ] Response mapped to the model (dates parsed, enums mapped).

## 6. Components (Phase 7)

Test behaviour, not markup. Mock the feature service.

| Feature | Cases | Priority |
|---|---|---|
| Login | Validation messages; wrong password shows "Invalid email or password" (never says which field); loading state; redirect after login | P0 |
| Dashboard | KPI cards show stats; charts get the right series; empty and error states | P1 |
| Patients list | Search debounced; filters; pagination; practitioner sees only linked patients | P1 |
| Patient detail | Tabs load records, reports, programmes; edit form validation; delete confirm (admin only) | P1 |
| Reports | Upload: file type and size checks, progress, parsed values review, edit and save | P1 |
| Appointments | Calendar or list; create with slot picker; cancel and complete actions by role | P1 |
| Leads | Stage change; add activity; schedule follow-up; convert to patient | P1 |
| Orders, transactions | Status changes; invoice totals and amount in words; PDF download | P1 |
| Catalogue, products | Create/edit forms; image upload sends the real MIME type; status dropdown; practitioner read-only | P1 |
| Users (admin) | Create, deactivate, reset password, assign patients | P1 |
| Badges (admin) | Create and edit criteria | P2 |
| Settings | Notification preferences saved; theme switch | P2 |
| Errors | 403 page, 404 redirect, offline banner | P2 |

## 7. End-to-end (Phase 7)

Playwright, Chromium, against a local backend with the seeded data.

| # | Journey | Priority |
|---|---|---|
| E1 | Admin signs in → dashboard shows numbers → signs out | P0 |
| E2 | Practitioner signs in → sees only linked patients → opens one → sees charts | P0 |
| E3 | Practitioner tries `/users` by URL → forbidden page | P0 |
| E4 | Access token expires mid-session → page keeps working (silent refresh) | P0 |
| E5 | Practitioner uploads an InBody report → reviews values → saves → patient detail updated | P1 |
| E6 | Admin creates invoice → marks paid → PDF downloads | P1 |
| E7 | Lead converted to patient → appears in patients list | P1 |
| E8 | Light and dark theme render with no unreadable text (screenshot compare) | P2 |

## 8. Done when

- [ ] Tests run on every PR and block deploys.
- [ ] §4 complete; coverage ≥ 80% on `core/`.
- [ ] Every feature service has a spec.
- [ ] E1–E4 run in CI.
