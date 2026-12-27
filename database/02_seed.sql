-- Run once after 01_schema.sql on a fresh database.
-- Synthetic data only. If an unexpected statement fails, use ROLLBACK.
USE docflow_ai;
SET SESSION time_zone = '+02:00';
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,ONLY_FULL_GROUP_BY,NO_ENGINE_SUBSTITUTION,ERROR_FOR_DIVISION_BY_ZERO';
SET @docflow_previous_safe_updates = @@SESSION.sql_safe_updates;
SET SESSION sql_safe_updates = 0;
START TRANSACTION;

-- 1. Three companies, each with an admin, a reviewer and two uploaders.
INSERT INTO companies (name, tax_number, email, created_at) VALUES
    ('Reed Lantern Studios', 'DEMO-C01', 'office@reed.example', '2026-01-05 09:00:00'),
    ('Copper Dune Design',   'DEMO-C02', 'office@dune.example', '2026-01-06 09:00:00'),
    ('Harbor Kite Workshops','DEMO-C03', 'office@harbor.example', '2026-01-07 09:00:00');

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

UPDATE employees e JOIN companies c ON c.company_id = e.company_id
SET e.created_at = DATE_ADD(c.created_at, INTERVAL 30 MINUTE);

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
INSERT INTO documents (document_id, file_name, file_type, file_path, doc_type, uploaded_at, uploaded_by) VALUES
    (1, 'invoice-1.pdf', 'application/pdf', 'demo/company-1/doc-1.pdf', 'INVOICE', '2026-02-22 09:00:00', 3),
    (2, 'invoice-2.pdf', 'application/pdf', 'demo/company-1/doc-2.pdf', 'INVOICE', '2026-02-23 09:00:00', 4),
    (3, 'invoice-3.pdf', 'application/pdf', 'demo/company-1/doc-3.pdf', 'INVOICE', '2026-02-24 09:00:00', 3),
    (4, 'invoice-4.pdf', 'application/pdf', 'demo/company-1/doc-4.pdf', 'INVOICE', '2026-02-25 09:00:00', 4),
    (5, 'invoice-5.pdf', 'application/pdf', 'demo/company-1/doc-5.pdf', 'INVOICE', '2026-02-26 09:00:00', 3),
    (6, 'invoice-6.pdf', 'application/pdf', 'demo/company-1/doc-6.pdf', 'INVOICE', '2026-02-27 09:00:00', 4),
    (7, 'order-7.pdf', 'application/pdf', 'demo/company-1/doc-7.pdf', 'PURCHASE_ORDER', '2026-02-18 09:00:00', 3),
    (8, 'order-8.pdf', 'application/pdf', 'demo/company-1/doc-8.pdf', 'PURCHASE_ORDER', '2026-02-19 09:00:00', 4),
    (9, 'order-9.pdf', 'application/pdf', 'demo/company-1/doc-9.pdf', 'PURCHASE_ORDER', '2026-02-20 09:00:00', 3),
    (10, 'order-10.pdf', 'application/pdf', 'demo/company-1/doc-10.pdf', 'PURCHASE_ORDER', '2026-02-21 09:00:00', 4),
    (11, 'invoice-11.pdf', 'application/pdf', 'demo/company-2/doc-11.pdf', 'INVOICE', '2026-03-04 09:00:00', 7),
    (12, 'invoice-12.pdf', 'application/pdf', 'demo/company-2/doc-12.pdf', 'INVOICE', '2026-03-05 09:00:00', 8),
    (13, 'invoice-13.pdf', 'application/pdf', 'demo/company-2/doc-13.pdf', 'INVOICE', '2026-03-06 09:00:00', 7),
    (14, 'invoice-14.pdf', 'application/pdf', 'demo/company-2/doc-14.pdf', 'INVOICE', '2026-03-07 09:00:00', 8),
    (15, 'invoice-15.pdf', 'application/pdf', 'demo/company-2/doc-15.pdf', 'INVOICE', '2026-03-08 09:00:00', 7),
    (16, 'invoice-16.pdf', 'application/pdf', 'demo/company-2/doc-16.pdf', 'INVOICE', '2026-03-09 09:00:00', 8),
    (17, 'order-17.pdf', 'application/pdf', 'demo/company-2/doc-17.pdf', 'PURCHASE_ORDER', '2026-02-28 09:00:00', 7),
    (18, 'order-18.pdf', 'application/pdf', 'demo/company-2/doc-18.pdf', 'PURCHASE_ORDER', '2026-03-01 09:00:00', 8),
    (19, 'order-19.pdf', 'application/pdf', 'demo/company-2/doc-19.pdf', 'PURCHASE_ORDER', '2026-03-02 09:00:00', 7),
    (20, 'order-20.pdf', 'application/pdf', 'demo/company-2/doc-20.pdf', 'PURCHASE_ORDER', '2026-03-03 09:00:00', 8),
    (21, 'invoice-21.pdf', 'application/pdf', 'demo/company-3/doc-21.pdf', 'INVOICE', '2026-03-14 09:00:00', 11),
    (22, 'invoice-22.pdf', 'application/pdf', 'demo/company-3/doc-22.pdf', 'INVOICE', '2026-03-15 09:00:00', 12),
    (23, 'invoice-23.pdf', 'application/pdf', 'demo/company-3/doc-23.pdf', 'INVOICE', '2026-03-16 09:00:00', 11),
    (24, 'invoice-24.pdf', 'application/pdf', 'demo/company-3/doc-24.pdf', 'INVOICE', '2026-03-17 09:00:00', 12),
    (25, 'invoice-25.pdf', 'application/pdf', 'demo/company-3/doc-25.pdf', 'INVOICE', '2026-03-18 09:00:00', 11),
    (26, 'invoice-26.pdf', 'application/pdf', 'demo/company-3/doc-26.pdf', 'INVOICE', '2026-03-19 09:00:00', 12),
    (27, 'order-27.pdf', 'application/pdf', 'demo/company-3/doc-27.pdf', 'PURCHASE_ORDER', '2026-03-10 09:00:00', 11),
    (28, 'order-28.pdf', 'application/pdf', 'demo/company-3/doc-28.pdf', 'PURCHASE_ORDER', '2026-03-11 09:00:00', 12),
    (29, 'order-29.pdf', 'application/pdf', 'demo/company-3/doc-29.pdf', 'PURCHASE_ORDER', '2026-03-12 09:00:00', 11),
    (30, 'order-30.pdf', 'application/pdf', 'demo/company-3/doc-30.pdf', 'PURCHASE_ORDER', '2026-03-13 09:00:00', 12);

