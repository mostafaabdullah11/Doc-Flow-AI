"""Phase 6 integration tests. Run with the backend environment from the project root."""
import json
import os
import secrets
import socket
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing, contextmanager
from http.client import HTTPConnection
from http.cookies import SimpleCookie
from pathlib import Path
from threading import Thread

import psycopg2
import pymupdf
import uvicorn
from argon2 import PasswordHasher

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))
from run import demo


def check(ok, description):
    if not ok:
        raise AssertionError(description)


def connect():
    return psycopg2.connect(os.environ["DATABASE_URL"], options="-c statement_timeout=12000")


def sql_checks():
    with closing(connect()) as db, db.cursor() as cur:
        db.autocommit = True
        db.notices = []
        cur.execute("SHOW server_version")
        print("PostgreSQL", cur.fetchone()[0])
        cur.execute((ROOT / "database/04_integrity_tests.sql").read_text(encoding="utf-8"))
        check(any("54 expected rejections and 4 positive controls" in n for n in db.notices),
              "SQL run did not reach its completion notice")
        print(db.notices[-1].strip())
        cur.execute("""SELECT (SELECT count(*) FROM approvals),
                       (SELECT count(*) FROM invoice_items), (SELECT status FROM documents WHERE document_id=6),
                       (SELECT status FROM duplicate_flags WHERE duplicate_document_id=22)""")
        check(cur.fetchone() == (15, 54, "DRAFT", "PENDING"), "SQL controls did not roll back")


@contextmanager
def api_server():
    # Import after demo() has assigned the temporary database and upload directory.
    from main import app, FILES
    check(FILES == Path(os.environ["DOCFLOW_FILES"]).resolve(), "Unexpected upload directory")
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        server = uvicorn.Server(uvicorn.Config(app, log_level="warning", access_log=False))
        thread = Thread(target=server.run, kwargs={"sockets": [sock]}, daemon=True)
        thread.start()
        try:
            deadline = time.monotonic() + 12
            while not server.started:
                check(thread.is_alive() and time.monotonic() < deadline, "Cannot start local API")
                time.sleep(0.02)
            yield sock.getsockname()[1]
        finally:
            server.should_exit = True
            thread.join(timeout=15)
            check(not thread.is_alive(), "Server failed to stop")


class Client:
    """An independent browser-like cookie jar with no external HTTP dependency."""

    def __init__(self, port):
        self.port = port
        self.cookie = ""
        self.requests = 0

    def call(self, method, path, expected=200, body=None, *, upload=None, header=True):
        headers = {"Cookie": self.cookie}
        if header:
            headers["X-DocFlow"] = "1"
        if upload is not None:
            boundary = secrets.token_hex(16)
            headers["Content-Type"] = "multipart/form-data; boundary=" + boundary
            parts = []
            for name, value in body.items():
                parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode())
            parts.append((f'--{boundary}\r\nContent-Disposition: form-data; name="file"; '
                          'filename="sample.pdf"\r\nContent-Type: application/pdf\r\n\r\n').encode())
            payload = b"".join(parts) + upload + f"\r\n--{boundary}--\r\n".encode()
        elif body is not None:
            headers["Content-Type"] = "application/json"
            payload = json.dumps(body).encode()
        else:
            payload = None
        with closing(HTTPConnection("127.0.0.1", self.port, timeout=30)) as conn:
            conn.request(method, "/api/" + path, payload, headers)
            response = conn.getresponse()
            content = response.read()
            check(response.status == expected, f"{method} {path}: expected {expected}, got {response.status}")
            if response.getheader("Set-Cookie"):
                cookie = SimpleCookie(response.getheader("Set-Cookie"))["df_session"]
                if cookie.value:
                    check(cookie["httponly"] and cookie["samesite"].lower() == "strict", "Session cookie flags")
                self.cookie = cookie.OutputString(attrs=[]) if cookie.value else ""
            self.requests += 1
            if response.getheader("Content-Type", "").startswith("application/json"):
                return json.loads(content)
            return content


