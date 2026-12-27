> This is the original logical design and PostgreSQL-era type proposal. For the implemented MySQL column types, defaults and validation rules, use [01_schema.sql](../database/01_schema.sql). The table relationships remain the same.

# DocFlow AI — Data dictionary

**Phase 2 · Task 2.3** · [Proposal](01-proposal.md) · [Chen ERD](../design/ERD.drawio) · [Relational mapping](../design/Relational_Mapping.drawio) · [Normalization](03b-normalization.md)

The mapping defines **14 tables, 87 stored columns and 18 foreign keys**. The ERD adds participation rules and two derived line totals. This dictionary preserves the mapped names and keys. PostgreSQL types, lengths, defaults, additional uniqueness rules and enforcement choices below are proposals for Phase 3. No database constraints have been deployed.

## How to read the tables

- **PK** marks a primary key. All PK columns in a table form one key. **FK →** gives the referenced table and column. **UQ** proposes a separate unique constraint on the stored value.
- **Null** gives the proposed storage rule. *No* means `NOT NULL`. *Draft* permits missing data while the document is in `DRAFT` and requires a value at submission. *Yes* permits an absent value even after submission. A dash in **Default** means no default.
- **Identity** generates a new integer identifier. A subtype instead reuses its parent document ID. **Now** means `CURRENT_TIMESTAMP`. **TIMESTAMPTZ** stores an instant. Printed calendar dates use `DATE`.
- Require nonblank text when supplied, except that raw OCR output may be empty. Trim identifiers and contact values. Preserve leading zeros in tax numbers and printed document numbers. Use one consistent, trimmed, lowercase login email before checking uniqueness. Validate email format in the application.
- Monetary inputs use exact decimal values. Reject non-finite numbers and values exceeding the proposed precision or scale before storage. Scores use the inclusive range 0–100. A missing score is different from zero.
- For **all 18 FKs**, propose `ON UPDATE RESTRICT` and `ON DELETE RESTRICT`. Treat identifiers as immutable. Preserve historical records by deactivating employees. Allow explicit removal of draft lines or unused supplier links under the workflow checks below. Restricting deletion of a parent does not prevent direct deletion of its children.

## Companies and employees

### COMPANIES

One organization using the application. Register it together with its first administrator.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| company_id | INTEGER | No | Identity | PK. Internal organization identifier. |
| name | VARCHAR(150) | No | — | Company display name. |
| tax_number | VARCHAR(50) | No | — | UQ. Registration identifier used to detect repeat sign-ups. |
| email | VARCHAR(255) | Yes | — | Company contact email. |
| phone | VARCHAR(32) | Yes | — | Contact number including any international prefix. |
| created_at | TIMESTAMPTZ | No | Now | Registration time. |

### EMPLOYEES

One company account with exactly one role. Company membership stays fixed to preserve ownership of earlier uploads.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| employee_id | INTEGER | No | Identity | PK. Employee identifier. |
| company_id | INTEGER | No | — | FK → COMPANIES.company_id. Employer and access boundary. |
| full_name | VARCHAR(150) | No | — | Employee display name. |
| email | VARCHAR(255) | No | — | UQ. Globally unique normalized login email. |
| password_hash | TEXT | No | — | Encoded password hash. Never store plaintext credentials. |
| role | VARCHAR(16) | No | — | One of `ADMIN`, `REVIEWER`, `UPLOADER`. |
| is_active | BOOLEAN | No | TRUE | Whether the employee may sign in. |
| created_at | TIMESTAMPTZ | No | Now | Account creation time. |

## Suppliers and company associations

### SUPPLIERS

One supplier profile that several companies may share. The ERD's composite address maps to three scalar fields. The demonstration assumes one tax-number namespace for suppliers and one for companies, with uniqueness checked separately in each table.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| supplier_id | INTEGER | No | Identity | PK. Shared supplier identifier. |
| name | VARCHAR(150) | No | — | Supplier name shown when confirming a link. |
| tax_number | VARCHAR(50) | No | — | UQ. Exact lookup value for linking a supplier. |
| email | VARCHAR(255) | Yes | — | Supplier contact email. |
| phone | VARCHAR(32) | Yes | — | Supplier contact number. |
| street | VARCHAR(200) | Yes | — | Street address. |
| city | VARCHAR(100) | Yes | — | Address locality. |
| country | VARCHAR(100) | Yes | — | Address country. |