-- Preserve actual repeated references on 2 and 22. The similar-looking
-- invoice 12 has a distinct number. Draft 26 still needs its number and date.
INSERT INTO invoices (invoice_id, supplier_id, invoice_number, invoice_date, due_date, currency, subtotal, tax_amount, total_amount) VALUES
    (1, 1, 'INV-26-0001', '2026-02-21', '2026-03-23', 'EGP', 1895.00, 189.50, 2084.50),
    (2, 1, 'INV-26-0001', '2026-02-21', '2026-03-23', 'EGP', 1895.00, 189.50, 2084.50),
    (3, 2, 'INV-26-0003', '2026-02-23', '2026-03-25', 'EGP', 1210.00, 121.00, 1331.00),
    (4, 3, 'INV-26-0004', '2026-02-24', '2026-03-26', 'USD', 35.20, 3.52, 38.72),
    (5, 2, 'INV-26-0005', '2026-02-25', '2026-03-27', 'EGP', 2420.00, 242.00, 2712.00),
    (6, 4, 'INV-26-0006', '2026-02-26', '2026-03-28', 'EGP', 1090.00, 109.00, 1199.00),
    (11, 1, 'INV-26-0011', '2026-03-03', '2026-04-02', 'EGP', 3790.00, 379.00, 4169.00),
    (12, 1, 'INV-26-0012', '2026-03-04', '2026-04-03', 'EGP', 3790.00, 379.00, 4169.00),
    (13, 3, 'INV-26-0013', '2026-03-05', '2026-04-04', 'EGP', 3520.00, 352.00, 3872.00),
    (14, 6, 'INV-26-0014', '2026-03-06', '2026-04-05', 'USD', 176.00, 17.60, 193.60),
    (15, 3, 'INV-26-0015', '2026-03-07', '2026-04-06', 'EGP', 5280.00, 528.00, 5858.00),
    (16, 7, 'INV-26-0016', '2026-03-08', '2026-04-07', 'EGP', 6160.00, 616.00, 6776.00),
    (21, 1, 'INV-26-0021', '2026-03-13', '2026-04-12', 'EGP', 5685.00, 568.50, 6253.50),
    (22, 1, 'INV-26-0021', '2026-03-13', '2026-04-12', 'EGP', 5685.00, 568.50, 6253.50),
    (23, 4, 'INV-26-0023', '2026-03-15', '2026-04-14', 'EGP', 3270.00, 327.00, 3597.00),
    (24, 6, 'INV-26-0024', '2026-03-16', '2026-04-15', 'USD', 264.00, 26.40, 290.40),
    (25, 4, 'INV-26-0025', '2026-03-17', '2026-04-16', 'EGP', 4360.00, 436.00, 4846.00),
    (26, 9, NULL, NULL, '2026-04-17', 'EGP', 6240.00, 624.00, 6864.00);

