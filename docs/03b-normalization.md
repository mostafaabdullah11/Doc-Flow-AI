# DocFlow AI — Normalization analysis

**Phase 2 · Task 2.4** · [Proposal](01-proposal.md) · [Chen ERD](../design/ERD.drawio) · [Relational mapping](../design/Relational_Mapping.drawio) · [Data dictionary](03-data-dictionary.md)

## Finding

All **14 mapped relations satisfy Third Normal Form (3NF)** under the dependencies stated below. No decomposition is needed under these assumptions. Two decisions matter particularly for implementation. The workflow permits one final decision per document, which is stricter than the mapped approval key. Validation severity and messages are treated as facts about individual findings. A fixed rule catalog would require a fresh dependency check.

This is a logical assessment of the proposed schema. It covers permitted data states, including drafts and suspected duplicates. There is no populated database to test in Phase 2.

## Method

A functional dependency `X → Y` means that two rows agreeing on X must agree on Y. A **superkey** determines the whole row. A **candidate key** is a minimal superkey, and a **prime attribute** belongs to at least one candidate key. The selected primary key is marked separately from other candidate keys.

| Test | Question applied to each relation |
|---|---|
| 1NF | Does each field hold a single value in its domain, with repeating groups represented by separate rows? |
| 2NF | Is the relation in 1NF, with no non-prime attribute dependent on a proper subset of any candidate key? |
| 3NF | Is the relation in 2NF, with every nontrivial dependency X → A having a superkey determinant X or a prime dependent A? |

