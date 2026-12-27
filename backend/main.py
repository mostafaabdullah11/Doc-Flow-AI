"""Single-process local API. Use run.py with MySQL connection settings."""
import os
import re
import secrets
import time
from contextlib import contextmanager, suppress
from datetime import date
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path
from threading import Lock
from typing import Literal

import mysql.connector
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError
from fastapi import Depends, FastAPI, File, Form, HTTPException, Request, Response, UploadFile
from fastapi.exceptions import RequestValidationError
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field, ConfigDict

from db import acquire_write_lock, connect, validate
from extraction import inspect_file, read_source, suggestions

ROOT = Path(__file__).resolve().parents[1]
FILES = Path(os.getenv("DOCFLOW_FILES", ROOT / ".local" / "uploads")).resolve()
app = FastAPI(title="DocFlow AI")
passwords = PasswordHasher()
sessions = {}
session_lock = Lock()
SESSION_SECONDS = 8 * 3600


def require(ok, message, code=422):
    if not ok:
        raise HTTPException(code, message)


@app.middleware("http")
async def protect(request: Request, call_next):
    # No cross-origin permissions. Cross-site forms cannot set this header.
    if request.method not in ("GET", "HEAD") and request.headers.get("X-DocFlow") != "1":
        return JSONResponse({"detail": "Use the DocFlow workspace."}, status_code=403)
    response = await call_next(request)
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["X-Frame-Options"] = "SAMEORIGIN"
    if request.url.path.startswith("/api/"):
        response.headers["Cache-Control"] = "no-store"
    return response


@app.exception_handler(RequestValidationError)
def invalid(request, exc):
    err = exc.errors()[0]
    field = " ".join(str(v) for v in err["loc"][1:]).replace("_", " ")
    return JSONResponse({"detail": f"Check {field or 'the form'}. {err['msg']}"}, status_code=422)


@contextmanager
def database(write=False):
    db = None
    try:
        db = connect()
        # A read request sees one consistent snapshot; writes see the latest commits.
        db.start_transaction(isolation_level="READ COMMITTED" if write else "REPEATABLE READ",
                             readonly=not write)
        with db.cursor(dictionary=True, buffered=True) as cur:
            if write:
                require(acquire_write_lock(cur), "Another change is in progress. Please retry.", 409)
            yield cur
            if write:
                validate(cur)
        db.commit()
    except mysql.connector.Error as exc:
        if db:
            with suppress(mysql.connector.Error):
                db.rollback()
        if exc.errno == 1062:
            raise HTTPException(409, "That account, registration, link or decision already exists.") from exc
        if exc.errno == 1644:
            raise HTTPException(409, exc.msg) from exc
        if exc.errno in (1048, 1264, 1265, 1292, 1366, 1406, 1451, 1452, 3819, 4025):
            raise HTTPException(422, "Check the field lengths, values and linked records.") from exc
        if exc.errno in (1205, 1213, 3572):
            raise HTTPException(409, "Another change is in progress. Please retry.") from exc
        if exc.errno in (1044, 1045, 1049, 2002, 2003, 2006, 2013, 2055) or isinstance(exc, mysql.connector.errors.InterfaceError):
            raise HTTPException(503, "Cannot connect to MySQL. Check the server and connection settings.") from exc
        raise
    except Exception:
        if db:
            with suppress(mysql.connector.Error):
                db.rollback()
        raise
    finally:
        if db:
            db.close()  # releases the connection-scoped write lock


def json_record(record):
    if record is not None:
        for key in ("is_active", "is_resolved", "shared"):
            if key in record:
                record[key] = bool(record[key])
    return record


def one(cur, query, args=()):
    cur.execute(query, args)
    return json_record(cur.fetchone())


def rows(cur, query, args=()):
    cur.execute(query, args)
    return [json_record(record) for record in cur.fetchall()]


PROFILE = """SELECT e.employee_id,e.full_name,e.email,e.role,e.company_id,c.name company
             FROM employees e JOIN companies c USING(company_id)
             WHERE e.employee_id=%s AND e.is_active"""


