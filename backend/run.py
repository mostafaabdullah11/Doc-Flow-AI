"""Launch DocFlow against the existing MySQL server or an isolated demo schema."""
import argparse
import os
import secrets
import sys
from contextlib import contextmanager, nullcontext
from pathlib import Path
from tempfile import TemporaryDirectory

import mysql.connector
import pymupdf
import uvicorn
from argon2 import PasswordHasher

from db import acquire_write_lock, connect, validate

ROOT = Path(__file__).resolve().parents[1]
TABLES = {
    "companies", "employees", "suppliers", "company_suppliers", "documents",
    "invoices", "invoice_items", "purchase_orders", "po_items",
    "extraction_results", "validation_issues", "duplicate_flags",
    "invoice_po_matches", "approvals",
}


def sample_files(cur, folder):
    """Reconstruct source PDFs for the synthetic fixture only."""
    cur.execute("""SELECT d.file_path,d.document_id,d.doc_type,s.name,s.tax_number,
        coalesce(invoice_number,po_number) ref,coalesce(invoice_date,order_date) issued,
        coalesce(due_date,delivery_date) deadline,coalesce(i.currency,p.currency) currency,
        subtotal,tax_amount,coalesce(i.total_amount,p.total_amount) amount
        FROM documents d JOIN employees e ON e.employee_id=d.uploaded_by
        JOIN companies c ON c.company_id=e.company_id
        LEFT JOIN invoices i ON d.document_id=i.invoice_id
        LEFT JOIN purchase_orders p ON d.document_id=p.po_id
        JOIN suppliers s ON s.supplier_id=coalesce(i.supplier_id,p.supplier_id)
        WHERE c.tax_number IN ('DEMO-C01','DEMO-C02','DEMO-C03')
          AND d.document_id BETWEEN 1 AND 30
          AND d.file_path=CONCAT('demo/company-',e.company_id,'/doc-',d.document_id,'.pdf')""")
    for doc in cur.fetchall():
        invoice = doc["doc_type"] == "INVOICE"
        cur.execute("SELECT description, quantity, unit_price FROM " +
                    ("invoice_items WHERE invoice_id=%s" if invoice else "po_items WHERE po_id=%s")
                    + " ORDER BY line_no", (doc["document_id"],))
        path = (folder / doc["file_path"]).resolve()
        if not path.is_relative_to(folder.resolve()) or path.exists():
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        with pymupdf.open() as pdf:
            page = pdf.new_page()
            page.insert_text((45, 60), doc["name"], fontsize=21, color=(0, .33, .32))
            lines = ["Tax number: " + doc["tax_number"], "", ("Invoice" if invoice else "Purchase order")
                     + " # " + (doc["ref"] or ""), f"Date: {doc['issued'] or ''}",
                     ("Due date: " if invoice else "Delivery date: ") + str(doc["deadline"]),
                     "Currency: " + (doc["currency"] or ""), "", "Description                      Qty      Unit price"]
            for line in cur.fetchall():
                lines.append(f"{line['description']:<30} {line['quantity']:>7} {line['unit_price']:>13}")
            if invoice:
                lines += ["", f"Subtotal: {doc['subtotal']}", f"Tax: {doc['tax_amount']}"]
            lines += [f"Total: {doc['amount']}", "", "Synthetic document for the DocFlow AI demonstration"]
            page.insert_text((45, 95), "\n".join(lines), fontname="cour", fontsize=12, lineheight=1.65)
            pdf.save(path)


def sql_statements(source):
    """Read this project's line-delimited MySQL scripts, including routines."""
    delimiter = ";"
    pending = []
    for line in source.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("--"):
            continue
        if stripped.upper().startswith("DELIMITER "):
            if pending:
                raise ValueError("Unexpected DELIMITER inside a statement.")
            delimiter = stripped.split(None, 1)[1]
            continue
        # The supplied scripts only use end-of-line comments after a delimiter.
        if delimiter + " --" in line:
            line = line.split(delimiter + " --", 1)[0] + delimiter
        pending.append(line)
        if line.rstrip().endswith(delimiter):
            statement = "\n".join(pending).rstrip()[:-len(delimiter)].strip()
            pending = []
            if statement:
                yield statement
    if pending:
        raise ValueError("Unterminated SQL statement.")


def execute_script(cur, source):
    for statement in sql_statements(source):
        # The launcher selects a newly created, isolated schema itself.
        # Never run the hard-coded schema creation or USE from the Workbench scripts.
        upper = statement.upper()
        if upper.startswith(("CREATE DATABASE ", "USE ")):
            continue
        cur.execute(statement)
        if cur.with_rows:
            cur.fetchall()
        while cur.nextset():
            if cur.with_rows:
                cur.fetchall()


