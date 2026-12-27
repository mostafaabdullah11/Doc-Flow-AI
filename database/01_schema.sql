-- DocFlow database — MySQL 8.0.17+ (InnoDB).
-- Simplified SQL for a single-session classroom demonstration.
-- MySQL DDL commits implicitly; run this schema once in a new database.
CREATE DATABASE IF NOT EXISTS docflow_ai CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin;
USE docflow_ai;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,ONLY_FULL_GROUP_BY,NO_ENGINE_SUBSTITUTION,ERROR_FOR_DIVISION_BY_ZERO';

-- 1. Companies, employees and supplier membership
CREATE TABLE companies (
    company_id INT AUTO_INCREMENT PRIMARY KEY,
    name varchar(150) NOT NULL,
    tax_number varchar(50) NOT NULL UNIQUE,
    email varchar(255),
    phone varchar(32),
    created_at TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    CONSTRAINT companies_name_check CHECK (REGEXP_LIKE(name, '[^[:space:]]', 'c')),
    CONSTRAINT companies_tax_number_check CHECK (REGEXP_LIKE(tax_number, '^[^[:space:]]+$', 'c')),
    CONSTRAINT companies_email_check CHECK (
        REGEXP_LIKE(email, '^[A-Za-z0-9][A-Za-z0-9._%+-]*@[A-Za-z0-9-]+([.][A-Za-z0-9-]+)*[.][A-Za-z]{2,}$', 'i')
    ),
    CONSTRAINT companies_phone_check CHECK (REGEXP_LIKE(phone, '[^[:space:]]', 'c') AND phone = TRIM(phone))
) ENGINE=InnoDB;

CREATE TABLE employees (
    employee_id INT AUTO_INCREMENT PRIMARY KEY,
    company_id integer NOT NULL,
    full_name varchar(150) NOT NULL,
    email varchar(255) NOT NULL,
    password_hash text NOT NULL,
    role varchar(16) NOT NULL,
    is_active boolean NOT NULL DEFAULT true,
    created_at TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    CONSTRAINT employees_email_key UNIQUE (email),
    CONSTRAINT fk_employee_company FOREIGN KEY (company_id)
        REFERENCES companies(company_id),
    CONSTRAINT employees_full_name_check CHECK (REGEXP_LIKE(full_name, '[^[:space:]]', 'c')),
    CONSTRAINT employees_email_check CHECK (
        email = lower(email) AND
        REGEXP_LIKE(email, '^[A-Za-z0-9][A-Za-z0-9._%+-]*@[A-Za-z0-9-]+([.][A-Za-z0-9-]+)*[.][A-Za-z]{2,}$', 'i')
    ),
    CONSTRAINT employees_password_hash_check CHECK (REGEXP_LIKE(password_hash, '[^[:space:]]', 'c')),
    CONSTRAINT employees_role_check CHECK (role IN ('ADMIN', 'REVIEWER', 'UPLOADER')),
    CHECK (is_active IN (0, 1))
) ENGINE=InnoDB;

CREATE TABLE suppliers (
    supplier_id INT AUTO_INCREMENT PRIMARY KEY,
    name varchar(150) NOT NULL,
    tax_number varchar(50) NOT NULL UNIQUE,
    email varchar(255),
    phone varchar(32),
    street varchar(200),
    city varchar(100),
    country varchar(100),
    CONSTRAINT suppliers_name_check CHECK (REGEXP_LIKE(name, '[^[:space:]]', 'c')),
    CONSTRAINT suppliers_tax_number_check CHECK (REGEXP_LIKE(tax_number, '^[^[:space:]]+$', 'c')),
    CONSTRAINT suppliers_email_check CHECK (
        REGEXP_LIKE(email, '^[A-Za-z0-9][A-Za-z0-9._%+-]*@[A-Za-z0-9-]+([.][A-Za-z0-9-]+)*[.][A-Za-z]{2,}$', 'i')
    ),
    CONSTRAINT suppliers_phone_check CHECK (REGEXP_LIKE(phone, '[^[:space:]]', 'c') AND phone = TRIM(phone)),
    CONSTRAINT suppliers_street_check CHECK (REGEXP_LIKE(street, '[^[:space:]]', 'c')),
    CONSTRAINT suppliers_city_check CHECK (REGEXP_LIKE(city, '[^[:space:]]', 'c')),
    CONSTRAINT suppliers_country_check CHECK (REGEXP_LIKE(country, '[^[:space:]]', 'c'))
) ENGINE=InnoDB;

