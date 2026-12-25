-- DocFlow AI | Phase 3 | 267 synthetic rows
-- Run after 01_schema.sql. The sample paths and OCR output are illustrative.
-- All addresses, tax references, names and transactions are fictional.
BEGIN;
SET LOCAL search_path TO public;
SET LOCAL TIME ZONE 'Africa/Cairo';

-- Fixed example IDs make the cross-references below easy to follow.
-- Refuse a populated schema. Reset only these empty identity generators
-- transactionally, so even a retry after a rolled-back load is reproducible.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM companies) OR EXISTS (SELECT 1 FROM suppliers) THEN
        RAISE EXCEPTION 'Load this fixture only into a fresh DocFlow schema';
    END IF;
END;
$$;
ALTER TABLE companies ALTER COLUMN company_id RESTART WITH 1;
ALTER TABLE employees ALTER COLUMN employee_id RESTART WITH 1;
ALTER TABLE suppliers ALTER COLUMN supplier_id RESTART WITH 1;
ALTER TABLE documents ALTER COLUMN document_id RESTART WITH 1;
ALTER TABLE extraction_results ALTER COLUMN result_id RESTART WITH 1;
ALTER TABLE validation_issues ALTER COLUMN issue_id RESTART WITH 1;

-- 1. Three companies, each with an admin, a reviewer and two uploaders.
INSERT INTO companies (name, tax_number, email, created_at) VALUES
    ('Reed Lantern Studios', 'DEMO-C01', 'office@reed.example', '2026-01-05 09:00'),
    ('Copper Dune Design',   'DEMO-C02', 'office@dune.example', '2026-01-06 09:00'),
    ('Harbor Kite Workshops','DEMO-C03', 'office@harbor.example', '2026-01-07 09:00');

-- Verified Argon2id hashes of independent random throwaway passwords.
-- Provision demo login passwords separately when authentication is implemented.
INSERT INTO employees (company_id, full_name, email, role, password_hash) VALUES
    (1, 'Mona Ehab', 'mona@reed.example', 'ADMIN',
     '$argon2id$v=19$m=65536,t=3,p=4$IWBrhltK3DgWlLJPNxvuTA$cU/xOdxxGvIxJEPlvKEKmmkypZ2G5eTl1tkDNQAZqtY'),
    (1, 'Omar Adel', 'omar@reed.example', 'REVIEWER',
     '$argon2id$v=19$m=65536,t=3,p=4$eAeyy9LE/CO0rFPviAhCqg$JZ2oIe++ejFJQ22jyzMWSd3Bdtdet/ySnzdr1lfjSVA'),
    (1, 'Hana Sami', 'hana@reed.example', 'UPLOADER',
     '$argon2id$v=19$m=65536,t=3,p=4$/8xAxfcwt0Fk+wdzYLRk5Q$29gfvJ8D2iT67h66MrrjlPjNYV9NsJTeQI+EQ6r8VtE'),
    (1, 'Youssef Tarek', 'youssef@reed.example', 'UPLOADER',
     '$argon2id$v=19$m=65536,t=3,p=4$MbV9Yt43FLKVKziEd62t5Q$F86A2HkD5LJliHoPRfr/USM+c9bJsO0pYd0nQvNHGtc'),
    (2, 'Nour Hatem', 'nour@dune.example', 'ADMIN',
     '$argon2id$v=19$m=65536,t=3,p=4$KGE/s+zKHbXXjBo7YhrpvQ$v84i989eb1jspBDgBuGFe3P/5JQgUvTr5hMsPwrsKj0'),
    (2, 'Salma Mostafa', 'salma@dune.example', 'REVIEWER',
     '$argon2id$v=19$m=65536,t=3,p=4$1z4IDUhY+eksr40A8IfS4w$t3o1k8Hypj+hiZw3XgR9xW6IQqTpK/VTN4YSm0DPuLg'),
    (2, 'Karim Ali', 'karim@dune.example', 'UPLOADER',
     '$argon2id$v=19$m=65536,t=3,p=4$81Xj5nFAVsxscmHj8Td6dw$znK4WP+6nL9FQ5aZ85DMq9MNXYYHT2d4FSaoVaHeiH0'),
    (2, 'Farida Hany', 'farida@dune.example', 'UPLOADER',
     '$argon2id$v=19$m=65536,t=3,p=4$tR2cKxCu2esWmkTcIns7kw$iiLfWeT3LsKSlUUuXSaHQOJ80CMImL4hXfJ/w98LxDU'),
    (3, 'Amr Nabil', 'amr@harbor.example', 'ADMIN',
     '$argon2id$v=19$m=65536,t=3,p=4$KgCVlFVud0zEtnsBR+TNww$zQRhS1Ere6TOsXy7UR/Fkws/XKp2SBKHdXg2+kOl5r8'),
    (3, 'Laila Hassan', 'laila@harbor.example', 'REVIEWER',
     '$argon2id$v=19$m=65536,t=3,p=4$5e3bKK1zfJ3iVejo8L3o8w$oMYYhFSHi/MyJI05Bj2DQBX+nng9NmGTBZC0Ed8wRTc'),
    (3, 'Malek Sherif', 'malek@harbor.example', 'UPLOADER',
     '$argon2id$v=19$m=65536,t=3,p=4$JbgipuBtDio6WnnisaHwsA$Fmx+LO01GI9fXWjeE5uGG1rcI4Z7RFvezn86ROJMWSA'),
    (3, 'Yara Ziad', 'yara@harbor.example', 'UPLOADER',
     '$argon2id$v=19$m=65536,t=3,p=4$c4tp8akalSqBH/teYhC6gA$ciIq7SFE1S5axAjNzR7I9MMerHSX1l3KEDAIs394kcU');