INSERT INTO purchase_orders (po_id, supplier_id, po_number, order_date, delivery_date, currency, total_amount) VALUES
    (7, 1, 'PO-26-0007', '2026-02-17', '2026-03-04', 'EGP', 1895.00),
    (8, 2, 'PO-26-0008', '2026-02-18', '2026-03-05', 'EGP', 1210.00),
    (9, 3, 'PO-26-0009', '2026-02-19', '2026-03-06', 'USD', 35.20),
    (10, 5, 'PO-26-0010', '2026-02-20', '2026-03-07', 'EGP', 3140.00),
    (17, 1, 'PO-26-0017', '2026-02-27', '2026-03-14', 'EGP', 3790.00),
    (18, 3, 'PO-26-0018', '2026-02-28', '2026-03-15', 'EGP', 3520.00),
    (19, 6, 'PO-26-0019', '2026-03-01', '2026-03-16', 'USD', 176.00),
    (20, 8, 'PO-26-0020', '2026-03-02', '2026-03-17', 'EGP', 5500.00),
    (27, 1, 'PO-26-0027', '2026-03-09', '2026-03-24', 'EGP', 5685.00),
    (28, 4, 'PO-26-0028', '2026-03-10', '2026-03-25', 'EGP', 3270.00),
    (29, 6, 'PO-26-0029', '2026-03-11', '2026-03-26', 'USD', 264.00),
    (30, 10, 'PO-26-0030', '2026-03-12', '2026-03-27', 'EGP', 10605.00);

