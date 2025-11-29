# CEW Training Platform - 100% PowerShell Implementation (Fixed)
# A single PowerShell script that creates a complete web-based training platform

param(
    [int]$Port = 9080,
    [string]$HostName = "localhost",
    [switch]$OpenBrowser,
    [switch]$Verbose
)

# Add required assemblies
Add-Type -AssemblyName System.Web

# ============================================================================
# CONFIGURATION & GLOBALS
# ============================================================================

$Global:CEW = @{
    Port = $Port
    HostName = $HostName
    BaseUrl = "http://$HostName`:$Port"
    DataFile = "cew-data.json"
    SessionTimeout = 3600 # 1 hour
    Sessions = @{}
    Users = @{}
    Scenarios = @{}
    AuditLogs = @()
    StartTime = Get-Date
}

# ============================================================================
# DATA INITIALIZATION
# ============================================================================

function Initialize-CEWData {
    Write-Host "Initializing CEW data..." -ForegroundColor Yellow
    
    # Create default users
    $Global:CEW.Users = @{
        "admin" = @{
            Username = "admin"
            Password = "admin123"
            FullName = "System Administrator"
            Role = "Admin"
            Email = "admin@cew.local"
            CreatedAt = Get-Date
            IsActive = $true
        }
        "instructor" = @{
            Username = "instructor"
            Password = "instructor123"
            FullName = "Training Instructor"
            Role = "Instructor"
            Email = "instructor@cew.local"
            CreatedAt = Get-Date
            IsActive = $true
        }
        "trainee" = @{
            Username = "trainee"
            Password = "trainee123"
            FullName = "Training Participant"
            Role = "Trainee"
            Email = "trainee@cew.local"
            CreatedAt = Get-Date
            IsActive = $true
        }
    }
    
    # Create sample scenarios
    $Global:CEW.Scenarios = @{
        "basic-ew" = @{
            Id = "basic-ew"
            Name = "Basic Electronic Warfare"
            Description = "Introduction to EW concepts and jamming techniques"
            Status = "Active"
            CreatedBy = "admin"
            CreatedAt = Get-Date
        }
        "advanced-cyber" = @{
            Id = "advanced-cyber"
            Name = "Advanced Cyber Operations"
            Description = "Complex cyber warfare scenarios"
            Status = "Draft"
            CreatedBy = "instructor"
            CreatedAt = Get-Date
        }
    }
    
    Write-Host "✓ Default data initialized" -ForegroundColor Green
}

# ============================================================================
# SESSION MANAGEMENT
# ============================================================================

function New-CEWSession {
    param([string]$Username)
    
    $sessionId = [System.Guid]::NewGuid().ToString()
    $user = $Global:CEW.Users[$Username]
    
    $Global:CEW.Sessions[$sessionId] = @{
        SessionId = $sessionId
        Username = $Username
        Role = $user.Role
        CreatedAt = Get-Date
        LastActivity = Get-Date
    }
    
    $Global:CEW.AuditLogs += @{
        Timestamp = Get-Date
        UserId = $Username
        Action = "Login"
        Details = "User logged in"
    }
    
    return $sessionId
}

function Get-CEWSession {
    param([string]$SessionId)
    
    if (-not $SessionId -or -not $Global:CEW.Sessions.ContainsKey($SessionId)) {
        return $null
    }
    
    $session = $Global:CEW.Sessions[$SessionId]
    $age = (Get-Date) - $session.LastActivity
    
    if ($age.TotalSeconds -gt $Global:CEW.SessionTimeout) {
        $Global:CEW.Sessions.Remove($SessionId)
        return $null
    }
    
    $session.LastActivity = Get-Date
    return $session
}

# ============================================================================
# HTML GENERATION
# ============================================================================