def sample_pdf():
    with pymupdf.open() as pdf:
        pdf.new_page().insert_text((45, 60), "Invoice # QA-601\nTax number: DEMO-S01\n"
                                  "Date: 2026-06-01\nCurrency: EGP\nPaper 2 x 50\n"
                                  "Subtotal: 100.00\nTax: 10.00\nTotal: 110.00")
        return pdf.tobytes()


def api_checks(port, accounts):
    admin, reviewer, uploader, guest, owner, colleague = clients = [Client(port) for _ in range(6)]
    pdf = sample_pdf()
    upload = {"kind": "INVOICE", "supplier": 1}
    draft = {"supplier_id": 1, "lines": []}
    decision = {"action": "decision", "outcome": "APPROVED"}
    employee = {"full_name": "QA Colleague", "role": "UPLOADER", "email": "staff@phase6.example"}
    supplier = {"name": "QA Paper", "tax_number": "SYN-P6"}
    review = "documents/4/review"

    # A01. Anonymous access, login errors, request header and valid sessions.
    for path in ("me", "documents", "documents/1/file", "employees", "suppliers", "dashboard"):
        guest.call("GET", path, 401)
    guest.call("POST", "login", 403, accounts["ADMIN"], header=False)
    guest.call("POST", "login", 401, dict(accounts["ADMIN"], password=secrets.token_urlsafe()))
    for client, role in ((admin, "ADMIN"), (reviewer, "REVIEWER"), (uploader, "UPLOADER")):
        result = client.call("POST", "login", 200, accounts[role])
        check(result["role"] == role and "password_hash" not in result, "Login response")
        check(client.call("GET", "me") == result, "Session identity")
        check(len(client.call("GET", "suppliers")) == 5, "Linked supplier list")
    print("PASS A01 authentication and session cookies")

    # A02. Test API permissions directly, independent of hidden menu items.
    for client in (reviewer, uploader):
        client.call("GET", "company", 403)
        client.call("PUT", "company", 403, {"name": "Wrong role"})
        client.call("GET", "employees", 403)
        client.call("POST", "employees", 403, employee)
        client.call("GET", "suppliers/lookup?tax=SYN-P6", 403)
        client.call("POST", "suppliers", 403, supplier)
        client.call("DELETE", "suppliers/1", 403)
    for client in (admin, reviewer):
        client.call("POST", "documents", 403, upload, upload=pdf)
        client.call("PUT", "documents/6", 403, draft)
        client.call("POST", "documents/6/extract", 403)
    for client in (admin, uploader):
        client.call("POST", review, 403, decision)
    for role in (admin, reviewer, uploader):
        role.call("GET", "documents/11", 404)
        role.call("GET", "documents/11/file", 404)
    uploader.call("GET", "documents/2", 404)
    uploader.call("GET", "documents/2/file", 404)
    uploader.call("PUT", "documents/6", 404, draft)
    uploader.call("POST", "documents/6/extract", 404)
    reviewer.call("POST", "documents/14/review", 404, decision)
    admin.call("PUT", "employees/5", 404, employee)
    admin.call("PUT", "suppliers/10", 404, supplier)
    check(all(d["uploaded_by"] == 3 for d in uploader.call("GET", "documents")), "Uploader scope")
    check(reviewer.call("GET", "documents/1/file").startswith(b"%PDF"), "Reviewer file access")
    print("PASS A02 role matrix, owner and company boundaries")

    # A03. Transactional signup, shared profiles and session invalidation.
    password = secrets.token_urlsafe()
    registration = dict(company="QA Office", tax_number="QA-OFFICE", full_name="QA Owner",
                        email="owner@phase6.example", password=password)
    owner.call("POST", "register", 422, dict(registration, password="short"))
    owner.call("POST", "register", 409, dict(registration, email="MONA@REED.EXAMPLE"))
    profile = owner.call("POST", "register", 201, registration)
    check(profile["role"] == "ADMIN" and not owner.call("GET", "documents"), "New workspace")
    guest.call("POST", "register", 409, dict(registration, email="another@phase6.example"))
    owner.call("PUT", "company", 200, {"name": "QA Studio"})
    check(owner.call("GET", "company")["name"] == "QA Studio", "Company edit")
    owner.call("POST", "employees", 422, dict(employee, role="OWNER"))
    owner.call("POST", "employees", 200, dict(employee, password=password))
    staff = owner.call("GET", "employees")
    check(all("password_hash" not in row for row in staff), "Employee list fields")
    target = next(row for row in staff if row["role"] == "UPLOADER")
    path = "employees/" + str(target["employee_id"])
    with closing(connect()) as db, db.cursor() as cur:
        cur.execute("SELECT password_hash FROM employees WHERE employee_id=%s", (target["employee_id"],))
        encoded = cur.fetchone()[0]
        check(encoded.startswith("$argon2id$") and PasswordHasher().verify(encoded, password), "Stored credential")
    login = dict(email=employee["email"], password=password)
    colleague.call("POST", "login", 200, login)
    colleague.call("POST", "documents", 409, upload, upload=pdf)
    check(not colleague.call("GET", "documents"), "No partial upload on invalid link")
    owner.call("POST", "suppliers", 200, supplier)
    vendor = owner.call("GET", "suppliers")[0]["supplier_id"]
    vendor_path = "suppliers/" + str(vendor)
    owner.call("PUT", vendor_path, 200, dict(supplier, city="Cairo"))
    check(admin.call("GET", "suppliers/lookup?tax=SYN-P6") == {"name": supplier["name"]}, "Lookup privacy")
    admin.call("POST", "suppliers", 200, supplier)
    owner.call("PUT", vendor_path, 409, dict(supplier, city="Giza"))
    admin.call("DELETE", vendor_path)
    owner.call("DELETE", vendor_path, 409)
    owner.call("PUT", path, 200, dict(employee, is_active=False))
    colleague.call("GET", "me", 401)
    colleague.call("POST", "login", 401, login)
    owner.call("PUT", path, 200, dict(employee, is_active=True))
    colleague.call("GET", "me", 401)
    print("PASS A03 registration rollback, password storage, shared suppliers and deactivation")

    # A04. Each report must use the current company for totals and drill-downs.
    for report in ("activity", "spending", "issues", "extraction", "duplicates", "matching", "decisions"):
        endpoint = "dashboard?report=" + report
        for client in (uploader, reviewer):
            client.call("GET", endpoint, 403)
        check(not owner.call("GET", endpoint)["report"], "Empty company report")
        report_data = admin.call("GET", endpoint)
        ids = {row["document_id"] for row in report_data["documents"]}
        check(ids == set(range(1, 11)), "Company report scope")
        check(report_data["report"] and all(set(row["document_ids"]) <= ids for row in report_data["report"]),
              "Report drill-down scope")
    admin.call("GET", "dashboard?report=invalid", 422)
    admin.call("GET", "dashboard?start=2026-03-01&end=2026-01-01", 422)
    print("PASS A04 seven reports, empty workspace and invalid filters")

    # A05. Upload a real PDF, repeat extraction and check rollback after bad edits.
    for invalid in (b"", b"not a PDF"):
        uploader.call("POST", "documents", 422, upload, upload=invalid)
    doc_id = uploader.call("POST", "documents", 201, upload, upload=pdf)["document_id"]
    doc = f"documents/{doc_id}"
    check(uploader.call("GET", doc + "/file") == pdf, "Stored bytes")
    owner.call("GET", doc + "/file", 404)
    fields = uploader.call("POST", doc + "/extract")["fields"]
    check(fields["reference"] == "QA-601" and fields["supplier_tax"] == "DEMO-S01", "PDF extraction")
    uploader.call("POST", doc + "/extract")
    check(len(uploader.call("GET", doc)["extractions"]) == 2, "Extraction history")
    uploader.call("PUT", doc, 200, dict(draft, reference="Original draft"))
    complete = dict(fields, supplier_id=1, submit=True)
    for changes in ({"lines": []}, {"issued": None}, {"currency": "egp"}, {"total_amount": "-1"},
                    {"subtotal": "10.001"}, {"supplier_id": 2}, {"tax_amount": None},
                    {"lines": [dict(fields["lines"][0], quantity=0)]}):
        uploader.call("PUT", doc, 422, dict(complete, **changes))
    saved = uploader.call("GET", doc)
    check(saved["status"] == "DRAFT" and saved["reference"] == "Original draft" and saved["lines"] == [],
          "Failed submission did not preserve draft")
    print("PASS A05 source checks, retries, invalid invoice fields and atomic draft correction")

    # A06. Verify only the intended resolution action can clear a blocking issue.
    uploader.call("PUT", doc, 200, dict(complete, total_amount="160.00"))
    uploader.call("PUT", doc, 409, complete)
    uploader.call("POST", doc + "/extract", 409)
    result = reviewer.call("GET", doc)
    check(result["issues"][0]["rule_code"] == "TOTAL_MISMATCH" and result["total_amount"] == "160.00",
          "Printed discrepancy must remain visible")
    review_path = doc + "/review"
    issue = dict(action="issue", outcome="RESOLVED", target=result["issues"][0]["issue_id"])
    reviewer.call("POST", review_path, 409, decision)
    reviewer.call("POST", review_path, 422, dict(issue, outcome="SKIPPED"))
    reviewer.call("POST", review_path, 422, dict(issue, target=None))
    reviewer.call("POST", review_path, 409, dict(issue, target=-1))
    check(not reviewer.call("GET", doc)["issues"][0]["is_resolved"], "Invalid outcome changed a finding")
    reviewer.call("POST", review_path, 409, decision)
    reviewer.call("POST", review_path, 200, issue)
    reviewer.call("POST", review_path, 409, issue)
    pair = dict(action="match", outcome="CONFIRMED", target=result["matches"][0]["other_id"])
    reviewer.call("POST", review_path, 200, pair)
    reviewer.call("POST", review_path, 409, dict(pair, outcome="DISMISSED"))
    reviewer.call("POST", review_path, 200, dict(decision, outcome="REJECTED", comments="Printed mismatch"))
    reviewer.call("POST", review_path, 409, decision)
    check(uploader.call("GET", doc)["decision"]["comments"] == "Printed mismatch", "Decision trace")
    print("PASS A06 blocking issues, match conflicts, final rejection and decision trace")

    # A07. Exercise duplicate confirmation, dismissal and self-review after a role change.
    for outcome in ("CONFIRMED", "DISMISSED"):
        other = uploader.call("POST", "documents", 201, upload, upload=pdf)["document_id"]
        other_doc = f"documents/{other}"
        uploader.call("PUT", other_doc, 200, complete)
        route = other_doc + "/review"
        flags = reviewer.call("GET", other_doc)["flags"]
        check(doc_id in {flag["other_id"] for flag in flags}, "Expected duplicate pair")
        reviewer.call("POST", route, 409, decision)
        for flag in flags:
            action = dict(action="flag", target=flag["other_id"], outcome=outcome)
            reviewer.call("POST", route, 200, action)
            reviewer.call("POST", route, 409, action)
        if outcome == "CONFIRMED":
            reviewer.call("POST", route, 409, decision)
            reviewer.call("POST", route, 200, dict(decision, outcome="REJECTED"))
        else:
            profile = uploader.call("GET", "me")
            admin.call("PUT", "employees/3", 200, dict(profile, role="REVIEWER"))
            uploader.call("POST", route, 403, decision)
            admin.call("PUT", "employees/3", 200, profile)
            reviewer.call("POST", route, 200, decision)
            check(uploader.call("GET", other_doc)["status"] == "APPROVED", "Dismissed case")
    old_cookie = uploader.cookie
    uploader.call("POST", "logout")
    uploader.cookie = old_cookie
    uploader.call("GET", "me", 401)
    print("PASS A07 duplicate review, previous uploader restriction and logout")
    print("HTTP responses checked:", sum(client.requests for client in clients))


