#!/bin/bash

# Script to generate self-signed SSL certificates for CEW Platform
# For development and testing purposes only

CERT_DIR="nginx/certs"
DOMAIN="cew-platform.local"

echo "🔐 Generating SSL certificates for CEW Platform..."

# Create certificate directory if it doesn't exist
mkdir -p "$CERT_DIR"

# Generate private key
echo "📝 Generating private key..."
openssl genrsa -out "$CERT_DIR/cew-platform.key" 2048

# Create certificate signing request configuration
cat > "$CERT_DIR/csr.conf" << EOF
[req]
default_bits = 2048
prompt = no
distinguished_name = dn
req_extensions = v3_req

[dn]
CN = $DOMAIN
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
EOF

# Generate certificate signing request
echo "📋 Generating certificate signing request..."
openssl req -new -key "$CERT_DIR/cew-platform.key" -out "$CERT_DIR/cew-platform.csr" -config "$CERT_DIR/csr.conf"

# Generate self-signed certificate
echo "🎫 Generating self-signed certificate..."
openssl x509 -req -in "$CERT_DIR/cew-platform.csr" -signkey "$CERT_DIR/cew-platform.key" -out "$CERT_DIR/cew-platform.crt" -days 365 -extensions v3_req -extfile "$CERT_DIR/csr.conf"

# Set appropriate permissions
chmod 600 "$CERT_DIR/cew-platform.key"
chmod 644 "$CERT_DIR/cew-platform.crt"

# Clean up temporary files
rm "$CERT_DIR/cew-platform.csr" "$CERT_DIR/csr.conf"

echo "✅ SSL certificates generated successfully!"
echo "📁 Certificate: $CERT_DIR/cew-platform.crt"
echo "🔑 Private Key: $CERT_DIR/cew-platform.key"
echo ""
echo "⚠️  These are self-signed certificates for development only."
echo "    Your browser will show a security warning - this is expected."
echo "    For production, use certificates from a trusted CA or Let's Encrypt."
echo ""
echo "🌐 To add the certificate to your system trust store:"
echo "   Windows: Import cew-platform.crt to 'Trusted Root Certification Authorities'"
echo "   macOS: sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain $CERT_DIR/cew-platform.crt"
echo "   Linux: sudo cp $CERT_DIR/cew-platform.crt /usr/local/share/ca-certificates/ && sudo update-ca-certificates"