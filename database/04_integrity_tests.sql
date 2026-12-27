-- Run after 01_schema.sql and 02_seed.sql.
USE docflow_ai;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,ONLY_FULL_GROUP_BY,NO_ENGINE_SUBSTITUTION,ERROR_FOR_DIVISION_BY_ZERO';

-- Check initial data: expected 30 documents and 15 approvals.
SELECT COUNT(*) AS documents FROM documents;
SELECT COUNT(*) AS approvals FROM approvals;
CALL validate_deferred_constraints();

-- POSITIVE TESTS: run as one block. ROLLBACK keeps the original data.
START TRANSACTION;

-- P01. Lowercase email trigger and valid fractional quantity / score boundaries.
UPDATE employees SET email = 'HANA@REED.EXAMPLE' WHERE employee_id = 3;
SELECT email FROM employees WHERE employee_id = 3; -- hana@reed.example
UPDATE extraction_results SET confidence_score = 0 WHERE document_id = 6;
UPDATE extraction_results SET confidence_score = 100 WHERE document_id = 16;
INSERT INTO invoice_items VALUES (6, 4, 'Free sample', 0.5, 0);
SELECT document_id, confidence_score FROM extraction_results WHERE document_id IN (6, 16);
SELECT * FROM invoice_items WHERE invoice_id = 6 AND line_no = 4;

-- P02. Submit a complete draft and approve it using an eligible reviewer.
UPDATE documents SET status = 'IN_REVIEW' WHERE document_id = 6;
INSERT INTO approvals (document_id, reviewer_id, decision) VALUES (6, 2, 'APPROVED');

-- P03. A document with an unresolved issue may still be rejected.
INSERT INTO approvals (document_id, reviewer_id, decision) VALUES (5, 2, 'REJECTED');

-- P04. Dismiss the duplicate flag before approving the suspected copy.
UPDATE duplicate_flags SET status = 'DISMISSED' WHERE duplicate_document_id = 22;
INSERT INTO approvals (document_id, reviewer_id, decision) VALUES (22, 10, 'APPROVED');

-- Expected: 5 REJECTED, 6 APPROVED, 22 APPROVED.
SELECT d.document_id, d.status, a.decision
FROM documents d JOIN approvals a ON a.document_id = d.document_id
WHERE d.document_id IN (5, 6, 22)
ORDER BY d.document_id;
CALL validate_deferred_constraints();
ROLLBACK;

-- NEGATIVE TESTS: deliberately invalid statements, shown commented out.
-- In Workbench, uncomment ONE test block and run it separately.
-- The statement should fail with the stated reason. Always execute ROLLBACK
-- afterward (even if Workbench stops after an error). Do not commit a test.

-- N01. Expected error: Missing foreign key.
-- START TRANSACTION;
-- INSERT INTO company_suppliers VALUES (1, 9999);
-- ROLLBACK;

-- N02. Expected error: Duplicate composite primary key.
-- START TRANSACTION;
-- INSERT INTO company_suppliers VALUES (1, 1);
-- ROLLBACK;

-- N03. Expected error: Duplicate unique employee email.
-- START TRANSACTION;
-- UPDATE employees SET email = 'mona@reed.example' WHERE employee_id = 3;
-- ROLLBACK;

-- N04. Expected error: NOT NULL description.
-- START TRANSACTION;
-- UPDATE invoice_items SET description = NULL WHERE invoice_id = 6;
-- ROLLBACK;

-- N05. Expected error: Quantity must be positive.
-- START TRANSACTION;
-- UPDATE invoice_items SET quantity = 0 WHERE invoice_id = 6;
-- ROLLBACK;

-- N06. Expected error: Confidence score must be between 0 and 100.
-- START TRANSACTION;
-- UPDATE extraction_results SET confidence_score = 101 WHERE document_id = 6;
-- ROLLBACK;

-- N07. Expected error: Email cannot begin with a special character.
-- START TRANSACTION;
-- UPDATE employees SET email = '.hana@reed.example' WHERE employee_id = 3;
-- ROLLBACK;

-- N08. Expected error: Invalid role.
-- START TRANSACTION;
-- UPDATE employees SET role = 'OWNER' WHERE employee_id = 4;
-- ROLLBACK;

-- N09. Expected error: Cannot deactivate the last active administrator.
-- START TRANSACTION;
-- UPDATE employees SET is_active = FALSE WHERE employee_id = 1;
-- ROLLBACK;

-- N10. Expected error: Cannot use a supplier outside the company.
-- START TRANSACTION;
-- UPDATE invoices SET supplier_id = 10 WHERE invoice_id = 6;
-- ROLLBACK;

-- N11. Expected error: Cannot submit an incomplete invoice.
-- START TRANSACTION;
-- UPDATE documents SET status = 'IN_REVIEW' WHERE document_id = 26;
-- ROLLBACK;

-- N12. Expected error: Cannot edit a submitted invoice.
-- START TRANSACTION;
-- UPDATE invoices SET total_amount = 0 WHERE invoice_id = 4;
-- ROLLBACK;

-- N13. Expected error: Cannot approve using a non-reviewer.
-- START TRANSACTION;
-- INSERT INTO approvals (document_id, reviewer_id, decision) VALUES (4, 1, 'APPROVED');
-- ROLLBACK;

-- N14. Expected error: Cannot approve an unresolved blocking issue.
-- START TRANSACTION;
-- INSERT INTO approvals (document_id, reviewer_id, decision) VALUES (5, 2, 'APPROVED');
-- ROLLBACK;

-- N15. Expected error: Cannot approve a suspected duplicate.
-- START TRANSACTION;
-- INSERT INTO approvals (document_id, reviewer_id, decision) VALUES (22, 10, 'APPROVED');
-- ROLLBACK;

-- N16. Expected error: Cannot match documents from two companies.
-- START TRANSACTION;
-- INSERT INTO invoice_po_matches (invoice_id, po_id, match_score) VALUES (1, 17, 90);
-- ROLLBACK;

-- N17. Expected error: Cannot change an existing final decision.
-- START TRANSACTION;
-- UPDATE approvals SET decision = 'REJECTED' WHERE document_id = 1;
-- ROLLBACK;

-- N18. Expected error: A document must have its related invoice/order.
-- START TRANSACTION;
-- INSERT INTO documents (document_id, file_name, file_type, file_path, doc_type, uploaded_by)
-- VALUES (999, 'test.pdf', 'application/pdf', 'test/missing', 'INVOICE', 3);
-- CALL validate_deferred_constraints();
-- ROLLBACK;