def verify_database():
    db = connect()
    try:
        with db.cursor(buffered=True) as cur:
            cur.execute("SELECT VERSION(), DATABASE()")
            version, name = cur.fetchone()
            if "MariaDB" in version or not version.startswith(("8.", "9.")):
                raise RuntimeError(f"Use MySQL 8.0.17 or newer, not {version}.")
            cur.execute("SHOW TABLES")
            missing = TABLES - {row[0] for row in cur.fetchall()}
            if missing:
                raise RuntimeError("Missing tables: " + ", ".join(sorted(missing)) +
                                   ". Run 01_schema.sql in MySQL Workbench first.")
            cur.execute("SHOW TRIGGERS")
            triggers = cur.fetchall()
            if len(triggers) < 38:
                raise RuntimeError("The MySQL workflow triggers are missing. Check 01_schema.sql.")
            validate(cur)
        print(f"Connected to MySQL {version} | database: {name}", flush=True)
    finally:
        db.close()


def prepare_demo(folder):
    """Explicitly provision passwords for the three synthetic Reed accounts only."""
    db = connect()
    accounts = {}
    try:
        db.start_transaction(isolation_level="READ COMMITTED")
        with db.cursor(dictionary=True, buffered=True) as cur:
            if not acquire_write_lock(cur):
                raise RuntimeError("Another DocFlow change is running. Please try again.")
            cur.execute("""SELECT e.employee_id,e.email,e.role FROM employees e
                JOIN companies c ON c.company_id=e.company_id
                WHERE c.tax_number='DEMO-C01' AND e.is_active
                AND e.email IN ('mona@reed.example','omar@reed.example','hana@reed.example')""")
            people = cur.fetchall()
            expected = {"mona@reed.example": "ADMIN", "omar@reed.example": "REVIEWER",
                        "hana@reed.example": "UPLOADER"}
            if {p["email"]: p["role"] for p in people} != expected:
                raise RuntimeError("The three original Reed demo accounts were not found. "
                                   "Use normal launch and register a company instead.")
            sample_files(cur, folder)
            for person in people:
                password = secrets.token_urlsafe(12)
                cur.execute("UPDATE employees SET password_hash=%s WHERE employee_id=%s",
                            (PasswordHasher().hash(password), person["employee_id"]))
                accounts[person["role"]] = {"email": person["email"], "password": password}
            validate(cur)
        db.commit()
        return accounts
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()


@contextmanager
def demo():
    """Create and remove only a uniquely named temporary database on MySQL."""
    name = "docflow_demo_" + secrets.token_hex(10)
    previous = {key: os.environ.get(key) for key in ("DB_NAME", "DOCFLOW_FILES")}
    with TemporaryDirectory(prefix="docflow-demo-") as tmp:
        admin = connect(server_only=True)
        created = False
        try:
            admin.autocommit = True
            with admin.cursor(buffered=True) as cur:
                cur.execute(f"CREATE DATABASE `{name}` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin")
                created = True
            os.environ["DB_NAME"] = name
            os.environ["DOCFLOW_FILES"] = str(Path(tmp) / "uploads")
            db = connect()
            try:
                with db.cursor(buffered=True) as cur:
                    for filename in ("01_schema.sql", "02_seed.sql"):
                        execute_script(cur, (ROOT / "database" / filename).read_text(encoding="utf-8"))
                db.commit()
            finally:
                db.close()
            verify_database()
            yield prepare_demo(Path(os.environ["DOCFLOW_FILES"]))
        finally:
            for key, value in previous.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value
            try:
                if created:
                    with admin.cursor(buffered=True) as cur:
                        cur.execute(f"DROP DATABASE `{name}`")
            finally:
                admin.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--demo", action="store_true", help="Use a new disposable MySQL schema.")
    group.add_argument("--prepare-demo", action="store_true",
                       help="Generate missing seed PDFs and reset only the three Reed demo passwords.")
    args = parser.parse_args()
    if not (ROOT / "frontend/dist/index.html").exists():
        raise SystemExit("Build the frontend: cd frontend; npm.cmd ci; npm.cmd run build")
    try:
        if not args.demo:
            verify_database()
        context = demo() if args.demo else nullcontext(
            prepare_demo(Path(os.getenv("DOCFLOW_FILES", ROOT / ".local" / "uploads")))
            if args.prepare_demo else None)
        with context as accounts:
            if accounts:
                print("Temporary demonstration." if args.demo else "Demo passwords updated in your existing database.")
                for role, account in accounts.items():
                    print(role, account["email"], account["password"], flush=True)
            print("Open http://127.0.0.1:" + os.getenv("DOCFLOW_PORT", "8000") + "/", flush=True)
            uvicorn.run("main:app", host="127.0.0.1", port=int(os.getenv("DOCFLOW_PORT", "8000")))
    except mysql.connector.Error as exc:
        raise SystemExit(f"MySQL error {exc.errno}: {exc.msg}. Check MySQL service, credentials, permissions and schema.") from None
    except RuntimeError as exc:
        raise SystemExit(str(exc)) from None


if __name__ == "__main__":
    main()