CREATE TABLE company_suppliers (
    company_id integer,
    supplier_id integer,
    PRIMARY KEY (company_id, supplier_id),
    CONSTRAINT fk_link_company FOREIGN KEY (company_id)
        REFERENCES companies(company_id),
    CONSTRAINT fk_link_supplier FOREIGN KEY (supplier_id)
        REFERENCES suppliers(supplier_id)
) ENGINE=InnoDB;

-- 2. Documents, subtypes and their line items
CREATE TABLE documents (
    document_id INT AUTO_INCREMENT PRIMARY KEY,
    file_name varchar(255) NOT NULL,
    file_type varchar(100) NOT NULL,
    -- MySQL needs a bounded VARCHAR for full-path uniqueness.
    file_path varchar(768) NOT NULL UNIQUE,
    doc_type varchar(20) NOT NULL,
    status varchar(16) NOT NULL DEFAULT 'DRAFT',
    uploaded_at TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    uploaded_by integer NOT NULL,
    CONSTRAINT fk_document_uploader FOREIGN KEY (uploaded_by)
        REFERENCES employees(employee_id),
    CONSTRAINT documents_file_name_check CHECK (REGEXP_LIKE(file_name, '[^[:space:]]', 'c')),
    CONSTRAINT documents_file_type_check CHECK (REGEXP_LIKE(file_type, '[^[:space:]]', 'c')),
    CONSTRAINT documents_file_path_check CHECK (REGEXP_LIKE(file_path, '[^[:space:]]', 'c')),
    CONSTRAINT documents_doc_type_check CHECK (doc_type IN ('INVOICE', 'PURCHASE_ORDER')),
    CONSTRAINT documents_status_check CHECK (status IN ('DRAFT', 'IN_REVIEW', 'APPROVED', 'REJECTED'))
) ENGINE=InnoDB;

-- Allow incomplete drafts. Keep printed amounts for comparison with calculated totals.
CREATE TABLE invoices (
    invoice_id integer PRIMARY KEY,
    supplier_id integer NOT NULL,
    invoice_number varchar(80),
    invoice_date date,
    due_date date,
    currency varchar(3),
    subtotal DECIMAL(18,2),
    tax_amount DECIMAL(18,2),
    total_amount DECIMAL(18,2),
    CONSTRAINT fk_invoice_document FOREIGN KEY (invoice_id)
        REFERENCES documents(document_id),
    CONSTRAINT fk_invoice_supplier FOREIGN KEY (supplier_id)
        REFERENCES suppliers(supplier_id),
    CONSTRAINT invoices_invoice_number_check CHECK (REGEXP_LIKE(invoice_number, '[^[:space:]]', 'c') AND invoice_number = TRIM(invoice_number)),
    CONSTRAINT invoices_currency_check CHECK (REGEXP_LIKE(currency, '^[A-Z]{3}$', 'c')),
    CONSTRAINT invoices_subtotal_check CHECK (subtotal >= 0),
    CONSTRAINT invoices_tax_amount_check CHECK (tax_amount >= 0),
    CONSTRAINT invoices_total_amount_check CHECK (total_amount >= 0)
) ENGINE=InnoDB;

