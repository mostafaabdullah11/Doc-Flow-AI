
BEGIN;
SET LOCAL search_path TO public;

DO $tests$
DECLARE
    t record;
    reason text;
    passed integer := 0;
BEGIN
    IF (SELECT COUNT(*) FROM documents) <> 30
       OR (SELECT COUNT(*) FROM approvals) <> 15
       OR NOT EXISTS (SELECT FROM documents WHERE document_id = 6 AND status = 'DRAFT')
    THEN
        RAISE EXCEPTION 'Expected the unchanged Phase 3 seed data';
    END IF;

    -- Match both SQLSTATE and a distinguishing fragment of the actual error.
    -- 23001 = restrict, 23502 = null, 23503 = FK, 23505 = unique, 23514 = check.
    FOR t IN SELECT * FROM (VALUES
        ('K01', '23503', 'fk_link_supplier',
         $q$INSERT INTO company_suppliers VALUES (1,9999)$q$),
        ('K02', '23503', 'fk_extraction_document',
         $q$INSERT INTO extraction_results(result_id,document_id,engine)
            OVERRIDING SYSTEM VALUE VALUES (-1,9999,'Test OCR')$q$),
        ('K03', '23505', 'company_suppliers_pkey',
         $q$INSERT INTO company_suppliers VALUES (1,1)$q$),
        ('K04', '23505', 'invoice_items_pkey',
         $q$INSERT INTO invoice_items VALUES (6,1,'Duplicate line',1,1)$q$),
        ('K05', '23505', 'po_items_pkey',
         $q$INSERT INTO po_items VALUES (30,1,'Duplicate line',1,1)$q$),
        ('K06', '23505', 'employees_email_key',
         $q$UPDATE employees SET email='mona@reed.example' WHERE employee_id=3$q$),
        ('K07', '23502', 'description',
         $q$UPDATE invoice_items SET description=NULL WHERE invoice_id=6$q$),
        ('K08', '23001', 'fk_employee_company',
         $q$DELETE FROM companies WHERE company_id=1$q$),

        ('V01', '23514', 'quantity_check',
         $q$UPDATE invoice_items SET quantity=0 WHERE invoice_id=6$q$),
        ('V02', '23514', 'quantity_check',
         $q$UPDATE po_items SET quantity=-1 WHERE po_id=30$q$),
        ('V03', '23514', 'unit_price_check',
         $q$UPDATE po_items SET unit_price=-0.01 WHERE po_id=30$q$),
        ('V04', '23514', 'tax_amount_check',
         $q$UPDATE invoices SET tax_amount=-1 WHERE invoice_id=6$q$),
        ('V05', '23514', 'total_amount_check',
         $q$UPDATE invoices SET total_amount='NaN' WHERE invoice_id=6$q$),
        ('V06', '23514', 'currency_check',
         $q$UPDATE invoices SET currency='egp' WHERE invoice_id=6$q$),
        ('V07', '23514', 'confidence_score_check',
         $q$UPDATE extraction_results SET confidence_score=100.01 WHERE document_id=6$q$),
        ('V08', '23514', 'similarity_score_check',
         $q$INSERT INTO duplicate_flags VALUES (1,4,-1)$q$),
        ('V09', '23514', 'match_score_check',
         $q$UPDATE invoice_po_matches SET match_score=101 WHERE invoice_id=4$q$),
        ('V10', '23514', 'different_documents',
         $q$INSERT INTO duplicate_flags VALUES (4,4,100)$q$),
        ('V11', '23514', 'employees_role_check',
         $q$UPDATE employees SET role='OWNER' WHERE employee_id=4$q$),
        ('V12', '23514', 'line_no_check',
         $q$INSERT INTO invoice_items VALUES (6,0,'Invalid position',1,0)$q$),
        ('V13', '23514', 'description_check',
         $q$UPDATE po_items SET description='   ' WHERE po_id=30$q$),

        ('C01', '23514', 'requires an active administrator',
         $q$INSERT INTO companies(company_id,name,tax_number)
            OVERRIDING SYSTEM VALUE VALUES (-1,'Test company','TEST-C')$q$),
        ('C02', '23514', 'requires an active administrator',
         $q$UPDATE employees SET is_active=false WHERE employee_id=1$q$),
        ('C03', '23514', 'change to employees',
         $q$UPDATE employees SET company_id=2 WHERE employee_id=3$q$),
        ('C04', '23514', 'requires a company link',
         $q$INSERT INTO suppliers(supplier_id,name,tax_number)
            OVERRIDING SYSTEM VALUE VALUES (-1,'Test vendor','TEST-S')$q$),
        ('C05', '23514', 'requires a company link',
         $q$DELETE FROM company_suppliers WHERE supplier_id=2 AND company_id=1$q$),
        ('C06', '23514', 'used by a document',
         $q$DELETE FROM company_suppliers WHERE supplier_id=1 AND company_id=1$q$),
        ('C07', '23514', 'read-only',
         $q$UPDATE suppliers SET city='Test' WHERE supplier_id=1$q$),
        ('C08', '23514', 'not linked',
         $q$UPDATE invoices SET supplier_id=10 WHERE invoice_id=6$q$),
        ('C09', '23514', 'different companies',
         $q$INSERT INTO duplicate_flags VALUES (11,4,90)$q$),
        ('C10', '23514', 'same company and supplier',
         $q$INSERT INTO invoice_po_matches VALUES (1,17,90)$q$),
        ('C11', '23514', 'same company and supplier',
         $q$INSERT INTO invoice_po_matches VALUES (1,8,90)$q$),

        ('D01', '23514', 'Missing subtype',
         $q$INSERT INTO documents(document_id,file_name,file_type,file_path,doc_type,uploaded_by)
            OVERRIDING SYSTEM VALUE VALUES (-1,'test.pdf','application/pdf','test/missing','INVOICE',3)$q$),
        ('D02', '23514', 'draft of type PURCHASE_ORDER',
         $q$INSERT INTO purchase_orders(po_id,supplier_id) VALUES (6,1)$q$),
        ('D03', '23514', 'Missing subtype',
         $q$DELETE FROM invoice_items WHERE invoice_id=6; DELETE FROM invoices WHERE invoice_id=6$q$),
        ('D04', '23514', 'are fixed',
         $q$UPDATE documents SET uploaded_by=11 WHERE document_id=6$q$),
        ('D05', '23514', 'are fixed',
         $q$UPDATE documents SET doc_type='INVOICE' WHERE document_id=30$q$),
        ('D06', '23514', 'complete fields',
         $q$UPDATE documents SET status='IN_REVIEW' WHERE document_id=26$q$),
        ('D07', '23514', 'at least one line',
         $q$DELETE FROM po_items WHERE po_id=30; UPDATE documents SET status='IN_REVIEW' WHERE document_id=30$q$),
        ('D08', '23514', 'must be a draft',
         $q$UPDATE invoices SET total_amount=0 WHERE invoice_id=4$q$),
        ('D09', '23514', 'must be a draft',
         $q$DELETE FROM po_items WHERE po_id=9$q$),
        ('D10', '23514', 'Invalid document change',
         $q$UPDATE documents SET status='APPROVED' WHERE document_id=4$q$),

        ('R01', '23514', 'active reviewer',
         $q$INSERT INTO approvals VALUES (4,1,'APPROVED')$q$),
        ('R02', '23514', 'active reviewer',
         $q$INSERT INTO approvals VALUES (4,6,'APPROVED')$q$),
        ('R03', '23514', 'active reviewer',
         $q$UPDATE employees SET is_active=false WHERE employee_id=2;
            INSERT INTO approvals VALUES (4,2,'APPROVED')$q$),
        ('R04', '23514', 'different employee',
         $q$UPDATE employees SET role='REVIEWER' WHERE employee_id=4;
            INSERT INTO approvals VALUES (4,4,'APPROVED')$q$),
        ('R05', '23514', 'open review',
         $q$INSERT INTO approvals VALUES (6,2,'APPROVED')$q$),
        ('R06', '23514', 'Resolve blocking',
         $q$INSERT INTO approvals VALUES (5,2,'APPROVED')$q$),
        ('R07', '23514', 'suspected duplicates',
         $q$INSERT INTO approvals VALUES (22,10,'APPROVED')$q$),
        ('R08', '23514', 'suspected duplicates',
         $q$UPDATE duplicate_flags SET status='CONFIRMED' WHERE duplicate_document_id=22;
            INSERT INTO approvals VALUES (22,10,'APPROVED')$q$),
        ('R09', '23505', 'one_final_decision',
         $q$UPDATE employees SET role='REVIEWER' WHERE employee_id=3;
            INSERT INTO approvals VALUES (1,3,'REJECTED')$q$),
        ('R10', '23514', 'change to approvals',
         $q$UPDATE approvals SET decision='REJECTED' WHERE document_id=1$q$),
        ('R11', '23514', 'change to approvals',
         $q$DELETE FROM approvals WHERE document_id=1$q$),
        ('R12', '23514', 'Review is closed',
         $q$INSERT INTO duplicate_flags VALUES (4,1,100)$q$)
    ) AS cases(id, expected, fragment, command)
    LOOP
        BEGIN
            EXECUTE t.command;
            -- Force deferred checks before leaving this case.
            SET CONSTRAINTS ALL IMMEDIATE;
            RAISE EXCEPTION '% accepted an invalid change', t.id;
        EXCEPTION WHEN integrity_constraint_violation THEN
            GET STACKED DIAGNOSTICS reason = MESSAGE_TEXT;
            IF SQLSTATE <> t.expected OR position(t.fragment IN reason) = 0 THEN
                RAISE EXCEPTION '% expected % (%) but got % (%)',
                    t.id, t.expected, t.fragment, SQLSTATE, reason;
            END IF;
            RAISE NOTICE 'PASS % (%)', t.id, SQLSTATE;
            passed := passed + 1;
        END;
    END LOOP;

    -- P01. Both score endpoints and a free item with a fractional quantity are legal.
    UPDATE extraction_results SET confidence_score=0 WHERE document_id=6;
    UPDATE extraction_results SET confidence_score=100 WHERE document_id=16;
    INSERT INTO invoice_items VALUES (6,4,'Free sample',0.5,0);
    IF NOT EXISTS (SELECT FROM extraction_results WHERE document_id=6 AND confidence_score=0)
       OR NOT EXISTS (SELECT FROM extraction_results WHERE document_id=16 AND confidence_score=100)
       OR NOT EXISTS (SELECT FROM invoice_items WHERE invoice_id=6 AND line_no=4 AND unit_price=0)
    THEN RAISE EXCEPTION 'P01 boundary values missing'; END IF;

    -- P02. Submit a valid draft. P03. Reject a document with an open issue.
    -- P04. Dismiss a flag and approve the suspected copy.
    UPDATE documents SET status='IN_REVIEW' WHERE document_id=6;
    INSERT INTO approvals VALUES (6,2,'APPROVED');
    INSERT INTO approvals VALUES (5,2,'REJECTED');
    UPDATE duplicate_flags SET status='DISMISSED' WHERE duplicate_document_id=22;
    INSERT INTO approvals VALUES (22,10,'APPROVED');
    SET CONSTRAINTS ALL IMMEDIATE;
    IF (SELECT COUNT(*) FROM documents d JOIN approvals a USING(document_id)
        WHERE d.document_id IN (5,6,22) AND d.status = a.decision
        AND d.status = CASE WHEN d.document_id=5 THEN 'REJECTED' ELSE 'APPROVED' END) <> 3
    THEN RAISE EXCEPTION 'P02-P04 status and decision mismatch'; END IF;
    RAISE NOTICE 'PASS P01-P04';
    RAISE NOTICE 'Integrity checks passed: % expected rejections and 4 positive controls', passed;
END;
$tests$;

ROLLBACK;
