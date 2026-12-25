# DocFlow AI — Project Proposal

**Undergraduate Database Application · Phase 1 · Draft for review**

DocFlow AI helps companies process invoices and purchase orders from upload through a recorded approval or rejection. The project will demonstrate how a relational database supports a working application, with OCR assisting employees who enter and check document data.

## 1.1 Problem statement

When invoices and purchase orders arrive as separate files, employees often retype supplier details, dates, quantities and prices into spreadsheets. A typing error can change a total or link an invoice to the wrong order. If a supplier sends the same invoice twice under different file names, both copies may reach a reviewer.

Consider an invoice for ten units at 50 each, with 50 in tax and a printed total of 600. The expected total is 550. A reviewer needs to see the discrepancy, check the source file, find the relevant purchase order and determine whether someone has already submitted the invoice. When files, calculations and decisions are kept separately, each check depends on someone finding the right records.

DocFlow AI will bring those records together. Employees will be able to compare extracted values with the original file, investigate exceptions and see who made the final decision and when. Relational keys will connect each document to its uploader, supplier and line items. Additional checks will keep records within the correct company when several companies use the same supplier.

## 1.2 Project scope

The objective is to build a locally demonstrable application in which a company can register employees, process both document types and report on the results. The demonstration will use synthetic business data.

| In scope | What the application will support |
|---|---|
| Company and employee accounts | Register a company, maintain its profile, authenticate employees and restrict actions by role and company. |
| Suppliers | Maintain supplier details and associate a supplier with one or more companies. |
| Documents | Upload and retrieve source files, record invoice and purchase order details and line items, and track processing status. |
| Extraction and validation | Record multiple OCR attempts, allow corrections, check required fields and financial calculations, and track validation issues. |
| Duplicate detection and matching | Flag possible duplicates for review and record proposed or confirmed links between invoices and purchase orders. |
| Review | Show the file, structured data and outstanding issues together. Record approval or rejection, the reviewer, the time and any comments. |
| Dashboard and reports | Provide at least five database-backed reports using joins, filters, grouping and aggregation. Possible subjects include pending reviews, supplier totals and unresolved issues. Report selection belongs to Phase 5. |

**Out of scope** are payment execution, general ledger accounting, ERP integration, custom AI model training, mobile apps and enterprise deployment. The application will process uploaded purchase orders. Creating and sending orders to suppliers is outside the proposed workflow.

## 1.3 Employee roles and permissions

Each employee has one role. The following permissions are proposed for the academic demonstration. All access is limited to the employee's company. In the table, **Own** means documents uploaded by the signed-in employee.

| Action | ADMIN | REVIEWER | UPLOADER |
|---|:---:|:---:|:---:|
| Sign in and view own profile | Yes | Yes | Yes |
| Maintain company details and employee accounts | Yes | No | No |
| Register suppliers, maintain unshared profiles and manage company links | Yes | No | No |
| View linked suppliers | Yes | Yes | Yes |
| Upload invoices and purchase orders | No | No | Yes |
| View source files, processing status and decisions | All | All | Own |
| Correct draft data, retry OCR and submit for review | No | No | Own |
| Resolve review issues and decide duplicate flags | No | Yes | No |
| Confirm or dismiss invoice–order matches | No | Yes | No |
| Approve or reject documents | No | Yes | No |
| View the administrative dashboard and reports | Yes | No | No |

The first administrator sets up the company. The administrator then creates accounts for uploaders and reviewers. Inactive employees cannot sign in. A reviewer cannot decide a document they uploaded under a previous role.

## 1.4 Assumptions and business rules

### Rules from the existing design

The [conceptual ERD](../design/ERD.drawio) and [14-table relational mapping](../design/Relational_Mapping.drawio) establish the following rules.