-- 3. Original invoice and purchase order line items.
-- Printed invoice totals include the original 10% fictional tax and three 50 EGP discrepancies.
INSERT INTO invoice_items (invoice_id, line_no, description, quantity, unit_price) VALUES
    (1, 1, 'A4 paper ream', 10, 160), (1, 2, 'Kraft envelope box', 2, 85), (1, 3, 'Index cards', 5, 25),
    (2, 1, 'A4 paper ream', 10, 160), (2, 2, 'Kraft envelope box', 2, 85), (2, 3, 'Index cards', 5, 25),
    (3, 1, 'Desk tray', 3, 150), (3, 2, 'Pen stand', 4, 70), (3, 3, 'Filing rack', 2, 240),
    (4, 1, 'USB hub', 2, 6.4), (4, 2, 'Display cable', 4, 3.6), (4, 3, 'Mouse pad', 5, 1.6),
    (5, 1, 'Desk tray', 6, 150), (5, 2, 'Pen stand', 8, 70), (5, 3, 'Filing rack', 4, 240),
    (6, 1, 'Parcel labels', 6, 55), (6, 2, 'Packing tape', 8, 35), (6, 3, 'Bubble wrap roll', 2, 240),
    (11, 1, 'A4 paper ream', 20, 160), (11, 2, 'Kraft envelope box', 4, 85), (11, 3, 'Index cards', 10, 25),
    (12, 1, 'A4 paper ream', 20, 160), (12, 2, 'Kraft envelope box', 4, 85), (12, 3, 'Index cards', 10, 25),
    (13, 1, 'USB hub', 4, 320), (13, 2, 'Display cable', 8, 180), (13, 3, 'Mouse pad', 10, 80),
    (14, 1, 'Controller kit', 4, 18), (14, 2, 'Adapter', 6, 9), (14, 3, 'Sensor pack', 10, 5),
    (15, 1, 'USB hub', 6, 320), (15, 2, 'Display cable', 12, 180), (15, 3, 'Mouse pad', 15, 80),
    (16, 1, 'LED panel', 12, 340), (16, 2, 'Dimmer', 4, 220), (16, 3, 'Lamp stand', 8, 150),
    (21, 1, 'A4 paper ream', 30, 160), (21, 2, 'Kraft envelope box', 6, 85), (21, 3, 'Index cards', 15, 25),
    (22, 1, 'A4 paper ream', 30, 160), (22, 2, 'Kraft envelope box', 6, 85), (22, 3, 'Index cards', 15, 25),
    (23, 1, 'Parcel labels', 18, 55), (23, 2, 'Packing tape', 24, 35), (23, 3, 'Bubble wrap roll', 6, 240),
    (24, 1, 'Controller kit', 6, 18), (24, 2, 'Adapter', 9, 9), (24, 3, 'Sensor pack', 15, 5),
    (25, 1, 'Parcel labels', 24, 55), (25, 2, 'Packing tape', 32, 35), (25, 3, 'Bubble wrap roll', 8, 240),
    (26, 1, 'Brochure pack', 9, 220), (26, 2, 'Banner', 6, 410), (26, 3, 'Poster', 24, 75);

INSERT INTO po_items (po_id, line_no, description, quantity, unit_price) VALUES
    (7, 1, 'A4 paper ream', 10, 160), (7, 2, 'Kraft envelope box', 2, 85), (7, 3, 'Index cards', 5, 25),
    (8, 1, 'Desk tray', 3, 150), (8, 2, 'Pen stand', 4, 70), (8, 3, 'Filing rack', 2, 240),
    (9, 1, 'USB hub', 2, 6.4), (9, 2, 'Display cable', 4, 3.6), (9, 3, 'Mouse pad', 5, 1.6),
    (10, 1, 'Canvas metre', 12.5, 160), (10, 2, 'Linen metre', 4, 210), (10, 3, 'Thread cone', 6, 50),
    (17, 1, 'A4 paper ream', 20, 160), (17, 2, 'Kraft envelope box', 4, 85), (17, 3, 'Index cards', 10, 25),
    (18, 1, 'USB hub', 4, 320), (18, 2, 'Display cable', 8, 180), (18, 3, 'Mouse pad', 10, 80),
    (19, 1, 'Controller kit', 4, 18), (19, 2, 'Adapter', 6, 9), (19, 3, 'Sensor pack', 10, 5),
    (20, 1, 'Wood crate', 10, 360), (20, 2, 'Divider', 20, 65), (20, 3, 'Corner guard', 40, 15),
    (27, 1, 'A4 paper ream', 30, 160), (27, 2, 'Kraft envelope box', 6, 85), (27, 3, 'Index cards', 15, 25),
    (28, 1, 'Parcel labels', 18, 55), (28, 2, 'Packing tape', 24, 35), (28, 3, 'Bubble wrap roll', 6, 240),
    (29, 1, 'Controller kit', 6, 18), (29, 2, 'Adapter', 9, 9), (29, 3, 'Sensor pack', 15, 5),
    (30, 1, 'Tool kit', 6, 1200), (30, 2, 'Work gloves', 15, 95), (30, 3, 'Clamp', 18, 110);

