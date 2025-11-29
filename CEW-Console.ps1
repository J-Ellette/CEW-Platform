# CEW Training Platform - 100% PowerShell Console Application
# No web browser required - runs entirely in PowerShell terminal

param(
    [switch]$Verbose,
    [switch]$NoColor
)

# ============================================================================
# CONFIGURATION & GLOBALS
# ============================================================================

$Global:CEW = @{
    DataFile = "cew-console-data.json"
    CurrentUser = $null
    Users = @{}
    Scenarios = @{}
    AuditLogs = @()
    StartTime = Get-Date
    Version = "1.0.0"
    Running = $true
}

# Console colors (can be disabled with -NoColor)
$Global:Colors = @{
    Header = if ($NoColor) { "White" } else { "Cyan" }
    Success = if ($NoColor) { "White" } else { "Green" }
    Warning = if ($NoColor) { "White" } else { "Yellow" }
    Error = if ($NoColor) { "White" } else { "Red" }
    Info = if ($NoColor) { "White" } else { "Blue" }
    Accent = if ($NoColor) { "White" } else { "Magenta" }
    Menu = if ($NoColor) { "Gray" } else { "DarkGray" }
}

# ============================================================================
# CONSOLE UI UTILITIES
# ============================================================================

function Write-CEWHeader {
    param([string]$Title = "CEW Training Platform")
    
    Clear-Host
    Write-Host ""
    Write-Host "═══════════════════════════════════════════════════════════════════════" -ForegroundColor $Global:Colors.Header
    Write-Host "⚡ $Title" -ForegroundColor $Global:Colors.Header
    Write-Host "═══════════════════════════════════════════════════════════════════════" -ForegroundColor $Global:Colors.Header
    
    if ($Global:CEW.CurrentUser) {
        $user = $Global:CEW.CurrentUser
        Write-Host "Logged in as: $($user.Username) ($($user.Role))" -ForegroundColor $Global:Colors.Info
        Write-Host "Session started: $($Global:CEW.StartTime.ToString('yyyy-MM-dd HH:mm:ss'))" -ForegroundColor $Global:Colors.Menu
    }
    
    Write-Host ""
}

function Write-CEWBox {
    param(
        [string]$Title,
        [string[]]$Content,
        [string]$Color = $Global:Colors.Info
    )
    
    $maxWidth = 80
    $titlePadding = [Math]::Max(0, ($maxWidth - $Title.Length - 4) / 2)
    
    Write-Host "┌$('─' * ($maxWidth - 2))┐" -ForegroundColor $Color
    Write-Host "│$(' ' * [Math]::Floor($titlePadding))$Title$(' ' * [Math]::Ceiling($titlePadding))│" -ForegroundColor $Color
    Write-Host "├$('─' * ($maxWidth - 2))┤" -ForegroundColor $Color
    
    foreach ($line in $Content) {
        $padding = $maxWidth - $line.Length - 4
        Write-Host "│ $line$(' ' * $padding) │" -ForegroundColor $Color
    }
    
    Write-Host "└$('─' * ($maxWidth - 2))┘" -ForegroundColor $Color
    Write-Host ""
}

function Write-CEWMenu {
    param([hashtable]$MenuItems, [string]$Prompt = "Select an option")
    
    Write-Host $Prompt -ForegroundColor $Global:Colors.Accent
    Write-Host ""
    
    foreach ($item in $MenuItems.GetEnumerator()) {
        Write-Host "  [$($item.Key)] $($item.Value)" -ForegroundColor $Global:Colors.Menu
    }
    
    Write-Host ""
    Write-Host -NoNewline "Choice: " -ForegroundColor $Global:Colors.Info
}

function Read-CEWChoice {
    param([string[]]$ValidChoices)
    
    do {
        $choice = Read-Host
        if ($choice -in $ValidChoices) {
            return $choice
        }
        Write-Host "Invalid choice. Please try again." -ForegroundColor $Global:Colors.Error
        Write-Host -NoNewline "Choice: " -ForegroundColor $Global:Colors.Info
    } while ($true)
}