- Every company employs at least one employee. Each employee belongs to exactly one company. A document has one uploader, whose company determines the document's company.
- A company can have zero or more suppliers. Each supplier works with at least one company. The pair of identifiers in `COMPANY_SUPPLIERS` represents one association.
- Each document is exactly one invoice or one purchase order. Each subtype uses its document's identifier and requires one supplier linked to the uploader's company. Separate foreign keys alone cannot verify that company–supplier pair.
- Line numbers are unique within their parent invoice or purchase order. The application calculates each line total as quantity × unit price. It retains printed invoice totals for comparison.
- An extraction attempt and a validation issue each belong to one document. A document may have several of either. A duplicate flag distinguishes the original from the suspected copy. An invoice may match several orders, and an order may match several invoices.
- The key of `APPROVALS` permits one decision per reviewer and document. It allows different reviewers to have records for the same document.

### Proposed workflow decisions for review

| Topic | Proposed rule |
|---|---|
| Registration and login | Create the company and its first administrator together. Use the company tax number to detect repeat registrations in the demonstration. Use a unique employee email for sign-in and store only a password hash. Keep company membership fixed so earlier uploads retain their company. |
| Shared suppliers | Assume that each supplier in the sample data has a distinct tax number. An administrator can look up that exact number and confirm the supplier name before linking. Administrators may edit contact details only while their company is the sole customer on record. Shared profiles are read-only. Other companies' associations and documents remain private. |
| Upload and correction | Select the document type and a linked supplier before saving a draft. Keep the file path and uploader. Allow incomplete extracted fields during correction. Require at least one valid line item before submission. |
| Validation | Require positive quantities and nonnegative prices, tax and totals. Assume one currency per document and no discounts or additional charges. Compare the sum of line totals with the invoice subtotal or order total. Add tax to the calculated subtotal to check the invoice total. Scores range from 0 to 100. |
| Review boundaries | Compare distinct documents within one company. A similarity score prompts review. Only a reviewer can confirm a duplicate. Match invoices and orders from the same company and supplier. An invoice may proceed without an order. |
| Decisions | Use Draft → In review → Approved or Rejected. Block approval while a blocking issue or duplicate suspicion remains unresolved. A confirmed duplicate must be rejected. The first valid final decision closes the document. This requires a check beyond the approval key. |

## 1.5 Use cases

UC-01 is the public registration entry point. UC-03 through UC-10 require an active, signed-in employee with the stated role. The application checks company access before displaying or changing a record.

### UC-01 — Register a company and administrator

- **Primary actor** — Prospective company administrator.
- **Purpose** — Establish a company and its first employee account.
- **Preconditions** — The company has no existing registration in the application.
- **Main flow** — The applicant enters company details and administrator credentials. The application validates them and saves the company and its first ADMIN together.
- **Exceptions** — If the company is already registered, the email is in use or either record fails validation, the application saves neither record and requests correction.
- **Postconditions** — The administrator can sign in and create employee accounts.

### UC-02 — Log in

- **Primary actor** — Employee of any role.
- **Purpose** — Access the functions assigned to the employee.
- **Preconditions** — An employee account exists.
- **Main flow** — The employee enters an email and password. The application verifies the credentials and active status, then opens the workspace for that employee's company and role.
- **Exceptions** — Invalid credentials or an inactive account result in a failed sign-in with no access to company data.
- **Postconditions** — A successful session identifies the employee, company and role.

### UC-03 — Manage employees

- **Primary actor** — ADMIN.
- **Purpose** — Give employees appropriate access and withdraw it when needed.
- **Preconditions** — The administrator's company is registered.
- **Main flow** — The administrator creates an employee account or selects an existing one, enters profile details, assigns a role and sets the account's active status. The application validates and saves the changes.
- **Exceptions** — The application refuses a duplicate email, an unknown role or a change that would leave the company without an active administrator.
- **Postconditions** — The account reflects the approved permissions. Deactivation preserves previous uploads and decisions.

### UC-04 — Manage suppliers

- **Primary actor** — ADMIN.
- **Purpose** — Maintain the suppliers available for the company's documents.
- **Preconditions** — The administrator has the supplier's identifying details.
- **Main flow** — The administrator enters the tax number. The application offers a matching supplier for confirmation or requests a new supplier profile. It saves the company–supplier link with any new profile. The administrator can update contact details for an unshared supplier or remove an unused link.
- **Exceptions** — An existing link is shown once. If the details conflict, the administrator cancels the link and verifies the information. Removal is refused if it would invalidate an existing document or leave a supplier without a company.
- **Postconditions** — Employees can select the company's current suppliers. The application keeps other customers' identities private.

