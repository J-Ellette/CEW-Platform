#!/bin/bash
# CEW Platform HTTPS Startup Script for Linux/WSL

echo "🚀 Starting CEW Platform with HTTPS..."

# Check if nginx is installed
if ! command -v nginx &> /dev/null; then
    echo "❌ nginx is not installed. Please install nginx first:"
    echo "   Ubuntu/Debian: sudo apt install nginx"
    echo "   RHEL/CentOS:   sudo yum install nginx"
    echo "   macOS:         brew install nginx"
    exit 1
fi

# Check if certificates exist
if [ ! -f "nginx/certs/cew-platform.crt" ] || [ ! -f "nginx/certs/cew-platform.key" ]; then
    echo "❌ SSL certificates not found!"
    echo "   Run: ./generate-ssl-certificates.ps1"
    echo "   Or:  ./generate-ssl-certificates.bat"
    exit 1
fi

# Create nginx config symlink if needed
if [ ! -f "/etc/nginx/sites-available/cew-platform" ]; then
    echo "📋 Creating nginx configuration..."
    sudo ln -sf $(pwd)/nginx/nginx.conf /etc/nginx/sites-available/cew-platform
    sudo ln -sf /etc/nginx/sites-available/cew-platform /etc/nginx/sites-enabled/
fi

# Test nginx configuration
echo "🔍 Testing nginx configuration..."
sudo nginx -t
if [ $? -ne 0 ]; then
    echo "❌ nginx configuration test failed!"
    exit 1
fi

# Check if hosts entry exists
if ! grep -q "cew-platform.local" /etc/hosts; then
    echo "⚠️  Adding cew-platform.local to /etc/hosts..."
    echo "127.0.0.1 cew-platform.local" | sudo tee -a /etc/hosts
fi

# Start nginx
echo "🌐 Starting nginx..."
sudo systemctl start nginx
sudo systemctl reload nginx

# Activate virtual environment if it exists
if [ -d "venv" ]; then
    echo "🐍 Activating Python virtual environment..."
    source venv/bin/activate
fi

# Start FastAPI backend
echo "🔧 Starting FastAPI backend..."
python -m uvicorn main:app --host 127.0.0.1 --port 8000 &
FASTAPI_PID=$!

echo ""
echo "🎉 CEW Platform started successfully!"
echo ""
echo "📋 Access URLs:"
echo "   🔒 HTTPS: https://cew-platform.local"
echo "   🔓 HTTP:  http://cew-platform.local (redirects to HTTPS)"
echo ""
echo "🔑 Default Accounts:"
echo "   Admin:      admin / admin123"
echo "   Instructor: instructor / instructor123"
echo "   Trainee:    trainee / trainee123"
echo ""
echo "⚠️  Note: Accept the self-signed certificate warning in your browser"
echo ""
echo "🛑 To stop: Press Ctrl+C, then run: sudo systemctl stop nginx"

# Wait for FastAPI and handle shutdown
trap 'echo "🛑 Shutting down..."; kill $FASTAPI_PID; sudo systemctl stop nginx; exit' INT

wait $FASTAPI_PID