-- 4. Thirty simulated extractions and five retries. No OCR service is called.
INSERT INTO extraction_results (document_id, engine, language, confidence_score, raw_text, extracted_at) VALUES
    (1, 'Demo OCR', 'en', 91, 'INV-26-0001 EGP 2084.50', '2026-02-22 09:03:00'),
    (2, 'Demo OCR', 'en', 92, 'INV-26-0001 EGP 2084.50', '2026-02-23 09:03:00'),
    (3, 'Demo OCR', 'en', 62.50, 'INV-26-0003 EGP 1331.00', '2026-02-24 09:03:00'),
    (3, 'Demo OCR', 'en', 97.50, 'INV-26-0003 EGP 1331.00', '2026-02-24 09:06:00'),
    (4, 'Demo OCR', 'en', 94, 'INV-26-0004 USD 38.72', '2026-02-25 09:03:00'),
    (5, 'Demo OCR', 'en', 95, 'INV-26-0005 EGP 2712.00', '2026-02-26 09:03:00'),
    (6, 'Demo OCR', 'en', 62.50, 'INV-26-0006 EGP 1199.00', '2026-02-27 09:03:00'),
    (6, 'Demo OCR', 'en', 97.50, 'INV-26-0006 EGP 1199.00', '2026-02-27 09:06:00'),
    (7, 'Demo OCR', 'en', 97, 'PO-26-0007 EGP 1895.00', '2026-02-18 09:03:00'),
    (8, 'Demo OCR', 'en', 98, 'PO-26-0008 EGP 1210.00', '2026-02-19 09:03:00'),
    (9, 'Demo OCR', 'en', 90, 'PO-26-0009 USD 35.20', '2026-02-20 09:03:00'),
    (10, 'Demo OCR', 'en', 91, 'PO-26-0010 EGP 3140.00', '2026-02-21 09:03:00'),
    (11, 'Demo OCR', 'en', 92, 'INV-26-0011 EGP 4169.00', '2026-03-04 09:03:00'),
    (12, 'Demo OCR', 'en', 93, 'INV-26-0012 EGP 4169.00', '2026-03-05 09:03:00'),
    (13, 'Demo OCR', 'en', 62.50, 'INV-26-0013 EGP 3872.00', '2026-03-06 09:03:00'),
    (13, 'Demo OCR', 'en', 97.50, 'INV-26-0013 EGP 3872.00', '2026-03-06 09:06:00'),
    (14, 'Demo OCR', 'en', 95, 'INV-26-0014 USD 193.60', '2026-03-07 09:03:00'),
    (15, 'Demo OCR', 'en', 96, 'INV-26-0015 EGP 5858.00', '2026-03-08 09:03:00'),
    (16, 'Demo OCR', 'en', 62.50, 'INV-26-0016 EGP 6776.00', '2026-03-09 09:03:00'),
    (16, 'Demo OCR', 'en', 97.50, 'INV-26-0016 EGP 6776.00', '2026-03-09 09:06:00'),
    (17, 'Demo OCR', 'en', 98, 'PO-26-0017 EGP 3790.00', '2026-02-28 09:03:00'),
    (18, 'Demo OCR', 'en', 90, 'PO-26-0018 EGP 3520.00', '2026-03-01 09:03:00'),
    (19, 'Demo OCR', 'en', 91, 'PO-26-0019 USD 176.00', '2026-03-02 09:03:00'),
    (20, 'Demo OCR', 'en', 92, 'PO-26-0020 EGP 5500.00', '2026-03-03 09:03:00'),
    (21, 'Demo OCR', 'en', 93, 'INV-26-0021 EGP 6253.50', '2026-03-14 09:03:00'),
    (22, 'Demo OCR', 'en', 94, 'INV-26-0021 EGP 6253.50', '2026-03-15 09:03:00'),
    (23, 'Demo OCR', 'en', 95, 'INV-26-0023 EGP 3597.00', '2026-03-16 09:03:00'),
    (24, 'Demo OCR', 'en', 96, 'INV-26-0024 USD 290.40', '2026-03-17 09:03:00'),
    (25, 'Demo OCR', 'en', 97, 'INV-26-0025 EGP 4846.00', '2026-03-18 09:03:00'),
    (26, 'Demo OCR', 'en', 62.50, 'Unreadable reference EGP 6864.00', '2026-03-19 09:03:00'),
    (26, 'Demo OCR', 'en', 97.50, 'Unreadable reference EGP 6864.00', '2026-03-19 09:06:00'),
    (27, 'Demo OCR', 'en', 90, 'PO-26-0027 EGP 5685.00', '2026-03-10 09:03:00'),
    (28, 'Demo OCR', 'en', 91, 'PO-26-0028 EGP 3270.00', '2026-03-11 09:03:00'),
    (29, 'Demo OCR', 'en', 92, 'PO-26-0029 USD 264.00', '2026-03-12 09:03:00'),
    (30, 'Demo OCR', 'en', 93, 'PO-26-0030 EGP 10605.00', '2026-03-13 09:03:00');

