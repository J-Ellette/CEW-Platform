@echo off
echo.
echo ============================================
echo   CEW Platform - SSL Certificate Generator
echo ============================================
echo.

REM Check if OpenSSL is available
where openssl >nul 2>&1
if %errorlevel% neq 0 (
    echo ❌ OpenSSL not found in PATH
    echo.
    echo Please install OpenSSL:
    echo 1. Download from: https://slproweb.com/products/Win32OpenSSL.html
    echo 2. Install and add to PATH
    echo 3. Run this script again
    echo.
    echo Alternative: Run generate-ssl-certificates.ps1 with PowerShell
    pause
    exit /b 1
)

echo ✓ OpenSSL found
echo.

REM Create directories
if not exist "ssl" mkdir ssl
if not exist "nginx\certs" mkdir nginx\certs

REM Set variables
set DOMAIN=cew-platform.local
set ORG=CEW Training Platform
set COUNTRY=US
set DAYS=365

echo 📋 Creating OpenSSL configuration...

REM Create OpenSSL config file
(
echo [req]
echo default_bits = 2048
echo prompt = no
echo default_md = sha256
echo distinguished_name = dn
echo req_extensions = v3_req
echo.
echo [dn]
echo C=%COUNTRY%
echo ST=State
echo L=City
echo O=%ORG%
echo OU=IT Department
echo CN=%DOMAIN%
echo.
echo [v3_req]
echo basicConstraints = CA:FALSE
echo keyUsage = nonRepudiation, digitalSignature, keyEncipherment
echo subjectAltName = @alt_names
echo.
echo [alt_names]
echo DNS.1 = %DOMAIN%
echo DNS.2 = localhost
echo DNS.3 = *.cew-platform.local
echo IP.1 = 127.0.0.1
echo IP.2 = ::1
) > ssl\openssl.conf

echo 🔑 Generating private key...
openssl genrsa -out ssl\cew-platform.key 2048
if %errorlevel% neq 0 (
    echo ❌ Failed to generate private key
    pause
    exit /b 1
)

echo 📝 Generating certificate signing request...
openssl req -new -key ssl\cew-platform.key -out ssl\cew-platform.csr -config ssl\openssl.conf
if %errorlevel% neq 0 (
    echo ❌ Failed to generate CSR
    pause
    exit /b 1
)

echo 🏆 Generating self-signed certificate...
openssl x509 -req -in ssl\cew-platform.csr -signkey ssl\cew-platform.key -out ssl\cew-platform.crt -days %DAYS% -extensions v3_req -extfile ssl\openssl.conf
if %errorlevel% neq 0 (
    echo ❌ Failed to generate certificate
    pause
    exit /b 1
)

echo 📋 Copying certificates to nginx directory...
copy ssl\cew-platform.key nginx\certs\ >nul
copy ssl\cew-platform.crt nginx\certs\ >nul

REM Clean up
del ssl\cew-platform.csr >nul 2>&1

echo.
echo 🎉 SSL certificates generated successfully!
echo.
echo Files created:
echo   • Certificate: ssl\cew-platform.crt
echo   • Private Key: ssl\cew-platform.key
echo   • Nginx Cert:  nginx\certs\cew-platform.crt
echo   • Nginx Key:   nginx\certs\cew-platform.key
echo.
echo 📋 Certificate Information:
openssl x509 -in ssl\cew-platform.crt -text -noout | findstr "Subject: DNS: Not"

echo.
echo 🔒 Next Steps:
echo   1. Add '%DOMAIN%' to your hosts file:
echo      C:\Windows\System32\drivers\etc\hosts
echo      Add line: 127.0.0.1 %DOMAIN%
echo   2. Start nginx and CEW Platform
echo   3. Access https://%DOMAIN% in browser
echo   4. Accept self-signed certificate warning
echo.
echo ⚠️  For production, use certificates from trusted CA!
echo.
pause