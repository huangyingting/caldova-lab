<#
.SYNOPSIS
  Caldova L400, Exercise 0: prepares everything the lab needs in one run.

.DESCRIPTION
  Start it with Start-CaldovaSetup.cmd in the repository root (double-click), or from PowerShell:
    powershell -ExecutionPolicy Bypass -File .\setup\Setup-CaldovaLab.ps1

  Steps, in this order. Each step reuses what already exists, so the script is safe to run again.
    1. Tools: Python 3.12, Git and Visual Studio Code (installed with winget if missing)
    2. Sign in to Azure and Fabric (browser window) and choose the Azure subscription
    3. Fabric tenant settings the lab needs (Ontology first: it takes up to an hour to apply)
    4. Fabric capacity F2 (asks before creating anything that costs money)
    5. Fabric workspace on that capacity
    6. Python environment and offline validation of the lab files
    7. Sign in to Microsoft 365 (second browser window, same account)
    8. SharePoint site, lists, sample rows, security group and flow solution file (Exercise 2)
    9. Summary with anything left to do by hand

  Every step is written to setup-caldova-lab.log in the repository root.

.PARAMETER Only
  Run only some steps: Tools, Settings, Capacity, Workspace, Python, Procurement.

.PARAMETER Suffix
  Adds a suffix to every name, for test runs in a tenant that already has the lab assets.

.PARAMETER CapacityName
  Use an existing Fabric capacity with this name instead of creating one.

.PARAMETER Yes
  Do not ask before creating the F2 capacity.