function Get-LoginPage {
    param([string]$Error = "")
    
    $errorHtml = if ($Error) { "<div style='color: red; margin-bottom: 1rem;'>$Error</div>" } else { "" }
    
    return @"
<!DOCTYPE html>
<html>
<head>
    <title>CEW Platform - Login</title>
    <style>
        body { font-family: Arial, sans-serif; background: linear-gradient(135deg, #667eea 0%, #764ba2 100%); margin: 0; padding: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center; }
        .login-box { background: white; padding: 2rem; border-radius: 8px; box-shadow: 0 4px 8px rgba(0,0,0,0.2); width: 100%; max-width: 400px; }
        .login-header { text-align: center; margin-bottom: 2rem; }
        .form-group { margin-bottom: 1rem; }
        label { display: block; margin-bottom: 0.5rem; font-weight: bold; }
        input { width: 100%; padding: 0.75rem; border: 1px solid #ddd; border-radius: 4px; box-sizing: border-box; }
        .btn { width: 100%; padding: 0.75rem; background: #007bff; color: white; border: none; border-radius: 4px; cursor: pointer; font-size: 1rem; }
        .btn:hover { background: #0056b3; }
        .credentials { margin-top: 2rem; font-size: 0.9rem; color: #666; }
    </style>
</head>
<body>
    <div class="login-box">
        <div class="login-header">
            <h1>⚡ CEW Training Platform</h1>
            <p>Cyber & Electronic Warfare Training</p>
        </div>
        $errorHtml
        <form method="POST" action="/login">
            <div class="form-group">
                <label>Username:</label>
                <input type="text" name="username" required autofocus>
            </div>
            <div class="form-group">
                <label>Password:</label>
                <input type="password" name="password" required>
            </div>
            <button type="submit" class="btn">Login</button>
        </form>
        <div class="credentials">
            <strong>Default Accounts:</strong><br>
            admin / admin123<br>
            instructor / instructor123<br>
            trainee / trainee123
        </div>
    </div>
</body>
</html>
"@
}

function Get-DashboardPage {
    param([hashtable]$User)
    
    $userCount = $Global:CEW.Users.Count
    $scenarioCount = $Global:CEW.Scenarios.Count
    $activeScenarios = ($Global:CEW.Scenarios.Values | Where-Object { $_.Status -eq "Active" }).Count
    $sessionCount = $Global:CEW.Sessions.Count
    
    $recentLogs = $Global:CEW.AuditLogs | Sort-Object Timestamp -Descending | Select-Object -First 5
    $logsHtml = ($recentLogs | ForEach-Object { 
        "<tr><td>$($_.Action)</td><td>$($_.Details)</td><td>$($_.UserId)</td><td>$($_.Timestamp.ToString('HH:mm:ss'))</td></tr>" 
    }) -join ""
    
    return @"
<!DOCTYPE html>
<html>
<head>
    <title>CEW Platform - Dashboard</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 0; padding: 0; background: #f5f5f5; }
        .navbar { background: #1a1a1a; color: white; padding: 1rem 2rem; display: flex; justify-content: space-between; align-items: center; }
        .nav-brand { font-size: 1.2rem; font-weight: bold; }
        .nav-links a { color: #ccc; text-decoration: none; margin: 0 1rem; }
        .nav-links a:hover { color: white; }
        .nav-user { display: flex; align-items: center; gap: 1rem; }
        .container { max-width: 1200px; margin: 2rem auto; padding: 0 2rem; }
        .stats-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 1rem; margin-bottom: 2rem; }
        .stat-card { background: white; padding: 1.5rem; border-radius: 8px; box-shadow: 0 2px 4px rgba(0,0,0,0.1); text-align: center; }
        .stat-value { font-size: 2rem; font-weight: bold; color: #007bff; }
        .stat-label { color: #666; margin-top: 0.5rem; }
        .card { background: white; padding: 2rem; border-radius: 8px; box-shadow: 0 2px 4px rgba(0,0,0,0.1); margin-bottom: 1rem; }
        .table { width: 100%; border-collapse: collapse; }
        .table th, .table td { padding: 0.75rem; text-align: left; border-bottom: 1px solid #ddd; }
        .table th { background: #f8f9fa; font-weight: bold; }
        .btn { padding: 0.5rem 1rem; background: #007bff; color: white; border: none; border-radius: 4px; cursor: pointer; text-decoration: none; display: inline-block; margin-right: 0.5rem; }
        .btn:hover { background: #0056b3; }
        .badge { padding: 0.25rem 0.5rem; border-radius: 12px; font-size: 0.75rem; font-weight: bold; background: #d1ecf1; color: #0c5460; }
    </style>
</head>
<body>
    <nav class="navbar">
        <div class="nav-brand">⚡ CEW Training Platform</div>
        <div class="nav-links">
            <a href="/dashboard">Dashboard</a>
            <a href="/scenarios">Scenarios</a>
            $(if ($User.Role -eq "Admin") { '<a href="/users">Users</a>' })
        </div>
        <div class="nav-user">
            <span>$($User.Username) <span class="badge">$($User.Role)</span></span>
            <a href="/logout" class="btn">Logout</a>
        </div>
    </nav>
    
    <div class="container">
        <h1>Dashboard</h1>
        <p>Welcome back, $($User.Username)!</p>
        
        <div class="stats-grid">
            <div class="stat-card">
                <div class="stat-value">$userCount</div>
                <div class="stat-label">Total Users</div>
            </div>
            <div class="stat-card">
                <div class="stat-value">$scenarioCount</div>
                <div class="stat-label">Total Scenarios</div>
            </div>
            <div class="stat-card">
                <div class="stat-value">$activeScenarios</div>
                <div class="stat-label">Active Scenarios</div>
            </div>
            <div class="stat-card">
                <div class="stat-value">$sessionCount</div>
                <div class="stat-label">Active Sessions</div>
            </div>
        </div>
        
        <div class="card">
            <h2>Recent Activity</h2>
            <table class="table">
                <thead>
                    <tr><th>Action</th><th>Details</th><th>User</th><th>Time</th></tr>
                </thead>
                <tbody>$logsHtml</tbody>
            </table>
        </div>
        
        <div class="card">
            <h2>Quick Actions</h2>
            <a href="/scenarios" class="btn">Manage Scenarios</a>
            $(if ($User.Role -eq "Admin") { '<a href="/users" class="btn">Manage Users</a>' })
        </div>
    </div>
</body>
</html>
"@
}

function Get-ScenariosPage {
    param([hashtable]$User)
    
    $scenariosHtml = ($Global:CEW.Scenarios.Values | ForEach-Object {
        $statusClass = switch ($_.Status) {
            "Active" { "color: #28a745;" }
            "Draft" { "color: #6c757d;" }
            "Archived" { "color: #dc3545;" }
        }
        
        "<tr><td><strong>$($_.Name)</strong></td><td>$($_.Description)</td><td><span style='$statusClass'>$($_.Status)</span></td><td>$($_.CreatedAt.ToString('yyyy-MM-dd'))</td></tr>"
    }) -join ""
    
    return @"
<!DOCTYPE html>
<html>
<head>
    <title>CEW Platform - Scenarios</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 0; padding: 0; background: #f5f5f5; }
        .navbar { background: #1a1a1a; color: white; padding: 1rem 2rem; display: flex; justify-content: space-between; align-items: center; }
        .nav-brand { font-size: 1.2rem; font-weight: bold; }
        .nav-links a { color: #ccc; text-decoration: none; margin: 0 1rem; }
        .nav-links a:hover { color: white; }
        .nav-user { display: flex; align-items: center; gap: 1rem; }
        .container { max-width: 1200px; margin: 2rem auto; padding: 0 2rem; }
        .card { background: white; padding: 2rem; border-radius: 8px; box-shadow: 0 2px 4px rgba(0,0,0,0.1); }
        .table { width: 100%; border-collapse: collapse; }
        .table th, .table td { padding: 0.75rem; text-align: left; border-bottom: 1px solid #ddd; }
        .table th { background: #f8f9fa; font-weight: bold; }
        .btn { padding: 0.5rem 1rem; background: #007bff; color: white; border: none; border-radius: 4px; cursor: pointer; text-decoration: none; display: inline-block; margin-bottom: 1rem; }
        .btn:hover { background: #0056b3; }
        .badge { padding: 0.25rem 0.5rem; border-radius: 12px; font-size: 0.75rem; font-weight: bold; background: #d1ecf1; color: #0c5460; }
    </style>
</head>
<body>
    <nav class="navbar">
        <div class="nav-brand">⚡ CEW Training Platform</div>
        <div class="nav-links">
            <a href="/dashboard">Dashboard</a>
            <a href="/scenarios">Scenarios</a>
            $(if ($User.Role -eq "Admin") { '<a href="/users">Users</a>' })
        </div>
        <div class="nav-user">
            <span>$($User.Username) <span class="badge">$($User.Role)</span></span>
            <a href="/logout" class="btn">Logout</a>
        </div>
    </nav>
    
    <div class="container">
        <h1>Training Scenarios</h1>
        
        <div class="card">
            <table class="table">
                <thead>
                    <tr><th>Name</th><th>Description</th><th>Status</th><th>Created</th></tr>
                </thead>
                <tbody>$scenariosHtml</tbody>
            </table>
        </div>
    </div>
</body>
</html>
"@
}

# ============================================================================
# HTTP UTILITIES
# ============================================================================

function Parse-QueryString {
    param([string]$QueryString)
    
    $result = @{}
    if ($QueryString) {
        $pairs = $QueryString -split "&"
        foreach ($pair in $pairs) {
            $kv = $pair -split "=", 2
            if ($kv.Length -eq 2) {
                $key = [System.Web.HttpUtility]::UrlDecode($kv[0])
                $value = [System.Web.HttpUtility]::UrlDecode($kv[1])
                $result[$key] = $value
            }
        }
    }
    return $result
}

function Send-Response {
    param(
        [System.Net.HttpListenerResponse]$Response,
        [string]$Content,
        [string]$ContentType = "text/html; charset=utf-8",
        [int]$StatusCode = 200,
        [hashtable]$Cookies = @{}
    )
    
    try {
        $Response.StatusCode = $StatusCode
        $Response.ContentType = $ContentType
        
        # Add cookies
        foreach ($cookie in $Cookies.GetEnumerator()) {
            $cookieObj = New-Object System.Net.Cookie($cookie.Key, $cookie.Value)
            $cookieObj.Path = "/"
            $Response.Cookies.Add($cookieObj)
        }
        
        $buffer = [System.Text.Encoding]::UTF8.GetBytes($Content)
        $Response.ContentLength64 = $buffer.Length
        $Response.OutputStream.Write($buffer, 0, $buffer.Length)
    } finally {
        $Response.Close()
    }
}

function Send-Redirect {
    param(
        [System.Net.HttpListenerResponse]$Response,
        [string]$Location
    )
    
    $Response.StatusCode = 302
    $Response.AddHeader("Location", $Location)
    $Response.Close()
}

# ============================================================================
# REQUEST HANDLING
# ============================================================================

function Handle-Request {
    param([System.Net.HttpListenerContext]$Context)
    
    try {
        $request = $Context.Request
        $response = $Context.Response
        $path = $request.Url.AbsolutePath
        $method = $request.HttpMethod
        
        Write-Host "[$method] $path" -ForegroundColor Cyan
        
        # Get session
        $sessionId = $request.Cookies["SessionId"]?.Value
        $session = if ($sessionId) { Get-CEWSession -SessionId $sessionId } else { $null }
        $user = if ($session) { $Global:CEW.Users[$session.Username] } else { $null }
        
        switch ($path) {
            "/" {
                if ($user) {
                    Send-Redirect -Response $response -Location "/dashboard"
                } else {
                    Send-Redirect -Response $response -Location "/login"
                }
            }
            
            "/login" {
                if ($method -eq "GET") {
                    $html = Get-LoginPage
                    Send-Response -Response $response -Content $html
                } elseif ($method -eq "POST") {
                    # Read form data
                    $reader = New-Object System.IO.StreamReader($request.InputStream)
                    $body = $reader.ReadToEnd()
                    $reader.Close()
                    
                    $formData = Parse-QueryString -QueryString $body
                    $username = $formData["username"]
                    $password = $formData["password"]
                    
                    if ($Global:CEW.Users.ContainsKey($username) -and $Global:CEW.Users[$username].Password -eq $password) {
                        $sessionId = New-CEWSession -Username $username
                        Send-Response -Response $response -Content "" -StatusCode 302 -Cookies @{ "SessionId" = $sessionId }
                        $response.AddHeader("Location", "/dashboard")
                    } else {
                        $html = Get-LoginPage -Error "Invalid username or password"
                        Send-Response -Response $response -Content $html
                    }
                }
            }
            
            "/logout" {
                if ($sessionId) {
                    $Global:CEW.Sessions.Remove($sessionId)
                }
                Send-Redirect -Response $response -Location "/login"
            }
            
            "/dashboard" {
                if (-not $user) {
                    Send-Redirect -Response $response -Location "/login"
                } else {
                    $html = Get-DashboardPage -User $user
                    Send-Response -Response $response -Content $html
                }
            }
            
            "/scenarios" {
                if (-not $user) {
                    Send-Redirect -Response $response -Location "/login"
                } else {
                    $html = Get-ScenariosPage -User $user
                    Send-Response -Response $response -Content $html
                }
            }
            
            default {
                Send-Response -Response $response -Content "<h1>404 - Page Not Found</h1><p>Path: $path</p>" -StatusCode 404
            }
        }
    }
    catch {
        Write-Error "Error handling request: $_"
        try {
            Send-Response -Response $Context.Response -Content "<h1>500 - Internal Server Error</h1><p>$_</p>" -StatusCode 500
        } catch {
            # Response already closed
        }
    }
}

# ============================================================================
# MAIN SERVER FUNCTION
# ============================================================================

function Test-PortAvailable {
    param([int]$Port, [string]$HostName = "localhost")
    
    try {
        $tcpClient = New-Object System.Net.Sockets.TcpClient
        $tcpClient.Connect($HostName, $Port)
        $tcpClient.Close()
        return $false # Port is in use
    }
    catch {
        return $true # Port is available
    }
}

function Start-CEWServer {
    Write-Host "🚀 Starting CEW Training Platform..." -ForegroundColor Green
    
    # Check if port is available first
    if (-not (Test-PortAvailable -Port $Global:CEW.Port -HostName $Global:CEW.HostName)) {
        Write-Host "⚠️  Port $($Global:CEW.Port) appears to be in use. Attempting to find available port..." -ForegroundColor Yellow
    }
    
    Initialize-CEWData
    
    # Try to find an available port
    $originalPort = $Global:CEW.Port
    $maxAttempts = 10
    $attempt = 0
    
    while ($attempt -lt $maxAttempts) {
        $listener = New-Object System.Net.HttpListener
        $testUrl = "http://$($Global:CEW.HostName):$($Global:CEW.Port)/"
        $listener.Prefixes.Add($testUrl)
        
        try {
            $listener.Start()
            # Update the global URL with the working port
            $Global:CEW.BaseUrl = "http://$($Global:CEW.HostName):$($Global:CEW.Port)"
            break
        }
        catch [System.Net.HttpListenerException] {
            $listener.Close()
            if ($_.Exception.Message -match "conflicts with an existing registration") {
                $Global:CEW.Port++
                $attempt++
                Write-Host "⚠️  Port $($Global:CEW.Port - 1) is in use, trying port $($Global:CEW.Port)..." -ForegroundColor Yellow
                continue
            } else {
                throw
            }
        }
    }
    
    if ($attempt -eq $maxAttempts) {
        Write-Error "❌ Could not find an available port after trying ports $originalPort-$($Global:CEW.Port)"
        return
    }
    
    try {        
        Write-Host "🎉 CEW Training Platform started successfully!" -ForegroundColor Green
        Write-Host "📍 URL: $($Global:CEW.BaseUrl)" -ForegroundColor Cyan
        Write-Host "👥 Default accounts:" -ForegroundColor Yellow
        Write-Host "   admin / admin123 (Administrator)" -ForegroundColor White
        Write-Host "   instructor / instructor123 (Instructor)" -ForegroundColor White
        Write-Host "   trainee / trainee123 (Trainee)" -ForegroundColor White
        Write-Host ""
        Write-Host "🛑 Press Ctrl+C to stop the server" -ForegroundColor Red
        Write-Host ""
        
        if ($OpenBrowser) {
            Start-Process $Global:CEW.BaseUrl
        }
        
        # Main server loop
        while ($true) {
            try {
                $context = $listener.GetContext()
                Handle-Request -Context $context
            }
            catch [System.Net.HttpListenerException] {
                # Listener was stopped
                break
            }
            catch {
                Write-Error "Server error: $_"
            }
        }
    }
    finally {
        Write-Host "🛑 Shutting down server..." -ForegroundColor Yellow
        
        if ($listener.IsListening) {
            $listener.Stop()
        }
        $listener.Close()
        
        Write-Host "✅ Server stopped" -ForegroundColor Green
    }
}

# ============================================================================
# MAIN ENTRY POINT
# ============================================================================

Write-Host "CEW Training Platform - 100% PowerShell Implementation" -ForegroundColor Magenta
Write-Host "======================================================" -ForegroundColor Magenta
Write-Host ""

Start-CEWServer