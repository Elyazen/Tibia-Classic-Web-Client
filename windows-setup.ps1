<#
.SYNOPSIS
  Gravak Windows Setup and Launcher Script
.DESCRIPTION
  This script ensures all dependencies (Node.js, Python) are installed,
  checks the working directory, installs NPM packages, and provides an
  option to start all required servers (Client, Login, Engine).
#>

param (
    [switch]$StartAll = $false,
    [switch]$InstallDeps = $false
)

$ErrorActionPreference = "Stop"

# Ensure we are running from the directory where the script is located
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -Path $ScriptDir
Write-Host "Working Directory set to: $ScriptDir" -ForegroundColor Cyan

# Check for Windows package manager winget
$wingetAvailable = [bool](Get-Command winget -ErrorAction SilentlyContinue)

# Function to install dependencies using winget
function Install-Dependency {
    param(
        [string]$PackageId,
        [string]$Name
    )
    Write-Host "Attempting to install $Name using winget..." -ForegroundColor Yellow

    if (-not $wingetAvailable) {
        Write-Error "Winget is not installed or not in PATH. Please install $Name manually."
        exit 1
    }

    $process = Start-Process winget -ArgumentList "install --id $PackageId -e --accept-source-agreements --accept-package-agreements" -Wait -PassThru
    if ($process.ExitCode -ne 0) {
        Write-Error "Failed to install $Name. Exit code: $($process.ExitCode)"
        exit 1
    }

    Write-Host "Successfully installed $Name. You may need to restart your terminal for PATH changes to take effect." -ForegroundColor Green
}

# --- Node.js Check ---
Write-Host "`n=== Checking Node.js ===" -ForegroundColor Cyan
$nodeInstalled = [bool](Get-Command node -ErrorAction SilentlyContinue)

if ($nodeInstalled) {
    # Get version output (e.g. v18.17.0)
    $NodeVersionStr = node -v
    Write-Host "Found Node.js version: $NodeVersionStr" -ForegroundColor Green
    if ($NodeVersionStr -match "^v(\d+)\.") {
        $NodeMajor = [int]$matches[1]
        if ($NodeMajor -lt 18) {
            Write-Host "Node.js version must be 18 or higher. You have $NodeMajor." -ForegroundColor Red
            if ($InstallDeps) {
                Install-Dependency -PackageId "OpenJS.NodeJS" -Name "Node.js"
            } else {
                Write-Warning "Run with -InstallDeps to automatically install missing/outdated dependencies."
            }
        }
    }
} else {
    Write-Host "Node.js not found." -ForegroundColor Red
    if ($InstallDeps) {
        Install-Dependency -PackageId "OpenJS.NodeJS" -Name "Node.js"
    } else {
        Write-Warning "Run with -InstallDeps to automatically install missing dependencies."
    }
}

# --- Python Check ---
Write-Host "`n=== Checking Python ===" -ForegroundColor Cyan
$pythonInstalled = [bool](Get-Command python -ErrorAction SilentlyContinue)

if ($pythonInstalled) {
    try {
        $PythonVersionStr = & python -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')" 2>&1
        Write-Host "Found Python version: $PythonVersionStr" -ForegroundColor Green
    } catch {
        Write-Host "Python found but failed to get version." -ForegroundColor Yellow
    }
} else {
    Write-Host "Python not found." -ForegroundColor Red
    if ($InstallDeps) {
        Install-Dependency -PackageId "Python.Python.3.11" -Name "Python 3"
    } else {
        Write-Warning "Run with -InstallDeps to automatically install missing dependencies."
    }
}

# --- Build Tools Check ---
Write-Host "`n=== Checking Windows Build Tools ===" -ForegroundColor Cyan
Write-Host "Node.js native modules may require C++ build tools. If 'npm install' fails on native modules, ensure you have Visual Studio Build Tools installed." -ForegroundColor Yellow

# --- NPM Install ---
Write-Host "`n=== Installing Project Dependencies ===" -ForegroundColor Cyan
if (Get-Command npm -ErrorAction SilentlyContinue) {
    Write-Host "Running npm install..." -ForegroundColor Cyan
    try {
        $npmInstallProcess = Start-Process npm -ArgumentList "install" -Wait -PassThru -NoNewWindow
        if ($npmInstallProcess.ExitCode -ne 0) {
            Write-Error "npm install failed with exit code $($npmInstallProcess.ExitCode). Check errors above."
            exit 1
        }
        Write-Host "npm dependencies installed successfully." -ForegroundColor Green
    } catch {
        Write-Error "An error occurred while running npm install: $_"
    }
} else {
    Write-Host "NPM not found. Ensure Node.js is installed correctly." -ForegroundColor Red
}

# --- Build Client ---
Write-Host "`n=== Building the Client ===" -ForegroundColor Cyan
if (Get-Command npm -ErrorAction SilentlyContinue) {
    Write-Host "Running npm run build:client..." -ForegroundColor Cyan
    try {
        $npmBuildProcess = Start-Process npm -ArgumentList "run", "build:client" -Wait -PassThru -NoNewWindow
        if ($npmBuildProcess.ExitCode -ne 0) {
            Write-Warning "npm run build:client failed with exit code $($npmBuildProcess.ExitCode)."
        } else {
            Write-Host "Client built successfully." -ForegroundColor Green
        }
    } catch {
        Write-Error "An error occurred while building the client: $_"
    }
}

# --- Setup / Run ---
Write-Host "`n=== Finished Setup ===" -ForegroundColor Cyan

if ($StartAll) {
    Write-Host "Starting all servers..." -ForegroundColor Cyan

    # Check if Docker is available for the DB
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        Write-Warning "Docker is not installed or not running. Make sure you have a PostgreSQL database configured in your .env file."
    } else {
        Write-Host "Starting docker and pushing DB..." -ForegroundColor Cyan
        Start-Process npm -ArgumentList "run", "setup" -Wait -PassThru -NoNewWindow | Out-Null
    }

    # 1. Start Python Client Server
    Write-Host "Launching Client Server (Python) on port 8000..." -ForegroundColor Yellow
    Start-Process python -ArgumentList "client-server.py" -WindowStyle Normal

    # 2. Start Login Server
    Write-Host "Launching Login Server (Node) on port 1337..." -ForegroundColor Yellow
    Start-Process node -ArgumentList "login.js" -WindowStyle Normal

    # 3. Start Game Engine
    Write-Host "Launching Game Engine (Node)..." -ForegroundColor Yellow
    Start-Process node -ArgumentList "engine.js" -WindowStyle Normal

    Write-Host "`nAll servers launched in separate windows!" -ForegroundColor Green
    Write-Host "Wait a few seconds for them to initialize, then play at: http://127.0.0.1:8000/" -ForegroundColor Green
} else {
    Write-Host "Setup complete." -ForegroundColor Green
    Write-Host "To start the servers automatically, run: .\windows-setup.ps1 -StartAll" -ForegroundColor Cyan
}

exit 0
