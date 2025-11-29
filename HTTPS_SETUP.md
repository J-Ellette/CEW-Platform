# CEW Platform HTTPS Installation Guide

## Quick Setup (Windows)

### 1. Install nginx
Download and install nginx for Windows:
- Go to http://nginx.org/en/download.html
- Download the Windows version (e.g., nginx-1.24.0.zip)
- Extract to `C:\nginx` 
- Add `C:\nginx` to your System PATH environment variable

### 2. Generate SSL Certificates
```powershell
# Option 1: PowerShell (recommended)
.\generate-certs-simple.ps1

# Option 2: Batch file (if OpenSSL is installed)
.\generate-ssl-certificates.bat
```

### 3. Add to hosts file
Add this line to `C:\Windows\System32\drivers\etc\hosts`:
```
127.0.0.1 cew-platform.local
```

### 4. Start HTTPS Platform
```powershell
# PowerShell (recommended)
.\start-https.ps1

# Or batch file
.\start-https.bat
```

## Manual Setup

### 1. Start nginx manually
```cmd
nginx -c C:\path\to\CEW-Platform\nginx\nginx.conf
```

### 2. Start FastAPI backend
```cmd
python -m uvicorn main:app --host 127.0.0.1 --port 8000
```

### 3. Access the platform
- HTTPS: https://cew-platform.local
- HTTP: http://cew-platform.local (redirects to HTTPS)

## Features Added

### 🔒 SSL/TLS Security
- Self-signed certificates for development
- Production-ready nginx configuration
- Automatic HTTP to HTTPS redirect
- Strong SSL ciphers and protocols

### 🌐 Nginx Reverse Proxy
- SSL termination at nginx
- Load balancing ready
- Rate limiting (10 req/sec per IP)
- Security headers (HSTS, CSP, etc.)
- WebSocket and SSE support

### 🛡️ Security Headers
- HTTP Strict Transport Security (HSTS)
- Content Security Policy (CSP)
- X-Frame-Options: DENY
- X-Content-Type-Options: nosniff
- Referrer Policy: strict-origin-when-cross-origin

### ⚡ Performance
- Gzip compression
- Static file caching
- Connection keep-alive
- Proxy buffering

### 📊 Monitoring & Logging
- Access logs with real client IP
- Error logging
- Request rate monitoring
- Proxy header support in FastAPI

## Default Accounts
- **Admin**: admin / admin123
- **Instructor**: instructor / instructor123  
- **Trainee**: trainee / trainee123

## Troubleshooting

### nginx won't start
- Check if port 80/443 are in use: `netstat -an | findstr :80`
- Test config: `nginx -t -c path\to\nginx.conf`
- Check nginx error logs

### Certificate errors
- Regenerate certificates: `.\generate-certs-simple.ps1`
- Check certificate paths in nginx.conf
- Verify certificates exist in `nginx/certs/`

### Can't access cew-platform.local
- Check hosts file entry
- Try 127.0.0.1 or localhost instead
- Verify nginx is running: `tasklist | findstr nginx`

### FastAPI errors behind proxy
- Check X-Forwarded headers in nginx config
- Verify ProxyHeadersMiddleware is active
- Check FastAPI logs for proxy header processing

## Production Deployment

For production deployment:
1. Replace self-signed certificates with CA-signed certificates
2. Update nginx SSL configuration paths
3. Configure firewall rules for ports 80/443
4. Set up log rotation for nginx logs
5. Configure systemd/Windows service for auto-start
6. Update CSP and security headers for your domain
7. Configure backup and monitoring

## Architecture

```
[Browser] --HTTPS--> [nginx:443] --HTTP--> [FastAPI:8000]
                         |
                    [SSL Termination]
                    [Rate Limiting]
                    [Security Headers]
                    [Static Files]
```

The nginx reverse proxy handles:
- SSL/TLS encryption and certificate management
- HTTP to HTTPS redirection  
- Rate limiting and DDoS protection
- Security header injection
- Static file serving with caching
- WebSocket and Server-Sent Events proxying
- Real client IP forwarding to FastAPI

FastAPI handles:
- Application logic and API endpoints
- Authentication and authorization
- Database operations
- WebSocket connections
- Server-Sent Events for real-time updates