def current(request: Request):
    token = request.cookies.get("df_session")
    with session_lock:
        employee, expires = sessions.get(token, (None, 0))
    require(expires > time.time(), "Sign in to continue.", 401)
    with database() as cur:
        user = one(cur, PROFILE, (employee,))
    require(user, "Account inactive.", 401)
    return user


def allowed(user, role):
    require(user["role"] == role, "Your role cannot perform this action.", 403)


def sign_in(response, user):
    token = secrets.token_urlsafe(32)
    now = time.time()
    with session_lock:
        for old in [key for key, (_, end) in sessions.items() if end <= now]:
            sessions.pop(old)
        sessions[token] = (user["employee_id"], now + SESSION_SECONDS)
    response.set_cookie("df_session", token, httponly=True, samesite="strict",
                        secure=os.getenv("DOCFLOW_HTTPS") == "1", max_age=SESSION_SECONDS)
    return user


class Credentials(BaseModel):
    email: str
    password: str = Field(min_length=1, max_length=128)


class Registration(Credentials):
    full_name: str
    company: str
    tax_number: str


def email(value):
    normalized = value.strip().lower()
    require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._%+-]*@[A-Za-z0-9-]+(?:[.][A-Za-z0-9-]+)*[.][A-Za-z]{2,}", normalized), "Enter a valid email address.")
    return normalized


def new_password(value):
    require(value and len(value.strip()) >= 8 and len(value) <= 128, "Use 8 to 128 characters for the password.")
    return passwords.hash(value)


@app.post("/api/register", status_code=201)
def register(data: Registration, response: Response):
    login = email(data.email)
    encoded = new_password(data.password)
    with database(write=True) as cur:
        cur.execute("INSERT INTO companies(name,tax_number) VALUES(%s,%s)",
                    (data.company.strip(), data.tax_number.strip()))
        company_id = cur.lastrowid
        cur.execute("""INSERT INTO employees(company_id,full_name,email,password_hash,role)
                       VALUES(%s,%s,%s,%s,'ADMIN')""",
                    (company_id, data.full_name.strip(), login, encoded))
        user = one(cur, PROFILE, (cur.lastrowid,))
    return sign_in(response, user)


@app.post("/api/login")
def login(data: Credentials, response: Response):
    with database() as cur:
        account = one(cur, "SELECT employee_id,password_hash FROM employees WHERE email=%s AND is_active",
                      (email(data.email),))
        try:
            valid = account and passwords.verify(account["password_hash"], data.password)
        except (VerificationError, InvalidHashError):
            valid = False
        require(valid, "Invalid email or password.", 401)
        user = one(cur, PROFILE, (account["employee_id"],))
    return sign_in(response, user)


@app.get("/api/me")
def me(user=Depends(current)):
    return user


@app.post("/api/logout")
def logout(request: Request, response: Response):
    with session_lock:
        sessions.pop(request.cookies.get("df_session"), None)
    response.delete_cookie("df_session")