def conflict(case, first, competing, expected, verify):
    """Hold transaction A open until PostgreSQL confirms B is blocked by A."""
    with closing(connect()) as a, closing(connect()) as b, closing(connect()) as observer:
        observer.autocommit = True
        with a.cursor() as writer, observer.cursor() as probe:
            writer.execute(first)

            def second_transaction():
                try:
                    with b, b.cursor() as second:
                        second.execute(competing)
                except psycopg2.Error as exc:
                    return exc.pgcode
                return "accepted"

            with ThreadPoolExecutor(max_workers=1) as pool:
                pending = pool.submit(second_transaction)
                try:
                    deadline = time.monotonic() + 6
                    while True:
                        probe.execute("SELECT %s = ANY(pg_blocking_pids(%s))",
                                      (a.get_backend_pid(), b.get_backend_pid()))
                        if probe.fetchone()[0]:
                            break
                        check(not pending.done() and time.monotonic() < deadline, case + " did not overlap")
                        time.sleep(0.02)
                    a.commit()
                    code = pending.result(timeout=15)
                    check(code == expected, f"{case} expected {expected}, got {code}")
                    probe.execute(verify)
                    check(probe.fetchone() == (True,), case + " unexpected final state")
                    print("PASS", case, "blocked then rejected with", code)
                finally:
                    a.rollback()