UPDATE employees e SET created_at = c.created_at + interval '30 minutes'
FROM companies c WHERE c.company_id = e.company_id;

INSERT INTO suppliers (name, tax_number, email, street, city, country) VALUES
    ('Blue Papyrus Paper', 'DEMO-S01', 'sales@papyrus.example', '11 Sample Lane', 'Cairo', 'Egypt'),
    ('Mint Desk Works', 'DEMO-S02', 'sales@mint.example', '22 Sample Lane', 'Giza', 'Egypt'),
    ('Quartz Byte Supplies', 'DEMO-S03', 'sales@quartz.example', '33 Sample Lane', 'Alexandria', 'Egypt'),
    ('Orchid Parcel', 'DEMO-S04', 'sales@orchid.example', '44 Sample Lane', 'Tanta', 'Egypt'),
    ('Amber Loom Textiles', 'DEMO-S05', 'sales@loom.example', '55 Sample Lane', 'Mahalla', 'Egypt'),
    ('Palm Circuit', 'DEMO-S06', 'sales@palm.example', '66 Sample Lane', 'Cairo', 'Egypt'),
    ('Kite Lamp Works', 'DEMO-S07', 'sales@lamp.example', '77 Sample Lane', 'Banha', 'Egypt'),
    ('Cedar Crates', 'DEMO-S08', 'sales@cedar.example', '88 Sample Lane', 'Damietta', 'Egypt'),
    ('Glass River Print', 'DEMO-S09', 'sales@river.example', '99 Sample Lane', 'Aswan', 'Egypt'),
    ('Indigo Workshop Tools', 'DEMO-S10', 'sales@indigo.example', '10 Sample Lane', 'Mansoura', 'Egypt');

INSERT INTO company_suppliers (company_id, supplier_id) VALUES
    (1,1), (1,2), (1,3), (1,4), (1,5),
    (2,1), (2,3), (2,6), (2,7), (2,8),
    (3,1), (3,4), (3,6), (3,9), (3,10);

-- 2. Each company has six invoices followed by four orders.
-- IDs 1-10, 11-20 and 21-30 belong to companies 1, 2 and 3 respectively.
-- Upload orders before the corresponding invoices in the example timeline.
INSERT INTO documents (file_name, file_type, file_path, doc_type, uploaded_at, uploaded_by)
SELECT CASE WHEN slot <= 6 THEN 'invoice-' ELSE 'order-' END || id || '.pdf',
       'application/pdf', 'demo/company-' || company || '/doc-' || id || '.pdf',
       CASE WHEN slot <= 6 THEN 'INVOICE' ELSE 'PURCHASE_ORDER' END,
       timestamptz '2026-02-01 09:00+02'
           + (company * 10 + slot + CASE WHEN slot <= 6 THEN 10 ELSE 0 END) * interval '1 day',
       4 * company - (slot % 2)
FROM (
    SELECT id, (id - 1) / 10 + 1 AS company, (id - 1) % 10 + 1 AS slot
    FROM generate_series(1, 30) AS g(id)
) batch ORDER BY id;

-- Preserve actual repeated references on 2 and 22. The similar-looking
-- invoice 12 has a distinct number. Draft 26 still needs its number and date.
INSERT INTO invoices (invoice_id, supplier_id, invoice_number, invoice_date, due_date, currency)
SELECT id, vendor,
       CASE WHEN id <> 26 THEN 'INV-26-' || lpad(reference::text, 4, '0') END,
       CASE WHEN id <> 26 THEN issued END, issued + 30,
       CASE WHEN id IN (4,14,24) THEN 'USD' ELSE 'EGP' END
