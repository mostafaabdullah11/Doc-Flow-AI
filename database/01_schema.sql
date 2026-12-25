
BEGIN;
SET LOCAL search_path TO public;

-- 1. Companies, employees and supplier membership
CREATE TABLE companies (
    company_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name varchar(150) NOT NULL CHECK (name ~ '[^[:space:]]'),
    tax_number varchar(50) NOT NULL UNIQUE CHECK (tax_number ~ '^[^[:space:]]+$'),
    email varchar(255) CHECK (
        email ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$'
    ),
    phone varchar(32) CHECK (phone ~ '[^[:space:]]' AND phone = btrim(phone)),
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Function to convert email to lowercase
CREATE OR REPLACE FUNCTION lowercase_email()
RETURNS TRIGGER AS $$
BEGIN
    NEW.email := LOWER(NEW.email);
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Automatically convert email before inserting or updating
CREATE TRIGGER trg_companies_lowercase_email
BEFORE INSERT OR UPDATE ON companies
FOR EACH ROW
EXECUTE FUNCTION lowercase_email();

CREATE TABLE employees (
    employee_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    company_id integer NOT NULL,
    full_name varchar(150) NOT NULL CHECK (full_name ~ '[^[:space:]]'),
    email varchar(255) NOT NULL UNIQUE CHECK (
        email = lower(email) AND
        email ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$'
    ),
    password_hash text NOT NULL CHECK (password_hash ~ '[^[:space:]]'),
    role varchar(16) NOT NULL CHECK (role IN ('ADMIN', 'REVIEWER', 'UPLOADER')),
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_employee_company FOREIGN KEY (company_id)
        REFERENCES companies(company_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

-- Automatically convert employee emails to lowercase
CREATE TRIGGER trg_employees_lowercase_email
BEFORE INSERT OR UPDATE ON employees
FOR EACH ROW
EXECUTE FUNCTION lowercase_email();


CREATE TABLE suppliers (
    supplier_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name varchar(150) NOT NULL CHECK (name ~ '[^[:space:]]'),
    tax_number varchar(50) NOT NULL UNIQUE CHECK (tax_number ~ '^[^[:space:]]+$'),
    email varchar(255) CHECK (
        email ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$'
    ),
    phone varchar(32) CHECK (phone ~ '[^[:space:]]' AND phone = btrim(phone)),
    street varchar(200) CHECK (street ~ '[^[:space:]]'),
    city varchar(100) CHECK (city ~ '[^[:space:]]'),
    country varchar(100) CHECK (country ~ '[^[:space:]]')
);

-- Automatically convert supplier emails to lowercase
CREATE TRIGGER trg_suppliers_lowercase_email
BEFORE INSERT OR UPDATE ON suppliers
FOR EACH ROW
EXECUTE FUNCTION lowercase_email();

CREATE TABLE company_suppliers (
    company_id integer,
    supplier_id integer,
    PRIMARY KEY (company_id, supplier_id),
    CONSTRAINT fk_link_company FOREIGN KEY (company_id)
        REFERENCES companies(company_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
    CONSTRAINT fk_link_supplier FOREIGN KEY (supplier_id)
        REFERENCES suppliers(supplier_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

-- 2. Documents, subtypes and their line items
CREATE TABLE documents (
    document_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    file_name varchar(255) NOT NULL CHECK (file_name ~ '[^[:space:]]'),
    file_type varchar(100) NOT NULL CHECK (file_type ~ '[^[:space:]]'),
    file_path text NOT NULL UNIQUE CHECK (file_path ~ '[^[:space:]]'),
    doc_type varchar(20) NOT NULL CHECK (doc_type IN ('INVOICE', 'PURCHASE_ORDER')),
    status varchar(16) NOT NULL DEFAULT 'DRAFT'
        CHECK (status IN ('DRAFT', 'IN_REVIEW', 'APPROVED', 'REJECTED')),
    uploaded_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    uploaded_by integer NOT NULL,
    CONSTRAINT fk_document_uploader FOREIGN KEY (uploaded_by)
        REFERENCES employees(employee_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

-- Allow incomplete drafts. Keep printed amounts for comparison with calculated totals.
CREATE TABLE invoices (
    invoice_id integer PRIMARY KEY,
    supplier_id integer NOT NULL,
    invoice_number varchar(80) CHECK (invoice_number ~ '[^[:space:]]' AND invoice_number = btrim(invoice_number)),
    invoice_date date,
    due_date date,
    currency varchar(3) CHECK (currency COLLATE "C" ~ '^[A-Z]{3}$'),
    subtotal numeric(18,2) CHECK (subtotal >= 0 AND subtotal <> 'NaN'),
    tax_amount numeric(18,2) CHECK (tax_amount >= 0 AND tax_amount <> 'NaN'),
    total_amount numeric(18,2) CHECK (total_amount >= 0 AND total_amount <> 'NaN'),
    CONSTRAINT fk_invoice_document FOREIGN KEY (invoice_id)
        REFERENCES documents(document_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
    CONSTRAINT fk_invoice_supplier FOREIGN KEY (supplier_id)
        REFERENCES suppliers(supplier_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

-- Derive line_total as round(quantity * unit_price, 2) for both document types.
CREATE TABLE invoice_items (
    invoice_id integer,
    line_no integer CHECK (line_no > 0),
    description text NOT NULL CHECK (description ~ '[^[:space:]]'),
    quantity numeric(12,3) NOT NULL CHECK (quantity > 0 AND quantity <> 'NaN'),
    unit_price numeric(15,4) NOT NULL CHECK (unit_price >= 0 AND unit_price <> 'NaN'),
    PRIMARY KEY (invoice_id, line_no),
    CONSTRAINT fk_invoice_item_parent FOREIGN KEY (invoice_id)
        REFERENCES invoices(invoice_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE TABLE purchase_orders (
    po_id integer PRIMARY KEY,
    supplier_id integer NOT NULL,
    po_number varchar(80) CHECK (po_number ~ '[^[:space:]]' AND po_number = btrim(po_number)),
    order_date date,
    delivery_date date,
    currency varchar(3) CHECK (currency COLLATE "C" ~ '^[A-Z]{3}$'),
    total_amount numeric(18,2) CHECK (total_amount >= 0 AND total_amount <> 'NaN'),
    CONSTRAINT fk_order_document FOREIGN KEY (po_id)
        REFERENCES documents(document_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
    CONSTRAINT fk_order_supplier FOREIGN KEY (supplier_id)
        REFERENCES suppliers(supplier_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE TABLE po_items (
    po_id integer,
    line_no integer CHECK (line_no > 0),
    description text NOT NULL CHECK (description ~ '[^[:space:]]'),
    quantity numeric(12,3) NOT NULL CHECK (quantity > 0 AND quantity <> 'NaN'),
    unit_price numeric(15,4) NOT NULL CHECK (unit_price >= 0 AND unit_price <> 'NaN'),
    PRIMARY KEY (po_id, line_no),
    CONSTRAINT fk_order_item_parent FOREIGN KEY (po_id)
        REFERENCES purchase_orders(po_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

-- 3. Extraction, validation and review
CREATE TABLE extraction_results (
    result_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    document_id integer NOT NULL,
    engine varchar(100) NOT NULL CHECK (engine ~ '[^[:space:]]'),
    language varchar(35) CHECK (language ~ '[^[:space:]]'),
    confidence_score numeric(5,2) CHECK (confidence_score BETWEEN 0 AND 100),
    raw_text text,
    extracted_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_extraction_document FOREIGN KEY (document_id)
        REFERENCES documents(document_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE TABLE validation_issues (
    issue_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    document_id integer NOT NULL,
    rule_code varchar(64) NOT NULL CHECK (rule_code ~ '[^[:space:]]'),
    field_name varchar(120) CHECK (field_name ~ '[^[:space:]]'),
    severity varchar(12) NOT NULL CHECK (severity IN ('WARNING', 'BLOCKING')),
    message text NOT NULL CHECK (message ~ '[^[:space:]]'),
    is_resolved boolean NOT NULL DEFAULT false,
    CONSTRAINT fk_issue_document FOREIGN KEY (document_id)
        REFERENCES documents(document_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE TABLE duplicate_flags (
    original_document_id integer,
    duplicate_document_id integer,
    similarity_score numeric(5,2) NOT NULL CHECK (similarity_score BETWEEN 0 AND 100),
    status varchar(12) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'CONFIRMED', 'DISMISSED')),
    detected_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (original_document_id, duplicate_document_id),
    CONSTRAINT different_documents CHECK (original_document_id <> duplicate_document_id),
    CONSTRAINT fk_flag_original FOREIGN KEY (original_document_id)
        REFERENCES documents(document_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
    CONSTRAINT fk_flag_copy FOREIGN KEY (duplicate_document_id)
        REFERENCES documents(document_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE TABLE invoice_po_matches (
    invoice_id integer,
    po_id integer,
    match_score numeric(5,2) NOT NULL CHECK (match_score BETWEEN 0 AND 100),
    status varchar(12) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'CONFIRMED', 'DISMISSED')),
    matched_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (invoice_id, po_id),
    CONSTRAINT fk_match_invoice FOREIGN KEY (invoice_id)
        REFERENCES invoices(invoice_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
    CONSTRAINT fk_match_order FOREIGN KEY (po_id)
        REFERENCES purchase_orders(po_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

-- The mapped pair identifies a review. UC-09 permits only one final decision.
CREATE TABLE approvals (
    document_id integer,
    reviewer_id integer,
    decision varchar(10) NOT NULL CHECK (decision IN ('APPROVED', 'REJECTED')),
    comments text CHECK (comments ~ '[^[:space:]]'),
    decided_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (document_id, reviewer_id),
    CONSTRAINT one_final_decision UNIQUE (document_id),
    CONSTRAINT fk_decision_document FOREIGN KEY (document_id)
        REFERENCES documents(document_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
    CONSTRAINT fk_decision_reviewer FOREIGN KEY (reviewer_id)
        REFERENCES employees(employee_id) ON UPDATE RESTRICT ON DELETE RESTRICT
);

-- 4. Lookup paths not covered by a primary or unique key
CREATE INDEX employee_company_role ON employees (company_id, role) WHERE is_active;
CREATE INDEX supplier_companies ON company_suppliers (supplier_id, company_id);
CREATE INDEX uploader_documents ON documents (uploaded_by, uploaded_at DESC);
CREATE INDEX document_queue ON documents (status, uploaded_at);
CREATE INDEX invoice_reference ON invoices (supplier_id, invoice_number);
CREATE INDEX order_reference ON purchase_orders (supplier_id, po_number);
CREATE INDEX extraction_history ON extraction_results (document_id, extracted_at DESC);
CREATE INDEX document_issues ON validation_issues (document_id, is_resolved);
CREATE INDEX suspected_copies ON duplicate_flags (duplicate_document_id, status);
CREATE INDEX order_matches ON invoice_po_matches (po_id);
CREATE INDEX reviewer_decisions ON approvals (reviewer_id, decided_at DESC);

-- 5. Membership and supplier integrity
-- Lock the parent before counting remaining children. At READ COMMITTED the
-- next query sees any competing removal committed while we waited.
CREATE FUNCTION require_admin() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    employer integer;
BEGIN
    employer := CASE WHEN TG_OP = 'INSERT' THEN NEW.company_id ELSE OLD.company_id END;
    PERFORM 1 FROM companies WHERE company_id = employer FOR UPDATE;
    IF FOUND AND NOT EXISTS (
        SELECT 1 FROM employees WHERE company_id = employer AND is_active AND role = 'ADMIN'
    ) THEN
        RAISE EXCEPTION 'Company % requires an active administrator', employer USING ERRCODE = '23514';
    END IF;
    RETURN NULL;
END;
$$;

CREATE CONSTRAINT TRIGGER company_has_admin AFTER INSERT ON companies
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_admin();
CREATE CONSTRAINT TRIGGER retain_admin AFTER UPDATE OR DELETE ON employees
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
    WHEN (OLD.role = 'ADMIN' AND OLD.is_active) EXECUTE FUNCTION require_admin();

CREATE FUNCTION company_of(doc integer) RETURNS integer LANGUAGE sql STABLE AS $$
    SELECT e.company_id FROM documents d JOIN employees e ON e.employee_id = d.uploaded_by
    WHERE d.document_id = doc
$$;

CREATE FUNCTION check_supplier_links() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    vendor integer;
BEGIN
    vendor := CASE WHEN TG_OP = 'INSERT' THEN NEW.supplier_id ELSE OLD.supplier_id END;
    PERFORM 1 FROM suppliers WHERE supplier_id = vendor FOR UPDATE;
    IF FOUND AND NOT EXISTS (SELECT 1 FROM company_suppliers WHERE supplier_id = vendor) THEN
        RAISE EXCEPTION 'Supplier % requires a company link', vendor USING ERRCODE = '23514';
    END IF;
    IF TG_OP = 'DELETE' THEN
        IF NOT EXISTS (SELECT 1 FROM company_suppliers WHERE supplier_id = vendor AND company_id = OLD.company_id)
           AND (EXISTS (SELECT 1 FROM invoices WHERE supplier_id = vendor AND company_of(invoice_id) = OLD.company_id)
             OR EXISTS (SELECT 1 FROM purchase_orders WHERE supplier_id = vendor AND company_of(po_id) = OLD.company_id))
        THEN
            RAISE EXCEPTION 'Supplier link is used by a document' USING ERRCODE = '23514';
        END IF;
    END IF;
    RETURN NULL;
END;
$$;

CREATE CONSTRAINT TRIGGER supplier_has_company AFTER INSERT ON suppliers
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION check_supplier_links();
CREATE CONSTRAINT TRIGGER retain_supplier_links AFTER DELETE ON company_suppliers
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION check_supplier_links();

-- A shared profile is read-only. Serialize links with profile edits.
CREATE FUNCTION protect_supplier() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        PERFORM 1 FROM suppliers WHERE supplier_id = NEW.supplier_id FOR UPDATE;
    ELSIF (SELECT count(*) FROM company_suppliers WHERE supplier_id = OLD.supplier_id) > 1 THEN
        RAISE EXCEPTION 'Shared supplier profiles are read-only' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER lock_supplier BEFORE INSERT ON company_suppliers
    FOR EACH ROW EXECUTE FUNCTION protect_supplier();
CREATE TRIGGER supplier_profile BEFORE UPDATE ON suppliers
    FOR EACH ROW EXECUTE FUNCTION protect_supplier();

-- Identifiers and historical ownership are fixed. Replace an unused link
-- by deleting and inserting in one transaction, never by moving its key.
CREATE FUNCTION reject_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'This change to % is not permitted', TG_TABLE_NAME USING ERRCODE = '23514';
END;
$$;
CREATE TRIGGER fixed_employer BEFORE UPDATE OF company_id ON employees
    FOR EACH ROW WHEN (OLD.company_id IS DISTINCT FROM NEW.company_id) EXECUTE FUNCTION reject_change();
CREATE TRIGGER fixed_association BEFORE UPDATE ON company_suppliers
    FOR EACH ROW EXECUTE FUNCTION reject_change();
CREATE TRIGGER final_decision_is_permanent BEFORE UPDATE OR DELETE ON approvals
    FOR EACH ROW EXECUTE FUNCTION reject_change();

-- 6. Upload, specialization and submission
CREATE FUNCTION check_document() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        PERFORM 1 FROM employees WHERE employee_id = NEW.uploaded_by
            AND role = 'UPLOADER' AND is_active FOR SHARE;
        IF NOT FOUND OR NEW.status <> 'DRAFT' THEN
            RAISE EXCEPTION 'A new draft requires an active uploader' USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
    END IF;

    IF (OLD.uploaded_by, OLD.doc_type, OLD.uploaded_at) IS DISTINCT FROM
       (NEW.uploaded_by, NEW.doc_type, NEW.uploaded_at) THEN
        RAISE EXCEPTION 'Uploader, document type and upload time are fixed' USING ERRCODE = '23514';
    END IF;

    IF OLD.status = 'DRAFT' AND NEW.status = 'DRAFT' THEN
        RETURN NEW;
    ELSIF OLD.status = 'DRAFT' AND NEW.status = 'IN_REVIEW' THEN
        IF NEW.doc_type = 'INVOICE' THEN
            PERFORM 1 FROM invoices i WHERE i.invoice_id = NEW.document_id
                AND num_nulls(i.invoice_number, i.invoice_date, i.currency, i.subtotal, i.tax_amount, i.total_amount) = 0
                AND EXISTS (SELECT 1 FROM invoice_items WHERE invoice_id = i.invoice_id);
        ELSE
            PERFORM 1 FROM purchase_orders p WHERE p.po_id = NEW.document_id
                AND num_nulls(p.po_number, p.order_date, p.currency, p.total_amount) = 0
                AND EXISTS (SELECT 1 FROM po_items WHERE po_id = p.po_id);
        END IF;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Submission requires complete fields and at least one line' USING ERRCODE = '23514';
        END IF;
    ELSIF OLD.status = 'IN_REVIEW' AND NEW.status IN ('APPROVED', 'REJECTED')
        AND (OLD.file_name, OLD.file_type, OLD.file_path) IS NOT DISTINCT FROM
            (NEW.file_name, NEW.file_type, NEW.file_path)
        AND EXISTS (SELECT 1 FROM approvals WHERE document_id = OLD.document_id AND decision = NEW.status)
    THEN
        RETURN NEW;
    ELSE
        RAISE EXCEPTION 'Invalid document change. Insert a decision to close a review' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER document_workflow BEFORE INSERT OR UPDATE ON documents
    FOR EACH ROW EXECUTE FUNCTION check_document();

-- Lock the same document for a line edit as for submission. A header's
-- eligible company-supplier pair is held until the edit commits.
CREATE FUNCTION edit_draft() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    doc integer;
    kind varchar;
    state varchar;
BEGIN
    IF TG_ARGV[0] = 'INVOICE' THEN
        IF TG_OP = 'UPDATE' AND OLD.invoice_id <> NEW.invoice_id THEN
            RAISE EXCEPTION 'Cannot transfer an invoice or its lines' USING ERRCODE = '23514';
        END IF;
        doc := CASE WHEN TG_OP = 'DELETE' THEN OLD.invoice_id ELSE NEW.invoice_id END;
    ELSE
        IF TG_OP = 'UPDATE' AND OLD.po_id <> NEW.po_id THEN
            RAISE EXCEPTION 'Cannot transfer an order or its lines' USING ERRCODE = '23514';
        END IF;
        doc := CASE WHEN TG_OP = 'DELETE' THEN OLD.po_id ELSE NEW.po_id END;
    END IF;
    SELECT doc_type, status INTO kind, state FROM documents WHERE document_id = doc FOR UPDATE;
    IF NOT FOUND OR kind <> TG_ARGV[0] OR state <> 'DRAFT' THEN
        RAISE EXCEPTION 'Document % must be a draft of type %', doc, TG_ARGV[0] USING ERRCODE = '23514';
    END IF;
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;

    IF TG_TABLE_NAME IN ('invoices', 'purchase_orders') THEN
        PERFORM 1 FROM company_suppliers WHERE company_id = company_of(doc)
            AND supplier_id = NEW.supplier_id FOR KEY SHARE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Supplier is not linked to the uploading company' USING ERRCODE = '23514';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER invoice_draft BEFORE INSERT OR UPDATE OR DELETE ON invoices
    FOR EACH ROW EXECUTE FUNCTION edit_draft('INVOICE');
CREATE TRIGGER invoice_line_draft BEFORE INSERT OR UPDATE OR DELETE ON invoice_items
    FOR EACH ROW EXECUTE FUNCTION edit_draft('INVOICE');
CREATE TRIGGER order_draft BEFORE INSERT OR UPDATE OR DELETE ON purchase_orders
    FOR EACH ROW EXECUTE FUNCTION edit_draft('PURCHASE_ORDER');
CREATE TRIGGER order_line_draft BEFORE INSERT OR UPDATE OR DELETE ON po_items
    FOR EACH ROW EXECUTE FUNCTION edit_draft('PURCHASE_ORDER');

-- edit_draft enforces disjointness. This deferred check enforces totality
-- after document creation or subtype removal, including deletion of a draft.
CREATE FUNCTION require_subtype() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    doc integer;
    kind varchar;
BEGIN
    CASE TG_TABLE_NAME
        WHEN 'documents' THEN doc := NEW.document_id;
        WHEN 'invoices' THEN doc := OLD.invoice_id;
        ELSE doc := OLD.po_id;
    END CASE;
    SELECT doc_type INTO kind FROM documents WHERE document_id = doc;
    IF FOUND AND (
        (kind = 'INVOICE' AND NOT EXISTS (SELECT 1 FROM invoices WHERE invoice_id = doc))
        OR (kind = 'PURCHASE_ORDER' AND NOT EXISTS (SELECT 1 FROM purchase_orders WHERE po_id = doc))
    ) THEN
        RAISE EXCEPTION 'Missing subtype for document %', doc USING ERRCODE = '23514';
    END IF;
    RETURN NULL;
END;
$$;
CREATE CONSTRAINT TRIGGER document_has_subtype AFTER INSERT ON documents
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_subtype();
CREATE CONSTRAINT TRIGGER retain_invoice AFTER DELETE ON invoices
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_subtype();
CREATE CONSTRAINT TRIGGER retain_order AFTER DELETE ON purchase_orders
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_subtype();

-- 7. Review evidence and final decisions
-- Lock the affected document so a new blocker cannot race its approval.
CREATE FUNCTION check_evidence() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    doc integer;
    state varchar;
BEGIN
    IF TG_TABLE_NAME = 'duplicate_flags' THEN
        IF TG_OP = 'UPDATE' AND (OLD.original_document_id, OLD.duplicate_document_id)
            IS DISTINCT FROM (NEW.original_document_id, NEW.duplicate_document_id) THEN
            RAISE EXCEPTION 'Comparison endpoints are fixed' USING ERRCODE = '23514';
        END IF;
        doc := NEW.duplicate_document_id;
        IF company_of(doc) <> company_of(NEW.original_document_id) THEN
            RAISE EXCEPTION 'Cannot compare documents from different companies' USING ERRCODE = '23514';
        END IF;
    ELSE
        IF TG_OP = 'UPDATE' AND OLD.document_id <> NEW.document_id THEN
            RAISE EXCEPTION 'Cannot move a finding' USING ERRCODE = '23514';
        END IF;
        doc := NEW.document_id;
    END IF;
    SELECT status INTO state FROM documents WHERE document_id = doc FOR UPDATE;
    IF state IN ('APPROVED', 'REJECTED') THEN
        RAISE EXCEPTION 'Review is closed for document %', doc USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER check_issue BEFORE INSERT OR UPDATE ON validation_issues
    FOR EACH ROW EXECUTE FUNCTION check_evidence();
CREATE TRIGGER check_duplicate BEFORE INSERT OR UPDATE ON duplicate_flags
    FOR EACH ROW EXECUTE FUNCTION check_evidence();
CREATE TRIGGER keep_findings BEFORE DELETE ON validation_issues
    FOR EACH ROW EXECUTE FUNCTION reject_change();
CREATE TRIGGER keep_flags BEFORE DELETE ON duplicate_flags
    FOR EACH ROW EXECUTE FUNCTION reject_change();

-- Match only submitted documents, whose suppliers can no longer change.
CREATE FUNCTION check_match() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'UPDATE' AND (NEW.invoice_id, NEW.po_id) IS DISTINCT FROM (OLD.invoice_id, OLD.po_id) THEN
        RAISE EXCEPTION 'Match endpoints are fixed' USING ERRCODE = '23514';
    END IF;
    IF company_of(NEW.invoice_id) <> company_of(NEW.po_id) OR NOT EXISTS (
        SELECT 1 FROM invoices i JOIN purchase_orders p ON p.supplier_id = i.supplier_id
        JOIN documents di ON di.document_id = i.invoice_id
        JOIN documents dp ON dp.document_id = p.po_id
        WHERE i.invoice_id = NEW.invoice_id AND p.po_id = NEW.po_id
          AND di.status <> 'DRAFT' AND dp.status <> 'DRAFT'
    ) THEN
        RAISE EXCEPTION 'Match requires submitted documents with the same company and supplier'
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER eligible_match BEFORE INSERT OR UPDATE ON invoice_po_matches
    FOR EACH ROW EXECUTE FUNCTION check_match();

-- AFTER INSERT makes the decision visible to the status guard. A failed
-- check rolls back both writes. A conflicting insert cannot close a review.
CREATE FUNCTION close_review() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    doc documents%ROWTYPE;
BEGIN
    SELECT * INTO doc FROM documents WHERE document_id = NEW.document_id FOR UPDATE;
    IF doc.status <> 'IN_REVIEW' OR NEW.reviewer_id = doc.uploaded_by THEN
        RAISE EXCEPTION 'Decision requires an open review and a different employee' USING ERRCODE = '23514';
    END IF;
    PERFORM 1 FROM employees WHERE employee_id = NEW.reviewer_id
        AND company_id = company_of(doc.document_id) AND role = 'REVIEWER' AND is_active FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'An active reviewer from the same company is required' USING ERRCODE = '23514';
    END IF;
    IF NEW.decision = 'APPROVED' AND (
        EXISTS (SELECT 1 FROM validation_issues WHERE document_id = doc.document_id
                AND severity = 'BLOCKING' AND NOT is_resolved)
        OR EXISTS (SELECT 1 FROM duplicate_flags WHERE duplicate_document_id = doc.document_id
                   AND status IN ('PENDING', 'CONFIRMED'))
    ) THEN
        RAISE EXCEPTION 'Resolve blocking findings and suspected duplicates before approval'
            USING ERRCODE = '23514';
    END IF;

    UPDATE documents SET status = NEW.decision WHERE document_id = doc.document_id;
    RETURN NULL;
END;
$$;
CREATE TRIGGER record_decision AFTER INSERT ON approvals
    FOR EACH ROW EXECUTE FUNCTION close_review();

COMMIT;