#>
[CmdletBinding()]
param(
    [string[]]$Only = @(),
    [string]$Suffix = '',
    [string]$Location = 'centralus',
    [string]$CapacityName = '',
    [switch]$Yes,
    # Internal: used when the script starts itself again for the Microsoft 365 step.
    [switch]$Child,
    [double]$ClockOffset = 0
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location $RepoRoot
$script:LogFile = Join-Path $RepoRoot 'setup-caldova-lab.log'
$script:Clock = [Diagnostics.Stopwatch]::StartNew()
$script:Results = [ordered]@{}
$script:Manual = New-Object System.Collections.Generic.List[string]
$sfx = $Suffix.ToLower()

function Get-Elapsed { return $script:Clock.Elapsed.Add([TimeSpan]::FromSeconds($ClockOffset)) }
function Write-Log([string]$Text) { Add-Content -Path $script:LogFile -Value ("{0} +{1:mm\:ss} {2}" -f (Get-Date -Format HH:mm:ss), (Get-Elapsed), $Text) }
function Write-Step([string]$Number, [string]$Text) { Write-Host "`n[$Number] $Text" -ForegroundColor Cyan; Write-Log "[$Number] $Text" }
function Write-Ok([string]$Text) { Write-Host "    OK    $Text" -ForegroundColor Green; Write-Log "OK $Text" }
function Write-Warn([string]$Text) { Write-Host "    NOTE  $Text" -ForegroundColor Yellow; Write-Log "NOTE $Text" }
function Write-Info([string]$Text) { Write-Host "          $Text"; Write-Log $Text }
function Set-Result([string]$Name, [string]$State, [string]$Detail) { $script:Results[$Name] = @($State, $Detail) }
function Use-Step([string]$Name) { return ($Only.Count -eq 0) -or ($Only -contains $Name) }

Write-Log "===== Setup started (suffix '$Suffix', only '$($Only -join ',')', PowerShell $($PSVersionTable.PSVersion)) ====="
Write-Host 'Caldova L400 setup. Keep this window open until the summary appears.' -ForegroundColor Cyan

# ------------------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------------------
function Test-Command([string]$Name) { return [bool](Get-Command $Name -ErrorAction SilentlyContinue) }

function Update-PathFromRegistry {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user"
}

function Get-Python312 {
    $candidates = @()
    if (Test-Command 'py') {
        try {
            $p = (& py -3.12 -c "import sys;print(sys.executable)" 2>$null)
            if ($LASTEXITCODE -eq 0 -and $p) { $candidates += $p.Trim() }
        } catch {}
    }
    $candidates += (Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\python.exe')
    $candidates += 'C:\Program Files\Python312\python.exe'
    foreach ($c in $candidates) { if ($c -and (Test-Path $c)) { return $c } }
    return $null
}

function Install-WithWinget([string]$Id, [string]$Label) {
    if (-not (Test-Command 'winget')) { throw "winget is not available on this computer. Install $Label by hand, then run the setup again." }
    Write-Info "Installing $Label with winget (1 to 3 minutes, Windows may ask for permission)..."
    [void](Invoke-Native 'winget' @('install', '--id', $Id, '-e', '--silent', '--disable-interactivity', '--accept-package-agreements', '--accept-source-agreements'))
    Update-PathFromRegistry
}

function Install-PSModule([string]$Name) {
    if (Get-Module -ListAvailable -Name $Name) { return }
    Write-Info "Installing the PowerShell module $Name for your user (about 1 minute)..."
    if (-not (Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue)) {
        Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force | Out-Null
    }
    Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
    Install-Module $Name -Scope CurrentUser -Force -AllowClobber
}

function Get-Token([string]$Resource) {
    $t = Get-AzAccessToken -ResourceUrl $Resource -WarningAction SilentlyContinue
    if ($t.Token -is [securestring]) {
        $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($t.Token)
        try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
    }
    return $t.Token
}

function Invoke-Api([string]$Method, [string]$Uri, $Body, [string]$Resource) {
    $p = @{ Method = $Method; Uri = $Uri; Headers = @{ Authorization = "Bearer $(Get-Token $Resource)" }; ContentType = 'application/json'; UseBasicParsing = $true }
    if ($null -ne $Body) { $p.Body = ($Body | ConvertTo-Json -Depth 10) }
    $r = Invoke-WebRequest @p
    if ($r.Content) { return ($r.Content | ConvertFrom-Json) }
    return $null
}
function Invoke-Arm([string]$Method, [string]$Path, $Body) { Invoke-Api $Method "https://management.azure.com$Path" $Body 'https://management.azure.com/' }
function Invoke-Fabric([string]$Method, [string]$Path, $Body) { Invoke-Api $Method "https://api.fabric.microsoft.com/v1$Path" $Body 'https://api.fabric.microsoft.com' }
function Get-HttpStatus($Err) { try { return [int]$Err.Exception.Response.StatusCode } catch { return 0 } }

# Runs a program and appends all its output to the log. Windows PowerShell 5.1 turns anything a program
# writes to stderr into an error when ErrorActionPreference is Stop, so it is relaxed for the call.
function Invoke-Native([string]$Exe, [string[]]$Arguments) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    # Progress bars and spinners are dropped so the log stays readable.
    try { & $Exe @Arguments 2>&1 | ForEach-Object { "$_" } | Where-Object { $_.Trim() -and $_ -notmatch '^\s*[-\\|/]\s*$' -and $_ -notmatch '(\d+%|[KMG]B / [\d.]+ [KMG]B)\s*$' } | Out-File -Append -FilePath $script:LogFile -Encoding utf8 }
    finally { $ErrorActionPreference = $old }
    return $LASTEXITCODE
}

# ------------------------------------------------------------------------------------------
# 1. Tools
# ------------------------------------------------------------------------------------------
$python = $null
if (Use-Step 'Tools') {
    Write-Step '1/9' 'Tools: Python 3.12, Git, Visual Studio Code'
    try {
        Get-ChildItem -Path $RepoRoot -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
        $python = Get-Python312
        if (-not $python) { Install-WithWinget 'Python.Python.3.12' 'Python 3.12'; $python = Get-Python312 }
        if (-not $python) { throw 'Python 3.12 was not found after installing it. Close this window and run the setup again.' }
        Write-Ok "Python 3.12: $python"
        if (-not (Test-Command 'git')) { Install-WithWinget 'Git.Git' 'Git' }
        if (Test-Command 'git') { Write-Ok 'Git ready' } else { Write-Warn 'Git is installed but not on the PATH yet. Reopen PowerShell after the setup.' }
        if (-not (Test-Command 'code')) { Install-WithWinget 'Microsoft.VisualStudioCode' 'Visual Studio Code' }
        if (Test-Command 'code') { Write-Ok 'Visual Studio Code ready' } else { Write-Warn 'Visual Studio Code is installed; open it from the Start menu.' }
        Set-Result 'Tools' 'OK' 'Python 3.12, Git, VS Code'
    } catch {
        Write-Warn "Tools: $($_.Exception.Message)"
        $script:Manual.Add('Exercise 0 Part D, step 1: install the tools')
        Set-Result 'Tools' 'FAIL' 'Exercise 0, Part D'
    }
}

# ------------------------------------------------------------------------------------------
# 2. Sign in to Azure and Fabric
# ------------------------------------------------------------------------------------------
$needAzure = (Use-Step 'Settings') -or (Use-Step 'Capacity') -or (Use-Step 'Workspace')
$upn = $null; $subId = $null; $azureOk = $false
if ($needAzure) {
    Write-Step '2/9' 'Signing in to Azure and Fabric. A browser window opens: sign in with your lab tenant admin account within a minute.'
    try {
        Install-PSModule 'Az.Accounts'
        Import-Module Az.Accounts
        Update-AzConfig -EnableLoginByWam $false -LoginExperienceV2 Off -Scope Process -WarningAction SilentlyContinue | Out-Null
        Connect-AzAccount -WarningAction SilentlyContinue | Out-Null
        $ctx = Get-AzContext
        $upn = $ctx.Account.Id
        Write-Ok "Signed in as $upn"
        $azureOk = $true
        $subs = @(Get-AzSubscription -TenantId $ctx.Tenant.Id -WarningAction SilentlyContinue | Where-Object { $_.State -eq 'Enabled' })
        if ($subs.Count -eq 0) {
            Write-Warn 'No Azure subscription in this tenant. The capacity step needs one (Exercise 0, Part B).'
        } elseif ($subs.Count -eq 1) {
            $subId = $subs[0].Id
            Write-Ok "Azure subscription: $($subs[0].Name)"
        } else {
            Write-Host '    Several Azure subscriptions were found:'
            for ($i = 0; $i -lt $subs.Count; $i++) { Write-Host ("      {0}. {1}" -f ($i + 1), $subs[$i].Name) }
            $pick = Read-Host '    Type the number of the subscription to use for the lab and press Enter'
            $subId = $subs[[int]$pick - 1].Id
            Write-Ok "Azure subscription: $($subs[[int]$pick - 1].Name)"
        }
        if ($subId) { Set-AzContext -Subscription $subId -WarningAction SilentlyContinue | Out-Null }
    } catch {
        Write-Warn "Azure sign-in: $($_.Exception.Message)"
        Write-Info 'Run the setup again and sign in within a minute when the browser window opens.'
    }
}

# ------------------------------------------------------------------------------------------
# 3. Fabric tenant settings
# ------------------------------------------------------------------------------------------
$wanted = @(
    @{ Pattern = 'Ontology'; Label = 'Users can create Ontology items' },
    @{ Pattern = '^Users can use Copilot'; Label = 'Users can use Copilot and other AI experiences powered by Azure OpenAI' },
    @{ Pattern = '^Capacities can be designated as Fabric Copilot'; Label = 'Capacities can be designated as Fabric Copilot capacities' },
    @{ Pattern = 'non-Entra ID auth in Eventstream'; Label = 'Allow non-Entra ID auth in Eventstream' },
    @{ Pattern = '^Users can create Fabric items'; Label = 'Users can create Fabric items' }
)
if ((Use-Step 'Settings') -and $azureOk) {
    Write-Step '3/9' 'Fabric tenant settings'
    try {
        $all = @((Invoke-Fabric GET '/admin/tenantsettings' $null).tenantSettings)
        $changedOntology = $false
        foreach ($w in $wanted) {
            $s = $all | Where-Object { $_.title -match $w.Pattern } | Select-Object -First 1
            if (-not $s) { Write-Warn "Setting not found: $($w.Label). Check it by hand in the Admin portal."; $script:Manual.Add("Fabric Admin portal: check '$($w.Label)'"); continue }
            $groups = @($s.enabledSecurityGroups | Where-Object { $_ })
            if ($s.enabled -and $groups.Count -eq 0) { Write-Ok "$($s.title): already enabled"; continue }
            Invoke-Fabric POST "/admin/tenantsettings/$($s.settingName)/update" @{ enabled = $true } | Out-Null
            Write-Ok "$($s.title): enabled now"
            if ($w.Pattern -eq 'Ontology') { $changedOntology = $true }
        }
        if ($changedOntology) { Write-Info 'The Ontology setting can take up to an hour to apply. You only need it in Exercise 1, Task 3.' }
        Set-Result 'Fabric tenant settings' 'OK' 'Ontology, Copilot, Eventstream'
    } catch {
        $code = Get-HttpStatus $_
        if ($code -eq 401 -or $code -eq 403) { Write-Warn 'Your account cannot change Fabric tenant settings (Fabric administrator role needed).' }
        else { Write-Warn "Fabric tenant settings: $($_.Exception.Message)" }
        Write-Info 'Do Exercise 0, Part A by hand (5 minutes) or ask your tenant admin. The setup continues.'
        $script:Manual.Add('Exercise 0 Part A: Fabric tenant settings')
        Set-Result 'Fabric tenant settings' 'MANUAL' 'Exercise 0, Part A'
    }
}

# ------------------------------------------------------------------------------------------
# 4. Fabric capacity
# ------------------------------------------------------------------------------------------
$capName = $null
$api = 'api-version=2023-11-01'
if ((Use-Step 'Capacity') -and $azureOk) {
    Write-Step '4/9' 'Fabric capacity'
    try {
        if (-not $subId) { throw 'No Azure subscription selected.' }
        $existing = @((Invoke-Arm GET "/subscriptions/$subId/providers/Microsoft.Fabric/capacities?$api" $null).value)
        $cap = $null
        if ($CapacityName) { $cap = $existing | Where-Object { $_.name -eq $CapacityName } | Select-Object -First 1 }
        elseif ($existing.Count -gt 0) {
            $cap = $existing | Where-Object { $_.name -like "caldoval400f2$sfx*" } | Select-Object -First 1
            if (-not $cap -and -not $sfx) {
                Write-Host '    Fabric capacities already in this subscription:'
                for ($i = 0; $i -lt $existing.Count; $i++) { Write-Host ("      {0}. {1} ({2}, {3})" -f ($i + 1), $existing[$i].name, $existing[$i].sku.name, $existing[$i].location) }
                $pick = Read-Host '    Type a number to use that capacity, or N to create a new F2 capacity'
                if ($pick -ne 'N' -and $pick -ne 'n') { $cap = $existing[[int]$pick - 1] }
            }
        }
        if ($cap) {
            $capName = $cap.name
            Write-Ok "Using capacity $capName ($($cap.sku.name), $($cap.location))"
            if ($cap.properties.state -eq 'Paused') {
                Write-Info 'The capacity is paused. Resuming it (about a minute)...'
                Invoke-Arm POST "$($cap.id)/resume?$api" $null | Out-Null
                for ($i = 0; $i -lt 30; $i++) {
                    Start-Sleep -Seconds 10
                    $cap = Invoke-Arm GET "$($cap.id)?$api" $null
                    if ($cap.properties.state -eq 'Active') { break }
                }
                Write-Ok "Capacity state: $($cap.properties.state)"
            }
        } else {
            Write-Host ''
            Write-Host '    A Fabric capacity F2 costs about USD 0.36 per hour while it runs and nothing while it is paused.' -ForegroundColor Yellow
            Write-Host '    The summary shows how to pause it. Pause it at the end of each lab day.' -ForegroundColor Yellow
            if (-not $Yes) {
                $ok = Read-Host '    Create the F2 capacity now? Type Y and press Enter'
                if ($ok -ne 'Y' -and $ok -ne 'y') { throw 'Capacity creation skipped.' }
            }
            $rg = "rg-caldova-l400$sfx"
            Invoke-Arm POST "/subscriptions/$subId/providers/Microsoft.Fabric/register?api-version=2021-04-01" $null | Out-Null
            Invoke-Arm PUT "/subscriptions/$subId/resourcegroups/$rg`?api-version=2021-04-01" @{ location = $Location } | Out-Null
            Write-Ok "Resource group $rg"
            $base = "caldoval400f2$sfx"
            $capName = $base
            for ($n = 0; $n -lt 5; $n++) {
                $chk = Invoke-Arm POST "/subscriptions/$subId/providers/Microsoft.Fabric/locations/$Location/checkNameAvailability?$api" @{ name = $capName; type = 'Microsoft.Fabric/capacities' }
                if ($chk.nameAvailable) { break }
                $capName = $base + (Get-Random -Minimum 100 -Maximum 999)
            }
            Write-Info "Creating capacity $capName in $Location (about 1 minute)..."
            $capPath = "/subscriptions/$subId/resourceGroups/$rg/providers/Microsoft.Fabric/capacities/$capName"
            Invoke-Arm PUT "$capPath`?$api" @{
                location = $Location
                sku = @{ name = 'F2'; tier = 'Fabric' }
                properties = @{ administration = @{ members = @($upn) } }
            } | Out-Null
            $cap = $null
            for ($i = 0; $i -lt 42; $i++) {
                Start-Sleep -Seconds 10
                try { $cap = Invoke-Arm GET "$capPath`?$api" $null } catch {}
                if ($cap -and $cap.properties.state -eq 'Active') { break }
            }
            if (-not $cap -or $cap.properties.state -ne 'Active') { throw "Capacity is not active after 7 minutes (state '$($cap.properties.state)')." }
            Write-Ok "Capacity $capName is Active (F2, $Location)"
        }
        Set-Result 'Fabric capacity' 'OK' $capName
    } catch {
        Write-Warn "Fabric capacity: $($_.Exception.Message)"
        Write-Info 'Do Exercise 0, Part B by hand, then run the setup again: it reuses the capacity you created.'
        $script:Manual.Add('Exercise 0 Part B: Fabric capacity')
        Set-Result 'Fabric capacity' 'MANUAL' 'Exercise 0, Part B'
    }
}

# ------------------------------------------------------------------------------------------
# 5. Fabric workspace
# ------------------------------------------------------------------------------------------
$wsName = "ws-caldova-l400$sfx"
if ((Use-Step 'Workspace') -and $azureOk) {
    Write-Step '5/9' "Fabric workspace $wsName"
    try {
        $fabCaps = @((Invoke-Fabric GET '/capacities' $null).value)
        $fc = $null
        if ($capName) { $fc = $fabCaps | Where-Object { $_.displayName -eq $capName } | Select-Object -First 1 }
        if (-not $fc) { $fc = $fabCaps | Where-Object { $_.sku -like 'F*' -and $_.state -eq 'Active' } | Select-Object -First 1 }
        if (-not $fc) { throw 'No active Fabric capacity is visible to your account.' }
        $ws = @((Invoke-Fabric GET '/workspaces' $null).value) | Where-Object { $_.displayName -eq $wsName } | Select-Object -First 1
        if (-not $ws) {
            try { $ws = Invoke-Fabric POST '/workspaces' @{ displayName = $wsName; capacityId = $fc.id } }
            catch {
                if ((Get-HttpStatus $_) -ne 409) { throw }
                $wsName = $wsName + '-' + (($upn.Split('@')[0]) -replace '[^a-zA-Z0-9]', '').ToLower()
                $ws = Invoke-Fabric POST '/workspaces' @{ displayName = $wsName; capacityId = $fc.id }
            }
            Write-Ok "Workspace $wsName created on $($fc.displayName)"
        } else {
            if ($ws.capacityId -ne $fc.id) { Invoke-Fabric POST "/workspaces/$($ws.id)/assignToCapacity" @{ capacityId = $fc.id } | Out-Null }
            Write-Ok "Workspace $wsName already exists, on $($fc.displayName)"
        }
        Set-Result 'Fabric workspace' 'OK' $wsName
    } catch {
        Write-Warn "Fabric workspace: $($_.Exception.Message)"
        $script:Manual.Add('Exercise 0 Part C: Fabric workspace')
        Set-Result 'Fabric workspace' 'MANUAL' 'Exercise 0, Part C'
    }
}

# ------------------------------------------------------------------------------------------
# 6. Python environment and validation
# ------------------------------------------------------------------------------------------
$venvPython = Join-Path $RepoRoot '.venv\Scripts\python.exe'
if (Use-Step 'Python') {
    Write-Step '6/9' 'Python environment and offline validation (about 2 minutes)'
    try {
        if (-not $python) { $python = Get-Python312 }
        if (-not (Test-Path $venvPython)) {
            if (-not $python) { throw 'Python 3.12 not found. Run the setup again without -Only.' }
            if ((Invoke-Native $python @('-m', 'venv', (Join-Path $RepoRoot '.venv'))) -ne 0) { throw 'Creating the Python environment failed.' }
            Write-Ok 'Python environment created'
        } else { Write-Ok 'Python environment already exists' }
        if ((Invoke-Native $venvPython @('-m', 'pip', 'install', '--quiet', '--disable-pip-version-check', '-r', (Join-Path $RepoRoot 'requirements.lock.txt'))) -ne 0) { throw 'Installing the Python packages failed (details in setup-caldova-lab.log).' }
        Write-Ok 'Python packages installed'
        if ((Invoke-Native $venvPython @((Join-Path $RepoRoot 'scripts\validate_repository.py'))) -ne 0) { throw 'The offline validation failed (details in setup-caldova-lab.log).' }
        Write-Ok 'Offline validation passed (two qualification tests are expected to fail until Exercise 4)'
        Set-Result 'Python and validation' 'OK' '.venv, validate_repository.py'
    } catch {
        Write-Warn "Python: $($_.Exception.Message)"
        $script:Manual.Add('Exercise 0 Part D: Python environment')
        Set-Result 'Python and validation' 'FAIL' 'see setup-caldova-lab.log'
    }
}

# ------------------------------------------------------------------------------------------
# 7 and 8. Microsoft 365: SharePoint, lists, security group, flow solution file
# ------------------------------------------------------------------------------------------
$zip = Join-Path $RepoRoot 'CaldovaFollowUp_1_0_0_2.zip'
$childResults = Join-Path $RepoRoot '.setup-procurement.json'
if ((Use-Step 'Procurement') -and (Get-Module Az.Accounts)) {
    # Az.Accounts and Microsoft.Graph load different versions of the same Azure libraries, and in one
    # Windows PowerShell session the second sign-in fails ("Method not found"). So this step runs in a
    # fresh PowerShell process in the same window, and its results come back through a small file.
    Remove-Item $childResults -ErrorAction SilentlyContinue
    $childArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, '-Only', 'Procurement', '-Child', '-ClockOffset', [string][int]$script:Clock.Elapsed.TotalSeconds)
    if ($Suffix) { $childArgs += @('-Suffix', $Suffix) }
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & powershell.exe @childArgs
    $ErrorActionPreference = $old
    if (Test-Path $childResults) {
        $back = Get-Content $childResults -Raw | ConvertFrom-Json
        foreach ($r in $back.Results) { Set-Result $r.Name $r.State $r.Detail }
        foreach ($m in $back.Manual) { $script:Manual.Add($m) }
        Remove-Item $childResults -ErrorAction SilentlyContinue
    } else {
        $script:Manual.Add('Exercise 0 Part E: procurement assets')
        Set-Result 'SharePoint lists and group' 'FAIL' 'see setup-caldova-lab.log'
    }
} elseif (Use-Step 'Procurement') {
    Write-Step '7/9' 'Signing in to Microsoft 365. A second browser window opens: same account.'
    try {
        Install-PSModule 'Microsoft.Graph.Authentication'
        Import-Module Microsoft.Graph.Authentication
        Connect-MgGraph -Scopes 'Group.ReadWrite.All', 'Sites.Manage.All', 'User.Read' -NoWelcome
        $G = 'https://graph.microsoft.com/v1.0'
        function Invoke-Graph([string]$Method, [string]$Path, $Body) {
            $uri = if ($Path.StartsWith('https://')) { $Path } else { "$G$Path" }
            if ($null -ne $Body) { return Invoke-MgGraphRequest -Method $Method -Uri $uri -Body ($Body | ConvertTo-Json -Depth 10) -ContentType 'application/json' }
            return Invoke-MgGraphRequest -Method $Method -Uri $uri
        }
        function Get-Filtered([string]$Collection, [string]$Property, [string]$Value) {
            $filter = [uri]::EscapeDataString("$Property eq '$Value'")
            return @((Invoke-Graph GET "$Collection`?`$filter=$filter").value)
        }
        $me = Invoke-Graph GET '/me?$select=id,userPrincipalName'
        Write-Ok "Signed in as $($me.userPrincipalName)"

        Write-Step '8/9' 'SharePoint site, lists, security group and flow solution file (Exercise 2)'
        $alias = "CaldovaLaunchTeam$Suffix"
        $siteName = if ($Suffix) { "Caldova Launch Team $Suffix" } else { 'Caldova Launch Team' }
        $audienceName = if ($Suffix) { "Caldova Procurement Users $Suffix" } else { 'Caldova Procurement Users' }
        $group = Get-Filtered '/groups' 'mailNickname' $alias | Select-Object -First 1
        if ($group) { Write-Ok 'Microsoft 365 group already exists' } else {
            $group = Invoke-Graph POST '/groups' @{
                displayName = $siteName; description = 'Caldova L400 lab: procurement lists and Procurement Desk audience'
                mailNickname = $alias; mailEnabled = $true; securityEnabled = $false; groupTypes = @('Unified'); visibility = 'Private'
                'owners@odata.bind' = @("$G/users/$($me.id)"); 'members@odata.bind' = @("$G/users/$($me.id)")
            }
            Write-Ok 'Microsoft 365 group created'
        }
        Write-Info 'Waiting for SharePoint to create the site (usually under a minute)...'
        $site = $null
        for ($i = 0; $i -lt 40 -and -not $site; $i++) {
            try { $site = Invoke-Graph GET "/groups/$($group.id)/sites/root?`$select=id,webUrl" } catch { Start-Sleep -Seconds 15 }
        }
        if (-not $site) { throw 'The site is not ready after 10 minutes. Run the setup again later: it continues where it stopped.' }
        Write-Ok "Site ready: $($site.webUrl)"

        $existingLists = @((Invoke-Graph GET "/sites/$($site.id)/lists?`$select=id,displayName&`$top=200").value)
        function New-LabList([string]$Name, [string]$Description, [array]$Columns, [string]$TitleDisplay, [bool]$TitleUnique) {
            $found = $existingLists | Where-Object { $_.displayName -eq $Name } | Select-Object -First 1
            if ($found) { Write-Ok "$Name already exists"; return $found.id }
            $list = Invoke-Graph POST "/sites/$($site.id)/lists" @{ displayName = $Name; description = $Description; columns = $Columns; list = @{ template = 'genericList' } }
            $titleColumn = @((Invoke-Graph GET "/sites/$($site.id)/lists/$($list.id)/columns").value) | Where-Object { $_.name -eq 'Title' } | Select-Object -First 1
            $patch = @{ displayName = $TitleDisplay }
            if ($TitleUnique) { $patch.indexed = $true; $patch.enforceUniqueValues = $true }
            Invoke-Graph PATCH "/sites/$($site.id)/lists/$($list.id)/columns/$($titleColumn.id)" $patch | Out-Null
            Write-Ok "$Name created"
            return $list.id
        }
        function Add-SeedRows([string]$ListId, [string]$Name, [array]$Rows) {
            $any = @((Invoke-Graph GET "/sites/$($site.id)/lists/$ListId/items?`$top=1").value)
            if ($any.Count -gt 0) { Write-Ok "$Name already has rows"; return }
            foreach ($row in $Rows) { Invoke-Graph POST "/sites/$($site.id)/lists/$ListId/items" @{ fields = $row } | Out-Null }
            Write-Ok "$Name sample rows added ($($Rows.Count))"
        }
        $supplierId = New-LabList 'Supplier Directory' 'SUP-01 Caldova procurement supplier directory (synthetic). Being listed here is NOT qualification approval.' @(
            @{ name = 'SupplierName'; displayName = 'Supplier'; text = @{} },
            @{ name = 'Service'; displayName = 'Service'; text = @{} },
            @{ name = 'ProcurementContact'; displayName = 'Procurement contact'; text = @{} },
            @{ name = 'DirectoryStatus'; displayName = 'Directory status'; text = @{} }
        ) 'Supplier ID' $true
        $rfpId = New-LabList 'RFP Tracker' 'Procurement RFP tracker (synthetic). Procurement IDs (CMO-01) are separate from core supplier IDs (CMO001).' @(
            @{ name = 'SupplierId'; displayName = 'Supplier ID'; text = @{} },
            @{ name = 'Service'; displayName = 'Service'; text = @{} },
            @{ name = 'Status'; displayName = 'Status'; choice = @{ choices = @('Open', 'Closed'); displayAs = 'dropDownMenu' } },
            @{ name = 'LastUpdated'; displayName = 'Last updated'; dateTime = @{ format = 'dateOnly' } },
            @{ name = 'FollowUpRequested'; displayName = 'Follow-up requested'; boolean = @{}; defaultValue = @{ value = '0' } }
        ) 'RFP ID' $true
        $furId = New-LabList 'FollowUpRequests' 'Append-only RFP follow-up requests. One item per unique ClientRequestId. The item ID is the receipt.' @(
            @{ name = 'ClientRequestId'; displayName = 'ClientRequestId'; text = @{}; required = $true; indexed = $true; enforceUniqueValues = $true },
            @{ name = 'RequestText'; displayName = 'RequestText'; text = @{ allowMultipleLines = $true; linesForEditing = 6; textType = 'plain' } },
            @{ name = 'CallerOid'; displayName = 'CallerOid'; text = @{}; required = $true },
            @{ name = 'PayloadHash'; displayName = 'PayloadHash'; text = @{}; required = $true },
            @{ name = 'Confirmed'; displayName = 'Confirmed'; boolean = @{}; defaultValue = @{ value = '0' } }
        ) 'RFP ID' $false
        Add-SeedRows $supplierId 'Supplier Directory' @(
            @{ Title = 'CMO-01'; SupplierName = 'Caldova Partner A'; Service = 'Sterile fill-finish'; ProcurementContact = 'partner-a@example.invalid'; DirectoryStatus = 'Listed for sourcing' },
            @{ Title = 'CMO-02'; SupplierName = 'Caldova Partner B'; Service = 'Sterile fill-finish'; ProcurementContact = 'partner-b@example.invalid'; DirectoryStatus = 'Listed for sourcing' },
            @{ Title = 'CMO-03'; SupplierName = 'Caldova Partner C'; Service = 'Sterile fill-finish'; ProcurementContact = 'partner-c@example.invalid'; DirectoryStatus = 'Listed for sourcing' }
        )
        Add-SeedRows $rfpId 'RFP Tracker' @(
            @{ Title = 'RFP-01'; SupplierId = 'CMO-01'; Service = 'Sterile fill-finish'; Status = 'Open'; LastUpdated = '2026-10-01T12:00:00Z'; FollowUpRequested = $false },
            @{ Title = 'RFP-02'; SupplierId = 'CMO-02'; Service = 'Sterile fill-finish'; Status = 'Open'; LastUpdated = '2026-10-01T12:00:00Z'; FollowUpRequested = $false },
            @{ Title = 'RFP-03'; SupplierId = 'CMO-03'; Service = 'Sterile fill-finish'; Status = 'Closed'; LastUpdated = '2026-09-28T12:00:00Z'; FollowUpRequested = $false }
        )
        $audience = Get-Filtered '/groups' 'displayName' $audienceName | Select-Object -First 1
        if ($audience) { Write-Ok 'Security group already exists' } else {
            $audience = Invoke-Graph POST '/groups' @{
                displayName = $audienceName; mailEnabled = $false; mailNickname = "caldova-procurement-users$sfx"; securityEnabled = $true
                description = 'Caldova L400 lab: the only audience the Procurement Desk agent is shared with'
            }
            Write-Ok "Security group $audienceName created"
        }
        $members = @((Invoke-Graph GET "/groups/$($audience.id)/members?`$select=id").value)
        if ($members.id -contains $me.id) { Write-Ok 'You are a member of the security group' } else {
            Invoke-Graph POST "/groups/$($audience.id)/members/`$ref" @{ '@odata.id' = "$G/directoryObjects/$($me.id)" } | Out-Null
            Write-Ok 'You were added to the security group'
        }
        Set-Result 'SharePoint lists and group' 'OK' $site.webUrl
        if (-not (Test-Path $venvPython)) { throw 'Python environment missing, so the flow solution file was not built. Run the setup again without -Only.' }
        if ((Invoke-Native $venvPython @((Join-Path $RepoRoot 'lifecycle\ex2\build_recordfollowup_solution.py'), '--site', $site.webUrl, '--rfp-list', $rfpId, '--fur-list', $furId, '--out', $zip)) -ne 0) { throw 'Building the flow solution file failed.' }
        Write-Ok "Flow solution file: $zip"
        Set-Result 'Flow solution file' 'OK' (Split-Path $zip -Leaf)
        try { Disconnect-MgGraph -WarningAction SilentlyContinue -ErrorAction SilentlyContinue | Out-Null } catch { }
    } catch {
        Write-Warn "Microsoft 365 assets: $($_.Exception.Message)"
        $script:Manual.Add('Exercise 0 Part E: procurement assets')
        if (-not $script:Results.Contains('SharePoint lists and group')) { Set-Result 'SharePoint lists and group' 'FAIL' 'see setup-caldova-lab.log' }
        else { Set-Result 'Flow solution file' 'FAIL' 'see setup-caldova-lab.log' }
    }
}