function Show-CEWTable {
    param(
        [string]$Title,
        [string[]]$Headers,
        [object[]]$Data,
        [string]$Color = $Global:Colors.Info
    )
    
    Write-Host $Title -ForegroundColor $Global:Colors.Accent
    Write-Host ("═" * $Title.Length) -ForegroundColor $Global:Colors.Accent
    Write-Host ""
    
    if ($Data.Count -eq 0) {
        Write-Host "No data available." -ForegroundColor $Global:Colors.Menu
        return
    }
    
    # Calculate column widths
    $columnWidths = @()
    for ($i = 0; $i -lt $Headers.Count; $i++) {
        $maxWidth = $Headers[$i].Length
        foreach ($row in $Data) {
            $cellValue = if ($row[$i]) { $row[$i].ToString() } else { "" }
            if ($cellValue.Length -gt $maxWidth) {
                $maxWidth = $cellValue.Length
            }
        }
        $columnWidths += $maxWidth + 2
    }
    
    # Print headers
    for ($i = 0; $i -lt $Headers.Count; $i++) {
        Write-Host -NoNewline ($Headers[$i].PadRight($columnWidths[$i])) -ForegroundColor $Color
    }
    Write-Host ""
    
    # Print separator
    for ($i = 0; $i -lt $Headers.Count; $i++) {
        Write-Host -NoNewline ("─" * $columnWidths[$i]) -ForegroundColor $Color
    }
    Write-Host ""
    
    # Print data rows
    foreach ($row in $Data) {
        for ($i = 0; $i -lt $Headers.Count; $i++) {
            $cellValue = if ($row[$i]) { $row[$i].ToString() } else { "" }
            Write-Host -NoNewline ($cellValue.PadRight($columnWidths[$i])) -ForegroundColor $Global:Colors.Menu
        }
        Write-Host ""
    }
    Write-Host ""
}

function Show-CEWProgress {
    param(
        [string]$Activity,
        [int]$PercentComplete = 0,
        [string]$Status = ""
    )
    
    $width = 50
    $completed = [Math]::Floor($width * $PercentComplete / 100)
    $remaining = $width - $completed
    
    Write-Host -NoNewline "$Activity " -ForegroundColor $Global:Colors.Info
    Write-Host -NoNewline "[" -ForegroundColor $Global:Colors.Menu
    Write-Host -NoNewline ("█" * $completed) -ForegroundColor $Global:Colors.Success
    Write-Host -NoNewline ("░" * $remaining) -ForegroundColor $Global:Colors.Menu
    Write-Host -NoNewline "]" -ForegroundColor $Global:Colors.Menu
    Write-Host " $PercentComplete% $Status" -ForegroundColor $Global:Colors.Info
}

# ============================================================================
# DATA MANAGEMENT
# ============================================================================

function Initialize-CEWData {
    Write-Host "Initializing CEW Platform data..." -ForegroundColor $Global:Colors.Info
    
    if (Test-Path $Global:CEW.DataFile) {
        try {
            $data = Get-Content $Global:CEW.DataFile | ConvertFrom-Json
            $Global:CEW.Users = @{}
            $data.Users.PSObject.Properties | ForEach-Object {
                $Global:CEW.Users[$_.Name] = $_.Value
            }
            $Global:CEW.Scenarios = @{}
            $data.Scenarios.PSObject.Properties | ForEach-Object {
                $Global:CEW.Scenarios[$_.Name] = $_.Value
            }
            $Global:CEW.AuditLogs = $data.AuditLogs
            Write-Host "✓ Data loaded from file" -ForegroundColor $Global:Colors.Success
        }
        catch {
            Write-Host "⚠ Error loading data file, using defaults" -ForegroundColor $Global:Colors.Warning
            Initialize-DefaultData
        }
    } else {
        Initialize-DefaultData
    }
}

