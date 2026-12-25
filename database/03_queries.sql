-- DocFlow AI | Phase 5 | PostgreSQL reports
-- Run this file in a fresh session after 01_schema.sql and 02_seed.sql.
-- Adjust the five values below for a different company or upload period.
-- Example: 1, DATE '2026-02-01', DATE '2026-02-28', 1, 'INVOICE'.
-- Both dates are inclusive in Cairo. NULL leaves an optional filter open.
-- The temporary view belongs to this session only. No business data changes.
BEGIN ISOLATION LEVEL REPEATABLE READ;
SET LOCAL TIME ZONE 'Africa/Cairo';

CREATE TEMP VIEW report_documents AS
WITH filters AS (
    SELECT 1::integer AS company_id,
           NULL::date AS start_date,
           NULL::date AS end_date,
           NULL::integer AS supplier_id,
           NULL::text AS doc_type
)
SELECT d.document_id, d.doc_type, d.status, d.uploaded_at, d.uploaded_by,
       e.full_name AS uploader, s.supplier_id, s.name AS supplier,
       COALESCE(i.currency, p.currency) AS currency,
       COALESCE(i.total_amount, p.total_amount) AS total_amount
FROM documents d
JOIN employees e ON e.employee_id = d.uploaded_by
JOIN filters f ON f.company_id = e.company_id
LEFT JOIN invoices i ON i.invoice_id = d.document_id
LEFT JOIN purchase_orders p ON p.po_id = d.document_id
JOIN suppliers s ON s.supplier_id = COALESCE(i.supplier_id, p.supplier_id)
WHERE (f.start_date IS NULL OR d.uploaded_at >= f.start_date)
  AND (f.end_date IS NULL OR d.uploaded_at < f.end_date + 1)
  AND (f.supplier_id IS NULL OR s.supplier_id = f.supplier_id)
  AND (f.doc_type IS NULL OR d.doc_type = f.doc_type);

-- Each named SELECT also runs in the admin dashboard. There, report_documents
-- comes from the authenticated company's filtered query. document_ids drives
-- the drill-down and contains each contributing document only once per row.

-- report: activity
-- 1. Which uploaders have documents waiting for review?
SELECT uploader, doc_type,
       COUNT(*) AS documents,
       COUNT(*) FILTER (WHERE status = 'DRAFT') AS drafts,
       COUNT(*) FILTER (WHERE status = 'IN_REVIEW') AS in_review,
       COUNT(*) FILTER (WHERE status = 'APPROVED') AS approved,
       COUNT(*) FILTER (WHERE status = 'REJECTED') AS rejected,
       ARRAY_AGG(document_id ORDER BY document_id) AS document_ids
FROM report_documents
GROUP BY uploaded_by, uploader, doc_type
ORDER BY in_review DESC, uploader, uploaded_by, doc_type;

-- report: spending
-- 2. What value was approved for each supplier? Orders and invoices are
-- separate measures. Sum headers directly so extra lines cannot inflate value.
SELECT supplier, doc_type, currency,
       COUNT(*) AS documents,
       SUM(total_amount) AS approved_total,
       ROUND(AVG(total_amount), 2) AS average_value,
       ARRAY_AGG(document_id ORDER BY document_id) AS document_ids
FROM report_documents
WHERE status = 'APPROVED'
GROUP BY supplier_id, supplier, doc_type, currency
ORDER BY currency, doc_type, approved_total DESC, supplier, supplier_id;

-- report: issues
-- 3. Which validation rules still need attention on open documents?
-- Multiple findings can affect different lines of the same document.
SELECT v.severity, v.rule_code,
       COUNT(*) AS findings,
       COUNT(DISTINCT r.document_id) AS affected_documents,
       ARRAY_AGG(DISTINCT r.document_id ORDER BY r.document_id) AS document_ids
FROM report_documents r
JOIN validation_issues v ON v.document_id = r.document_id
WHERE NOT v.is_resolved AND r.status IN ('DRAFT', 'IN_REVIEW')
GROUP BY v.severity, v.rule_code
ORDER BY v.severity, findings DESC, v.rule_code;

