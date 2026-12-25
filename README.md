# DocFlow AI

DocFlow AI is a database course project for processing supplier invoices and purchase orders. An uploader checks the source file and submits the record. A reviewer investigates discrepancies and records a final decision. An administrator manages the company workspace and reports on its activity.

[Setup guide](#setup-guide) · [User guide](docs/04-user-guide.md) · [Database design](#database-design) · [Testing](#testing)

## How it works

- The React and TypeScript workspace talks to a FastAPI backend. The local launcher serves both from the same address.
- PostgreSQL stores employees, supplier relationships, document details, extraction attempts, review findings and decisions. Uploaded files live on disk.
- PyMuPDF reads PDF text. Tesseract handles English scans and images. Local rules suggest fields, compare totals and flag possible duplicates and invoice-to-order matches. Employees verify the suggestions. No external AI account or API key is required.

## Setup guide

Run the commands in Windows PowerShell from the project folder containing this README. Use a regular Windows account that can start local processes.

### 1. Check prerequisites

These versions match the local development environment.

| Tool | Version used | Purpose |
| --- | --- | --- |
| Python with the Windows launcher | 3.13.5 | Backend and tests |
| Node.js and npm | 24.19.0 and 11.17.0 | Frontend install and build |
| PostgreSQL server tools | 18.6 | Temporary database, persistent setup and tests |
| Tesseract with English data (`eng`) | Optional | Extract text from scanned pages, JPG and PNG files |

```powershell
py -3.13 --version
node --version
npm.cmd --version
Get-Command initdb, pg_ctl, psql, createuser, createdb
```

If PowerShell cannot find the PostgreSQL tools, add the installation's `bin` directory to the current terminal. Adjust the version folder if necessary, then repeat the check.

```powershell
$env:Path = "C:\Program Files\PostgreSQL\18\bin;$env:Path"
```

For OCR, the backend looks for `TESSERACT_CMD`, then `tesseract` on `PATH`, then `C:\Program Files\Tesseract-OCR\tesseract.exe`. For a custom installation, adjust this path and confirm that `eng` appears in the output.

```powershell
$env:TESSERACT_CMD = 'C:\Program Files\Tesseract-OCR\tesseract.exe'
& $env:TESSERACT_CMD --list-langs
```

You can skip this step for manual entry and PDFs with readable embedded text.

### 2. Install dependencies and build

Run once on a fresh copy. The commands use the virtual environment directly, so activation is optional.

```powershell
py -3.13 -m venv backend\.venv
.\backend\.venv\Scripts\python.exe -m pip install -r .\backend\requirements.txt
npm.cmd --prefix frontend ci
npm.cmd --prefix frontend run build
```

The build creates `frontend/dist/index.html`. Repeat the build after frontend edits. Once dependencies and the build are present, go straight to your chosen launch option.

### 3. Choose how to run

| Goal | Start here | What happens on shutdown |
| --- | --- | --- |
| Explore existing records with all three roles | [Temporary workspace](#temporary-workspace) | Sample data, changes and uploads expire |
| Keep your own company and documents | [Persistent workspace](#persistent-workspace) | Records and uploads remain available |

#### Temporary workspace

```powershell
.\backend\.venv\Scripts\python.exe .\backend\run.py --demo
```

The launcher starts a private PostgreSQL instance, loads the schema and sample rows, generates source PDFs and prints a fresh password for each account. It handles database setup automatically. An existing PostgreSQL service can remain stopped.

Open [http://127.0.0.1:8000/](http://127.0.0.1:8000/) once the server starts. Use the password next to the chosen email in the running terminal.

| Reed Lantern Studios employee | Role | First screen |
| --- | --- | --- |
| `mona@reed.example` | Administrator | Dashboard |
| `omar@reed.example` | Reviewer | Documents filtered to In review |
| `hana@reed.example` | Uploader | Documents with an Upload document button |

Keep the terminal open. Use **Sign out** to switch accounts. Press **Ctrl+C** in the terminal to stop the server and discard the temporary workspace.

#### Persistent workspace

Use a running PostgreSQL server. The commands below assume a local server on port `5432`, a database administrator named `postgres` and two unused names, `docflow_app` and `docflow_ai`.

**One-time database setup.** Create a login and a database it owns. Choose a password for `docflow_app` when prompted. PostgreSQL may also ask for the administrator's password. Stop if a command fails. Apply the schema once to the new, empty database.

```powershell
createuser.exe -h 127.0.0.1 -p 5432 -U postgres --pwprompt docflow_app
createdb.exe -h 127.0.0.1 -p 5432 -U postgres -O docflow_app docflow_ai
psql.exe -X -h 127.0.0.1 -p 5432 -U docflow_app -d docflow_ai -v ON_ERROR_STOP=1 -f .\database\01_schema.sql
```

Skip `02_seed.sql` for this setup. Its sample accounts have throwaway password hashes and its file paths refer to PDFs generated by the temporary launcher.

**Every launch.** Enter the database login's password in the prompt. The command keeps the password out of the command history and clears the temporary password variable when the server stops.

```powershell
$env:DATABASE_URL = 'postgresql://docflow_app@127.0.0.1:5432/docflow_ai'
$credential = Get-Credential -UserName 'docflow_app' -Message 'Enter the PostgreSQL password for docflow_app'
try {
    $env:PGPASSWORD = $credential.GetNetworkCredential().Password
    .\backend\.venv\Scripts\python.exe .\backend\run.py
} finally {
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    Remove-Variable credential -ErrorAction SilentlyContinue
}
```

Open [http://127.0.0.1:8000/](http://127.0.0.1:8000/). On first use, choose **Register a company** and [set up employees and suppliers](docs/04-user-guide.md#administrator-setup). Use your employee email and password on later visits. Press **Ctrl+C** to stop the server.

Keep the database and upload folder together when backing up or moving the workspace. The default upload folder is `.local/uploads` under the project root.

### Local configuration

Set environment variables in the launching terminal before starting the app. The launcher reads the process environment directly. A `.env` file by itself has no effect.

| Variable | Behavior |
| --- | --- |
| `DATABASE_URL` | PostgreSQL connection string required for persistent mode |
| `DOCFLOW_FILES` | Optional persistent upload folder. Use a writable absolute path |
| `DOCFLOW_PORT` | HTTP port, default `8000`. For example, set `$env:DOCFLOW_PORT = '8010'` and open `http://127.0.0.1:8010/` |
| `TESSERACT_CMD` | Optional path to the OCR executable |
| `DOCFLOW_HTTPS` | Set to `1` for a secure session cookie when serving over HTTPS. Leave unset for local HTTP |

For frontend development, keep the backend running on port `8000`. In a second terminal run `npm.cmd --prefix frontend run dev` and open the URL printed by Vite. Its `/api` proxy targets `127.0.0.1:8000`.

## Database design

The [ERD](design/ERD.drawio) and [relational mapping](design/Relational_Mapping.drawio) show the 14 tables. Each employee belongs to one company. A supplier can serve several companies through `company_suppliers`. Each document has either invoice or purchase order details and its own review history.

| File | Use |
| --- | --- |
| [Project proposal](docs/01-proposal.md) | Scope and workflows |
| [Data dictionary](docs/03-data-dictionary.md) and [normalization](docs/03b-normalization.md) | Columns, constraints and design rationale |
| [01_schema.sql](database/01_schema.sql) | Create tables, constraints and triggers in an empty PostgreSQL database |
| [02_seed.sql](database/02_seed.sql) | Load synthetic records once into a fresh schema |
| [03_queries.sql](database/03_queries.sql) | Run seven reports. The opening filter defaults to company 1 |
| [04_integrity_tests.sql](database/04_integrity_tests.sql) | Exercise database rules on a disposable, seeded database |

## Testing

With the Python dependencies and PostgreSQL tools installed, run the automated database and API checks from the project root.

```powershell
.\backend\.venv\Scripts\python.exe -u .\tests\run_tests.py
```

The runner creates its own temporary database and files. It starts the API independently and exits with code zero on success. See the [test plan](tests/test-plan.md) for coverage and the [recorded results](tests/test-results.md) for previous runs. The suite does not exercise browser interactions.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Red syntax errors in SQL files | Select PostgreSQL as the editor dialect. The MSSQL validator flags PostgreSQL syntax such as `SET LOCAL search_path` and `GENERATED ALWAYS AS IDENTITY`. Use `psql` for these scripts. |
| Missing `initdb` or `pg_ctl` | Check the PostgreSQL server tools and the current terminal's `PATH`. |
| Launcher asks for a frontend build | Run the build in step 2 and check that `frontend/dist/index.html` exists. |
| Persistent login or registration fails | Confirm the database service is running and that `docflow_app` can connect to the database containing the schema. Check the terminal for database errors. |
| A PDF opens but extraction fails | Check the English Tesseract data for scanned pages. You can still enter values manually. |

For help with permissions, validation and review decisions, see the [user guide](docs/04-user-guide.md).