FROM (VALUES
    (1,1,1), (2,1,1), (3,2,3), (4,3,4), (5,2,5), (6,4,6),
    (11,1,11), (12,1,12), (13,3,13), (14,6,14), (15,3,15), (16,7,16),
    (21,1,21), (22,1,21), (23,4,23), (24,6,24), (25,4,25), (26,9,26)
) refs(id, vendor, reference)
JOIN (SELECT document_id, uploaded_at::date - 1 AS issued FROM documents) d
    ON d.document_id = refs.reference;

INSERT INTO purchase_orders (po_id, supplier_id, po_number, order_date, delivery_date, currency)
SELECT id, vendor, 'PO-26-' || lpad(id::text, 4, '0'), uploaded_at::date - 1,
       uploaded_at::date + 14, CASE WHEN id IN (9,19,29) THEN 'USD' ELSE 'EGP' END
FROM (VALUES
    (7,1), (8,2), (9,3), (10,5),
    (17,1), (18,3), (19,6), (20,8),
    (27,1), (28,4), (29,6), (30,10)
) refs(id, vendor) JOIN documents ON document_id = id;

-- 3. The temporary product list exists only for this statement.
-- Each line uses the document currency. Matched pairs share quantities.
WITH products(vendor, line_no, description, units, price) AS (
    VALUES
        (1,1,'A4 paper ream',10,160), (1,2,'Kraft envelope box',2,85), (1,3,'Index cards',5,25),
        (2,1,'Desk tray',3,150), (2,2,'Pen stand',4,70), (2,3,'Filing rack',2,240),
        (3,1,'USB hub',2,320), (3,2,'Display cable',4,180), (3,3,'Mouse pad',5,80),
        (4,1,'Parcel labels',6,55), (4,2,'Packing tape',8,35), (4,3,'Bubble wrap roll',2,240),
        (5,1,'Canvas metre',12.5,160), (5,2,'Linen metre',4,210), (5,3,'Thread cone',6,50),
        (6,1,'Controller kit',2,900), (6,2,'Adapter',3,450), (6,3,'Sensor pack',5,250),
        (7,1,'LED panel',6,340), (7,2,'Dimmer',2,220), (7,3,'Lamp stand',4,150),
        (8,1,'Wood crate',5,360), (8,2,'Divider',10,65), (8,3,'Corner guard',20,15),
        (9,1,'Brochure pack',3,220), (9,2,'Banner',2,410), (9,3,'Poster',8,75),
        (10,1,'Tool kit',2,1200), (10,2,'Work gloves',5,95), (10,3,'Clamp',6,110)
), headers AS (
    SELECT invoice_id AS id, supplier_id, currency FROM invoices
    UNION ALL
    SELECT po_id, supplier_id, currency FROM purchase_orders
), lines AS (
    SELECT id, line_no, description,
           units * (company_of(id) + CASE WHEN id IN (5,15,25) THEN 1 ELSE 0 END) AS qty,
           CASE WHEN currency = 'USD' THEN price / 50.0 ELSE price END AS cost
    FROM headers JOIN products ON vendor = supplier_id
), inserted_invoices AS (
    INSERT INTO invoice_items (invoice_id, line_no, description, quantity, unit_price)
    SELECT id, line_no, description, qty, cost FROM lines WHERE id % 10 BETWEEN 1 AND 6
)
INSERT INTO po_items (po_id, line_no, description, quantity, unit_price)
SELECT id, line_no, description, qty, cost FROM lines WHERE id % 10 NOT BETWEEN 1 AND 6;

-- A fictional 10% tax and three deliberate 50 EGP discrepancies.
WITH amounts AS (
    SELECT invoice_id, sum(round(quantity * unit_price, 2)) AS net
    FROM invoice_items GROUP BY invoice_id
)
UPDATE invoices i SET subtotal = a.net, tax_amount = round(a.net * 0.10, 2),
    total_amount = a.net + round(a.net * 0.10, 2)
        + CASE WHEN i.invoice_id IN (5,15,25) THEN 50 ELSE 0 END
FROM amounts a WHERE a.invoice_id = i.invoice_id;

UPDATE purchase_orders p SET total_amount = (
    SELECT sum(round(quantity * unit_price, 2)) FROM po_items WHERE po_id = p.po_id
);

-- 4. Thirty simulated extractions and five retries. No OCR service is called.
INSERT INTO extraction_results (document_id, engine, language, confidence_score, raw_text, extracted_at)
SELECT d.document_id, 'Demo OCR', 'en',
       CASE WHEN attempt = 2 THEN 97.50
            WHEN d.document_id IN (3,6,13,16,26) THEN 62.50
            ELSE 90 + (d.document_id % 9) END,
       concat_ws(' ', coalesce(i.invoice_number, p.po_number, 'Unreadable reference'),
                 coalesce(i.currency, p.currency), coalesce(i.total_amount, p.total_amount)),
       d.uploaded_at + attempt * interval '3 minutes'
