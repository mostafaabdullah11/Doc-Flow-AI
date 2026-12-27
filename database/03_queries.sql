USE docflow_ai;
SET SESSION time_zone = '+02:00'; -- Cairo offset for the example dates.
SET SESSION group_concat_max_len = 1048576;
-- Change these filters before running the seven reports.
SET @company_id = 1;
SET @start_date = NULL;
SET @end_date = NULL;
SET @supplier_id = NULL;
SET @doc_type = NULL;

DROP TEMPORARY TABLE IF EXISTS report_documents;

CREATE TEMPORARY TABLE report_documents AS
SELECT d.document_id, d.doc_type, d.status, d.uploaded_at, d.uploaded_by,
       e.full_name AS uploader, s.supplier_id, s.name AS supplier,
       COALESCE(i.currency, p.currency) AS currency,
       COALESCE(i.total_amount, p.total_amount) AS total_amount
FROM documents d
JOIN employees e ON e.employee_id = d.uploaded_by
LEFT JOIN invoices i ON i.invoice_id = d.document_id
LEFT JOIN purchase_orders p ON p.po_id = d.document_id
JOIN suppliers s ON s.supplier_id = COALESCE(i.supplier_id, p.supplier_id)
WHERE e.company_id = @company_id
  AND (@start_date IS NULL OR d.uploaded_at >= @start_date)
  AND (@end_date IS NULL OR d.uploaded_at < DATE_ADD(@end_date, INTERVAL 1 DAY))
  AND (@supplier_id IS NULL OR s.supplier_id = @supplier_id)
  AND (@doc_type IS NULL OR d.doc_type = @doc_type);

-- Each query uses the filtered company documents. document_ids lists the contributing records.

-- report: activity
-- 1. Which uploaders have documents waiting for review?
SELECT uploader, doc_type,
       COUNT(*) AS documents,
       COUNT(CASE WHEN status = 'DRAFT' THEN 1 END) AS drafts,
       COUNT(CASE WHEN status = 'IN_REVIEW' THEN 1 END) AS in_review,
       COUNT(CASE WHEN status = 'APPROVED' THEN 1 END) AS approved,
       COUNT(CASE WHEN status = 'REJECTED' THEN 1 END) AS rejected,
       GROUP_CONCAT(document_id ORDER BY document_id SEPARATOR ',') AS document_ids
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
       GROUP_CONCAT(document_id ORDER BY document_id SEPARATOR ',') AS document_ids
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
       GROUP_CONCAT(DISTINCT r.document_id ORDER BY r.document_id SEPARATOR ',') AS document_ids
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
       COUNT(CASE WHEN NULLIF(TRIM(x.raw_text), '') IS NULL THEN 1 END) AS no_text,
       COUNT(x.confidence_score) AS scored_attempts,
       ROUND(AVG(x.confidence_score), 2) AS avg_confidence,
       GROUP_CONCAT(DISTINCT r.document_id ORDER BY r.document_id SEPARATOR ',') AS document_ids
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
       GROUP_CONCAT(DISTINCT r.document_id ORDER BY r.document_id SEPARATOR ',') AS document_ids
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
           CASE WHEN MAX(m.status = 'CONFIRMED') THEN 'CONFIRMED'
                WHEN MAX(m.status = 'PENDING') THEN 'PENDING'
                ELSE 'UNMATCHED' END AS match_status
    FROM report_documents r
    LEFT JOIN invoice_po_matches m
        ON m.invoice_id = r.document_id OR m.po_id = r.document_id
    WHERE r.status IN ('IN_REVIEW', 'APPROVED')
    GROUP BY r.document_id, r.doc_type, r.supplier_id, r.supplier
)
SELECT supplier, doc_type,
       COUNT(*) AS documents,
       COUNT(CASE WHEN match_status = 'CONFIRMED' THEN 1 END) AS confirmed,
       COUNT(CASE WHEN match_status = 'PENDING' THEN 1 END) AS pending,
       COUNT(CASE WHEN match_status = 'UNMATCHED' THEN 1 END) AS unmatched,
       GROUP_CONCAT(document_id ORDER BY document_id SEPARATOR ',') AS document_ids
FROM coverage
GROUP BY supplier_id, supplier, doc_type
ORDER BY unmatched DESC, pending DESC, supplier, supplier_id, doc_type;

-- report: decisions
-- 7. How many decisions did each reviewer make on these uploads?
-- Elapsed time includes drafting. There is no submission timestamp.
SELECT e.full_name AS reviewer, r.doc_type,
       COUNT(*) AS decisions,
       COUNT(CASE WHEN a.decision = 'APPROVED' THEN 1 END) AS approved,
       COUNT(CASE WHEN a.decision = 'REJECTED' THEN 1 END) AS rejected,
       ROUND(AVG(TIMESTAMPDIFF(MICROSECOND, r.uploaded_at, a.decided_at)) / 3600000000, 2) AS avg_hours,
       GROUP_CONCAT(r.document_id ORDER BY r.document_id SEPARATOR ',') AS document_ids
FROM report_documents r
JOIN approvals a ON a.document_id = r.document_id
JOIN employees e ON e.employee_id = a.reviewer_id
GROUP BY e.employee_id, e.full_name, r.doc_type
ORDER BY decisions DESC, reviewer, e.employee_id, r.doc_type;

-- end reports
DROP TEMPORARY TABLE report_documents;
