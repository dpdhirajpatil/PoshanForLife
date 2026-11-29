# CLAUDE.md

Guidance for Claude Code (and any AI assistant) working in this repo.
Part 1 is how to work; Part 2 is the project rules that aren't obvious from the code.

---

## Part 1 — Working principles

Adapted from [andrej-karpathy-skills](https://github.com/multica-ai/andrej-karpathy-skills)
(MIT), derived from Andrej Karpathy's observations on LLM coding pitfalls.

**Tradeoff:** these bias toward caution over speed. For trivial tasks, use judgment.

### 1. Think before coding
**Don't assume. Don't hide confusion. Surface tradeoffs.**
- State your assumptions explicitly. If uncertain, ask.
- If multiple interpretations exist, present them — don't pick silently.
- If a simpler approach exists, say so. Push back when warranted.
- If something is unclear, stop. Name what's confusing. Ask.

*In this repo:* numbered prompts (IOS-XX, AN-XX, backend/portal prompts) are
specs — implement them directly. Ask only when the spec is genuinely ambiguous
or contradicts the existing code or backend contract; say which.

### 2. Simplicity first
**Minimum code that solves the problem. Nothing speculative.**
- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" or "configurability" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Would a senior engineer call it overcomplicated? If yes, simplify.

### 3. Surgical changes
**Touch only what you must. Clean up only your own mess.**
- Don't "improve" adjacent code, comments, or formatting.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently.
- Notice unrelated dead code? Mention it — don't delete it.
- Remove imports/variables/functions that *your* change made unused; leave
  pre-existing dead code alone unless asked.

The test: every changed line traces directly to the request.

### 4. Goal-driven execution
**Define success criteria. Loop until verified.**
- "Add validation" → write tests for invalid inputs, then make them pass.
- "Fix the bug" → write a test that reproduces it, then make it pass.
- "Refactor X" → tests pass before and after.

For multi-step work, state a brief plan: `step → verify: check`.

*In this repo, "verified" means a real run:* backend `./mvnw test`; Android
Gradle tests (JDK 21, see below); iOS the relevant XCUITest suites on the
Simulator. A mobile feature isn't done until its UI test passes.

---

## Part 2 — Poshan for Life project rules

### Layout
`backend/` Spring Boot 3 (Maven, Flyway, UUID PKs) · `frontend/` Angular staff
portal · `android/` Kotlin/Compose app · `ios/` SwiftUI app (XcodeGen) ·
`.iac/` Terraform for AWS · `docs/` (incl. `docs/architecture`). Conventions:
root `README.md`.

### API contract — must not drift
- Success: `{ "success": true, "data": …, "meta"?: {total, page, limit} }` (meta only on lists).
- Error: `{ "success": false, "error": "…", "code": "…", "details"?: … }`.
- The envelope and the error-code list match the original Next.js contract;
  every client (portal, Android, iOS) depends on them.
- Roles: `ADMIN`, `PRACTITIONER`, `PATIENT`, `LEAD`. "Doctor" was renamed to
  "Practitioner" everywhere in V21; only migrations V1–V20 and the legacy-JWT
  shim in `JwtService` still say DOCTOR. Never reintroduce "doctor".

### Backend
- JPQL search params are never null Strings: inside `lower()`/`concat()` a null
  binds as bytea on Postgres and fails. Services pass `""` and queries use
  `(:search = '' or …)`. Null enum params are fine.
- JDK 25 with `mockito.version` / `byte-buddy.version` pinned in `pom.xml`.
  Never add byte-buddy as a test-scoped dependency — it overrides Hibernate's
  compile-scope copy and breaks the app at runtime.
- Local DB is `poshan_api`. Never touch the legacy `poshan` (Prisma) database.

### Android
- Run Gradle with `JAVA_HOME` set to JDK 21; the default JDK 25 fails opaquely.
- `assembleStaging` builds against the AWS dev backend (debug-signed).

### iOS
- Every `xcodebuild` / `xcrun simctl` call needs
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- After adding/removing files, run `xcodegen generate` in `ios/`.
- Schemes: `PoshanForLife` (Debug → local backend) and `PoshanForLife-Staging`
  (→ `https://dev.api.poshanforlife.com`).
- Themes mirror Android's palette; no pure black in any dark mode.

### Testing
- local/dev backends accept the fixed OTP `000000`. Never run OTP tests against prod.
- iOS UI tests arrange and clean up server state through `UITestBackend`; clean up what a test creates.

### Git
- Work on `develop`. Commit only when asked.
- After approval: fast-forward `main`, `UAT`, `feature/infra-hardening`,
  `feature/ios-17-orders` to `develop` and push.
- **Never push `qa` or `prod`** — pushing them triggers deploys.

### Infra
- Start/stop/status AWS environments with `~/.local/bin/poshan <action> <env>`
  (dev costs money while running; confirm before start/stop).
- Any infra/architecture change also updates `docs/architecture` and the
  published architecture diagrams; draw pending work as pending.
