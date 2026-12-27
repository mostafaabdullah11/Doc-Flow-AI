param(
    [switch]$PrepareDemo,
    [switch]$Demo,
    [switch]$RebuildFrontend,
    [string]$DbHost = "127.0.0.1",
    [int]$DbPort = 3306,
    [string]$DbUser = "root",
    [string]$DbName = "docflow_ai"
)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
if ($PrepareDemo -and $Demo) { throw "Choose -PrepareDemo or -Demo, not both." }

if (-not (Test-Path ".\backend\.venv\Scripts\python.exe")) {
    py -m venv backend\.venv
    if ($LASTEXITCODE -ne 0) { throw "Python environment creation failed." }
}
$python = Join-Path $PSScriptRoot "backend\.venv\Scripts\python.exe"
& $python -m pip install -r ".\backend\requirements.txt"
if ($LASTEXITCODE -ne 0) { throw "Python dependency installation failed." }

if ($RebuildFrontend -or -not (Test-Path ".\frontend\dist\index.html")) {
    Push-Location frontend
    try {
        npm.cmd ci
        if ($LASTEXITCODE -ne 0) { throw "Frontend dependency installation failed." }
        npm.cmd run build
        if ($LASTEXITCODE -ne 0) { throw "Frontend build failed." }
    } finally { Pop-Location }
}

$env:DB_HOST = $DbHost
$env:DB_PORT = "$DbPort"
$env:DB_USER = $DbUser
$env:DB_NAME = $DbName
$secure = Read-Host "MySQL password for $DbUser" -AsSecureString
try {
    $env:DB_PASSWORD = [System.Net.NetworkCredential]::new("", $secure).Password
    $arguments = @(".\backend\run.py")
    if ($PrepareDemo) { $arguments += "--prepare-demo" }
    if ($Demo) { $arguments += "--demo" }
    & $python @arguments
    if ($LASTEXITCODE -ne 0) { throw "DocFlow could not start. Read the error above." }
} finally {
    Remove-Item Env:DB_PASSWORD -ErrorAction SilentlyContinue
    Remove-Variable secure -ErrorAction SilentlyContinue
}