### COMPANY_SUPPLIERS

One company–supplier association in `WORKS_WITH`. The composite key prevents a repeated association. A company may have no suppliers. Every supplier must have at least one company.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| company_id | INTEGER | No | — | PK, FK → COMPANIES.company_id. Participating company. |
| supplier_id | INTEGER | No | — | PK, FK → SUPPLIERS.supplier_id. Eligible supplier. |

## Document headers and lines

### DOCUMENTS

One uploaded file with a common identity, uploader and processing state. Its business type determines which subtype row must exist.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| document_id | INTEGER | No | Identity | PK. Shared document and subtype identifier. |
| file_name | VARCHAR(255) | No | — | Original upload name. Different uploads can share a name. |
| file_type | VARCHAR(100) | No | — | Verified file media type, such as `application/pdf`. |
| file_path | TEXT | No | — | UQ. Application-assigned storage location reserved for one upload. |
| doc_type | VARCHAR(20) | No | — | `INVOICE` or `PURCHASE_ORDER`. |
| status | VARCHAR(16) | No | DRAFT | `DRAFT`, `IN_REVIEW`, `APPROVED` or `REJECTED`. |
| uploaded_at | TIMESTAMPTZ | No | Now | Upload time. |
| uploaded_by | INTEGER | No | — | FK → EMPLOYEES.employee_id. Original uploader. |

### INVOICES

One invoice header per invoice document. Printed values are retained even when calculations disagree. Repeated invoice numbers must remain representable for duplicate review.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| invoice_id | INTEGER | No | — | PK, FK → DOCUMENTS.document_id. Inherited identifier. |
| supplier_id | INTEGER | No | — | FK → SUPPLIERS.supplier_id. Issuer eligible for the uploader's company. |
| invoice_number | VARCHAR(80) | Draft | — | Reference printed by the supplier. |
| invoice_date | DATE | Draft | — | Issue date. |
| due_date | DATE | Yes | — | Payment deadline if present. Flag dates before the invoice date. |
| currency | VARCHAR(3) | Draft | — | Three uppercase letters for the invoice currency. |
| subtotal | NUMERIC(18,2) | Draft | — | Printed pre-tax amount ≥ 0. |
| tax_amount | NUMERIC(18,2) | Draft | — | Printed tax ≥ 0. Enter zero explicitly for a verified tax-free invoice. |
| total_amount | NUMERIC(18,2) | Draft | — | Printed amount payable ≥ 0. |

### INVOICE_ITEMS

One line on an invoice. The partial key `line_no` only identifies a line within its parent.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| invoice_id | INTEGER | No | — | PK, FK → INVOICES.invoice_id. Owning invoice. |
| line_no | INTEGER | No | — | PK. Positive line number within the invoice. |
| description | TEXT | No | — | Goods or services on this line. |
| quantity | NUMERIC(12,3) | No | — | Number of units > 0. |
| unit_price | NUMERIC(15,4) | No | — | Price per unit ≥ 0 in the invoice currency. |

### PURCHASE_ORDERS

One order header per purchase order document. The printed order number may recur on a suspected duplicate.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| po_id | INTEGER | No | — | PK, FK → DOCUMENTS.document_id. Inherited identifier. |
| supplier_id | INTEGER | No | — | FK → SUPPLIERS.supplier_id. Supplier eligible for the uploader's company. |
| po_number | VARCHAR(80) | Draft | — | Printed order reference. |
| order_date | DATE | Draft | — | Date the order was placed. |
| delivery_date | DATE | Yes | — | Expected delivery date if supplied. Flag dates before the order date. |
| currency | VARCHAR(3) | Draft | — | Three uppercase letters for the order currency. |
| total_amount | NUMERIC(18,2) | Draft | — | Printed order total ≥ 0. |

### PO_ITEMS

