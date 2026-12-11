# Tests the setup module installer with mocked package-management commands; no installations or repository changes.
$ErrorActionPreference = 'Stop'
$setupPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'setup\Setup-CaldovaLab.ps1'
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($setupPath, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw "Setup script has parse errors: $parseErrors" }
$installer = $ast.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Install-PSModule'
}, $true)
if (-not $installer) { throw 'Install-PSModule was not found.' }
Invoke-Expression $installer.Extent.Text

function Write-Info([string]$Text) {}
function Write-Warn([string]$Text) {}
function Get-Module { param([switch]$ListAvailable, [string]$Name) if ($script:installed) { return $Name } }
function Get-PackageProvider { param([switch]$ListAvailable, [string]$Name) return $Name }
function Get-PSRepository {
    [CmdletBinding()]
    param([string]$Name)
    if ($Name -eq 'PSGallery') {
        if ($script:registered) { return [pscustomobject]@{ Name = 'PSGallery'; SourceLocation = 'https://www.powershellgallery.com/api/v2' } }
    } elseif ($script:mirrorRegistered) {
        return [pscustomobject]@{ Name = 'azure-powershell'; SourceLocation = 'https://packagefeedproxy.microsoft.io/powershell/v2/' }
    }
}
function Register-PSRepository {
    [CmdletBinding()]
    param([switch]$Default)
    $script:registerCalls++
    if ($script:registrationFails) { throw 'registration denied' }
    if (-not $Default) { throw 'Expected default repository registration.' }
    $script:registered = $true
}
function Install-Module {
    [CmdletBinding()]
    param([string]$Name, [string]$Repository, [string]$Scope, [switch]$Force, [switch]$AllowClobber)
    if ($Repository -notin @('PSGallery', 'azure-powershell') -or $Scope -ne 'CurrentUser' -or -not $Force -or -not $AllowClobber) {
        throw 'Unexpected module installation parameters.'
    }
    if ($Repository -eq 'PSGallery' -and $script:galleryFails) { throw 'gallery download failed' }
    if ($Repository -eq 'azure-powershell' -and $script:mirrorFails) { throw 'mirror download failed' }
    $script:installedName = $Name
    $script:installedRepository = $Repository
}

$script:installed = $false
$script:registered = $false
$script:registrationFails = $false
$script:galleryFails = $false
$script:mirrorFails = $false
$script:mirrorRegistered = $false
$script:registerCalls = 0
$script:installedName = $null
Install-PSModule 'Microsoft.Graph.Authentication'
if ($script:registerCalls -ne 1 -or $script:installedName -ne 'Microsoft.Graph.Authentication') {
    throw 'Missing PSGallery should be registered before installing the requested module.'
}
$script:installedName = $null
Install-PSModule 'Az.Accounts'
if ($script:registerCalls -ne 1 -or $script:installedName -ne 'Az.Accounts') {
    throw 'An existing PSGallery registration should be reused.'
}
$script:installed = $true
$script:installedName = $null
Install-PSModule 'Az.Accounts'
if ($script:registerCalls -ne 1 -or $script:installedName) {
    throw 'An installed module should not trigger repository or installation changes.'
}
$script:installed = $false
$script:registered = $false
$script:registrationFails = $true
try {
    Install-PSModule 'Microsoft.Graph.Authentication'
    throw 'Expected registration failure.'
} catch {
    if ($_.Exception.Message -notmatch 'Could not register PSGallery.*registration denied') { throw }
}
if ($script:installedName) { throw 'Installation must not continue after registration fails.' }
$script:registered = $true
$script:registrationFails = $false
$script:galleryFails = $true
$script:mirrorRegistered = $true
Install-PSModule 'Microsoft.Graph.Authentication'
if ($script:installedRepository -ne 'azure-powershell') {
    throw 'A registered Microsoft package feed should be used when the Gallery download fails.'
}
$script:installedName = $null
$script:mirrorRegistered = $false
try {
    Install-PSModule 'Microsoft.Graph.Authentication'
    throw 'Expected Gallery download failure.'
} catch {
    if ($_.Exception.Message -notmatch 'Could not install Microsoft.Graph.Authentication from PSGallery: gallery download failed') { throw }
}
if ($script:installedName) { throw 'Installation must not continue without a registered Microsoft feed.' }
$script:mirrorRegistered = $true
$script:mirrorFails = $true
try {
    Install-PSModule 'Microsoft.Graph.Authentication'
    throw 'Expected mirror download failure.'
} catch {
    if ($_.Exception.Message -notmatch 'gallery download failed.*mirror download failed') { throw }
}
Write-Host 'PASS: module installation helper checks.'