The analysis uses the diagram keys and the [dictionary's proposed constraints](03-data-dictionary.md). A proposed alternate key requires a non-null unique value in every legal row. If a proposed uniqueness rule is dropped, its corresponding dependency must be removed. Optional values and fields missing in drafts are never used to identify a row.

## Keys and functional dependencies

Each row below lists the mapped PK and the non-key facts it determines. A parenthesized pair is one composite determinant. An alternate key determines the PK and therefore the entire row. Trivial dependencies and those implied by adding attributes to a determinant are omitted.

| Relation | Mapped PK | Proposed alternate key | Facts determined by the mapped PK |
|---|---|---|---|
| COMPANIES | company_id | tax_number | name, tax_number, email, phone, created_at |
| EMPLOYEES | employee_id | email | company_id, full_name, email, password_hash, role, is_active, created_at |
| SUPPLIERS | supplier_id | tax_number | name, tax_number, email, phone, street, city, country |
| COMPANY_SUPPLIERS | (company_id, supplier_id) | — | None. The pair itself records membership. |
| DOCUMENTS | document_id | file_path | file_name, file_type, file_path, doc_type, status, uploaded_at, uploaded_by |
| INVOICES | invoice_id | — | supplier_id, invoice_number, invoice_date, due_date, currency, subtotal, tax_amount, total_amount |
| INVOICE_ITEMS | (invoice_id, line_no) | — | description, quantity, unit_price |
| PURCHASE_ORDERS | po_id | — | supplier_id, po_number, order_date, delivery_date, currency, total_amount |
| PO_ITEMS | (po_id, line_no) | — | description, quantity, unit_price |
| EXTRACTION_RESULTS | result_id | — | document_id, engine, language, confidence_score, raw_text, extracted_at |
| VALIDATION_ISSUES | issue_id | — | document_id, rule_code, field_name, severity, message, is_resolved |
| DUPLICATE_FLAGS | (original_document_id, duplicate_document_id) | — | similarity_score, status, detected_at |
| INVOICE_PO_MATCHES | (invoice_id, po_id) | — | match_score, status, matched_at |
| APPROVALS | (document_id, reviewer_id) | See below | decision, comments, decided_at |

For example, the proposed global login rule gives `email → employee_id`, while `employee_id → company_id, full_name, email, password_hash, role, is_active, created_at`. Each determinant is a candidate key. The two directions between a primary and an alternate key do not violate 3NF.

### The approval key

The mapping and UC-09 describe two levels of restriction.

- **Mapped relationship.** A reviewer can review many documents, and a document can receive decisions from different reviewers. Neither ID alone determines the decision. The pair is minimal, and all decision facts depend on the pair.
- **Accepted final-decision workflow.** The first valid decision closes the document. If `APPROVALS` contains only final decisions, then `document_id → reviewer_id, decision, comments, decided_at`. Here `document_id` alone is the candidate key. The mapped pair remains a superkey but loses minimality.

Both interpretations satisfy 3NF. Under the workflow, a dependency on `document_id` is a dependency on the whole candidate key. It is not a partial dependency simply because the diagram underlines two columns. The design question is how to enforce the stronger rule.

**Phase 3 recommendation.** Keep the mapped pair for this analysis. Serialize decisions on the document and save the decision and final document status atomically. If only final decisions will ever be stored, consider a separate unique constraint on `APPROVALS.document_id` for database enforcement. That constraint would narrow the review cardinality permitted by the mapping and needs explicit approval. No diagram or key has been changed.

## Normal form assessment by relation

The following checks consider dependencies beyond the primary key. A single-column candidate key has no nonempty proper subset. No attribute is assumed constant across every legal row of a relation.

| Relation | 1NF | 2NF | 3NF |
|---|---|---|---|
| COMPANIES | One profile with scalar contact fields. | Both keys are single columns. | Either identifier determines the profile. A company name or contact address need not be unique. |
| EMPLOYEES | One employer, role and login per row. | ID and normalized email each stand alone. | Company details stay in COMPANIES. A role determines no other stored employee fact. |
| SUPPLIERS | Address is split into street, city and country. | ID and tax number each stand alone. | City names can recur across countries. No city → country dependency is assumed. |
| COMPANY_SUPPLIERS | Each row holds one pair. | No non-prime attributes exist. | A company can have many suppliers and a supplier many companies. Neither side determines the other. |
| DOCUMENTS | One file and one current state per row. | ID and unique storage path each stand alone. | The uploader's employer is absent. File names may recur, and media type is checked independently of the name. |
| INVOICES | One header, with items stored separately. | The inherited ID is the sole key. | Supplier details are separate. Printed totals may disagree with arithmetic, so the other amounts do not determine them. |
| INVOICE_ITEMS | One item per row. | The invoice alone identifies many lines. A line number recurs on other invoices. | Descriptions may recur at different prices. Calculated line totals are absent. |
| PURCHASE_ORDERS | One header per order. | The inherited ID is the sole key. | Supplier and printed reference can recur on duplicate uploads. Supplier profile facts stay separate. |
| PO_ITEMS | One ordered item per row. | Both the order ID and line number are needed to determine quantity, description and price. | A description has no fixed unit price. The line product is calculated when needed. |
| EXTRACTION_RESULTS | One attempt per row. Raw text is a single text value. | The attempt ID is the sole key. | Repeated runs on one document can use the same engine and produce different outputs. |
| VALIDATION_ISSUES | Each row records one finding. | The issue ID is the sole key. | A code may apply to different fields and contexts. Severity and message depend on the specific finding under the stated assumption. |
| DUPLICATE_FLAGS | Each row compares two documents in distinct roles. | Either document can occur in multiple comparisons. | Score, time and review outcome belong to the ordered pair. A score alone cannot determine the review outcome. |
| INVOICE_PO_MATCHES | One invoice–order pair per row. | Either side can participate in multiple matches. | Each pair has its own score, time and outcome. A shared supplier is checked through the headers. |
| APPROVALS | One decision and optional comment per row. | The pair is minimal in the mapping. The workflow uses a single-column candidate key. | The determinant in each interpretation is a key, as shown above. |

### Assumptions that affect the result

- **Validation findings.** A finding may describe a particular line or field and contain observed amounts. The proposed design allows the same rule code to have different severities depending on context. If every rule code always fixes its severity, then `rule_code → severity` would violate 3NF because the code is repeated and severity is non-prime. A fixed message template would raise the same concern. In that case, derive fixed metadata from the rules or seek approval for a separate rule relation before introducing one.
- **Duplicate records.** A repeated supplier and printed reference may identify two different uploads with different dates or amounts. Treating that combination as a key would prevent the system from storing evidence it must review. Likewise, neither a candidate score nor a timestamp is guaranteed to be unique.
- **Document paths.** The proposed alternate key assumes a distinct, opaque storage location for each upload. If duplicate files later share a storage location, reassess whether the path determines the media type and whether file metadata needs separate treatment.
- **Cross-table consistency.** A terminal document status must agree with its saved decision. This consistency rule spans relations, so a 3NF result for each table cannot enforce it. The same limitation applies to company isolation and total, disjoint specialization.

## Worked examples and anomalies

### Invoice lines and printed totals

Suppose invoice 41 has two lines, while invoice 42 also has a line numbered 1. A flat relation keyed by `(invoice_id, line_no)` that repeats the issue date on each line would have `invoice_id → invoice_date`. This is a partial dependency. Separating INVOICES from INVOICE_ITEMS puts the date on the header and keeps the quantity on the line. Joining on the header key recovers the correct detail rows because each item has exactly one parent. A draft without items can exist before extraction.

For a line of ten units at 50.00, quantity and price determine a calculated line total of 500.00. Storing that value would introduce a non-key dependency on those inputs. The printed invoice total is independent evidence. Two invoices can both show 500.00 before tax and 50.00 tax while one prints 550.00 and the other prints 600.00. Preserving both lets validation find the discrepancy. The same distinction applies to printed order totals and calculated order lines.

### People, suppliers and repeated events

| Anomaly | What could go wrong | How the mapping addresses it |
|---|---|---|
| Insertion | A company could only register a supplier after receiving its first invoice if supplier details existed only on invoices. | Create a supplier and its first COMPANY_SUPPLIERS link together, before any financial document. |
| Update | A flat document row containing employee email would create `document_id → uploaded_by → employee_email`. A login change would require updating many documents. | DOCUMENTS stores the uploader ID. EMPLOYEES holds the email once. |
| Update | Copying a supplier's contact details onto every company–supplier link would make them depend on only the supplier half of the pair. | SUPPLIERS holds one profile. COMPANY_SUPPLIERS records only the associations. |
| Deletion | Removing one unused association could erase the only stored copy of a profile still needed by another company. | Removing one eligible link leaves the supplier and other links intact. A separate workflow check protects the last link. |
| Loss of history | Replacing OCR fields in a single document row would discard an earlier attempt and its confidence score. | EXTRACTION_RESULTS assigns an ID to each attempt. Only the document reference repeats. |

These examples explain why the mapping separates facts with different determinants. They do not imply that an earlier unnormalized database was deployed or that integrity tests have run.