-- Derive line_total as round(quantity * unit_price, 2) for both document types.
CREATE TABLE invoice_items (
    invoice_id integer,
    line_no integer,
    description text NOT NULL,
    quantity DECIMAL(12,3) NOT NULL,
    unit_price DECIMAL(15,4) NOT NULL,
    PRIMARY KEY (invoice_id, line_no),
    CONSTRAINT fk_invoice_item_parent FOREIGN KEY (invoice_id)
        REFERENCES invoices(invoice_id),
    CONSTRAINT invoice_items_line_no_check CHECK (line_no > 0),
    CONSTRAINT invoice_items_description_check CHECK (REGEXP_LIKE(description, '[^[:space:]]', 'c')),
    CONSTRAINT invoice_items_quantity_check CHECK (quantity > 0),
    CONSTRAINT invoice_items_unit_price_check CHECK (unit_price >= 0)
) ENGINE=InnoDB;

CREATE TABLE purchase_orders (
    po_id integer PRIMARY KEY,
    supplier_id integer NOT NULL,
    po_number varchar(80),
    order_date date,
    delivery_date date,
    currency varchar(3),
    total_amount DECIMAL(18,2),
    CONSTRAINT fk_order_document FOREIGN KEY (po_id)
        REFERENCES documents(document_id),
    CONSTRAINT fk_order_supplier FOREIGN KEY (supplier_id)
        REFERENCES suppliers(supplier_id),
    CONSTRAINT purchase_orders_po_number_check CHECK (REGEXP_LIKE(po_number, '[^[:space:]]', 'c') AND po_number = TRIM(po_number)),
    CONSTRAINT purchase_orders_currency_check CHECK (REGEXP_LIKE(currency, '^[A-Z]{3}$', 'c')),
    CONSTRAINT purchase_orders_total_amount_check CHECK (total_amount >= 0)
) ENGINE=InnoDB;

CREATE TABLE po_items (
    po_id integer,
    line_no integer,
    description text NOT NULL,
    quantity DECIMAL(12,3) NOT NULL,
    unit_price DECIMAL(15,4) NOT NULL,
    PRIMARY KEY (po_id, line_no),
    CONSTRAINT fk_order_item_parent FOREIGN KEY (po_id)
        REFERENCES purchase_orders(po_id),
    CONSTRAINT po_items_line_no_check CHECK (line_no > 0),
    CONSTRAINT po_items_description_check CHECK (REGEXP_LIKE(description, '[^[:space:]]', 'c')),
    CONSTRAINT po_items_quantity_check CHECK (quantity > 0),
    CONSTRAINT po_items_unit_price_check CHECK (unit_price >= 0)
) ENGINE=InnoDB;

-- 3. Extraction, validation and review
CREATE TABLE extraction_results (
    result_id INT AUTO_INCREMENT PRIMARY KEY,
    document_id integer NOT NULL,
    engine varchar(100) NOT NULL,
    language varchar(35),
    confidence_score DECIMAL(5,2),
    raw_text text,
    extracted_at TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    CONSTRAINT fk_extraction_document FOREIGN KEY (document_id)
        REFERENCES documents(document_id),
    CONSTRAINT extraction_results_engine_check CHECK (REGEXP_LIKE(engine, '[^[:space:]]', 'c')),
    CONSTRAINT extraction_results_language_check CHECK (REGEXP_LIKE(language, '[^[:space:]]', 'c')),
    CONSTRAINT extraction_results_confidence_score_check CHECK (confidence_score BETWEEN 0 AND 100)
) ENGINE=InnoDB;

CREATE TABLE validation_issues (
    issue_id INT AUTO_INCREMENT PRIMARY KEY,
    document_id integer NOT NULL,
    rule_code varchar(64) NOT NULL,
    field_name varchar(120),
    severity varchar(12) NOT NULL,
    message text NOT NULL,
    is_resolved boolean NOT NULL DEFAULT false,
    CONSTRAINT fk_issue_document FOREIGN KEY (document_id)
        REFERENCES documents(document_id),
    CONSTRAINT validation_issues_rule_code_check CHECK (REGEXP_LIKE(rule_code, '[^[:space:]]', 'c')),
    CONSTRAINT validation_issues_field_name_check CHECK (REGEXP_LIKE(field_name, '[^[:space:]]', 'c')),
    CONSTRAINT validation_issues_severity_check CHECK (severity IN ('WARNING', 'BLOCKING')),
    CONSTRAINT validation_issues_message_check CHECK (REGEXP_LIKE(message, '[^[:space:]]', 'c')),
    CHECK (is_resolved IN (0, 1))
) ENGINE=InnoDB;