One line within a purchase order. A different order may reuse the same line number.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| po_id | INTEGER | No | — | PK, FK → PURCHASE_ORDERS.po_id. Owning order. |
| line_no | INTEGER | No | — | PK. Positive line number within the order. |
| description | TEXT | No | — | Goods or services ordered. |
| quantity | NUMERIC(12,3) | No | — | Number of units ordered > 0. |
| unit_price | NUMERIC(15,4) | No | — | Agreed unit price ≥ 0 in the order currency. |

## Extraction, validation and review

### EXTRACTION_RESULTS

One OCR attempt for one document. Retries create new rows. An attempt that produces no text can retain its engine and timestamp with missing output. The mapping has no explicit failure reason or attempt status.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| result_id | INTEGER | No | Identity | PK. Attempt identifier. |
| document_id | INTEGER | No | — | FK → DOCUMENTS.document_id. File processed. |
| engine | VARCHAR(100) | No | — | Extraction engine used. |
| language | VARCHAR(35) | Yes | — | Document language when known. |
| confidence_score | NUMERIC(5,2) | Yes | — | Engine confidence from 0 to 100 when available. |
| raw_text | TEXT | Yes | — | Uncorrected OCR output when available. |
| extracted_at | TIMESTAMPTZ | No | Now | Time the attempt was recorded. |

### VALIDATION_ISSUES

One finding on a document. A rule may raise several findings, including findings on separate lines.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| issue_id | INTEGER | No | Identity | PK. Finding identifier. |
| document_id | INTEGER | No | — | FK → DOCUMENTS.document_id. Affected document. |
| rule_code | VARCHAR(64) | No | — | Check identifier, such as `TOTAL_MISMATCH`. |
| field_name | VARCHAR(120) | Yes | — | Affected field or line reference. Omit for document-wide findings. |
| severity | VARCHAR(12) | No | — | `WARNING` or `BLOCKING` for this finding. |
| message | TEXT | No | — | Specific explanation including observed values where useful. |
| is_resolved | BOOLEAN | No | FALSE | Whether the finding has been addressed. |

### DUPLICATE_FLAGS

One directed comparison between an original document and a possible copy. The two IDs must differ. The key prevents repeating the same ordered pair. It permits the reverse pair, so retain the original and suspected roles when rechecking a pair.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| original_document_id | INTEGER | No | — | PK, FK → DOCUMENTS.document_id. Reference document. |
| duplicate_document_id | INTEGER | No | — | PK, FK → DOCUMENTS.document_id. Suspected copy. |
| similarity_score | NUMERIC(5,2) | No | — | Comparison score from 0 to 100. |
| status | VARCHAR(12) | No | PENDING | `PENDING`, `CONFIRMED` or `DISMISSED`. |
| detected_at | TIMESTAMPTZ | No | Now | Initial detection time. |

### INVOICE_PO_MATCHES

One candidate or reviewed invoice–order pair. Update the same pair when its review status changes. Matching applies to whole documents.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| invoice_id | INTEGER | No | — | PK, FK → INVOICES.invoice_id. Invoice being compared. |
| po_id | INTEGER | No | — | PK, FK → PURCHASE_ORDERS.po_id. Candidate order. |
| match_score | NUMERIC(5,2) | No | — | Match score from 0 to 100. |
| status | VARCHAR(12) | No | PENDING | `PENDING`, `CONFIRMED` or `DISMISSED`. |
| matched_at | TIMESTAMPTZ | No | Now | Time the match candidate was first recorded. |

### APPROVALS

One decision for a reviewer–document pair in the mapping. UC-09 further limits the workflow to a single final decision per document. Both approval and rejection close the document.

| Column | PostgreSQL type | Null | Default | Keys, checks and meaning |
|---|---|---|---|---|
| document_id | INTEGER | No | — | PK, FK → DOCUMENTS.document_id. Reviewed document. |
| reviewer_id | INTEGER | No | — | PK, FK → EMPLOYEES.employee_id. Employee making the decision. |
| decision | VARCHAR(10) | No | — | `APPROVED` or `REJECTED`. |
| comments | TEXT | Yes | — | Optional explanation from the reviewer. |
| decided_at | TIMESTAMPTZ | No | Now | Decision time. |