### UC-05 — Upload a financial document

- **Primary actor** — UPLOADER.
- **Purpose** — Register an invoice or purchase order and preserve its source file.
- **Preconditions** — The supplier is linked to the company and the uploader has the file.
- **Main flow** — The uploader selects a type, supplier and file. The application validates the selection, saves the file and records its location, uploader, upload time and corresponding subtype as a draft.
- **Exceptions** — An unreadable file, an ineligible supplier or a failed save leaves no partially registered document. A missing supplier link must be handled through UC-04.
- **Postconditions** — The uploader can retrieve the draft and begin extraction.

### UC-06 — Extract, validate and submit a document

- **Primary actor** — UPLOADER.
- **Purpose** — Produce structured data that a reviewer can check against the file.
- **Preconditions** — The uploader owns a draft with a retrievable source file.
- **Main flow** — The uploader runs OCR. The application records the engine, language, raw text, confidence and time. The uploader checks the fields and lines against the file. The application validates the corrected data, records issues and checks for duplicates. The uploader submits the draft for review.
- **Exceptions** — If OCR fails, the uploader can retry or enter values manually. A supplier mismatch, missing required fields or invalid lines keep the document in Draft until corrected. A discrepancy in the printed total creates a blocking issue for review. The printed value is preserved.
- **Postconditions** — A submitted document enters In review with its extraction history, issues and any duplicate flags available to the reviewer.

### UC-07 — Review a suspected duplicate

- **Primary actor** — REVIEWER.
- **Purpose** — Distinguish a repeated submission from two legitimate documents.
- **Preconditions** — An unresolved flag connects two distinct documents in the reviewer's company.
- **Main flow** — The reviewer inspects both files and compares the supplier, document number, dates and amounts. The reviewer confirms or dismisses the suspicion. The application saves the outcome alongside the score and detection time.
- **Exceptions** — If the evidence is inconclusive, the flag remains pending and prevents approval. The application refuses a comparison with the same document or another company's document.
- **Postconditions** — A dismissed flag no longer blocks approval. A confirmed duplicate proceeds to rejection under UC-09.

### UC-08 — Match an invoice with purchase orders

- **Primary actor** — REVIEWER.
- **Purpose** — Record which orders relate to an invoice.
- **Preconditions** — An invoice and at least one candidate order belong to the same company and supplier.
- **Main flow** — The reviewer compares dates, currency, quantities and amounts. The reviewer confirms or dismisses each proposed link. The application records the score, outcome and matching time for each pair.
- **Exceptions** — When no candidate fits, the reviewer leaves the invoice unmatched. An existing pair is updated without creating a second copy.
- **Postconditions** — The review screen shows the status of each invoice–order pair. Matching covers whole documents. It does not allocate individual line quantities across orders.

### UC-09 — Approve or reject a document

- **Primary actor** — REVIEWER.
- **Purpose** — Record a final decision supported by the document and review findings.
- **Preconditions** — The document is In review and the reviewer did not upload it.
- **Main flow** — The reviewer compares the file with the recorded values, examines flags and matches, and resolves issues supported by evidence. The reviewer chooses approval or rejection and may add a comment. The application rechecks eligibility and saves the decision, reviewer, time and final status together.
- **Exceptions** — An unresolved blocking issue or pending duplicate flag prevents approval. A confirmed duplicate can only be rejected. If another reviewer has already closed the document, the application shows the saved outcome and declines the conflicting decision.
- **Postconditions** — The uploader can see the final status and decision. A failed decision leaves the existing state intact.

### UC-10 — View the dashboard and reports

- **Primary actor** — ADMIN.
- **Purpose** — Monitor document activity and identify work awaiting review.
- **Preconditions** — The administrator has access to the company dashboard.
- **Main flow** — The administrator selects a report and filters by date, document type or supplier. The application queries company records, displays grouped results and lets the administrator inspect the underlying documents.
- **Exceptions** — An invalid date range prompts correction. An empty result displays zero counts and an empty list. Financial totals are grouped by currency.
- **Postconditions** — The administrator sees results for the selected company and filters. Viewing a report leaves business records unchanged.
