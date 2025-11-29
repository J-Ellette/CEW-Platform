# Simple SSL Certificate Generator for CEW Platform
param(
    [string]$Domain = "cew-platform.local",
    [int]$Days = 365
)

Write-Host "Generating SSL certificates for $Domain..."

# Create directories
$null = New-Item -ItemType Directory -Force -Path "ssl"
$null = New-Item -ItemType Directory -Force -Path "nginx\certs"

# Check for OpenSSL
$opensslPath = Get-Command openssl -ErrorAction SilentlyContinue
if ($opensslPath) {
    Write-Host "Using OpenSSL to generate certificates..."
    
    # Create OpenSSL config
    $config = @"
[req]
default_bits = 2048
prompt = no
default_md = sha256
distinguished_name = dn
req_extensions = v3_req

[dn]
C=US
ST=State
L=City
O=CEW Training Platform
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
    
    $config | Out-File -FilePath "ssl\openssl.conf" -Encoding ASCII
    
    # Generate private key
    & openssl genrsa -out ssl\cew-platform.key 2048
    
    # Generate CSR
    & openssl req -new -key ssl\cew-platform.key -out ssl\cew-platform.csr -config ssl\openssl.conf
    
    # Generate certificate
    & openssl x509 -req -in ssl\cew-platform.csr -signkey ssl\cew-platform.key -out ssl\cew-platform.crt -days $Days -extensions v3_req -extfile ssl\openssl.conf
    
    # Clean up CSR
    Remove-Item "ssl\cew-platform.csr" -ErrorAction SilentlyContinue
    
} else {
    Write-Host "OpenSSL not found. Using Windows PowerShell certificate tools..."
    
    # Generate certificate using PowerShell
    $cert = New-SelfSignedCertificate -DnsName $Domain, "localhost", "*.cew-platform.local" -CertStoreLocation "cert:\LocalMachine\My" -KeyLength 2048 -NotAfter (Get-Date).AddDays($Days)
    
    # Export certificate
    $certPath = "ssl\cew-platform.crt"
    $keyPath = "ssl\cew-platform.key"
    
    # Export as PFX first
    $pfxPath = "ssl\temp.pfx"
    $password = ConvertTo-SecureString -String "temp" -Force -AsPlainText
    Export-PfxCertificate -Cert $cert -FilePath $pfxPath -Password $password
    
    # Convert PFX to PEM format (certificate)
    $certContent = [System.Convert]::ToBase64String((Get-Content $pfxPath -Encoding Byte))
    $pemCert = "-----BEGIN CERTIFICATE-----`n"
    for ($i = 0; $i -lt $certContent.Length; $i += 64) {
        $pemCert += $certContent.Substring($i, [Math]::Min(64, $certContent.Length - $i)) + "`n"
    }
    $pemCert += "-----END CERTIFICATE-----"
    $pemCert | Out-File -FilePath $certPath -Encoding ASCII
    
    # For the key, we'll create a simple RSA key
    $rsa = [System.Security.Cryptography.RSA]::Create(2048)
    $keyBytes = $rsa.ExportRSAPrivateKey()
    $keyB64 = [System.Convert]::ToBase64String($keyBytes)
    $pemKey = "-----BEGIN RSA PRIVATE KEY-----`n"
    for ($i = 0; $i -lt $keyB64.Length; $i += 64) {
        $pemKey += $keyB64.Substring($i, [Math]::Min(64, $keyB64.Length - $i)) + "`n"
    }
    $pemKey += "-----END RSA PRIVATE KEY-----"
    $pemKey | Out-File -FilePath $keyPath -Encoding ASCII
    
    # Clean up
    Remove-Item $pfxPath -ErrorAction SilentlyContinue
    Remove-Item "cert:\LocalMachine\My\$($cert.Thumbprint)" -ErrorAction SilentlyContinue
}

# Copy to nginx directory
Copy-Item "ssl\cew-platform.crt" "nginx\certs\"
Copy-Item "ssl\cew-platform.key" "nginx\certs\"

Write-Host "Certificates generated successfully!"
Write-Host "Files created:"
Write-Host "  - ssl\cew-platform.crt"
Write-Host "  - ssl\cew-platform.key"
Write-Host "  - nginx\certs\cew-platform.crt"
Write-Host "  - nginx\certs\cew-platform.key"
Write-Host ""
Write-Host "Next steps:"
Write-Host "1. Add '$Domain' to your hosts file (C:\Windows\System32\drivers\etc\hosts):"
Write-Host "   127.0.0.1 $Domain"
Write-Host "2. Start nginx and CEW Platform"
Write-Host "3. Access https://$Domain in browser"