function Initialize-DefaultData {
    # Create default users
    $Global:CEW.Users = @{
        "admin" = @{
            Username = "admin"
            Password = "admin123"
            FullName = "System Administrator"
            Role = "Admin"
            Email = "admin@cew.local"
            CreatedAt = (Get-Date).ToString()
            LastLogin = $null
            IsActive = $true
        }
        "instructor" = @{
            Username = "instructor"
            Password = "instructor123"
            FullName = "Training Instructor"
            Role = "Instructor"
            Email = "instructor@cew.local"
            CreatedAt = (Get-Date).ToString()
            LastLogin = $null
            IsActive = $true
        }
        "trainee" = @{
            Username = "trainee"
            Password = "trainee123"
            FullName = "Training Participant"
            Role = "Trainee"
            Email = "trainee@cew.local"
            CreatedAt = (Get-Date).ToString()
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
            CreatedAt = (Get-Date).ToString()
            Difficulty = "Beginner"
            Duration = "30 minutes"
            Objectives = @(
                "Understand radar detection principles"
                "Learn basic jamming techniques"
                "Identify EW countermeasures"
            )
        }
        "advanced-cyber" = @{
            Id = "advanced-cyber"
            Name = "Advanced Cyber Operations"
            Description = "Complex cyber warfare scenarios and defense strategies"
            Status = "Draft"
            CreatedBy = "instructor"
            CreatedAt = (Get-Date).ToString()
            Difficulty = "Advanced"
            Duration = "2 hours"
            Objectives = @(
                "Advanced network penetration"
                "Multi-vector attack coordination"
                "Incident response procedures"
            )
        }
        "joint-operations" = @{
            Id = "joint-operations"
            Name = "Joint EW/Cyber Operations"
            Description = "Integrated electronic warfare and cyber operations"
            Status = "Active"
            CreatedBy = "admin"
            CreatedAt = (Get-Date).ToString()
            Difficulty = "Expert"
            Duration = "4 hours"
            Objectives = @(
                "Coordinate EW and cyber effects"
                "Multi-domain battle management"
                "Real-time threat assessment"
            )
        }
    }
    
    Write-Host "✓ Default data initialized" -ForegroundColor $Global:Colors.Success
    Save-CEWData
}

function Save-CEWData {
    try {
        $data = @{
            Users = $Global:CEW.Users
            Scenarios = $Global:CEW.Scenarios
            AuditLogs = $Global:CEW.AuditLogs
        }
        $data | ConvertTo-Json -Depth 10 | Out-File -FilePath $Global:CEW.DataFile -Encoding UTF8
        if ($Verbose) {
            Write-Host "✓ Data saved" -ForegroundColor $Global:Colors.Success
        }
    }
    catch {
        Write-Host "⚠ Error saving data: $($_.Exception.Message)" -ForegroundColor $Global:Colors.Warning
    }
}

function Add-AuditLog {
    param(
        [string]$UserId,
        [string]$Action,
        [string]$Details
    )
    
    $Global:CEW.AuditLogs += @{
        Timestamp = (Get-Date).ToString()
        UserId = $UserId
        Action = $Action
        Details = $Details
    }
    
    # Keep only last 100 entries
    if ($Global:CEW.AuditLogs.Count -gt 100) {
        $Global:CEW.AuditLogs = $Global:CEW.AuditLogs[-100..-1]
    }
}

# ============================================================================
# AUTHENTICATION
# ============================================================================

function Show-LoginScreen {
    do {
        Write-CEWHeader "Login Required"
        
        Write-Host "Please enter your credentials:" -ForegroundColor $Global:Colors.Info
        Write-Host ""
        
        Write-Host -NoNewline "Username: " -ForegroundColor $Global:Colors.Accent
        $username = Read-Host
        
        if (-not $username) {
            Write-Host "Username cannot be empty." -ForegroundColor $Global:Colors.Error
            Start-Sleep 2
            continue
        }
        
        Write-Host -NoNewline "Password: " -ForegroundColor $Global:Colors.Accent
        $password = Read-Host -AsSecureString
        $password = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($password))
        
        if (Authenticate-User -Username $username -Password $password) {
            return $true
        } else {
            Write-Host ""
            Write-Host "Invalid credentials. Please try again." -ForegroundColor $Global:Colors.Error
            Write-Host ""
            Write-Host "Default accounts:" -ForegroundColor $Global:Colors.Info
            Write-Host "  admin / admin123 (Administrator)" -ForegroundColor $Global:Colors.Menu
            Write-Host "  instructor / instructor123 (Instructor)" -ForegroundColor $Global:Colors.Menu
            Write-Host "  trainee / trainee123 (Trainee)" -ForegroundColor $Global:Colors.Menu
            Write-Host ""
            Write-Host "Press Enter to try again..." -ForegroundColor $Global:Colors.Menu
            Read-Host | Out-Null
        }
    } while ($true)
}