CREATE TABLE duplicate_flags (
    original_document_id integer,
    duplicate_document_id integer,
    similarity_score DECIMAL(5,2) NOT NULL,
    status varchar(12) NOT NULL DEFAULT 'PENDING',
    detected_at TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (original_document_id, duplicate_document_id),
    CONSTRAINT different_documents CHECK (original_document_id <> duplicate_document_id),
    CONSTRAINT fk_flag_original FOREIGN KEY (original_document_id)
        REFERENCES documents(document_id),
    CONSTRAINT fk_flag_copy FOREIGN KEY (duplicate_document_id)
        REFERENCES documents(document_id),
    CONSTRAINT duplicate_flags_similarity_score_check CHECK (similarity_score BETWEEN 0 AND 100),
    CONSTRAINT duplicate_flags_status_check CHECK (status IN ('PENDING', 'CONFIRMED', 'DISMISSED'))
) ENGINE=InnoDB;

CREATE TABLE invoice_po_matches (
    invoice_id integer,
    po_id integer,
    match_score DECIMAL(5,2) NOT NULL,
    status varchar(12) NOT NULL DEFAULT 'PENDING',
    matched_at TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (invoice_id, po_id),
    CONSTRAINT fk_match_invoice FOREIGN KEY (invoice_id)
        REFERENCES invoices(invoice_id),
    CONSTRAINT fk_match_order FOREIGN KEY (po_id)
        REFERENCES purchase_orders(po_id),
    CONSTRAINT invoice_po_matches_match_score_check CHECK (match_score BETWEEN 0 AND 100),
    CONSTRAINT invoice_po_matches_status_check CHECK (status IN ('PENDING', 'CONFIRMED', 'DISMISSED'))
) ENGINE=InnoDB;

-- The mapped pair identifies a review. UC-09 permits only one final decision.
CREATE TABLE approvals (
    document_id integer,
    reviewer_id integer,
    decision varchar(10) NOT NULL,
    comments text,
    decided_at TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (document_id, reviewer_id),
    CONSTRAINT one_final_decision UNIQUE (document_id),
    CONSTRAINT fk_decision_document FOREIGN KEY (document_id)
        REFERENCES documents(document_id),
    CONSTRAINT fk_decision_reviewer FOREIGN KEY (reviewer_id)
        REFERENCES employees(employee_id),
    CONSTRAINT approvals_decision_check CHECK (decision IN ('APPROVED', 'REJECTED')),
    CONSTRAINT approvals_comments_check CHECK (REGEXP_LIKE(comments, '[^[:space:]]', 'c'))
) ENGINE=InnoDB;


DELIMITER $$

-- Automatically convert emails before inserting or updating.

CREATE TRIGGER trg_companies_lowercase_email_insert
BEFORE INSERT ON companies FOR EACH ROW
    SET NEW.email = LOWER(NEW.email)$$

CREATE TRIGGER trg_companies_lowercase_email_update
BEFORE UPDATE ON companies FOR EACH ROW
    SET NEW.email = LOWER(NEW.email)$$

CREATE TRIGGER trg_employees_lowercase_email_insert
BEFORE INSERT ON employees FOR EACH ROW
    SET NEW.email = LOWER(NEW.email)$$

CREATE TRIGGER trg_employees_lowercase_email_update
BEFORE UPDATE ON employees FOR EACH ROW
    SET NEW.email = LOWER(NEW.email)$$

CREATE TRIGGER trg_suppliers_lowercase_email_insert
BEFORE INSERT ON suppliers FOR EACH ROW
    SET NEW.email = LOWER(NEW.email)$$

