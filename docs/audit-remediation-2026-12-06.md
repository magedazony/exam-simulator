# Audit remediation report (audit of 6 December 2026, base commit 1ac2793)

Branch `fix/audit-remediation`. Environment for every test below: Linux sandbox, Node v22.23.4,
PostgreSQL 16 (throwaway instance from `scripts/pg-temp.sh`, a fresh one per suite), headless
Chrome for browser suites. Nothing here touched Render, Neon, secrets, domains or the default branch.

| ID | Item | Files | Root cause / finding | Change | Test command | Raw result | Status |
|---|---|---|---|---|---|---|---|
| P0-1 | Render deployed SHA and live settings | — | Needs the Render dashboard; the live site is not reachable from the work environment. | None | — | — | BLOCKED (owner) |
| P0-2 | Migration 031 on staging/production | DEPLOY.md | Needs database access. Query to run: `SELECT name FROM schema_migrations ORDER BY name DESC LIMIT 3;` | Documented | — | — | BLOCKED (owner) |
| P0-3 | `/billing/restore` abuse | db/migrations/032_billing_hardening.sql, packages/api/src/app.ts, api-store.ts, billing*.ts, api/openapi.yaml | **Confirmed vulnerability**: `restore_purchase()` created an entitlement from any client-supplied `transactionId` + known `productId`, without asking the store. | Function dropped; `/billing/restore` now runs the same store verification as `/billing/purchases` (platform, productId, purchaseToken). A transaction id alone returns 422. | `cd packages/api && npm test` | api 99/99 pass; test "grants a verified store purchase once, refuses forged, pending, wrong-product and cross-account tokens, restores only through the store, and reconciles a failed completion" | PASS (fake verifier) |
| P0-4 | Grant succeeded, acknowledge/consume failed | same | Only a log line; nothing to find the purchase later. | `store_pending_completions` records each failure with attempt count; a later successful retry marks it completed; `GET /admin/billing/pending-completions` lists open ones. No double grant (unique source + transaction). | same | asserted: attempts 1 → 2, then completed; one entitlement | PASS |
| P0-5 | Apple purchases | app.ts, billing.ts, billing-google.ts | With Google configured, an Apple purchase reached the Google verifier and failed with a server error. | Apple refused with 503 `store_billing_not_configured` unless a verifier declares Apple support. | same | asserted 503 | PASS |
| P0-6 | Store unreachable | app.ts, messages-ar.ts | Network errors became 500. | 503 `store_unavailable`, Arabic message, nothing granted. | same | asserted | PASS |
| B-1 | Pending, canceled, expired, wrong product, replay, cross-account | test/api.test.ts, test/billing-google.test.ts | Google verifier already returns null unless `purchaseState === 0`; server checks product id and transaction owner. | Tests added for each case on the HTTP route. | same | pass | PASS (fake verifier; real Google sandbox not tested) |
| B-2 | Pass type | README.md | Plans are fixed-length passes; the products (one-time) API with acknowledge + consume is the matching Google API. | Documented decision. | — | — | DONE (decision) |
| B-3 | Refunds, revocations, store notifications | README.md | Not implemented. | Listed as a launch blocker for paid store sales. | — | — | NOT DONE |
| A-1 | Case-study GET has no keys | packages/api/test/journey.test.ts | — | Asserted on the real bank: no `isCorrect`, `rationale`, `correctOption*`, `explanation` in the questions. | `cd packages/api && npm test` | pass | PASS |
| A-2 | Case answers graded per type | journey.test.ts | The case route uses the same `scoreQuestion` and `feedback` as practice, which is tested for all six types. The real bank's case questions are single-choice. | — | same | pass | PASS (single on cases; six types via practice) |
| A-3 | 10 sets / 38 linked questions | journey.test.ts | — | Asserted after import: 10 published, bilingual, 2–10 questions each, 38 published members. | same | pass | PASS (test database; staging not inspected) |
| C-1 | `NEW` publicCode placeholder (107 rows) | content/pmp-question-bank-complete.xlsx | Import ignores publicCode; the server assigns codes. | Placeholder cleared; Read me explains. Test asserts 774 distinct codes after import. | same | `774/774` | PASS |
| C-2 | 31 empty `correct` cells | workbook, journey.test.ts | All 31 are ordering (14) and matching (17), whose key is the option order / match columns. | Read me explains; test asserts every single/multiple/hotspot question has a key. | same | pass | PASS |
| C-3 | Dry run of the full workbook | journey.test.ts | — | Dry run on an empty database, asserting nothing is written. | same | `{"rows":774,"valid":774,"invalid":0,"duplicates":0,...}` then 774 imported and published | PASS (test database, not staging) |
| C-4 | 633 AI-assisted rows need human review | workbook Read me, DEPLOY.md | Import offered "publish right away". | Documented safe procedure: backup, dry run, review Key changes, import without publishing, reviewers publish. No automatic approval was added. | — | — | DONE (process); review itself NOT DONE |
| C-5 | `language = en` with Arabic fields | workbook Read me | Means English is the main text; Arabic columns are translations. Arabic display is covered by browser tests. | Documented. | `cd packages/candidate-web && npm test` | 16/16 | PASS |
| D-1 | "10 unscored" claim | packages/candidate-web/index.html | The simulator scores all 180; public sources disagree on 5 vs 10 pretest items and no official PMI page was checked. | Tip now says the real exam has a small number of unscored items, points to the current PMI handbook, and states the simulator scores all 180. | same | 16/16 | PASS |
| D-2 | Blueprint 20/20 dry run on the real bank | journey.test.ts | — | Asserted 20 attempted, 20 valid. | `cd packages/api && npm test` | `{"attempted":20,"valid":20,"violations":[]}` | PASS (no per-dimension distribution printed) |
| D-3 | Official vs house rules | README.md (existing section) | Already tagged in the blueprint (`source: official/house`). Section size 20 case questions, 80/80, break clock are house settings. | — | — | — | DONE; official PMI documents NOT re-verified |
| E-1 | README / DEPLOY stale | README.md, DEPLOY.md | Said there was no real content; old counts. | Current-state table, counts, test totals, payment and mobile state, safe import, trial → production checklist. | — | — | DONE |
| E-2 | CI | .github/workflows/tests.yml | No test workflow. | Five suites on Node 22.x + PostgreSQL 16, logs kept as artifacts. | runs on push | all five jobs green: https://github.com/magedazony/exam-simulator/actions/runs/47656692013 | PASS |

Full local run on this branch:

```
exam-engine   # tests 48 # pass 48 # fail 0
exam-store    # tests 25 # pass 25 # fail 0
api           # tests 99 # pass 99 # fail 0
admin-web     # tests 17 # pass 17 # fail 0
candidate-web # tests 16 # pass 16 # fail 0
api/check_contract.py: 79 paths, 91 operations, 56 schemas, 241 references — OK
```

Still open (not in this branch): Apple verifier, Google voided purchases / real-time notifications,
web payments, near-duplicate detection, Arabic for every admin server message, Redis/cache after a
load test, accessibility and real-device testing, human review of the 633 AI-assisted questions.
