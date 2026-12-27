# DocFlow AI — MySQL edition

DocFlow AI is a database course project for processing supplier invoices and purchase orders. Uploaders check source files and submit records, reviewers investigate discrepancies and record final decisions, and administrators manage company workspaces and reports.

[Setup guide](#setup-guide) · [User guide](docs/04-user-guide.md) · [Database design](#database-design) · [Testing](#testing)

## How it works

- The existing React and TypeScript frontend talks to the FastAPI API on the same local address.
- MySQL stores employees, supplier relationships, document records, extraction attempts, review findings and decisions. The backend uses MySQL Connector/Python.
- PDF and image files live on disk. PyMuPDF extracts PDF text; optional Tesseract OCR handles English scans. Local rules suggest fields and compare totals and possible duplicates. No external AI account is required.

## Setup guide

### 1. Check prerequisites

| Tool | Purpose |
| --- | --- |
| Python 3.13 or 3.14 with the Windows launcher | Backend |
| MySQL Server 8.0.17+ (MySQL 8 preferred) | Database, running on port 3306 by default |
| MySQL Workbench | Inspect and import the database |
| Node.js and npm | Only needed to rebuild the frontend; the supplied frontend build is included |
| Tesseract with English data (optional) | OCR for scanned documents |

Open PowerShell in this project folder. Check that MySQL is running:

```powershell
py --version
Get-Service *mysql*
```

MySQL Workbench is a client, not the server. If the MySQL service is stopped, start it from Windows Services or an elevated PowerShell (use the service name shown above).

### 2. Database setup

If you already imported `01_schema.sql` and `02_seed.sql` in Workbench, **skip this step**. Do not rerun them on a populated database.

For a new database only:

1. Connect to MySQL Workbench.
2. Open and execute `database/01_schema.sql` in full. It creates `docflow_ai`, 14 tables and the workflow triggers.
3. Optionally execute `database/02_seed.sql` once to load synthetic examples.
4. Refresh the Schemas panel and verify the tables.

The existing MySQL schema is unchanged. The seed temporarily disables safe updates and restores the previous setting at the end.

### 3. Start the existing workspace

In PowerShell, run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Start-DocFlow.ps1
```

The launcher creates the Python environment if needed, installs dependencies and uses the included frontend build. Enter the MySQL root password at the secure prompt. It connects to `docflow_ai` on `127.0.0.1:3306`, checks the tables and triggers, and starts the local server. It does not run the schema or seed scripts. Open [http://127.0.0.1:8000/](http://127.0.0.1:8000/). Register a company if you have no application login.

### 4. Explore the seeded database (optional)

The original seed contains throwaway password hashes rather than known login passwords. To create usable logins for the **three synthetic Reed Lantern accounts** and generate missing sample PDFs, run once:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Start-DocFlow.ps1 -PrepareDemo
```

This resets only the three original active Reed demo passwords and prints new ones in the terminal. It does not reinsert, delete, or reset the existing database. Existing synthetic PDFs are not overwritten.

| Email | Role |
| --- | --- |
| mona@reed.example | Administrator |
| omar@reed.example | Reviewer |
| hana@reed.example | Uploader |

Use the generated password from the terminal to sign in. On later launches omit `-PrepareDemo` to retain those passwords. Keep the terminal open while using the application; press Ctrl+C to stop it. Your database and uploaded files remain.

### Other connection settings

The launcher accepts `-DbUser`, `-DbHost`, `-DbPort`, `-DbName`, and `-RebuildFrontend`. The default local account is root for ease of classroom setup; for regular use prefer a dedicated MySQL account with the required data, routine execution and trigger-inspection privileges in this database.

| Environment variable | Purpose |
| --- | --- |
| DB_HOST | Default 127.0.0.1 |
| DB_PORT | Default 3306 |
| DB_USER | Default root |
| DB_NAME | Default docflow_ai |
| DB_PASSWORD | MySQL password, supplied in the running process only |
| DOCFLOW_FILES | Optional upload folder; default .local/uploads |
| DOCFLOW_PORT | HTTP port, default 8000 |
| TESSERACT_CMD | Optional OCR executable path |
| DOCFLOW_HTTPS | Optional secure cookie flag (1 for HTTPS) |

The launcher prompts for the password without echo and does not write it to disk. If you need to rebuild the frontend, pass `-RebuildFrontend`. Back up the database together with the upload folder.

## Database design

The [ERD](design/ERD.drawio) and [relational mapping](design/Relational_Mapping.drawio) show the 14 tables. Each employee belongs to one company. Suppliers are shared through company_suppliers. Each document has invoice or purchase order details and a review history.

| File | Purpose |
| --- | --- |
| [01_schema.sql](database/01_schema.sql) | MySQL tables, constraints, functions, procedures and 38 triggers |
| [02_seed.sql](database/02_seed.sql) | Synthetic records for a fresh database |
| [03_queries.sql](database/03_queries.sql) | Seven SQL reports |
| [04_integrity_tests.sql](database/04_integrity_tests.sql) | Positive and negative integrity checks |
| [Project proposal](docs/01-proposal.md) | Scope and workflows |
| [Data dictionary](docs/03-data-dictionary.md) | Logical design and original proposed column definitions |
| [Normalization](docs/03b-normalization.md) | Design rationale |

The MySQL schema uses AUTO_INCREMENT, CHECK constraints, lowercase email triggers and an explicit validation procedure where PostgreSQL formerly used deferred constraints. The application calls this validation before committing writes. Application writes are serialized with a MySQL named lock; do not assume the simplified course schema provides the original PostgreSQL concurrency guarantees to independent SQL clients.

## Testing

The included SQL and API integration runner uses a separate randomly named MySQL schema, on the running server, and deletes only that schema afterward. The database user must have permission to create and drop schemas and create stored routines. It does not operate on the existing docflow_ai schema. The MySQL test suite is adapted from the original and needs to be executed on a MySQL server.

To explore a disposable workspace instead, use `Start-DocFlow.ps1 -Demo` (requires the same create/drop permissions; it never stops the MySQL service). Original PostgreSQL test results are retained only as historical evidence; see [test plan](tests/test-plan.md).

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| MySQL connection refused | Check that the MySQL service is running and listening on your configured port. |
| Access denied (1045) | Enter the MySQL server password, not the DocFlow employee password. Verify the account and host. |
| Missing tables or triggers | Verify that you imported the MySQL version in Workbench and selected the correct database. |
| Login fails for a seeded user | Launch once with -PrepareDemo; use the generated application password. |
| Source file is missing | Prepare the demo files or restore the corresponding upload folder. |
| PDF extraction fails for scans | Install Tesseract with English data or enter fields manually. |