class Company(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    name: str = Field(min_length=1, max_length=150)
    email: str | None = None
    phone: str | None = None


@app.get("/api/company")
def company(user=Depends(current)):
    allowed(user, "ADMIN")
    with database() as cur:
        return one(cur, "SELECT * FROM companies WHERE company_id=%s", (user["company_id"],))


@app.put("/api/company")
def edit_company(data: Company, user=Depends(current)):
    allowed(user, "ADMIN")
    with database(write=True) as cur:
        cur.execute("UPDATE companies SET name=%s,email=%s,phone=%s WHERE company_id=%s",
                    (data.name, email(data.email) if data.email else None, data.phone or None, user["company_id"]))


class Employee(BaseModel):
    full_name: str
    email: str
    role: Literal["ADMIN", "UPLOADER", "REVIEWER"]
    password: str | None = None
    is_active: bool = True


@app.get("/api/employees")
def employees(user=Depends(current)):
    allowed(user, "ADMIN")
    with database() as cur:
        return rows(cur, """SELECT employee_id,full_name,email,role,is_active FROM employees
                         WHERE company_id=%s ORDER BY full_name""", (user["company_id"],))


@app.post("/api/employees")
@app.put("/api/employees/{emp}")
def save_employee(data: Employee, emp: int | None = None, user=Depends(current)):
    allowed(user, "ADMIN")
    fields = (data.full_name.strip(), email(data.email), data.role, data.is_active,
              new_password(data.password) if data.password or emp is None else None, user["company_id"])
    with database(write=True) as cur:
        if emp is None:
            cur.execute("""INSERT INTO employees(full_name,email,role,is_active,password_hash,company_id)
                        VALUES (%s,%s,%s,%s,%s,%s)""", fields)
        else:
            cur.execute("""UPDATE employees SET full_name=%s,email=%s,role=%s,is_active=%s,
                        password_hash=coalesce(%s,password_hash) WHERE company_id=%s AND employee_id=%s""",
                        fields + (emp,))
            require(cur.rowcount, "Employee not found.", 404)
    if emp and (data.password or not data.is_active):
        with session_lock:
            for token in [k for k, v in sessions.items() if v[0] == emp]:
                sessions.pop(token)


class Supplier(Company):
    tax_number: str
    street: str | None = None
    city: str | None = None
    country: str | None = None


@app.get("/api/suppliers")
def suppliers(user=Depends(current)):
    with database() as cur:
        return rows(cur, """SELECT s.*, EXISTS(SELECT 1 FROM company_suppliers x
                       WHERE x.supplier_id=s.supplier_id AND x.company_id<>cs.company_id) AS shared
                       FROM suppliers s JOIN company_suppliers cs USING(supplier_id)
                       WHERE cs.company_id=%s ORDER BY s.name""", (user["company_id"],))


@app.get("/api/suppliers/lookup")
def lookup(tax: str, user=Depends(current)):
    allowed(user, "ADMIN")
    with database() as cur:
        return one(cur, "SELECT name FROM suppliers WHERE tax_number=%s", (tax.strip(),))


@app.post("/api/suppliers")
@app.put("/api/suppliers/{sid}")
def save_supplier(data: Supplier, sid: int | None = None, user=Depends(current)):
    allowed(user, "ADMIN")
    cid = user["company_id"]
    contact = (email(data.email) if data.email else None, data.phone or None, data.street or None,
               data.city or None, data.country or None)
    with database(write=True) as cur:
        if sid is None:
            vendor = one(cur, "SELECT supplier_id,name FROM suppliers WHERE tax_number=%s", (data.tax_number,))
            if vendor:
                require(vendor["name"] == data.name, "Look up the tax number and confirm the supplier name.", 409)
            else:
                cur.execute("""INSERT INTO suppliers(name,tax_number,email,phone,street,city,country)
                               VALUES(%s,%s,%s,%s,%s,%s,%s)""",
                            (data.name, data.tax_number) + contact)
                vendor = {"supplier_id": cur.lastrowid}
            cur.execute("INSERT INTO company_suppliers VALUES(%s,%s)", (cid, vendor["supplier_id"]))
        else:
            cur.execute("""UPDATE suppliers SET email=%s,phone=%s,street=%s,city=%s,country=%s
                        WHERE supplier_id=%s AND EXISTS (SELECT 1 FROM company_suppliers
                        WHERE company_id=%s AND supplier_id=%s)""", contact + (sid, cid, sid))
            require(cur.rowcount, "Supplier not found.", 404)


@app.delete("/api/suppliers/{sid}")
def unlink(sid: int, user=Depends(current)):
    allowed(user, "ADMIN")
    with database(write=True) as cur:
        cur.execute("DELETE FROM company_suppliers WHERE company_id=%s AND supplier_id=%s",
                    (user["company_id"], sid))
        require(cur.rowcount, "Supplier not found.", 404)


# The uploader's company is the access boundary, even for shared suppliers.
DOC = """SELECT d.document_id,d.file_name,d.file_type,d.status,d.uploaded_by,d.doc_type,d.uploaded_at,
 e.full_name uploader, s.supplier_id,s.name supplier,s.tax_number,
 coalesce(i.invoice_number,p.po_number) AS reference,coalesce(i.invoice_date,p.order_date) issued,
 coalesce(i.due_date,p.delivery_date) deadline,coalesce(i.currency,p.currency) currency,
 i.subtotal,i.tax_amount,coalesce(i.total_amount,p.total_amount) total_amount
 FROM documents d JOIN employees e ON e.employee_id=d.uploaded_by
 LEFT JOIN invoices i ON i.invoice_id=d.document_id
 LEFT JOIN purchase_orders p ON p.po_id=d.document_id
 JOIN suppliers s ON s.supplier_id=coalesce(i.supplier_id,p.supplier_id)
 WHERE e.company_id=%s"""


def scope(user):
    if user["role"] == "UPLOADER":
        return DOC + " AND d.uploaded_by=%s", (user["company_id"], user["employee_id"])
    return DOC, (user["company_id"],)


def display_amounts(records):
    # Keep exact MySQL decimals through JSON, including draft round trips.
    for record in records:
        for key, value in record.items():
            if isinstance(value, Decimal):
                record[key] = str(value)
    return records


def document(cur, user, did, lock=False):
    sql, args = scope(user)
    doc = one(cur, sql + " AND d.document_id=%s" + (" FOR UPDATE OF d" if lock else ""), args + (did,))
    require(doc, "Document not found.", 404)
    return doc


def source(cur, did):
    filename = one(cur, "SELECT file_path FROM documents WHERE document_id=%s", (did,))["file_path"]
    path = (FILES / filename).resolve()
    require(path.is_relative_to(FILES), "Invalid storage reference.", 404)
    return path


@app.get("/api/documents")
def documents(user=Depends(current)):
    with database() as cur:
        sql, args = scope(user)
        return display_amounts(rows(cur, sql + " ORDER BY d.uploaded_at DESC, d.document_id DESC", args))


# Use only the named queries in the checked-in SQL file. The standalone demo
# setup, company selector and temporary view are never executed by the API.
REPORTS = dict(re.findall(
    r"^-- report: (\w+)\n(.*?);$",
    (ROOT / "database" / "03_queries.sql").read_text(encoding="utf-8"),
    re.MULTILINE | re.DOTALL,
))


def report_query(sql, report):
    query = "\n".join(line for line in REPORTS[report].splitlines()
                      if not line.lstrip().startswith("--")).strip()
    prefix = "WITH report_documents AS (" + sql + ")"
    return prefix + (", " + query[5:] if query.upper().startswith("WITH ") else " " + query)


@app.get("/api/dashboard")
def dashboard(start: date | None = None, end: date | None = None, supplier: int | None = None,
              kind: Literal["INVOICE", "PURCHASE_ORDER"] | None = None,
              report: str = "activity", user=Depends(current)):
    allowed(user, "ADMIN")
    require(report in REPORTS, "Unknown report.")
    require(not start or not end or start <= end, "Choose an end date on or after the start date.")
    sql, args = scope(user)
    for clause, value in [("d.uploaded_at >= %s", start), ("d.uploaded_at < DATE_ADD(%s, INTERVAL 1 DAY)", end),
                          ("s.supplier_id=%s", supplier), ("d.doc_type=%s", kind)]:
        if value is not None:
            sql += " AND " + clause
            args += (value,)
    with database() as cur:
        # Keep the report, cards and underlying documents on the same snapshot.
        grouped = report_query(sql, report)
        result = display_amounts(rows(cur, grouped, args))
        for record in result:
            record["document_ids"] = [int(value) for value in (record["document_ids"] or "").split(",") if value]
        return dict(
            report=result,
            summary=rows(cur, "SELECT status,count(*) AS count FROM (" + sql + ") x GROUP BY status", args),
            totals=rows(cur, """SELECT currency,doc_type,CAST(SUM(total_amount) AS CHAR) AS amount FROM (""" + sql +
                        """) x WHERE status='APPROVED' GROUP BY currency,doc_type ORDER BY currency,doc_type""", args),
            issues=one(cur, "SELECT count(*) AS count FROM validation_issues JOIN (" + sql +
                       ") x USING(document_id) WHERE NOT is_resolved AND status IN ('IN_REVIEW','DRAFT')", args)["count"],
            documents=display_amounts(rows(cur, sql + " ORDER BY d.uploaded_at DESC, d.document_id DESC", args)))


@app.post("/api/documents", status_code=201)
def upload(file: UploadFile = File(), kind: Literal["INVOICE", "PURCHASE_ORDER"] = Form(),
           supplier: int = Form(), user=Depends(current)):
    allowed(user, "UPLOADER")
    content = file.file.read(10_485_761)
    require(0 < len(content) <= 10_485_760, "Choose a nonempty file up to 10 MB.")
    mime, ext = inspect_file(content)
    FILES.mkdir(parents=True, exist_ok=True)
    path = FILES / (secrets.token_hex(24) + ext)
    try:
        with database(write=True) as cur:
            cur.execute("""INSERT INTO documents(file_name,file_type,file_path,doc_type,uploaded_by)
                VALUES(%s,%s,%s,%s,%s)""",
                (Path(file.filename or "upload").name, mime, path.name, kind, user["employee_id"]))
            row = {"document_id": cur.lastrowid}
            statement = ("INSERT INTO invoices(invoice_id,supplier_id) VALUES(%s,%s)" if kind == "INVOICE"
                         else "INSERT INTO purchase_orders(po_id,supplier_id) VALUES(%s,%s)")
            cur.execute(statement, (row["document_id"], supplier))
            path.write_bytes(content)
        return row
    except Exception:
        path.unlink(missing_ok=True)
        raise


@app.get("/api/documents/{did}/file")
def file_view(did: int, user=Depends(current)):
    with database() as cur:
        doc = document(cur, user, did)
        path = source(cur, did)
    require(path.is_file(), "The source file is unavailable for this record.", 404)
    return FileResponse(path, media_type=doc["file_type"], filename=doc["file_name"],
                        content_disposition_type="inline")


@app.get("/api/documents/{did}")
def detail(did: int, user=Depends(current)):
    with database() as cur:
        doc = document(cur, user, did)
        doc["available"] = source(cur, did).is_file()
        line_query = ("FROM invoice_items WHERE invoice_id=%s" if doc["doc_type"] == "INVOICE"
                      else "FROM po_items WHERE po_id=%s")
        doc["lines"] = rows(cur, "SELECT description,quantity,unit_price " + line_query + " ORDER BY line_no", (did,))
        doc["extractions"] = rows(cur, """SELECT * FROM extraction_results WHERE document_id=%s
                                       ORDER BY extracted_at DESC,result_id DESC""", (did,))
        display_amounts([doc, *doc["lines"]])
        doc["supplier_tax"] = latest_tax(cur, did)
        doc["issues"] = rows(cur, "SELECT * FROM validation_issues WHERE document_id=%s ORDER BY issue_id", (did,))
        doc["decision"] = one(cur, """SELECT a.*, e.full_name FROM approvals a JOIN employees e
                           ON a.reviewer_id=e.employee_id WHERE a.document_id=%s""", (did,))
        if user["role"] != "UPLOADER":
            doc["flags"] = rows(cur, """SELECT original_document_id other_id,similarity_score score,status
                                      FROM duplicate_flags WHERE duplicate_document_id=%s""", (did,))
            doc["matches"] = rows(cur, """SELECT CASE WHEN invoice_id=%s THEN po_id ELSE invoice_id END other_id,
                         match_score score,status FROM invoice_po_matches WHERE invoice_id=%s OR po_id=%s
                         ORDER BY match_score DESC""", (did, did, did))
        return doc


@app.post("/api/documents/{did}/extract")
def extract(did: int, user=Depends(current)):
    allowed(user, "UPLOADER")
    with database() as cur:
        doc = document(cur, user, did)
        require(doc["status"] == "DRAFT", "This document is no longer editable.", 409)
        path = source(cur, did)
    require(path.is_file(), "Source file unavailable.", 404)
    text, engine, confidence, error = read_source(path)
    with database(write=True) as cur:
        doc = document(cur, user, did, True)
        require(doc["status"] == "DRAFT", "This document has been submitted.", 409)
        cur.execute("""INSERT INTO extraction_results(document_id,engine,language,raw_text,confidence_score)
                    VALUES(%s,%s,%s,%s,%s)""", (did, engine, "eng" if "Tesseract" in engine else None, text, confidence))
    return {"fields": suggestions(text or ""), "warning": error}


def latest_tax(cur, did):
    result = one(cur, """SELECT raw_text FROM extraction_results
                      WHERE document_id=%s AND raw_text IS NOT NULL
                      ORDER BY extracted_at DESC,result_id DESC LIMIT 1""", (did,))
    return suggestions(result["raw_text"]).get("supplier_tax") if result else None


class Line(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    description: str = Field(min_length=1, max_length=500)
    quantity: Decimal = Field(gt=0, max_digits=12, decimal_places=3)
    unit_price: Decimal = Field(ge=0, max_digits=15, decimal_places=4)


Money = Decimal | None


class Draft(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    supplier_id: int
    supplier_tax: str | None = Field(None, max_length=50)
    reference: str | None = Field(None, max_length=80)
    issued: date | None = None
    deadline: date | None = None
    currency: str | None = Field(None, pattern="^[A-Z]{3}$")
    subtotal: Money = Field(None, ge=0, max_digits=18, decimal_places=2)
    tax_amount: Money = Field(None, ge=0, max_digits=18, decimal_places=2)
    total_amount: Money = Field(None, ge=0, max_digits=18, decimal_places=2)
    lines: list[Line] = Field(max_length=500)
    submit: bool = False


def submit(cur, user, did, data, invoice):
    require(data.lines and data.reference and data.issued and data.currency and data.total_amount is not None,
            "Add the reference, issue date, currency, printed amount and at least one complete line.")
    require(not invoice or (data.tax_amount is not None and data.subtotal is not None),
            "Enter the printed subtotal and tax, including zero tax.")

    # The uploader can correct a misread tax number before submission.
    tax_number = data.supplier_tax or latest_tax(cur, did)
    if tax_number:
        vendor = one(cur, "SELECT tax_number FROM suppliers WHERE supplier_id=%s", (data.supplier_id,))
        require(vendor and vendor["tax_number"] == tax_number,
                "The supplier tax number differs from the selected supplier. Check the source and correct the draft.")

    def issue(code, field, message, severity="BLOCKING"):
        cur.execute("""INSERT INTO validation_issues(document_id,rule_code,field_name,message,severity)
                    VALUES(%s,%s,%s,%s,%s)""", (did, code, field, message, severity))

    net = sum((line.quantity * line.unit_price).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
              for line in data.lines)
    expected = net + (data.tax_amount if invoice else 0)
    if invoice and data.subtotal != net:
        issue("SUBTOTAL_MISMATCH", "subtotal", f"Line subtotal {net:.2f} differs from printed {data.subtotal:.2f}.")
    if expected != data.total_amount:
        issue("TOTAL_MISMATCH", "total_amount", f"Expected {expected:.2f} {data.currency}, printed {data.total_amount:.2f}.")
    if data.deadline and data.deadline < data.issued:
        issue("DATE_ORDER", "deadline", "The deadline precedes the issue date.", "WARNING")
    # Serialize candidate discovery per company, including simultaneous submissions.
    cur.execute("SELECT company_id FROM companies WHERE company_id=%s FOR UPDATE", (user["company_id"],))
    cur.execute("UPDATE documents SET status='IN_REVIEW' WHERE document_id=%s", (did,))
    others = rows(cur, DOC + """ AND d.document_id<>%s AND d.status<>'DRAFT' AND s.supplier_id=%s""",
                  (user["company_id"], did, data.supplier_id))
    for other in others:
        other_id = other["document_id"]
        same_amount = data.currency == other["currency"] and data.total_amount == other["total_amount"]
        if (other["doc_type"] == "INVOICE") == invoice:
            # An identical reference qualifies. Matching totals and dates increase confidence.
            score = (60 * (other["reference"].casefold() == data.reference.casefold())
                     + 25 * same_amount + 15 * (data.issued == other["issued"]))
            if score >= 60:
                cur.execute("""INSERT INTO duplicate_flags(original_document_id,duplicate_document_id,similarity_score)
                            VALUES(%s,%s,%s)""", (other_id, did, score))
        elif other["status"] != "REJECTED":
            inv, po = (did, other_id) if invoice else (other_id, did)
            net_amount = data.subtotal if invoice else other["subtotal"]
            order_amount = other["total_amount"] if invoice else data.total_amount
            score = 30 + 20 * (data.currency == other["currency"]) + 40 * (net_amount == order_amount)
            score += 10 * (abs((data.issued - other["issued"]).days) <= 30)
            cur.execute("""INSERT INTO invoice_po_matches(invoice_id,po_id,match_score) VALUES(%s,%s,%s)""",
                        (inv, po, score))


@app.put("/api/documents/{did}")
def edit(did: int, data: Draft, user=Depends(current)):
    allowed(user, "UPLOADER")
    with database(write=True) as cur:
        doc = document(cur, user, did, True)
        require(doc["status"] == "DRAFT", "This document has already been submitted.", 409)
        invoice = doc["doc_type"] == "INVOICE"
        values = (data.supplier_id, data.reference or None, data.issued, data.deadline, data.currency)
        if invoice:
            cur.execute("""UPDATE invoices SET supplier_id=%s,invoice_number=%s,invoice_date=%s,
                        due_date=%s,currency=%s,subtotal=%s,tax_amount=%s,total_amount=%s WHERE invoice_id=%s""",
                        values + (data.subtotal, data.tax_amount, data.total_amount, did))
            cur.execute("DELETE FROM invoice_items WHERE invoice_id=%s", (did,))
            add = "INSERT INTO invoice_items VALUES (%s,%s,%s,%s,%s)"
        else:
            cur.execute("""UPDATE purchase_orders SET supplier_id=%s,po_number=%s,order_date=%s,
                        delivery_date=%s,currency=%s,total_amount=%s WHERE po_id=%s""",
                        values + (data.total_amount, did))
            cur.execute("DELETE FROM po_items WHERE po_id=%s", (did,))
            add = "INSERT INTO po_items VALUES (%s,%s,%s,%s,%s)"
        if data.lines:
            cur.executemany(add, [(did, n, line.description, line.quantity, line.unit_price)
                                 for n, line in enumerate(data.lines, 1)])
        if data.submit:
            submit(cur, user, did, data, invoice)


class Review(BaseModel):
    action: Literal["issue", "flag", "match", "decision"]
    target: int | None = None
    outcome: str
    comments: str | None = Field(None, max_length=2000)


@app.post("/api/documents/{did}/review")
def review(did: int, data: Review, user=Depends(current)):
    allowed(user, "REVIEWER")
    if data.action != "decision":
        require(data.target is not None, "Select the finding or related document to review.")
    with database(write=True) as cur:
        doc = document(cur, user, did, True)
        require(doc["status"] == "IN_REVIEW", "Review is closed or has not started.", 409)
        require(doc["uploaded_by"] != user["employee_id"], "You cannot review your own upload.", 403)
        if data.action == "decision":
            require(data.outcome in ("APPROVED", "REJECTED"), "Choose a decision.")
            cur.execute("""INSERT INTO approvals(document_id,reviewer_id,decision,comments)
                        VALUES(%s,%s,%s,%s)""", (did, user["employee_id"], data.outcome,
                                               (data.comments or "").strip() or None))
        elif data.action == "issue":
            require(data.outcome == "RESOLVED", "Choose RESOLVED to close a finding.")
            cur.execute("""UPDATE validation_issues SET is_resolved=true WHERE document_id=%s
                        AND issue_id=%s AND NOT is_resolved""", (did, data.target))
        else:
            require(data.outcome in ("CONFIRMED", "DISMISSED"), "Choose a review outcome.")
            document(cur, user, data.target)
            if data.action == "flag":
                cur.execute("""UPDATE duplicate_flags SET status=%s WHERE duplicate_document_id=%s
                            AND original_document_id=%s AND status='PENDING'""", (data.outcome, did, data.target))
            else:
                inv, po = (did, data.target) if doc["doc_type"] == "INVOICE" else (data.target, did)
                cur.execute("""UPDATE invoice_po_matches SET status=%s WHERE invoice_id=%s AND po_id=%s
                            AND status='PENDING'""", (data.outcome, inv, po))
        require(cur.rowcount, "Review item not found or already handled.", 409)


dist = ROOT / "frontend" / "dist"
if dist.is_dir():
    app.mount("/", StaticFiles(directory=dist, html=True), name="workspace")