function Authenticate-User {
    param([string]$Username, [string]$Password)
    
    if ($Global:CEW.Users.ContainsKey($Username)) {
        $user = $Global:CEW.Users[$Username]
        if ($user.Password -eq $Password -and $user.IsActive) {
            $Global:CEW.CurrentUser = $user
            $user.LastLogin = (Get-Date).ToString()
            Add-AuditLog -UserId $Username -Action "Login" -Details "Console login successful"
            Save-CEWData
            return $true
        }
    }
    
    Add-AuditLog -UserId $Username -Action "Login Failed" -Details "Invalid credentials"
    return $false
}

function Show-Logout {
    if ($Global:CEW.CurrentUser) {
        Add-AuditLog -UserId $Global:CEW.CurrentUser.Username -Action "Logout" -Details "Console logout"
        Write-Host "Goodbye, $($Global:CEW.CurrentUser.FullName)!" -ForegroundColor $Global:Colors.Success
        $Global:CEW.CurrentUser = $null
        Save-CEWData
    }
}

# ============================================================================
# MAIN MENU SYSTEM
# ============================================================================

function Show-MainMenu {
    Write-CEWHeader "Main Dashboard"
    
    # Show statistics
    $userCount = $Global:CEW.Users.Count
    $scenarioCount = $Global:CEW.Scenarios.Count
    $activeScenarios = ($Global:CEW.Scenarios.Values | Where-Object { $_.Status -eq "Active" }).Count
    
    Write-CEWBox "System Statistics" @(
        "Total Users: $userCount"
        "Total Scenarios: $scenarioCount"
        "Active Scenarios: $activeScenarios"
        "Uptime: $((Get-Date) - $Global:CEW.StartTime | Format-Duration)"
    )
    
    # Build menu based on user role
    $menu = [ordered]@{
        "1" = "View Scenarios"
        "2" = "Launch Training Session"
    }
    
    if ($Global:CEW.CurrentUser.Role -in @("Admin", "Instructor")) {
        $menu["3"] = "Manage Scenarios"
        $menu["4"] = "View Reports & Analytics"
    }
    
    if ($Global:CEW.CurrentUser.Role -eq "Admin") {
        $menu["5"] = "User Management"
        $menu["6"] = "System Administration"
    }
    
    $menu["A"] = "View Audit Logs"
    $menu["S"] = "Settings"
    $menu["Q"] = "Logout"
    
    Write-CEWMenu $menu
    
    $choice = Read-CEWChoice ($menu.Keys)
    
    switch ($choice) {
        "1" { Show-ScenariosMenu }
        "2" { Show-TrainingSession }
        "3" { Show-ManageScenarios }
        "4" { Show-Reports }
        "5" { Show-UserManagement }
        "6" { Show-SystemAdmin }
        "A" { Show-AuditLogs }
        "S" { Show-Settings }
        "Q" { 
            Show-Logout
            $Global:CEW.Running = $false
        }
    }
}

# ============================================================================
# SCENARIO MANAGEMENT
# ============================================================================

function Show-ScenariosMenu {
    Write-CEWHeader "Training Scenarios"
    
    $scenarios = $Global:CEW.Scenarios.Values | Sort-Object Name
    
    if ($scenarios.Count -eq 0) {
        Write-Host "No scenarios available." -ForegroundColor $Global:Colors.Warning
        Write-Host "Press Enter to continue..." -ForegroundColor $Global:Colors.Menu
        Read-Host | Out-Null
        return
    }
    
    # Create table data
    $tableData = @()
    $scenarios | ForEach-Object {
        $tableData += @(
            $_.Name,
            $_.Description,
            $_.Status,
            $_.Difficulty,
            $_.Duration
        )
    }
    
    Show-CEWTable "Available Training Scenarios" @("Name", "Description", "Status", "Difficulty", "Duration") $tableData
    
    # Show scenario menu
    $menu = [ordered]@{}
    for ($i = 0; $i -lt $scenarios.Count; $i++) {
        $menu[($i + 1).ToString()] = "View Details: $($scenarios[$i].Name)"
    }
    $menu["B"] = "Back to Main Menu"
    
    Write-CEWMenu $menu "Select a scenario to view details"
    
    $choice = Read-CEWChoice ($menu.Keys)
    
    if ($choice -eq "B") {
        return
    } else {
        $selectedScenario = $scenarios[$choice - 1]
        Show-ScenarioDetails $selectedScenario
    }
}