CREATE TRIGGER trg_suppliers_lowercase_email_update
BEFORE UPDATE ON suppliers FOR EACH ROW
    SET NEW.email = LOWER(NEW.email)$$

-- 5. Membership and supplier integrity
CREATE FUNCTION company_of(doc INT) RETURNS INT
READS SQL DATA
RETURN (
    SELECT e.company_id FROM documents d
    JOIN employees e ON e.employee_id = d.uploaded_by
    WHERE d.document_id = doc
)$$

-- Call this before COMMIT when creating a company, supplier, or document
-- or removing its related records. If validation fails, use ROLLBACK.
-- MySQL does not support PostgreSQL's deferred constraints.
CREATE PROCEDURE validate_deferred_constraints()
BEGIN
    IF EXISTS (SELECT 1 FROM companies c WHERE NOT EXISTS (
        SELECT 1 FROM employees e WHERE e.company_id = c.company_id
        AND e.role = 'ADMIN' AND e.is_active
    )) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Company requires an active administrator';
    END IF;

    IF EXISTS (SELECT 1 FROM suppliers s WHERE NOT EXISTS (
        SELECT 1 FROM company_suppliers cs WHERE cs.supplier_id = s.supplier_id
    )) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supplier requires a company link';
    END IF;

    IF EXISTS (SELECT 1 FROM invoices i WHERE NOT EXISTS (
        SELECT 1 FROM company_suppliers cs
        WHERE cs.company_id = company_of(i.invoice_id) AND cs.supplier_id = i.supplier_id
    )) OR EXISTS (SELECT 1 FROM purchase_orders p WHERE NOT EXISTS (
        SELECT 1 FROM company_suppliers cs
        WHERE cs.company_id = company_of(p.po_id) AND cs.supplier_id = p.supplier_id
    )) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supplier link is used by a document';
    END IF;

    IF EXISTS (SELECT 1 FROM documents d WHERE
        (d.doc_type = 'INVOICE' AND NOT EXISTS (
            SELECT 1 FROM invoices i WHERE i.invoice_id = d.document_id
        )) OR (d.doc_type = 'PURCHASE_ORDER' AND NOT EXISTS (
            SELECT 1 FROM purchase_orders p WHERE p.po_id = d.document_id
        ))
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Missing subtype for document';
    END IF;
END$$

CREATE TRIGGER retain_admin_update
BEFORE UPDATE ON employees FOR EACH ROW
BEGIN
    IF OLD.role = 'ADMIN' AND OLD.is_active
       AND (NEW.role <> 'ADMIN' OR NOT NEW.is_active)
       AND NOT EXISTS (SELECT 1 FROM employees
           WHERE company_id = OLD.company_id AND employee_id <> OLD.employee_id
           AND role = 'ADMIN' AND is_active) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Company requires an active administrator';
    END IF;
END$$

CREATE TRIGGER retain_admin_delete
BEFORE DELETE ON employees FOR EACH ROW
BEGIN
    IF OLD.role = 'ADMIN' AND OLD.is_active
       AND NOT EXISTS (SELECT 1 FROM employees
           WHERE company_id = OLD.company_id AND employee_id <> OLD.employee_id
           AND role = 'ADMIN' AND is_active) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Company requires an active administrator';
    END IF;
END$$

CREATE TRIGGER lock_supplier
BEFORE INSERT ON company_suppliers FOR EACH ROW
BEGIN
    DECLARE vendor INT;
    SELECT supplier_id INTO vendor FROM suppliers WHERE supplier_id = NEW.supplier_id FOR UPDATE;
END$$

CREATE TRIGGER retain_supplier_links
BEFORE DELETE ON company_suppliers FOR EACH ROW
BEGIN
    IF NOT EXISTS (SELECT 1 FROM company_suppliers
        WHERE supplier_id = OLD.supplier_id AND company_id <> OLD.company_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supplier requires a company link';
    END IF;
    IF EXISTS (SELECT 1 FROM invoices i WHERE i.supplier_id = OLD.supplier_id
        AND company_of(i.invoice_id) = OLD.company_id)
       OR EXISTS (SELECT 1 FROM purchase_orders p WHERE p.supplier_id = OLD.supplier_id
        AND company_of(p.po_id) = OLD.company_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supplier link is used by a document';
    END IF;
END$$

CREATE TRIGGER supplier_profile
BEFORE UPDATE ON suppliers FOR EACH ROW
BEGIN
    IF (SELECT COUNT(*) FROM company_suppliers WHERE supplier_id = OLD.supplier_id) > 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Shared supplier profiles are read-only';
    END IF;
END$$

CREATE TRIGGER fixed_employer
BEFORE UPDATE ON employees FOR EACH ROW
BEGIN
    IF NOT (OLD.company_id <=> NEW.company_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This change to employees is not permitted';
    END IF;
END$$

CREATE TRIGGER fixed_association
BEFORE UPDATE ON company_suppliers FOR EACH ROW
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This change to company_suppliers is not permitted'$$

CREATE TRIGGER final_decision_is_permanent_update
BEFORE UPDATE ON approvals FOR EACH ROW
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This change to approvals is not permitted'$$

CREATE TRIGGER final_decision_is_permanent_delete
BEFORE DELETE ON approvals FOR EACH ROW
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This change to approvals is not permitted'$$

-- 6. Upload, specialization and submission

CREATE TRIGGER document_workflow_insert
BEFORE INSERT ON documents FOR EACH ROW
BEGIN
    IF NEW.status <> 'DRAFT' OR NOT EXISTS (
        SELECT 1 FROM employees WHERE employee_id = NEW.uploaded_by
        AND role = 'UPLOADER' AND is_active
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A new draft requires an active uploader';
    END IF;
END$$

CREATE TRIGGER document_workflow_update
BEFORE UPDATE ON documents FOR EACH ROW
BEGIN
    IF OLD.uploaded_by <> NEW.uploaded_by OR OLD.doc_type <> NEW.doc_type
       OR OLD.uploaded_at <> NEW.uploaded_at THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Uploader, document type and upload time are fixed';
    END IF;

    IF OLD.status = 'DRAFT' AND NEW.status = 'IN_REVIEW' THEN
        IF NEW.doc_type = 'INVOICE' AND NOT EXISTS (
            SELECT 1 FROM invoices i WHERE i.invoice_id = NEW.document_id
            AND i.invoice_number IS NOT NULL AND i.invoice_date IS NOT NULL
            AND i.currency IS NOT NULL AND i.subtotal IS NOT NULL
            AND i.tax_amount IS NOT NULL AND i.total_amount IS NOT NULL
            AND EXISTS (SELECT 1 FROM invoice_items WHERE invoice_id = i.invoice_id)
        ) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Submission requires complete fields and at least one line';
        END IF;
        IF NEW.doc_type = 'PURCHASE_ORDER' AND NOT EXISTS (
            SELECT 1 FROM purchase_orders p WHERE p.po_id = NEW.document_id
            AND p.po_number IS NOT NULL AND p.order_date IS NOT NULL
            AND p.currency IS NOT NULL AND p.total_amount IS NOT NULL
            AND EXISTS (SELECT 1 FROM po_items WHERE po_id = p.po_id)
        ) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Submission requires complete fields and at least one line';
        END IF;
    ELSEIF NOT (
        (OLD.status = 'DRAFT' AND NEW.status = 'DRAFT')
        OR (OLD.status = 'IN_REVIEW' AND NEW.status IN ('APPROVED', 'REJECTED')
            AND OLD.file_name = NEW.file_name AND OLD.file_type = NEW.file_type
            AND OLD.file_path = NEW.file_path
            AND EXISTS (SELECT 1 FROM approvals
                WHERE document_id = OLD.document_id AND decision = NEW.status))
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid document change. Insert a decision to close a review';
    END IF;
END$$

-- Common draft and supplier check, called by the invoice/order triggers.
CREATE PROCEDURE edit_draft(IN doc INT, IN expected_kind VARCHAR(20), IN vendor INT)
BEGIN
    IF NOT EXISTS (SELECT 1 FROM documents WHERE document_id = doc
        AND doc_type = expected_kind AND status = 'DRAFT') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Document must be a draft of the correct type';
    END IF;
    IF vendor IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM company_suppliers
        WHERE company_id = company_of(doc) AND supplier_id = vendor
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supplier is not linked to the uploading company';
    END IF;
END$$

CREATE TRIGGER invoice_draft_insert
BEFORE INSERT ON invoices FOR EACH ROW
    CALL edit_draft(NEW.invoice_id, 'INVOICE', NEW.supplier_id)$$

CREATE TRIGGER invoice_draft_update
BEFORE UPDATE ON invoices FOR EACH ROW
BEGIN
    IF OLD.invoice_id <> NEW.invoice_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot transfer an invoice or its lines';
    END IF;
    CALL edit_draft(NEW.invoice_id, 'INVOICE', NEW.supplier_id);
END$$

CREATE TRIGGER invoice_draft_delete
BEFORE DELETE ON invoices FOR EACH ROW
    CALL edit_draft(OLD.invoice_id, 'INVOICE', NULL)$$

CREATE TRIGGER invoice_line_draft_insert
BEFORE INSERT ON invoice_items FOR EACH ROW
    CALL edit_draft(NEW.invoice_id, 'INVOICE', NULL)$$

CREATE TRIGGER invoice_line_draft_update
BEFORE UPDATE ON invoice_items FOR EACH ROW
BEGIN
    IF OLD.invoice_id <> NEW.invoice_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot transfer an invoice or its lines';
    END IF;
    CALL edit_draft(NEW.invoice_id, 'INVOICE', NULL);
END$$

CREATE TRIGGER invoice_line_draft_delete
BEFORE DELETE ON invoice_items FOR EACH ROW
    CALL edit_draft(OLD.invoice_id, 'INVOICE', NULL)$$

CREATE TRIGGER order_draft_insert
BEFORE INSERT ON purchase_orders FOR EACH ROW
    CALL edit_draft(NEW.po_id, 'PURCHASE_ORDER', NEW.supplier_id)$$

CREATE TRIGGER order_draft_update
BEFORE UPDATE ON purchase_orders FOR EACH ROW
BEGIN
    IF OLD.po_id <> NEW.po_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot transfer an order or its lines';
    END IF;
    CALL edit_draft(NEW.po_id, 'PURCHASE_ORDER', NEW.supplier_id);
END$$

CREATE TRIGGER order_draft_delete
BEFORE DELETE ON purchase_orders FOR EACH ROW
    CALL edit_draft(OLD.po_id, 'PURCHASE_ORDER', NULL)$$

CREATE TRIGGER order_line_draft_insert
BEFORE INSERT ON po_items FOR EACH ROW
    CALL edit_draft(NEW.po_id, 'PURCHASE_ORDER', NULL)$$

CREATE TRIGGER order_line_draft_update
BEFORE UPDATE ON po_items FOR EACH ROW
BEGIN
    IF OLD.po_id <> NEW.po_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot transfer an order or its lines';
    END IF;
    CALL edit_draft(NEW.po_id, 'PURCHASE_ORDER', NULL);
END$$

CREATE TRIGGER order_line_draft_delete
BEFORE DELETE ON po_items FOR EACH ROW
    CALL edit_draft(OLD.po_id, 'PURCHASE_ORDER', NULL)$$

-- 7. Review evidence and final decisions
CREATE PROCEDURE check_evidence(IN doc INT)
BEGIN
    IF EXISTS (SELECT 1 FROM documents WHERE document_id = doc
        AND status IN ('APPROVED', 'REJECTED')) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Review is closed';
    END IF;
END$$

CREATE TRIGGER check_issue_insert
BEFORE INSERT ON validation_issues FOR EACH ROW
    CALL check_evidence(NEW.document_id)$$

CREATE TRIGGER check_duplicate_insert
BEFORE INSERT ON duplicate_flags FOR EACH ROW
BEGIN
    IF company_of(NEW.duplicate_document_id) <> company_of(NEW.original_document_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot compare documents from different companies';
    END IF;
    CALL check_evidence(NEW.duplicate_document_id);
END$$

CREATE TRIGGER check_issue_update
BEFORE UPDATE ON validation_issues FOR EACH ROW
BEGIN
    IF OLD.document_id <> NEW.document_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot move a finding';
    END IF;
    CALL check_evidence(NEW.document_id);
END$$

CREATE TRIGGER check_duplicate_update
BEFORE UPDATE ON duplicate_flags FOR EACH ROW
BEGIN
    IF OLD.original_document_id <> NEW.original_document_id
        OR OLD.duplicate_document_id <> NEW.duplicate_document_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Comparison endpoints are fixed';
    END IF;
    IF company_of(NEW.duplicate_document_id) <> company_of(NEW.original_document_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot compare documents from different companies';
    END IF;
    CALL check_evidence(NEW.duplicate_document_id);
END$$

CREATE TRIGGER keep_findings
BEFORE DELETE ON validation_issues FOR EACH ROW
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This change to validation_issues is not permitted'$$

CREATE TRIGGER keep_flags
BEFORE DELETE ON duplicate_flags FOR EACH ROW
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This change to duplicate_flags is not permitted'$$

-- Match only submitted documents, whose suppliers can no longer change.
CREATE PROCEDURE check_match(IN invoice INT, IN purchase_order INT)
READS SQL DATA
BEGIN
    IF company_of(invoice) <> company_of(purchase_order) OR NOT EXISTS (
        SELECT 1 FROM invoices i JOIN purchase_orders p ON p.supplier_id = i.supplier_id
        JOIN documents di ON di.document_id = i.invoice_id
        JOIN documents dp ON dp.document_id = p.po_id
        WHERE i.invoice_id = invoice AND p.po_id = purchase_order
          AND di.status <> 'DRAFT' AND dp.status <> 'DRAFT'
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Match requires submitted documents with the same company and supplier';
    END IF;
END$$

CREATE TRIGGER eligible_match_insert
BEFORE INSERT ON invoice_po_matches FOR EACH ROW
    CALL check_match(NEW.invoice_id, NEW.po_id)$$

CREATE TRIGGER eligible_match_update
BEFORE UPDATE ON invoice_po_matches FOR EACH ROW
BEGIN
    IF OLD.invoice_id <> NEW.invoice_id OR OLD.po_id <> NEW.po_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Match endpoints are fixed';
    END IF;
    CALL check_match(NEW.invoice_id, NEW.po_id);
END$$

-- AFTER INSERT makes the decision visible to the document status guard.

CREATE TRIGGER record_decision
AFTER INSERT ON approvals FOR EACH ROW
BEGIN
    IF NOT EXISTS (SELECT 1 FROM documents WHERE document_id = NEW.document_id
        AND status = 'IN_REVIEW' AND uploaded_by <> NEW.reviewer_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Decision requires an open review and a different employee';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM employees WHERE employee_id = NEW.reviewer_id
        AND company_id = company_of(NEW.document_id) AND role = 'REVIEWER' AND is_active) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'An active reviewer from the same company is required';
    END IF;
    IF NEW.decision = 'APPROVED' AND (
        EXISTS (SELECT 1 FROM validation_issues WHERE document_id = NEW.document_id
                AND severity = 'BLOCKING' AND NOT is_resolved)
        OR EXISTS (SELECT 1 FROM duplicate_flags WHERE duplicate_document_id = NEW.document_id
                   AND status IN ('PENDING', 'CONFIRMED'))
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Resolve blocking findings and suspected duplicates before approval';
    END IF;
    UPDATE documents SET status = NEW.decision WHERE document_id = NEW.document_id;
END$$

DELIMITER ;