## Calculations and validation

For this demonstration, use currencies with two decimal places and calculate with exact decimals. Round each line to two places before summing, with half cents rounded up for nonnegative amounts. Treat amounts outside the supported precision as validation errors. Do not combine totals across currencies.

| Calculated value | Calculation and comparison |
|---|---|
| Invoice and PO `line_total` | Quantity × unit price, rounded per line. Both ERD attributes are derived and omitted from storage. |
| Expected invoice subtotal | Sum the invoice's rounded lines and compare with the printed `subtotal`. |
| Expected invoice total | Add the recorded tax to the calculated subtotal and compare with the printed `total_amount`. |
| Expected order total | Sum the order's rounded lines and compare with the printed `total_amount`. |

For example, ten units at 50.00 plus 50.00 tax give an expected invoice total of 550.00. If the printed total is 600.00, preserve 600.00 and raise a blocking finding for the 50.00 difference. A row-level equality check would prevent the application from recording this evidence.

## Where the rules belong

| Layer | Responsibility |
|---|---|
| Database keys and nullability | Enforce the keys, references, proposed uniqueness and unconditional required fields above. An FK verifies an existing parent. It cannot require every parent to have a child. |
| Row-level checks | Restrict codes, positive line numbers and quantities, nonnegative values, score bounds, three-letter uppercase currency codes, nonblank fields and distinct IDs in a duplicate flag. Apply conditional numeric checks whenever a draft value is present. |
| Application validation | Verify the file and media type, normalize login and lookup values, interpret OCR output and compare dates and monetary totals. Keep incomplete OCR lines in the raw output or correction form until all required line fields are valid. |
| Authorization | Check active membership, role, company and ownership for each operation in the [permissions matrix](01-proposal.md#13-employee-roles-and-permissions). Limit source file access as strictly as document access. An exact supplier lookup may show its name for confirmation without exposing customers. |
| Transactional integrity | Apply the multi-row checks below on every relevant write, including updates and removals. Serialize competing changes on the affected parent records. In Phase 3, use database checks across tables where necessary to protect writes outside the application. |

### Transactions and cross-table checks

1. **Registration and membership (UC-01–03).** Create the company and initial administrator together. Prevent removal, deactivation or reassignment of the last active administrator. Prevent employee transfers and uploader changes that would transfer historical documents between companies.
2. **Supplier eligibility (UC-04–05).** Create a supplier and first link together. Resolve `DOCUMENTS.uploaded_by` to `EMPLOYEES.company_id` and require the pair of that company and the subtype's supplier in `COMPANY_SUPPLIERS`. Recheck when correcting the supplier. Refuse removal of a used link or the last link. Permit contact edits only while a supplier belongs solely to the administrator's company.
3. **Specialization (UC-05).** Save a header and exactly one matching subtype in one transaction. At commit, an `INVOICE` must have its invoice row and no order row, and vice versa. Verify inserts, type changes and subtype deletions. Clean up an uploaded file if registration fails.
4. **Submission (UC-06).** Only the owning uploader may change a draft. Require all *Draft* fields, at least one valid line and a verified supplier before moving to `IN_REVIEW`. Record discrepancies for the reviewer. Keep review data stable by preventing further draft edits after submission.
5. **Comparison (UC-07–08).** Resolve both companies through their uploaders. Require the same company for duplicates and matches, and the same supplier for matches. Give the reviewer access only within that company. A confirmed copy must be rejected. An unmatched invoice may proceed.
6. **Final decision (UC-09).** Lock the document, recheck `IN_REVIEW` and require an active reviewer from the same company who did not upload it. For approval, require no unresolved blocking issue and no pending or confirmed flag against the suspected copy. Coordinate issue and flag changes with the same document check. Record the decision and matching terminal status together. Decline a second decision even from a different reviewer. The mapped composite PK alone allows that second row. See the [key analysis](03b-normalization.md#the-approval-key).
7. **Reporting (UC-10).** Apply the signed-in company's scope to every report and drill-down. Group financial totals by currency and avoid counting a document twice when joining multiple lines, issues or matches.