-- report: extraction
-- 4. How many attempts did each engine make and how often was text missing?
-- Confidence is averaged over scored attempts only. A missing score stays NULL.
SELECT x.engine,
       COUNT(DISTINCT r.document_id) AS documents,
       COUNT(*) AS attempts,
       COUNT(*) FILTER (WHERE NULLIF(BTRIM(x.raw_text), '') IS NULL) AS no_text,
       COUNT(x.confidence_score) AS scored_attempts,
       ROUND(AVG(x.confidence_score), 2) AS avg_confidence,
       ARRAY_AGG(DISTINCT r.document_id ORDER BY r.document_id) AS document_ids
FROM report_documents r
JOIN extraction_results x ON x.document_id = r.document_id
GROUP BY x.engine
ORDER BY attempts DESC, x.engine;

-- report: duplicates
-- 5. How many suspected copies are pending, confirmed or dismissed?
-- Apply the upload filters to the suspected copy, even for an older original.
SELECT r.doc_type, f.status AS flag_status,
       COUNT(*) AS comparisons,
       COUNT(DISTINCT f.duplicate_document_id) AS suspected_copies,
       ROUND(AVG(f.similarity_score), 2) AS avg_similarity,
       ARRAY_AGG(DISTINCT r.document_id ORDER BY r.document_id) AS document_ids
FROM report_documents r
JOIN duplicate_flags f ON f.duplicate_document_id = r.document_id
GROUP BY r.doc_type, f.status
ORDER BY CASE f.status WHEN 'PENDING' THEN 1 WHEN 'CONFIRMED' THEN 2 ELSE 3 END, r.doc_type;

-- report: matching
-- 6. Which submitted documents still lack a confirmed counterpart?
-- Count a document just once. A confirmed pair takes priority over pending
-- proposals. A document with only dismissed pairs has no active match.
WITH coverage AS (
    SELECT r.document_id, r.doc_type, r.supplier_id, r.supplier,
           CASE WHEN BOOL_OR(m.status = 'CONFIRMED') THEN 'CONFIRMED'
                WHEN BOOL_OR(m.status = 'PENDING') THEN 'PENDING'
                ELSE 'UNMATCHED' END AS match_status
    FROM report_documents r
    LEFT JOIN invoice_po_matches m
        ON m.invoice_id = r.document_id OR m.po_id = r.document_id
    WHERE r.status IN ('IN_REVIEW', 'APPROVED')
    GROUP BY r.document_id, r.doc_type, r.supplier_id, r.supplier
)
SELECT supplier, doc_type,
       COUNT(*) AS documents,
       COUNT(*) FILTER (WHERE match_status = 'CONFIRMED') AS confirmed,
       COUNT(*) FILTER (WHERE match_status = 'PENDING') AS pending,
       COUNT(*) FILTER (WHERE match_status = 'UNMATCHED') AS unmatched,
       ARRAY_AGG(document_id ORDER BY document_id) AS document_ids
FROM coverage
GROUP BY supplier_id, supplier, doc_type
ORDER BY unmatched DESC, pending DESC, supplier, supplier_id, doc_type;

-- report: decisions
-- 7. How many decisions did each reviewer make on these uploads?
-- Elapsed time includes drafting. There is no submission timestamp.
SELECT e.full_name AS reviewer, r.doc_type,
       COUNT(*) AS decisions,
       COUNT(*) FILTER (WHERE a.decision = 'APPROVED') AS approved,
       COUNT(*) FILTER (WHERE a.decision = 'REJECTED') AS rejected,
       ROUND(AVG(EXTRACT(EPOCH FROM a.decided_at - r.uploaded_at)) / 3600, 2) AS avg_hours,
       ARRAY_AGG(r.document_id ORDER BY r.document_id) AS document_ids
FROM report_documents r
JOIN approvals a ON a.document_id = r.document_id
JOIN employees e ON e.employee_id = a.reviewer_id
GROUP BY e.employee_id, e.full_name, r.doc_type
ORDER BY decisions DESC, reviewer, e.employee_id, r.doc_type;

-- end reports
DROP VIEW pg_temp.report_documents;
COMMIT;
