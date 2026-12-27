> Historical PostgreSQL results only. These runs preceded the MySQL conversion and do not validate this edition. See [MySQL test plan](test-plan.md).

# Phase 6 — Test results

**Passed on 25 December 2026.** Two consecutive full runs of the [test runner](run_tests.py) completed with exit code 0 on Windows using Python 3.13.5 and PostgreSQL 18.6. Each run started from a new copy of the synthetic seed data, used a local FastAPI server and stopped both servers afterward. The [test plan](test-plan.md) contains the command, expected outcomes and case IDs.

## Results per run

| Check | Run 1 | Run 2 | Evidence |
|---|---:|---:|---|
| Invalid SQL changes | 54/54 | 54/54 | Matched SQLSTATE and a distinguishing error fragment in every case. |
| Valid SQL controls | 4/4 | 4/4 | Checked boundary values and three valid final decisions, then verified rollback. |
| HTTP response checks | 169/169 | 169/169 | Each response matched its expected status across seven API scenarios. |
| Competing transactions | 4/4 | 4/4 | Confirmed blocking, losing SQLSTATE and committed state in every case. |

The HTTP count includes setup, successful reads and expected rejections. The seven scenarios also check returned data and selected database values. The counts above measure different things and should be reported separately.

## 6.1 Invalid input and data integrity

| Cases | Observed result |
|---|---|
| K01–K08 | PostgreSQL rejected all eight key, reference and required-column violations. |
| V01–V13 | All thirteen invalid values were rejected, including a non-finite amount, out-of-range scores and a self-comparison. |
| C01–C11 | All eleven organization and supplier checks passed. Invalid transfers, links, flags and matches were refused. |
| D01–D10 | All ten document checks passed, including missing and conflicting subtypes and changes after submission. |
| R01–R12 | All twelve review checks passed, including attempts to override a closed decision. |
| P01–P04 | Scores of 0 and 100 and a fractional free item were accepted. Documents 6 and 22 reached approval and document 5 reached rejection. After rollback the original 15 decisions and 54 invoice lines remained, document 6 was a draft and the flag on document 22 was pending. |

## 6.2 Conflicting actions

The observer saw the second transaction wait for the first in each test. The following results were read after the first transaction committed.

| Case | Losing SQLSTATE | Observed final state |
|---|---|---|
| T01 | `23505` | Document 4 had exactly one decision, approval by reviewer 2. Reviewer 3's competing rejection failed. |
| T02 | `23514` | Document 9 retained its blocking issue and remained in review with no decision. |
| T03 | `23514` | Document 10 remained approved. The late duplicate flag was absent. |
| T04 | `23514` | Employee 7 remained the sole active administrator of company 2. |

## 6.3 Access control and application workflows

| Case | Observed result |
|---|---|
| A01 | Anonymous access and invalid credentials failed. All three demo roles signed in and received HTTP-only cookies with strict same-site handling. |
| A02 | The API refused actions outside each role. Another company's records and a different uploader's source file were unavailable. A same-company reviewer retrieved the permitted PDF. |
| A03 | Failed registration rolled back. The new employee's stored Argon2id hash verified. Shared contact changes and removal of the last supplier link failed. Reactivation did not restore the revoked session. |
| A04 | All seven reports denied uploaders and reviewers. The administrator saw only the ten company documents and their related groups. A new company returned empty results. Invalid filters were rejected. |
| A05 | Uploaded bytes matched the submitted PDF. Two extraction attempts remained available. Invalid submissions preserved the saved draft. |
| A06 | The printed total of 160.00 was kept against an expected 110.00. The blocker prevented approval. Only explicit resolution closed the finding. Conflicting review changes failed and the rejection comment remained visible. |
| A07 | Pending and confirmed copies could not be approved. A different reviewer approved a dismissed case. A role change did not permit self-review. A logged-out session was refused. |

## 6.4 Findings and corrections

- **Application defect, A06.** The first API run returned 200 when a reviewer sent `SKIPPED` as the outcome for a blocking issue. The [review endpoint](../backend/main.py) now requires `RESOLVED` and requires a target for finding, flag and match actions. Both reruns returned 422 for the invalid outcome and missing target, verified that the issue stayed open and observed 409 on an attempted approval.
- **Test expectation, K08.** PostgreSQL 18.6 reported `23001` when a referenced company was deleted under `RESTRICT`. The initial test expected `23503`. The [SQL test](../database/04_integrity_tests.sql) now checks `23001` and the employee foreign key name. The database rule was unchanged.
- **Test isolation.** The [demo launcher](../backend/run.py) passes generated logins to the runner in memory. Only an interactive demo launch prints the temporary credentials. No credentials appear in this report.

## Limits

These results cover the listed PostgreSQL and HTTP scenarios on the local application. Authorization was exercised at the API boundary. The suite does not test visual browser behavior, production deployment, OCR accuracy on scans or sustained load. PDF extraction used a synthetic text PDF. The SQL script relies on the seed identifiers and PostgreSQL 18 English error messages.