function Show-ScenarioDetails {
    param($Scenario)
    
    Write-CEWHeader "Scenario Details: $($Scenario.Name)"
    
    Write-CEWBox "General Information" @(
        "Name: $($Scenario.Name)"
        "Description: $($Scenario.Description)"
        "Status: $($Scenario.Status)"
        "Difficulty: $($Scenario.Difficulty)"
        "Duration: $($Scenario.Duration)"
        "Created By: $($Scenario.CreatedBy)"
        "Created: $([DateTime]::Parse($Scenario.CreatedAt).ToString('yyyy-MM-dd HH:mm'))"
    )
    
    if ($Scenario.Objectives) {
        Write-Host "Learning Objectives:" -ForegroundColor $Global:Colors.Accent
        foreach ($objective in $Scenario.Objectives) {
            Write-Host "  • $objective" -ForegroundColor $Global:Colors.Menu
        }
        Write-Host ""
    }
    
    $menu = [ordered]@{
        "1" = "Launch This Scenario"
        "B" = "Back to Scenarios"
    }
    
    Write-CEWMenu $menu
    
    $choice = Read-CEWChoice ($menu.Keys)
    
    switch ($choice) {
        "1" { 
            Start-TrainingSession $Scenario
        }
        "B" { 
            Show-ScenariosMenu 
        }
    }
}

# ============================================================================
# TRAINING SESSION SIMULATION
# ============================================================================

function Show-TrainingSession {
    Write-CEWHeader "Launch Training Session"
    
    $activeScenarios = $Global:CEW.Scenarios.Values | Where-Object { $_.Status -eq "Active" }
    
    if ($activeScenarios.Count -eq 0) {
        Write-Host "No active scenarios available for training." -ForegroundColor $Global:Colors.Warning
        Write-Host "Press Enter to continue..." -ForegroundColor $Global:Colors.Menu
        Read-Host | Out-Null
        return
    }
    
    Write-Host "Select a scenario to launch:" -ForegroundColor $Global:Colors.Info
    Write-Host ""
    
    $menu = [ordered]@{}
    $scenarios = @($activeScenarios)
    for ($i = 0; $i -lt $scenarios.Count; $i++) {
        $menu[($i + 1).ToString()] = "$($scenarios[$i].Name) [$($scenarios[$i].Difficulty)]"
    }
    $menu["B"] = "Back to Main Menu"
    
    Write-CEWMenu $menu
    
    $choice = Read-CEWChoice ($menu.Keys)
    
    if ($choice -eq "B") {
        return
    } else {
        $selectedScenario = $scenarios[$choice - 1]
        Start-TrainingSession $selectedScenario
    }
}

function Start-TrainingSession {
    param($Scenario)
    
    Write-CEWHeader "Training Session: $($Scenario.Name)"
    
    Write-Host "Initializing training environment..." -ForegroundColor $Global:Colors.Info
    Write-Host ""
    
    # Simulate session initialization
    Show-CEWProgress "Loading scenario data" 25 "Parsing configuration..."
    Start-Sleep 1
    Show-CEWProgress "Setting up virtual environment" 50 "Configuring networks..."
    Start-Sleep 1
    Show-CEWProgress "Initializing systems" 75 "Starting services..."
    Start-Sleep 1
    Show-CEWProgress "Training environment ready" 100 "Complete!"
    
    Write-Host ""
    Write-Host "✓ Training session started successfully!" -ForegroundColor $Global:Colors.Success
    Write-Host ""
    
    Add-AuditLog -UserId $Global:CEW.CurrentUser.Username -Action "Training Started" -Details "Scenario: $($Scenario.Name)"
    
    # Simulate training session
    Run-TrainingSimulation $Scenario
}