def concurrency_checks():
    # Use separate seed records, after the HTTP checks. All commits are local to demo().
    with closing(connect()) as db, db, db.cursor() as cur:
        cur.execute("UPDATE employees SET role='REVIEWER' WHERE employee_id=3")
        cur.execute("UPDATE employees SET role='ADMIN' WHERE employee_id=7")
    conflict("T01 competing decisions",
             "INSERT INTO approvals VALUES (4,2,'APPROVED')",
             "INSERT INTO approvals VALUES (4,3,'REJECTED')", "23505",
             """SELECT COUNT(*)=1 AND bool_and(reviewer_id=2 AND status=decision AND decision='APPROVED')
                FROM approvals JOIN documents USING(document_id) WHERE document_id=4""")
    conflict("T02 finding before approval",
             """INSERT INTO validation_issues(document_id,rule_code,severity,message)
                VALUES(9,'QA','BLOCKING','Test finding')""",
             "INSERT INTO approvals VALUES (9,2,'APPROVED')", "23514",
             """SELECT status='IN_REVIEW' AND NOT EXISTS (SELECT FROM approvals WHERE document_id=9)
                AND EXISTS (SELECT FROM validation_issues WHERE document_id=9 AND rule_code='QA')
                FROM documents WHERE document_id=9""")
    conflict("T03 approval before flag",
             "INSERT INTO approvals VALUES (10,2,'APPROVED')",
             "INSERT INTO duplicate_flags VALUES (9,10,94)", "23514",
             """SELECT status='APPROVED' AND NOT EXISTS (SELECT FROM duplicate_flags WHERE duplicate_document_id=10)
                FROM documents WHERE document_id=10""")
    conflict("T04 last administrator",
             "UPDATE employees SET is_active=false WHERE employee_id=5; SET CONSTRAINTS ALL IMMEDIATE",
             "UPDATE employees SET is_active=false WHERE employee_id=7", "23514",
             """SELECT COUNT(*)=1 AND min(employee_id)=7 FROM employees
                WHERE company_id=2 AND role='ADMIN' AND is_active""")


if __name__ == "__main__":
    print("DocFlow AI | Phase 6 | Python", sys.version.split()[0], flush=True)
    with demo() as accounts:
        sql_checks()
        with api_server() as port:
            api_checks(port, accounts)
        concurrency_checks()
    print("PASS Phase 6. Temporary server stopped and test workspace removed.")
