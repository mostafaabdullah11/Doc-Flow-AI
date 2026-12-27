# MySQL integration test plan

The automated runner creates a uniquely named temporary schema on the configured MySQL server, imports the MySQL schema and seed, prepares synthetic PDFs and accounts, and starts the API locally. It removes its own schema and files afterward. The existing workspace is not used. The configured account must have database creation, deletion and stored routine privileges.

After installing the backend requirements, set the DB_HOST, DB_PORT and DB_USER environment variables as needed. Set DB_PASSWORD from a secure prompt for the test process:

```powershell
$pw = Read-Host "MySQL password" -AsSecureString
try {
    $env:DB_PASSWORD = [System.Net.NetworkCredential]::new("", $pw).Password
    .\backend\.venv\Scripts\python.exe -u .\tests\run_tests.py
} finally {
    Remove-Item Env:DB_PASSWORD -ErrorAction SilentlyContinue
    Remove-Variable pw -ErrorAction SilentlyContinue
}
```

## Scope

- MySQL positive controls and 18 expected rejection cases in 04_integrity_tests.sql.
- A01–A07 API tests: authentication, role and company boundaries, registration, shared suppliers, reports, PDF upload/extraction, validation and decisions.
- The former PostgreSQL-specific interconnection lock tests are not part of this adapted suite. The simplified MySQL schema has different concurrency properties.
- No browser or production deployment testing is covered.

The recorded PostgreSQL results in test-results.md are historical; they are not MySQL test results. Run the adapted suite against MySQL to obtain fresh results.