function Run-TrainingSimulation {
    param($Scenario)
    
    Write-CEWBox "Training Session Active" @(
        "Scenario: $($Scenario.Name)"
        "Difficulty: $($Scenario.Difficulty)"
        "Expected Duration: $($Scenario.Duration)"
        ""
        "Use the following commands during training:"
        "  [S] Show scenario status"
        "  [H] Show help and objectives"
        "  [L] View logs"
        "  [P] Pause session"
        "  [E] End session"
    )
    
    $sessionStart = Get-Date
    $events = @(
        "Network scan detected from 192.168.1.100",
        "Radar signal intercepted - frequency 10.5 GHz",
        "Electronic jamming initiated",
        "Countermeasure activated",
        "Target lock acquired",
        "Communication disrupted",
        "System alert: Intrusion attempt blocked"
    )
    
    do {
        Write-Host ""
        Write-Host -NoNewline "Training> " -ForegroundColor $Global:Colors.Accent
        $command = Read-Host
        
        switch ($command.ToUpper()) {
            "S" {
                $elapsed = (Get-Date) - $sessionStart
                Write-Host ""
                Write-Host "Session Status:" -ForegroundColor $Global:Colors.Info
                Write-Host "  Elapsed Time: $($elapsed | Format-Duration)" -ForegroundColor $Global:Colors.Menu
                Write-Host "  Events Processed: $($events.Count)" -ForegroundColor $Global:Colors.Menu
                Write-Host "  Status: Active" -ForegroundColor $Global:Colors.Success
            }
            "H" {
                Write-Host ""
                Write-Host "Learning Objectives:" -ForegroundColor $Global:Colors.Info
                foreach ($obj in $Scenario.Objectives) {
                    Write-Host "  • $obj" -ForegroundColor $Global:Colors.Menu
                }
            }
            "L" {
                Write-Host ""
                Write-Host "Recent Events:" -ForegroundColor $Global:Colors.Info
                $events | Select-Object -Last 5 | ForEach-Object {
                    Write-Host "  $(Get-Date -Format 'HH:mm:ss') - $_" -ForegroundColor $Global:Colors.Menu
                }
            }
            "P" {
                Write-Host ""
                Write-Host "Session paused. Press Enter to resume..." -ForegroundColor $Global:Colors.Warning
                Read-Host | Out-Null
                Write-Host "Session resumed." -ForegroundColor $Global:Colors.Success
            }
            "E" {
                Write-Host ""
                Write-Host "Ending training session..." -ForegroundColor $Global:Colors.Warning
                return
            }
            "" {
                # Simulate random events
                $randomEvent = $events | Get-Random
                Write-Host "  Event: $randomEvent" -ForegroundColor $Global:Colors.Menu
            }
            default {
                Write-Host "Unknown command. Use [H] for help." -ForegroundColor $Global:Colors.Warning
            }
        }
    } while ($true)
    
    # Session ended
    $sessionDuration = (Get-Date) - $sessionStart
    Add-AuditLog -UserId $Global:CEW.CurrentUser.Username -Action "Training Completed" -Details "Scenario: $($Scenario.Name), Duration: $($sessionDuration | Format-Duration)"
    
    Write-Host ""
    Write-Host "✓ Training session completed!" -ForegroundColor $Global:Colors.Success
    Write-Host "Duration: $($sessionDuration | Format-Duration)" -ForegroundColor $Global:Colors.Info
    Write-Host ""
    Write-Host "Press Enter to continue..." -ForegroundColor $Global:Colors.Menu
    Read-Host | Out-Null
}

# ============================================================================
# ADMINISTRATION FUNCTIONS
# ============================================================================

function Show-AuditLogs {
    Write-CEWHeader "Audit Logs"
    
    $recentLogs = $Global:CEW.AuditLogs | Sort-Object { [DateTime]::Parse($_.Timestamp) } -Descending | Select-Object -First 20
    
    if ($recentLogs.Count -eq 0) {
        Write-Host "No audit logs available." -ForegroundColor $Global:Colors.Warning
    } else {
        $tableData = @()
        foreach ($log in $recentLogs) {
            $tableData += @(
                [DateTime]::Parse($log.Timestamp).ToString("MM-dd HH:mm"),
                $log.UserId,
                $log.Action,
                $log.Details
            )
        }
        
        Show-CEWTable "Recent Activity (Last 20 entries)" @("Time", "User", "Action", "Details") $tableData
    }
    
    Write-Host "Press Enter to continue..." -ForegroundColor $Global:Colors.Menu
    Read-Host | Out-Null
}