FROM documents d
LEFT JOIN invoices i ON i.invoice_id = d.document_id
LEFT JOIN purchase_orders p ON p.po_id = d.document_id
CROSS JOIN (VALUES (1), (2)) AS attempts(attempt)
WHERE attempt = 1 OR d.document_id IN (3,6,13,16,26)
ORDER BY d.document_id, attempt;

INSERT INTO validation_issues (document_id, rule_code, field_name, severity, message, is_resolved)
SELECT invoice_id, 'TOTAL_MISMATCH', 'total_amount', 'BLOCKING',
       format('Printed %s EGP, expected %s EGP.', total_amount, subtotal + tax_amount), false
FROM invoices WHERE invoice_id IN (5,15,25);

INSERT INTO validation_issues (document_id, rule_code, field_name, severity, message, is_resolved) VALUES
    (3, 'LOW_CONFIDENCE', 'invoice_number', 'WARNING', 'Reference checked against the second pass.', true),
    (6, 'LOW_CONFIDENCE', 'invoice_date', 'WARNING', 'Verify the scanned date.', false),
    (13,'LOW_CONFIDENCE', 'currency', 'WARNING', 'Confirmed EGP on retry.', true),
    (16,'LOW_CONFIDENCE', 'supplier_id', 'WARNING', 'Confirm supplier name.', false),
    (26,'MISSING_FIELD', 'invoice_number', 'BLOCKING', 'Enter the missing invoice reference.', false),
    (26,'MISSING_FIELD', 'invoice_date', 'BLOCKING', 'Enter the issue date.', false),
    (4, 'CHECK_CURRENCY', 'currency', 'WARNING', 'Reviewer verified USD.', true),
    (14,'CHECK_CURRENCY', 'currency', 'WARNING', 'Confirm USD pricing.', false),
    (29,'CHECK_CURRENCY', 'currency', 'WARNING', 'Order currency confirmed.', true);

-- Four drafts remain. The other 26 go through the normal submission guard.
UPDATE documents SET status = 'IN_REVIEW' WHERE document_id NOT IN (6,16,26,30);

INSERT INTO duplicate_flags
    (original_document_id, duplicate_document_id, similarity_score, status, detected_at) VALUES
    (1,2,100,'CONFIRMED','2026-03-20 10:00'),
    (11,12,94,'DISMISSED','2026-03-20 10:10'),
    (21,22,100,'PENDING','2026-03-20 10:20'),
    (3,5,73,'DISMISSED','2026-03-20 10:30'),
    (13,15,75,'DISMISSED','2026-03-20 10:40');

INSERT INTO invoice_po_matches (invoice_id, po_id, match_score, status, matched_at)
SELECT invoice_id, po_id, score, outcome, timestamptz '2026-03-21 10:00+02'
FROM (VALUES
    (1,7,99,'CONFIRMED'), (3,8,98,'CONFIRMED'), (4,9,96,'PENDING'), (5,8,52,'DISMISSED'),
    (11,17,99,'CONFIRMED'), (13,18,97,'CONFIRMED'), (14,19,95,'PENDING'),
    (21,27,99,'CONFIRMED'), (23,28,99,'CONFIRMED'), (24,29,94,'PENDING')
) pairs(invoice_id, po_id, score, outcome);

-- 5. Five decisions per company. The approval trigger closes each review.
INSERT INTO approvals (document_id, reviewer_id, decision, comments, decided_at)
SELECT id, reviewer, outcome, note, timestamptz '2026-03-22 09:00+02' + id * interval '5 minutes'
FROM (VALUES
    (1,2,'APPROVED','Matched to order 7.'),
    (2,2,'REJECTED','Confirmed duplicate of invoice 1.'),
    (3,2,'APPROVED','Reference verified after retry.'),
    (7,2,'APPROVED',NULL), (8,2,'APPROVED',NULL),
    (11,6,'APPROVED',NULL), (12,6,'APPROVED','Separate invoice reference verified.'),
    (13,6,'APPROVED',NULL), (17,6,'APPROVED',NULL), (18,6,'APPROVED',NULL),
    (21,10,'APPROVED','Original retained.'), (23,10,'APPROVED',NULL),
    (27,10,'APPROVED',NULL), (28,10,'APPROVED',NULL),
    (29,10,'APPROVED','USD values checked.')
) decisions(id, reviewer, outcome, note);

COMMIT;
