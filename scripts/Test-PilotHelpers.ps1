# Local helper tests only. Does not sign in, deploy, send events or call a service.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$PythonExe, [string]$TestRoot)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Pilot.Common.ps1')
if (-not $TestRoot) { $TestRoot = Join-Path (Split-Path -Parent $PSScriptRoot) 'state/pilot-helper-tests' }
[IO.Directory]::CreateDirectory($TestRoot) | Out-Null
$log = Join-Path $TestRoot 'native.redacted.log'
$cases = 0
function Check([bool]$Value,[string]$Message) { if (-not $Value) { throw $Message }; $script:cases++ }
function Rejected([scriptblock]$Action) {
    $failed = $false
    try { & $Action } catch { $failed = $true }
    Check $failed 'Expected operation to reject unsafe or incorrect input.'
}
$raw = 'SharedAccessKey=do-not-record; AccountKey=also-secret Bearer bearer-secret https://x/?sig=sas-secret access_token=token-secret https://private-token@github.com/repo'
$safe = Protect-LabText $raw
foreach ($secret in @('do-not-record','also-secret','bearer-secret','sas-secret','token-secret','private-token')) {
    Check (-not $safe.Contains($secret)) "Secret was not redacted: $secret"
}
$inside = Resolve-LabFile $TestRoot 'child/log.json'
Check ($inside.StartsWith([IO.Path]::GetFullPath($TestRoot))) 'Expected an in-root artifact.'
Rejected { Resolve-LabFile $TestRoot '../outside.txt' }
$expected = [pscustomobject]@{tenant_id='tenant';subscription_id='subscription';resource_group='RG1';lab_instance_id='declared-instance'}
$account = [pscustomobject]@{tenantId='tenant';id='subscription';state='Enabled'}
Assert-LabContext $expected $account
Check $true 'Matching context should pass.'
Rejected { Assert-LabContext $expected ([pscustomobject]@{tenantId='other';id='subscription';state='Enabled'}) }
Rejected { Assert-LabContext $expected ([pscustomobject]@{tenantId='tenant';id='other';state='Enabled'}) }
Rejected { Invoke-LabNative -File 'az.cmd' -Arguments @('account','show','&whoami') -LogFile $log }
$captured = Invoke-LabNative -File $PythonExe -Arguments @('-c',"print('native-success')") -LogFile $log -Capture
Check ($captured.Trim() -eq 'native-success') 'Native stdout was not captured correctly.'
$gitVersion = Invoke-LabNative -File 'git' -Arguments @('--version') -LogFile $log -Capture
Check ($gitVersion.StartsWith('git version ')) 'Git discovery must select one executable even when PATH contains duplicates.'
Rejected { Invoke-LabNative -File $PythonExe -Arguments @('-c',"import sys; print('SharedAccessKey=native-secret'); sys.exit(7)") -LogFile $log }
Check (-not (Get-Content -LiteralPath $log -Raw).Contains('native-secret')) 'A native process secret leaked to the log.'
Write-LabJson (Join-Path $TestRoot 'result.json') @{mode='offline-helper-tests';passed=$true;checks=$cases}
Write-Host "PASS: $cases local helper checks; no cloud operations were performed."