function Show-Settings {
    Write-CEWHeader "Settings"
    
    Write-Host "Current Configuration:" -ForegroundColor $Global:Colors.Info
    Write-Host ""
    Write-Host "  Data File: $($Global:CEW.DataFile)" -ForegroundColor $Global:Colors.Menu
    Write-Host "  Version: $($Global:CEW.Version)" -ForegroundColor $Global:Colors.Menu
    Write-Host "  Color Mode: $(if ($NoColor) { 'Disabled' } else { 'Enabled' })" -ForegroundColor $Global:Colors.Menu
    Write-Host "  Verbose Logging: $(if ($Verbose) { 'Enabled' } else { 'Disabled' })" -ForegroundColor $Global:Colors.Menu
    Write-Host ""
    
    $menu = [ordered]@{
        "1" = "Export Data"
        "2" = "Import Data"
        "3" = "Reset to Defaults"
        "B" = "Back to Main Menu"
    }
    
    Write-CEWMenu $menu
    
    $choice = Read-CEWChoice ($menu.Keys)
    
    switch ($choice) {
        "1" { Export-CEWData }
        "2" { Import-CEWData }
        "3" { Reset-CEWData }
        "B" { return }
    }
}

# ============================================================================
# UTILITY FUNCTIONS
# ============================================================================

function Format-Duration {
    param([TimeSpan]$TimeSpan)
    
    if ($TimeSpan.TotalDays -ge 1) {
        return "{0}d {1:D2}h {2:D2}m" -f [Math]::Floor($TimeSpan.TotalDays), $TimeSpan.Hours, $TimeSpan.Minutes
    } elseif ($TimeSpan.TotalHours -ge 1) {
        return "{0:D2}h {1:D2}m {2:D2}s" -f $TimeSpan.Hours, $TimeSpan.Minutes, $TimeSpan.Seconds
    } else {
        return "{0:D2}m {1:D2}s" -f $TimeSpan.Minutes, $TimeSpan.Seconds
    }
}

function Export-CEWData {
    $exportPath = "cew-export-$(Get-Date -Format 'yyyyMMdd-HHmmss').json"
    Save-CEWData
    Copy-Item $Global:CEW.DataFile $exportPath
    Write-Host "✓ Data exported to $exportPath" -ForegroundColor $Global:Colors.Success
    Write-Host "Press Enter to continue..." -ForegroundColor $Global:Colors.Menu
    Read-Host | Out-Null
}

function Reset-CEWData {
    Write-Host "⚠ WARNING: This will reset all data to defaults!" -ForegroundColor $Global:Colors.Error
    Write-Host -NoNewline "Type 'RESET' to confirm: " -ForegroundColor $Global:Colors.Warning
    $confirmation = Read-Host
    
    if ($confirmation -eq "RESET") {
        Initialize-DefaultData
        Write-Host "✓ Data reset to defaults" -ForegroundColor $Global:Colors.Success
    } else {
        Write-Host "Operation cancelled" -ForegroundColor $Global:Colors.Info
    }
    
    Write-Host "Press Enter to continue..." -ForegroundColor $Global:Colors.Menu
    Read-Host | Out-Null
}

# ============================================================================
# MAIN APPLICATION LOOP
# ============================================================================

function Start-CEWConsole {
    Write-CEWHeader "CEW Training Platform - Console Edition"
    
    Write-Host "Initializing platform..." -ForegroundColor $Global:Colors.Info
    Initialize-CEWData
    
    Write-Host "✓ Platform ready" -ForegroundColor $Global:Colors.Success
    Start-Sleep 1
    
    # Require login
    if (-not (Show-LoginScreen)) {
        return
    }
    
    Write-Host ""
    Write-Host "Welcome, $($Global:CEW.CurrentUser.FullName)!" -ForegroundColor $Global:Colors.Success
    Start-Sleep 1
    
    # Main application loop
    while ($Global:CEW.Running) {
        try {
            Show-MainMenu
        }
        catch {
            Write-Host ""
            Write-Host "An error occurred: $($_.Exception.Message)" -ForegroundColor $Global:Colors.Error
            Write-Host "Press Enter to continue..." -ForegroundColor $Global:Colors.Menu
            Read-Host | Out-Null
        }
    }
    
    # Save data on exit
    Save-CEWData
}

# ============================================================================
# SCRIPT ENTRY POINT
# ============================================================================

Write-Host "CEW Training Platform - PowerShell Console Edition v$($Global:CEW.Version)" -ForegroundColor Magenta
Write-Host "=================================================================" -ForegroundColor Magenta
Write-Host ""

Start-CEWConsole

Write-Host ""
Write-Host "Thank you for using CEW Training Platform!" -ForegroundColor $Global:Colors.Success
Write-Host ""