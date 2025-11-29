# CEW Training Platform - 100% PowerShell Implementation
# A single PowerShell script that creates a complete web-based training platform

param(
    [int]$Port = 8080,
    [string]$HostName = "localhost",
    [switch]$OpenBrowser,
    [switch]$Verbose
)

# ============================================================================
# CONFIGURATION & GLOBALS
# ============================================================================

$Global:CEW = @{
    Port = $Port
    Host = $HostName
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
# DATA PERSISTENCE
# ============================================================================

function Initialize-CEWData {
    if (Test-Path $Global:CEW.DataFile) {
        Write-Verbose "Loading existing data from $($Global:CEW.DataFile)"
        $data = Get-Content $Global:CEW.DataFile | ConvertFrom-Json
        
        # Convert hashtables back from PSCustomObject
        $Global:CEW.Users = @{}
        $data.Users.PSObject.Properties | ForEach-Object {
            $Global:CEW.Users[$_.Name] = $_.Value
        }
        
        $Global:CEW.Scenarios = @{}
        $data.Scenarios.PSObject.Properties | ForEach-Object {
            $Global:CEW.Scenarios[$_.Name] = $_.Value
        }
        
        $Global:CEW.AuditLogs = $data.AuditLogs
    } else {
        Write-Verbose "Initializing default data"
        # Create default users
        $Global:CEW.Users = @{
            "admin" = @{
                Username = "admin"
                Password = "admin123" # In production, use hashed passwords
                FullName = "System Administrator"
                Role = "Admin"
                Email = "admin@cew.local"
                CreatedAt = Get-Date
                LastLogin = $null
                IsActive = $true
            }
            "instructor" = @{
                Username = "instructor"
                Password = "instructor123"
                FullName = "Training Instructor"
                Role = "Instructor"
                Email = "instructor@cew.local"
                CreatedAt = Get-Date
                LastLogin = $null
                IsActive = $true
            }
            "trainee" = @{
                Username = "trainee"
                Password = "trainee123"
                FullName = "Training Participant"
                Role = "Trainee"
                Email = "trainee@cew.local"
                CreatedAt = Get-Date
                LastLogin = $null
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
                Topology = @{
                    Nodes = @(
                        @{ Id = "radar1"; Type = "Radar"; Position = @{ X = 100; Y = 100 } }
                        @{ Id = "jammer1"; Type = "Jammer"; Position = @{ X = 300; Y = 100 } }
                        @{ Id = "target1"; Type = "Target"; Position = @{ X = 200; Y = 200 } }
                    )
                    Connections = @(
                        @{ From = "radar1"; To = "target1"; Type = "Detection" }
                        @{ From = "jammer1"; To = "radar1"; Type = "Jamming" }
                    )
                }
            }
        }
        
        Save-CEWData
    }
}

function Save-CEWData {
    $data = @{
        Users = $Global:CEW.Users
        Scenarios = $Global:CEW.Scenarios
        AuditLogs = $Global:CEW.AuditLogs
    }
    
    $data | ConvertTo-Json -Depth 10 | Out-File -FilePath $Global:CEW.DataFile -Encoding UTF8
    Write-Verbose "Data saved to $($Global:CEW.DataFile)"
}

function Add-AuditLog {
    param(
        [string]$UserId,
        [string]$Action,
        [string]$Details,
        [string]$IpAddress = "127.0.0.1"
    )
    
    $Global:CEW.AuditLogs += @{
        Timestamp = Get-Date
        UserId = $UserId
        Action = $Action
        Details = $Details
        IpAddress = $IpAddress
    }
    
    # Keep only last 1000 log entries
    if ($Global:CEW.AuditLogs.Count -gt 1000) {
        $Global:CEW.AuditLogs = $Global:CEW.AuditLogs[-1000..-1]
    }
}

# ============================================================================
# AUTHENTICATION & SESSION MANAGEMENT
# ============================================================================

function New-SessionId {
    [System.Guid]::NewGuid().ToString()
}

function New-CEWSession {
    param(
        [string]$Username,
        [string]$IpAddress = "127.0.0.1"
    )
    
    $sessionId = New-SessionId
    $user = $Global:CEW.Users[$Username]
    
    $Global:CEW.Sessions[$sessionId] = @{
        SessionId = $sessionId
        Username = $Username
        Role = $user.Role
        CreatedAt = Get-Date
        LastActivity = Get-Date
        IpAddress = $IpAddress
    }
    
    $Global:CEW.Users[$Username].LastLogin = Get-Date
    Add-AuditLog -UserId $Username -Action "Login" -Details "User logged in" -IpAddress $IpAddress
    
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
    
    # Update last activity
    $session.LastActivity = Get-Date
    return $session
}

function Remove-CEWSession {
    param([string]$SessionId)
    
    if ($SessionId -and $Global:CEW.Sessions.ContainsKey($SessionId)) {
        $session = $Global:CEW.Sessions[$SessionId]
        Add-AuditLog -UserId $session.Username -Action "Logout" -Details "User logged out"
        $Global:CEW.Sessions.Remove($SessionId)
    }
}

# ============================================================================
# HTML TEMPLATES
# ============================================================================

function Get-BaseTemplate {
    param(
        [string]$Title = "CEW Platform",
        [string]$Content = "",
        [hashtable]$User = $null
    )
    
    $navBar = ""
    if ($User) {
        $roleBadge = switch ($User.Role) {
            "Admin" { '<span class="badge admin">Admin</span>' }
            "Instructor" { '<span class="badge instructor">Instructor</span>' }
            "Trainee" { '<span class="badge trainee">Trainee</span>' }
        }
        
        $adminLink = if ($User.Role -eq "Admin") { '<a href="/users">Users</a>' } else { '' }
        
        $navBar = @"
<nav class="navbar">
    <div class="nav-brand">⚡ CEW Training Platform</div>
    <div class="nav-links">
        <a href="/dashboard">Dashboard</a>
        <a href="/scenarios">Scenarios</a>
        $adminLink
    </div>
    <div class="nav-user">
        <span>$($User.Username) $roleBadge</span>
        <a href="/logout" class="btn">Logout</a>
    </div>
</nav>
"@
    }

    return @"
<!DOCTYPE html>
<html>
<head>
    <title>$Title</title>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif; background: #f5f5f5; }
        .navbar { background: #1a1a1a; color: white; padding: 1rem; display: flex; justify-content: space-between; align-items: center; }
        .nav-brand { font-size: 1.2rem; font-weight: bold; }
        .nav-links a { color: #ccc; text-decoration: none; margin: 0 1rem; }
        .nav-links a:hover { color: white; }
        .nav-user { display: flex; align-items: center; gap: 1rem; }
        .container { max-width: 1200px; margin: 2rem auto; padding: 0 1rem; }
        .card { background: white; padding: 2rem; border-radius: 8px; box-shadow: 0 2px 4px rgba(0,0,0,0.1); margin-bottom: 1rem; }
        .btn { padding: 0.5rem 1rem; background: #007bff; color: white; border: none; border-radius: 4px; cursor: pointer; text-decoration: none; display: inline-block; }
        .btn:hover { background: #0056b3; }
        .btn-danger { background: #dc3545; }
        .btn-success { background: #28a745; }
        .btn-warning { background: #ffc107; color: #212529; }
        .form-group { margin-bottom: 1rem; }
        .form-group label { display: block; margin-bottom: 0.5rem; font-weight: bold; }
        .form-group input, .form-group textarea, .form-group select { width: 100%; padding: 0.5rem; border: 1px solid #ddd; border-radius: 4px; }
        .table { width: 100%; border-collapse: collapse; }
        .table th, .table td { padding: 0.75rem; text-align: left; border-bottom: 1px solid #ddd; }
        .table th { background: #f8f9fa; font-weight: bold; }
        .badge { padding: 0.25rem 0.5rem; border-radius: 12px; font-size: 0.75rem; font-weight: bold; }
        .badge.admin { background: #fff3cd; color: #856404; }
        .badge.instructor { background: #d1ecf1; color: #0c5460; }
        .badge.trainee { background: #d4edda; color: #155724; }
        .status-active { color: #28a745; }
        .status-draft { color: #6c757d; }
        .status-archived { color: #dc3545; }
        .stats-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 1rem; margin-bottom: 2rem; }
        .stat-card { background: white; padding: 1.5rem; border-radius: 8px; box-shadow: 0 2px 4px rgba(0,0,0,0.1); text-align: center; }
        .stat-value { font-size: 2rem; font-weight: bold; color: #007bff; }
        .stat-label { color: #6c757d; margin-top: 0.5rem; }
        .login-container { display: flex; justify-content: center; align-items: center; min-height: 100vh; background: linear-gradient(135deg, #667eea 0%, #764ba2 100%); }
        .login-box { background: white; padding: 2rem; border-radius: 8px; box-shadow: 0 4px 8px rgba(0,0,0,0.2); width: 100%; max-width: 400px; }
        .login-header { text-align: center; margin-bottom: 2rem; }
        .error { color: #dc3545; margin-bottom: 1rem; }
        .success { color: #28a745; margin-bottom: 1rem; }
        .topology-canvas { border: 1px solid #ddd; background: white; cursor: crosshair; }
    </style>
</head>
<body>
    $navBar
    <div class="container">
        $Content
    </div>
</body>
</html>
"@
}

function Get-LoginPage {
    param([string]$Error = "")
    
    $errorHtml = if ($Error) { "<div class='error'>$Error</div>" } else { "" }
    
    $content = @"
<div class="login-container">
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
            <button type="submit" class="btn" style="width: 100%;">Login</button>
        </form>
        <div style="margin-top: 2rem; font-size: 0.9rem; color: #666;">
            <strong>Default Accounts:</strong><br>
            admin / admin123<br>
            instructor / instructor123<br>
            trainee / trainee123
        </div>
    </div>
</div>
"@
    
    return Get-BaseTemplate -Title "Login - CEW Platform" -Content $content
}

function Get-DashboardPage {
    param([hashtable]$User)
    
    $userCount = $Global:CEW.Users.Count
    $scenarioCount = $Global:CEW.Scenarios.Count
    $activeScenarios = ($Global:CEW.Scenarios.Values | Where-Object { $_.Status -eq "Active" }).Count
    $sessionCount = $Global:CEW.Sessions.Count
    
    $recentLogs = $Global:CEW.AuditLogs | Sort-Object Timestamp -Descending | Select-Object -First 10
    $logsHtml = ""
    foreach ($log in $recentLogs) {
        $timestamp = $log.Timestamp.ToString("yyyy-MM-dd HH:mm")
        $logsHtml += "<tr><td>$($log.Action)</td><td>$($log.Details)</td><td>$($log.UserId)</td><td>$timestamp</td></tr>"
    }
    
    $content = @"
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
        <tbody>
            $logsHtml
        </tbody>
    </table>
</div>

<div class="card">
    <h2>Quick Actions</h2>
    <a href="/scenarios" class="btn">Manage Scenarios</a>
    $(if ($User.Role -eq "Admin") { '<a href="/users" class="btn">Manage Users</a>' })
</div>
"@
    
    return Get-BaseTemplate -Title "Dashboard - CEW Platform" -Content $content -User $User
}

function Get-ScenariosPage {
    param([hashtable]$User)
    
    $scenariosHtml = ""
    foreach ($scenario in $Global:CEW.Scenarios.Values) {
        $statusClass = switch ($scenario.Status.ToLower()) {
            "active" { "status-active" }
            "draft" { "status-draft" }
            "archived" { "status-archived" }
        }
        
        $createdDate = $scenario.CreatedAt.ToString("yyyy-MM-dd")
        $actions = ""
        
        if ($User.Role -in @("Admin", "Instructor")) {
            $actions = @"
<a href="/scenarios/$($scenario.Id)/edit" class="btn">Edit</a>
<a href="/scenarios/$($scenario.Id)/launch" class="btn btn-success">Launch</a>
"@
        }
        
        $scenariosHtml += @"
<tr>
    <td><strong>$($scenario.Name)</strong></td>
    <td>$($scenario.Description)</td>
    <td><span class="$statusClass">$($scenario.Status)</span></td>
    <td>$createdDate</td>
    <td>$actions</td>
</tr>
"@
    }
    
    $createButton = if ($User.Role -in @("Admin", "Instructor")) {
        '<a href="/scenarios/new" class="btn">Create New Scenario</a>'
    } else { '' }
    
    $content = @"
<h1>Training Scenarios</h1>
$createButton

<div class="card">
    <table class="table">
        <thead>
            <tr><th>Name</th><th>Description</th><th>Status</th><th>Created</th><th>Actions</th></tr>
        </thead>
        <tbody>
            $scenariosHtml
        </tbody>
    </table>
</div>
"@
    
    return Get-BaseTemplate -Title "Scenarios - CEW Platform" -Content $content -User $User
}

# ============================================================================
# HTTP REQUEST HANDLING
# ============================================================================

function Parse-HttpRequest {
    param([string]$RequestText)
    
    $lines = $RequestText -split "`r`n"
    $firstLine = $lines[0] -split " "
    
    $request = @{
        Method = $firstLine[0]
        Path = $firstLine[1]
        Headers = @{}
        Body = ""
    }
    
    # Parse headers
    $bodyStart = $false
    $bodyLines = @()
    
    for ($i = 1; $i -lt $lines.Length; $i++) {
        $line = $lines[$i]
        
        if ($bodyStart) {
            $bodyLines += $line
        } elseif ($line -eq "") {
            $bodyStart = $true
        } else {
            $parts = $line -split ": ", 2
            if ($parts.Length -eq 2) {
                $request.Headers[$parts[0]] = $parts[1]
            }
        }
    }
    
    $request.Body = $bodyLines -join "`r`n"
    
    # Parse query parameters and form data
    if ($request.Path -contains "?") {
        $pathParts = $request.Path -split "\?", 2
        $request.Path = $pathParts[0]
        $request.Query = Parse-QueryString $pathParts[1]
    } else {
        $request.Query = @{}
    }
    
    if ($request.Method -eq "POST" -and $request.Body) {
        $request.Form = Parse-QueryString $request.Body
    } else {
        $request.Form = @{}
    }
    
    return $request
}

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

function Send-HttpResponse {
    param(
        [System.Net.HttpListenerResponse]$Response,
        [string]$Content,
        [string]$ContentType = "text/html; charset=utf-8",
        [int]$StatusCode = 200,
        [hashtable]$Headers = @{},
        [hashtable]$Cookies = @{}
    )
    
    try {
        $Response.StatusCode = $StatusCode
        $Response.ContentType = $ContentType
        
        # Add custom headers
        foreach ($header in $Headers.GetEnumerator()) {
            $Response.AddHeader($header.Key, $header.Value)
        }
        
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
    
    Send-HttpResponse -Response $Response -Content "" -StatusCode 302 -Headers @{ "Location" = $Location }
}

# ============================================================================
# ROUTE HANDLERS
# ============================================================================

function Handle-Request {
    param(
        [System.Net.HttpListenerContext]$Context
    )
    
    try {
        $request = $Context.Request
        $response = $Context.Response
        $path = $request.Url.AbsolutePath
        $method = $request.HttpMethod
        
        Write-Verbose "[$method] $path"
        
        # Get session if exists
        $sessionId = $request.Cookies["SessionId"]?.Value
        $session = if ($sessionId) { Get-CEWSession -SessionId $sessionId } else { $null }
        $user = if ($session) { $Global:CEW.Users[$session.Username] } else { $null }
        
        # Route handling
        switch -Regex ($path) {
            "^/$" {
                if ($user) {
                    Send-Redirect -Response $response -Location "/dashboard"
                } else {
                    Send-Redirect -Response $response -Location "/login"
                }
            }
            
            "^/login$" {
                if ($method -eq "GET") {
                    $html = Get-LoginPage
                    Send-HttpResponse -Response $response -Content $html
                } elseif ($method -eq "POST") {
                    Handle-Login -Response $response -Request $request
                }
            }
            
            "^/logout$" {
                if ($sessionId) {
                    Remove-CEWSession -SessionId $sessionId
                }
                Send-Redirect -Response $response -Location "/login"
            }
            
            "^/dashboard$" {
                if (-not $user) {
                    Send-Redirect -Response $response -Location "/login"
                    return
                }
                
                $html = Get-DashboardPage -User $user
                Send-HttpResponse -Response $response -Content $html
            }
            
            "^/scenarios$" {
                if (-not $user) {
                    Send-Redirect -Response $response -Location "/login"
                    return
                }
                
                $html = Get-ScenariosPage -User $user
                Send-HttpResponse -Response $response -Content $html
            }
            
            "^/api/stats$" {
                if (-not $user) {
                    Send-HttpResponse -Response $response -Content '{"error":"Unauthorized"}' -ContentType "application/json" -StatusCode 401
                    return
                }
                
                $stats = @{
                    users = $Global:CEW.Users.Count
                    scenarios = $Global:CEW.Scenarios.Count
                    sessions = $Global:CEW.Sessions.Count
                    uptime = ((Get-Date) - $Global:CEW.StartTime).ToString("hh\:mm\:ss")
                } | ConvertTo-Json
                
                Send-HttpResponse -Response $response -Content $stats -ContentType "application/json"
            }
            
            default {
                Send-HttpResponse -Response $response -Content "<h1>404 - Page Not Found</h1>" -StatusCode 404
            }
        }
    }
    catch {
        Write-Error "Error handling request: $_"
        try {
            Send-HttpResponse -Response $Context.Response -Content "<h1>500 - Internal Server Error</h1>" -StatusCode 500
        } catch {
            # Response may already be closed
        }
    }
}

function Handle-Login {
    param(
        [System.Net.HttpListenerResponse]$Response,
        [System.Net.HttpListenerRequest]$Request
    )
    
    # Parse form data
    $reader = New-Object System.IO.StreamReader($Request.InputStream)
    $body = $reader.ReadToEnd()
    $reader.Close()
    
    $formData = Parse-QueryString -QueryString $body
    $username = $formData["username"]
    $password = $formData["password"]
    
    if (-not $username -or -not $password) {
        $html = Get-LoginPage -Error "Please enter both username and password"
        Send-HttpResponse -Response $Response -Content $html
        return
    }
    
    $user = $Global:CEW.Users[$username]
    if (-not $user -or $user.Password -ne $password -or -not $user.IsActive) {
        $html = Get-LoginPage -Error "Invalid username or password"
        Send-HttpResponse -Response $Response -Content $html
        return
    }
    
    # Create session
    $sessionId = New-CEWSession -Username $username -IpAddress $Request.RemoteEndPoint.Address
    
    # Redirect to dashboard with session cookie
    Send-HttpResponse -Response $Response -Content "" -StatusCode 302 -Headers @{ "Location" = "/dashboard" } -Cookies @{ "SessionId" = $sessionId }
}

# ============================================================================
# MAIN SERVER FUNCTION
# ============================================================================

function Start-CEWServer {
    # Load System.Web for URL decoding
    Add-Type -AssemblyName System.Web
    
    # Initialize data
    Initialize-CEWData
    
    # Create HTTP listener
    $listener = New-Object System.Net.HttpListener
    $listener.Prefixes.Add("$($Global:CEW.BaseUrl)/")
    
    try {
        $listener.Start()
        
        Write-Host "🚀 CEW Training Platform started!" -ForegroundColor Green
        Write-Host "📍 URL: $($Global:CEW.BaseUrl)" -ForegroundColor Cyan
        Write-Host "👥 Default accounts:" -ForegroundColor Yellow
        Write-Host "   admin / admin123" -ForegroundColor White
        Write-Host "   instructor / instructor123" -ForegroundColor White
        Write-Host "   trainee / trainee123" -ForegroundColor White
        Write-Host ""
        Write-Host "🛑 Press Ctrl+C to stop the server" -ForegroundColor Red
        Write-Host ""
        
        if ($OpenBrowser) {
            Start-Process $Global:CEW.BaseUrl
        }
        
        # Main server loop
        while ($listener.IsListening) {
            try {
                # Get request (with timeout to allow Ctrl+C)
                $contextTask = $listener.GetContextAsync()
                
                while (-not $contextTask.IsCompleted) {
                    Start-Sleep -Milliseconds 100
                    
                    # Check for Ctrl+C
                    if ([Console]::KeyAvailable) {
                        $key = [Console]::ReadKey($true)
                        if ($key.Key -eq 'C' -and $key.Modifiers -eq 'Control') {
                            throw "User interrupted"
                        }
                    }
                }
                
                $context = $contextTask.Result
                
                # Handle request in background
                $null = Start-Job -ScriptBlock {
                    param($Context, $CEWGlobal)
                    $Global:CEW = $CEWGlobal
                    . $using:PSCommandPath
                    Handle-Request -Context $Context
                } -ArgumentList $context, $Global:CEW
                
            } catch [System.Net.HttpListenerException] {
                if ($_.Exception.ErrorCode -eq 995) {
                    # Operation was aborted - normal when stopping
                    break
                }
                Write-Error "HTTP Listener error: $($_.Exception.Message)"
            } catch {
                if ($_.Exception.Message -eq "User interrupted") {
                    break
                }
                Write-Error "Server error: $($_.Exception.Message)"
            }
        }
    }
    finally {
        Write-Host "🛑 Shutting down server..." -ForegroundColor Yellow
        
        if ($listener.IsListening) {
            $listener.Stop()
        }
        $listener.Close()
        
        # Save data before exit
        Save-CEWData
        
        # Clean up background jobs
        Get-Job | Where-Object { $_.State -eq 'Running' } | Stop-Job
        Get-Job | Remove-Job -Force
        
        Write-Host "✅ Server stopped" -ForegroundColor Green
    }
}

# ============================================================================
# SCRIPT ENTRY POINT
# ============================================================================

if ($MyInvocation.InvocationName -eq $MyInvocation.MyCommand.Name) {
    # Script is being run directly, start the server
    Start-CEWServer
}