# ------------------------------------------------------------------------------------------
# 9. Summary
# ------------------------------------------------------------------------------------------
if ($Child) {
    $out = @{ Results = @($script:Results.Keys | ForEach-Object { @{ Name = $_; State = $script:Results[$_][0]; Detail = $script:Results[$_][1] } }); Manual = @($script:Manual) }
    $out | ConvertTo-Json -Depth 5 | Set-Content -Path $childResults -Encoding utf8
    return
}
Write-Step '9/9' 'Summary'
foreach ($k in $script:Results.Keys) {
    $v = $script:Results[$k]
    $color = switch ($v[0]) { 'OK' { 'Green' } 'MANUAL' { 'Yellow' } default { 'Red' } }
    Write-Host ("    {0,-7} {1,-28} {2}" -f $v[0], $k, $v[1]) -ForegroundColor $color
    Write-Log ("RESULT {0} | {1} | {2}" -f $v[0], $k, $v[1])
}
Write-Host "`n    Left to do by hand:" -ForegroundColor Cyan
if (Test-Path $zip) {
    Write-Host '      - Import the flow (3 minutes): https://make.powerapps.com > Solutions > Import solution > Browse,'
    Write-Host "        select $zip, then Next, Next, Import."
}
foreach ($m in $script:Manual) { Write-Host "      - $m" -ForegroundColor Yellow }
if ($capName) {
    Write-Host "`n    Your Fabric capacity $capName costs about USD 0.36 per hour while it runs." -ForegroundColor Yellow
    Write-Host '    Pause it at the end of each lab day (and use -Resume before class):' -ForegroundColor Yellow
    Write-Host "      powershell -ExecutionPolicy Bypass -File .\setup\Set-CaldovaCapacity.ps1 -Pause -CapacityName $capName"
}
Write-Log "DONE total $($script:Clock.Elapsed)"
Write-Host ("`n    Total time {0:mm\:ss}. Full log: {1}" -f $script:Clock.Elapsed, $script:LogFile)
