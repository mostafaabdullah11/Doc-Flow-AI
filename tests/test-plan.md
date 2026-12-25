# Phase 6 — Test plan

The goal is to verify the [approved workflows](../docs/01-proposal.md) and [integrity rules](../docs/03-data-dictionary.md) through both PostgreSQL and the FastAPI application. All inputs are synthetic. See the [execution results](test-results.md) for observed outcomes.

## Run the suite

From the project root in PowerShell, use the backend virtual environment with the [runtime dependencies](../backend/requirements.txt) installed. PostgreSQL 18 tools `initdb` and `pg_ctl` must be on PATH. Use an account that can start a local PostgreSQL process.

```powershell
.\backend\.venv\Scripts\python.exe -u .\tests\run_tests.py
```

The [runner](run_tests.py) uses the [demo launcher](../backend/run.py) to start a private, password-protected cluster on a free loopback port. It loads the schema and seed data, generates sample files and passes temporary credentials directly to the tests. It sets its own database and upload paths inside the test process. The API uses a second loopback port. No frontend build or additional test packages are required.

Run the entire suite once per fresh instance. The checks stop at the first unexpected result. A successful run exits with code 0 and prints the final Phase 6 pass message. The launcher stops the temporary database and removes its files on normal exit or a handled test failure.

## 6.1 Invalid input and integrity

[04_integrity_tests.sql](../database/04_integrity_tests.sql) can also run separately in a fresh session on a disposable copy of the original Phase 3 dataset. It depends on known seed IDs. Each negative case must fail with the expected SQLSTATE and either the intended constraint name or a distinguishing part of the trigger message. A different failure or an accepted invalid write fails the script.

| IDs | What changes | Expected behavior |
|---|---|---|
| K01–K08 | Invalid FK, duplicate association or line, reused email, null description, referenced company deletion | Reject through the relevant reference, key, nullability or deletion rule. |
| V01–V13 | Zero or negative quantities, negative prices or tax, non-finite totals, bad currency, invalid scores, self-comparison, bad role, invalid line number, blank description | Reject invalid domains and self-comparisons. |
| C01–C11 | Missing administrator, transfer, missing or used supplier associations, shared profile changes, cross-company flags and ineligible matches | Preserve company membership and supplier eligibility. |
| D01–D10 | Missing or conflicting subtype, moved ownership, changed type, incomplete submission, edits after submission, direct final status | Require exactly one matching subtype and preserve the state transitions. |
| R01–R12 | Wrong reviewer, self-review, blocked or duplicate approvals, second decisions, rewritten decisions and late flags | A valid reviewer must make a single eligible final decision. |
| P01–P04 | Score endpoints, a fractional free item, valid submission, rejection with an open finding and approval after dismissal | Allow valid boundary cases and keep final status and decision consistent. |

Each failed statement rolls back inside its own exception block. The script forces deferred constraints before declaring a case successful and rolls back the positive controls at the end. The runner rechecks approval and line counts, a draft status and a pending flag.

## 6.2 Conflicting actions

The HTTP checks repeat edits, resolutions, match outcomes, duplicate outcomes and final decisions. Once the current state disallows the requested change, expect HTTP 409.

For each concurrency test, connection A holds a transaction open while B attempts a competing change. An observer checks `pg_blocking_pids` to confirm that B is waiting for A before A commits. Each test checks the losing transaction's SQLSTATE and reads the final state. A timeout, missing overlap or unexpected winner fails the run.

| ID | First action | Conflicting action | Required final state |
|---|---|---|---|
| T01 | Reviewer 2 approves document 4 | Reviewer 3 rejects it | One approval by reviewer 2 and an approved document. |
| T02 | Record a blocking issue on document 9 | Approve document 9 | Issue retained, document still in review, no decision. |
| T03 | Approve document 10 | Flag document 10 as a suspected copy | Approval retained and no late flag. |
| T04 | Deactivate administrator 5 | Deactivate the other active administrator in company 2 | Administrator 7 remains active. |

## 6.3 Role and company access

The runner sends HTTP requests to the running API with separate cookies. It uses the three seed roles, an anonymous client and two accounts at a newly registered company. It checks actual responses and selected database records.

| ID | Checks and expected results |
|---|---|
| A01 | Require a session for protected reads and the application header for writes. Reject incorrect credentials. Confirm all three role identities and HTTP-only, same-site cookies. |
| A02 | Restrict employee and supplier administration to admins, uploads and draft editing to uploaders, and decisions to reviewers. Deny another company's records and another uploader's files. |
| A03 | Roll back failed registration. Verify password hashes and profile output. Check supplier link privacy, shared profile protection, deactivation and invalidation of old sessions. |
| A04 | Limit all seven reports to admins. Check company filters, drill-down IDs, invalid filters and a company without documents. |
| A05 | Reject invalid source files, malformed amounts, missing fields and supplier mismatches. Retain the prior draft after failed edits. Verify uploaded PDF bytes and extraction history. |
| A06 | Retain a printed discrepancy and block approval. Reject invalid resolution actions. Allow an explicit resolution, prevent conflicting match decisions and retain the final rejection comment. |
| A07 | Confirm or dismiss duplicate flags, block unresolved or confirmed copies, forbid a former uploader from self-reviewing, allow an independent decision and invalidate a logged-out session. |

Expected HTTP outcomes include 401 for absent or invalid sessions, 403 for forbidden actions, 404 for records outside the caller's scope, 409 for state conflicts and 422 for invalid input. The runner checks the specific expected response for each request.
