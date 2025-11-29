# CEW Platform HTTPS Startup Script for Windows
param(
    [switch]$SkipHostsCheck,
    [switch]$Verbose
)

function Write-Status($Message, $Type = "Info") {
    switch ($Type) {
        "Success" { Write-Host "✅ $Message" -ForegroundColor Green }
        "Warning" { Write-Host "⚠️  $Message" -ForegroundColor Yellow }
        "Error" { Write-Host "❌ $Message" -ForegroundColor Red }
        "Info" { Write-Host "📋 $Message" -ForegroundColor Cyan }
        default { Write-Host "$Message" }
    }
}

Write-Host ""
Write-Host "🚀 CEW Platform HTTPS Startup" -ForegroundColor Magenta
Write-Host "================================" -ForegroundColor Magenta
Write-Host ""

# Check if running as admin for hosts file modification
$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

# Check if nginx is available
$nginxPath = Get-Command nginx -ErrorAction SilentlyContinue
if (-not $nginxPath) {
    Write-Status "nginx is not installed or not in PATH" "Error"
    Write-Host ""
    Write-Host "Please install nginx:"
    Write-Host "1. Download from: http://nginx.org/en/download.html"
    Write-Host "2. Extract to a folder (e.g., C:\nginx)"
    Write-Host "3. Add nginx folder to your PATH"
    Write-Host "4. Or run this script from the nginx folder"
    Write-Host ""
    Read-Host "Press Enter to exit"
    exit 1
}

Write-Status "nginx found at: $($nginxPath.Source)" "Success"

# Check if certificates exist
if (-not (Test-Path "nginx\certs\cew-platform.crt") -or -not (Test-Path "nginx\certs\cew-platform.key")) {
    Write-Status "SSL certificates not found!" "Error"
    Write-Host ""
    Write-Host "Please generate certificates first:"
    Write-Host "  PowerShell: .\generate-certs-simple.ps1"
    Write-Host "  Batch:      .\generate-ssl-certificates.bat"
    Write-Host ""
    Read-Host "Press Enter to exit"
    exit 1
}

Write-Status "SSL certificates found" "Success"

# Test nginx configuration
Write-Status "Testing nginx configuration..." "Info"
$configPath = Join-Path $PWD "nginx\nginx.conf"
$nginxTest = & nginx -t -c $configPath 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Status "nginx configuration test failed!" "Error"
    Write-Host $nginxTest
    Read-Host "Press Enter to exit"
    exit 1
}

Write-Status "nginx configuration is valid" "Success"

# Check hosts file
if (-not $SkipHostsCheck) {
    $hostsPath = "$env:SystemRoot\System32\drivers\etc\hosts"
    $hostsContent = Get-Content $hostsPath -ErrorAction SilentlyContinue
    
    if ($hostsContent -notmatch "cew-platform\.local") {
        Write-Status "cew-platform.local not found in hosts file" "Warning"
        
        if ($isAdmin) {
            Write-Status "Adding cew-platform.local to hosts file..." "Info"
            Add-Content -Path $hostsPath -Value "`n127.0.0.1 cew-platform.local" -Encoding ASCII
            Write-Status "Added cew-platform.local to hosts file" "Success"
        } else {
            Write-Host ""
            Write-Host "⚠️  IMPORTANT: Add this line to your hosts file:" -ForegroundColor Yellow
            Write-Host "     $hostsPath" -ForegroundColor Yellow
            Write-Host ""
            Write-Host "     127.0.0.1 cew-platform.local" -ForegroundColor White -BackgroundColor Black
            Write-Host ""
            Write-Host "Or run this script as Administrator to add it automatically."
            Write-Host ""
            $continue = Read-Host "Continue anyway? (y/N)"
            if ($continue -ne 'y' -and $continue -ne 'Y') {
                exit 0
            }
        }
    } else {
        Write-Status "cew-platform.local found in hosts file" "Success"
    }
}

# Kill any existing nginx processes
$existingNginx = Get-Process nginx -ErrorAction SilentlyContinue
if ($existingNginx) {
    Write-Status "Stopping existing nginx processes..." "Info"
    $existingNginx | Stop-Process -Force
    Start-Sleep -Seconds 2
}

# Start nginx
Write-Status "Starting nginx reverse proxy..." "Info"
$nginxProcess = Start-Process nginx -ArgumentList "-c", $configPath -PassThru -WindowStyle Hidden
Start-Sleep -Seconds 2

# Check if nginx started successfully
if ($nginxProcess.HasExited) {
    Write-Status "nginx failed to start!" "Error"
    Read-Host "Press Enter to exit"
    exit 1
}

Write-Status "nginx started successfully (PID: $($nginxProcess.Id))" "Success"

# Activate virtual environment if it exists
if (Test-Path "venv\Scripts\Activate.ps1") {
    Write-Status "Activating Python virtual environment..." "Info"
    & "venv\Scripts\Activate.ps1"
} elseif (Test-Path "venv\Scripts\activate.bat") {
    Write-Status "Activating Python virtual environment..." "Info"
    & cmd /c "venv\Scripts\activate.bat"
}

# Display startup information
Write-Host ""
Write-Host "🎉 CEW Platform HTTPS Setup Complete!" -ForegroundColor Green
Write-Host ""
Write-Status "Access URLs:" "Info"
Write-Host "   🔒 HTTPS: https://cew-platform.local" -ForegroundColor Green
Write-Host "   🔓 HTTP:  http://cew-platform.local (redirects to HTTPS)" -ForegroundColor Yellow
Write-Host ""
Write-Status "Default Accounts:" "Info"
Write-Host "   Admin:      admin / admin123" -ForegroundColor White
Write-Host "   Instructor: instructor / instructor123" -ForegroundColor White
Write-Host "   Trainee:    trainee / trainee123" -ForegroundColor White
Write-Host ""
Write-Host "⚠️  Note: You'll need to accept the self-signed certificate warning in your browser" -ForegroundColor Yellow
Write-Host ""

# Start FastAPI backend
Write-Status "Starting FastAPI backend..." "Info"
Write-Host "Press Ctrl+C to stop both nginx and FastAPI" -ForegroundColor Cyan
Write-Host ""

try {
    & python -m uvicorn main:app --host 127.0.0.1 --port 8000
} finally {
    # Cleanup: Stop nginx when FastAPI stops
    Write-Host ""
    Write-Status "Shutting down..." "Info"
    
    $nginxProcesses = Get-Process nginx -ErrorAction SilentlyContinue
    if ($nginxProcesses) {
        Write-Status "Stopping nginx..." "Info"
        $nginxProcesses | Stop-Process -Force
    }
    
    Write-Status "CEW Platform stopped" "Success"
}