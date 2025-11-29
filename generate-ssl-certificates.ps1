# SSL Certificate Generation Script for CEW Platform
# This script generates self-signed certificates for development

param(
    [string]$Domain = "cew-platform.local",
    [string]$Organization = "CEW Training Platform",
    [string]$Country = "US",
    [int]$ValidDays = 365
)

Write-Host "🔒 Generating SSL certificates for CEW Platform..." -ForegroundColor Green

# Create directories if they don't exist
$sslDir = Join-Path $PSScriptRoot "..\ssl"
$nginxCertsDir = Join-Path $PSScriptRoot "certs"

New-Item -ItemType Directory -Force -Path $sslDir | Out-Null
New-Item -ItemType Directory -Force -Path $nginxCertsDir | Out-Null

# Certificate paths
$keyFile = Join-Path $sslDir "cew-platform.key"
$crtFile = Join-Path $sslDir "cew-platform.crt"
$csrFile = Join-Path $sslDir "cew-platform.csr"
$configFile = Join-Path $sslDir "openssl.conf"

# Nginx certificate paths (copies)
$nginxKeyFile = Join-Path $nginxCertsDir "cew-platform.key"
$nginxCrtFile = Join-Path $nginxCertsDir "cew-platform.crt"

Write-Host "📋 Creating OpenSSL configuration..." -ForegroundColor Yellow

# Create OpenSSL configuration
$opensslConfig = @"
[req]
default_bits = 2048
prompt = no
default_md = sha256
distinguished_name = dn
req_extensions = v3_req

[dn]
C=$Country
ST=State
L=City
O=$Organization
OU=IT Department
CN=$Domain

[v3_req]
basicConstraints = CA:FALSE
keyUsage = nonRepudiation, digitalSignature, keyEncipherment
subjectAltName = @alt_names

[alt_names]
DNS.1 = $Domain
DNS.2 = localhost
DNS.3 = *.cew-platform.local
IP.1 = 127.0.0.1
IP.2 = ::1
"@

$opensslConfig | Out-File -FilePath $configFile -Encoding ASCII

# Check if OpenSSL is available
try {
    $opensslVersion = & openssl version 2>$null
    Write-Host "✓ OpenSSL found: $opensslVersion" -ForegroundColor Green
} catch {
    Write-Host "❌ OpenSSL not found. Please install OpenSSL or use alternative method." -ForegroundColor Red
    Write-Host "Download from: https://slproweb.com/products/Win32OpenSSL.html" -ForegroundColor Yellow
    
    # Alternative: Use New-SelfSignedCertificate (Windows PowerShell)
    Write-Host "🔄 Trying alternative method with PowerShell..." -ForegroundColor Yellow
    
    try {
        # Generate certificate using PowerShell (Windows only)
        $cert = New-SelfSignedCertificate -DnsName $Domain, "localhost", "*.cew-platform.local" -CertStoreLocation "cert:\CurrentUser\My" -KeyAlgorithm RSA -KeyLength 2048 -HashAlgorithm SHA256 -NotAfter (Get-Date).AddDays($ValidDays)
        
        # Export private key
        $password = ConvertTo-SecureString -String "temp" -Force -AsPlainText
        Export-PfxCertificate -Cert $cert -FilePath "$sslDir\temp.pfx" -Password $password | Out-Null
        
        # Convert to PEM format (requires OpenSSL, but we'll create instructions)
        Write-Host "✓ Certificate generated with PowerShell" -ForegroundColor Green
        Write-Host "⚠️  Manual conversion required. See instructions below." -ForegroundColor Yellow
        
        # Create instructions file
        $instructions = @"
# Manual SSL Certificate Setup Instructions

## Method 1: Install OpenSSL and run this script again
Download OpenSSL from: https://slproweb.com/products/Win32OpenSSL.html
Add OpenSSL to your PATH and run this script again.

## Method 2: Manual conversion (if PowerShell certificate was created)
1. A PFX file was created at: $sslDir\temp.pfx (password: temp)
2. Convert to PEM format using OpenSSL:

openssl pkcs12 -in "$sslDir\temp.pfx" -out "$keyFile" -nodes -nocerts -passin pass:temp
openssl pkcs12 -in "$sslDir\temp.pfx" -out "$crtFile" -nokeys -passin pass:temp

3. Copy files to nginx directory:
copy "$keyFile" "$nginxKeyFile"
copy "$crtFile" "$nginxCrtFile"

## Method 3: Use pre-generated certificates
For development, you can use the pre-generated certificates in the ssl/ directory.
"@
        
        $instructions | Out-File -FilePath "$sslDir\instructions.txt" -Encoding UTF8
        Write-Host "📄 Instructions saved to: $sslDir\instructions.txt" -ForegroundColor Cyan
        return
    } catch {
        Write-Host "❌ Failed to generate certificate with PowerShell: $_" -ForegroundColor Red
        return
    }
}

Write-Host "🔑 Generating private key..." -ForegroundColor Yellow
& openssl genrsa -out $keyFile 2048

if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Private key generated" -ForegroundColor Green
} else {
    Write-Host "❌ Failed to generate private key" -ForegroundColor Red
    return
}

Write-Host "📝 Generating certificate signing request..." -ForegroundColor Yellow
& openssl req -new -key $keyFile -out $csrFile -config $configFile

if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ CSR generated" -ForegroundColor Green
} else {
    Write-Host "❌ Failed to generate CSR" -ForegroundColor Red
    return
}

Write-Host "🏆 Generating self-signed certificate..." -ForegroundColor Yellow
& openssl x509 -req -in $csrFile -signkey $keyFile -out $crtFile -days $ValidDays -extensions v3_req -extfile $configFile

if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Certificate generated" -ForegroundColor Green
} else {
    Write-Host "❌ Failed to generate certificate" -ForegroundColor Red
    return
}

# Copy certificates to nginx directory
Copy-Item $keyFile $nginxKeyFile -Force
Copy-Item $crtFile $nginxCrtFile -Force

# Clean up CSR file
Remove-Item $csrFile -ErrorAction SilentlyContinue

Write-Host "🎉 SSL certificates generated successfully!" -ForegroundColor Green
Write-Host ""
Write-Host "Files created:" -ForegroundColor Cyan
Write-Host "  • Certificate: $crtFile" -ForegroundColor White
Write-Host "  • Private Key: $keyFile" -ForegroundColor White
Write-Host "  • Nginx Cert:  $nginxCrtFile" -ForegroundColor White
Write-Host "  • Nginx Key:   $nginxKeyFile" -ForegroundColor White
Write-Host ""

# Display certificate information
Write-Host "📋 Certificate Information:" -ForegroundColor Cyan
& openssl x509 -in $crtFile -text -noout | Select-String "Subject:|DNS:|IP Address:|Not Before:|Not After "

Write-Host ""
Write-Host "🔒 Next Steps:" -ForegroundColor Yellow
Write-Host "  1. Add '$Domain' to your hosts file (C:\Windows\System32\drivers\etc\hosts):" -ForegroundColor White
Write-Host "     127.0.0.1 $Domain" -ForegroundColor Gray
Write-Host "  2. Start nginx and the CEW Platform" -ForegroundColor White
Write-Host "  3. Access https://$Domain in your browser" -ForegroundColor White
Write-Host "  4. Accept the self-signed certificate warning" -ForegroundColor White
Write-Host ""
Write-Host "⚠️  For production, replace with certificates from a trusted CA!" -ForegroundColor Red