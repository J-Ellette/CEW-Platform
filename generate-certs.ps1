# PowerShell script to generate self-signed SSL certificates for CEW Platform
# For development and testing purposes only

$ErrorActionPreference = "Stop"

$CertDir = "nginx\certs"
$Domain = "cew-platform.local"

Write-Host "🔐 Generating SSL certificates for CEW Platform..." -ForegroundColor Green

# Create certificate directory if it doesn't exist
if (-not (Test-Path $CertDir)) {
    New-Item -ItemType Directory -Path $CertDir -Force | Out-Null
}

# Check if OpenSSL is available
try {
    openssl version | Out-Null
} catch {
    Write-Host "❌ OpenSSL not found. Please install OpenSSL or use WSL." -ForegroundColor Red
    Write-Host "   You can install OpenSSL via:" -ForegroundColor Yellow
    Write-Host "   - Chocolatey: choco install openssl" -ForegroundColor Yellow
    Write-Host "   - Git for Windows (includes OpenSSL)" -ForegroundColor Yellow
    Write-Host "   - Or run this in WSL/Linux subsystem" -ForegroundColor Yellow
    exit 1
}

Write-Host "📝 Generating private key..." -ForegroundColor Blue
openssl genrsa -out "$CertDir\cew-platform.key" 2048

# Create certificate signing request configuration
$csrConfig = @"
[req]
default_bits = 2048
prompt = no
distinguished_name = dn
req_extensions = v3_req

[dn]
CN = $Domain
C = US
ST = State
L = City
O = CEW Platform
OU = Training

[v3_req]
basicConstraints = CA:FALSE
keyUsage = keyEncipherment, dataEncipherment
subjectAltName = @alt_names

[alt_names]
DNS.1 = localhost
DNS.2 = cew-platform.local
DNS.3 = *.cew-platform.local
IP.1 = 127.0.0.1
IP.2 = ::1
"@

$csrConfig | Out-File -FilePath "$CertDir\csr.conf" -Encoding ASCII

Write-Host "📋 Generating certificate signing request..." -ForegroundColor Blue
openssl req -new -key "$CertDir\cew-platform.key" -out "$CertDir\cew-platform.csr" -config "$CertDir\csr.conf"

Write-Host "🎫 Generating self-signed certificate..." -ForegroundColor Blue
openssl x509 -req -in "$CertDir\cew-platform.csr" -signkey "$CertDir\cew-platform.key" -out "$CertDir\cew-platform.crt" -days 365 -extensions v3_req -extfile "$CertDir\csr.conf"

# Clean up temporary files
Remove-Item "$CertDir\cew-platform.csr" -ErrorAction SilentlyContinue
Remove-Item "$CertDir\csr.conf" -ErrorAction SilentlyContinue

Write-Host "✅ SSL certificates generated successfully!" -ForegroundColor Green
Write-Host "📁 Certificate: $CertDir\cew-platform.crt" -ForegroundColor White
Write-Host "🔑 Private Key: $CertDir\cew-platform.key" -ForegroundColor White
Write-Host ""
Write-Host "⚠️  These are self-signed certificates for development only." -ForegroundColor Yellow
Write-Host "    Your browser will show a security warning - this is expected." -ForegroundColor Yellow
Write-Host "    For production, use certificates from a trusted CA or Let's Encrypt." -ForegroundColor Yellow
Write-Host ""
Write-Host "🌐 To add the certificate to Windows trust store:" -ForegroundColor Cyan
Write-Host "   1. Double-click on nginx\certs\cew-platform.crt" -ForegroundColor White
Write-Host "   2. Click 'Install Certificate...'" -ForegroundColor White
Write-Host "   3. Choose 'Local Machine' and 'Trusted Root Certification Authorities'" -ForegroundColor White
Write-Host "   4. Or run as Administrator: certlm.msc" -ForegroundColor White