INSERT INTO validation_issues (document_id, rule_code, field_name, severity, message, is_resolved)
SELECT invoice_id, 'TOTAL_MISMATCH', 'total_amount', 'BLOCKING',
       CONCAT('Printed ', total_amount, ' EGP, expected ', subtotal + tax_amount, ' EGP.'), false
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
    (1,2,100,'CONFIRMED','2026-03-20 10:00:00'),
    (11,12,94,'DISMISSED','2026-03-20 10:10:00'),
    (21,22,100,'PENDING','2026-03-20 10:20:00'),
    (3,5,73,'DISMISSED','2026-03-20 10:30:00'),
    (13,15,75,'DISMISSED','2026-03-20 10:40:00');

INSERT INTO invoice_po_matches (invoice_id, po_id, match_score, status, matched_at)
VALUES
    (1,7,99,'CONFIRMED','2026-03-21 10:00:00'), (3,8,98,'CONFIRMED','2026-03-21 10:00:00'),
    (4,9,96,'PENDING','2026-03-21 10:00:00'), (5,8,52,'DISMISSED','2026-03-21 10:00:00'),
    (11,17,99,'CONFIRMED','2026-03-21 10:00:00'), (13,18,97,'CONFIRMED','2026-03-21 10:00:00'),
    (14,19,95,'PENDING','2026-03-21 10:00:00'), (21,27,99,'CONFIRMED','2026-03-21 10:00:00'),
    (23,28,99,'CONFIRMED','2026-03-21 10:00:00'), (24,29,94,'PENDING','2026-03-21 10:00:00');

-- 5. Five decisions per company. The approval trigger closes each review.
INSERT INTO approvals (document_id, reviewer_id, decision, comments, decided_at)
VALUES
    (1,2,'APPROVED','Matched to order 7.','2026-03-22 09:05:00'),
    (2,2,'REJECTED','Confirmed duplicate of invoice 1.','2026-03-22 09:10:00'),
    (3,2,'APPROVED','Reference verified after retry.','2026-03-22 09:15:00'),
    (7,2,'APPROVED',NULL,'2026-03-22 09:35:00'),
    (8,2,'APPROVED',NULL,'2026-03-22 09:40:00'),
    (11,6,'APPROVED',NULL,'2026-03-22 09:55:00'),
    (12,6,'APPROVED','Separate invoice reference verified.','2026-03-22 10:00:00'),
    (13,6,'APPROVED',NULL,'2026-03-22 10:05:00'),
    (17,6,'APPROVED',NULL,'2026-03-22 10:25:00'),
    (18,6,'APPROVED',NULL,'2026-03-22 10:30:00'),
    (21,10,'APPROVED','Original retained.','2026-03-22 10:45:00'),
    (23,10,'APPROVED',NULL,'2026-03-22 10:55:00'),
    (27,10,'APPROVED',NULL,'2026-03-22 11:15:00'),
    (28,10,'APPROVED',NULL,'2026-03-22 11:20:00'),
    (29,10,'APPROVED','USD values checked.','2026-03-22 11:25:00');

CALL validate_deferred_constraints();
COMMIT;
SET SESSION sql_safe_updates = @docflow_previous_safe_updates;
