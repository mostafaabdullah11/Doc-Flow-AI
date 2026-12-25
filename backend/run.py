"""Run the local application with DATABASE_URL or an explicitly temporary --demo."""
import os
import secrets
import shutil
import socket
import subprocess
import sys
from contextlib import contextmanager, nullcontext
from pathlib import Path
from tempfile import TemporaryDirectory

import psycopg2
import pymupdf
import uvicorn
from argon2 import PasswordHasher
from psycopg2.extensions import make_dsn
from psycopg2.extras import RealDictCursor

ROOT = Path(__file__).resolve().parents[1]


def sample_files(cur, folder):
    """Reconstruct source PDFs for the synthetic fixture only."""
    cur.execute("""SELECT d.file_path,d.document_id,d.doc_type,s.name,s.tax_number,
        coalesce(invoice_number,po_number) ref,coalesce(invoice_date,order_date) issued,
        coalesce(due_date,delivery_date) deadline,coalesce(i.currency,p.currency) currency,
        subtotal,tax_amount,coalesce(i.total_amount,p.total_amount) amount
        FROM documents d LEFT JOIN invoices i ON d.document_id=i.invoice_id
        LEFT JOIN purchase_orders p ON d.document_id=p.po_id
        JOIN suppliers s ON s.supplier_id=coalesce(i.supplier_id,p.supplier_id)""")
    for doc in cur.fetchall():
        invoice = doc["doc_type"] == "INVOICE"
        cur.execute("SELECT description, quantity, unit_price FROM " +
                    ("invoice_items WHERE invoice_id=%s" if invoice else "po_items WHERE po_id=%s")
                    + " ORDER BY line_no", (doc["document_id"],))
        path = folder / doc["file_path"]
        path.parent.mkdir(parents=True, exist_ok=True)
        with pymupdf.open() as pdf:
            page = pdf.new_page()
            page.insert_text((45, 60), doc["name"], fontsize=21, color=(0, .33, .32))
            lines = ["Tax number: " + doc["tax_number"], "", ("Invoice" if invoice else "Purchase order")
                     + " # " + (doc["ref"] or ""), f"Date: {doc['issued'] or ''}",
                     ("Due date: " if invoice else "Delivery date: ") + str(doc["deadline"]),
                     "Currency: " + doc["currency"], "", "Description                      Qty      Unit price"]
            for line in cur.fetchall():
                lines.append(f"{line['description']:<30} {line['quantity']:>7} {line['unit_price']:>13}")
            if invoice:
                lines += ["", f"Subtotal: {doc['subtotal']}", f"Tax: {doc['tax_amount']}"]
            lines += [f"Total: {doc['amount']}", "", "Synthetic document for the DocFlow AI demonstration"]
            page.insert_text((45, 95), "\n".join(lines), fontname="cour", fontsize=12, lineheight=1.65)
            pdf.save(path)


@contextmanager
def demo():
    for name in ("initdb", "pg_ctl"):
        if not shutil.which(name):
            raise SystemExit(f"Add PostgreSQL's bin folder to PATH. Missing {name}.")
    with TemporaryDirectory(prefix="docflow-demo-") as tmp:
        folder = Path(tmp)
        data = folder / "cluster"
        pwfile = folder / "init-password"
        pw = secrets.token_urlsafe(32)
        pwfile.write_text(pw, encoding="ascii")
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        subprocess.run(["initdb", "-D", data, "-U", "demo", "--locale=C", "-E", "UTF8", "-A",
                        "scram-sha-256", "--pwfile", pwfile], check=True, stdout=subprocess.DEVNULL)
        pwfile.unlink()
        try:
            subprocess.run(["pg_ctl", "-D", data, "-l", folder / "pg.log", "-o",
                            f"-h 127.0.0.1 -p {port}", "-w", "start"], check=True)
            os.environ["DATABASE_URL"] = make_dsn(host="127.0.0.1", port=port, dbname="postgres",
                                                  user="demo", password=pw)
            os.environ["DOCFLOW_FILES"] = str(folder / "uploads")
            db = psycopg2.connect(os.environ["DATABASE_URL"])
            db.autocommit = True
            try:
                with db.cursor(cursor_factory=RealDictCursor) as cur:
                    cur.execute("SHOW data_directory")
                    if Path(cur.fetchone()["data_directory"]).resolve() != data.resolve():
                        raise RuntimeError("Unexpected database. Aborting demo setup.")
                    for sql in ("01_schema.sql", "02_seed.sql"):
                        cur.execute((ROOT / "database" / sql).read_text(encoding="utf-8"))
                    sample_files(cur, folder / "uploads")
                    accounts = {}
                    for account in ("mona", "omar", "hana"):
                        password = secrets.token_urlsafe(10)
                        login = account + "@reed.example"
                        cur.execute("UPDATE employees SET password_hash=%s WHERE email=%s RETURNING role",
                                    (PasswordHasher().hash(password), login))
                        accounts[cur.fetchone()["role"]] = {"email": login, "password": password}
            finally:
                db.close()
            yield accounts
        finally:
            if (data / "postmaster.pid").exists():
                subprocess.run(["pg_ctl", "-D", data, "-m", "fast", "-w", "stop"], check=True)


if __name__ == "__main__":
    if not (ROOT / "frontend/dist/index.html").exists():
        raise SystemExit("Build the frontend with npm --prefix frontend run build first.")
    temporary = "--demo" in sys.argv
    if not temporary and not os.getenv("DATABASE_URL"):
        raise SystemExit("Set DATABASE_URL to a configured DocFlow database or use --demo.")
    with (demo() if temporary else nullcontext()) as accounts:
        if temporary:
            print("Temporary demo. Files and changes expire when this process stops.")
            for role, account in accounts.items():
                print(role, account["email"], account["password"], flush=True)
        uvicorn.run("main:app", host="127.0.0.1", port=int(os.getenv("DOCFLOW_PORT", "8000")))
