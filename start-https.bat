@echo off
echo.
echo 🚀 Starting CEW Platform with HTTPS...
echo.

REM Check if nginx is available
where nginx >nul 2>&1
if %errorlevel% neq 0 (
    echo ❌ nginx is not installed or not in PATH
    echo.
    echo Please install nginx:
    echo 1. Download from: http://nginx.org/en/download.html
    echo 2. Extract to a folder ^(e.g., C:\nginx^)
    echo 3. Add nginx folder to your PATH
    echo 4. Or run this script from the nginx folder
    echo.
    pause
    exit /b 1
)

REM Check if certificates exist
if not exist "nginx\certs\cew-platform.crt" (
    echo ❌ SSL certificates not found!
    echo.
    echo Please generate certificates first:
    echo   PowerShell: .\generate-certs-simple.ps1
    echo   Batch:      .\generate-ssl-certificates.bat
    echo.
    pause
    exit /b 1
)

if not exist "nginx\certs\cew-platform.key" (
    echo ❌ SSL private key not found!
    echo.
    echo Please generate certificates first:
    echo   PowerShell: .\generate-certs-simple.ps1
    echo   Batch:      .\generate-ssl-certificates.bat
    echo.
    pause
    exit /b 1
)

REM Check nginx configuration
echo 🔍 Testing nginx configuration...
nginx -t -c "%CD%\nginx\nginx.conf"
if %errorlevel% neq 0 (
    echo ❌ nginx configuration test failed!
    pause
    exit /b 1
)

REM Check hosts file (requires admin for modification)
findstr /C:"cew-platform.local" C:\Windows\System32\drivers\etc\hosts >nul
if %errorlevel% neq 0 (
    echo.
    echo ⚠️  IMPORTANT: Add this line to your hosts file:
    echo     C:\Windows\System32\drivers\etc\hosts
    echo.
    echo     127.0.0.1 cew-platform.local
    echo.
    echo Press any key to continue after updating hosts file...
    pause >nul
)

REM Start nginx in background
echo 🌐 Starting nginx...
start /B nginx -c "%CD%\nginx\nginx.conf"

REM Give nginx a moment to start
timeout /t 2 >nul

REM Activate virtual environment if it exists
if exist "venv\Scripts\activate.bat" (
    echo 🐍 Activating Python virtual environment...
    call venv\Scripts\activate.bat
)

REM Start FastAPI backend
echo 🔧 Starting FastAPI backend...
echo.
python -m uvicorn main:app --host 127.0.0.1 --port 8000

REM When FastAPI stops, stop nginx too
echo.
echo 🛑 Stopping nginx...
taskkill /F /IM nginx.exe >nul 2>&1

echo.
echo 🎉 CEW Platform stopped.
pause