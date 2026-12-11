<#
.SYNOPSIS
  Pause or resume the Caldova lab Fabric capacity.
  Use -Pause at the end of each lab day and -Resume before class.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\setup\Set-CaldovaCapacity.ps1 -Pause
#>
param([switch]$Pause, [switch]$Resume, [string]$CapacityName = '')
$ErrorActionPreference = 'Stop'
if (-not ($Pause -or $Resume)) { throw 'Use -Pause or -Resume.' }
if (-not (Get-Module -ListAvailable -Name Az.Accounts)) {
    if (-not (Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue)) {
        Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force | Out-Null
    }
    Install-Module Az.Accounts -Scope CurrentUser -Force -AllowClobber
}
Import-Module Az.Accounts
Update-AzConfig -EnableLoginByWam $false -LoginExperienceV2 Off -Scope Process -WarningAction SilentlyContinue | Out-Null
if (-not (Get-AzContext)) { Connect-AzAccount -WarningAction SilentlyContinue | Out-Null }
$caps = foreach ($s in (Get-AzSubscription -WarningAction SilentlyContinue | Where-Object State -eq 'Enabled')) {
    $r = Invoke-AzRestMethod -Method GET -Path "/subscriptions/$($s.Id)/providers/Microsoft.Fabric/capacities?api-version=2023-11-01"
    ($r.Content | ConvertFrom-Json).value
}
$cap = if ($CapacityName) { $caps | Where-Object name -eq $CapacityName | Select-Object -First 1 } else { $caps | Where-Object name -like 'caldova*' | Select-Object -First 1 }
if (-not $cap) { throw 'No Caldova capacity found. Add -CapacityName <name>.' }
$action = if ($Pause) { 'suspend' } else { 'resume' }
$r = Invoke-AzRestMethod -Method POST -Path "$($cap.id)/$action`?api-version=2023-11-01"
if ($r.StatusCode -ge 300) { throw "Request failed: $($r.StatusCode) $($r.Content)" }
$word = if ($Pause) { 'Pause' } else { 'Resume' }
Write-Host "$word requested for $($cap.name). It takes about a minute." -ForegroundColor Green
